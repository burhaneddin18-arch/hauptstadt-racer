"""Leichte UDP-Brücke zwischen dem Samsung Note 20 HTTPS-Server und Godot 4."""

from __future__ import annotations

import json
import signal
import socket
import sys
import threading
import time
from pathlib import Path
from typing import Any

# Erlaubt direktes Ausführen: `python server/godot_bridge.py`
if __package__ in (None, ""):
    _ROOT = str(Path(__file__).resolve().parent.parent)
    if _ROOT not in sys.path:
        sys.path.insert(0, _ROOT)

from game.audio_engine import GameAudioEngine
from game.math_challenge import generate_math_prompt
from game.settings import load_config, save_config
from game.state import SharedGameState
from server.controller_server import ControllerServer

GODOT_IN_HOST = "127.0.0.1"
GODOT_IN_PORT = 8766   # Bridge -> Godot (Handy-Sensoren, Befehle, QR-Pfade)
BRIDGE_IN_PORT = 8767  # Godot -> Bridge (Tempo, Runde, Haptik, Audio, Einstellungen)


def _print_ascii_qr(url: str, title: str) -> None:
    print(f"\n--- {title} ---")
    print(f"URL: {url}")
    try:
        import qrcode

        qr = qrcode.QRCode(border=1)
        qr.add_data(url)
        qr.make(fit=True)
        qr.print_ascii(invert=True)
    except Exception:
        pass


class GodotBridge:
    """Verbindet Godot 4 mit Handy-Lenkrad (HTTPS/WSS), QR-Codes und Live-Audio."""

    def __init__(self, godot_port: int = GODOT_IN_PORT, listen_port: int = BRIDGE_IN_PORT) -> None:
        self.cfg: dict[str, Any] = load_config()
        self.state = SharedGameState(player_names=self.cfg.get("player_names"))
        self.state.track_id = self.cfg.get("track", "tehran")
        self.state.day_time = self.cfg.get("day_time", "day")
        self.state.players_count = int(self.cfg.get("players", 1))
        self.state.laps = int(self.cfg.get("laps", 3))
        self.state.music_track = self.cfg.get("music_track", "builtin:teheran_groove")

        self.audio = GameAudioEngine(
            music_volume=float(self.cfg.get("music_volume", 0.35)),
            sfx_volume=float(self.cfg.get("sfx_volume", 0.8)),
            voice_volume=float(self.cfg.get("voice_volume", 1.0)),
            voice_pitch_shift=float(self.cfg.get("voice_pitch_shift", 1.15)),
        )
        self.audio.init()
        self.audio.play_music(self.state.music_track)
        self.state.set_voice_callback(self.audio.push_voice)

        port = int(self.cfg.get("server_port", 8443))
        self.server = ControllerServer(self.state, port=port)

        self.qr_dir = Path(__file__).resolve().parent.parent / "certs" / "qr"
        self.qr_paths = {
            "p1": self.server.save_qr_png(self.server.player_url(1), self.qr_dir / "p1.png"),
            "p2": self.server.save_qr_png(self.server.player_url(2), self.qr_dir / "p2.png"),
            "director": self.server.save_qr_png(self.server.director_url(), self.qr_dir / "director.png"),
        }
        self.urls = {
            "p1": self.server.player_url(1),
            "p2": self.server.player_url(2),
            "director": self.server.director_url(),
        }

        self._godot_addr = (GODOT_IN_HOST, godot_port)
        self._send_sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self._recv_sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self._recv_sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self._recv_sock.bind(("127.0.0.1", listen_port))
        self._recv_sock.settimeout(0.25)

        self._running = False
        self._recv_thread: threading.Thread | None = None

    def _build_packet(self) -> dict[str, Any]:
        p1 = self.state.get_player_snapshot(1)
        p2 = self.state.get_player_snapshot(2)
        return {
            "type": "bridge_state",
            "urls": self.urls,
            "qr_paths": {k: (str(v) if v else "") for k, v in self.qr_paths.items()},
            "players": {
                "1": {
                    "connected": p1.connected,
                    "name": p1.name,
                    "steering": round(p1.steering, 3),
                    "throttle": round(p1.throttle, 3),
                    "brake": round(p1.brake, 3),
                    "camera_pitch": round(p1.camera_pitch, 3),
                    "horn": p1.horn,
                    "headlights_auto": p1.headlights_auto,
                    "mouth_level": round(p1.mouth_level, 3),
                    "speaking": p1.speaking,
                    "boost_timer": round(p1.boost_timer, 2),
                    "score": p1.score,
                },
                "2": {
                    "connected": p2.connected,
                    "name": p2.name,
                    "steering": round(p2.steering, 3),
                    "throttle": round(p2.throttle, 3),
                    "brake": round(p2.brake, 3),
                    "camera_pitch": round(p2.camera_pitch, 3),
                    "horn": p2.horn,
                    "headlights_auto": p2.headlights_auto,
                    "mouth_level": round(p2.mouth_level, 3),
                    "speaking": p2.speaking,
                    "boost_timer": round(p2.boost_timer, 2),
                    "score": p2.score,
                },
            },
            "status": self.state.to_status_dict(),
            "commands": self.state.pop_commands(),
        }

    def _handle_godot_message(self, msg: dict[str, Any]) -> None:
        mtype = msg.get("type")
        if mtype == "telemetry":
            for pid_str in ("1", "2"):
                info = msg.get("players", {}).get(pid_str)
                if isinstance(info, dict):
                    self.state.update_telemetry(
                        int(pid_str),
                        float(info.get("speed_kmh", 0.0)),
                        int(info.get("lap", 1)),
                    )
            if "race_status" in msg:
                self.state.race_status = str(msg["race_status"])
            if "winner_name" in msg:
                self.state.winner_name = str(msg["winner_name"])
            if "rules_message" in msg:
                self.state.rules_message = str(msg["rules_message"])
            self.audio.update_engine(
                float(msg.get("engine_ratio", 0.0)),
                drifting=bool(msg.get("drifting", False)),
            )
        elif mtype == "haptic":
            self.state.queue_haptic(
                int(msg.get("player_id", 1)),
                str(msg.get("kind", "bump")),
                int(msg.get("duration_ms", 120)),
            )
        elif mtype == "sfx":
            name = msg.get("name")
            if name == "horn":
                self.audio.play_horn()
            elif name == "bump":
                self.audio.play_bump()
            elif name == "boost":
                self.audio.play_boost()
            elif name == "go":
                self.audio.play_countdown(go=True)
            elif name == "beep":
                self.audio.play_countdown(go=False)
        elif mtype == "request_math":
            diff = str(msg.get("difficulty", self.cfg.get("math_difficulty", "easy")))
            target = int(msg.get("target_player", 1))
            self.state.set_math_prompt(generate_math_prompt(diff, target))
        elif mtype == "apply_settings":
            for key in ("track", "day_time", "players", "laps", "music_track", "music_volume", "sfx_volume", "math_challenges_enabled"):
                if key in msg:
                    self.cfg[key] = msg[key]
            save_config(self.cfg)
            self.state.track_id = str(self.cfg.get("track", "tehran"))
            self.state.day_time = str(self.cfg.get("day_time", "day"))
            self.state.players_count = int(self.cfg.get("players", 1))
            self.state.laps = int(self.cfg.get("laps", 3))
            self.state.music_track = str(self.cfg.get("music_track", "builtin:teheran_groove"))
            self.audio.set_volumes(
                float(self.cfg.get("music_volume", 0.35)),
                float(self.cfg.get("sfx_volume", 0.8)),
            )
            self.audio.play_music(self.state.music_track)
        elif mtype == "shutdown":
            self._running = False

    def _recv_loop(self) -> None:
        while self._running:
            try:
                data, _addr = self._recv_sock.recvfrom(65535)
                payload = json.loads(data.decode("utf-8"))
                if isinstance(payload, dict):
                    self._handle_godot_message(payload)
            except socket.timeout:
                continue
            except Exception:
                continue

    def run(self) -> None:
        self._running = True
        self.server.start()
        self._recv_thread = threading.Thread(target=self._recv_loop, daemon=True)
        self._recv_thread.start()

        print("=" * 64)
        print("🏎️  HAUPTSTADT-RACER · Godot 4 Handy- & QR-Brücke aktiv!")
        print(f"   Godot-UDP: {GODOT_IN_HOST}:{GODOT_IN_PORT} <- / -> :{BRIDGE_IN_PORT}")
        _print_ascii_qr(self.urls["p1"], "Spieler 1 (Samsung Note 20)")
        print(f"   Spieler 2 (2. Handy): {self.urls['p2']}")
        print(f"   Rennleitung / Eltern: {self.urls['director']}")
        print("=" * 64)

        try:
            while self._running:
                raw = json.dumps(self._build_packet()).encode("utf-8")
                try:
                    self._send_sock.sendto(raw, self._godot_addr)
                except OSError:
                    pass
                time.sleep(1.0 / 45.0)
        except KeyboardInterrupt:
            pass
        finally:
            self.shutdown()

    def shutdown(self) -> None:
        self._running = False
        self.audio.shutdown()
        self.server.stop()
        try:
            self._send_sock.close()
            self._recv_sock.close()
        except OSError:
            pass


def main() -> None:
    bridge = GodotBridge()

    def _sig_handler(_signum: int, _frame: Any) -> None:
        bridge.shutdown()

    signal.signal(signal.SIGTERM, _sig_handler)
    bridge.run()


if __name__ == "__main__":
    main()
