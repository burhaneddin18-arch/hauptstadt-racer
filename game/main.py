"""Hauptstadt-Racer: 3D Kinderspiel-Rennspiel mit sprechenden Autos & Samsung Note 20 Lenkrad."""

from __future__ import annotations

import math
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any

# Erlaubt sowohl `python -m game.main` als auch direktes Starten (`python game/main.py`)
if __package__ in (None, ""):
    _ROOT = str(Path(__file__).resolve().parent.parent)
    if _ROOT not in sys.path:
        sys.path.insert(0, _ROOT)

from ursina import Entity, Sky, Ursina, Vec3, camera, color, held_keys, time, window

from server.controller_server import ControllerServer

from game.audio_engine import GameAudioEngine
from game.car_model import TalkingRaceCar
from game.math_challenge import generate_math_prompt
from game.settings import load_config, load_track, save_config
from game.state import SharedGameState
from game.ui_overlay import GameUIOverlay
from game.world_builder import TrackGeometry, build_track_world


@dataclass
class RacerBody:
    player_id: int
    car: TalkingRaceCar
    speed: float = 0.0
    heading: float = 0.0
    lap: int = 1
    next_wp: int = 1
    is_ai: bool = False
    ai_speed_factor: float = 0.72
    finished: bool = False


class HauptstadtRacerGame:
    def __init__(self) -> None:
        self.cfg: dict[str, Any] = load_config()
        self.state = SharedGameState(player_names=self.cfg.get("player_names"))
        self.state.track_id = self.cfg.get("track", "tehran")
        self.state.day_time = self.cfg.get("day_time", "day")
        self.state.players_count = int(self.cfg.get("players", 1))
        self.state.laps = int(self.cfg.get("laps", 3))
        self.state.music_track = self.cfg.get("music_track", "builtin:teheran_groove")

        # Audio-Engine starten
        self.audio = GameAudioEngine(
            music_volume=float(self.cfg.get("music_volume", 0.35)),
            sfx_volume=float(self.cfg.get("sfx_volume", 0.8)),
            voice_volume=float(self.cfg.get("voice_volume", 1.0)),
            voice_pitch_shift=float(self.cfg.get("voice_pitch_shift", 1.15)),
        )
        self.audio.init()
        self.audio.play_music(self.state.music_track)
        self.state.set_voice_callback(self.audio.push_voice)

        # HTTPS-Server für Samsung Note 20 starten & QR-Codes erzeugen
        port = int(self.cfg.get("server_port", 8443))
        self.server = ControllerServer(self.state, port=port)
        qr_dir = Path(__file__).resolve().parent.parent / "certs" / "qr"
        qr_paths = {
            "p1": self.server.save_qr_png(self.server.player_url(1), qr_dir / "p1.png"),
            "p2": self.server.save_qr_png(self.server.player_url(2), qr_dir / "p2.png"),
            "director": self.server.save_qr_png(self.server.director_url(), qr_dir / "director.png"),
        }
        self.server.start()

        # Ursina 3D-Fenster
        self.app = Ursina(
            title="Hauptstadt-Racer (Teheran)",
            fullscreen=bool(self.cfg.get("fullscreen", True)),
            borderless=False,
        )
        window.exit_button.visible = False
        self.sky = Sky()

        self.track_geom: TrackGeometry | None = None
        self.racers: list[RacerBody] = []
        self._horn_cooldown = 0.0
        self._bump_cooldown = 0.0
        self._banner_timer = 0.0
        self._cam_pitch_smooth = 0.0

        self.ui = GameUIOverlay(
            hold_seconds=float(self.cfg.get("settings_hold_seconds", 3.0)),
            on_apply_settings=self.apply_settings,
            on_restart_race=self.rebuild_race,
            qr_paths=qr_paths,
            urls={
                "p1": self.server.player_url(1),
                "p2": self.server.player_url(2),
                "director": self.server.director_url(),
            },
        )
        self.ui.sync_from_config(self.cfg)

        self.rebuild_race()

        # Print handy connection info in console too
        print("=" * 60)
        print("🏎️  HAUPTSTADT-RACER gestartet!")
        print(f"   Spieler 1 (Note 20): {self.server.player_url(1)}")
        print(f"   Spieler 2 (2. Handy): {self.server.player_url(2)}")
        print(f"   Rennleitung / Eltern: {self.server.director_url()}")
        print("=" * 60)

    def _clear_world(self) -> None:
        if self.track_geom:
            for e in self.track_geom.entities:
                e.disable()
            self.track_geom = None
        for r in self.racers:
            r.car.disable()
        self.racers.clear()

    def _apply_sky(self, track_data: dict[str, Any], day_time: str) -> None:
        key = {"day": "sky_day", "sunset": "sky_sunset", "night": "sky_night"}.get(day_time, "sky_day")
        hex_sky = track_data.get(key, "#8ec5fc")
        try:
            self.sky.color = color.hex(hex_sky)
        except Exception:
            self.sky.color = color.azure

    def rebuild_race(self) -> None:
        self._clear_world()
        track_data = load_track(self.state.track_id)
        self._apply_sky(track_data, self.state.day_time)
        self.track_geom = build_track_world(track_data, day_time=self.state.day_time)

        pts = self.track_geom.centerline
        x0, z0 = pts[0]
        x1, z1 = pts[1]
        start_yaw = math.degrees(math.atan2(x1 - x0, z1 - z0))
        dx, dz = x1 - x0, z1 - z0
        ln = max(0.001, math.hypot(dx, dz))
        nx, nz = dz / ln, -dx / ln

        colors = self.cfg.get("player_colors", ["#e53935", "#1e88e5"])
        names = self.cfg.get("player_names", ["Flitzer Rot", "Donner Blau"])

        # Spieler 1 (roter Flitzer)
        p1_car = TalkingRaceCar(
            body_hex=colors[0],
            name=names[0],
            position=(x0 - nx * 3.0, 0.08, z0 - nz * 3.0),
            rotation=(0, start_yaw, 0),
        )
        self.racers.append(RacerBody(player_id=1, car=p1_car, heading=start_yaw, is_ai=False))

        # Spieler 2 (echter 2-Spieler-Modus oder KI-Rivale)
        is_p2_human = self.state.players_count >= 2
        p2_car = TalkingRaceCar(
            body_hex=colors[1] if len(colors) > 1 else "#1e88e5",
            name=names[1] if len(names) > 1 else "Donner Blau",
            position=(x0 + nx * 3.0, 0.08, z0 + nz * 3.0),
            rotation=(0, start_yaw, 0),
        )
        self.racers.append(RacerBody(player_id=2, car=p2_car, heading=start_yaw, is_ai=not is_p2_human, ai_speed_factor=0.72))

        # Weiteres KI-Auto (gelber Freund)
        ai_car = TalkingRaceCar(
            body_hex="#fdd835",
            name="Sonne Gelb",
            position=(x0 - dx / ln * 7.0, 0.08, z0 - dz / ln * 7.0),
            rotation=(0, start_yaw, 0),
        )
        self.racers.append(RacerBody(player_id=3, car=ai_car, heading=start_yaw, is_ai=True, ai_speed_factor=0.66))

        self.state.race_status = "racing"
        self.state.winner_name = ""
        self.audio.play_countdown(go=True)

    def apply_settings(self, new_cfg: dict[str, Any]) -> None:
        self.cfg.update(new_cfg)
        save_config(self.cfg)
        self.state.track_id = self.cfg.get("track", "tehran")
        self.state.day_time = self.cfg.get("day_time", "day")
        self.state.players_count = int(self.cfg.get("players", 1))
        self.state.laps = int(self.cfg.get("laps", 3))
        self.state.music_track = self.cfg.get("music_track", "builtin:teheran_groove")
        self.audio.play_music(self.state.music_track)
        self.rebuild_race()

    def _process_director_commands(self) -> None:
        for cmd in self.state.pop_commands():
            c = cmd.get("cmd")
            if c == "start_race":
                self.rebuild_race()
            elif c == "pause_race":
                self.state.race_status = "paused" if self.state.race_status == "racing" else "racing"
            elif c == "set_track":
                self.cfg["track"] = cmd.get("track_id", "tehran")
                self.state.track_id = self.cfg["track"]
                save_config(self.cfg)
                self.rebuild_race()
            elif c == "set_day_time":
                self.cfg["day_time"] = cmd.get("day_time", "day")
                self.state.day_time = self.cfg["day_time"]
                save_config(self.cfg)
                if self.track_geom:
                    self._apply_sky(self.track_geom.track_data, self.state.day_time)
            elif c == "set_players":
                self.cfg["players"] = int(cmd.get("players", 1))
                self.state.players_count = self.cfg["players"]
                save_config(self.cfg)
                self.rebuild_race()
            elif c == "set_laps":
                self.cfg["laps"] = int(cmd.get("laps", 3))
                self.state.laps = self.cfg["laps"]
                save_config(self.cfg)

    def _step_racer(self, racer: RacerBody, dt: float) -> tuple[float, float, float, bool]:
        """Aktualisiert Physik & KI eines Autos. Liefert (throttle, steering, mouth_level, headlights)."""
        pts = self.track_geom.centerline
        if racer.is_ai:
            tx, tz = pts[racer.next_wp % len(pts)]
            dx, dz = tx - racer.car.x, tz - racer.car.z
            target_yaw = math.degrees(math.atan2(dx, dz))
            diff = (target_yaw - racer.heading + 180) % 360 - 180
            steering = max(-1.0, min(1.0, diff / 35.0))
            throttle = racer.ai_speed_factor
            brake = 0.0
            mouth_level = 0.12 if int(racer.car.x) % 19 == 0 else 0.0
            headlights = self.state.day_time == "night"
            boost_active = False
        else:
            inp = self.state.get_player_snapshot(racer.player_id)
            steering = inp.steering
            throttle = inp.throttle
            brake = inp.brake
            mouth_level = inp.mouth_level
            headlights = inp.headlights_auto or self.state.day_time == "night"
            boost_active = inp.boost_timer > 0.0
            if boost_active:
                self.state.players[racer.player_id].boost_timer = max(0.0, inp.boost_timer - dt)

            # Tastatur-Fallback (für sofortiges Testen ohne Handy)
            if racer.player_id == 1:
                if held_keys["a"] or held_keys["left arrow"]:
                    steering = -0.85
                elif held_keys["d"] or held_keys["right arrow"]:
                    steering = 0.85
                if held_keys["w"] or held_keys["up arrow"]:
                    throttle = 1.0
                if held_keys["s"] or held_keys["down arrow"]:
                    brake = 1.0
                if held_keys["m"]:
                    mouth_level = max(mouth_level, 0.55 + 0.35 * math.sin(time.time() * 14.0))
                if held_keys["space"] and self._horn_cooldown <= 0:
                    self.audio.play_horn()
                    self._horn_cooldown = 0.45
                if inp.horn and self._horn_cooldown <= 0:
                    self.audio.play_horn()
                    self._horn_cooldown = 0.45

        max_speed = 46.0 if boost_active else 34.0
        accel = 28.0 if boost_active else 20.0
        if throttle > 0.0:
            racer.speed += accel * throttle * dt
        if brake > 0.0:
            racer.speed -= 34.0 * brake * dt
        if throttle == 0.0 and brake == 0.0:
            racer.speed *= max(0.0, 1.0 - 1.35 * dt)
        racer.speed = max(-8.0, min(max_speed, racer.speed))

        turn_rate = 95.0 * (0.35 + 0.65 * min(1.0, abs(racer.speed) / 14.0))
        if abs(racer.speed) > 0.3:
            sign = 1.0 if racer.speed >= 0 else -1.0
            racer.heading += steering * turn_rate * dt * sign

        rad = math.radians(racer.heading)
        racer.car.x += math.sin(rad) * racer.speed * dt
        racer.car.z += math.cos(rad) * racer.speed * dt
        racer.car.rotation_y = racer.heading

        # Sanfte Streckenbegrenzung (verhindert Wegfahren ins Nichts)
        nearest_dist = min(math.hypot(racer.car.x - px, racer.car.z - pz) for px, pz in pts[::2])
        if nearest_dist > self.track_geom.road_width * 0.95:
            racer.speed *= 0.88
            if not racer.is_ai and self._bump_cooldown <= 0:
                self.audio.play_bump()
                self.state.queue_haptic(racer.player_id, "bump", 95)
                self._bump_cooldown = 0.35

        # Wegpunkt- & Runden-Fortschritt
        tx, tz = pts[racer.next_wp % len(pts)]
        if math.hypot(racer.car.x - tx, racer.car.z - tz) < 18.0:
            racer.next_wp = (racer.next_wp + 1) % len(pts)
            if racer.next_wp == 0:
                racer.lap += 1
                if racer.lap > self.state.laps and not racer.finished:
                    racer.finished = True
                    if not self.state.winner_name:
                        self.state.winner_name = racer.car.car_name
                        self.state.rules_message = f"ZIEL! {racer.car.car_name} hat gewonnen! 🏆"
                        self.state.race_status = "finished"

        racer.car.update_visuals(
            dt=dt,
            speed=racer.speed,
            steering=steering,
            mouth_level=mouth_level,
            headlights_on=headlights,
            boost_active=boost_active,
        )
        if not racer.is_ai:
            self.state.update_telemetry(racer.player_id, abs(racer.speed) * 3.6, min(racer.lap, self.state.laps))

        return throttle, steering, mouth_level, headlights

    def update(self) -> None:
        dt = min(0.05, float(time.dt))
        self._horn_cooldown = max(0.0, self._horn_cooldown - dt)
        self._bump_cooldown = max(0.0, self._bump_cooldown - dt)
        self._process_director_commands()

        # Taste R: Rechen-Boost-Aufgabe auslösen
        if held_keys["r"] and not self.state.math_prompt.active and self.cfg.get("math_challenges_enabled", True):
            self.state.set_math_prompt(generate_math_prompt(self.cfg.get("math_difficulty", "easy"), target_player=1))

        if held_keys["escape"]:
            self.audio.shutdown()
            self.server.stop()
            raise SystemExit(0)

        p1 = self.racers[0]
        p2 = self.racers[1]

        if self.state.race_status == "racing" and not self.ui.settings_open:
            drifting = False
            for r in self.racers:
                _, st, _, _ = self._step_racer(r, dt)
                if r.player_id == 1 and abs(st) > 0.65:
                    drifting = True
            self.audio.update_engine(abs(p1.speed) / 34.0, drifting=drifting)

        # Kamera folgt Spieler 1 (+ Pitch-Winkel vom Samsung Note 20!)
        inp1 = self.state.get_player_snapshot(1)
        self._cam_pitch_smooth += (inp1.camera_pitch - self._cam_pitch_smooth) * min(1.0, dt * 8.0)
        rad = math.radians(p1.heading)
        cam_dist = 13.5 if self.state.players_count == 1 else 16.5
        cam_height = 5.4 + self._cam_pitch_smooth * 3.8
        target_pos = Vec3(
            p1.car.x - math.sin(rad) * cam_dist,
            max(2.2, cam_height),
            p1.car.z - math.cos(rad) * cam_dist,
        )
        camera.position = camera.position + (target_pos - camera.position) * min(1.0, dt * 8.0)
        look_target = Vec3(
            p1.car.x + math.sin(rad) * 6.0,
            1.6 - self._cam_pitch_smooth * 1.4,
            p1.car.z + math.cos(rad) * 6.0,
        )
        camera.look_at(look_target)

        # HUD aktualisieren
        track_name = self.track_geom.track_data.get("name", "Teheran") if self.track_geom else "Teheran"
        p1_conn = "📱" if inp1.connected else "⌨️"
        hud_line = f"{track_name} · P1 {p1_conn} {int(abs(p1.speed) * 3.6)} km/h · Runde {min(p1.lap, self.state.laps)}/{self.state.laps}"
        p2_line = ""
        if self.state.players_count >= 2:
            inp2 = self.state.get_player_snapshot(2)
            p2_conn = "📱" if inp2.connected else "⚪"
            p2_line = f"P2 {p2_conn} {int(abs(p2.speed) * 3.6)} km/h · Runde {min(p2.lap, self.state.laps)}/{self.state.laps}"

        banner = self.state.rules_message
        if self.state.math_prompt.active and not banner:
            banner = f"Rechen-Boost: {self.state.math_prompt.question}"

        self.ui.update(dt, hud_line=hud_line, p2_line=p2_line, banner=banner)

    def run(self) -> None:
        # Ursina ruft globale update()-Funktion auf
        import __main__

        __main__.update = self.update
        try:
            self.app.run()
        finally:
            self.audio.shutdown()
            self.server.stop()


def main() -> None:
    game = HauptstadtRacerGame()
    game.run()


if __name__ == "__main__":
    main()
