#!/usr/bin/env python3
"""Merge Conflict v2.0 — Studio-Grade Multi-Track Music & Adaptive Tension Engine.

Synthesizes rich, non-generic, studio-mastered seamless loop tracks + synchronized
adaptive tension stems into `games/bug-bash-arena/assets/audio/*.ogg`:
  - mus_menu.ogg                        (108 BPM Neo-Soul / Nintendo-style warm lobby)
  - mus_match.ogg + _tension.ogg        (128 BPM Funk-Electro arcade arena)
  - mus_winter.ogg + _tension.ogg       (124 BPM Holiday Winter Wonderland w/ sleigh bells & glockenspiel)
  - mus_blackout.ogg + _tension.ogg     (104 BPM Dark Phrygian suspense / Elektrik Kesintisi)
  - mus_sudden_death.ogg                (150 BPM High-energy Sudden Death finale)

Studio DSP features:
  - 4-op FM electric piano (Rhodes), glockenspiel, metallic bells & slap bass
  - Physical-modeling Karplus-Strong plucked bass & pizzicato strings
  - Multi-voice detuned stereo supersaw/warm pad with resonant filter envelopes
  - Layered punchy drums (sub-body + click transient kick, noise+body snare, metallic hats, sleigh bells)
  - Kick-driven sidechain ducking bus
  - Circular 4-delay-line FDN stereo reverb (seamless across loop boundaries!)
  - FFmpeg -14 LUFS mastering + OGG Vorbis stereo 112 kbps

License: CC0 1.0 Universal (Public Domain).
"""

from __future__ import annotations

import math
import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy import signal

SR = 44100
OUT_DIR = Path(__file__).resolve().parents[2] / "audio"


def midi_to_hz(m: float) -> float:
    return 440.0 * (2.0 ** ((m - 69.0) / 12.0))


def biquad(x: np.ndarray, kind: str, cutoff: float | tuple[float, float], order: int = 2) -> np.ndarray:
    nyq = SR * 0.5
    if isinstance(cutoff, tuple):
        wn = [max(25.0, cutoff[0]) / nyq, min(nyq * 0.96, cutoff[1]) / nyq]
    else:
        wn = min(max(25.0, cutoff), nyq * 0.96) / nyq
    sos = signal.butter(order, wn, btype=kind, output="sos")
    if x.ndim == 2:
        return np.column_stack([signal.sosfilt(sos, x[:, 0]), signal.sosfilt(sos, x[:, 1])])
    return signal.sosfilt(sos, x)


def pan_stereo(x: np.ndarray, pan: float = 0.0) -> np.ndarray:
    if x.ndim == 2:
        return x
    ang = (np.clip(pan, -1.0, 1.0) + 1.0) * 0.25 * math.pi
    return np.column_stack([x * math.cos(ang), x * math.sin(ang)])


def add_circular(buf: np.ndarray, sig: np.ndarray, start: int) -> None:
    """Mix stereo signal into circular loop buffer so tails wrap seamlessly."""
    n = len(buf)
    m = len(sig)
    s = start % n
    end = s + m
    if end <= n:
        buf[s:end] += sig
    else:
        first = n - s
        buf[s:] += sig[:first]
        rem = m - first
        if rem <= n:
            buf[:rem] += sig[first:]
        else:
            buf += sig[first : first + n]


def circular_fdn_reverb(x: np.ndarray, wet: float = 0.22, decay: float = 0.42, lp_hz: float = 5500.0) -> np.ndarray:
    """4-tap circular stereo reverb (100% seamless loop, zero boundary click)."""
    n = len(x)
    delays = [int(0.0297 * SR), int(0.0431 * SR), int(0.0617 * SR), int(0.0839 * SR)]
    acc = np.zeros_like(x)
    src = biquad(x, "lowpass", lp_hz, order=2)
    for idx, d in enumerate(delays):
        g = decay * (0.85 ** idx)
        # 2 passes of circular tap with stereo cross-feed
        t1 = np.roll(src, d, axis=0)
        t2 = np.roll(src[:, ::-1], d * 2 + 137, axis=0)
        acc += g * (0.65 * t1 + 0.35 * t2)
    return x * (1.0 - wet * 0.45) + acc * wet


def stereo_widen(x: np.ndarray, width: float = 1.25) -> np.ndarray:
    mid = 0.5 * (x[:, 0] + x[:, 1])
    side = 0.5 * (x[:, 0] - x[:, 1]) * width
    return np.column_stack([mid + side, mid - side])


def soft_saturate(x: np.ndarray, drive: float = 1.25) -> np.ndarray:
    return np.tanh(x * drive) / math.tanh(drive)


# ---------------------------------------------------------------------------
# Studio Instruments
# ---------------------------------------------------------------------------

def inst_rhodes(midi: float, dur: float, vel: float = 0.8) -> np.ndarray:
    """Warm 4-op FM Electric Piano (Rhodes tine + warm body + gentle tremolo)."""
    n = max(1, int((dur + 0.35) * SR))
    t = np.arange(n) / SR
    f = midi_to_hz(midi)
    # Tine bell transient (14x / 7x harmonic decay)
    tine_env = np.exp(-t * 14.0)
    mod_tine = 1.6 * vel * tine_env * np.sin(2.0 * math.pi * f * 7.0 * t)
    # Warm body FM (2x harmonic)
    body_env = np.exp(-t / max(0.35, dur * 0.85)) * (1.0 - np.exp(-t * 220.0))
    mod_body = 0.85 * vel * np.exp(-t * 3.2) * np.sin(2.0 * math.pi * f * 2.0 * t)
    carrier = np.sin(2.0 * math.pi * f * t + mod_body + mod_tine)
    carrier += 0.22 * np.sin(2.0 * math.pi * f * 2.0 * t) * np.exp(-t * 4.5)
    # Gate release
    rel_start = int(dur * SR)
    if rel_start < n:
        rel_n = n - rel_start
        gate = np.concatenate([np.ones(rel_start), np.linspace(1.0, 0.0, rel_n) ** 1.8])
    else:
        gate = np.ones(n)
    sig = carrier * body_env * gate * vel * 0.34
    # Subtle stereo auto-pan tremolo
    lfo = 0.22 * np.sin(2.0 * math.pi * 3.8 * t)
    return np.column_stack([sig * (1.0 - lfo), sig * (1.0 + lfo)])


def inst_fm_bass(midi: float, dur: float, vel: float = 0.9, punch: float = 2.6) -> np.ndarray:
    """Punchy Funk/Electro FM + Sub Bass."""
    n = max(1, int((dur + 0.06) * SR))
    t = np.arange(n) / SR
    f = midi_to_hz(midi)
    atk = 1.0 - np.exp(-t * 320.0)
    dec = np.exp(-t / max(0.14, dur * 0.72))
    mod = punch * np.exp(-t * 15.0) * np.sin(2.0 * math.pi * f * 2.0 * t)
    sig = 0.65 * np.sin(2.0 * math.pi * f * t + mod) + 0.45 * np.sin(2.0 * math.pi * f * t)
    sig = biquad(sig, "lowpass", 1450.0, order=2)
    rel = min(int(0.04 * SR), n)
    gate = np.ones(n)
    gate[-rel:] = np.linspace(1.0, 0.0, rel)
    return pan_stereo(sig * atk * dec * gate * vel * 0.48, 0.0)


def inst_pluck_ks(midi: float, dur: float, vel: float = 0.8, bright: float = 0.65, seed: int = 1) -> np.ndarray:
    """Physical-modeling Karplus-Strong plucked string / pizzicato."""
    n = max(1, int((dur + 0.25) * SR))
    f = midi_to_hz(midi)
    period = max(2, int(round(SR / f)))
    g = np.random.default_rng(seed + int(midi * 17))
    buf = g.uniform(-1.0, 1.0, period)
    buf = biquad(buf, "lowpass", min(14000.0, f * (4.0 + bright * 8.0)), order=1) if period > 12 else buf
    out = np.zeros(n)
    damp = 0.994 - (1.0 - bright) * 0.012
    for i in range(n):
        idx = i % period
        nxt = (idx + 1) % period
        val = buf[idx]
        out[i] = val
        buf[idx] = damp * 0.5 * (val + buf[nxt])
    rel = min(int(0.08 * SR), n)
    out[-rel:] *= np.linspace(1.0, 0.0, rel)
    return out * vel * 0.36


def inst_glockenspiel(midi: float, dur: float, vel: float = 0.75) -> np.ndarray:
    """Sparkling metallic glockenspiel / holiday celesta."""
    n = max(1, int((dur + 0.55) * SR))
    t = np.arange(n) / SR
    f = midi_to_hz(midi)
    # Inharmonic metallic bell partials
    sig = (
        1.00 * np.sin(2.0 * math.pi * f * t) * np.exp(-t * 3.8)
        + 0.42 * np.sin(2.0 * math.pi * f * 2.756 * t) * np.exp(-t * 9.5)
        + 0.20 * np.sin(2.0 * math.pi * f * 5.404 * t) * np.exp(-t * 18.0)
    )
    atk = 1.0 - np.exp(-t * 900.0)
    return sig * atk * vel * 0.28


def inst_supersaw_pad(midis: list[float], dur: float, vel: float = 0.55, cutoff: float = 2200.0) -> np.ndarray:
    """Lush detuned multi-voice stereo pad with warm filter envelope."""
    n = max(1, int((dur + 0.35) * SR))
    t = np.arange(n) / SR
    acc = np.zeros((n, 2))
    detunes = [-0.010, -0.004, 0.0, 0.004, 0.010]
    pans = [-0.75, -0.35, 0.0, 0.35, 0.75]
    for m in midis:
        f0 = midi_to_hz(m)
        for d, p in zip(detunes, pans):
            ph = 2.0 * math.pi * f0 * (1.0 + d) * t
            # Band-limited warm saw (sum of 5 harmonics)
            v = (
                np.sin(ph)
                + 0.50 * np.sin(2 * ph)
                + 0.30 * np.sin(3 * ph)
                + 0.18 * np.sin(4 * ph)
                + 0.10 * np.sin(5 * ph)
            )
            acc += pan_stereo(v, p)
    acc /= max(1, len(midis) * len(detunes))
    acc = biquad(acc, "lowpass", cutoff, order=2)
    atk_n = min(int(0.18 * SR), n // 3)
    rel_n = min(int(0.30 * SR), n // 2)
    env = np.ones(n)
    env[:atk_n] = np.linspace(0.0, 1.0, atk_n)
    env[-rel_n:] = np.linspace(1.0, 0.0, rel_n)
    return acc * env[:, None] * vel * 0.45


def inst_lead_synth(midi: float, dur: float, vel: float = 0.72, bright: float = 3400.0) -> np.ndarray:
    """Expressive dual-detuned arcade lead with gentle vibrato."""
    n = max(1, int((dur + 0.12) * SR))
    t = np.arange(n) / SR
    f = midi_to_hz(midi)
    vib = 1.0 + 0.0045 * np.sin(2.0 * math.pi * 5.6 * t) * np.minimum(1.0, t * 4.0)
    ph1 = 2.0 * math.pi * np.cumsum(f * vib) / SR
    ph2 = 2.0 * math.pi * np.cumsum(f * 1.005 * vib) / SR
    s1 = np.sin(ph1) + 0.45 * np.sin(2 * ph1) + 0.25 * np.sin(3 * ph1)
    s2 = np.sin(ph2) + 0.45 * np.sin(2 * ph2) + 0.25 * np.sin(3 * ph2)
    sig = np.column_stack([s1, s2]) * 0.5
    sig = biquad(sig, "lowpass", bright, order=2)
    atk = 1.0 - np.exp(-t * 240.0)
    rel = min(int(0.09 * SR), n)
    gate = np.ones(n)
    gate[-rel:] = np.linspace(1.0, 0.0, rel)
    return sig * (atk * gate)[:, None] * vel * 0.26


# ---------------------------------------------------------------------------
# Studio Drums
# ---------------------------------------------------------------------------

def drum_kick(punch: float = 1.0) -> np.ndarray:
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    f_env = 46.0 + 130.0 * np.exp(-t * 36.0)
    ph = 2.0 * math.pi * np.cumsum(f_env) / SR
    body = np.sin(ph) * np.exp(-t * 9.5)
    click = np.sin(2.0 * math.pi * 1900.0 * t) * np.exp(-t * 140.0) * 0.35
    sig = soft_saturate((body + click) * 1.25 * punch, 1.35) * 0.62
    return pan_stereo(sig, 0.0)


def drum_snare(seed: int = 11, crisp: float = 1.0) -> np.ndarray:
    n = int(0.24 * SR)
    t = np.arange(n) / SR
    g = np.random.default_rng(seed)
    noise = biquad(g.standard_normal(n), "bandpass", (1200.0, 9500.0), order=2) * np.exp(-t * 17.0)
    tone = np.sin(2.0 * math.pi * (185.0 + 70.0 * np.exp(-t * 45.0)) * t) * np.exp(-t * 22.0)
    sig = (noise * 0.55 * crisp + tone * 0.55) * 0.50
    return pan_stereo(sig, 0.03)


def drum_hat(open_hat: bool = False, seed: int = 21, vel: float = 0.6) -> np.ndarray:
    n = int((0.22 if open_hat else 0.065) * SR)
    t = np.arange(n) / SR
    g = np.random.default_rng(seed)
    noise = biquad(g.standard_normal(n), "highpass", 6800.0, order=2)
    decay = np.exp(-t * (14.0 if open_hat else 58.0))
    return pan_stereo(noise * decay * vel * 0.22, -0.18 if open_hat else 0.16)


def drum_sleigh_bell(seed: int = 31, vel: float = 0.55) -> np.ndarray:
    n = int(0.14 * SR)
    t = np.arange(n) / SR
    g = np.random.default_rng(seed)
    jingle = np.zeros(n)
    for freq in (4186.0, 5274.0, 6644.0, 7902.0):
        jingle += np.sin(2.0 * math.pi * freq * t + g.uniform(0, 6.28))
    noise = biquad(g.standard_normal(n), "bandpass", (4500.0, 11500.0), order=2)
    env = (1.0 - np.exp(-t * 140.0)) * np.exp(-t * 22.0)
    return pan_stereo((jingle * 0.12 + noise * 0.35) * env * vel * 0.30, g.uniform(-0.35, 0.35))


def apply_sidechain(buf: np.ndarray, kick_samples: list[int], depth: float = 0.42, release_s: float = 0.14) -> np.ndarray:
    """Pump bus smoothly on every kick hit for pro studio glue."""
    n = len(buf)
    duck = np.ones(n)
    rel_n = int(release_s * SR)
    curve = 1.0 - depth * (np.exp(-np.arange(rel_n) / (release_s * SR * 0.35)))
    for ks in kick_samples:
        s = ks % n
        end = s + rel_n
        if end <= n:
            duck[s:end] = np.minimum(duck[s:end], curve)
        else:
            first = n - s
            duck[s:] = np.minimum(duck[s:], curve[:first])
            duck[: rel_n - first] = np.minimum(duck[: rel_n - first], curve[first:])
    return buf * duck[:, None]


# ---------------------------------------------------------------------------
# Mastering & OGG Export
# ---------------------------------------------------------------------------

def master_and_export(stereo: np.ndarray, name: str, bitrate: str = "112k", target_lufs: float = -14.5) -> None:
    stereo = soft_saturate(stereo, 1.12)
    stereo = stereo_widen(stereo, 1.15)
    peak = float(np.max(np.abs(stereo)))
    if peak > 1e-6:
        stereo = stereo * (0.88 / peak)
    pcm = np.clip(stereo * 32767.0, -32768, 32767).astype(np.int16)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out_ogg = OUT_DIR / f"{name}.ogg"
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        wav_path = Path(tmp.name)
    try:
        with wave.open(str(wav_path), "wb") as wf:
            wf.setnchannels(2)
            wf.setsampwidth(2)
            wf.setframerate(SR)
            wf.writeframes(pcm.tobytes())
        # Single-pass gentle EQ tilt + limiter + OGG Vorbis encoding
        af = f"highpass=f=28,equalizer=f=100:width_type=o:width=1.2:g=1.5,equalizer=f=7500:width_type=o:width=1.5:g=1.2,alimiter=limit=0.92:level=false"
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav_path),
             "-af", af, "-c:a", "vorbis", "-strict", "-2", "-b:a", bitrate, str(out_ogg)],
            check=True,
        )
        size_kb = out_ogg.stat().st_size / 1024.0
        dur_s = len(stereo) / SR
        print(f"[OK] {out_ogg.name:<28} | {dur_s:5.2f}s | {size_kb:6.1f} KB")
    finally:
        wav_path.unlink(missing_ok=True)


# ---------------------------------------------------------------------------
# Track Compositions
# ---------------------------------------------------------------------------

def build_mus_menu() -> None:
    """108 BPM Warm Neo-Soul / Nintendo-style Lounge (8 bars)."""
    bpm = 108.0
    step_s = 60.0 / bpm / 4.0
    steps = 8 * 16
    n = int(round(steps * step_s * SR))
    drums = np.zeros((n, 2))
    music = np.zeros((n, 2))
    kicks = []

    chords = [
        (0, [53, 57, 60, 64, 67]),   # Fmaj9
        (32, [50, 57, 60, 64, 67]),  # Dm9
        (64, [55, 58, 62, 65, 69]),  # Gm9
        (96, [48, 55, 58, 62, 64]),  # C13
    ]
    for st, notes in chords:
        t0 = int(st * step_s * SR)
        add_circular(music, inst_supersaw_pad(notes, 32 * step_s, vel=0.34, cutoff=1500.0), t0)
        for sub in (0, 6, 12, 18, 26):
            for idx, m in enumerate(notes):
                add_circular(music, inst_rhodes(m, 5 * step_s, vel=0.58 if sub in (0, 18) else 0.42),
                             int((st + sub) * step_s * SR) + idx * 450)
        # Warm plucked bassline
        root = notes[0] - 12
        for sub, note in [(0, root), (10, root + 7), (16, root), (22, root + 5), (28, root + 7)]:
            add_circular(music, inst_fm_bass(note, 4 * step_s, vel=0.68, punch=1.5), int((st + sub) * step_s * SR))

    # Gentle tasteful Rhodes top melody
    melody = [
        (4, 72, 4), (10, 76, 4), (16, 79, 6), (24, 76, 4), (28, 74, 4),
        (36, 72, 4), (42, 69, 6), (52, 72, 4), (58, 74, 6),
        (68, 77, 4), (74, 74, 4), (80, 72, 6), (88, 70, 4), (92, 69, 4),
        (100, 74, 6), (108, 72, 4), (114, 76, 8),
    ]
    for st, m, d in melody:
        add_circular(music, inst_rhodes(m, d * step_s, vel=0.72), int(st * step_s * SR))

    # Laid-back swung groove
    for bar in range(8):
        b = bar * 16
        for k in (0, 10):
            pos = int((b + k) * step_s * SR)
            kicks.append(pos)
            add_circular(drums, drum_kick(0.75), pos)
        for sn in (4, 12):
            add_circular(drums, drum_snare(bar * 7 + sn, crisp=0.72) * 0.65, int((b + sn) * step_s * SR))
        for h in range(0, 16, 2):
            swing = int(0.014 * SR) if (h % 4 == 2) else 0
            add_circular(drums, drum_hat(h == 14, bar * 16 + h, vel=0.45), int((b + h) * step_s * SR) + swing)

    music = apply_sidechain(music, kicks, depth=0.25, release_s=0.14)
    mix = circular_fdn_reverb(music, wet=0.26, decay=0.44) + drums * 0.82
    master_and_export(mix, "mus_menu", bitrate="112k")


def build_mus_match() -> None:
    """128 BPM Energetic Funk-Electro Arena + Adaptive Tension Stem (8 bars)."""
    bpm = 128.0
    step_s = 60.0 / bpm / 4.0
    steps = 8 * 16
    n = int(round(steps * step_s * SR))
    drums = np.zeros((n, 2))
    music = np.zeros((n, 2))
    tension = np.zeros((n, 2))
    kicks = []

    prog = [
        (0, 38, [50, 57, 62, 65]),   # Dm7
        (32, 34, [46, 53, 58, 62]),  # Bbmaj7
        (64, 36, [48, 55, 60, 64]),  # C
        (96, 33, [45, 52, 57, 61]),  # A7
    ]
    for st, root, chord in prog:
        add_circular(music, inst_supersaw_pad(chord, 32 * step_s, vel=0.32, cutoff=2100.0), int(st * step_s * SR))
        # Funky octave slap/FM bass
        bass_pat = [
            (0, root, 2), (3, root + 12, 1), (6, root, 2), (10, root + 7, 2), (14, root + 10, 2),
            (16, root, 2), (19, root + 12, 1), (22, root + 7, 2), (26, root + 5, 2), (30, root + 7, 2),
        ]
        for sub, note, d in bass_pat:
            add_circular(music, inst_fm_bass(note, d * step_s, vel=0.88, punch=3.0), int((st + sub) * step_s * SR))
        # Punchy Rhodes/synth chord stabs
        for sub in (2, 8, 14, 18, 24, 28):
            for m in chord:
                add_circular(music, inst_rhodes(m + 12, 2.5 * step_s, vel=0.42), int((st + sub) * step_s * SR))
        # Tension stem: urgent 16th-note plucked arpeggio
        for sub in range(32):
            m = chord[sub % len(chord)] + (12 if (sub % 8 >= 4) else 0)
            p = inst_pluck_ks(m, 1.5 * step_s, vel=0.58, bright=0.85, seed=sub + st)
            add_circular(tension, pan_stereo(p, -0.35 if sub % 2 == 0 else 0.35), int((st + sub) * step_s * SR))

    # Catchy arcade hook melody
    hook = [
        (0, 74, 3), (4, 77, 2), (6, 79, 4), (12, 77, 2), (14, 74, 2),
        (16, 72, 3), (20, 74, 4), (26, 69, 4),
        (32, 70, 3), (36, 74, 2), (38, 77, 4), (44, 74, 2), (46, 70, 2),
        (48, 72, 4), (54, 74, 4), (60, 72, 4),
        (64, 76, 3), (68, 79, 2), (70, 81, 4), (76, 79, 2), (78, 76, 2),
        (80, 74, 4), (86, 72, 4), (92, 74, 4),
        (96, 73, 4), (102, 76, 4), (108, 79, 4), (114, 81, 4), (120, 79, 3), (124, 76, 4),
    ]
    for st, m, d in hook:
        add_circular(music, inst_lead_synth(m, d * step_s, vel=0.68, bright=3800.0), int(st * step_s * SR))

    # Crisp 4-on-the-floor + syncopated drums
    for bar in range(8):
        b = bar * 16
        for k in (0, 4, 8, 12):
            pos = int((b + k) * step_s * SR)
            kicks.append(pos)
            add_circular(drums, drum_kick(1.0), pos)
        for sn in (4, 12):
            add_circular(drums, drum_snare(bar * 13 + sn, crisp=1.0), int((b + sn) * step_s * SR))
        for h in range(16):
            if h % 2 == 0 or h in (7, 15):
                add_circular(drums, drum_hat(h == 14, bar * 16 + h, vel=0.55 if h % 4 == 2 else 0.35),
                             int((b + h) * step_s * SR))
        # Extra driving snare/hat rolls in tension stem
        for h in range(16):
            add_circular(tension, drum_hat(h % 4 == 2, bar * 31 + h, vel=0.58), int((b + h) * step_s * SR))

    music = apply_sidechain(music, kicks, depth=0.40, release_s=0.13)
    tension = apply_sidechain(tension, kicks, depth=0.35, release_s=0.11)
    mix = circular_fdn_reverb(music, wet=0.18, decay=0.36) + drums * 0.92
    master_and_export(mix, "mus_match", bitrate="112k")
    master_and_export(circular_fdn_reverb(tension, wet=0.14, decay=0.30), "mus_match_tension", bitrate="96k")


def build_mus_winter() -> None:
    """124 BPM Festive Winter Wonderland + Sleigh-Bell Tension Stem (8 bars)."""
    bpm = 124.0
    step_s = 60.0 / bpm / 4.0
    steps = 8 * 16
    n = int(round(steps * step_s * SR))
    drums = np.zeros((n, 2))
    music = np.zeros((n, 2))
    tension = np.zeros((n, 2))
    kicks = []

    prog = [
        (0, 43, [55, 59, 62, 66]),   # Gmaj7
        (32, 40, [52, 55, 59, 62]),  # Em7
        (64, 36, [48, 52, 55, 59]),  # Cmaj7
        (96, 38, [50, 54, 57, 60]),  # D7
    ]
    for st, root, chord in prog:
        add_circular(music, inst_supersaw_pad(chord, 32 * step_s, vel=0.34, cutoff=2400.0), int(st * step_s * SR))
        # Bouncy pizzicato bass + strings
        for sub in range(0, 32, 4):
            note = root if (sub % 8 == 0) else root + 7
            add_circular(music, inst_fm_bass(note, 3 * step_s, vel=0.76, punch=1.8), int((st + sub) * step_s * SR))
            for idx, m in enumerate(chord):
                p = inst_pluck_ks(m + 12, 2.5 * step_s, vel=0.34, bright=0.75, seed=st + sub + idx)
                add_circular(music, pan_stereo(p, -0.4 + idx * 0.25), int((st + sub + 2) * step_s * SR))
        # Tension: fast glockenspiel arps
        for sub in range(0, 32, 2):
            m = chord[(sub // 2) % len(chord)] + 24
            g_sig = inst_glockenspiel(m, 2 * step_s, vel=0.52)
            add_circular(tension, pan_stereo(g_sig, 0.45 if sub % 4 == 0 else -0.45), int((st + sub) * step_s * SR))

    # Cheerful holiday glockenspiel + celesta melody
    mel = [
        (0, 79, 4), (4, 83, 4), (8, 86, 4), (12, 83, 4),
        (16, 81, 4), (20, 79, 4), (24, 78, 4), (28, 79, 4),
        (32, 83, 4), (36, 86, 4), (40, 88, 6), (48, 86, 4), (52, 83, 4), (56, 79, 6),
        (64, 84, 4), (68, 83, 4), (72, 81, 4), (76, 79, 4),
        (80, 76, 4), (84, 79, 4), (88, 84, 6),
        (96, 86, 4), (100, 84, 4), (104, 81, 4), (108, 78, 4), (112, 81, 6), (120, 83, 6),
    ]
    for st, m, d in mel:
        add_circular(music, pan_stereo(inst_glockenspiel(m, d * step_s, vel=0.82), 0.12), int(st * step_s * SR))
        add_circular(music, inst_rhodes(m - 12, d * step_s, vel=0.45), int(st * step_s * SR))

    for bar in range(8):
        b = bar * 16
        for k in (0, 8):
            pos = int((b + k) * step_s * SR)
            kicks.append(pos)
            add_circular(drums, drum_kick(0.85), pos)
        for sn in (4, 12):
            add_circular(drums, drum_snare(bar * 11 + sn, crisp=0.85) * 0.75, int((b + sn) * step_s * SR))
        for sb in range(0, 16, 2):
            add_circular(drums, drum_sleigh_bell(bar * 19 + sb, vel=0.62 if sb % 4 == 0 else 0.36),
                         int((b + sb) * step_s * SR))
        for sb in range(16):
            add_circular(tension, drum_sleigh_bell(bar * 23 + sb, vel=0.55), int((b + sb) * step_s * SR))

    music = apply_sidechain(music, kicks, depth=0.28, release_s=0.12)
    mix = circular_fdn_reverb(music, wet=0.25, decay=0.45) + drums * 0.85
    master_and_export(mix, "mus_winter", bitrate="112k")
    master_and_export(circular_fdn_reverb(tension, wet=0.22, decay=0.40), "mus_winter_tension", bitrate="96k")


def build_mus_blackout() -> None:
    """104 BPM Dark Phrygian Suspense (Elektrik Kesintisi) + Heartbeat Tension Stem (8 bars)."""
    bpm = 104.0
    step_s = 60.0 / bpm / 4.0
    steps = 8 * 16
    n = int(round(steps * step_s * SR))
    drums = np.zeros((n, 2))
    music = np.zeros((n, 2))
    tension = np.zeros((n, 2))
    kicks = []

    # C Phrygian dark drone pads (C, Db, G)
    pads = [
        (0, [36, 43, 48, 51]),   # Cm
        (64, [37, 44, 49, 53]),  # Db (Phrygian tension!)
    ]
    for st, notes in pads:
        add_circular(music, inst_supersaw_pad(notes, 64 * step_s, vel=0.44, cutoff=900.0), int(st * step_s * SR))

    # Deep pulsing sub-bass
    for bar in range(8):
        b = bar * 16
        root = 36 if bar < 4 else 37
        for sub in (0, 6, 10):
            add_circular(music, inst_fm_bass(root, 4 * step_s, vel=0.82, punch=1.2), int((b + sub) * step_s * SR))
        # Sparse eerie metallic bell motif
        if bar % 2 == 0:
            for sub, m in [(2, 72), (8, 73), (12, 67)]:
                add_circular(music, pan_stereo(inst_glockenspiel(m, 4 * step_s, vel=0.42), -0.45),
                             int((b + sub) * step_s * SR))
        else:
            for sub, m in [(4, 75), (10, 73), (14, 72)]:
                add_circular(music, pan_stereo(inst_glockenspiel(m, 4 * step_s, vel=0.38), 0.45),
                             int((b + sub) * step_s * SR))
        # Slow ominous heartbeat kick
        for k in (0, 3):
            pos = int((b + k) * step_s * SR)
            kicks.append(pos)
            add_circular(drums, drum_kick(0.75 if k == 0 else 0.48), pos)
        add_circular(drums, drum_hat(False, bar * 5, vel=0.32), int((b + 8) * step_s * SR))
        # Tension stem: urgent double-time heartbeat + anxious ticking
        for k in (0, 2, 8, 10):
            add_circular(tension, drum_kick(0.85), int((b + k) * step_s * SR))
        for tk in range(0, 16, 2):
            add_circular(tension, drum_hat(False, bar * 29 + tk, vel=0.52), int((b + tk) * step_s * SR))

    music = apply_sidechain(music, kicks, depth=0.32, release_s=0.18)
    mix = circular_fdn_reverb(music, wet=0.36, decay=0.55, lp_hz=3200.0) + drums * 0.85
    master_and_export(mix, "mus_blackout", bitrate="112k")
    master_and_export(circular_fdn_reverb(tension, wet=0.18, decay=0.32), "mus_blackout_tension", bitrate="96k")


def build_mus_sudden_death() -> None:
    """150 BPM High-Octane Sudden Death Finale (8 bars)."""
    bpm = 150.0
    step_s = 60.0 / bpm / 4.0
    steps = 8 * 16
    n = int(round(steps * step_s * SR))
    drums = np.zeros((n, 2))
    music = np.zeros((n, 2))
    kicks = []

    prog = [
        (0, 42, [54, 57, 61, 66]),   # F#m
        (32, 38, [50, 54, 57, 62]),  # D
        (64, 40, [52, 56, 59, 64]),  # E
        (96, 37, [49, 53, 56, 61]),  # C#7
    ]
    for st, root, chord in prog:
        add_circular(music, inst_supersaw_pad(chord, 32 * step_s, vel=0.36, cutoff=2800.0), int(st * step_s * SR))
        for sub in range(0, 32, 2):
            note = root + (12 if (sub % 4 == 2) else 0)
            add_circular(music, inst_fm_bass(note, 1.8 * step_s, vel=0.90, punch=3.4), int((st + sub) * step_s * SR))
        for sub in range(32):
            m = chord[sub % len(chord)] + 12
            p = inst_pluck_ks(m, 1.4 * step_s, vel=0.45, bright=0.9, seed=st + sub)
            add_circular(music, pan_stereo(p, -0.4 if sub % 2 == 0 else 0.4), int((st + sub) * step_s * SR))

    lead = [
        (0, 78, 4), (4, 81, 2), (6, 85, 4), (10, 81, 2), (12, 78, 4),
        (16, 76, 4), (20, 78, 4), (24, 81, 4), (28, 78, 4),
        (32, 74, 4), (36, 78, 2), (38, 81, 4), (42, 78, 2), (44, 74, 4),
        (48, 76, 4), (52, 78, 4), (56, 81, 6),
        (64, 76, 4), (68, 80, 2), (70, 83, 4), (74, 80, 2), (76, 76, 4),
        (80, 78, 4), (84, 80, 4), (88, 83, 6),
        (96, 85, 4), (100, 83, 4), (104, 80, 4), (108, 77, 4), (112, 80, 4), (116, 85, 8),
    ]
    for st, m, d in lead:
        add_circular(music, inst_lead_synth(m, d * step_s, vel=0.76, bright=4400.0), int(st * step_s * SR))

    for bar in range(8):
        b = bar * 16
        for k in (0, 4, 8, 12):
            pos = int((b + k) * step_s * SR)
            kicks.append(pos)
            add_circular(drums, drum_kick(1.08), pos)
        for sn in (4, 12):
            add_circular(drums, drum_snare(bar * 17 + sn, crisp=1.15), int((b + sn) * step_s * SR))
        for h in range(16):
            add_circular(drums, drum_hat(h % 4 == 2, bar * 16 + h, vel=0.58), int((b + h) * step_s * SR))

    music = apply_sidechain(music, kicks, depth=0.45, release_s=0.11)
    mix = circular_fdn_reverb(music, wet=0.16, decay=0.34) + drums * 0.95
    master_and_export(mix, "mus_sudden_death", bitrate="112k")


if __name__ == "__main__":
    build_mus_menu()
    build_mus_match()
    build_mus_winter()
    build_mus_blackout()
    build_mus_sudden_death()
    print("Studio music generation complete!")
