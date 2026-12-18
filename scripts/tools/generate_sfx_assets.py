#!/usr/bin/env python3
"""
CROWNFALL: THE LAST LIGHT — Procedural 16-bit PCM .wav SFX Generator (Priority 6)
Uses Python standard library only (wave, struct, math, random).
Outputs 6 .wav files into assets/audio/:
- sfx_coin.wav
- sfx_build.wav
- sfx_hit.wav
- sfx_bow.wav
- sfx_sunset.wav
- sfx_night.wav
- sfx_dodge.wav
- sfx_threat_windup.wav
- sfx_threat_attack.wav
- sfx_evade.wav
- sfx_threat_defeat.wav
- sfx_ward_pulse.wav
"""
import argparse
import math
import os
import random
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 22050


def resolve_repo_root() -> Path:
    colab_root = Path("/content/drive/MyDrive/crownfall")
    if colab_root.exists():
        return colab_root
    if "__file__" in globals():
        for cand in [Path(__file__).resolve().parent, Path(__file__).resolve().parents[2]]:
            if (cand / "project.godot").exists():
                return cand
    return Path(os.getcwd()).resolve()


def write_wav(path: Path, samples: list[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for s in samples:
            clamped = max(-1.0, min(1.0, s))
            frames.extend(struct.pack("<h", int(clamped * 32767.0)))
        wf.writeframes(bytes(frames))


def gen_tone(duration: float, freq_start: float, freq_end: float, amp: float = 0.4, noise: float = 0.0, wave_type: str = "sine") -> list[float]:
    n = int(SAMPLE_RATE * duration)
    out: list[float] = []
    phase = 0.0
    rng = random.Random(42)
    for i in range(n):
        t = i / max(1, n - 1)
        freq = freq_start + (freq_end - freq_start) * t
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        env = (1.0 - t) ** 1.6
        if wave_type == "square":
            val = 1.0 if math.sin(phase) >= 0.0 else -1.0
        elif wave_type == "tri":
            val = 2.0 * abs(2.0 * ((phase / (2.0 * math.pi)) % 1.0) - 1.0) - 1.0
        else:
            val = math.sin(phase)
        if noise > 0.0:
            val = val * (1.0 - noise) + (rng.uniform(-1.0, 1.0) * noise)
        out.append(val * env * amp)
    return out


def gen_ward_pulse() -> list[float]:
    """Generate the N6.17 cue with continuous phase across its two tones."""
    out: list[float] = []
    phase = 0.0
    for duration, freq_start, freq_end, amp, wave_type in [
        (0.07, 260.0, 520.0, 0.24, "tri"),
        (0.11, 660.0, 990.0, 0.22, "sine"),
    ]:
        n = int(SAMPLE_RATE * duration)
        for i in range(n):
            t = i / max(1, n - 1)
            freq = freq_start + (freq_end - freq_start) * t
            phase += 2.0 * math.pi * freq / SAMPLE_RATE
            env = (1.0 - t) ** 1.6
            if wave_type == "tri":
                val = 2.0 * abs(2.0 * ((phase / (2.0 * math.pi)) % 1.0) - 1.0) - 1.0
            else:
                val = math.sin(phase)
            out.append(val * env * amp)
    return out


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate placeholder SFX WAV files.")
    parser.add_argument(
        "--force",
        action="store_true",
        help="Overwrite existing WAV files (default: skip files that already exist)",
    )
    args = parser.parse_args()

    audio_dir = resolve_repo_root() / "assets" / "audio"
    coin = gen_tone(0.08, 880.0, 880.0, 0.32, 0.0, "tri") + gen_tone(0.14, 1318.5, 1318.5, 0.35, 0.0, "tri")
    build = gen_tone(0.11, 190.0, 75.0, 0.45, 0.35, "square")
    hit = gen_tone(0.14, 150.0, 48.0, 0.50, 0.45, "square")
    bow = gen_tone(0.12, 460.0, 210.0, 0.34, 0.15, "tri")
    sunset = gen_tone(0.45, 330.0, 262.0, 0.30, 0.0, "sine")
    night = gen_tone(0.55, 196.0, 146.8, 0.34, 0.05, "tri")
    # N6.16 Eldergrove combat audio cues (restrained, short, deterministic 16-bit PCM)
    dodge = gen_tone(0.11, 360.0, 160.0, 0.28, 0.38, "tri")
    threat_windup = gen_tone(0.18, 180.0, 310.0, 0.26, 0.10, "tri")
    threat_attack = gen_tone(0.10, 340.0, 115.0, 0.32, 0.32, "tri")
    evade = gen_tone(0.05, 520.0, 620.0, 0.24, 0.0, "sine") + gen_tone(0.08, 660.0, 780.0, 0.26, 0.0, "sine")
    threat_defeat = gen_tone(0.10, 240.0, 130.0, 0.34, 0.25, "square") + gen_tone(0.14, 130.0, 82.0, 0.30, 0.08, "tri")
    # N6.17 Ward Pulse activation: short, bright two-stage defensive shimmer.
    ward_pulse = gen_ward_pulse()

    outputs = {
        "sfx_coin.wav": coin,
        "sfx_build.wav": build,
        "sfx_hit.wav": hit,
        "sfx_bow.wav": bow,
        "sfx_sunset.wav": sunset,
        "sfx_night.wav": night,
        "sfx_dodge.wav": dodge,
        "sfx_threat_windup.wav": threat_windup,
        "sfx_threat_attack.wav": threat_attack,
        "sfx_evade.wav": evade,
        "sfx_threat_defeat.wav": threat_defeat,
        "sfx_ward_pulse.wav": ward_pulse,
    }
    for fname, samples in outputs.items():
        dst = audio_dir / fname
        if dst.exists() and not args.force:
            print(f"Skipped (exists, use --force to overwrite): assets/audio/{fname}")
            continue
        write_wav(dst, samples)
        print(f"Generated: assets/audio/{fname} ({len(samples)} samples)")


if __name__ == "__main__":
    main()
