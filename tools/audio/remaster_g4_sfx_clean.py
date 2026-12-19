"""
Clean Pure-Python Remaster for the 26 non-arrow SFX & Foley files that were
silenced to -91 dB in v2.8.6/v2.9.0 by the 2016 FFmpeg filterchain bug in
master_g4_audio.py.

Reads live raw 24kHz G4 EzAudio WAVs (read-only from G:\\), selects the
highest-energy coherent burst window, resamples cleanly to 44.1kHz mono,
high-passes sub-rumble, applies smooth micro-fade + peak normalization to
-1.8 dBFS, and uses FFmpeg ONLY as a clean PCM->MP3 encoder (zero buggy filters).
"""

from __future__ import annotations

import math
import re
import subprocess
import wave
from pathlib import Path

import numpy as np

SR_OUT = 44100
FFMPEG = r"C:\MediaToolkit\ffmpeg.exe"
SRC_SFX = Path(r"G:\我的云端硬盘\H3_Batch\IronBastion_G4\01_audio_out\sfx")
DST_AUDIO = Path(r"D:\Games\IronBastion3D\iron-bastion-godot\assets\audio")
TMP_DIR = Path(r"D:\AGY_Workspace\_runtime\arrow_dsp_tmp\rescued")

# (src_filename, dst_rel_path, target_dur_s, pre_peak_s, fade_out_ms, peak_db, hp_hz)
# If dst_rel_path ends with .wav -> write clean PCM16 44.1kHz WAV directly!
SPECS = [
    ("sword_swing_0.wav",        "sword_swing_0.mp3",        0.50, 0.12,  80, -2.0, 80.0),
    ("sword_swing_1.wav",        "sword_swing_1.mp3",        0.50, 0.12,  80, -2.0, 80.0),
    ("sword_swing_2.wav",        "sword_swing_2.mp3",        0.52, 0.12,  80, -2.0, 80.0),
    ("sword_swing_3.wav",        "sword_swing_3.mp3",        0.52, 0.12,  80, -2.0, 80.0),
    ("sword_clash_0.wav",        "sword_clash_0.mp3",        0.85, 0.06, 180, -1.8, 120.0),
    ("sword_clash_1.wav",        "sword_clash_1.mp3",        0.85, 0.06, 180, -1.8, 120.0),
    ("sword_clash_2.wav",        "sword_clash_2.mp3",        0.85, 0.06, 180, -1.8, 120.0),
    ("sword_clash_3.wav",        "sword_clash_3.mp3",        0.85, 0.06, 180, -1.8, 120.0),
    ("warhorn_0.wav",            "warhorn_0.mp3",            3.80, 0.60, 450, -1.8, 55.0),
    ("warhorn_1.wav",            "warhorn_1.mp3",            3.80, 0.60, 450, -1.8, 55.0),
    ("oil_pour_roar_0.wav",      "oil_pour_roar_0.mp3",      2.80, 0.35, 350, -2.0, 45.0),
    ("oil_pour_roar_1.wav",      "oil_pour_roar_1.mp3",      2.80, 0.35, 350, -2.0, 45.0),
    ("arrow_storm_whoosh_0.wav", "arrow_storm_whoosh_0.mp3", 2.00, 0.35, 320, -2.0, 80.0),
    ("arrow_storm_whoosh_1.wav", "arrow_storm_whoosh_1.mp3", 2.00, 0.25, 320, -2.0, 80.0),
    ("arrow_storm_whoosh_2.wav", "arrow_storm_whoosh_2.mp3", 2.00, 0.15, 320, -2.0, 80.0),
    ("arrow_nock_0.wav",         "arrow_nock_0.mp3",         0.32, 0.05,  55, -3.5, 140.0),
    ("arrow_nock_1.wav",         "arrow_nock_1.mp3",         0.36, 0.05,  60, -3.5, 140.0),
    ("bow_strain_0.wav",         "bow_strain_0.mp3",         0.90, 0.20, 140, -4.0, 120.0),
    ("bow_strain_1.wav",         "bow_strain_1.mp3",         0.75, 0.15, 120, -4.0, 120.0),
    ("parry_ring_0.wav",         "foley/parry_ring.wav",     1.25, 0.04, 240, -1.8, 160.0),
    ("step_land_0.wav",          "foley/step_land.wav",      0.42, 0.04,  75, -2.5, 55.0),
    ("step_stone_0.wav",         "foley/step_stone_0.wav",   0.26, 0.03,  50, -3.5, 90.0),
    ("step_stone_1.wav",         "foley/step_stone_1.wav",   0.26, 0.03,  50, -3.5, 90.0),
    ("step_stone_2.wav",         "foley/step_stone_2.wav",   0.26, 0.03,  50, -3.5, 90.0),
    ("step_stone_3.wav",         "foley/step_stone_3.wav",   0.26, 0.03,  50, -3.5, 90.0),
    ("unsheathe_steel_0.wav",    "foley/unsheathe_steel.wav", 0.90, 0.12, 140, -2.2, 140.0),
]


def rb_highpass(x: np.ndarray, fc: float, sr: int) -> np.ndarray:
    w0 = 2.0 * math.pi * fc / sr
    alpha = math.sin(w0) / (2.0 * 0.707)
    cw = math.cos(w0)
    b0 = (1.0 + cw) * 0.5 / (1.0 + alpha)
    b1 = -(1.0 + cw) / (1.0 + alpha)
    b2 = b0
    a1 = -2.0 * cw / (1.0 + alpha)
    a2 = (1.0 - alpha) / (1.0 + alpha)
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


def resample_linear(x: np.ndarray, sr_in: int, sr_out: int) -> np.ndarray:
    if sr_in == sr_out:
        return x
    new_n = max(16, int(round(len(x) * sr_out / sr_in)))
    return np.interp(np.linspace(0.0, 1.0, new_n), np.linspace(0.0, 1.0, len(x)), x)


def process_one(src_name: str, dst_rel: str, dur_s: float, pre_s: float,
                fade_out_ms: float, peak_db: float, hp_hz: float) -> str:
    src = SRC_SFX / src_name
    dst = DST_AUDIO / dst_rel
    dst.parent.mkdir(parents=True, exist_ok=True)
    TMP_DIR.mkdir(parents=True, exist_ok=True)

    with wave.open(str(src), "rb") as wf:
        sr = wf.getframerate()
        ch = wf.getnchannels()
        x = np.frombuffer(wf.readframes(wf.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)

    # Locate energetic coherent burst center using 60ms sliding RMS
    win = max(64, int(sr * 0.06))
    cs = np.concatenate([[0.0], np.cumsum(x * x)])
    e = np.sqrt((cs[win:] - cs[:-win]) / win)
    best_i = int(np.argmax(e))
    s0 = max(0, best_i - int(pre_s * sr))
    e0 = min(len(x), s0 + int(dur_s * sr))
    if e0 - s0 < int(dur_s * sr) and len(x) >= int(dur_s * sr):
        s0 = max(0, e0 - int(dur_s * sr))
    seg = x[s0:e0]
    seg = resample_linear(seg, sr, SR_OUT)
    seg = rb_highpass(seg - np.mean(seg), hp_hz, SR_OUT)

    fi = min(int(0.004 * SR_OUT), len(seg))
    if fi > 1:
        seg[:fi] *= np.linspace(0.0, 1.0, fi)
    fo = min(int(fade_out_ms * SR_OUT / 1000.0), len(seg))
    if fo > 2:
        seg[-fo:] *= (np.cos(np.linspace(0.0, math.pi, fo)) * 0.5 + 0.5)

    pk = float(np.max(np.abs(seg))) + 1e-12
    target = 10.0 ** (peak_db / 20.0)
    seg = np.clip(seg * (target / pk), -0.96, 0.96)
    pcm = (seg * 32767.0).astype(np.int16)

    if dst.suffix.lower() == ".wav":
        with wave.open(str(dst), "wb") as wf:
            wf.setnchannels(1)
            wf.setsampwidth(2)
            wf.setframerate(SR_OUT)
            wf.writeframes(pcm.tobytes())
    else:
        tmp_wav = TMP_DIR / (dst.stem + ".wav")
        with wave.open(str(tmp_wav), "wb") as wf:
            wf.setnchannels(1)
            wf.setsampwidth(2)
            wf.setframerate(SR_OUT)
            wf.writeframes(pcm.tobytes())
        p = subprocess.run(
            [FFMPEG, "-hide_banner", "-loglevel", "error", "-y",
             "-i", str(tmp_wav), "-c:a", "libmp3lame", "-b:a", "192k",
             "-ar", str(SR_OUT), "-ac", "1", str(dst)],
            capture_output=True, text=True,
        )
        if p.returncode != 0:
            raise RuntimeError(f"FFmpeg encode failed on {dst_rel}: {p.stderr}")

    vp = subprocess.run(
        [FFMPEG, "-hide_banner", "-i", str(dst), "-af", "volumedetect", "-f", "null", "-"],
        capture_output=True, text=True,
    )
    max_db = float(re.search(r"max_volume:\s*(-?\d+(?:\.\d+)?)", vp.stderr).group(1))
    mean_db = float(re.search(r"mean_volume:\s*(-?\d+(?:\.\d+)?)", vp.stderr).group(1))
    if max_db < -12.0:
        raise RuntimeError(f"RESCUED FILE TOO QUIET: {dst_rel} max={max_db}dB")
    return f"OK {dst_rel:26s} {dst.stat().st_size:7d}B  pk={max_db:5.1f}dB  rms={mean_db:5.1f}dB"


def main() -> None:
    for spec in SPECS:
        print(process_one(*spec))
    print(f"\nDONE: Rescued {len(SPECS)} non-arrow SFX/foley files cleanly!")


if __name__ == "__main__":
    main()
