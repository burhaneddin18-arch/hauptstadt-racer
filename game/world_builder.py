"""Baut echte 3D-Hauptstadt-Strecken aus tracks/*.json (Start: Teheran)."""

from __future__ import annotations

import math
import random
from dataclasses import dataclass
from typing import Any

from ursina import Entity, Vec3, color


def _hex(h: str, fallback=color.gray):
    try:
        return color.hex(h)
    except Exception:
        return fallback


def sample_closed_spline(waypoints: list[list[float]], samples_per_seg: int = 8) -> list[tuple[float, float]]:
    """Erzeugt eine geschlossene, runde Rennstrecke per Catmull-Rom-Interpolation."""
    pts = [(float(x), float(z)) for x, z in waypoints]
    n = len(pts)
    if n < 3:
        return pts

    result: list[tuple[float, float]] = []
    for i in range(n):
        p0 = pts[(i - 1) % n]
        p1 = pts[i]
        p2 = pts[(i + 1) % n]
        p3 = pts[(i + 2) % n]
        for s in range(samples_per_seg):
            t = s / samples_per_seg
            t2 = t * t
            t3 = t2 * t
            x = 0.5 * (
                (2 * p1[0])
                + (-p0[0] + p2[0]) * t
                + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2
                + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3
            )
            z = 0.5 * (
                (2 * p1[1])
                + (-p0[1] + p2[1]) * t
                + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
                + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3
            )
            result.append((x, z))
    return result


@dataclass
class TrackGeometry:
    track_data: dict[str, Any]
    centerline: list[tuple[float, float]]
    road_width: float
    entities: list[Entity]


def _build_azadi_tower(parent: Entity, x: float, z: float, scale: float = 1.0) -> None:
    """Ikonischer Azadi-Turm in Teheran (weißer Marmor-Bogen über dem Platz)."""
    tower = Entity(parent=parent, position=(x, 0, z), scale=scale)
    marble = color.rgb(245, 244, 240)
    arch_dark = color.rgb(42, 62, 80)
    # Vier geschwungene Pfeiler (links/rechts der Fahrbahn, damit man durchfahren kann!)
    for sx in (-12.5, 12.5):
        Entity(parent=tower, model="cube", color=marble, scale=(4.6, 22.0, 6.2), position=(sx, 11.0, 0), rotation=(0, 0, -10 if sx < 0 else 10))
        Entity(parent=tower, model="cube", color=arch_dark, scale=(1.2, 8.0, 6.4), position=(sx * 0.72, 4.5, 0))
    # Mittleres Deck & Turmspitze
    Entity(parent=tower, model="cube", color=marble, scale=(24.5, 5.2, 6.8), position=(0, 22.5, 0))
    Entity(parent=tower, model="cube", color=color.rgb(46, 125, 130), scale=(18.0, 1.3, 7.0), position=(0, 22.8, 0))
    Entity(parent=tower, model="cube", color=marble, scale=(8.0, 14.0, 5.5), position=(0, 31.5, 0))
    Entity(parent=tower, model="cube", color=marble, scale=(4.6, 6.5, 4.6), position=(0, 41.0, 0))


def _build_milad_tower(parent: Entity, x: float, z: float, scale: float = 1.0) -> None:
    """Milad-Turm in Teheran (schlanker Turm mit Aussichtskorb)."""
    tower = Entity(parent=parent, position=(x, 0, z), scale=scale)
    concrete = color.rgb(220, 224, 228)
    glass = color.rgb(90, 145, 185)
    Entity(parent=tower, model="cube", color=concrete, scale=(10.0, 8.0, 10.0), position=(0, 4.0, 0))
    Entity(parent=tower, model="cube", color=concrete, scale=(4.4, 88.0, 4.4), position=(0, 48.0, 0))
    # Markanter runder Korb (Aussichtsplattform)
    Entity(parent=tower, model="sphere", color=glass, scale=(16.5, 11.0, 16.5), position=(0, 92.0, 0))
    Entity(parent=tower, model="cube", color=concrete, scale=(18.0, 1.5, 18.0), position=(0, 96.5, 0))
    # Antennenspitze
    Entity(parent=tower, model="cube", color=color.rgb(235, 235, 240), scale=(0.8, 34.0, 0.8), position=(0, 114.0, 0))


def _build_stephansdom(parent: Entity, x: float, z: float, scale: float = 1.0) -> None:
    tower = Entity(parent=parent, position=(x, 0, z), scale=scale)
    Entity(parent=tower, model="cube", color=color.rgb(218, 210, 194), scale=(18.0, 18.0, 30.0), position=(0, 9.0, 0))
    Entity(parent=tower, model="cube", color=color.rgb(198, 190, 174), scale=(6.0, 42.0, 6.0), position=(8.0, 21.0, 6.0))
    Entity(parent=tower, model="cone", color=color.rgb(120, 115, 105), scale=(7.0, 26.0, 7.0), position=(8.0, 54.0, 6.0))


def _build_riesenrad(parent: Entity, x: float, z: float, scale: float = 1.0) -> None:
    wheel = Entity(parent=parent, position=(x, 0, z), scale=scale)
    red = color.rgb(190, 45, 45)
    for sx in (-6.0, 6.0):
        Entity(parent=wheel, model="cube", color=color.rgb(90, 90, 95), scale=(1.2, 24.0, 1.2), position=(sx, 12.0, 0), rotation=(0, 0, -14 if sx < 0 else 14))
    Entity(parent=wheel, model="sphere", color=color.rgb(200, 50, 50), scale=(2.5, 2.5, 12.0), position=(0, 22.0, 0))
    for i in range(12):
        ang = i * (2 * math.pi / 12)
        gx = math.cos(ang) * 14.0
        gy = 22.0 + math.sin(ang) * 14.0
        Entity(parent=wheel, model="cube", color=red, scale=(2.0, 2.0, 2.6), position=(gx, gy, 0))


def _build_brandenburg_gate(parent: Entity, x: float, z: float, scale: float = 1.0) -> None:
    gate = Entity(parent=parent, position=(x, 0, z), scale=scale)
    sand = color.rgb(218, 200, 170)
    for sx in (-12.5, -7.5, 7.5, 12.5):
        Entity(parent=gate, model="cube", color=sand, scale=(2.4, 15.0, 5.2), position=(sx, 7.5, 0))
    Entity(parent=gate, model="cube", color=sand, scale=(29.0, 3.8, 6.2), position=(0, 16.5, 0))
    Entity(parent=gate, model="cube", color=color.rgb(75, 115, 95), scale=(6.0, 4.5, 3.5), position=(0, 20.5, 0))


def _build_tv_tower(parent: Entity, x: float, z: float, scale: float = 1.0) -> None:
    tower = Entity(parent=parent, position=(x, 0, z), scale=scale)
    Entity(parent=tower, model="cube", color=color.rgb(210, 214, 220), scale=(3.6, 82.0, 3.6), position=(0, 41.0, 0))
    Entity(parent=tower, model="sphere", color=color.rgb(230, 234, 240), scale=(13.5, 13.5, 13.5), position=(0, 74.0, 0))
    Entity(parent=tower, model="cube", color=color.rgb(230, 60, 60), scale=(0.8, 30.0, 0.8), position=(0, 96.0, 0))


def build_track_world(track_data: dict[str, Any], day_time: str = "day") -> TrackGeometry:
    """Erstellt Boden, Straße, Curbs, Wahrzeichen, Berge, Bäume, Gebäude und Start-Bogen."""
    root = Entity()
    entities: list[Entity] = [root]

    road_width = float(track_data.get("road_width", 16.0))
    centerline = sample_closed_spline(track_data["waypoints"], samples_per_seg=8)
    ground_col = _hex(track_data.get("ground_color", "#c2a878"))
    road_col = _hex(track_data.get("road_color", "#36393f"))
    curb_a = _hex(track_data.get("curb_colors", ["#e53935", "#ffffff"])[0])
    curb_b = _hex(track_data.get("curb_colors", ["#e53935", "#ffffff"])[1])

    # Großer Boden
    Entity(
        parent=root,
        model="plane",
        color=ground_col,
        scale=(900, 1, 900),
        position=(65, 0, 55),
    )

    # Straßen-Segmente, Mittelstreifen, Bordsteine & Laternen
    n = len(centerline)
    for i in range(n):
        p1 = centerline[i]
        p2 = centerline[(i + 1) % n]
        dx = p2[0] - p1[0]
        dz = p2[1] - p1[1]
        seg_len = math.hypot(dx, dz)
        if seg_len < 0.01:
            continue
        mid_x = (p1[0] + p2[0]) / 2.0
        mid_z = (p1[1] + p2[1]) / 2.0
        yaw = math.degrees(math.atan2(dx, dz))

        # Asphalt
        Entity(
            parent=root,
            model="cube",
            color=road_col,
            scale=(road_width, 0.08, seg_len + 1.4),
            position=(mid_x, 0.04, mid_z),
            rotation=(0, yaw, 0),
        )
        # Gestrichelte Mittellinie
        if i % 2 == 0:
            Entity(
                parent=root,
                model="cube",
                color=color.rgb(245, 245, 240),
                scale=(0.35, 0.10, seg_len * 0.55),
                position=(mid_x, 0.06, mid_z),
                rotation=(0, yaw, 0),
            )
        # Rot-weiße Curbs links & rechts
        nx = dz / seg_len
        nz = -dx / seg_len
        curb_col = curb_a if i % 2 == 0 else curb_b
        for side in (-1, 1):
            offset = side * (road_width / 2.0 + 0.55)
            Entity(
                parent=root,
                model="cube",
                color=curb_col,
                scale=(1.1, 0.22, seg_len + 0.8),
                position=(mid_x + nx * offset, 0.11, mid_z + nz * offset),
                rotation=(0, yaw, 0),
            )

        # Straßenlaternen & Bäume entlang der Allee
        if i % 4 == 0:
            for side in (-1, 1):
                lamp_off = side * (road_width / 2.0 + 3.2)
                lx, lz = mid_x + nx * lamp_off, mid_z + nz * lamp_off
                Entity(parent=root, model="cube", color=color.rgb(80, 84, 92), scale=(0.25, 6.0, 0.25), position=(lx, 3.0, lz))
                lamp_col = color.rgb(255, 240, 170) if day_time == "night" else color.rgb(220, 225, 230)
                Entity(parent=root, model="sphere", color=lamp_col, scale=(0.8, 0.5, 0.8), position=(lx, 6.2, lz))

    # Start-/Ziel-Bogen
    sx0, sz0 = centerline[0]
    sx1, sz1 = centerline[1]
    start_yaw = math.degrees(math.atan2(sx1 - sx0, sz1 - sz0))
    start_gate = Entity(parent=root, position=(sx0, 0, sz0), rotation=(0, start_yaw, 0))
    for side in (-1, 1):
        Entity(parent=start_gate, model="cube", color=color.rgb(235, 235, 235), scale=(0.9, 9.0, 0.9), position=(side * (road_width / 2.0 + 0.8), 4.5, 0))
    Entity(parent=start_gate, model="cube", color=color.rgb(229, 57, 53), scale=(road_width + 2.5, 1.8, 1.0), position=(0, 8.8, 0))
    Entity(parent=start_gate, model="cube", color=color.white, scale=(road_width, 0.12, 2.2), position=(0, 0.09, 0))

    # Stadt-Wahrzeichen
    for lm in track_data.get("landmarks", []):
        ltype = lm.get("type")
        lx, lz = lm.get("pos", [0, 0])
        lscale = float(lm.get("scale", 1.0))
        lrot = float(lm.get("rotation_y", 0.0))
        holder = Entity(parent=root, rotation=(0, lrot, 0))
        if ltype == "azadi_tower":
            _build_azadi_tower(holder, lx, lz, lscale)
        elif ltype == "milad_tower":
            _build_milad_tower(holder, lx, lz, lscale)
        elif ltype == "stephansdom":
            _build_stephansdom(holder, lx, lz, lscale)
        elif ltype == "riesenrad":
            _build_riesenrad(holder, lx, lz, lscale)
        elif ltype == "brandenburg_gate":
            _build_brandenburg_gate(holder, lx, lz, lscale)
        elif ltype == "tv_tower":
            _build_tv_tower(holder, lx, lz, lscale)

    # Berge im Hintergrund (z. B. Alborz-Gebirge in Teheran)
    mcfg = track_data.get("mountains", {})
    if mcfg.get("enabled"):
        dist = float(mcfg.get("distance", 260))
        hmin = float(mcfg.get("height_min", 40))
        hmax = float(mcfg.get("height_max", 90))
        mcol = _hex(mcfg.get("color", "#6b7b8c"))
        count = int(mcfg.get("count", 16))
        a_start = float(mcfg.get("arc_start_deg", 0))
        a_end = float(mcfg.get("arc_end_deg", 180))
        rng = random.Random(track_data.get("id", "city"))
        for i in range(count):
            ang = math.radians(a_start + (a_end - a_start) * (i / max(1, count - 1)))
            mx = 65 + math.cos(ang) * dist + rng.uniform(-18, 18)
            mz = 55 + math.sin(ang) * dist + rng.uniform(-18, 18)
            mh = rng.uniform(hmin, hmax)
            mw = rng.uniform(55, 95)
            Entity(parent=root, model="cone", color=mcol, scale=(mw, mh, mw), position=(mx, mh * 0.5 - 2, mz))
            if mcfg.get("snow_caps"):
                Entity(parent=root, model="cone", color=color.rgb(245, 248, 255), scale=(mw * 0.36, mh * 0.34, mw * 0.36), position=(mx, mh * 0.82 - 2, mz))

    # Stadtgebäude & Bäume (nur außerhalb der Strecke!)
    palette = [_hex(c) for c in track_data.get("building_palette", ["#d8c3a5", "#cfc0ad"])]
    tree_col = _hex(track_data.get("tree_color", "#3e6b3a"))
    trunk_col = _hex(track_data.get("tree_trunk", "#6d4c41"))
    rng = random.Random(42 + len(track_data.get("id", "")))

    def _dist_to_track(px: float, pz: float) -> float:
        return min(math.hypot(px - cx, pz - cz) for cx, cz in centerline[::2])

    for _ in range(55):
        bx = rng.uniform(-65, 200)
        bz = rng.uniform(-85, 195)
        if _dist_to_track(bx, bz) < road_width * 1.45:
            continue
        # Nicht in Azadi/Milad-Zentrum
        if any(math.hypot(bx - lm["pos"][0], bz - lm["pos"][1]) < 24 for lm in track_data.get("landmarks", [])):
            continue
        bw = rng.uniform(8, 16)
        bd = rng.uniform(8, 16)
        bh = rng.uniform(10, 34)
        Entity(parent=root, model="cube", color=rng.choice(palette), scale=(bw, bh, bd), position=(bx, bh * 0.5, bz))

    for _ in range(48):
        tx = rng.uniform(-45, 185)
        tz = rng.uniform(-65, 180)
        if _dist_to_track(tx, tz) < road_width * 0.85 or _dist_to_track(tx, tz) > road_width * 2.6:
            continue
        Entity(parent=root, model="cube", color=trunk_col, scale=(0.65, 3.6, 0.65), position=(tx, 1.8, tz))
        Entity(parent=root, model="sphere", color=tree_col, scale=(3.6, 3.6, 3.6), position=(tx, 4.5, tz))

    return TrackGeometry(track_data=track_data, centerline=centerline, road_width=road_width, entities=entities)
