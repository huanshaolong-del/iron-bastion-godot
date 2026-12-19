"""
Real-Acoustic Arrow & Surface Foley Remastering Pipeline (v3.0.2)
for Iron Bastion 3D.

Replaces synthetic sine-sweep "噗噗噗" pops with REAL neural-acoustic
G4 EzAudio 24kHz foley recordings (read-only from G:\\), carefully selected
for crisp single-hit attacks, natural organic decay, and zero cartoon/synth
artifacts:
  - flesh_hit_0..3.mp3    : real organic leather/flesh impact (high-passed sub mud, natural bite)
  - shield_thunk_0..3.mp3 : real heavy oak shield knock/crack + subtle dry timber snap
  - headshot_0..3.mp3     : real bone/helm impact layered with a hint of REAL G4 steel clash
  - bow_release_0..3.mp3  : real wooden limb kick + real taut string/fletching snap
  - bow_draw_0..1.mp3     : real restrained bent-yew creak (bow_strain_0 + arrow_nock wood grain)
  - arrow_flyby_0..3.mp3  : real turbulent air-rip (sword_swing / arrow_storm_whoosh) Doppler-shaped
  - arrow_stone_0..2.mp3  : real stone clatter (step_stone) + crisp real steel ricochet chip
  - arrow_dirt_0..2.mp3   : real muffled turf/earth thud (step_land / damped shield hit)

NOTE: Fake pre-baked `arrow_rain_impact` pop-cluster bed is REMOVED from runtime
playback (never synthesized or looped in `audio_mgr.gd`).
Encodes purely with NumPy DSP + clean FFmpeg PCM->libmp3lame 192k mono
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
OUT_DIR = Path(r"D:\Games\IronBastion3D\iron-bastion-godot\assets\audio")
TMP_DIR = Path(r"D:\AGY_Workspace\_runtime\real_arrow_tmp")

_CACHE: dict[str, tuple[int, np.ndarray]] = {}


def load_raw(filename: str) -> tuple[int, np.ndarray]:
    if filename not in _CACHE:
        p = RAW_G4 / filename
        with wave.open(str(p), "rb") as wf:
            sr = wf.getframerate()
            ch = wf.getnchannels()
            x = np.frombuffer(wf.readframes(wf.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
        if ch > 1:
            x = x.reshape(-1, ch).mean(axis=1)
        _CACHE[filename] = (sr, x)
    return _CACHE[filename]


def slice_raw(filename: str, start_s: float, dur_s: float, rate: float = 1.0) -> np.ndarray:
    """Slice real G4 recording and resample cleanly to 44.1kHz * rate."""
    sr, x = load_raw(filename)
    s0 = max(0, int(round(start_s * sr)))
    e0 = min(len(x), int(round((start_s + dur_s) * sr)))
    seg = x[s0:e0].copy()
    if len(seg) < 16:
        raise ValueError(f"Slice too short: {filename}@{start_s}s")
    new_n = max(16, int(round(len(seg) * SR / (sr * rate))))
    return np.interp(np.linspace(0.0, 1.0, new_n), np.linspace(0.0, 1.0, len(seg)), seg)


# ---------------------------------------------------------------------------
# Minimal Clean Acoustic EQ (RBJ Biquads — zero synthetic oscillators!)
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


def bp(x: np.ndarray, fc: float, q: float = 1.4) -> np.ndarray:
    w0 = 2.0 * math.pi * float(np.clip(fc, 40.0, SR * 0.44)) / SR
    a = math.sin(w0) / (2.0 * q)
    cw = math.cos(w0)
    return biquad(x, a, 0.0, -a, 1 + a, -2 * cw, 1 - a)


def peak_eq(x: np.ndarray, fc: float, q: float, gain_db: float) -> np.ndarray:
    if abs(gain_db) < 0.05:
        return x
    A = 10.0 ** (gain_db / 40.0)
    w0 = 2.0 * math.pi * float(np.clip(fc, 40.0, SR * 0.44)) / SR
    a = math.sin(w0) / (2.0 * q)
    cw = math.cos(w0)
    return biquad(x, 1 + a * A, -2 * cw, 1 - a * A, 1 + a / A, -2 * cw, 1 - a / A)


def mix_at(dst: np.ndarray, src: np.ndarray, offset_s: float, gain: float) -> None:
    i0 = int(round(offset_s * SR))
    if i0 >= len(dst) or len(src) == 0:
        return
    if i0 < 0:
        src = src[-i0:]
        i0 = 0
    n = min(len(src), len(dst) - i0)
    dst[i0:i0 + n] += src[:n] * gain


def norm(x: np.ndarray) -> np.ndarray:
    x = x - np.mean(x)
    return x / (float(np.max(np.abs(x))) + 1e-12)


def finish(x: np.ndarray, peak_db: float = -2.0, fade_in_ms: float = 1.2,
           fade_out_ms: float = 55.0, trim_lead: bool = True,
           lead_thresh: float = 0.035) -> np.ndarray:
    y = x - np.mean(x)
    if trim_lead:
        pk = float(np.max(np.abs(y))) + 1e-12
        idx = np.where(np.abs(y) > pk * lead_thresh)[0]
        if len(idx):
            s = max(0, int(idx[0]) - int(0.0012 * SR))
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


def write_mp3(x: np.ndarray, name: str) -> Path:
    TMP_DIR.mkdir(parents=True, exist_ok=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    wav_p = TMP_DIR / f"{name}.wav"
    mp3_p = OUT_DIR / f"{name}.mp3"
    pcm = (np.clip(x, -0.98, 0.98) * 32767.0).astype(np.int16)
    with wave.open(str(wav_p), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    p = subprocess.run(
        [FFMPEG, "-hide_banner", "-loglevel", "error", "-y",
         "-i", str(wav_p), "-c:a", "libmp3lame", "-b:a", "192k",
         "-ar", str(SR), "-ac", "1", str(mp3_p)],
        capture_output=True, text=True,
    )
    if p.returncode != 0:
        raise RuntimeError(f"FFmpeg encode failed for {name}: {p.stderr}")
    return mp3_p


# ---------------------------------------------------------------------------
# Real Acoustic Builders (100% grounded in real G4 EzAudio recordings!)
# ---------------------------------------------------------------------------

def build_flesh_hits() -> list[tuple[str, np.ndarray]]:
    """Natural organic leather/cloth/flesh arrow strikes (trimmed tight, zero synth pop!)."""
    # Pick crispest real impact events from flesh_hit_0..2.wav
    specs = [
        ("flesh_hit_0.wav", 4.495, 0.25, 1.00, 110.0, 2600.0, +2.5),
        ("flesh_hit_1.wav", 1.675, 0.24, 1.06, 115.0, 2900.0, +2.0),
        ("flesh_hit_2.wav", 1.975, 0.26, 0.96, 105.0, 2500.0, +2.5),
        ("flesh_hit_2.wav", 5.085, 0.24, 1.12, 120.0, 3100.0, +2.0),
    ]
    out = []
    for i, (fn, st, dur, rate, hp_f, mid_f, mid_g) in enumerate(specs):
        body = norm(hp(slice_raw(fn, st, dur, rate), hp_f))
        # Subtle dry leather-entry texture from real arrow_nock wood/cloth click (tiny 18ms snap)
        snap = norm(hp(slice_raw("arrow_nock_0.wav", 8.985, 0.08, 0.92 + 0.06 * i), 900.0))
        y = body * 0.95
        mix_at(y, snap, 0.0, 0.22)
        y = lp(y, 7500.0)
        y = peak_eq(y, 240.0, 1.1, +2.0)
        y = peak_eq(y, 480.0, 1.4, -2.5)
        y = peak_eq(y, mid_f, 1.3, mid_g)
        # Tight natural decay envelope so zero trailing room rumble
        t = np.arange(len(y)) / SR
        y *= np.exp(-np.maximum(0.0, t - 0.035) / 0.082)
        out.append((f"flesh_hit_{i}", finish(y, peak_db=-2.2, fade_out_ms=55.0)))
    return out


def build_shield_thunks() -> list[tuple[str, np.ndarray]]:
    """Real heavy solid oak shield strikes (woody plank resonance + organic grain crack)."""
    specs = [
        ("shield_thunk_1.wav", 4.655, 0.27, 1.00, 125.0, 1450.0, +3.5),
        ("shield_thunk_1.wav", 5.135, 0.26, 1.06, 130.0, 1600.0, +3.0),
        ("shield_thunk_2.wav", 0.685, 0.28, 0.97, 120.0, 1380.0, +3.5),
        ("shield_thunk_3.wav", 2.215, 0.26, 1.08, 130.0, 1700.0, +3.0),
    ]
    out = []
    for i, (fn, st, dur, rate, hp_f, cr_f, cr_g) in enumerate(specs):
        wood = norm(hp(slice_raw(fn, st, dur, rate), hp_f))
        # Layer real crisp dry wood click from arrow_nock for bodkin-into-oak bite
        chip = norm(bp(slice_raw("arrow_nock_0.wav", 9.56 if i % 2 == 0 else 8.985, 0.11, 1.0 + 0.05 * i), 1900.0, 1.3))
        y = wood * 0.92
        mix_at(y, chip, 0.0, 0.34)
        y = lp(y, 8200.0)
        y = peak_eq(y, 310.0, 1.2, +2.5)
        y = peak_eq(y, cr_f, 1.3, cr_g)
        t = np.arange(len(y)) / SR
        y *= np.exp(-np.maximum(0.0, t - 0.04) / 0.085)
        out.append((f"shield_thunk_{i}", finish(y, peak_db=-2.0, fade_out_ms=60.0)))
    return out


def build_headshots() -> list[tuple[str, np.ndarray]]:
    """Real crisp helm/bone strike + whisper of REAL G4 steel clash (no cartoon ding!)."""
    specs = [
        ("headshot_2.wav", 7.305, 0.34, 1.00, "sword_clash_0.wav", 2.21),
        ("headshot_1.wav", 1.155, 0.33, 1.04, "sword_clash_1.wav", 4.66),
        ("headshot_2.wav", 6.175, 0.34, 0.96, "sword_clash_2.wav", 6.57),
        ("headshot_0.wav", 3.575, 0.32, 1.06, "sword_clash_3.wav", 5.47),
    ]
    out = []
    for i, (fn, st, dur, rate, cl_fn, cl_st) in enumerate(specs):
        hit = norm(hp(slice_raw(fn, st, dur, rate), 100.0))
        # Subtle real steel helmet ring/clink from G4 sword_clash (bandpassed 1.2-5.5 kHz, short decay)
        clink = norm(lp(hp(slice_raw(cl_fn, cl_st, 0.24, 1.08 + 0.05 * i), 1250.0), 5800.0))
        tc = np.arange(len(clink)) / SR
        clink *= np.exp(-tc / 0.072)
        # Dry crack snap from real arrow_nock
        crack = norm(hp(slice_raw("arrow_nock_0.wav", 8.985, 0.09, 1.15), 1600.0))
        y = hit * 0.90
        mix_at(y, clink, 0.0, 0.30)
        mix_at(y, crack, 0.008, 0.28)
        y = lp(y, 9200.0)
        y = peak_eq(y, 200.0, 1.1, +2.0)
        y = peak_eq(y, 2600.0, 1.2, +2.8)
        t = np.arange(len(y)) / SR
        y *= np.exp(-np.maximum(0.0, t - 0.055) / 0.11)
        out.append((f"headshot_{i}", finish(y, peak_db=-1.6, fade_out_ms=70.0)))
    return out


def build_bow_releases() -> list[tuple[str, np.ndarray]]:
    """Real heavy warbow release — crisp wooden limb recoil + real string/air snap."""
    # Combine bow_release_0 (super clean tail=-43dB limb thump) + bow_release_1 / sword_swing air rip!
    specs = [
        ("bow_release_0.wav", 3.195, "bow_release_1.wav", 9.545, "sword_swing_0.wav", 6.08, 1.00),
        ("bow_release_0.wav", 3.815, "bow_release_1.wav", 9.545, "sword_swing_1.wav", 3.53, 1.05),
        ("bow_release_0.wav", 2.585, "bow_release_2.wav", 9.055, "sword_swing_2.wav", 3.81, 0.96),
        ("bow_release_0.wav", 3.200, "arrow_nock_0.wav",  8.985, "sword_swing_0.wav", 6.10, 1.08),
    ]
    out = []
    for i, (limb_fn, l_st, snap_fn, s_st, air_fn, a_st, rate) in enumerate(specs):
        buf = np.zeros(int(0.32 * SR), dtype=np.float64)
        # Real wooden bow limb kick (clean up mud below 70Hz!)
        limb = norm(lp(hp(slice_raw(limb_fn, l_st, 0.24, rate), 72.0), 1600.0))
        # Real string release snap
        snap = norm(lp(hp(slice_raw(snap_fn, s_st, 0.18, rate * 1.08), 320.0), 6800.0))
        # Real short arrow air-slice whoosh (carved from sword_swing foley)
        air = norm(lp(hp(slice_raw(air_fn, a_st, 0.22, rate * 1.28), 650.0), 6200.0))
        ta = np.arange(len(air)) / SR
        air *= np.clip(ta / 0.015, 0.0, 1.0) * np.exp(-ta / 0.075)
        mix_at(buf, limb, 0.0, 0.62)
        mix_at(buf, snap, 0.0, 0.72)
        mix_at(buf, air, 0.014, 0.45)
        buf = peak_eq(buf, 190.0, 1.2, +1.8)
        buf = peak_eq(buf, 1900.0, 1.2, +2.0)
        out.append((f"bow_release_{i}", finish(buf, peak_db=-2.0, fade_out_ms=65.0)))
    return out


def build_bow_draws() -> list[tuple[str, np.ndarray]]:
    """Real restrained bent-yew creak & dry wood-grain tension (bow_strain_0 + subtle nock creak)."""
    out = []
    for i, (st, dur, rate) in enumerate([(7.96, 0.78, 1.0), (8.05, 0.80, 0.94)]):
        y = norm(slice_raw("bow_strain_0.wav", st, dur, rate))
        y = hp(y, 130.0, 0.75)
        y = lp(y, 1950.0, 0.75)
        y = peak_eq(y, 240.0, 1.1, +3.5)
        t = np.arange(len(y)) / SR
        env = np.clip(t / 0.08, 0.0, 1.0) * (0.4 + 0.6 * (t / max(0.01, t[-1])))
        y *= env
        out.append((f"bow_draw_{i}", finish(y, peak_db=-5.0, fade_in_ms=25.0, fade_out_ms=95.0, trim_lead=False)))
    return out


def build_arrow_flybys() -> list[tuple[str, np.ndarray]]:
    """Real turbulent air-rip flyby carved strictly from G4 sword_swing / arrow_storm_whoosh."""
    specs = [
        ("sword_swing_0.wav",        6.04, 0.30, 1.32, 850.0, 6800.0),
        ("sword_swing_1.wav",        3.48, 0.28, 1.40, 920.0, 7200.0),
        ("sword_swing_2.wav",        3.76, 0.31, 1.25, 780.0, 6400.0),
        ("arrow_storm_whoosh_1.wav", 0.16, 0.29, 1.36, 900.0, 6900.0),
    ]
    out = []
    for i, (fn, st, dur, rate, hp_f, lp_f) in enumerate(specs):
        y = norm(lp(hp(slice_raw(fn, st, dur, rate), hp_f), lp_f))
        t = np.arange(len(y)) / SR
        t0 = t[-1] * (0.38 + 0.03 * i)
        # Natural close-pass bell envelope (fast approach -> swift recede)
        env = 1.0 / (1.0 + ((t - t0) / 0.055) ** 2) ** 1.15
        env *= np.clip(t / 0.025, 0.0, 1.0) * np.clip((t[-1] - t) / 0.055, 0.0, 1.0)
        y *= env
        out.append((f"arrow_flyby_{i}", finish(y, peak_db=-2.8, fade_in_ms=10.0, fade_out_ms=50.0, trim_lead=False)))
    return out


def build_arrow_stone() -> list[tuple[str, np.ndarray]]:
    """NEW: Real stone parapet clatter + crisp arrowhead ricochet chip (step_stone + sword_clash)."""
    specs = [
        ("step_stone_0.wav", 0.785, 0.26, 1.12, "sword_clash_0.wav", 2.22),
        ("step_stone_2.wav", 2.465, 0.24, 1.18, "sword_clash_2.wav", 6.58),
        ("step_stone_0.wav", 6.495, 0.27, 1.08, "sword_clash_1.wav", 4.67),
    ]
    out = []
    for i, (st_fn, st_s, dur, rate, cl_fn, cl_s) in enumerate(specs):
        stone = norm(hp(slice_raw(st_fn, st_s, dur, rate), 240.0))
        # Crisp brief steel-on-stone spark tick
        chip = norm(lp(hp(slice_raw(cl_fn, cl_s, 0.14, 1.35 + 0.08 * i), 2200.0), 8200.0))
        tc = np.arange(len(chip)) / SR
        chip *= np.exp(-tc / 0.032)
        y = stone * 0.85
        mix_at(y, chip, 0.0, 0.42)
        t = np.arange(len(y)) / SR
        y *= np.exp(-np.maximum(0.0, t - 0.025) / 0.075)
        y = peak_eq(y, 1800.0, 1.3, +2.5)
        out.append((f"arrow_stone_{i}", finish(y, peak_db=-2.8, fade_out_ms=55.0)))
    return out


def build_arrow_dirt() -> list[tuple[str, np.ndarray]]:
    """NEW: Real muffled turf/earth arrow thud (step_land / damped stone & wood impact)."""
    specs = [
        ("step_land_0.wav",    4.715, 0.22, 1.05, 950.0),
        ("step_stone_2.wav",   7.685, 0.20, 0.92, 780.0),
        ("shield_thunk_3.wav", 1.165, 0.22, 0.88, 680.0),
    ]
    out = []
    for i, (fn, st, dur, rate, lp_f) in enumerate(specs):
        y = norm(lp(hp(slice_raw(fn, st, dur, rate), 75.0), lp_f))
        t = np.arange(len(y)) / SR
        y *= np.exp(-np.maximum(0.0, t - 0.025) / 0.062)
        out.append((f"arrow_dirt_{i}", finish(y, peak_db=-3.5, fade_out_ms=55.0)))
    return out


def measure_mp3(path: Path) -> tuple[float, float, float]:
    p = subprocess.run(
        [FFMPEG, "-hide_banner", "-i", str(path), "-af", "volumedetect", "-f", "null", "-"],
        capture_output=True, text=True,
    )
    m = re.search(r"Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)", p.stderr)
    dur = (float(m.group(1)) * 3600 + float(m.group(2)) * 60 + float(m.group(3))) * 1000.0 if m else 0.0
    pk = float(re.search(r"max_volume:\s*(-?\d+(?:\.\d+)?)", p.stderr).group(1))
    mn = float(re.search(r"mean_volume:\s*(-?\d+(?:\.\d+)?)", p.stderr).group(1))
    return dur, pk, mn


def main() -> None:
    clips = []
    clips += build_flesh_hits()
    clips += build_shield_thunks()
    clips += build_headshots()
    clips += build_bow_releases()
    clips += build_bow_draws()
    clips += build_arrow_flybys()
    clips += build_arrow_stone()
    clips += build_arrow_dirt()

    print(f"{'FILE':24s} {'SIZE':>7s} {'DUR':>7s} {'PEAK':>7s} {'MEAN':>7s}")
    print("-" * 56)
    for name, audio in clips:
        mp3 = write_mp3(audio, name)
        dur, pk, mn = measure_mp3(mp3)
        print(f"{mp3.name:24s} {mp3.stat().st_size:6d}B {dur:5.0f}ms {pk:5.1f}dB {mn:5.1f}dB")
        if pk < -15.0:
            raise RuntimeError(f"TOO QUIET: {mp3.name} pk={pk}dB")
    print(f"\nDONE v3.0.2: Remastered {len(clips)} REAL acoustic arrow/surface MP3s -> {OUT_DIR}")


if __name__ == "__main__":
    main()
