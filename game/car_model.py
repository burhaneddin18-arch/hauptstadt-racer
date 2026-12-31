"""3D-Rennauto mit freundlichen Augen und animierbarem Mund (Lip-Sync)."""

from __future__ import annotations

import math

from ursina import Entity, color


def _hex_color(hex_str: str, fallback=color.red):
    try:
        return color.hex(hex_str)
    except Exception:
        return fallback


class TalkingRaceCar(Entity):
    """Prozedurales 3D-Rennauto mit sprechendem Mund, Augen, Rädern und Scheinwerfern."""

    def __init__(self, body_hex: str = "#e53935", name: str = "Flitzer Rot", **kwargs) -> None:
        super().__init__(**kwargs)
        self.car_name = name
        body_col = _hex_color(body_hex, color.red)

        # Fahrgestell (tiefer, sportlicher Körper)
        self.chassis = Entity(
            parent=self,
            model="cube",
            color=body_col,
            scale=(2.15, 0.62, 4.4),
            position=(0, 0.56, 0),
        )
        # Rennstreifen über Motorhaube & Dach
        Entity(
            parent=self,
            model="cube",
            color=color.white,
            scale=(0.38, 0.04, 4.35),
            position=(0, 0.88, 0),
        )
        # Sportliche Kabine
        self.cabin = Entity(
            parent=self,
            model="cube",
            color=body_col,
            scale=(1.75, 0.65, 2.05),
            position=(0, 1.12, -0.22),
        )
        # Heckspoiler
        Entity(
            parent=self,
            model="cube",
            color=color.rgb(40, 40, 40),
            scale=(2.05, 0.10, 0.42),
            position=(0, 1.15, -2.02),
        )
        for sx in (-0.75, 0.75):
            Entity(
                parent=self,
                model="cube",
                color=color.rgb(30, 30, 30),
                scale=(0.12, 0.35, 0.2),
                position=(sx, 0.96, -1.96),
            )

        # Windschutzscheibe (weiß = Augen-Hintergrund im freundlichen Auto-Stil)
        Entity(
            parent=self,
            model="cube",
            color=color.rgb(245, 248, 255),
            scale=(1.62, 0.48, 0.08),
            position=(0, 1.12, 0.82),
            rotation=(-12, 0, 0),
        )
        # Pupillen (schauen in die Lenkrichtung & blinzeln)
        self.pupil_left = Entity(
            parent=self,
            model="sphere",
            color=color.rgb(25, 118, 210),
            scale=(0.24, 0.26, 0.09),
            position=(-0.38, 1.14, 0.88),
        )
        self.pupil_right = Entity(
            parent=self,
            model="sphere",
            color=color.rgb(25, 118, 210),
            scale=(0.24, 0.26, 0.09),
            position=(0.38, 1.14, 0.88),
        )

        # Animierbarer SPRECHENDER MUND vorne an der Stoßstange!
        self.mouth_frame = Entity(
            parent=self,
            model="cube",
            color=color.rgb(255, 255, 255),
            scale=(1.22, 0.14, 0.09),
            position=(0, 0.44, 2.22),
        )
        self.mouth_cavity = Entity(
            parent=self,
            model="cube",
            color=color.rgb(90, 18, 24),
            scale=(1.08, 0.05, 0.10),
            position=(0, 0.44, 2.23),
        )
        self.mouth_tongue = Entity(
            parent=self,
            model="cube",
            color=color.rgb(240, 98, 146),
            scale=(0.55, 0.03, 0.11),
            position=(0, 0.40, 2.24),
            visible=False,
        )

        # Scheinwerfer (an/aus je nach Tageszeit oder Handy-Lichtsensor)
        self.headlights: list[Entity] = []
        for sx in (-0.78, 0.78):
            hl = Entity(
                parent=self,
                model="sphere",
                color=color.rgb(255, 245, 190),
                scale=(0.32, 0.20, 0.12),
                position=(sx, 0.62, 2.21),
            )
            self.headlights.append(hl)
            # Rücklichter
            Entity(
                parent=self,
                model="cube",
                color=color.rgb(220, 20, 20),
                scale=(0.36, 0.16, 0.08),
                position=(sx, 0.64, -2.21),
            )

        # Turbo-Boost-Flamme hinten
        self.boost_flame = Entity(
            parent=self,
            model="cone",
            color=color.rgb(255, 160, 0),
            scale=(0.45, 1.35, 0.45),
            position=(0, 0.35, -2.75),
            rotation=(-90, 0, 0),
            visible=False,
        )

        # 4 drehbare Räder
        self.wheels: list[Entity] = []
        wheel_positions = [
            (-1.12, 0.38, 1.32),
            (1.12, 0.38, 1.32),
            (-1.12, 0.38, -1.32),
            (1.12, 0.38, -1.32),
        ]
        for wx, wy, wz in wheel_positions:
            w = Entity(
                parent=self,
                model="cube",
                color=color.rgb(28, 28, 30),
                scale=(0.36, 0.72, 0.72),
                position=(wx, wy, wz),
            )
            Entity(
                parent=w,
                model="cube",
                color=color.rgb(220, 220, 225),
                scale=(1.08, 0.45, 0.45),
            )
            self.wheels.append(w)

        self._blink_timer = 2.5
        self._mouth_smooth = 0.0

    def update_visuals(
        self,
        dt: float,
        speed: float,
        steering: float,
        mouth_level: float,
        headlights_on: bool = False,
        boost_active: bool = False,
    ) -> None:
        """Animiert Räder, Augen, Scheinwerfer, Turbo-Flamme und den sprechenden Mund."""
        # Räder drehen
        spin = speed * dt * 28.0
        for idx, w in enumerate(self.wheels):
            w.rotation_x += spin
            if idx < 2:
                w.rotation_y = steering * 24.0

        # Augen schauen in die Kurve + natürliches Blinzeln
        look_offset = steering * 0.14
        self.pupil_left.x = -0.38 + look_offset
        self.pupil_right.x = 0.38 + look_offset

        self._blink_timer -= dt
        if self._blink_timer < 0.0:
            self._blink_timer = 3.2
        blinking = self._blink_timer < 0.12
        eye_h = 0.04 if blinking else 0.26
        self.pupil_left.scale_y = eye_h
        self.pupil_right.scale_y = eye_h

        # Lip-Sync: Mund öffnet sich weich proportional zur Mikrofon-Lautstärke
        target = max(0.0, min(1.0, mouth_level))
        self._mouth_smooth += (target - self._mouth_smooth) * min(1.0, dt * 18.0)
        open_amt = self._mouth_smooth
        self.mouth_frame.scale_y = 0.14 + open_amt * 0.28
        self.mouth_cavity.scale_y = 0.05 + open_amt * 0.22
        self.mouth_cavity.scale_x = 1.08 - open_amt * 0.18
        self.mouth_tongue.visible = open_amt > 0.25
        self.mouth_tongue.scale_y = 0.03 + open_amt * 0.08

        # Scheinwerfer
        hl_col = color.rgb(255, 255, 210) if headlights_on else color.rgb(200, 195, 170)
        for hl in self.headlights:
            hl.color = hl_col

        # Turbo-Flamme
        self.boost_flame.visible = boost_active
        if boost_active:
            self.boost_flame.scale_y = 1.15 + 0.35 * math.sin(self._blink_timer * 40.0)
