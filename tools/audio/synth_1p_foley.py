"""Synthesize 100% original royalty-free 1P Medieval Foley WAVs (PCM16, 22050 Hz) for Iron Bastion 3D.
Covers stone footsteps (4 variations), grounded landing thud, steel unsheathe, bow equip,
perfect parry harmonic steel ring, Eagle Eye focus breath, and low-stamina cue.
"""
from __future__ import annotations

import math
import struct
import wave
from pathlib import Path
import numpy as np

SR = 22050
OUT_DIR = Path(__file__).resolve().parents[2] / "assets" / "audio" / "foley"


def save_wav(name: str, data: np.ndarray) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    peak = float(np.max(np.abs(data))) if data.size > 0 else 1.0
    if peak > 0.96:
        data = data * (0.94 / peak)
    pcm = np.clip(data * 32767.0, -32768, 32767).astype(np.int16)
    path = OUT_DIR / name
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    print(f"WROTE {path.name} ({len(pcm) / SR:.3f}s, {path.stat().st_size} bytes)")


def bandpass(sig: np.ndarray, f_lo: float, f_hi: float) -> np.ndarray:
    spec = np.fft.rfft(sig)
    freqs = np.fft.rfftfreq(len(sig), d=1.0 / SR)
    lo_mask = 1.0 / (1.0 + (f_lo / np.maximum(freqs, 1.0)) ** 4)
    hi_mask = 1.0 / (1.0 + (freqs / max(f_hi, 1.0)) ** 4)
    return np.fft.irfft(spec * lo_mask * hi_mask, n=len(sig))


def make_step_stone(idx: int) -> np.ndarray:
    rng = np.random.default_rng(700 + idx * 97)
    dur = 0.175
    n = int(SR * dur)
    t = np.linspace(0.0, dur, n, endpoint=False)
    # Heavy leather boot heel thud on flagstone (pitch varies subtly per step)
    f0 = 104.0 + (idx - 1.5) * 9.0
    f_sweep = f0 * np.exp(-t * 18.0) + 46.0
    phase = 2.0 * np.pi * np.cumsum(f_sweep) / SR
    thud = np.sin(phase) * np.exp(-t * 32.0) * (1.0 - np.exp(-t * 500.0))

    # Flagstone grit scuff (two micro-impacts: heel then sole!)
    noise = rng.standard_normal(n)
    grit_heel = bandpass(noise, 550.0 + idx * 45.0, 2100.0 + idx * 90.0) * np.exp(-t * 48.0)
    t_sole = np.maximum(0.0, t - 0.032)
    sole_env = np.where(t >= 0.032, np.exp(-t_sole * 55.0) * (1.0 - np.exp(-t_sole * 600.0)), 0.0)
    grit_sole = bandpass(rng.standard_normal(n), 850.0, 2900.0) * sole_env

    # Subtle chainmail/armor link whisper
    mail = bandpass(rng.standard_normal(n), 3100.0, 5600.0) * np.exp(-t * 36.0) * 0.10
    sig = 0.52 * thud + 0.34 * grit_heel + 0.22 * grit_sole + mail
    sig *= np.minimum(1.0, (dur - t) / 0.025)
    return sig * 0.85


def make_step_land() -> np.ndarray:
    rng = np.random.default_rng(1420)
    dur = 0.27
    n = int(SR * dur)
    t = np.linspace(0.0, dur, n, endpoint=False)
    f_sweep = 112.0 * np.exp(-t * 14.0) + 40.0
    thud = np.sin(2.0 * np.pi * np.cumsum(f_sweep) / SR) * np.exp(-t * 20.0) * (1.0 - np.exp(-t * 420.0))
    crunch = bandpass(rng.standard_normal(n), 320.0, 1750.0) * np.exp(-t * 26.0)
    # Soft armor buckle settle ~40ms after touchdown
    t2 = np.maximum(0.0, t - 0.042)
    env2 = np.where(t >= 0.042, np.exp(-t2 * 28.0) * (1.0 - np.exp(-t2 * 400.0)), 0.0)
    clink = (np.sin(2 * np.pi * 1680.0 * t2) * 0.5 + np.sin(2 * np.pi * 2790.0 * t2) * 0.35) * env2 * 0.12
    sig = 0.68 * thud + 0.38 * crunch + clink
    sig *= np.minimum(1.0, (dur - t) / 0.035)
    return sig * 0.92


def make_unsheathe_steel() -> np.ndarray:
    rng = np.random.default_rng(2026)
    dur = 0.34
    n = int(SR * dur)
    t = np.linspace(0.0, dur, n, endpoint=False)
    # Rising forged-steel draw shimmer from scabbard throat
    env = (1.0 - np.exp(-t * 28.0)) * np.exp(-np.maximum(0.0, t - 0.08) * 9.5)
    f1 = 1520.0 + 1150.0 * (t / dur) ** 0.75
    f2 = 2890.0 + 1650.0 * (t / dur) ** 0.80
    f3 = 4320.0 + 1400.0 * (t / dur) ** 0.90
    ring = (
        0.42 * np.sin(2.0 * np.pi * np.cumsum(f1) / SR)
        + 0.30 * np.sin(2.0 * np.pi * np.cumsum(f2) / SR)
        + 0.18 * np.sin(2.0 * np.pi * np.cumsum(f3) / SR)
    ) * env
    scrape = bandpass(rng.standard_normal(n), 1800.0, 5400.0) * (1.0 - np.exp(-t * 50.0)) * np.exp(-t * 14.0)
    # Leather throat pop at start
    pop = bandpass(rng.standard_normal(n), 300.0, 1100.0) * np.exp(-t * 45.0)
    sig = 0.42 * ring + 0.36 * scrape + 0.25 * pop
    sig *= np.minimum(1.0, (dur - t) / 0.04)
    return sig * 0.85


def make_bow_equip() -> np.ndarray:
    rng = np.random.default_rng(3031)
    dur = 0.28
    n = int(SR * dur)
    t = np.linspace(0.0, dur, n, endpoint=False)
    # Warm wooden grip knock + soft leather creak + taut string hum
    wood = np.sin(2.0 * np.pi * 290.0 * t) * np.exp(-t * 36.0) + 0.4 * np.sin(2.0 * np.pi * 540.0 * t) * np.exp(-t * 48.0)
    creak = bandpass(rng.standard_normal(n), 420.0, 1450.0) * (1.0 - np.exp(-t * 25.0)) * np.exp(-t * 12.0)
    t_s = np.maximum(0.0, t - 0.06)
    s_env = np.where(t >= 0.06, np.exp(-t_s * 18.0) * (1.0 - np.exp(-t_s * 300.0)), 0.0)
    twang = (np.sin(2.0 * np.pi * 215.0 * t_s) + 0.45 * np.sin(2.0 * np.pi * 432.0 * t_s)) * s_env * 0.24
    sig = 0.44 * wood + 0.34 * creak + twang
    sig *= np.minimum(1.0, (dur - t) / 0.04)
    return sig * 0.85


def make_parry_ring() -> np.ndarray:
    rng = np.random.default_rng(4049)
    dur = 0.56
    n = int(SR * dur)
    t = np.linspace(0.0, dur, n, endpoint=False)
    # Bright crisp steel impact transient + long resonant sword harmonic shimmer
    clash = bandpass(rng.standard_normal(n), 1100.0, 6800.0) * np.exp(-t * 52.0)
    modes = [
        (1140.0, 0.42, 6.2),
        (1895.0, 0.34, 7.8),
        (2760.0, 0.28, 9.2),
        (3940.0, 0.22, 11.5),
        (5310.0, 0.14, 15.0),
    ]
    ring = np.zeros(n)
    for freq, amp, dec in modes:
        ring += amp * np.sin(2.0 * np.pi * freq * t + 0.015 * np.sin(2.0 * np.pi * 11.0 * t)) * np.exp(-t * dec)
    ring *= (1.0 - np.exp(-t * 900.0))
    sig = 0.48 * clash + 0.58 * ring
    sig *= np.minimum(1.0, (dur - t) / 0.06)
    return sig * 0.90


def make_eagle_breath() -> np.ndarray:
    rng = np.random.default_rng(5051)
    dur = 0.34
    n = int(SR * dur)
    t = np.linspace(0.0, dur, n, endpoint=False)
    # Smooth, hushed archery focus inhale + faint air shimmer
    env = np.sin(np.pi * (t / dur)) ** 1.6
    breath = bandpass(rng.standard_normal(n), 340.0, 1450.0) * env
    air = bandpass(rng.standard_normal(n), 1800.0, 3600.0) * env * 0.22
    return (breath * 0.72 + air) * 0.65


def make_stamina_low() -> np.ndarray:
    rng = np.random.default_rng(6067)
    dur = 0.22
    n = int(SR * dur)
    t = np.linspace(0.0, dur, n, endpoint=False)
    env = np.sin(np.pi * (t / dur)) ** 1.4 * np.exp(-t * 4.0)
    puff = bandpass(rng.standard_normal(n), 240.0, 880.0) * env
    return puff * 0.70


def main() -> None:
    for i in range(4):
        save_wav(f"step_stone_{i}.wav", make_step_stone(i))
    save_wav("step_land.wav", make_step_land())
    save_wav("unsheathe_steel.wav", make_unsheathe_steel())
    save_wav("bow_equip.wav", make_bow_equip())
    save_wav("parry_ring.wav", make_parry_ring())
    save_wav("eagle_breath.wav", make_eagle_breath())
    save_wav("stamina_low.wav", make_stamina_low())
    print("ALL_1P_FOLEY_SYNTHESIZED_OK")


if __name__ == "__main__":
    main()
