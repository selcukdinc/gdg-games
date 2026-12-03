#!/usr/bin/env python3
"""Merge Conflict (Bug Bash Arena) — Procedural CC0 Audio Synthesizer.

Generates all SFX and seamless looping music tracks into:
    games/bug-bash-arena/assets/audio/*.ogg

Deterministic, reproducible, self-contained (numpy + scipy + ffmpeg libvorbis).
License: CC0 1.0 Universal (Public Domain).
"""

from __future__ import annotations

import math
import os
import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy import signal

SR = 44100
OUT_DIR = Path(__file__).resolve().parents[2] / "audio"


# ---------------------------------------------------------------------------
# DSP helpers
# ---------------------------------------------------------------------------

def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def midi_to_hz(midi: float) -> float:
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def to_stereo(x: np.ndarray, pan: float = 0.0) -> np.ndarray:
    """Convert mono or stereo signal to (N, 2) float64 with equal-power pan [-1, 1]."""
    if x.ndim == 2:
        return x.astype(np.float64, copy=False)
    angle = (pan + 1.0) * 0.25 * math.pi
    return np.column_stack([x * math.cos(angle), x * math.sin(angle)])


def soft_clip(x: np.ndarray, drive: float = 1.0) -> np.ndarray:
    return np.tanh(x * drive) / math.tanh(max(drive, 1e-6))


def normalize_peak(x: np.ndarray, peak_db: float = -1.5) -> np.ndarray:
    peak = float(np.max(np.abs(x)))
    if peak < 1e-9:
        return x
    target = 10.0 ** (peak_db / 20.0)
    return x * (target / peak)


def biquad_filter(
    x: np.ndarray,
    kind: str,
    cutoff: float | tuple[float, float],
    order: int = 2,
) -> np.ndarray:
    nyq = SR * 0.5
    if isinstance(cutoff, tuple):
        wn = [max(20.0, cutoff[0]) / nyq, min(nyq * 0.98, cutoff[1]) / nyq]
    else:
        wn = min(max(20.0, cutoff), nyq * 0.98) / nyq
    sos = signal.butter(order, wn, btype=kind, output="sos")
    if x.ndim == 2:
        return np.column_stack([
            signal.sosfilt(sos, x[:, 0]),
            signal.sosfilt(sos, x[:, 1]),
        ])
    return signal.sosfilt(sos, x)


def pink_noise(n: int, g: np.random.Generator) -> np.ndarray:
    white = g.standard_normal(n)
    # Voss-like spectral shaping via FFT (1/sqrt(f))
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    scale = 1.0 / np.maximum(freqs, 25.0) ** 0.5
    scale[0] = 0.0
    out = np.fft.irfft(spec * scale, n=n)
    return out / (np.max(np.abs(out)) + 1e-9)


def adsr(n: int, a: float, d: float, s: float, r: float) -> np.ndarray:
    """Simple ADSR envelope for n samples (times in seconds)."""
    na = max(1, int(a * SR))
    nd = max(1, int(d * SR))
    nr = max(1, int(r * SR))
    ns = max(0, n - na - nd - nr)
    if na + nd + nr > n:
        scale = n / float(na + nd + nr)
        na = max(1, int(na * scale))
        nd = max(1, int(nd * scale))
        nr = max(1, n - na - nd)
        ns = 0
    env = np.concatenate([
        np.linspace(0.0, 1.0, na, endpoint=False),
        np.linspace(1.0, s, nd, endpoint=False),
        np.full(ns, s),
        np.linspace(s, 0.0, nr, endpoint=True),
    ])
    if len(env) < n:
        env = np.pad(env, (0, n - len(env)))
    return env[:n]


def exp_decay(n: int, tau: float) -> np.ndarray:
    t = np.arange(n) / SR
    return np.exp(-t / max(tau, 1e-4))


def fade_edges(x: np.ndarray, fade_in_ms: float = 2.0, fade_out_ms: float = 8.0) -> np.ndarray:
    out = x.copy()
    n = len(out)
    fi = min(n // 2, int(SR * fade_in_ms / 1000.0))
    fo = min(n // 2, int(SR * fade_out_ms / 1000.0))
    if fi > 0:
        ramp = np.linspace(0.0, 1.0, fi)
        out[:fi] *= ramp[:, None] if out.ndim == 2 else ramp
    if fo > 0:
        ramp = np.linspace(1.0, 0.0, fo)
        out[-fo:] *= ramp[:, None] if out.ndim == 2 else ramp
    return out


def add_at(buf: np.ndarray, clip: np.ndarray, start: int, wrap: bool = False) -> None:
    """Mix clip into buf at sample index start (optionally wrapping seamlessly)."""
    n_buf = len(buf)
    n_clip = len(clip)
    if wrap:
        idx = (np.arange(n_clip) + start) % n_buf
        np.add.at(buf, idx, clip)
    else:
        if start >= n_buf or start + n_clip <= 0:
            return
        src_s = max(0, -start)
        dst_s = max(0, start)
        length = min(n_clip - src_s, n_buf - dst_s)
        buf[dst_s:dst_s + length] += clip[src_s:src_s + length]


def stereo_delay(
    x: np.ndarray,
    delay_l: float,
    delay_r: float,
    feedback: float = 0.28,
    wet: float = 0.22,
    wrap: bool = False,
) -> np.ndarray:
    """Clean ping-pong-ish stereo delay; supports exact circular wrap for loops."""
    n = len(x)
    dl = int(delay_l * SR)
    dr = int(delay_r * SR)
    out = x.copy()
    if wrap:
        tap_l = x[:, 0].copy()
        tap_r = x[:, 1].copy()
        gain = wet
        for _ in range(5):
            tap_l = np.roll(tap_l, dl)
            tap_r = np.roll(tap_r, dr)
            out[:, 0] += tap_r * gain
            out[:, 1] += tap_l * gain
            gain *= feedback
        return out
    else:
        buf = np.zeros_like(x)
        for k in range(1, 5):
            g = wet * (feedback ** (k - 1))
            sl = k * dl
            sr_ = k * dr
            if sl < n:
                buf[sl:, 0] += x[:n - sl, 1] * g
            if sr_ < n:
                buf[sr_:, 1] += x[:n - sr_, 0] * g
        return out + buf


def simple_reverb_wrap(x: np.ndarray, wet: float = 0.16) -> np.ndarray:
    """Lightweight multi-tap circular stereo reverb for seamless loops."""
    taps = [
        (0.029, 0.037, 0.45),
        (0.053, 0.067, 0.35),
        (0.089, 0.103, 0.25),
        (0.131, 0.149, 0.18),
    ]
    rev = np.zeros_like(x)
    for tl, tr, g in taps:
        rev[:, 0] += np.roll(x[:, 0], int(tl * SR)) * g
        rev[:, 1] += np.roll(x[:, 1], int(tr * SR)) * g
    rev = biquad_filter(rev, "lowpass", 4200.0, order=2)
    return x + rev * wet


def pitch_sweep(n: int, f0: float, f1: float, curve: str = "exp") -> np.ndarray:
    t = np.linspace(0.0, 1.0, n, endpoint=False)
    if curve == "exp":
        freqs = f0 * ((f1 / max(f0, 1e-3)) ** t)
    else:
        freqs = f0 + (f1 - f0) * t
    phase = 2.0 * math.pi * np.cumsum(freqs) / SR
    return np.sin(phase)


def polyblep_saw(freq: float, n: int) -> np.ndarray:
    t = np.arange(n) / SR
    # Additive band-limited saw (up to Nyquist * 0.8)
    out = np.zeros(n)
    max_h = min(22, int((SR * 0.42) / max(freq, 1.0)))
    for h in range(1, max_h + 1):
        out += ((-1.0) ** (h + 1)) * np.sin(2.0 * math.pi * freq * h * t) / h
    return out * (2.0 / math.pi)


def bandlimited_square(freq: float, n: int, harmonics: int = 12) -> np.ndarray:
    t = np.arange(n) / SR
    out = np.zeros(n)
    max_h = min(harmonics * 2, int((SR * 0.42) / max(freq, 1.0)))
    for h in range(1, max_h + 1, 2):
        out += np.sin(2.0 * math.pi * freq * h * t) / h
    return out * (4.0 / math.pi)


def fm_bell(freq: float, n: int, ratio: float = 2.0, index: float = 2.2, decay: float = 0.25) -> np.ndarray:
    t = np.arange(n) / SR
    mod_env = np.exp(-t / max(decay * 0.6, 0.01))
    mod = np.sin(2.0 * math.pi * freq * ratio * t) * index * mod_env
    return np.sin(2.0 * math.pi * freq * t + mod) * np.exp(-t / max(decay, 0.01))


def rhodes_note(freq: float, dur: float, vel: float = 1.0) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    # Warm electric piano: fundamental + decaying FM tine + subtle 2nd harmonic
    tine = np.sin(2.0 * math.pi * freq * 3.0 * t) * 0.9 * np.exp(-t / 0.09)
    body = np.sin(2.0 * math.pi * freq * t + tine)
    h2 = 0.22 * np.sin(2.0 * math.pi * freq * 2.0 * t) * np.exp(-t / 0.35)
    env = adsr(n, 0.008, 0.25, 0.45, min(0.18, dur * 0.35))
    return (body + h2) * env * vel * 0.55


# ---------------------------------------------------------------------------
# SFX Generators
# ---------------------------------------------------------------------------

def gen_explosion(variant: int) -> np.ndarray:
    """Layered arcade-cinematic explosion: sub rumble + mid punch + crackle debris."""
    g = rng(100 + variant * 37)
    dur = 1.15 if variant == 0 else 1.05
    n = int(dur * SR)
    t = np.arange(n) / SR

    # 1. Sub-bass boom (pitch drop)
    f0 = 125.0 if variant == 0 else 108.0
    f1 = 26.0 if variant == 0 else 30.0
    sub = pitch_sweep(n, f0, f1, "exp") * exp_decay(n, 0.32)
    sub_harm = pitch_sweep(n, f0 * 1.5, f1 * 1.4, "exp") * exp_decay(n, 0.14) * 0.45

    # 2. Initial impact transient (punchy snap in first 35ms)
    punch_n = int(0.06 * SR)
    punch = np.zeros(n)
    punch[:punch_n] = (
        pitch_sweep(punch_n, 420.0, 75.0, "exp") * 0.8
        + g.standard_normal(punch_n) * 0.6
    ) * exp_decay(punch_n, 0.015)

    # 3. Mid-low roar (bandpassed pink noise)
    roar_l = biquad_filter(pink_noise(n, g), "bandpass", (90.0, 950.0), order=2)
    roar_r = biquad_filter(pink_noise(n, g), "bandpass", (95.0, 1020.0), order=2)
    roar = np.column_stack([roar_l, roar_r]) * exp_decay(n, 0.36)[:, None]

    # 4. Crisp crackle & debris layer (high-passed bursts + sparkle pops)
    crackle_l = biquad_filter(g.standard_normal(n), "bandpass", (1400.0, 7200.0), order=2)
    crackle_r = biquad_filter(g.standard_normal(n), "bandpass", (1500.0, 7500.0), order=2)
    # Modulate crackle with random debris envelope
    impulses = np.zeros((n, 2))
    num_pops = 45 if variant == 0 else 55
    for _ in range(num_pops):
        pos = int((g.random() ** 1.8) * (n * 0.78))
        plen = int(g.uniform(0.004, 0.022) * SR)
        if pos + plen < n:
            pan = g.uniform(-0.85, 0.85)
            amp = g.uniform(0.25, 1.0) * math.exp(-pos / (SR * 0.35))
            env_p = exp_decay(plen, 0.005)
            impulses[pos:pos + plen] += to_stereo(env_p * amp, pan)
    crackle = np.column_stack([crackle_l, crackle_r]) * (
        exp_decay(n, 0.16)[:, None] * 0.55 + impulses * 0.9
    )

    mix = (
        to_stereo(sub * 1.15 + sub_harm + punch * 0.85)
        + roar * 0.95
        + crackle * 0.62
    )
    # Warm saturation for punch without harsh digital clipping
    mix = soft_clip(mix, drive=1.55)
    mix = biquad_filter(mix, "highpass", 28.0, order=2)
    return normalize_peak(fade_edges(mix, 1.0, 45.0), -1.2)


def gen_bomb_place() -> np.ndarray:
    """Tactile weighted plop + crisp mechanical arming click."""
    g = rng(201)
    dur = 0.22
    n = int(dur * SR)

    # Low-mid rubbery thump
    thump = pitch_sweep(n, 230.0, 78.0, "exp") * exp_decay(n, 0.042)
    # Subtle hollow body knock
    knock = pitch_sweep(n, 480.0, 190.0, "exp") * exp_decay(n, 0.018) * 0.45
    # Mechanical arming click at 28ms
    click_n = int(0.035 * SR)
    click_t = np.arange(click_n) / SR
    click = (
        np.sin(2.0 * math.pi * 1850.0 * click_t) * 0.5
        + biquad_filter(g.standard_normal(click_n), "bandpass", (2200.0, 5500.0)) * 0.6
    ) * exp_decay(click_n, 0.008)

    mono = thump * 0.95 + knock
    add_at(mono, click * 0.55, int(0.024 * SR))
    out = soft_clip(to_stereo(mono), 1.2)
    return normalize_peak(fade_edges(out, 1.0, 15.0), -2.0)


def gen_fuse_loop() -> np.ndarray:
    """Seamless 2.0s sizzling fuse loop (hiss + spark crackles), circular wrapped."""
    g = rng(301)
    dur = 2.0
    n = int(dur * SR)

    # Base continuous sizzle (circular filtered noise for zero seam)
    # Generate 2x length and take middle with crossfade, or spectral filter directly!
    def circular_bandpass_noise(lo: float, hi: float, seed_off: int) -> np.ndarray:
        gg = rng(301 + seed_off)
        w = gg.standard_normal(n)
        spec = np.fft.rfft(w)
        freqs = np.fft.rfftfreq(n, 1.0 / SR)
        mask = np.exp(-0.5 * ((np.log2(np.maximum(freqs, 1.0) / math.sqrt(lo * hi))) / 0.75) ** 2)
        mask[freqs < lo * 0.5] = 0.0
        mask[freqs > hi * 1.4] = 0.0
        y = np.fft.irfft(spec * mask, n=n)
        return y / (np.max(np.abs(y)) + 1e-9)

    hiss_l = circular_bandpass_noise(2600.0, 8800.0, 1)
    hiss_r = circular_bandpass_noise(2700.0, 9000.0, 2)
    # Gentle breathing LFO (exact integer cycles = 3 Hz -> 6 cycles in 2.0s)
    t = np.arange(n) / SR
    lfo = 0.82 + 0.18 * np.sin(2.0 * math.pi * 3.0 * t)
    bed = np.column_stack([hiss_l, hiss_r]) * lfo[:, None] * 0.38

    # Micro-sparks wrapped circularly
    sparks = np.zeros((n, 2))
    for _ in range(140):
        pos = int(g.integers(0, n))
        slen = int(g.uniform(0.003, 0.016) * SR)
        st = np.arange(slen) / SR
        sfreq = g.uniform(3200.0, 9500.0)
        grain = (
            np.sin(2.0 * math.pi * sfreq * st) * 0.45
            + biquad_filter(g.standard_normal(slen), "highpass", 3500.0) * 0.75
        ) * exp_decay(slen, g.uniform(0.0015, 0.005))
        pan = g.uniform(-0.55, 0.55)
        amp = g.uniform(0.2, 0.85)
        add_at(sparks, to_stereo(grain * amp, pan), pos, wrap=True)

    mix = bed + sparks * 0.55
    return normalize_peak(mix, -5.0)


def gen_crate_break() -> np.ndarray:
    """Wooden crate splinter/crunch + playful tiny bug chirp."""
    g = rng(401)
    dur = 0.42
    n = int(dur * SR)
    out = np.zeros((n, 2))

    # 1. Hollow wooden knock + 3 staggered splinter snaps
    knock_n = int(0.09 * SR)
    knock = pitch_sweep(knock_n, 260.0, 115.0, "exp") * exp_decay(knock_n, 0.026)
    add_at(out, to_stereo(knock * 0.75, -0.1), 0)

    splinters = [
        (0.000, 750.0, 2400.0, 0.022, -0.35, 0.95),
        (0.018, 1200.0, 3800.0, 0.026, 0.30, 0.80),
        (0.044, 900.0, 3100.0, 0.030, -0.15, 0.65),
        (0.075, 1600.0, 4800.0, 0.020, 0.40, 0.45),
    ]
    for offset, lo, hi, tau, pan, amp in splinters:
        sn = int(0.11 * SR)
        burst = biquad_filter(g.standard_normal(sn), "bandpass", (lo, hi), order=2)
        burst *= exp_decay(sn, tau)
        add_at(out, to_stereo(burst * amp, pan), int(offset * SR))

    # 2. Cute tiny bug chirp right after the crate pops open (at 75ms)
    chirp_n = int(0.13 * SR)
    ct = np.arange(chirp_n) / SR
    # Rapid playful double-chirp: 1700 -> 3400 -> 2300 Hz with light trill
    trill = 1.0 + 0.08 * np.sin(2.0 * math.pi * 42.0 * ct)
    cfreq = (1750.0 + 1650.0 * (np.maximum(0.0, np.sin(math.pi * ct / 0.13)) ** 1.2)) * trill
    cphase = 2.0 * math.pi * np.cumsum(cfreq) / SR
    chirp = (np.sin(cphase) + 0.25 * np.sin(2.0 * cphase)) * adsr(chirp_n, 0.008, 0.04, 0.5, 0.05)
    add_at(out, to_stereo(chirp * 0.34, 0.2), int(0.075 * SR))

    return normalize_peak(fade_edges(soft_clip(out, 1.2), 1.0, 20.0), -2.0)


def gen_powerup_spawn() -> np.ndarray:
    """Sparkling crystalline pop-in chime."""
    dur = 0.38
    n = int(dur * SR)
    out = np.zeros((n, 2))
    notes = [(76, 0.0, -0.25, 0.7), (83, 0.055, 0.25, 0.85), (88, 0.11, 0.0, 0.9)]
    for midi, start, pan, amp in notes:
        ln = int(0.24 * SR)
        sig = fm_bell(midi_to_hz(midi), ln, ratio=2.0, index=1.6, decay=0.14)
        add_at(out, to_stereo(sig * amp, pan), int(start * SR))
    return normalize_peak(fade_edges(out, 1.0, 25.0), -2.5)


def gen_powerup_collect() -> np.ndarray:
    """Tone 1 (Stat perks: range/batch/cache) — bright warm ascending major chime."""
    dur = 0.48
    n = int(dur * SR)
    out = np.zeros((n, 2))
    # C5 -> E5 -> G5 -> C6
    notes = [(72, 0.0, -0.2, 0.75), (76, 0.055, 0.15, 0.82), (79, 0.11, -0.1, 0.88), (84, 0.165, 0.1, 1.0)]
    for midi, start, pan, amp in notes:
        ln = int(0.28 * SR)
        f = midi_to_hz(midi)
        sig = fm_bell(f, ln, ratio=2.0, index=1.4, decay=0.16)
        sig += 0.25 * np.sin(2.0 * math.pi * f * 0.5 * np.arange(ln) / SR) * exp_decay(ln, 0.12)
        add_at(out, to_stereo(sig * amp, pan), int(start * SR))
    return normalize_peak(fade_edges(out, 1.0, 30.0), -1.8)


def gen_powerup_action() -> np.ndarray:
    """Tone 2 (Action perks: push/firewall/deploy) — energetic heroic synth power-chord."""
    dur = 0.58
    n = int(dur * SR)
    out = np.zeros((n, 2))
    # Rising heroic triad + octave shimmer (G4-B4-D5-G5)
    notes = [(67, 0.0, -0.35), (71, 0.04, 0.35), (74, 0.08, -0.2), (79, 0.12, 0.2)]
    for midi, start, pan in notes:
        ln = int(0.42 * SR)
        f = midi_to_hz(midi)
        raw = polyblep_saw(f, ln) * 0.55 + bandlimited_square(f * 1.003, ln, 6) * 0.35
        filt = biquad_filter(raw, "lowpass", 3400.0, order=2)
        env = adsr(ln, 0.01, 0.12, 0.45, 0.18)
        sparkle = fm_bell(f * 2.0, ln, ratio=3.0, index=1.2, decay=0.18) * 0.35
        add_at(out, to_stereo((filt * env + sparkle) * 0.7, pan), int(start * SR))
    return normalize_peak(fade_edges(soft_clip(out, 1.15), 1.0, 35.0), -1.8)


def gen_powerup_bad() -> np.ndarray:
    """Tone 3 (Negative perk: hotfix) — comical descending glitch-buzz debuff."""
    g = rng(503)
    dur = 0.52
    n = int(dur * SR)
    out = np.zeros((n, 2))
    # Descending chromatic-ish wobble: E4 -> Eb4 -> C4 -> G#3
    steps = [(64, 0.0, 0.11), (63, 0.095, 0.11), (60, 0.19, 0.12), (56, 0.29, 0.22)]
    for midi, start, d in steps:
        ln = int(d * SR)
        t = np.arange(ln) / SR
        f = midi_to_hz(midi)
        wobble = f * (1.0 + 0.045 * np.sin(2.0 * math.pi * 24.0 * t))
        phase = 2.0 * math.pi * np.cumsum(wobble) / SR
        # Gritty buzz + ring-mod stutter
        sig = np.sign(np.sin(phase)) * 0.55 + np.sin(phase) * 0.45
        sig *= 0.7 + 0.3 * np.sign(np.sin(2.0 * math.pi * 36.0 * t))
        sig = biquad_filter(sig, "bandpass", (180.0, 2400.0), order=2)
        env = adsr(ln, 0.004, 0.03, 0.7, 0.04)
        add_at(out, to_stereo(sig * env, g.uniform(-0.25, 0.25)), int(start * SR))
    return normalize_peak(fade_edges(soft_clip(out, 1.3), 1.0, 20.0), -2.0)


def gen_shield() -> np.ndarray:
    """Firewall energy shield deflection shimmer."""
    dur = 0.46
    n = int(dur * SR)
    t = np.arange(n) / SR
    # Resonant rising-falling energy hum
    sweep = pitch_sweep(n, 380.0, 1480.0, "exp") * exp_decay(n, 0.16)
    ch1 = fm_bell(midi_to_hz(74), n, ratio=1.5, index=2.4, decay=0.22)
    ch2 = fm_bell(midi_to_hz(81), n, ratio=2.0, index=1.8, decay=0.24)
    wobble = 0.75 + 0.25 * np.sin(2.0 * math.pi * 28.0 * t)
    mix = to_stereo(sweep * 0.65 * wobble) + to_stereo(ch1 * 0.5, -0.35) + to_stereo(ch2 * 0.5, 0.35)
    return normalize_peak(fade_edges(mix, 1.0, 30.0), -2.0)


def gen_kick() -> np.ndarray:
    """Snappy bomb-kick punt (punchy low-mid thud + upward whoosh)."""
    g = rng(601)
    dur = 0.24
    n = int(dur * SR)
    thud = pitch_sweep(n, 310.0, 72.0, "exp") * exp_decay(n, 0.036)
    whoosh = biquad_filter(g.standard_normal(n), "bandpass", (550.0, 2600.0), order=2)
    whoosh *= adsr(n, 0.01, 0.06, 0.2, 0.09)
    mono = thud * 0.95 + whoosh * 0.42
    return normalize_peak(fade_edges(soft_clip(to_stereo(mono), 1.25), 1.0, 15.0), -1.8)


def gen_eliminate() -> np.ndarray:
    """Dramatic arcade KO: impact thump + descending synth zap + retro crunch."""
    g = rng(701)
    dur = 0.68
    n = int(dur * SR)
    t = np.arange(n) / SR

    # Punchy KO thump
    thump = pitch_sweep(n, 190.0, 42.0, "exp") * exp_decay(n, 0.14)
    # Descending dramatic zap with vibrato
    zap_f = 920.0 * ((115.0 / 920.0) ** (t / dur)) * (1.0 + 0.06 * np.sin(2.0 * math.pi * 18.0 * t))
    zap_ph = 2.0 * math.pi * np.cumsum(zap_f) / SR
    zap = (np.sin(zap_ph) * 0.6 + np.tanh(2.5 * np.sin(zap_ph)) * 0.4) * exp_decay(n, 0.26)
    # Brief crunchy burst
    crunch_n = int(0.18 * SR)
    crunch = biquad_filter(g.standard_normal(crunch_n), "bandpass", (800.0, 3800.0)) * exp_decay(crunch_n, 0.05)

    out = to_stereo(thump * 0.85 + zap * 0.72)
    add_at(out, to_stereo(crunch * 0.45, 0.15), 0)
    return normalize_peak(fade_edges(soft_clip(out, 1.3), 1.0, 35.0), -1.5)


def gen_countdown() -> np.ndarray:
    """Clear, resonant arcade countdown beep (3-2-1)."""
    dur = 0.24
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = 880.0  # A5
    sig = (
        np.sin(2.0 * math.pi * f * t) * 0.75
        + np.sin(2.0 * math.pi * f * 2.0 * t) * 0.22 * exp_decay(n, 0.07)
        + np.sin(2.0 * math.pi * f * 3.0 * t) * 0.08 * exp_decay(n, 0.04)
    )
    env = adsr(n, 0.004, 0.05, 0.55, 0.11)
    return normalize_peak(fade_edges(to_stereo(sig * env), 1.0, 12.0), -2.0)


def gen_go() -> np.ndarray:
    """Triumphant bright octave-up chord burst for 'BAŞLA / GO!'."""
    dur = 0.52
    n = int(dur * SR)
    out = np.zeros((n, 2))
    # Bright A-major fanfare chord (A5, C#6, E6, A6)
    chord = [(81, -0.3, 0.75), (85, 0.3, 0.65), (88, -0.15, 0.7), (93, 0.15, 0.85)]
    for midi, pan, amp in chord:
        f = midi_to_hz(midi)
        sig = polyblep_saw(f, n) * 0.35 + np.sin(2.0 * math.pi * f * np.arange(n) / SR) * 0.65
        sig = biquad_filter(sig, "lowpass", 4800.0, order=2)
        env = adsr(n, 0.006, 0.12, 0.55, 0.22)
        add_at(out, to_stereo(sig * env * amp, pan), 0)
    return normalize_peak(fade_edges(soft_clip(out, 1.15), 1.0, 25.0), -1.5)


def gen_sudden_death_warn() -> np.ndarray:
    """Urgent 2-pulse arcade klaxon / digital alarm for Sudden Death start."""
    dur = 0.92
    n = int(dur * SR)
    out = np.zeros((n, 2))
    for pulse in range(2):
        start = int(pulse * 0.42 * SR)
        pn = int(0.36 * SR)
        pt = np.arange(pn) / SR
        # Rising tense siren 520 -> 780 Hz + tritone harmonic
        f1 = 520.0 + 260.0 * (pt / 0.36)
        f2 = f1 * 1.414  # tritone urgency
        ph1 = 2.0 * math.pi * np.cumsum(f1) / SR
        ph2 = 2.0 * math.pi * np.cumsum(f2) / SR
        sig = np.tanh(2.2 * np.sin(ph1)) * 0.65 + np.sin(ph2) * 0.35
        sig = biquad_filter(sig, "bandpass", (320.0, 3200.0), order=2)
        env = adsr(pn, 0.012, 0.06, 0.75, 0.08)
        sub = np.sin(2.0 * math.pi * 110.0 * pt) * env * 0.45
        add_at(out, to_stereo((sig * env + sub), -0.15 if pulse == 0 else 0.15), start)
    return normalize_peak(fade_edges(soft_clip(out, 1.25), 1.0, 30.0), -1.8)


def gen_server_drop() -> np.ndarray:
    """Heavy metallic server-rack slam + hydraulic thump."""
    g = rng(801)
    dur = 0.52
    n = int(dur * SR)
    t = np.arange(n) / SR

    # Heavy sub slam
    sub = pitch_sweep(n, 145.0, 34.0, "exp") * exp_decay(n, 0.14)
    # Metallic clang (inharmonic metal partials)
    clang = np.zeros(n)
    for freq, amp, tau in [(390.0, 0.5, 0.16), (685.0, 0.42, 0.13), (1190.0, 0.35, 0.10), (1920.0, 0.25, 0.07)]:
        clang += np.sin(2.0 * math.pi * freq * t) * amp * exp_decay(n, tau)
    # Impact noise burst
    burst = biquad_filter(g.standard_normal(n), "bandpass", (300.0, 3500.0), order=2) * exp_decay(n, 0.045)

    out = to_stereo(sub * 1.1 + burst * 0.65) + np.column_stack([clang * 0.55, np.roll(clang, 18) * 0.55])
    return normalize_peak(fade_edges(soft_clip(out, 1.4), 1.0, 30.0), -1.5)


def gen_round_win() -> np.ndarray:
    """Upbeat 4-note celebratory arcade round-win fanfare."""
    dur = 1.15
    n = int(dur * SR)
    out = np.zeros((n, 2))
    # C5 - E5 - G5 - C6 with harmony
    melody = [
        (72, 0.00, 0.16, 0.85, -0.2),
        (76, 0.14, 0.16, 0.88, 0.2),
        (79, 0.28, 0.16, 0.92, -0.15),
        (84, 0.42, 0.62, 1.00, 0.0),
        (76, 0.42, 0.62, 0.55, -0.35),
        (79, 0.42, 0.62, 0.55, 0.35),
        (60, 0.42, 0.62, 0.55, 0.0),  # bass C4
    ]
    for midi, start, d, amp, pan in melody:
        ln = int(d * SR)
        f = midi_to_hz(midi)
        sig = polyblep_saw(f, ln) * 0.38 + fm_bell(f, ln, ratio=2.0, index=1.2, decay=d * 0.7) * 0.62
        sig = biquad_filter(sig, "lowpass", 4500.0, order=2)
        env = adsr(ln, 0.008, 0.08, 0.6, min(0.2, d * 0.4))
        add_at(out, to_stereo(sig * env * amp, pan), int(start * SR))
    out = stereo_delay(out, 0.12, 0.16, feedback=0.22, wet=0.18)
    return normalize_peak(fade_edges(soft_clip(out, 1.1), 1.0, 45.0), -1.8)


def gen_match_win() -> np.ndarray:
    """Grand triumphant victory jingle with rich harmony and sparkle."""
    dur = 1.95
    n = int(dur * SR)
    out = np.zeros((n, 2))
    # Heroic arcade victory: C5-D5-E5-G5 | E5-G5-C6!
    notes = [
        (72, 0.00, 0.14, 0.82, -0.2),
        (74, 0.12, 0.14, 0.84, 0.1),
        (76, 0.24, 0.16, 0.88, -0.15),
        (79, 0.38, 0.26, 0.92, 0.2),
        (76, 0.64, 0.15, 0.86, -0.2),
        (79, 0.78, 0.16, 0.92, 0.2),
        # Final grand Cmaj9 chord
        (84, 0.94, 0.92, 1.00, 0.0),
        (79, 0.94, 0.92, 0.65, -0.35),
        (76, 0.94, 0.92, 0.62, 0.35),
        (74, 0.94, 0.92, 0.45, -0.45),
        (71, 0.94, 0.92, 0.42, 0.45),
        # Warm bass progression C3 -> G3 -> C3
        (48, 0.00, 0.36, 0.60, 0.0),
        (55, 0.38, 0.54, 0.60, 0.0),
        (48, 0.94, 0.92, 0.75, 0.0),
    ]
    for midi, start, d, amp, pan in notes:
        ln = int(d * SR)
        f = midi_to_hz(midi)
        if midi < 60:
            sig = np.sin(2.0 * math.pi * f * np.arange(ln) / SR) * 0.7 + polyblep_saw(f, ln) * 0.3
            sig = biquad_filter(sig, "lowpass", 650.0, order=2)
        else:
            sig = polyblep_saw(f, ln) * 0.42 + fm_bell(f, ln, ratio=2.0, index=1.4, decay=d * 0.65) * 0.58
            sig = biquad_filter(sig, "lowpass", 5200.0, order=2)
        env = adsr(ln, 0.008, 0.1, 0.62, min(0.28, d * 0.38))
        add_at(out, to_stereo(sig * env * amp, pan), int(start * SR))

    # Sparkle cascade on final chord
    for idx, midi in enumerate([88, 91, 96]):
        ln = int(0.45 * SR)
        sp = fm_bell(midi_to_hz(midi), ln, ratio=3.0, index=1.8, decay=0.22) * 0.32
        add_at(out, to_stereo(sp, -0.4 + idx * 0.4), int((0.98 + idx * 0.06) * SR))

    out = stereo_delay(out, 0.14, 0.19, feedback=0.25, wet=0.2)
    return normalize_peak(fade_edges(soft_clip(out, 1.15), 1.0, 60.0), -1.5)


def gen_ui_move() -> np.ndarray:
    """Clean, soft tactile marimba/glass hover tick (~60ms)."""
    dur = 0.065
    n = int(dur * SR)
    t = np.arange(n) / SR
    sig = (
        np.sin(2.0 * math.pi * 760.0 * t) * 0.75
        + np.sin(2.0 * math.pi * 1520.0 * t) * 0.25 * exp_decay(n, 0.012)
    ) * exp_decay(n, 0.018)
    return normalize_peak(fade_edges(to_stereo(sig), 1.0, 8.0), -4.5)


def gen_ui_select() -> np.ndarray:
    """Pleasant upbeat dual-tone UI confirmation pop (~140ms)."""
    dur = 0.15
    n = int(dur * SR)
    out = np.zeros((n, 2))
    for midi, start, pan, amp in [(84, 0.0, -0.15, 0.75), (91, 0.042, 0.15, 0.9)]:
        ln = int(0.095 * SR)
        sig = fm_bell(midi_to_hz(midi), ln, ratio=2.0, index=0.9, decay=0.05)
        add_at(out, to_stereo(sig * amp, pan), int(start * SR))
    return normalize_peak(fade_edges(out, 1.0, 12.0), -3.0)


def gen_ui_back() -> np.ndarray:
    """Gentle descending soft woody dismiss (~140ms)."""
    dur = 0.15
    n = int(dur * SR)
    out = np.zeros((n, 2))
    for midi, start, pan, amp in [(79, 0.0, 0.12, 0.8), (74, 0.045, -0.12, 0.75)]:
        ln = int(0.095 * SR)
        t = np.arange(ln) / SR
        f = midi_to_hz(midi)
        sig = (np.sin(2.0 * math.pi * f * t) * 0.8 + np.sin(2.0 * math.pi * f * 2.0 * t) * 0.15) * exp_decay(ln, 0.036)
        add_at(out, to_stereo(sig * amp, pan), int(start * SR))
    return normalize_peak(fade_edges(out, 1.0, 12.0), -3.5)


def gen_emoji_pop() -> np.ndarray:
    """Playful bubbly pitch-swept emoji pop (~150ms)."""
    dur = 0.16
    n = int(dur * SR)
    # Bubble upward pitch sweep 310 -> 1040 Hz
    bubble = pitch_sweep(n, 310.0, 1040.0, "exp") * adsr(n, 0.005, 0.045, 0.25, 0.06)
    # Cute high sparkle blip at peak
    sp_n = int(0.08 * SR)
    sp = fm_bell(midi_to_hz(93), sp_n, ratio=2.0, index=1.1, decay=0.035) * 0.45
    out = to_stereo(bubble * 0.88)
    add_at(out, to_stereo(sp, 0.15), int(0.035 * SR))
    return normalize_peak(fade_edges(out, 1.0, 14.0), -2.5)


def gen_net_join() -> np.ndarray:
    """Online lobby: player joined room — friendly bright rising 2-note chime (~0.24s)."""
    dur = 0.24
    n = int(dur * SR)
    out = np.zeros((n, 2))
    for midi, start, pan, amp in [(76, 0.0, -0.2, 0.78), (83, 0.065, 0.2, 0.92)]:
        ln = int(0.16 * SR)
        sig = fm_bell(midi_to_hz(midi), ln, ratio=2.0, index=1.1, decay=0.085)
        add_at(out, to_stereo(sig * amp, pan), int(start * SR))
    return normalize_peak(fade_edges(out, 1.0, 16.0), -2.5)


def gen_net_leave() -> np.ndarray:
    """Online lobby: player left room — gentle descending 2-note pop-out (~0.22s)."""
    dur = 0.22
    n = int(dur * SR)
    out = np.zeros((n, 2))
    for midi, start, pan, amp in [(81, 0.0, 0.18, 0.8), (74, 0.065, -0.18, 0.72)]:
        ln = int(0.14 * SR)
        t = np.arange(ln) / SR
        f = midi_to_hz(midi)
        sig = (np.sin(2.0 * math.pi * f * t) * 0.82 + np.sin(2.0 * math.pi * f * 2.0 * t) * 0.15) * exp_decay(ln, 0.055)
        add_at(out, to_stereo(sig * amp, pan), int(start * SR))
    return normalize_peak(fade_edges(out, 1.0, 16.0), -3.0)


def gen_net_ready() -> np.ndarray:
    """Online lobby: player ready — crisp confident lock-in triad (~0.28s)."""
    dur = 0.28
    n = int(dur * SR)
    out = np.zeros((n, 2))
    for midi, start, pan, amp in [(79, 0.0, -0.22, 0.72), (83, 0.045, 0.0, 0.82), (86, 0.09, 0.22, 0.95)]:
        ln = int(0.17 * SR)
        sig = fm_bell(midi_to_hz(midi), ln, ratio=2.0, index=1.35, decay=0.09)
        add_at(out, to_stereo(sig * amp, pan), int(start * SR))
    return normalize_peak(fade_edges(out, 1.0, 18.0), -2.2)


def gen_net_start() -> np.ndarray:
    """Online lobby: match starting — rising synth whoosh + warm power-chord sting (~0.50s, distinct from countdown/go)."""
    g = rng(904)
    dur = 0.50
    n = int(dur * SR)
    out = np.zeros((n, 2))
    # Short rising air/synth sweep into the sting
    sw_n = int(0.16 * SR)
    sw = pitch_sweep(sw_n, 280.0, 920.0, "exp") * adsr(sw_n, 0.02, 0.04, 0.6, 0.05) * 0.42
    air = biquad_filter(g.standard_normal(sw_n), "bandpass", (900.0, 3600.0), order=2) * adsr(sw_n, 0.03, 0.05, 0.3, 0.05) * 0.22
    add_at(out, to_stereo(sw + air, 0.0), 0)
    # Warm energetic C#5-G#5-C#6 lock-in chord at 110ms
    chord_start = int(0.11 * SR)
    chord_n = int(0.36 * SR)
    for midi, pan, amp in [(73, -0.3, 0.72), (80, 0.3, 0.68), (85, 0.0, 0.85)]:
        f = midi_to_hz(midi)
        sig = polyblep_saw(f, chord_n) * 0.38 + fm_bell(f, chord_n, ratio=2.0, index=1.2, decay=0.22) * 0.62
        sig = biquad_filter(sig, "lowpass", 4200.0, order=2) * adsr(chord_n, 0.008, 0.09, 0.45, 0.16)
        add_at(out, to_stereo(sig * amp, pan), chord_start)
    return normalize_peak(fade_edges(soft_clip(out, 1.15), 1.0, 22.0), -1.8)


def gen_net_lost() -> np.ndarray:
    """Online: connection lost — low descending dual-tone signal drop (~0.40s)."""
    dur = 0.40
    n = int(dur * SR)
    out = np.zeros((n, 2))
    for midi, start, d, pan in [(67, 0.0, 0.15, -0.12), (60, 0.14, 0.24, 0.12)]:
        ln = int(d * SR)
        t = np.arange(ln) / SR
        f = midi_to_hz(midi)
        # Subtle signal-fade wobble
        sig = (np.sin(2.0 * math.pi * f * t) * 0.68 + polyblep_saw(f, ln) * 0.25)
        sig = biquad_filter(sig, "lowpass", 1400.0, order=2)
        sig *= (0.8 + 0.2 * np.sin(2.0 * math.pi * 16.0 * t)) * adsr(ln, 0.008, 0.05, 0.55, 0.08)
        add_at(out, to_stereo(sig, pan), int(start * SR))
    return normalize_peak(fade_edges(soft_clip(out, 1.15), 1.0, 20.0), -2.5)


def gen_net_back() -> np.ndarray:
    """Online: connection restored — reassuring rising 3-note sync chime (~0.32s)."""
    dur = 0.32
    n = int(dur * SR)
    out = np.zeros((n, 2))
    for midi, start, pan, amp in [(74, 0.0, -0.2, 0.72), (81, 0.06, 0.0, 0.82), (86, 0.12, 0.2, 0.94)]:
        ln = int(0.18 * SR)
        sig = fm_bell(midi_to_hz(midi), ln, ratio=2.0, index=1.0, decay=0.095)
        add_at(out, to_stereo(sig * amp, pan), int(start * SR))
    return normalize_peak(fade_edges(out, 1.0, 18.0), -2.2)


# ---------------------------------------------------------------------------
# Drum Synthesis (for seamless music loops)
# ---------------------------------------------------------------------------

def drum_kick(punch: float = 1.0) -> np.ndarray:
    n = int(0.22 * SR)
    body = pitch_sweep(n, 155.0 * punch, 44.0, "exp") * exp_decay(n, 0.075)
    click = pitch_sweep(int(0.015 * SR), 950.0, 220.0, "exp") * exp_decay(int(0.015 * SR), 0.004)
    body[:len(click)] += click * 0.45
    return soft_clip(body * 0.95, 1.35)


def drum_snare(g: np.random.Generator, tight: float = 1.0) -> np.ndarray:
    n = int(0.18 * SR)
    tone = pitch_sweep(n, 230.0, 135.0, "exp") * exp_decay(n, 0.035 / tight)
    noise = biquad_filter(g.standard_normal(n), "bandpass", (1200.0, 7500.0), order=2)
    noise *= exp_decay(n, 0.062 / tight)
    return soft_clip(tone * 0.55 + noise * 0.85, 1.2)


def drum_hat(g: np.random.Generator, open_hat: bool = False) -> np.ndarray:
    dur = 0.14 if open_hat else 0.048
    n = int(dur * SR)
    noise = biquad_filter(g.standard_normal(n), "highpass", 6800.0, order=2)
    return noise * exp_decay(n, 0.055 if open_hat else 0.014) * (0.45 if open_hat else 0.35)


def drum_rim(g: np.random.Generator) -> np.ndarray:
    n = int(0.055 * SR)
    t = np.arange(n) / SR
    sig = (
        np.sin(2.0 * math.pi * 880.0 * t) * 0.5
        + biquad_filter(g.standard_normal(n), "bandpass", (1500.0, 4200.0)) * 0.5
    ) * exp_decay(n, 0.012)
    return sig * 0.55


# ---------------------------------------------------------------------------
# Music Generators (100% seamless exact-bar loops)
# ---------------------------------------------------------------------------

def gen_mus_menu() -> np.ndarray:
    """Chill upbeat retro-tech GDG lobby loop (112 BPM, 8 bars = 17.143s)."""
    g = rng(1001)
    bpm = 112.0
    beat = 60.0 / bpm
    step = beat / 4.0  # 16th note
    bars = 8
    total_steps = bars * 16
    n = int(round(bars * 4 * beat * SR))
    mix = np.zeros((n, 2))

    # Chord progression (8 bars, 1 chord per bar): Fmaj7 -> G6 -> Em7 -> Am9 -> Dm9 -> G13 -> Cmaj9 -> E7
    chords = [
        [53, 57, 60, 64],  # Fmaj7
        [55, 59, 62, 64],  # G6
        [52, 55, 59, 62],  # Em7
        [57, 60, 64, 67],  # Am7
        [50, 53, 57, 60],  # Dm7
        [55, 59, 62, 65],  # G7
        [48, 52, 55, 59],  # Cmaj7
        [52, 56, 59, 62],  # E7
    ]
    bass_roots = [41, 43, 40, 45, 38, 43, 36, 40]

    # 1. Warm Rhodes chords (syncopated chill comping)
    for bar in range(bars):
        ch = chords[bar]
        hits = [(0, 2.5, 0.85), (6, 1.5, 0.62), (10, 2.2, 0.72)]
        for st_off, dur_beats, vel in hits:
            pos = int((bar * 16 + st_off) * step * SR)
            for idx, m in enumerate(ch):
                note = rhodes_note(midi_to_hz(m), dur_beats * beat, vel=vel * 0.42)
                pan = -0.35 + 0.7 * (idx / max(1, len(ch) - 1))
                add_at(mix, to_stereo(note, pan), pos, wrap=True)

    # 2. Bouncy warm sine-triangle bass
    for bar in range(bars):
        root = bass_roots[bar]
        pattern = [(0, root, 1.5), (6, root + 7, 1.0), (10, root, 1.2), (14, root + 5, 0.8)]
        for st_off, m, dur_st in pattern:
            pos = int((bar * 16 + st_off) * step * SR)
            ln = int(dur_st * step * 2.2 * SR)
            f = midi_to_hz(m)
            t = np.arange(ln) / SR
            b = (np.sin(2.0 * math.pi * f * t) * 0.78 + polyblep_saw(f, ln) * 0.22)
            b = biquad_filter(b, "lowpass", 420.0, order=2) * adsr(ln, 0.008, 0.08, 0.55, 0.06)
            add_at(mix, to_stereo(b * 0.48, 0.0), pos, wrap=True)

    # 3. Playful marimba/bell lobby melody
    melody = [
        # (step_idx, midi, dur_steps, vel)
        (0, 76, 3, 0.7), (4, 79, 2, 0.65), (6, 81, 4, 0.75), (12, 79, 2, 0.65), (14, 76, 2, 0.6),
        (16, 74, 3, 0.7), (20, 76, 2, 0.65), (22, 79, 4, 0.75), (28, 74, 3, 0.6),
        (32, 76, 3, 0.7), (36, 79, 2, 0.65), (38, 83, 4, 0.78), (44, 81, 2, 0.68), (46, 79, 2, 0.65),
        (48, 76, 4, 0.72), (54, 72, 3, 0.62), (58, 74, 3, 0.65),
        (64, 77, 3, 0.72), (68, 76, 2, 0.65), (70, 74, 3, 0.7), (74, 72, 3, 0.65),
        (80, 74, 3, 0.72), (84, 79, 3, 0.75), (88, 77, 3, 0.68), (92, 74, 3, 0.64),
        (96, 76, 4, 0.78), (102, 79, 3, 0.72), (106, 84, 5, 0.8),
        (112, 83, 3, 0.74), (116, 79, 3, 0.68), (120, 76, 4, 0.65), (124, 74, 3, 0.6),
    ]
    for st_idx, m, dur_st, vel in melody:
        pos = int(st_idx * step * SR)
        ln = int(dur_st * step * 1.4 * SR)
        sig = fm_bell(midi_to_hz(m), ln, ratio=2.0, index=0.95, decay=dur_st * step * 1.1)
        pan = 0.22 * math.sin(st_idx * 0.4)
        add_at(mix, to_stereo(sig * vel * 0.34, pan), pos, wrap=True)

    # 4. Light chill percussion
    kick = drum_kick(0.85) * 0.42
    rim = drum_rim(g) * 0.36
    hat_c = drum_hat(g, False) * 0.28
    hat_o = drum_hat(g, True) * 0.22
    for st_idx in range(total_steps):
        pos = int(st_idx * step * SR)
        s16 = st_idx % 16
        if s16 in (0, 6, 10):
            add_at(mix, to_stereo(kick, 0.0), pos, wrap=True)
        if s16 in (4, 12):
            add_at(mix, to_stereo(rim, 0.15), pos, wrap=True)
        if s16 % 2 == 0:
            add_at(mix, to_stereo(hat_o if s16 == 14 else hat_c, -0.2), pos, wrap=True)

    mix = simple_reverb_wrap(mix, wet=0.16)
    mix = stereo_delay(mix, step * 3.0, step * 4.0, feedback=0.22, wet=0.14, wrap=True)
    return normalize_peak(soft_clip(mix, 1.08), -2.2)


def gen_mus_match() -> np.ndarray:
    """Energetic arcade-electro arena battle loop (130 BPM, 16 bars = 29.538s)."""
    g = rng(2001)
    bpm = 130.0
    beat = 60.0 / bpm
    step = beat / 4.0
    bars = 16
    total_steps = bars * 16
    n = int(round(bars * 4 * beat * SR))
    mix = np.zeros((n, 2))

    # 16-bar progression: A-section (Em C G D) x2, B-section (C D Em Bm | C D Em B7)
    prog = [
        (40, [64, 67, 71]), (36, [60, 64, 67]), (43, [62, 67, 71]), (38, [62, 66, 69]),
        (40, [64, 67, 71]), (36, [60, 64, 67]), (43, [62, 67, 71]), (38, [62, 66, 69]),
        (36, [60, 64, 67]), (38, [62, 66, 69]), (40, [64, 67, 71]), (47, [62, 66, 71]),
        (36, [60, 64, 67]), (38, [62, 66, 69]), (40, [64, 67, 71]), (47, [63, 66, 71]),
    ]

    # 1. Driving octave synth bass (8th-note pump)
    for bar in range(bars):
        root, _ = prog[bar]
        for s16 in range(0, 16, 2):
            m = root + (12 if s16 in (2, 6, 10, 14) else 0)
            pos = int((bar * 16 + s16) * step * SR)
            ln = int(step * 1.75 * SR)
            f = midi_to_hz(m)
            raw = polyblep_saw(f, ln) * 0.65 + np.sin(2.0 * math.pi * f * np.arange(ln) / SR) * 0.5
            filt = biquad_filter(raw, "lowpass", 680.0 if s16 % 4 == 0 else 950.0, order=2)
            env = adsr(ln, 0.004, 0.06, 0.45, 0.04)
            add_at(mix, to_stereo(filt * env * 0.46, 0.0), pos, wrap=True)

    # 2. Sparkling 16th-note chiptune arpeggio
    for bar in range(bars):
        _, triad = prog[bar]
        arp_seq = [triad[0], triad[1], triad[2], triad[1], triad[0] + 12, triad[2], triad[1], triad[2]]
        for s16 in range(16):
            m = arp_seq[s16 % len(arp_seq)]
            pos = int((bar * 16 + s16) * step * SR)
            ln = int(step * 0.85 * SR)
            f = midi_to_hz(m)
            sig = bandlimited_square(f, ln, harmonics=5) * adsr(ln, 0.003, 0.04, 0.28, 0.025)
            sig = biquad_filter(sig, "lowpass", 3200.0, order=2)
            pan = -0.45 if (s16 % 2 == 0) else 0.45
            add_at(mix, to_stereo(sig * 0.16, pan), pos, wrap=True)

    # 3. Catchy arcade lead melody
    lead_a = [
        (0, 76, 3), (3, 79, 3), (6, 83, 2), (8, 81, 2), (10, 79, 2), (12, 76, 4),
        (16, 72, 3), (19, 76, 3), (22, 79, 4), (26, 76, 2), (28, 79, 4),
        (32, 83, 3), (35, 81, 3), (38, 79, 2), (40, 76, 2), (42, 79, 2), (44, 74, 4),
        (48, 78, 3), (51, 76, 3), (54, 74, 4), (58, 71, 2), (60, 74, 4),
    ]
    lead_b = [
        (0, 84, 3), (3, 83, 3), (6, 79, 4), (10, 76, 2), (12, 79, 4),
        (16, 81, 3), (19, 79, 3), (22, 78, 4), (26, 74, 2), (28, 78, 4),
        (32, 83, 3), (35, 86, 3), (38, 84, 2), (40, 83, 2), (42, 79, 2), (44, 76, 4),
        (48, 78, 3), (51, 81, 3), (54, 83, 6), (60, 78, 4),
    ]
    all_lead = (
        lead_a
        + [(s + 64, m, d) for s, m, d in lead_a]
        + [(s + 128, m, d) for s, m, d in lead_b]
        + [(s + 192, m + (12 if s >= 48 else 0), d) for s, m, d in lead_b]
    )
    for st_idx, m, dur_st in all_lead:
        pos = int(st_idx * step * SR)
        ln = int(dur_st * step * 0.95 * SR)
        f = midi_to_hz(m)
        sig = polyblep_saw(f, ln) * 0.55 + bandlimited_square(f * 1.004, ln, 6) * 0.45
        sig = biquad_filter(sig, "lowpass", 4000.0, order=2)
        env = adsr(ln, 0.006, 0.06, 0.62, 0.05)
        add_at(mix, to_stereo(sig * env * 0.25, 0.12), pos, wrap=True)

    # 4. Punchy drums
    kick = drum_kick(1.05) * 0.65
    snare = drum_snare(g, 1.0) * 0.52
    hat_c = drum_hat(g, False) * 0.34
    hat_o = drum_hat(g, True) * 0.28
    for st_idx in range(total_steps):
        pos = int(st_idx * step * SR)
        s16 = st_idx % 16
        bar = st_idx // 16
        if s16 in (0, 6, 8) or (bar % 4 == 3 and s16 == 14):
            add_at(mix, to_stereo(kick, 0.0), pos, wrap=True)
        if s16 in (4, 12) or (bar % 4 == 3 and s16 == 15):
            add_at(mix, to_stereo(snare, 0.05), pos, wrap=True)
        if s16 % 2 == 0:
            add_at(mix, to_stereo(hat_o if s16 == 10 else hat_c, -0.25), pos, wrap=True)

    mix = stereo_delay(mix, step * 3.0, step * 2.0, feedback=0.22, wet=0.14, wrap=True)
    mix = simple_reverb_wrap(mix, wet=0.10)
    return normalize_peak(soft_clip(mix, 1.18), -2.0)


def gen_mus_sudden_death() -> np.ndarray:
    """High-intensity urgent Sudden Death loop (152 BPM, F# minor, 16 bars = 25.263s)."""
    g = rng(3001)
    bpm = 152.0
    beat = 60.0 / bpm
    step = beat / 4.0
    bars = 16
    total_steps = bars * 16
    n = int(round(bars * 4 * beat * SR))
    mix = np.zeros((n, 2))

    # Tense F# minor progression: F#m -> D -> E -> C#7 (escalating!)
    prog = [
        (42, [66, 69, 73]), (38, [62, 66, 69]), (40, [64, 68, 71]), (37, [61, 65, 68]),
        (42, [66, 69, 73]), (38, [62, 66, 69]), (40, [64, 68, 71]), (44, [68, 71, 74]),
    ] * 2

    # 1. Relentless 16th-note driving pulse bass
    for bar in range(bars):
        root, _ = prog[bar]
        for s16 in range(16):
            m = root + (12 if s16 % 4 == 2 else 0)
            pos = int((bar * 16 + s16) * step * SR)
            ln = int(step * 0.9 * SR)
            f = midi_to_hz(m)
            raw = polyblep_saw(f, ln) * 0.75 + bandlimited_square(f, ln, 5) * 0.35
            filt = biquad_filter(raw, "lowpass", 1150.0 if s16 % 4 == 0 else 780.0, order=2)
            env = adsr(ln, 0.002, 0.03, 0.4, 0.02)
            add_at(mix, to_stereo(filt * env * 0.44, 0.0), pos, wrap=True)

    # 2. Urgent high-energy tension ostinato (high-pass filtered saw arp)
    for bar in range(bars):
        _, triad = prog[bar]
        for s16 in range(16):
            m = triad[s16 % 3] + (12 if (s16 // 3) % 2 == 1 else 0)
            pos = int((bar * 16 + s16) * step * SR)
            ln = int(step * 0.75 * SR)
            f = midi_to_hz(m)
            sig = polyblep_saw(f, ln) * adsr(ln, 0.002, 0.03, 0.25, 0.02)
            sig = biquad_filter(sig, "bandpass", (900.0, 5200.0), order=2)
            pan = -0.5 if s16 % 2 == 0 else 0.5
            add_at(mix, to_stereo(sig * 0.20, pan), pos, wrap=True)

    # 3. Sharp urgent lead melody (bright, filtered, frantic)
    motif = [
        (0, 78, 2), (2, 81, 2), (4, 85, 2), (6, 81, 2), (8, 84, 2), (10, 81, 2), (12, 78, 4),
        (16, 74, 2), (18, 78, 2), (20, 81, 2), (22, 85, 2), (24, 81, 4), (28, 78, 4),
        (32, 80, 2), (34, 83, 2), (36, 88, 4), (40, 86, 2), (42, 83, 2), (44, 80, 4),
        (48, 85, 2), (50, 83, 2), (52, 80, 2), (54, 77, 2), (56, 80, 4), (60, 85, 4),
    ]
    for rep in range(4):
        shift = rep * 64
        oct_up = 12 if rep == 3 else 0
        for st_idx, m, dur_st in motif:
            pos = int((shift + st_idx) * step * SR)
            ln = int(dur_st * step * 0.9 * SR)
            f = midi_to_hz(m + oct_up)
            sig = polyblep_saw(f, ln) * 0.65 + bandlimited_square(f * 1.006, ln, 7) * 0.45
            sig = biquad_filter(sig, "bandpass", (500.0, 5600.0), order=2)
            env = adsr(ln, 0.004, 0.04, 0.65, 0.03)
            add_at(mix, to_stereo(sig * env * 0.24, -0.12 if rep % 2 == 0 else 0.12), pos, wrap=True)

    # 4. Frantic double-time drums
    kick = drum_kick(1.15) * 0.68
    snare = drum_snare(g, 1.25) * 0.56
    hat_c = drum_hat(g, False) * 0.36
    hat_o = drum_hat(g, True) * 0.30
    for st_idx in range(total_steps):
        pos = int(st_idx * step * SR)
        s16 = st_idx % 16
        if s16 in (0, 4, 8, 12) or (s16 == 14 and (st_idx // 16) % 2 == 1):
            add_at(mix, to_stereo(kick, 0.0), pos, wrap=True)
        if s16 in (4, 12) or (s16 == 15 and (st_idx // 16) % 4 == 3):
            add_at(mix, to_stereo(snare, 0.06), pos, wrap=True)
        # Constant 16th-note high energy hats
        add_at(mix, to_stereo(hat_o if s16 in (6, 14) else hat_c, -0.3 if s16 % 2 == 0 else 0.3), pos, wrap=True)

    mix = stereo_delay(mix, step * 2.0, step * 3.0, feedback=0.24, wet=0.14, wrap=True)
    return normalize_peak(soft_clip(mix, 1.25), -1.8)


# ---------------------------------------------------------------------------
# Export to OGG Vorbis
# ---------------------------------------------------------------------------

def _has_libvorbis() -> bool:
    res = subprocess.run(["ffmpeg", "-hide_banner", "-encoders"], capture_output=True, text=True)
    return "libvorbis" in res.stdout


USE_LIBVORBIS = _has_libvorbis()


def write_ogg(name: str, audio: np.ndarray, quality: float) -> tuple[float, int]:
    """Encode stereo float64 [-1, 1] array to OGG Vorbis via ffmpeg."""
    assert np.all(np.isfinite(audio)), f"Non-finite audio samples in {name}"
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out_path = OUT_DIR / f"{name}.ogg"
    pcm = np.clip(audio, -1.0, 1.0)
    pcm16 = (pcm * 32767.0).astype("<i2")

    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
        wav_path = tf.name
    try:
        with wave.open(wav_path, "wb") as wf:
            wf.setnchannels(2)
            wf.setsampwidth(2)
            wf.setframerate(SR)
            wf.writeframes(pcm16.tobytes())

        enc_args = (
            ["-c:a", "libvorbis", "-q:a", str(quality)]
            if USE_LIBVORBIS
            else ["-c:a", "vorbis", "-strict", "-2", "-q:a", str(quality)]
        )
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, *enc_args, str(out_path)],
            check=True,
        )
    finally:
        if os.path.exists(wav_path):
            os.unlink(wav_path)

    dur_sec = len(audio) / float(SR)
    size_bytes = out_path.stat().st_size
    return dur_sec, size_bytes


def main() -> None:
    sfx_items = [
        ("sfx_bomb_place", gen_bomb_place),
        ("sfx_fuse", gen_fuse_loop),
        ("sfx_explosion_a", lambda: gen_explosion(0)),
        ("sfx_explosion_b", lambda: gen_explosion(1)),
        ("sfx_crate_break", gen_crate_break),
        ("sfx_powerup_spawn", gen_powerup_spawn),
        ("sfx_powerup_collect", gen_powerup_collect),
        ("sfx_powerup_action", gen_powerup_action),
        ("sfx_powerup_bad", gen_powerup_bad),
        ("sfx_shield", gen_shield),
        ("sfx_kick", gen_kick),
        ("sfx_eliminate", gen_eliminate),
        ("sfx_countdown", gen_countdown),
        ("sfx_go", gen_go),
        ("sfx_sudden_death_warn", gen_sudden_death_warn),
        ("sfx_server_drop", gen_server_drop),
        ("sfx_round_win", gen_round_win),
        ("sfx_match_win", gen_match_win),
        ("sfx_ui_move", gen_ui_move),
        ("sfx_ui_select", gen_ui_select),
        ("sfx_ui_back", gen_ui_back),
        ("sfx_emoji_pop", gen_emoji_pop),
        ("sfx_net_join", gen_net_join),
        ("sfx_net_leave", gen_net_leave),
        ("sfx_net_ready", gen_net_ready),
        ("sfx_net_start", gen_net_start),
        ("sfx_net_lost", gen_net_lost),
        ("sfx_net_back", gen_net_back),
    ]
    music_items = [
        ("mus_menu", gen_mus_menu),
        ("mus_match", gen_mus_match),
        ("mus_sudden_death", gen_mus_sudden_death),
    ]

    total_sfx = 0
    total_mus = 0
    print(f"Generating audio into {OUT_DIR} ...")
    print(f"{'File':<28} {'Dur (s)':>8} {'Size (B)':>10} {'Size (KB)':>10}")
    print("-" * 60)

    for name, fn in sfx_items:
        dur, sz = write_ogg(name, fn(), quality=4)
        total_sfx += sz
        print(f"{name + '.ogg':<28} {dur:>8.2f} {sz:>10d} {sz / 1024:>10.1f}")
        if name.startswith("sfx_net_"):
            assert sz <= 15 * 1024, f"{name}.ogg exceeds 15 KB: {sz} bytes"

    for name, fn in music_items:
        dur, sz = write_ogg(name, fn(), quality=3)
        total_mus += sz
        print(f"{name + '.ogg':<28} {dur:>8.2f} {sz:>10d} {sz / 1024:>10.1f}")

    total_all = total_sfx + total_mus
    print("-" * 60)
    print(f"SFX total:   {total_sfx / 1024:.1f} KB ({total_sfx / (1024 * 1024):.2f} MB)")
    print(f"Music total: {total_mus / 1024:.1f} KB ({total_mus / (1024 * 1024):.2f} MB)  [limit <= 1.50 MB]")
    print(f"Grand total: {total_all / 1024:.1f} KB ({total_all / (1024 * 1024):.2f} MB)  [limit <= 1.30 MB]")

    assert total_mus <= 1.5 * 1024 * 1024, f"Music exceeds 1.5 MB: {total_mus}"
    assert total_all <= 1.3 * 1024 * 1024, f"Total audio exceeds 1.3 MB: {total_all}"


if __name__ == "__main__":
    main()
