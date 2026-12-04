#!/usr/bin/env python3
"""End-to-end test for the gdg-games online lobby server (NETWORK.md v1).

Uses ONLY Python 3 standard library (no external WebSocket packages).
Supports both local `wrangler dev` (default) and live HTTPS/WSS via `--url`.

Runs 2 mock clients through:
  1. GET /api/health & static site check
  2. POST /api/lobbies (private + password + listed:false)
  3. GET /api/lobbies (unlisted absent) & GET /api/lobbies/:id (present)
  4. Host joins with host_key
  5. Guest rejected on wrong password (err: bad_password)
  6. Guest joins with correct password
  7. Guest disconnects and rejoins with invite code
  8. Ping/pong exchange -> ping_ms > 0
  9. Emoji broadcast
 10. Match start + 100 frames of in/fr exchange (strict order, submitted cmds, null rule, late input discard)
 11. Clean bye disconnect
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import select
import socket
import ssl
import struct
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

USER_AGENT = (
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
    "AppleWebKit/537.36 (KHTML, like Gecko) "
    "Chrome/131.0.0.0 Safari/537.36"
)


class SimpleWSClient:
    """Minimal RFC 6455 WebSocket client over TCP/TLS using Python stdlib only."""

    def __init__(
        self,
        host: str,
        port: int,
        path_and_query: str,
        *,
        use_tls: bool = False,
        origin: str = "",
        timeout: float = 8.0,
    ) -> None:
        raw_sock = socket.create_connection((host, port), timeout=timeout)
        if use_tls:
            ctx = ssl.create_default_context()
            for ca_path in (
                "/etc/ssl/cert.pem",
                "/opt/homebrew/etc/openssl@3/cert.pem",
                "/etc/ssl/certs/ca-certificates.crt",
            ):
                if os.path.exists(ca_path):
                    try:
                        ctx.load_verify_locations(cafile=ca_path)
                    except ssl.SSLError:
                        pass
            self.sock: socket.socket = ctx.wrap_socket(raw_sock, server_hostname=host)
        else:
            self.sock = raw_sock
        self.sock.settimeout(timeout)
        self.buf = bytearray()
        self.closed = False
        self.close_code: int | None = None

        default_port = 443 if use_tls else 80
        host_header = host if port == default_port else f"{host}:{port}"
        key = base64.b64encode(os.urandom(16)).decode("ascii")
        lines = [
            f"GET {path_and_query} HTTP/1.1",
            f"Host: {host_header}",
            f"User-Agent: {USER_AGENT}",
            "Upgrade: websocket",
            "Connection: Upgrade",
            f"Sec-WebSocket-Key: {key}",
            "Sec-WebSocket-Version: 13",
        ]
        if origin:
            lines.append(f"Origin: {origin}")
        req = "\r\n".join(lines) + "\r\n\r\n"
        self.sock.sendall(req.encode("ascii"))

        header_data = bytearray()
        while b"\r\n\r\n" not in header_data:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise RuntimeError("Socket closed during WebSocket handshake")
            header_data.extend(chunk)

        sep = header_data.index(b"\r\n\r\n")
        headers_raw = header_data[:sep].decode("iso-8859-1")
        self.buf.extend(header_data[sep + 4 :])

        status_line = headers_raw.split("\r\n", 1)[0]
        if "101" not in status_line:
            raise RuntimeError(f"Expected HTTP 101, got: {status_line}")

        expected_accept = base64.b64encode(
            hashlib.sha1((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode("ascii")).digest()
        ).decode("ascii")
        if expected_accept not in headers_raw:
            raise RuntimeError("Invalid Sec-WebSocket-Accept header")

    def has_buffered_data(self) -> bool:
        if self.buf:
            return True
        if isinstance(self.sock, ssl.SSLSocket) and self.sock.pending() > 0:
            return True
        return False

    def _send_frame(self, opcode: int, payload: bytes) -> None:
        mask = os.urandom(4)
        header = bytearray([0x80 | opcode])
        length = len(payload)
        if length < 126:
            header.append(0x80 | length)
        elif length < 65536:
            header.append(0x80 | 126)
            header.extend(struct.pack("!H", length))
        else:
            header.append(0x80 | 127)
            header.extend(struct.pack("!Q", length))
        header.extend(mask)
        masked = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
        self.sock.sendall(bytes(header) + masked)

    def send_json(self, obj: dict) -> None:
        data = json.dumps(obj, separators=(",", ":")).encode("utf-8")
        self._send_frame(0x1, data)

    def _read_exact(self, n: int, deadline: float) -> bytes:
        while len(self.buf) < n:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError("Timed out reading WebSocket frame")
            if not (isinstance(self.sock, ssl.SSLSocket) and self.sock.pending() > 0):
                ready, _, _ = select.select([self.sock], [], [], remaining)
                if not ready:
                    raise TimeoutError("Timed out waiting for socket data")
            chunk = self.sock.recv(4096)
            if not chunk:
                self.closed = True
                raise EOFError("WebSocket closed by peer")
            self.buf.extend(chunk)
        out = bytes(self.buf[:n])
        del self.buf[:n]
        return out

    def recv_json(self, timeout: float = 5.0) -> dict | None:
        """Receive next JSON text message; returns None if socket closed cleanly."""
        deadline = time.monotonic() + timeout
        while True:
            try:
                head = self._read_exact(2, deadline)
            except EOFError:
                return None

            opcode = head[0] & 0x0F
            masked = (head[1] & 0x80) != 0
            length = head[1] & 0x7F
            if length == 126:
                length = struct.unpack("!H", self._read_exact(2, deadline))[0]
            elif length == 127:
                length = struct.unpack("!Q", self._read_exact(8, deadline))[0]

            mask = self._read_exact(4, deadline) if masked else b""
            payload = self._read_exact(length, deadline) if length else b""
            if masked:
                payload = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))

            if opcode == 0x1:  # text
                return json.loads(payload.decode("utf-8"))
            if opcode == 0x8:  # close
                self.closed = True
                if len(payload) >= 2:
                    self.close_code = struct.unpack("!H", payload[:2])[0]
                return None
            if opcode == 0x9:  # ping -> pong
                self._send_frame(0xA, payload)
                continue
            if opcode == 0xA:  # pong
                continue

    def close(self) -> None:
        if not self.closed:
            try:
                self._send_frame(0x8, struct.pack("!H", 1000))
            except OSError:
                pass
            self.closed = True
        try:
            self.sock.close()
        except OSError:
            pass


_NO_PROXY_OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))
_DEFAULT_OPENER = urllib.request.build_opener()


def _opener_for(base_url: str) -> urllib.request.OpenerDirector:
    host = urllib.parse.urlparse(base_url).hostname or ""
    if host in ("127.0.0.1", "localhost", "::1"):
        return _NO_PROXY_OPENER
    return _DEFAULT_OPENER


def _base_headers(base_url: str) -> dict[str, str]:
    parsed = urllib.parse.urlparse(base_url)
    origin = f"{parsed.scheme}://{parsed.netloc}"
    return {
        "User-Agent": USER_AGENT,
        "Origin": origin,
        "Accept": "application/json, text/html;q=0.9, */*;q=0.8",
    }


def http_json(base_url: str, method: str, path: str, body: dict | None = None) -> tuple[int, dict]:
    data = json.dumps(body).encode("utf-8") if body is not None else None
    headers = _base_headers(base_url)
    if data is not None:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(base_url + path, data=data, headers=headers, method=method)
    opener = _opener_for(base_url)
    try:
        with opener.open(req, timeout=10.0) as resp:
            return resp.status, json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        raw = e.read().decode("utf-8", errors="replace")
        try:
            return e.code, json.loads(raw)
        except json.JSONDecodeError:
            return e.code, {"raw": raw}


def wait_for_health(base_url: str, timeout: float = 30.0) -> dict:
    deadline = time.monotonic() + timeout
    last_err = None
    while time.monotonic() < deadline:
        try:
            status, body = http_json(base_url, "GET", "/api/health")
            if status == 200 and body.get("ok") is True:
                return body
            last_err = f"HTTP {status}: {body}"
        except Exception as e:
            last_err = e
        time.sleep(0.3)
    raise RuntimeError(f"Server did not become healthy at {base_url}: {last_err}")


def recv_until(ws: SimpleWSClient, predicate, auto_pong: bool = True, timeout: float = 8.0) -> dict:
    deadline = time.monotonic() + timeout
    while True:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError("Timed out waiting for expected WS message")
        msg = ws.recv_json(timeout=remaining)
        if msg is None:
            raise RuntimeError(f"WebSocket closed unexpectedly (code={ws.close_code})")
        if auto_pong and msg.get("t") == "ping":
            ws.send_json({"t": "pong", "n": msg["n"]})
        if predicate(msg):
            return msg


def run_e2e(base_url: str) -> None:
    parsed = urllib.parse.urlparse(base_url)
    use_tls = parsed.scheme == "https"
    host = parsed.hostname or "127.0.0.1"
    port = parsed.port or (443 if use_tls else 80)
    origin = f"{parsed.scheme}://{parsed.netloc}"

    # 1. Health, Origin 403 enforcement & static asset check
    health = wait_for_health(base_url)
    assert health["ok"] is True and health.get("version"), f"Bad health: {health}"

    # Disallowed Origin must receive HTTP 403
    evil_headers = {**_base_headers(base_url), "Origin": "https://evil.example.com"}
    evil_req = urllib.request.Request(base_url + "/api/lobbies", headers=evil_headers, method="GET")
    try:
        with _opener_for(base_url).open(evil_req, timeout=10.0) as resp:
            raise AssertionError(f"Expected 403 for disallowed Origin, got {resp.status}")
    except urllib.error.HTTPError as e:
        assert e.code == 403, f"Expected 403 for disallowed Origin, got {e.code}"
    print("[OK] Disallowed Origin rejected with HTTP 403")

    static_req = urllib.request.Request(base_url + "/", headers=_base_headers(base_url), method="GET")
    with _opener_for(base_url).open(static_req, timeout=10.0) as resp:
        assert resp.status == 200, f"Static / returned {resp.status}"
        html = resp.read().decode("utf-8", errors="ignore")
        assert "<html" in html.lower(), "Static / did not return HTML"
    print(f"[OK] /api/health ({health['version']}) and static site /")

    # 2. Create private password-protected UNLISTED lobby (does not pollute live list)
    status, created = http_json(
        base_url,
        "POST",
        "/api/lobbies",
        {
            "name": "E2E Arena",
            "visibility": "private",
            "password": "secret-pass",
            "listed": False,
            "max_players": 4,
            "arena": "hackathon",
            "fill_bots": True,
        },
    )
    assert status == 201, f"Create lobby failed: {status} {created}"
    lobby_id = created["id"]
    invite_code = created["invite_code"]
    host_key = created["host_key"]
    assert f"?join={lobby_id}&invite={invite_code}" in created["invite_url"]
    print(f"[OK] Created unlisted lobby {lobby_id}")

    # 3. Verify GET /api/lobbies omits unlisted lobby, and GET /api/lobbies/:id returns it
    status, listing = http_json(base_url, "GET", "/api/lobbies")
    assert status == 200
    assert not any(l["id"] == lobby_id for l in listing["lobbies"]), "Unlisted lobby should not appear in /api/lobbies"

    status, detail = http_json(base_url, "GET", f"/api/lobbies/{lobby_id}")
    assert status == 200 and detail["id"] == lobby_id and detail["has_password"] is True
    print("[OK] Unlisted lobby hidden from /api/lobbies and accessible at /api/lobbies/:id")

    # 4. Host connects using first-message `auth` (no secrets in query string)
    q_host = urllib.parse.urlencode({"client_id": "host-uuid-1", "name": "HostPlayer", "v": "1"})
    ws_host = SimpleWSClient(
        host, port, f"/api/lobbies/{lobby_id}/ws?{q_host}", use_tls=use_tls, origin=origin
    )
    try:
        ws_host.send_json({"t": "auth", "host_key": host_key})
        welcome_host = recv_until(ws_host, lambda m: m.get("t") == "welcome")
        assert welcome_host["you"]["slot"] == 0
        assert welcome_host["you"]["host"] is True
        assert welcome_host["lobby"].get("invite_url") == created["invite_url"]
        print("[OK] Host joined slot 0 via WS auth message")

        # 4a. Host sets a valid PNG avatar (and tests invalid MIME + 10s rate limit)
        sample_png_b64 = base64.b64encode(
            b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00"
        ).decode("ascii")
        # Invalid MIME (non-image) rejected with err: bad_msg
        ws_host.send_json({"t": "avatar", "data": base64.b64encode(b"<svg>bad</svg>").decode("ascii")})
        av_bad = recv_until(ws_host, lambda m: m.get("t") == "err")
        assert av_bad.get("code") == "bad_msg", f"Expected bad_msg for SVG avatar, got {av_bad}"

        # Valid PNG avatar accepted and broadcast
        ws_host.send_json({"t": "avatar", "data": sample_png_b64})
        av_host = recv_until(ws_host, lambda m: m.get("t") == "avatar")
        assert av_host == {"t": "avatar", "slot": 0, "data": sample_png_b64}

        # Immediate second change within 10s rejected with err: rate (socket stays open)
        ws_host.send_json({"t": "avatar", "data": ""})
        av_rate = recv_until(ws_host, lambda m: m.get("t") == "err")
        assert av_rate.get("code") == "rate", f"Expected rate limit on 2nd avatar, got {av_rate}"
        print("[OK] Avatar upload, MIME check, and 10s rate limit verified")

        # 4b. Unauthenticated socket that never sends `auth` is closed with 4001 after 3s
        q_timeout = urllib.parse.urlencode({"client_id": "timeout-uuid", "name": "Silent", "v": "1"})
        ws_timeout = SimpleWSClient(
            host, port, f"/api/lobbies/{lobby_id}/ws?{q_timeout}", use_tls=use_tls, origin=origin
        )
        try:
            err_t = ws_timeout.recv_json(timeout=5.0)
            assert err_t is not None and err_t.get("t") == "err" and err_t.get("code") == "bad_password"
            end_t = ws_timeout.recv_json(timeout=2.0)
            assert end_t is None and ws_timeout.close_code == 4001, f"Expected close 4001, got {ws_timeout.close_code}"
        finally:
            ws_timeout.close()
        print("[OK] Missing auth closed with 4001 after 3s timeout")

        # 5. Guest rejected on wrong password via `auth` message
        q_guest = urllib.parse.urlencode({"client_id": "guest-uuid-2", "name": "GuestPlayer", "v": "1"})
        ws_bad = SimpleWSClient(
            host, port, f"/api/lobbies/{lobby_id}/ws?{q_guest}", use_tls=use_tls, origin=origin
        )
        try:
            ws_bad.send_json({"t": "auth", "password": "wrong-password"})
            err_msg = ws_bad.recv_json(timeout=5.0)
            assert err_msg is not None and err_msg.get("t") == "err"
            assert err_msg.get("code") == "bad_password", f"Expected bad_password, got {err_msg}"
        finally:
            ws_bad.close()
        print("[OK] Wrong password rejected with err: bad_password (via auth message)")

        # 6. Guest joins with correct password via `auth` message
        ws_guest_pw = SimpleWSClient(
            host, port, f"/api/lobbies/{lobby_id}/ws?{q_guest}", use_tls=use_tls, origin=origin
        )
        try:
            ws_guest_pw.send_json({"t": "auth", "password": "secret-pass"})
            welcome_pw = recv_until(ws_guest_pw, lambda m: m.get("t") == "welcome")
            assert welcome_pw["you"]["slot"] == 1
            assert welcome_pw["you"]["host"] is False
            assert "invite_url" not in welcome_pw["lobby"]
            ws_guest_pw.send_json({"t": "bye"})
        finally:
            ws_guest_pw.close()
        print("[OK] Guest joined with correct password via auth message and left cleanly")

        # 6b. Backward compatibility: legacy query-string invite still works
        q_inv_legacy = urllib.parse.urlencode(
            {"client_id": "guest-uuid-2", "name": "GuestPlayer", "invite": invite_code}
        )
        ws_legacy = SimpleWSClient(
            host, port, f"/api/lobbies/{lobby_id}/ws?{q_inv_legacy}", use_tls=use_tls, origin=origin
        )
        try:
            welcome_leg = recv_until(ws_legacy, lambda m: m.get("t") == "welcome")
            assert welcome_leg["you"]["slot"] == 1
            ws_legacy.send_json({"t": "bye"})
        finally:
            ws_legacy.close()
        print("[OK] Legacy query-string invite backward compatibility passed")

        # 7. Guest 1 & Guest 2 join using invite code via `auth` message
        q_guest2 = urllib.parse.urlencode({"client_id": "guest-uuid-3", "name": "GuestTwo", "v": "1"})
        ws_guest = SimpleWSClient(
            host, port, f"/api/lobbies/{lobby_id}/ws?{q_guest}", use_tls=use_tls, origin=origin
        )
        ws_guest2 = SimpleWSClient(
            host, port, f"/api/lobbies/{lobby_id}/ws?{q_guest2}", use_tls=use_tls, origin=origin
        )
        try:
            ws_guest.send_json({"t": "auth", "invite": invite_code})
            welcome_inv = recv_until(ws_guest, lambda m: m.get("t") == "welcome")
            assert welcome_inv["you"]["slot"] == 1
            # Newly joined guest automatically receives existing host avatar right after welcome
            av_on_join = recv_until(ws_guest, lambda m: m.get("t") == "avatar")
            assert av_on_join == {"t": "avatar", "slot": 0, "data": sample_png_b64}
            ws_guest2.send_json({"t": "auth", "invite": invite_code})
            welcome_inv2 = recv_until(ws_guest2, lambda m: m.get("t") == "welcome")
            assert welcome_inv2["you"]["slot"] == 2
            print("[OK] Guests joined slots 1 & 2 with invite code via auth message (received host avatar)")

            # 8. Ping/pong -> verify ping_ms > 0
            host_ping_ms = 0
            guest_ping_ms = 0
            deadline = time.monotonic() + 8.0
            while not (host_ping_ms > 0 and guest_ping_ms > 0):
                assert time.monotonic() < deadline, "Timed out waiting for ping_ms > 0"
                for ws in (ws_host, ws_guest):
                    if not ws.has_buffered_data():
                        ready, _, _ = select.select([ws.sock], [], [], 0.05)
                        if not ready:
                            continue
                    msg = ws.recv_json(timeout=0.5)
                    if not msg:
                        continue
                    if msg.get("t") == "ping":
                        time.sleep(0.003)
                        ws.send_json({"t": "pong", "n": msg["n"]})
                    elif msg.get("t") == "lobby":
                        by_slot = {p["slot"]: p["ping_ms"] for p in msg.get("players", [])}
                        host_ping_ms = max(host_ping_ms, by_slot.get(0, 0))
                        guest_ping_ms = max(guest_ping_ms, by_slot.get(1, 0))
            print(f"[OK] Ping/pong measured ping_ms > 0 (host={host_ping_ms} ms, guest={guest_ping_ms} ms)")

            # 9. Emoji broadcast
            ws_host.send_json({"t": "emoji", "k": "dash_wave"})
            em_host = recv_until(ws_host, lambda m: m.get("t") == "emoji")
            em_guest = recv_until(ws_guest, lambda m: m.get("t") == "emoji")
            assert em_host == {"t": "emoji", "slot": 0, "k": "dash_wave"}
            assert em_guest == {"t": "emoji", "slot": 0, "k": "dash_wave"}
            print("[OK] Emoji broadcast received by both clients")

            # 9b. WebRTC signaling relay (T-71): host <-> guest only, opaque, > 2 KB allowed up to 8 KB
            big_sdp = "v=0\r\n" + "a=x\r\n" * 700  # ~3.5 KB (genel 2 KB sınırını aşar)
            ws_host.send_json({"t": "sig", "to": 1, "k": "offer", "d": big_sdp})
            sig_g = recv_until(ws_guest, lambda m: m.get("t") == "sig")
            assert sig_g == {"t": "sig", "from": 0, "k": "offer", "d": big_sdp}, f"sig relay mismatch: {str(sig_g)[:120]}"
            ws_guest.send_json({"t": "sig", "to": 0, "k": "answer", "d": "v=0 ans"})
            sig_h = recv_until(ws_host, lambda m: m.get("t") == "sig")
            assert sig_h == {"t": "sig", "from": 1, "k": "answer", "d": "v=0 ans"}
            ws_guest.send_json({"t": "sig", "to": 1, "k": "ice", "d": "{}"})
            sig_err = recv_until(ws_guest, lambda m: m.get("t") == "err")
            assert sig_err["code"] == "bad_msg", f"self-sig not rejected: {sig_err}"
            print("[OK] sig relay host<->guest (3.5 KB offer), self-target rejected")

            # 10. Start match & exchange 100 frames (f = 0..99)
            ws_host.send_json({"t": "start"})
            start_h = recv_until(ws_host, lambda m: m.get("t") == "start")
            start_g = recv_until(ws_guest, lambda m: m.get("t") == "start")
            assert start_h["seed"] == start_g["seed"]
            assert start_h["tick_rate"] == 60
            assert start_h["ticks_per_frame"] == 3
            assert 3 <= start_h["input_delay"] <= 8, f"Unexpected input_delay: {start_h['input_delay']}"
            assert start_h["start_frame"] == 0
            assert len(start_h["slots"]) == 4  # 2 humans + 2 bots
            print(f"[OK] Match started (seed={start_h['seed']}, input_delay={start_h['input_delay']})")

            def make_cmd(slot: int, frame: int) -> list[list[int]]:
                mx = 1 if (frame + slot) % 2 == 0 else -1
                return [[mx, 0, 0, 0], [0, 0, 0, 0], [0, 0, 1 if frame % 10 == 0 else 0, 0]]

            SKIP_GUEST_FRAME = 15
            lead = max(start_h["input_delay"], 4 if use_tls else 2)
            late_sent = False
            host_frames: list[dict] = []
            guest_frames: list[dict] = []

            for f in range(lead + 1):
                ws_host.send_json({"t": "in", "f": f, "c": make_cmd(0, f)})
                ws_guest.send_json({"t": "in", "f": f, "c": make_cmd(1, f)})

            deadline = time.monotonic() + 20.0
            while len(host_frames) < 100 or len(guest_frames) < 100:
                assert time.monotonic() < deadline, (
                    f"Timed out collecting 100 frames (host={len(host_frames)}, guest={len(guest_frames)})"
                )
                for ws, collected, slot in (
                    (ws_host, host_frames, 0),
                    (ws_guest, guest_frames, 1),
                ):
                    if len(collected) >= 100:
                        continue
                    if not ws.has_buffered_data():
                        ready, _, _ = select.select([ws.sock], [], [], 0.02)
                        if not ready:
                            continue
                    msg = ws.recv_json(timeout=0.5)
                    if not msg:
                        raise RuntimeError("WS closed during match")
                    t = msg.get("t")
                    if t == "ping":
                        ws.send_json({"t": "pong", "n": msg["n"]})
                    elif t == "fr":
                        f = msg["f"]
                        expected_f = len(collected)
                        assert f == expected_f, f"Out-of-order frame for slot {slot}: got {f}, expected {expected_f}"
                        assert len(msg["c"]) == 4, f"Expected 4 slots in fr.c, got {len(msg['c'])}"
                        collected.append(msg)

                        next_f = f + lead
                        if next_f < 100:
                            if slot == 1 and next_f == SKIP_GUEST_FRAME:
                                pass
                            else:
                                ws.send_json({"t": "in", "f": next_f, "c": make_cmd(slot, next_f)})
                        if slot == 1 and f == 12 and not late_sent:
                            ws.send_json({"t": "in", "f": 5, "c": [[0, 1, 1, 1], [0, 1, 1, 1], [0, 1, 1, 1]]})
                            late_sent = True

            assert host_frames == guest_frames, "Host and guest received different frame streams!"
            for fr in host_frames:
                assert fr["c"][3] is None
            assert host_frames[SKIP_GUEST_FRAME]["c"][1] is None, (
                f"Expected null for skipped slot 1 at frame {SKIP_GUEST_FRAME}"
            )

            matched_inputs = sum(
                1 for f in range(20, 90) if host_frames[f]["c"][0] == make_cmd(0, f)
            )
            min_expected = 50 if use_tls else 65
            assert matched_inputs >= min_expected, (
                f"Expected >= {min_expected}/70 submitted inputs to land on exact frame, got {matched_inputs}/70"
            )

            print(f"[OK] 100 frames exchanged identically (matched={matched_inputs}/70, skipped f={SKIP_GUEST_FRAME} is null)")

            # 11. In-match disconnect & rejoin after 2s (within 10s grace) + missed `left` event in catchup.events
            host_by_f: dict[int, list] = {fr["f"]: fr["c"] for fr in host_frames}
            guest_by_f: dict[int, list] = {fr["f"]: fr["c"] for fr in guest_frames}

            # Guest 1 drops connection abruptly (without sending `bye`)
            ws_guest.sock.close()
            ws_guest.closed = True

            # While Guest 1 is disconnected, Guest 2 (slot 2) leaves with `bye` -> server broadcasts `left {slot: 2}`
            ws_guest2.send_json({"t": "bye"})
            ws_guest2.close()
            guest2_left_from_f: int | None = None

            disconnect_start = time.monotonic()
            while time.monotonic() - disconnect_start < 2.0:
                if not ws_host.has_buffered_data():
                    ready, _, _ = select.select([ws_host.sock], [], [], 0.05)
                    if not ready:
                        continue
                msg = ws_host.recv_json(timeout=0.5)
                if not msg:
                    raise RuntimeError("Host WS closed while guest was disconnected")
                t = msg.get("t")
                if t == "ping":
                    ws_host.send_json({"t": "pong", "n": msg["n"]})
                elif t == "left":
                    if msg.get("slot") == 1:
                        raise AssertionError(f"Premature bot takeover for slot 1 during 10s grace: {msg}")
                    if msg.get("slot") == 2:
                        guest2_left_from_f = msg.get("from_f")
                elif t == "fr":
                    host_by_f[msg["f"]] = msg["c"]
                    ws_host.send_json({"t": "in", "f": msg["f"] + lead, "c": make_cmd(0, msg["f"] + lead)})

            assert guest2_left_from_f is not None, "Host did not receive left event for slot 2"

            # Guest 1 reconnects with the same client_id & invite code via `auth` message (within 10s grace)
            ws_guest = SimpleWSClient(
                host, port, f"/api/lobbies/{lobby_id}/ws?{q_guest}", use_tls=use_tls, origin=origin
            )
            ws_guest.send_json({"t": "auth", "invite": invite_code})
            re_welcome = recv_until(ws_guest, lambda m: m.get("t") == "welcome")
            assert re_welcome["you"]["slot"] == 1
            re_start = recv_until(ws_guest, lambda m: m.get("t") == "start")
            assert re_start["seed"] == start_h["seed"], f"Rejoin seed mismatch: {re_start['seed']} != {start_h['seed']}"
            re_catchup = recv_until(ws_guest, lambda m: m.get("t") == "catchup")
            for cfr in re_catchup["frames"]:
                guest_by_f[cfr["f"]] = cfr["c"]
            assert len(re_catchup["frames"]) > 0, "Expected non-empty catchup frames"
            events = re_catchup.get("events", [])
            assert any(
                ev.get("t") == "left" and ev.get("slot") == 2 and ev.get("from_f") == guest2_left_from_f
                for ev in events
            ), f"Expected slot 2 left event (from_f={guest2_left_from_f}) in catchup.events, got {events}"

            # Exchange 25 more live frames after rejoin and verify full equality
            target_f = max(host_by_f.keys()) + 25
            deadline = time.monotonic() + 10.0
            while max(host_by_f.keys()) < target_f or max(guest_by_f.keys()) < target_f:
                assert time.monotonic() < deadline, "Timed out collecting post-rejoin frames"
                for ws, store, slot in (
                    (ws_host, host_by_f, 0),
                    (ws_guest, guest_by_f, 1),
                ):
                    if max(store.keys()) >= target_f:
                        continue
                    if not ws.has_buffered_data():
                        ready, _, _ = select.select([ws.sock], [], [], 0.02)
                        if not ready:
                            continue
                    msg = ws.recv_json(timeout=0.5)
                    if not msg:
                        raise RuntimeError(f"WS closed during post-rejoin (slot {slot})")
                    t = msg.get("t")
                    if t == "ping":
                        ws.send_json({"t": "pong", "n": msg["n"]})
                    elif t == "fr":
                        store[msg["f"]] = msg["c"]
                        ws.send_json({"t": "in", "f": msg["f"] + lead, "c": make_cmd(slot, msg["f"] + lead)})

            for f in range(target_f + 1):
                assert f in host_by_f, f"Host missing frame {f}"
                assert f in guest_by_f, f"Guest missing frame {f} after catchup"
                assert host_by_f[f] == guest_by_f[f], f"Frame {f} mismatch after rejoin"

            print(
                f"[OK] In-match rejoin after 2s passed "
                f"(catchup={len(re_catchup['frames'])} frames, events={events}, 0..{target_f} identical)"
            )

            # 12. Disconnect and wait 11s (> 10s grace) -> host gets `left {slot: 1}`, rejoin rejected with `err: too_late` (4009)
            ws_guest.sock.close()
            ws_guest.closed = True
            slot1_left_seen = False
            late_start = time.monotonic()
            while time.monotonic() - late_start < 11.0:
                if not ws_host.has_buffered_data():
                    ready, _, _ = select.select([ws_host.sock], [], [], 0.1)
                    if not ready:
                        continue
                msg = ws_host.recv_json(timeout=0.5)
                if not msg:
                    raise RuntimeError("Host WS closed during 11s grace test")
                t = msg.get("t")
                if t == "ping":
                    ws_host.send_json({"t": "pong", "n": msg["n"]})
                elif t == "left" and msg.get("slot") == 1:
                    slot1_left_seen = True

            assert slot1_left_seen, "Host did not receive left {slot: 1} after 10s grace period"

            ws_too_late = SimpleWSClient(
                host, port, f"/api/lobbies/{lobby_id}/ws?{q_guest}", use_tls=use_tls, origin=origin
            )
            try:
                ws_too_late.send_json({"t": "auth", "invite": invite_code})
                err_late = ws_too_late.recv_json(timeout=5.0)
                assert err_late is not None and err_late.get("t") == "err" and err_late.get("code") == "too_late", (
                    f"Expected err: too_late after 11s, got {err_late}"
                )
                closed_msg = ws_too_late.recv_json(timeout=2.0)
                assert closed_msg is None and ws_too_late.close_code == 4009, (
                    f"Expected close code 4009, got {ws_too_late.close_code}"
                )
            finally:
                ws_too_late.close()
            print("[OK] Rejoin after 11s (>10s grace) rejected with err: too_late (close 4009)")
        finally:
            ws_guest2.close()
            ws_guest.close()
        ws_host.send_json({"t": "bye"})
    finally:
        ws_host.close()


def main() -> int:
    parser = argparse.ArgumentParser(description="E2E test for gdg-games online server")
    parser.add_argument("--url", help="Existing server base URL (e.g. https://games.selcukdinc.dev)")
    parser.add_argument("--port", type=int, default=8789, help="Port for local wrangler dev")
    args = parser.parse_args()

    if args.url:
        run_e2e(args.url.rstrip("/"))
        print("E2E PASSED")
        return 0

    repo_root = Path(__file__).resolve().parent.parent
    cmd = [
        "npx",
        "--yes",
        "wrangler@4",
        "dev",
        "--port",
        str(args.port),
        "--inspector-port",
        "0",
        "--log-level",
        "error",
    ]
    proc = subprocess.Popen(
        cmd,
        cwd=str(repo_root),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    try:
        run_e2e(f"http://127.0.0.1:{args.port}")
        print("E2E PASSED")
        return 0
    except Exception:
        if proc.poll() is not None:
            out, err = proc.communicate(timeout=2)
            print("wrangler stdout:", out, file=sys.stderr)
            print("wrangler stderr:", err, file=sys.stderr)
        raise
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()


if __name__ == "__main__":
    sys.exit(main())
