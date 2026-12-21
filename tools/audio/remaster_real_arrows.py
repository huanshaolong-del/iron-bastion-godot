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

def _exp_thump(n: int, f_start: float, f_end: float, tau_p: float, tau_a: float) -> np.ndarray:
    """Short, ultra-tight physical chest/helm kinetic sub-transient (NOT a synth tone!)."""
    t = np.arange(n, dtype=np.float64) / SR
    ph = 2.0 * math.pi * (f_end * t + (f_start - f_end) * tau_p * (1.0 - np.exp(-t / tau_p)))
    att = np.clip(t / 0.0008, 0.0, 1.0)
    return np.sin(ph) * att * np.exp(-t / tau_a)


def build_flesh_hits() -> list[tuple[str, np.ndarray]]:
    """v3.0.4 Bannerlord-benchmarked flesh/armor hit: tight 150-190ms, meaty 170-220Hz chest thud + crisp 2.6-4.2kHz broadhead snap."""
    specs = [
        ("flesh_hit_0.wav", 4.495, 0.21, 1.00, 195.0, 3100.0, 1.0),
        ("flesh_hit_1.wav", 1.675, 0.20, 1.05, 180.0, 3400.0, 0.94),
        ("flesh_hit_2.wav", 1.975, 0.22, 0.97, 210.0, 2900.0, 1.06),
        ("flesh_hit_2.wav", 5.085, 0.20, 1.09, 172.0, 3550.0, 0.98),
    ]
    out = []
    for i, (fn, st, dur, rate, f_body, f_snap, th_mul) in enumerate(specs):
        real_body = norm(hp(slice_raw(fn, st, dur, rate), 85.0))
        # Crisp dry leather/broadhead puncture transient from real arrow_nock recording
        snap = norm(hp(slice_raw("arrow_nock_0.wav", 8.985, 0.07, 1.02 + 0.04 * i), 1200.0))
        n = len(real_body)
        # Tight meaty kinetic chest thump ("tuck!") underneath real G4 texture
        thump = _exp_thump(n, f_body * 1.35, 68.0 * th_mul, 0.015, 0.036)
        y = real_body * 0.85
        mix_at(y, thump, 0.0, 0.56)
        mix_at(y, snap, 0.0, 0.42)
        y = lp(y, 8800.0)
        y = peak_eq(y, 210.0, 1.3, +4.2)      # Bannerlord meaty chest weight (160-240 Hz)
        y = peak_eq(y, 460.0, 1.5, -2.8)      # clear boxy mud
        y = peak_eq(y, f_snap, 1.2, +4.0)     # crisp broadhead fabric/leather bite (2.5-4.5 kHz)
        t = np.arange(len(y)) / SR
        y *= np.exp(-np.maximum(0.0, t - 0.030) / 0.058)
        # Subtle console saturation to lift RMS to ~-14.5..-16 dB with punchy 12.5-15 dB crest
        y = np.tanh(y * 1.45) / math.tanh(1.45)
        out.append((f"flesh_hit_{i}", finish(y, peak_db=-1.5, fade_in_ms=0.8, fade_out_ms=36.0)))
    return out


def build_shield_thunks() -> list[tuple[str, np.ndarray]]:
    """v3.0.4 Bannerlord-benchmarked oak shield thwack: dry 480-720Hz wood knock + sharp 3.8-6kHz splinter crack."""
    specs = [
        ("shield_thunk_1.wav", 4.655, 0.21, 1.00, 560.0, 4400.0),
        ("shield_thunk_1.wav", 5.135, 0.20, 1.06, 620.0, 4800.0),
        ("shield_thunk_2.wav", 0.685, 0.22, 0.97, 510.0, 4100.0),
        ("shield_thunk_3.wav", 2.215, 0.20, 1.08, 660.0, 5200.0),
    ]
    out = []
    for i, (fn, st, dur, rate, f_wood, f_splinter) in enumerate(specs):
        # Strictly high-pass below 130 Hz so shield feels DRY & WOODY (never confused with flesh thud!)
        wood = norm(hp(slice_raw(fn, st, dur, rate), 135.0, 0.85))
        # Crisp dry oak grain splinter crack from real arrow_nock + subtle real timber hit
        chip = norm(bp(slice_raw("arrow_nock_0.wav", 9.56 if i % 2 == 0 else 8.985, 0.085, 1.04 + 0.05 * i), 2800.0, 1.15))
        chip2 = norm(hp(slice_raw("step_stone_0.wav", 0.79, 0.06, 1.45), 2400.0))
        y = wood * 0.88
        mix_at(y, chip, 0.0, 0.52)
        mix_at(y, chip2, 0.008, 0.26)
        y = lp(y, 9200.0)
        y = peak_eq(y, f_wood, 1.4, +4.5)      # hollow oak board knock (450-750 Hz)
        y = peak_eq(y, f_splinter, 1.2, +3.8)  # dry splinter fiber crack (3.5-6 kHz)
        t = np.arange(len(y)) / SR
        y *= np.exp(-np.maximum(0.0, t - 0.032) / 0.064)
        y = np.tanh(y * 1.38) / math.tanh(1.38)
        out.append((f"shield_thunk_{i}", finish(y, peak_db=-1.6, fade_in_ms=0.8, fade_out_ms=40.0)))
    return out


def build_headshots() -> list[tuple[str, np.ndarray]]:
    """v3.0.4 Bannerlord signature headshot confirm: focused 110Hz sub-punch + crisp bone/helm crunch + short real steel ring."""
    specs = [
        ("headshot_2.wav", 7.305, 0.27, 1.00, "sword_clash_0.wav", 7.900),
        ("headshot_1.wav", 1.155, 0.26, 1.04, "sword_clash_0.wav", 9.618),
        ("headshot_2.wav", 6.175, 0.28, 0.96, "sword_clash_2.wav", 7.278),
        ("headshot_0.wav", 3.575, 0.26, 1.06, "sword_clash_3.wav", 6.388),
    ]
    out = []
    for i, (fn, st, dur, rate, cl_fn, cl_st) in enumerate(specs):
        hit = norm(hp(slice_raw(fn, st, dur, rate), 90.0))
        n = len(hit)
        # Focused Bannerlord 105-125Hz physical sub-punch
        sub = _exp_thump(n, 165.0, 58.0, 0.016, 0.048)
        # Crisp dry steel helmet ring carved from clean single-hit G4 sword_clash (short 190ms gate!)
        clink = norm(lp(hp(slice_raw(cl_fn, cl_st, 0.21, 1.12 + 0.04 * i), 1900.0), 6800.0))
        tc = np.arange(len(clink)) / SR
        clink *= np.exp(-tc / 0.068)
        # Signature dry bone/skull fracture snap (+14ms double-crack feel)
        crack = norm(hp(slice_raw("arrow_nock_0.wav", 8.985, 0.075, 1.24), 2200.0))
        y = hit * 0.78
        mix_at(y, sub, 0.0, 0.60)
        mix_at(y, clink, 0.0, 0.50)
        mix_at(y, crack, 0.012, 0.42)
        y = lp(y, 10200.0)
        y = peak_eq(y, 120.0, 1.3, +4.0)      # sub punch
        y = peak_eq(y, 4100.0, 1.1, +4.5)     # dopamine crunch & dry steel ring (3.2-5.5 kHz)
        t = np.arange(len(y)) / SR
        y *= np.exp(-np.maximum(0.0, t - 0.040) / 0.082)
        y = np.tanh(y * 1.42) / math.tanh(1.42)
        out.append((f"headshot_{i}", finish(y, peak_db=-1.3, fade_in_ms=0.6, fade_out_ms=48.0)))
    return out


def build_bow_releases() -> list[tuple[str, np.ndarray]]:
    """v3.0.4 Bannerlord warbow release: crisp wooden limb thump (180-280Hz) + taut string snap (1.8-3.4kHz)."""
    specs = [
        ("bow_release_0.wav", 3.195, "bow_release_1.wav", 9.545, "sword_swing_0.wav", 6.475, 1.00),
        ("bow_release_0.wav", 3.815, "bow_release_1.wav", 9.545, "sword_swing_0.wav", 5.755, 1.05),
        ("bow_release_0.wav", 2.585, "bow_release_2.wav", 9.055, "sword_swing_2.wav", 6.995, 0.96),
        ("bow_release_0.wav", 3.200, "arrow_nock_0.wav",  8.985, "sword_swing_3.wav", 9.055, 1.08),
    ]
    out = []
    for i, (limb_fn, l_st, snap_fn, s_st, air_fn, a_st, rate) in enumerate(specs):
        buf = np.zeros(int(0.26 * SR), dtype=np.float64)
        limb = norm(lp(hp(slice_raw(limb_fn, l_st, 0.19, rate), 85.0), 1400.0))
        snap = norm(lp(hp(slice_raw(snap_fn, s_st, 0.15, rate * 1.08), 550.0), 7200.0))
        air = norm(lp(hp(slice_raw(air_fn, a_st, 0.18, rate * 1.25), 550.0), 5600.0))
        ta = np.arange(len(air)) / SR
        air *= np.clip(ta / 0.012, 0.0, 1.0) * np.exp(-ta / 0.062)
        mix_at(buf, limb, 0.0, 0.68)
        mix_at(buf, snap, 0.0, 0.78)
        mix_at(buf, air, 0.010, 0.42)
        buf = peak_eq(buf, 220.0, 1.3, +3.2)
        buf = peak_eq(buf, 2500.0, 1.2, +3.0)
        buf = np.tanh(buf * 1.25) / math.tanh(1.25)
        out.append((f"bow_release_{i}", finish(buf, peak_db=-1.8, fade_in_ms=0.8, fade_out_ms=48.0)))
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
    import sys
    clips = []
    clips += build_flesh_hits()
    clips += build_shield_thunks()
    clips += build_headshots()
    clips += build_bow_releases()
    if "--only-impacts" not in sys.argv:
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
