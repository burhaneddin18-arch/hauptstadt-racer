"""HTTPS- & WebSocket-Server für Samsung Note 20 Handy-Lenkrad, Sprache & Rennleitung."""

from __future__ import annotations

import asyncio
import json
import ssl
import threading
from pathlib import Path
from typing import Any

from aiohttp import WSMsgType, web

from game.math_challenge import generate_math_prompt
from game.state import SharedGameState

from .certs import ensure_self_signed_cert, get_local_ip

WEB_DIR = Path(__file__).resolve().parent / "web"


class ControllerServer:
    """Startet den lokalen HTTPS-Server im Hintergrund-Thread."""

    def __init__(self, state: SharedGameState, port: int = 8443) -> None:
        self.state = state
        self.port = port
        self.local_ip = get_local_ip()
        self.base_url = f"https://{self.local_ip}:{self.port}"
        self._thread: threading.Thread | None = None
        self._loop: asyncio.AbstractEventLoop | None = None
        self._runner: web.AppRunner | None = None
        self._player_sockets: dict[int, set[web.WebSocketResponse]] = {1: set(), 2: set()}
        self._director_sockets: set[web.WebSocketResponse] = set()
        self._running = False

    def player_url(self, player_id: int) -> str:
        return f"{self.base_url}/?player={player_id}"

    def director_url(self) -> str:
        return f"{self.base_url}/director"

    def save_qr_png(self, url: str, target_path: Path) -> Path | None:
        """Erzeugt eine QR-Code-PNG-Datei für die schnelle Handy-Kopplung."""
        try:
            import qrcode

            img = qrcode.make(url)
            target_path.parent.mkdir(parents=True, exist_ok=True)
            img.save(str(target_path))
            return target_path
        except Exception:
            return None

    def _build_app(self) -> web.Application:
        app = web.Application()
        app.router.add_get("/", self._handle_index)
        app.router.add_get("/director", self._handle_director)
        app.router.add_get("/api/status", self._handle_status)
        app.router.add_get("/ws/player/{pid}", self._handle_ws_player)
        app.router.add_get("/ws/director", self._handle_ws_director)
        app.router.add_static("/static", WEB_DIR, show_index=False)
        return app

    async def _handle_index(self, _request: web.Request) -> web.FileResponse:
        return web.FileResponse(WEB_DIR / "index.html")

    async def _handle_director(self, _request: web.Request) -> web.FileResponse:
        return web.FileResponse(WEB_DIR / "director.html")

    async def _handle_status(self, _request: web.Request) -> web.Response:
        data = self.state.to_status_dict()
        data["urls"] = {
            "p1": self.player_url(1),
            "p2": self.player_url(2),
            "director": self.director_url(),
        }
        return web.json_response(data)

    async def _handle_ws_player(self, request: web.Request) -> web.WebSocketResponse:
        try:
            pid = int(request.match_info["pid"])
        except ValueError:
            pid = 1
        pid = 1 if pid != 2 else 2

        ws = web.WebSocketResponse(heartbeat=15.0)
        await ws.prepare(request)

        self._player_sockets[pid].add(ws)
        self.state.set_connected(pid, True)
        await ws.send_json({"type": "welcome", "player_id": pid, "status": self.state.to_status_dict()})

        try:
            async for msg in ws:
                if msg.type == WSMsgType.TEXT:
                    try:
                        payload = json.loads(msg.data)
                    except json.JSONDecodeError:
                        continue
                    mtype = payload.get("type", "input")
                    if mtype == "input":
                        self.state.update_input(pid, payload)
                    elif mtype == "math_answer":
                        self._check_math_answer(pid, payload.get("question_id", ""), payload.get("answer"))
                    elif mtype == "request_math":
                        prompt = generate_math_prompt("easy", target_player=pid)
                        self.state.set_math_prompt(prompt)
                elif msg.type == WSMsgType.BINARY:
                    # Live-Mikrofon PCM 16-bit mono 16kHz -> Lautstärke + Lautsprecher
                    level = self.state.push_voice_pcm(pid, msg.data, sample_rate=16000)
                    await ws.send_json({"type": "mouth_ack", "level": round(level, 2)})
        finally:
            self._player_sockets[pid].discard(ws)
            if not self._player_sockets[pid]:
                self.state.set_connected(pid, False)
        return ws

    async def _handle_ws_director(self, request: web.Request) -> web.WebSocketResponse:
        ws = web.WebSocketResponse(heartbeat=15.0)
        await ws.prepare(request)
        self._director_sockets.add(ws)
        await ws.send_json({"type": "status", "status": self.state.to_status_dict()})

        try:
            async for msg in ws:
                if msg.type == WSMsgType.TEXT:
                    try:
                        payload = json.loads(msg.data)
                    except json.JSONDecodeError:
                        continue
                    action = payload.get("action")
                    if action == "start_race":
                        self.state.queue_command({"cmd": "start_race"})
                    elif action == "pause_race":
                        self.state.queue_command({"cmd": "pause_race"})
                    elif action == "set_track":
                        self.state.queue_command({"cmd": "set_track", "track_id": payload.get("track_id", "tehran")})
                    elif action == "set_day_time":
                        self.state.queue_command({"cmd": "set_day_time", "day_time": payload.get("day_time", "day")})
                    elif action == "set_players":
                        self.state.queue_command({"cmd": "set_players", "players": int(payload.get("players", 1))})
                    elif action == "set_laps":
                        self.state.queue_command({"cmd": "set_laps", "laps": int(payload.get("laps", 3))})
                    elif action == "send_rule":
                        self.state.rules_message = str(payload.get("message", ""))[:120]
                    elif action == "send_math":
                        diff = str(payload.get("difficulty", "easy"))
                        target = int(payload.get("target_player", 0))
                        self.state.set_math_prompt(generate_math_prompt(diff, target))
                    elif action == "clear_math":
                        self.state.clear_math_prompt()
        finally:
            self._director_sockets.discard(ws)
        return ws

    def _check_math_answer(self, pid: int, question_id: str, answer: Any) -> None:
        prompt = self.state.math_prompt
        if not prompt.active or prompt.question_id != question_id:
            return
        try:
            given = int(answer)
        except (TypeError, ValueError):
            return
        if given == prompt.answer:
            self.state.grant_boost(pid, seconds=4.0, points=15)
            self.state.rules_message = f"Super {self.state.players[pid].name}! Richtig gerechnet: TURBO!"
            self.state.clear_math_prompt()
        else:
            self.state.queue_haptic(pid, "wrong", 180)

    async def _broadcast_loop(self) -> None:
        while self._running:
            status = self.state.to_status_dict()
            haptics = self.state.pop_haptics()

            for pid, sockets in self._player_sockets.items():
                if not sockets:
                    continue
                msg = json.dumps({"type": "status", "status": status})
                for ws in list(sockets):
                    try:
                        await ws.send_str(msg)
                    except Exception:
                        sockets.discard(ws)

                for hpid, kind, dur in haptics:
                    if hpid == pid or hpid == 0:
                        hmsg = json.dumps({"type": "haptic", "kind": kind, "duration_ms": dur})
                        for ws in list(sockets):
                            try:
                                await ws.send_str(hmsg)
                            except Exception:
                                sockets.discard(ws)

            if self._director_sockets:
                dmsg = json.dumps({"type": "status", "status": status})
                for ws in list(self._director_sockets):
                    try:
                        await ws.send_str(dmsg)
                    except Exception:
                        self._director_sockets.discard(ws)

            await asyncio.sleep(0.18)

    async def _run_async(self) -> None:
        cert_path, key_path = ensure_self_signed_cert(self.local_ip)
        ssl_ctx = ssl.create_default_context(ssl.Purpose.CLIENT_AUTH)
        ssl_ctx.load_cert_chain(str(cert_path), str(key_path))

        app = self._build_app()
        self._runner = web.AppRunner(app)
        await self._runner.setup()
        site = web.TCPSite(self._runner, host="0.0.0.0", port=self.port, ssl_context=ssl_ctx)
        await site.start()
        self._running = True
        await self._broadcast_loop()

    def start(self) -> None:
        if self._thread and self._thread.is_alive():
            return

        def _worker() -> None:
            self._loop = asyncio.new_event_loop()
            asyncio.set_event_loop(self._loop)
            try:
                self._loop.run_until_complete(self._run_async())
            except Exception as exc:
                print(f"[Handy-Server] Hinweis: {exc}")
            finally:
                self._loop.close()

        self._thread = threading.Thread(target=_worker, daemon=True)
        self._thread.start()

    def stop(self) -> None:
        self._running = False
        if self._loop and self._loop.is_running():
            asyncio.run_coroutine_threadsafe(self._cleanup(), self._loop)

    async def _cleanup(self) -> None:
        if self._runner:
            await self._runner.cleanup()
