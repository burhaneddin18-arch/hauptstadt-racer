"""Vollbild-HUD, versteckter 3-Sekunden-Einstellungspunkt (Kindersicherung) & Menü."""

from __future__ import annotations

from pathlib import Path
from typing import Any, Callable

from ursina import Button, Entity, Text, color, held_keys, mouse

from .settings import list_music_options, list_tracks


class GameUIOverlay:
    """Verwaltet HUD, Long-Press-Kindersicherungspunkt, QR-Codes & Einstellungsmenü."""

    def __init__(
        self,
        hold_seconds: float,
        on_apply_settings: Callable[[dict[str, Any]], None],
        on_restart_race: Callable[[], None],
        qr_paths: dict[str, Path | None],
        urls: dict[str, str],
    ) -> None:
        self.hold_seconds = max(1.0, float(hold_seconds))
        self.on_apply_settings = on_apply_settings
        self.on_restart_race = on_restart_race
        self.qr_paths = qr_paths
        self.urls = urls
        self.settings_open = False
        self._hold_progress = 0.0

        # HUD oben links: Stadt, Tempo, Runde, Verbindung
        self.hud_text = Text(
            text="Teheran · 0 km/h · Runde 1/3",
            position=(-0.86, 0.46),
            scale=1.15,
            color=color.white,
            background=True,
        )
        self.p2_hud_text = Text(
            text="",
            position=(-0.86, 0.40),
            scale=1.0,
            color=color.rgb(160, 220, 255),
            background=True,
        )
        self.banner_text = Text(
            text="",
            position=(0.0, 0.36),
            origin=(0, 0),
            scale=1.35,
            color=color.rgb(255, 235, 110),
            background=True,
        )
        self.hint_text = Text(
            text="Handy-Lenkrad: QR-Code im Menü · Tastatur: WASD / Pfeile · Leertaste: Hupe · M: Mund-Test · R: Rechen-Boost",
            position=(0.0, -0.46),
            origin=(0, 0),
            scale=0.8,
            color=color.rgb(220, 225, 235),
        )

        # Versteckter kleiner Punkt in der oberen rechten Ecke (3s gedrückt halten!)
        self.corner_dot = Button(
            parent=None,
            model="circle",
            color=color.rgba(255, 255, 255, 110),
            scale=0.032,
            position=(0.84, 0.45),
            highlight_color=color.rgba(255, 255, 255, 210),
            pressed_color=color.rgb(255, 210, 60),
        )
        self.hold_bar_bg = Entity(
            parent=self.corner_dot,
            model="quad",
            color=color.rgba(0, 0, 0, 140),
            scale=(2.2, 0.25),
            position=(-0.5, -0.95),
            visible=False,
        )
        self.hold_bar_fill = Entity(
            parent=self.hold_bar_bg,
            model="quad",
            color=color.rgb(255, 210, 60),
            scale=(0.01, 0.8),
            origin=(-0.5, 0),
            position=(-0.48, 0),
        )

        # Einstellungs-Panel (Kindersicherung)
        self.panel = Entity(
            model="quad",
            color=color.rgba(15, 23, 42, 238),
            scale=(1.25, 0.82),
            position=(0, 0),
            z=-1,
            visible=False,
        )
        self.panel_title = Text(
            parent=self.panel,
            text="Einstellungen & Handy-Kopplung (Kindersicherung)",
            position=(-0.46, 0.42),
            scale=1.25,
            color=color.rgb(255, 220, 100),
        )
        self._draft: dict[str, Any] = {}
        self._track_ids: list[str] = [t["id"] for t in list_tracks()]
        self._music_opts: list[tuple[str, str]] = list_music_options()
        self._build_controls()

    def _build_controls(self) -> None:
        self.track_btn = Button(
            parent=self.panel, text="Stadt: Teheran",
            position=(-0.24, 0.24), scale=(0.42, 0.085),
            color=color.rgb(37, 99, 235), on_click=self._cycle_track,
        )
        self.day_btn = Button(
            parent=self.panel, text="Zeit: Tag",
            position=(0.24, 0.24), scale=(0.42, 0.085),
            color=color.rgb(217, 119, 6), on_click=self._cycle_day_time,
        )
        self.music_btn = Button(
            parent=self.panel, text="Musik: Teheran Groove",
            position=(-0.24, 0.12), scale=(0.42, 0.085),
            color=color.rgb(124, 58, 237), on_click=self._cycle_music,
        )
        self.players_btn = Button(
            parent=self.panel, text="Modus: 1 Spieler",
            position=(0.24, 0.12), scale=(0.42, 0.085),
            color=color.rgb(16, 185, 129), on_click=self._toggle_players,
        )
        self.laps_btn = Button(
            parent=self.panel, text="Runden: 3",
            position=(-0.24, 0.00), scale=(0.42, 0.085),
            color=color.rgb(71, 85, 105), on_click=self._cycle_laps,
        )
        self.math_btn = Button(
            parent=self.panel, text="Rechen-Boost: AN",
            position=(0.24, 0.00), scale=(0.42, 0.085),
            color=color.rgb(147, 51, 234), on_click=self._toggle_math,
        )

        # Handy-Verbindungs-URLs & QR-Code-Hinweis
        urls_info = (
            f"Spieler 1 (Note 20): {self.urls.get('p1', '-')}\n"
            f"Spieler 2 (2. Handy): {self.urls.get('p2', '-')}\n"
            f"Rennleitung / Eltern: {self.urls.get('director', '-')}"
        )
        self.urls_text = Text(
            parent=self.panel,
            text=urls_info,
            position=(-0.46, -0.14),
            scale=0.82,
            color=color.rgb(200, 225, 255),
        )

        # QR-Code Bilder nebeneinander anzeigen, falls erzeugt
        qr_positions = [("p1", -0.30), ("p2", 0.0), ("director", 0.30)]
        for key, qx in qr_positions:
            p = self.qr_paths.get(key)
            if p and p.exists():
                Entity(
                    parent=self.panel,
                    model="quad",
                    texture=str(p),
                    scale=(0.18, 0.24),
                    position=(qx, -0.30),
                )

        Button(
            parent=self.panel, text="Speichern & Schließen",
            position=(-0.22, -0.44), scale=(0.38, 0.075),
            color=color.rgb(22, 163, 74), on_click=self._apply_and_close,
        )
        Button(
            parent=self.panel, text="Rennen neu starten",
            position=(0.22, -0.44), scale=(0.38, 0.075),
            color=color.rgb(220, 38, 38), on_click=self._restart_and_close,
        )

    def sync_from_config(self, cfg: dict[str, Any]) -> None:
        self._draft = dict(cfg)
        self._music_opts = list_music_options()
        self._refresh_labels()

    def _refresh_labels(self) -> None:
        self.track_btn.text = f"Stadt: {self._draft.get('track', 'tehran').title()}"
        day_map = {"day": "Tag", "sunset": "Sonnenuntergang", "night": "Nacht"}
        self.day_btn.text = f"Zeit: {day_map.get(self._draft.get('day_time', 'day'), 'Tag')}"
        cur_m = self._draft.get("music_track", "builtin:teheran_groove")
        label = next((lbl for mid, lbl in self._music_opts if mid == cur_m), cur_m)
        self.music_btn.text = f"Musik: {label[:22]}"
        p_cnt = int(self._draft.get("players", 1))
        self.players_btn.text = f"Modus: {p_cnt} Spieler" + (" (Split)" if p_cnt == 2 else "")
        self.laps_btn.text = f"Runden: {self._draft.get('laps', 3)}"
        self.math_btn.text = f"Rechen-Boost: {'AN' if self._draft.get('math_challenges_enabled', True) else 'AUS'}"

    def _cycle_track(self) -> None:
        if not self._track_ids:
            return
        cur = self._draft.get("track", "tehran")
        idx = (self._track_ids.index(cur) + 1) % len(self._track_ids) if cur in self._track_ids else 0
        self._draft["track"] = self._track_ids[idx]
        self._refresh_labels()

    def _cycle_day_time(self) -> None:
        order = ["day", "sunset", "night"]
        cur = self._draft.get("day_time", "day")
        self._draft["day_time"] = order[(order.index(cur) + 1) % len(order)] if cur in order else "day"
        self._refresh_labels()

    def _cycle_music(self) -> None:
        self._music_opts = list_music_options()
        ids = [mid for mid, _ in self._music_opts]
        cur = self._draft.get("music_track", ids[0])
        self._draft["music_track"] = ids[(ids.index(cur) + 1) % len(ids)] if cur in ids else ids[0]
        self._refresh_labels()

    def _toggle_players(self) -> None:
        self._draft["players"] = 2 if int(self._draft.get("players", 1)) == 1 else 1
        self._refresh_labels()

    def _cycle_laps(self) -> None:
        order = [1, 2, 3, 5]
        cur = int(self._draft.get("laps", 3))
        self._draft["laps"] = order[(order.index(cur) + 1) % len(order)] if cur in order else 3
        self._refresh_labels()

    def _toggle_math(self) -> None:
        self._draft["math_challenges_enabled"] = not self._draft.get("math_challenges_enabled", True)
        self._refresh_labels()

    def _apply_and_close(self) -> None:
        self.settings_open = False
        self.panel.visible = False
        self.on_apply_settings(dict(self._draft))

    def _restart_and_close(self) -> None:
        self.settings_open = False
        self.panel.visible = False
        self.on_restart_race()

    def update(self, dt: float, hud_line: str, p2_line: str = "", banner: str = "") -> None:
        self.hud_text.text = hud_line
        self.p2_hud_text.text = p2_line
        self.banner_text.text = banner

        # Versteckter Punkt in der Ecke: 3 Sekunden gedrückt halten -> Einstellungen öffnen
        holding = (self.corner_dot.hovered and mouse.left) or held_keys["f10"]
        if holding and not self.settings_open:
            self._hold_progress = min(1.0, self._hold_progress + dt / self.hold_seconds)
            self.hold_bar_bg.visible = True
            self.hold_bar_fill.scale_x = max(0.01, self._hold_progress * 0.96)
            if self._hold_progress >= 1.0:
                self._hold_progress = 0.0
                self.hold_bar_bg.visible = False
                self.settings_open = True
                self.panel.visible = True
        else:
            self._hold_progress = max(0.0, self._hold_progress - dt * 1.5)
            if self._hold_progress <= 0.02:
                self.hold_bar_bg.visible = False
            self.hold_bar_fill.scale_x = max(0.01, self._hold_progress * 0.96)
