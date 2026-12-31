"""Natürliche Sound-Engine: Motorensound, Reifen, Hupe, Melodien, eigene Musik & Live-Stimme."""

from __future__ import annotations

import io
import math
import queue
import threading
import wave
from pathlib import Path
from typing import Any

import numpy as np

from .settings import resolve_music_path

SAMPLE_RATE = 22050


def _to_int16(signal: np.ndarray) -> np.ndarray:
    clipped = np.clip(signal, -1.0, 1.0)
    return (clipped * 32767.0).astype(np.int16)


def synthesize_engine_loop(duration: float = 1.0, base_freq: float = 55.0) -> np.ndarray:
    """Erzeugt einen warmen, natürlichen Motor-Loop (Fundamental + Obertöne + Auspuff-Puls)."""
    t = np.linspace(0.0, duration, int(SAMPLE_RATE * duration), endpoint=False)
    sig = (
        0.48 * np.sin(2 * np.pi * base_freq * t)
        + 0.28 * np.sin(2 * np.pi * base_freq * 2.0 * t + 0.3)
        + 0.14 * np.sin(2 * np.pi * base_freq * 3.0 * t + 0.7)
        + 0.08 * np.sin(2 * np.pi * base_freq * 4.0 * t)
    )
    # Leichte Zündungs-Modulation für authentischen Klang
    pulse = 0.75 + 0.25 * np.sin(2 * np.pi * (base_freq / 2.0) * t)
    rng = np.random.default_rng(42)
    rumble = rng.normal(0.0, 0.04, size=t.shape)
    return _to_int16((sig * pulse + rumble) * 0.55)


def synthesize_screech_loop(duration: float = 0.6) -> np.ndarray:
    """Erzeugt ein weiches Reifenquietschen für scharfe Kurven."""
    t = np.linspace(0.0, duration, int(SAMPLE_RATE * duration), endpoint=False)
    rng = np.random.default_rng(7)
    noise = rng.normal(0.0, 0.15, size=t.shape)
    squeal = 0.18 * np.sin(2 * np.pi * (1450 + 120 * np.sin(2 * np.pi * 6 * t)) * t)
    return _to_int16((squeal + noise * 0.4) * 0.5)


def synthesize_horn(duration: float = 0.42) -> np.ndarray:
    """Freundliche zweistimmige Kinderauto-Hupe ('Mööp-Mööp')."""
    t = np.linspace(0.0, duration, int(SAMPLE_RATE * duration), endpoint=False)
    env = np.minimum(t / 0.02, 1.0) * np.minimum((duration - t) / 0.05, 1.0)
    tone = 0.5 * np.sin(2 * np.pi * 440.0 * t) + 0.4 * np.sin(2 * np.pi * 554.37 * t)
    return _to_int16(tone * env * 0.6)


def synthesize_bump(duration: float = 0.25) -> np.ndarray:
    """Weicher Zusammenstoß-/Bordstein-Ton."""
    t = np.linspace(0.0, duration, int(SAMPLE_RATE * duration), endpoint=False)
    freq = 140.0 * np.exp(-10.0 * t) + 38.0
    env = np.exp(-12.0 * t)
    return _to_int16(np.sin(2 * np.pi * freq * t) * env * 0.8)


def synthesize_countdown_beep(high: bool = False) -> np.ndarray:
    duration = 0.32 if high else 0.18
    freq = 880.0 if high else 520.0
    t = np.linspace(0.0, duration, int(SAMPLE_RATE * duration), endpoint=False)
    env = np.minimum(t / 0.015, 1.0) * np.exp(-5.0 * t)
    return _to_int16(np.sin(2 * np.pi * freq * t) * env * 0.55)


def synthesize_boost(duration: float = 0.55) -> np.ndarray:
    """Turbo-Boost-Whoosh beim richtigen Rechnen."""
    t = np.linspace(0.0, duration, int(SAMPLE_RATE * duration), endpoint=False)
    freq = 260.0 + 900.0 * (t / duration) ** 1.5
    env = np.sin(np.pi * t / duration)
    return _to_int16(np.sin(2 * np.pi * freq * t) * env * 0.5)


def synthesize_melody(theme: str) -> np.ndarray:
    """Erzeugt eine wählbare eingebaute Hintergrundmelodie als Loop."""
    if theme == "teheran_groove":
        # Orientalisch-warme Melodie (D-E-F#-G-A-Bb-C#-D Anklang)
        bpm = 112
        notes = [293.66, 369.99, 392.00, 440.00, 392.00, 369.99, 329.63, 293.66,
                 293.66, 440.00, 466.16, 440.00, 392.00, 369.99, 329.63, 293.66]
    elif theme == "turbo_rennen":
        bpm = 142
        notes = [329.63, 392.00, 493.88, 523.25, 493.88, 392.00, 440.00, 523.25,
                 329.63, 392.00, 587.33, 523.25, 493.88, 440.00, 392.00, 329.63]
    else:
        # froehliche_fahrt
        bpm = 124
        notes = [261.63, 329.63, 392.00, 523.25, 440.00, 392.00, 329.63, 392.00,
                 293.66, 349.23, 440.00, 392.00, 329.63, 293.66, 261.63, 329.63]

    step = 60.0 / bpm / 2.0
    chunks: list[np.ndarray] = []
    for i, freq in enumerate(notes):
        t = np.linspace(0.0, step, int(SAMPLE_RATE * step), endpoint=False)
        env = np.minimum(t / 0.015, 1.0) * np.exp(-3.5 * t)
        lead = 0.28 * np.sin(2 * np.pi * freq * t) + 0.10 * np.sin(2 * np.pi * freq * 2.0 * t)
        bass_freq = notes[(i // 4) * 4] / 2.0
        bass = 0.22 * np.sin(2 * np.pi * bass_freq * t) * (1.0 if i % 2 == 0 else 0.35)
        chunks.append((lead * env + bass * np.exp(-2.5 * t)) * 0.55)
    return _to_int16(np.concatenate(chunks))


def pcm_to_wav_bytes(samples: np.ndarray, sample_rate: int = SAMPLE_RATE) -> bytes:
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(samples.tobytes())
    return buf.getvalue()


def pitch_shift_pcm(pcm_bytes: bytes, factor: float = 1.15) -> np.ndarray:
    """Einfaches, schnelles Pitch-Shifting für lustige Auto-Stimmen."""
    samples = np.frombuffer(pcm_bytes, dtype=np.int16).astype(np.float32)
    if samples.size < 4 or abs(factor - 1.0) < 0.02:
        return samples / 32768.0
    new_len = max(1, int(samples.size / factor))
    x_old = np.linspace(0.0, 1.0, samples.size)
    x_new = np.linspace(0.0, 1.0, new_len)
    shifted = np.interp(x_new, x_old, samples)
    return np.clip(shifted / 32768.0, -1.0, 1.0).astype(np.float32)


class GameAudioEngine:
    """Verwaltet Hintergrundmusik, Motorensound, SFX und Live-Sprachwiedergabe."""

    def __init__(self, music_volume: float = 0.35, sfx_volume: float = 0.8, voice_volume: float = 1.0, voice_pitch_shift: float = 1.15) -> None:
        self.music_volume = music_volume
        self.sfx_volume = sfx_volume
        self.voice_volume = voice_volume
        self.voice_pitch_shift = voice_pitch_shift
        self.enabled = False
        self._pygame: Any = None
        self._engine_channel: Any = None
        self._screech_channel: Any = None
        self._voice_queue: queue.Queue[np.ndarray] = queue.Queue(maxsize=24)
        self._voice_stream: Any = None
        self._horn_sound: Any = None
        self._bump_sound: Any = None
        self._boost_sound: Any = None
        self._beep_low: Any = None
        self._beep_high: Any = None
        self._engine_samples: np.ndarray = synthesize_engine_loop()
        self._engine_cache: dict[int, Any] = {}
        self._stop_event = threading.Event()
        self._current_music_id = ""

    def init(self) -> bool:
        """Initialisiert Audio (fail-safe: Spiel läuft auch ohne Soundkarte)."""
        try:
            import pygame

            pygame.mixer.pre_init(SAMPLE_RATE, -16, 1, 512)
            pygame.mixer.init()
            pygame.mixer.set_num_channels(12)
            self._pygame = pygame

            self._horn_sound = pygame.mixer.Sound(buffer=synthesize_horn().tobytes())
            self._bump_sound = pygame.mixer.Sound(buffer=synthesize_bump().tobytes())
            self._boost_sound = pygame.mixer.Sound(buffer=synthesize_boost().tobytes())
            self._beep_low = pygame.mixer.Sound(buffer=synthesize_countdown_beep(False).tobytes())
            self._beep_high = pygame.mixer.Sound(buffer=synthesize_countdown_beep(True).tobytes())
            screech_snd = pygame.mixer.Sound(buffer=synthesize_screech_loop().tobytes())

            self._engine_channel = pygame.mixer.Channel(0)
            self._screech_channel = pygame.mixer.Channel(1)
            self._screech_channel.play(screech_snd, loops=-1)
            self._screech_channel.set_volume(0.0)

            self.enabled = True
        except Exception:
            self.enabled = False

        # Live-Sprachausgabe über sounddevice (optional)
        try:
            import sounddevice as sd

            def _audio_out_loop() -> None:
                with sd.OutputStream(samplerate=16000, channels=1, dtype="float32", blocksize=512) as stream:
                    while not self._stop_event.is_set():
                        try:
                            chunk = self._voice_queue.get(timeout=0.1)
                            stream.write((chunk * self.voice_volume).reshape(-1, 1))
                        except queue.Empty:
                            continue
                        except Exception:
                            break

            self._voice_stream = threading.Thread(target=_audio_out_loop, daemon=True)
            self._voice_stream.start()
        except Exception:
            self._voice_stream = None

        return self.enabled

    def play_music(self, music_id: str) -> None:
        if not self.enabled or music_id == self._current_music_id:
            return
        self._current_music_id = music_id
        try:
            pygame = self._pygame
            pygame.mixer.music.stop()
            if music_id == "none":
                return

            if music_id.startswith("builtin:"):
                theme = music_id.removeprefix("builtin:")
                wav_data = pcm_to_wav_bytes(synthesize_melody(theme))
                pygame.mixer.music.load(io.BytesIO(wav_data), namehint="wav")
            else:
                path: Path | None = resolve_music_path(music_id)
                if path is None:
                    return
                pygame.mixer.music.load(str(path))

            pygame.mixer.music.set_volume(self.music_volume)
            pygame.mixer.music.play(loops=-1)
        except Exception:
            pass

    def set_volumes(self, music_volume: float, sfx_volume: float, voice_volume: float | None = None) -> None:
        self.music_volume = max(0.0, min(1.0, music_volume))
        self.sfx_volume = max(0.0, min(1.0, sfx_volume))
        if voice_volume is not None:
            self.voice_volume = max(0.0, min(1.0, voice_volume))
        if self.enabled:
            try:
                self._pygame.mixer.music.set_volume(self.music_volume)
            except Exception:
                pass

    def update_engine(self, speed_ratio: float, drifting: bool = False) -> None:
        """Passt Motorentonhöhe und Reifenquietschen dynamisch an die Geschwindigkeit an."""
        if not self.enabled:
            return
        ratio = max(0.0, min(1.5, speed_ratio))
        bucket = int(round(ratio * 10))
        try:
            if bucket not in self._engine_cache:
                pitch = 0.75 + bucket * 0.14
                new_len = max(256, int(self._engine_samples.size / pitch))
                x_old = np.linspace(0.0, 1.0, self._engine_samples.size)
                x_new = np.linspace(0.0, 1.0, new_len)
                resampled = np.interp(x_new, x_old, self._engine_samples.astype(np.float32)).astype(np.int16)
                self._engine_cache[bucket] = self._pygame.mixer.Sound(buffer=resampled.tobytes())

            target_snd = self._engine_cache[bucket]
            if self._engine_channel.get_sound() is not target_snd:
                self._engine_channel.play(target_snd, loops=-1)
            self._engine_channel.set_volume(self.sfx_volume * (0.20 + 0.45 * min(1.0, ratio)))
            self._screech_channel.set_volume(self.sfx_volume * (0.35 if drifting and ratio > 0.35 else 0.0))
        except Exception:
            pass

    def play_horn(self) -> None:
        if self.enabled and self._horn_sound:
            self._horn_sound.set_volume(self.sfx_volume * 0.7)
            self._horn_sound.play()

    def play_bump(self) -> None:
        if self.enabled and self._bump_sound:
            self._bump_sound.set_volume(self.sfx_volume * 0.85)
            self._bump_sound.play()

    def play_boost(self) -> None:
        if self.enabled and self._boost_sound:
            self._boost_sound.set_volume(self.sfx_volume * 0.85)
            self._boost_sound.play()

    def play_countdown(self, go: bool = False) -> None:
        if self.enabled:
            snd = self._beep_high if go else self._beep_low
            if snd:
                snd.set_volume(self.sfx_volume * 0.7)
                snd.play()

    def push_voice(self, _player_id: int, pcm_bytes: bytes, _sample_rate: int = 16000) -> None:
        """Spielt gesprochene Handy-Stimme leicht gepitcht über den PC-Lautsprecher ab."""
        if not pcm_bytes:
            return
        chunk = pitch_shift_pcm(pcm_bytes, self.voice_pitch_shift)
        try:
            self._voice_queue.put_nowait(chunk)
        except queue.Full:
            pass

    def shutdown(self) -> None:
        self._stop_event.set()
        if self.enabled:
            try:
                self._pygame.mixer.quit()
            except Exception:
                pass
