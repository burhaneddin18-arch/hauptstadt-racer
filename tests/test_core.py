"""Automatisierte Tests für Hauptstadt-Racer (ohne Grafikfenster ausführbar)."""

from __future__ import annotations

import compileall
import sys
import unittest
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from game.audio_engine import (
    pcm_to_wav_bytes,
    pitch_shift_pcm,
    synthesize_boost,
    synthesize_bump,
    synthesize_engine_loop,
    synthesize_horn,
    synthesize_melody,
)
from game.math_challenge import generate_math_prompt
from game.settings import list_music_options, list_tracks, load_config, load_track
from game.state import SharedGameState


class TestCoreModules(unittest.TestCase):
    def test_config_and_tracks_default_tehran(self) -> None:
        cfg = load_config()
        self.assertEqual(cfg["track"], "tehran")
        self.assertTrue(cfg["fullscreen"])
        tracks = list_tracks()
        self.assertGreaterEqual(len(tracks), 3)
        self.assertEqual(tracks[0]["id"], "tehran")

        tehran = load_track("tehran")
        landmark_types = {lm["type"] for lm in tehran["landmarks"]}
        self.assertIn("azadi_tower", landmark_types)
        self.assertIn("milad_tower", landmark_types)
        self.assertTrue(tehran["mountains"]["enabled"])

    def test_music_options_include_builtin(self) -> None:
        opts = list_music_options()
        ids = [mid for mid, _ in opts]
        self.assertIn("builtin:teheran_groove", ids)
        self.assertIn("builtin:froehliche_fahrt", ids)
        self.assertIn("none", ids)

    def test_shared_state_inputs_and_voice_lip_sync(self) -> None:
        state = SharedGameState()
        state.update_input(1, {
            "steering": 0.75,
            "throttle": 1.0,
            "camera_pitch": -0.4,
            "headlights_auto": True,
        })
        snap = state.get_player_snapshot(1)
        self.assertTrue(snap.connected)
        self.assertAlmostEqual(snap.steering, 0.75)
        self.assertAlmostEqual(snap.throttle, 1.0)
        self.assertAlmostEqual(snap.camera_pitch, -0.4)
        self.assertTrue(snap.headlights_auto)

        # Lautes PCM-Signal sollte Mund öffnen
        captured = []
        state.set_voice_callback(lambda pid, data, sr: captured.append((pid, len(data), sr)))
        loud = (np.sin(np.linspace(0, 20, 512)) * 12000).astype(np.int16).tobytes()
        level = state.push_voice_pcm(1, loud, 16000)
        self.assertGreater(level, 0.5)
        self.assertEqual(len(captured), 1)
        self.assertTrue(state.get_player_snapshot(1).speaking)

        # Boost & Haptik
        state.grant_boost(1, seconds=3.0, points=15)
        self.assertEqual(state.get_player_snapshot(1).score, 15)
        haptics = state.pop_haptics()
        self.assertEqual(len(haptics), 1)
        self.assertEqual(haptics[0][1], "boost")

    def test_math_challenges_all_difficulties(self) -> None:
        for diff in ("easy", "medium", "hard"):
            prompt = generate_math_prompt(diff, target_player=1)
            self.assertTrue(prompt.active)
            self.assertIn(prompt.answer, prompt.choices)
            self.assertEqual(len(prompt.choices), 4)
            self.assertEqual(len(set(prompt.choices)), 4)

    def test_audio_synthesis_and_pitch_shift(self) -> None:
        eng = synthesize_engine_loop(duration=0.2)
        self.assertEqual(eng.dtype, np.int16)
        self.assertGreater(eng.size, 1000)
        self.assertGreater(synthesize_horn().size, 1000)
        self.assertGreater(synthesize_bump().size, 1000)
        self.assertGreater(synthesize_boost().size, 1000)

        for theme in ("teheran_groove", "froehliche_fahrt", "turbo_rennen"):
            mel = synthesize_melody(theme)
            wav = pcm_to_wav_bytes(mel)
            self.assertTrue(wav.startswith(b"RIFF"))

        shifted = pitch_shift_pcm(eng.tobytes(), factor=1.2)
        self.assertEqual(shifted.dtype, np.float32)
        self.assertLess(shifted.size, eng.size)

    def test_all_python_files_compile(self) -> None:
        ok_game = compileall.compile_dir(str(ROOT / "game"), quiet=1)
        ok_server = compileall.compile_dir(str(ROOT / "server"), quiet=1)
        self.assertTrue(ok_game)
        self.assertTrue(ok_server)

    def test_godot_project_files_present(self) -> None:
        required = [
            ROOT / "godot" / "project.godot",
            ROOT / "godot" / "main.tscn",
            ROOT / "godot" / "scripts" / "main.gd",
            ROOT / "godot" / "scripts" / "bridge_client.gd",
            ROOT / "godot" / "scripts" / "material_factory.gd",
            ROOT / "godot" / "scripts" / "talking_car.gd",
            ROOT / "godot" / "scripts" / "world_builder.gd",
            ROOT / "server" / "godot_bridge.py",
        ]
        for path in required:
            self.assertTrue(path.exists(), f"Missing Godot file: {path}")


if __name__ == "__main__":
    unittest.main()
