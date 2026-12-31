"""Thread-sicherer gemeinsamer Spielzustand zwischen 3D-Engine und Handy-Server."""

from __future__ import annotations

import threading
import time
from dataclasses import dataclass, field
from typing import Any, Callable


@dataclass
class PlayerInputState:
    """Aktuelle Sensordaten eines gekoppelten Smartphones."""

    player_id: int
    connected: bool = False
    name: str = ""
    steering: float = 0.0          # -1.0 (links) .. +1.0 (rechts)
    throttle: float = 0.0          # 0.0 (kein Daumen), 0.5 (1 Daumen), 1.0 (2 Daumen)
    brake: float = 0.0             # 0.0 .. 1.0
    camera_pitch: float = 0.0      # -1.0 (runter) .. +1.0 (hoch)
    horn: bool = False
    boost_request: bool = False
    headlights_auto: bool = False  # Vom Lichtsensor des Handys
    mouth_level: float = 0.0       # 0.0 .. 1.0 (Sprachlautstärke fürs Auto-Maul)
    speaking: bool = False
    last_seen: float = 0.0
    boost_timer: float = 0.0       # Verbleibender Turbo-Boost (z. B. durch Rechenaufgabe)
    score: int = 0
    lap: int = 1
    speed_kmh: float = 0.0


@dataclass
class MathPromptState:
    """Aktuelle Rechenaufgabe für Turbo-Boosts oder Rennleitung."""

    question_id: str = ""
    question: str = ""
    answer: int = 0
    choices: list[int] = field(default_factory=list)
    active: bool = False
    target_player: int = 0  # 0 = alle, 1 = P1, 2 = P2
    created_at: float = 0.0


class SharedGameState:
    """Synchronisiert Handy-Sensoren, Sprache, Regeln und Spielstatus."""

    def __init__(self, player_names: list[str] | None = None) -> None:
        self._lock = threading.RLock()
        names = player_names or ["Flitzer Rot", "Donner Blau"]
        self.players: dict[int, PlayerInputState] = {
            1: PlayerInputState(player_id=1, name=names[0] if len(names) > 0 else "Spieler 1"),
            2: PlayerInputState(player_id=2, name=names[1] if len(names) > 1 else "Spieler 2"),
        }
        self.race_status: str = "ready"  # ready | countdown | racing | paused | finished
        self.track_id: str = "tehran"
        self.day_time: str = "day"       # day | sunset | night
        self.players_count: int = 1
        self.laps: int = 3
        self.music_track: str = "builtin:teheran_groove"
        self.rules_message: str = ""
        self.math_prompt: MathPromptState = MathPromptState()
        self.winner_name: str = ""
        self._haptics_queue: list[tuple[int, str, int]] = []
        self._command_queue: list[dict[str, Any]] = []
        self._voice_callback: Callable[[int, bytes, int], None] | None = None

    def set_voice_callback(self, cb: Callable[[int, bytes, int], None]) -> None:
        with self._lock:
            self._voice_callback = cb

    def push_voice_pcm(self, player_id: int, pcm_bytes: bytes, sample_rate: int = 16000) -> float:
        """Berechnet Lautstärke für die Mundbewegung und leitet Audio ans Playback weiter."""
        level = 0.0
        if pcm_bytes:
            import numpy as np

            samples = np.frombuffer(pcm_bytes, dtype=np.int16)
            if samples.size > 0:
                rms = float(np.sqrt(np.mean(samples.astype(np.float32) ** 2)))
                level = max(0.0, min(1.0, (rms - 250.0) / 7000.0))

        with self._lock:
            p = self.players.get(player_id)
            if p:
                p.mouth_level = level
                p.speaking = level > 0.06
                p.last_seen = time.monotonic()
            cb = self._voice_callback

        if cb and pcm_bytes:
            cb(player_id, pcm_bytes, sample_rate)
        return level

    def update_input(self, player_id: int, data: dict[str, Any]) -> None:
        with self._lock:
            p = self.players.get(player_id)
            if not p:
                return
            p.connected = True
            p.last_seen = time.monotonic()
            if "steering" in data:
                p.steering = max(-1.0, min(1.0, float(data["steering"])))
            if "throttle" in data:
                p.throttle = max(0.0, min(1.0, float(data["throttle"])))
            if "brake" in data:
                p.brake = max(0.0, min(1.0, float(data["brake"])))
            if "camera_pitch" in data:
                p.camera_pitch = max(-1.0, min(1.0, float(data["camera_pitch"])))
            if "horn" in data:
                p.horn = bool(data["horn"])
            if "boost" in data and data["boost"]:
                p.boost_request = True
            if "headlights_auto" in data:
                p.headlights_auto = bool(data["headlights_auto"])
            if "mouth_level" in data:
                lvl = max(0.0, min(1.0, float(data["mouth_level"])))
                p.mouth_level = lvl
                p.speaking = lvl > 0.06

    def set_connected(self, player_id: int, connected: bool) -> None:
        with self._lock:
            p = self.players.get(player_id)
            if p:
                p.connected = connected
                if not connected:
                    p.steering = 0.0
                    p.throttle = 0.0
                    p.brake = 0.0
                    p.mouth_level = 0.0
                    p.speaking = False

    def get_player_snapshot(self, player_id: int) -> PlayerInputState:
        with self._lock:
            p = self.players[player_id]
            # Auto-Reset Mund nach 0.35s ohne Audio
            if time.monotonic() - p.last_seen > 0.35:
                p.mouth_level *= 0.85
                if p.mouth_level < 0.03:
                    p.mouth_level = 0.0
                    p.speaking = False
            return PlayerInputState(**p.__dict__)

    def consume_boost_request(self, player_id: int) -> bool:
        with self._lock:
            p = self.players.get(player_id)
            if p and p.boost_request:
                p.boost_request = False
                return True
            return False

    def grant_boost(self, player_id: int, seconds: float = 3.5, points: int = 10) -> None:
        with self._lock:
            p = self.players.get(player_id)
            if p:
                p.boost_timer = max(p.boost_timer, seconds)
                p.score += points
        self.queue_haptic(player_id, "boost", 220)

    def update_telemetry(self, player_id: int, speed_kmh: float, lap: int) -> None:
        with self._lock:
            p = self.players.get(player_id)
            if p:
                p.speed_kmh = speed_kmh
                p.lap = lap

    def queue_haptic(self, player_id: int, kind: str, duration_ms: int = 120) -> None:
        with self._lock:
            self._haptics_queue.append((player_id, kind, duration_ms))
            if len(self._haptics_queue) > 32:
                self._haptics_queue = self._haptics_queue[-32:]

    def pop_haptics(self) -> list[tuple[int, str, int]]:
        with self._lock:
            items = list(self._haptics_queue)
            self._haptics_queue.clear()
            return items

    def queue_command(self, cmd: dict[str, Any]) -> None:
        with self._lock:
            self._command_queue.append(cmd)

    def pop_commands(self) -> list[dict[str, Any]]:
        with self._lock:
            items = list(self._command_queue)
            self._command_queue.clear()
            return items

    def set_math_prompt(self, prompt: MathPromptState) -> None:
        with self._lock:
            self.math_prompt = prompt

    def clear_math_prompt(self) -> None:
        with self._lock:
            self.math_prompt = MathPromptState()

    def to_status_dict(self) -> dict[str, Any]:
        with self._lock:
            return {
                "race_status": self.race_status,
                "track_id": self.track_id,
                "day_time": self.day_time,
                "players_count": self.players_count,
                "laps": self.laps,
                "music_track": self.music_track,
                "rules_message": self.rules_message,
                "winner_name": self.winner_name,
                "players": {
                    str(pid): {
                        "connected": p.connected,
                        "name": p.name,
                        "speed_kmh": round(p.speed_kmh, 1),
                        "lap": p.lap,
                        "score": p.score,
                        "speaking": p.speaking,
                        "mouth_level": round(p.mouth_level, 2),
                        "boost_timer": round(p.boost_timer, 1),
                    }
                    for pid, p in self.players.items()
                },
                "math_prompt": {
                    "active": self.math_prompt.active,
                    "question_id": self.math_prompt.question_id,
                    "question": self.math_prompt.question,
                    "choices": self.math_prompt.choices,
                    "target_player": self.math_prompt.target_player,
                },
            }
