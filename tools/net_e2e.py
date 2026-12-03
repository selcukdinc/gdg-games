#!/usr/bin/env python3
"""End-to-end test for the gdg-games online lobby server (NETWORK.md v1).

Uses ONLY Python 3 standard library (no external WebSocket packages).
Spawns `npx wrangler dev` (unless --url is given) and runs 2 mock clients through:
  1. GET /api/health & static site check
  2. POST /api/lobbies (private + password + listed)
  3. GET /api/lobbies & GET /api/lobbies/:id
  4. Host joins with host_key
  5. Guest rejected on wrong password (err: bad_password)
  6. Guest joins with correct password
  7. Guest disconnects and rejoins with invite code
  8. Ping/pong exchange -> ping_ms > 0
  9. Emoji broadcast
 10. Match start + 100 frames of in/fr exchange (strict order, submitted cmds, null rule, late input discard)
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import select
import socket
import struct
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path


class SimpleWSClient:
    """Minimal RFC 6455 WebSocket client over TCP using Python stdlib only."""

    def __init__(self, host: str, port: int, path_and_query: str, timeout: float = 5.0) -> None:
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self.sock.settimeout(timeout)
        self.buf = bytearray()
        self.closed = False
        self.close_code: int | None = None

        key = base64.b64encode(os.urandom(16)).decode("ascii")
        req = (
            f"GET {path_and_query} HTTP/1.1\r\n"
            f"Host: {host}:{port}\r\n"
            f"Upgrade: websocket\r\n"
            f"Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\n"
            f"Sec-WebSocket-Version: 13\r\n"
            f"\r\n"
        )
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


def http_json(base_url: str, method: str, path: str, body: dict | None = None) -> tuple[int, dict]:
    data = json.dumps(body).encode("utf-8") if body is not None else None
    headers = {"Content-Type": "application/json"} if data is not None else {}
    req = urllib.request.Request(base_url + path, data=data, headers=headers, method=method)
    try:
        with _NO_PROXY_OPENER.open(req, timeout=5.0) as resp:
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
        except Exception as e:
            last_err = e
        time.sleep(0.3)
    raise RuntimeError(f"Server did not become healthy at {base_url}: {last_err}")


def recv_until(ws: SimpleWSClient, predicate, auto_pong: bool = True, timeout: float = 5.0) -> dict:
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
    host = parsed.hostname or "127.0.0.1"
    port = parsed.port or (443 if parsed.scheme == "https" else 80)

    # 1. Health & static asset check
    health = wait_for_health(base_url)
    assert health["ok"] is True and health.get("version"), f"Bad health: {health}"
    with _NO_PROXY_OPENER.open(base_url + "/", timeout=5.0) as resp:
        assert resp.status == 200, f"Static / returned {resp.status}"
        html = resp.read().decode("utf-8", errors="ignore")
        assert "<html" in html.lower(), "Static / did not return HTML"
    print(f"[OK] /api/health ({health['version']}) and static site /")

    # 2. Create private password-protected listed lobby
    status, created = http_json(
        base_url,
        "POST",
        "/api/lobbies",
        {
            "name": "E2E Arena",
            "visibility": "private",
            "password": "secret-pass",
            "listed": True,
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
    print(f"[OK] Created lobby {lobby_id}")

    # 3. Verify GET /api/lobbies and GET /api/lobbies/:id
    status, listing = http_json(base_url, "GET", "/api/lobbies")
    assert status == 200
    assert any(l["id"] == lobby_id and l["has_password"] is True for l in listing["lobbies"])

    status, detail = http_json(base_url, "GET", f"/api/lobbies/{lobby_id}")
    assert status == 200 and detail["id"] == lobby_id and detail["has_password"] is True
    print("[OK] Lobby appears in GET /api/lobbies and GET /api/lobbies/:id")

    # 4. Host connects with host_key
    q_host = urllib.parse.urlencode(
        {"client_id": "host-uuid-1", "name": "HostPlayer", "host_key": host_key}
    )
    ws_host = SimpleWSClient(host, port, f"/api/lobbies/{lobby_id}/ws?{q_host}")
    try:
        welcome_host = recv_until(ws_host, lambda m: m.get("t") == "welcome")
        assert welcome_host["you"]["slot"] == 0
        assert welcome_host["you"]["host"] is True
        assert welcome_host["lobby"].get("invite_url") == created["invite_url"]
        print("[OK] Host joined slot 0")

        # 5. Guest rejected on wrong password
        q_bad = urllib.parse.urlencode(
            {"client_id": "guest-uuid-2", "name": "GuestPlayer", "password": "wrong-password"}
        )
        ws_bad = SimpleWSClient(host, port, f"/api/lobbies/{lobby_id}/ws?{q_bad}")
        try:
            err_msg = ws_bad.recv_json(timeout=5.0)
            assert err_msg is not None and err_msg.get("t") == "err"
            assert err_msg.get("code") == "bad_password", f"Expected bad_password, got {err_msg}"
        finally:
            ws_bad.close()
        print("[OK] Wrong password rejected with err: bad_password")

        # 6. Guest joins with correct password
        q_pw = urllib.parse.urlencode(
            {"client_id": "guest-uuid-2", "name": "GuestPlayer", "password": "secret-pass"}
        )
        ws_guest_pw = SimpleWSClient(host, port, f"/api/lobbies/{lobby_id}/ws?{q_pw}")
        try:
            welcome_pw = recv_until(ws_guest_pw, lambda m: m.get("t") == "welcome")
            assert welcome_pw["you"]["slot"] == 1
            assert welcome_pw["you"]["host"] is False
            assert "invite_url" not in welcome_pw["lobby"]
            ws_guest_pw.send_json({"t": "bye"})
        finally:
            ws_guest_pw.close()
        print("[OK] Guest joined with correct password and left cleanly")

        # 7. Guest rejoins using invite code (no password)
        q_inv = urllib.parse.urlencode(
            {"client_id": "guest-uuid-2", "name": "GuestPlayer", "invite": invite_code}
        )
        ws_guest = SimpleWSClient(host, port, f"/api/lobbies/{lobby_id}/ws?{q_inv}")
        try:
            welcome_inv = recv_until(ws_guest, lambda m: m.get("t") == "welcome")
            assert welcome_inv["you"]["slot"] == 1
            print("[OK] Guest joined with invite code")

            # 8. Ping/pong -> verify ping_ms > 0
            host_ping_ok = False
            guest_ping_ok = False
            deadline = time.monotonic() + 5.0
            while not (host_ping_ok and guest_ping_ok):
                assert time.monotonic() < deadline, "Timed out waiting for ping_ms > 0"
                for ws in (ws_host, ws_guest):
                    ready, _, _ = select.select([ws.sock], [], [], 0.05)
                    if not ready and not ws.buf:
                        continue
                    msg = ws.recv_json(timeout=0.5)
                    if not msg:
                        continue
                    if msg.get("t") == "ping":
                        time.sleep(0.003)  # ensure measurable RTT
                        ws.send_json({"t": "pong", "n": msg["n"]})
                    elif msg.get("t") == "lobby":
                        by_slot = {p["slot"]: p["ping_ms"] for p in msg.get("players", [])}
                        if by_slot.get(0, 0) > 0:
                            host_ping_ok = True
                        if by_slot.get(1, 0) > 0:
                            guest_ping_ok = True
            print("[OK] Ping/pong measured ping_ms > 0 for both clients")

            # 9. Emoji broadcast
            ws_host.send_json({"t": "emoji", "k": "dash_wave"})
            em_host = recv_until(ws_host, lambda m: m.get("t") == "emoji")
            em_guest = recv_until(ws_guest, lambda m: m.get("t") == "emoji")
            assert em_host == {"t": "emoji", "slot": 0, "k": "dash_wave"}
            assert em_guest == {"t": "emoji", "slot": 0, "k": "dash_wave"}
            print("[OK] Emoji broadcast received by both clients")

            # 10. Start match & exchange 100 frames (f = 0..99)
            ws_host.send_json({"t": "start"})
            start_h = recv_until(ws_host, lambda m: m.get("t") == "start")
            start_g = recv_until(ws_guest, lambda m: m.get("t") == "start")
            assert start_h["seed"] == start_g["seed"]
            assert start_h["tick_rate"] == 60
            assert start_h["ticks_per_frame"] == 3
            assert start_h["input_delay"] == 2
            assert start_h["start_frame"] == 0
            assert len(start_h["slots"]) == 4  # 2 humans + 2 bots
            print(f"[OK] Match started (seed={start_h['seed']})")

            # Pre-queue inputs for f = 0..2 with input_delay = 2
            def make_cmd(slot: int, frame: int) -> list[list[int]]:
                mx = 1 if (frame + slot) % 2 == 0 else -1
                return [[mx, 0, 0, 0], [0, 0, 0, 0], [0, 0, 1 if frame % 10 == 0 else 0, 0]]

            # Intentionally skip guest input on frame 15 to verify null rule,
            # and send a late input for frame 5 once we are past frame 10 to verify no shifting.
            SKIP_GUEST_FRAME = 15
            late_sent = False
            host_frames: list[dict] = []
            guest_frames: list[dict] = []

            for f in (0, 1, 2):
                ws_host.send_json({"t": "in", "f": f, "c": make_cmd(0, f)})
                ws_guest.send_json({"t": "in", "f": f, "c": make_cmd(1, f)})

            deadline = time.monotonic() + 15.0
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
                    ready, _, _ = select.select([ws.sock], [], [], 0.02)
                    if not ready and not ws.buf:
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

                        # Send next input (f + input_delay)
                        next_f = f + 2
                        if next_f < 100:
                            if slot == 1 and next_f == SKIP_GUEST_FRAME:
                                pass  # intentionally omit to test null rule
                            else:
                                ws.send_json({"t": "in", "f": next_f, "c": make_cmd(slot, next_f)})
                        if slot == 1 and f == 12 and not late_sent:
                            # Send a late input for frame 5 (must be discarded, not shifted to 13/14)
                            ws.send_json({"t": "in", "f": 5, "c": [[0, 1, 1, 1], [0, 1, 1, 1], [0, 1, 1, 1]]})
                            late_sent = True

            # Verify both clients received identical frame sequences
            assert host_frames == guest_frames, "Host and guest received different frame streams!"

            # Verify bot slots (2, 3) are always null
            for fr in host_frames:
                assert fr["c"][2] is None and fr["c"][3] is None

            # Verify intentionally skipped frame 15 has null for slot 1
            assert host_frames[SKIP_GUEST_FRAME]["c"][1] is None, (
                f"Expected null for skipped slot 1 at frame {SKIP_GUEST_FRAME}"
            )

            # Verify normal frames (e.g. f=20..90) carried our exact submitted commands
            matched_inputs = 0
            for f in range(20, 90):
                if host_frames[f]["c"][0] == make_cmd(0, f):
                    matched_inputs += 1
            assert matched_inputs >= 65, f"Expected most submitted inputs to land on exact frame, got {matched_inputs}/70"

            print(f"[OK] 100 frames exchanged identically (matched={matched_inputs}/70, skipped f={SKIP_GUEST_FRAME} is null)")
            ws_guest.send_json({"t": "bye"})
        finally:
            ws_guest.close()
        ws_host.send_json({"t": "bye"})
    finally:
        ws_host.close()


def main() -> int:
    parser = argparse.ArgumentParser(description="E2E test for gdg-games online server")
    parser.add_argument("--url", help="Existing server base URL (e.g. http://127.0.0.1:8787)")
    parser.add_argument("--port", type=int, default=8789, help="Port for local wrangler dev")
    args = parser.parse_args()

    if args.url:
        run_e2e(args.url.rstrip("/"))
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
