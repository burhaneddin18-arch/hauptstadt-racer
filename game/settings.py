"""Einstellungen, Musik-Ordner-Scan und Strecken-Loader."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

BASE_DIR = Path(__file__).resolve().parent.parent
CONFIG_PATH = BASE_DIR / "config.json"
TRACKS_DIR = BASE_DIR / "tracks"
MUSIC_DIR = BASE_DIR / "music"

SUPPORTED_AUDIO_EXTS = {".mp3", ".wav", ".ogg", ".m4a"}

BUILTIN_MELODIES = [
    ("builtin:teheran_groove", "Teheran Groove (Eingebaut)"),
    ("builtin:froehliche_fahrt", "Fröhliche Fahrt (Eingebaut)"),
    ("builtin:turbo_rennen", "Turbo-Rennen (Eingebaut)"),
    ("none", "Keine Musik (Nur Naturgeräusche)"),
]

DEFAULT_CONFIG: dict[str, Any] = {
    "fullscreen": True,
    "track": "tehran",
    "laps": 3,
    "players": 1,
    "ai_count": 2,
    "ai_difficulty": "normal",
    "music_track": "builtin:teheran_groove",
    "music_volume": 0.35,
    "sfx_volume": 0.8,
    "voice_volume": 1.0,
    "voice_pitch_shift": 1.15,
    "day_time": "day",
    "math_challenges_enabled": True,
    "math_difficulty": "easy",
    "settings_hold_seconds": 3.0,
    "server_port": 8443,
    "player_colors": ["#e53935", "#1e88e5"],
    "player_names": ["Flitzer Rot", "Donner Blau"],
}


def load_config() -> dict[str, Any]:
    """Lädt config.json und ergänzt fehlende Standardwerte."""
    cfg = dict(DEFAULT_CONFIG)
    if CONFIG_PATH.exists():
        try:
            loaded = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                cfg.update(loaded)
        except Exception:
            pass
    return cfg


def save_config(cfg: dict[str, Any]) -> None:
    """Speichert Einstellungen sicher nach config.json."""
    merged = dict(DEFAULT_CONFIG)
    merged.update(cfg)
    CONFIG_PATH.write_text(
        json.dumps(merged, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )


def list_tracks() -> list[dict[str, Any]]:
    """Listet alle verfügbaren Hauptstadt-Strecken aus tracks/*.json auf."""
    tracks: list[dict[str, Any]] = []
    if not TRACKS_DIR.exists():
        return tracks
    for path in sorted(TRACKS_DIR.glob("*.json")):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            if "id" in data and "waypoints" in data:
                tracks.append(data)
        except Exception:
            continue
    # Teheran immer an erster Stelle anzeigen
    tracks.sort(key=lambda t: (0 if t.get("id") == "tehran" else 1, t.get("name", "")))
    return tracks


def load_track(track_id: str) -> dict[str, Any]:
    """Lädt eine einzelne Strecke (Fallback: Teheran)."""
    tracks = list_tracks()
    for t in tracks:
        if t.get("id") == track_id:
            return t
    if tracks:
        return tracks[0]
    raise FileNotFoundError(f"Keine Streckendateien in {TRACKS_DIR} gefunden.")


def list_music_options() -> list[tuple[str, str]]:
    """Gibt eingebaute Melodien + alle eigenen Audiodateien aus music/ zurück."""
    options = list(BUILTIN_MELODIES)
    if MUSIC_DIR.exists():
        for path in sorted(MUSIC_DIR.iterdir()):
            if path.is_file() and path.suffix.lower() in SUPPORTED_AUDIO_EXTS:
                options.append((f"file:{path.name}", f"Eigene Musik: {path.stem}"))
    return options


def resolve_music_path(music_id: str) -> Path | None:
    """Löst 'file:name.mp3' sicher auf einen Pfad in music/ auf."""
    if not music_id.startswith("file:"):
        return None
    filename = Path(music_id.removeprefix("file:")).name
    candidate = (MUSIC_DIR / filename).resolve()
    try:
        candidate.relative_to(MUSIC_DIR.resolve())
    except ValueError:
        return None
    return candidate if candidate.exists() else None
