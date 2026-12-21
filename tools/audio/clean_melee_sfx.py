"""
Clean "Focus Mix" Melee Audio Remastering Pipeline (v3.0.3)
for Iron Bastion 3D.

Fixes noisy/muddy overlapping melee combat audio by carving ONE crisp,
clean single-hit acoustic event per file from real raw G4 EzAudio 24kHz WAVs
(read-only from G:\\), removing secondary clangs, sub-rumble mud, and harsh
3.5-7 kHz ear-fatigue resonances:
  - sword_clash_0..3.mp3 : single crisp steel clash (260-360ms, notch 4.2kHz -3.5dB, peak -3.2..-3.8dB)
  - sword_swing_0..3.mp3 : tight single blade air-whoosh (200-250ms, HP 190Hz, peak -5.2..-5.8dB)
  - foley/parry_ring.wav : noble single steel parry ring (480-560ms, clean decay, peak -2.5dB)
  - battle_ambience.ogg  : warm distant battlefield wind & crowd (-9dB shelf >1.8kHz, gentle loop)

Encodes strictly via pure NumPy 64-bit DSP + clean FFmpeg PCM->libmp3lame/libvorbis
(zero buggy 2016 FFmpeg filterchains!).
"""

from __future__ import annotations

import math
import re
import subprocess
import wave
from pathlib import Path

import numpy as np

SR = 44100
FFMPEG = r"C:\MediaToolkit\ffmpeg.exe"
RAW_G4 = Path(r"G:\我的云端硬盘\H3_Batch\IronBastion_G4\01_audio_out\sfx")
DST_AUDIO = Path(r"D:\Games\IronBastion3D\iron-bastion-godot\assets\audio")
TMP_DIR = Path(r"D:\AGY_Workspace\_runtime\clean_melee_tmp")

_CACHE: dict[str, tuple[int, np.ndarray]] = {}


def load_raw(filename: str) -> tuple[int, np.ndarray]:
    if filename not in _CACHE:
        with wave.open(str(RAW_G4 / filename), "rb") as wf:
            sr = wf.getframerate()
            ch = wf.getnchannels()
            x = np.frombuffer(wf.readframes(wf.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
        if ch > 1:
            x = x.reshape(-1, ch).mean(axis=1)
        _CACHE[filename] = (sr, x)
    return _CACHE[filename]


def slice_raw(filename: str, start_s: float, dur_s: float, rate: float = 1.0) -> np.ndarray:
    sr, x = load_raw(filename)
    s0 = max(0, int(round(start_s * sr)))
    e0 = min(len(x), int(round((start_s + dur_s) * sr)))
    seg = x[s0:e0].copy()
    new_n = max(16, int(round(len(seg) * SR / (sr * rate))))
    return np.interp(np.linspace(0.0, 1.0, new_n), np.linspace(0.0, 1.0, len(seg)), seg)


# ---------------------------------------------------------------------------
# Pure NumPy RBJ Biquad EQ Filters
# ---------------------------------------------------------------------------

def biquad(x: np.ndarray, b0: float, b1: float, b2: float,
           a0: float, a1: float, a2: float) -> np.ndarray:
    b0 /= a0; b1 /= a0; b2 /= a0
    a1 /= a0; a2 /= a0
    xs = x.tolist()
    out = [0.0] * len(xs)
    z1 = 0.0
    z2 = 0.0
    for i, xv in enumerate(xs):
        yv = b0 * xv + z1
        z1 = b1 * xv - a1 * yv + z2
        z2 = b2 * xv - a2 * yv
        out[i] = yv
    return np.asarray(out, dtype=np.float64)


def hp(x: np.ndarray, fc: float, q: float = 0.707) -> np.ndarray:
    w0 = 2.0 * math.pi * float(np.clip(fc, 25.0, SR * 0.44)) / SR
    a = math.sin(w0) / (2.0 * q)
    cw = math.cos(w0)
    return biquad(x, (1 + cw) * 0.5, -(1 + cw), (1 + cw) * 0.5, 1 + a, -2 * cw, 1 - a)


def lp(x: np.ndarray, fc: float, q: float = 0.707) -> np.ndarray:
    w0 = 2.0 * math.pi * float(np.clip(fc, 60.0, SR * 0.44)) / SR
    a = math.sin(w0) / (2.0 * q)
    cw = math.cos(w0)
    return biquad(x, (1 - cw) * 0.5, 1 - cw, (1 - cw) * 0.5, 1 + a, -2 * cw, 1 - a)


def peak_eq(x: np.ndarray, fc: float, q: float, gain_db: float) -> np.ndarray:
    if abs(gain_db) < 0.05:
        return x
    A = 10.0 ** (gain_db / 40.0)
    w0 = 2.0 * math.pi * float(np.clip(fc, 40.0, SR * 0.44)) / SR
    a = math.sin(w0) / (2.0 * q)
    cw = math.cos(w0)
    return biquad(x, 1 + a * A, -2 * cw, 1 - a * A, 1 + a / A, -2 * cw, 1 - a / A)


def high_shelf(x: np.ndarray, fc: float, gain_db: float, slope: float = 0.85) -> np.ndarray:
    A = 10.0 ** (gain_db / 40.0)
    w0 = 2.0 * math.pi * float(np.clip(fc, 80.0, SR * 0.44)) / SR
    cw = math.cos(w0)
    sw = math.sin(w0)
    alpha = sw * 0.5 * math.sqrt((A + 1.0 / A) * (1.0 / slope - 1.0) + 2.0)
    sqA = 2.0 * math.sqrt(A) * alpha
    b0 = A * ((A + 1) + (A - 1) * cw + sqA)
    b1 = -2 * A * ((A - 1) + (A + 1) * cw)
    b2 = A * ((A + 1) + (A - 1) * cw - sqA)
    a0 = (A + 1) - (A - 1) * cw + sqA
    a1 = 2 * ((A - 1) - (A + 1) * cw)
    a2 = (A + 1) - (A - 1) * cw - sqA
    return biquad(x, b0, b1, b2, a0, a1, a2)


def finish(x: np.ndarray, peak_db: float, fade_in_ms: float = 1.5,
           fade_out_ms: float = 75.0, trim_lead: bool = True,
           lead_thresh: float = 0.04) -> np.ndarray:
    y = x - np.mean(x)
    if trim_lead:
        pk = float(np.max(np.abs(y))) + 1e-12
        idx = np.where(np.abs(y) > pk * lead_thresh)[0]
        if len(idx):
            s = max(0, int(idx[0]) - int(0.0015 * SR))
            y = y[s:]
    fi = min(int(fade_in_ms * SR / 1000.0), len(y))
    if fi > 2:
        y[:fi] *= np.linspace(0.0, 1.0, fi)
    fo = min(int(fade_out_ms * SR / 1000.0), len(y))
    if fo > 2:
        y[-fo:] *= (np.cos(np.linspace(0.0, math.pi, fo)) * 0.5 + 0.5)
    pk = float(np.max(np.abs(y))) + 1e-12
    y = y * (10.0 ** (peak_db / 20.0) / pk)
    return np.clip(y, -0.95, 0.95)


def write_wav_file(x: np.ndarray, dst: Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    pcm = (np.clip(x, -0.98, 0.98) * 32767.0).astype(np.int16)
    with wave.open(str(dst), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def encode_mp3(x: np.ndarray, dst: Path) -> None:
    TMP_DIR.mkdir(parents=True, exist_ok=True)
    dst.parent.mkdir(parents=True, exist_ok=True)
    tw = TMP_DIR / (dst.stem + ".wav")
    write_wav_file(x, tw)
    p = subprocess.run(
        [FFMPEG, "-hide_banner", "-loglevel", "error", "-y",
         "-i", str(tw), "-c:a", "libmp3lame", "-b:a", "192k",
         "-ar", str(SR), "-ac", "1", str(dst)],
        capture_output=True, text=True,
    )
    if p.returncode != 0:
        raise RuntimeError(f"FFmpeg MP3 encode failed for {dst.name}: {p.stderr}")


def encode_stereo_ogg_loop(x_mono: np.ndarray, dst: Path, xf_s: float = 1.4) -> None:
    """Create a seamless warm stereo ambience OGG loop with clean FFmpeg libvorbis encode only."""
    TMP_DIR.mkdir(parents=True, exist_ok=True)
    dst.parent.mkdir(parents=True, exist_ok=True)
    xf_n = int(xf_s * SR)
    tail = x_mono[-xf_n:].copy()
    head = x_mono[:xf_n].copy()
    mid = x_mono[xf_n:-xf_n].copy()
    w = np.linspace(0.0, 1.0, xf_n)
    seam = tail * (1.0 - w) + head * w
    loop = np.concatenate([seam, mid])
    # Subtle natural Haas stereo width (0.9ms slight decorrelation? Keep mono-safe centered + gentle 0.5ms offset)
    delay = int(0.008 * SR)
    right = np.roll(loop, delay) * 0.96
    stereo = np.stack([loop, right], axis=1)
    pk = float(np.max(np.abs(stereo))) + 1e-12
    # Gentle headroom ceiling (-4.0 dB peak so ambience never punches limiter!)
    stereo = stereo * (10.0 ** (-4.0 / 20.0) / pk)
    pcm = (np.clip(stereo, -0.95, 0.95) * 32767.0).astype(np.int16)
    tw = TMP_DIR / (dst.stem + "_st.wav")
    with wave.open(str(tw), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    p = subprocess.run(
        [FFMPEG, "-hide_banner", "-loglevel", "error", "-y",
         "-i", str(tw), "-c:a", "libvorbis", "-q:a", "5", str(dst)],
        capture_output=True, text=True,
    )
    if p.returncode != 0:
        raise RuntimeError(f"FFmpeg OGG encode failed for {dst.name}: {p.stderr}")


def measure(path: Path) -> tuple[float, float, float]:
    p = subprocess.run(
        [FFMPEG, "-hide_banner", "-i", str(path), "-af", "volumedetect", "-f", "null", "-"],
        capture_output=True, text=True,
    )
    m = re.search(r"Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)", p.stderr)
    dur = (float(m.group(1)) * 3600 + float(m.group(2)) * 60 + float(m.group(3))) * 1000.0 if m else 0.0
    pk = float(re.search(r"max_volume:\s*(-?\d+(?:\.\d+)?)", p.stderr).group(1))
    mn = float(re.search(r"mean_volume:\s*(-?\d+(?:\.\d+)?)", p.stderr).group(1))
    return dur, pk, mn


def build_clean_melee() -> list[Path]:
    outputs: list[Path] = []

    # 1. sword_clash_0..3.mp3 — ONE single crisp steel clash (260-350ms, notched harsh 3.5-7kHz!)
    clash_specs = [
        ("sword_clash_0.wav", 7.900, 0.32, 1.00, -3.2),
        ("sword_clash_0.wav", 9.618, 0.30, 1.05, -3.5),
        ("sword_clash_2.wav", 7.278, 0.34, 1.02, -3.4),
        ("sword_clash_3.wav", 6.388, 0.33, 1.08, -3.6),
    ]
    for i, (fn, st, dur, rate, pk_db) in enumerate(clash_specs):
        y = slice_raw(fn, st, dur, rate)
        y = hp(y, 240.0, 0.75)           # strip low mud/boom
        y = lp(y, 8200.0, 0.75)          # remove harsh digital fizz
        y = peak_eq(y, 1650.0, 1.2, +1.8) # clean medieval steel core
        y = peak_eq(y, 4400.0, 1.0, -3.8) # gentle ear-fatigue notch (3.5-7 kHz)
        y = peak_eq(y, 6200.0, 1.2, -3.0)
        t = np.arange(len(y)) / SR
        y *= np.exp(-np.maximum(0.0, t - 0.045) / 0.105)
        y = finish(y, peak_db=pk_db, fade_in_ms=1.0, fade_out_ms=85.0)
        dst = DST_AUDIO / f"sword_clash_{i}.mp3"
        encode_mp3(y, dst)
        outputs.append(dst)

    # 2. sword_swing_0..3.mp3 — ONE tight, clean blade air-whoosh (200-245ms, HP 190Hz!)
    swing_specs = [
        ("sword_swing_0.wav", 6.475, 0.24, 1.12, -5.2),
        ("sword_swing_0.wav", 5.755, 0.23, 1.06, -5.4),
        ("sword_swing_2.wav", 6.995, 0.24, 1.15, -5.5),
        ("sword_swing_3.wav", 9.055, 0.25, 1.08, -5.6),
    ]
    for i, (fn, st, dur, rate, pk_db) in enumerate(swing_specs):
        y = slice_raw(fn, st, dur, rate)
        y = hp(y, 195.0, 0.75)            # remove huge 60-89% sub rumble!
        y = lp(y, 5800.0, 0.75)           # strip noisy room hiss
        y = peak_eq(y, 4200.0, 1.1, -3.0)
        t = np.arange(len(y)) / SR
        env = np.clip(t / 0.028, 0.0, 1.0) * np.exp(-np.maximum(0.0, t - 0.055) / 0.078)
        y *= env
        y = finish(y, peak_db=pk_db, fade_in_ms=8.0, fade_out_ms=65.0, trim_lead=False)
        dst = DST_AUDIO / f"sword_swing_{i}.mp3"
        encode_mp3(y, dst)
        outputs.append(dst)

    # 3. foley/parry_ring.wav — Noble single steel parry ring (520ms, clean decay!)
    pr = slice_raw("parry_ring_0.wav", 6.995, 0.56, 1.00)
    pr = hp(pr, 280.0, 0.75)
    pr = lp(pr, 8600.0, 0.75)
    pr = peak_eq(pr, 1850.0, 1.2, +2.0)
    pr = peak_eq(pr, 4600.0, 1.1, -3.0)
    tp = np.arange(len(pr)) / SR
    pr *= np.exp(-np.maximum(0.0, tp - 0.070) / 0.195)
    pr = finish(pr, peak_db=-2.5, fade_in_ms=1.0, fade_out_ms=130.0)
    pr_dst = DST_AUDIO / "foley" / "parry_ring.wav"
    write_wav_file(pr, pr_dst)
    outputs.append(pr_dst)

    # 4. battle_ambience.ogg — Warm distant wind & crowd warmth (NO loud busy metallic clatter!)
    amb = slice_raw("battle_ambience_0.wav", 0.0, 9.8, 1.0)
    amb = hp(amb, 58.0, 0.7)
    amb = high_shelf(amb, 1800.0, -9.5, 0.75)   # cut -9.5dB harsh metal clatter >1.8kHz!
    amb = lp(amb, 3600.0, 0.7)
    amb_dst = DST_AUDIO / "battle_ambience.ogg"
    encode_stereo_ogg_loop(amb, amb_dst, xf_s=1.4)
    outputs.append(amb_dst)

    return outputs


def main() -> None:
    outs = build_clean_melee()
    print(f"{'FILE':26s} {'SIZE':>8s} {'DUR':>7s} {'PEAK':>7s} {'MEAN':>7s}")
    print("-" * 60)
    for p in outs:
        dur, pk, mn = measure(p)
        print(f"{p.name:26s} {p.stat().st_size:7d}B {dur:5.0f}ms {pk:5.1f}dB {mn:5.1f}dB")
        if pk < -18.0:
            raise RuntimeError(f"TOO QUIET: {p.name} pk={pk}dB")
    print(f"\nDONE v3.0.3: Cleaned {len(outs)} melee & ambience assets!")


if __name__ == "__main__":
    main()
