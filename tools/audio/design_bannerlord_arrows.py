"""
Mount & Blade Bannerlord-Grade Arrow Audio Designer & Mastering Pipeline (v2)
for Iron Bastion 3D.

Pass 2 Improvements after multimodal listening QA:
  - Removed heavy saturation/compression mud; crisp transient crest factors (-13 to -17 dB RMS).
  - Peak normalized to -1.8 dBFS pre-encode so libmp3lame inter-sample peaks stay <= -0.8 dB.
  - Tighter, drier flesh "噗!" (punchy chest thump + clean wet entry bite).
  - Truer hollow oak plank "咚咔!" shield knock (less bass drum, more wood clack & splinter).
  - Brighter, unmistakable Bannerlord "咔嚓噗!" headshot crack + subtle steel helmet ping.
  - Cleaner warbow string twang + silky goose-feather rip.
  - Rebuilt bow_draw as sparse, realistic bent yew creak + soft leather tension (no harsh rattle).
  - Silkier, chilling Doppler arrow flyby air slice (reduced sine whistle).
  - Crisp, un-mushed 12-15 hit staggered arrow_rain_impact barrage bed with clear staccato hits.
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
OUT_DIR = Path(r"D:\Games\IronBastion3D\iron-bastion-godot\assets\audio")
TMP_DIR = Path(r"D:\AGY_Workspace\_runtime\arrow_dsp_tmp")


# ---------------------------------------------------------------------------
# Pure NumPy DSP Primitives (RBJ Biquads, Time-Varying SVF, Modal Synthesis)
# ---------------------------------------------------------------------------

def biquad_filter(x: np.ndarray, b0: float, b1: float, b2: float,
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


def rb_lowpass(x: np.ndarray, fc: float, q: float = 0.707) -> np.ndarray:
    fc = float(np.clip(fc, 25.0, SR * 0.45))
    w0 = 2.0 * math.pi * fc / SR
    alpha = math.sin(w0) / (2.0 * q)
    cw = math.cos(w0)
    return biquad_filter(x, (1.0 - cw) * 0.5, 1.0 - cw, (1.0 - cw) * 0.5,
                         1.0 + alpha, -2.0 * cw, 1.0 - alpha)


def rb_highpass(x: np.ndarray, fc: float, q: float = 0.707) -> np.ndarray:
    fc = float(np.clip(fc, 20.0, SR * 0.45))
    w0 = 2.0 * math.pi * fc / SR
    alpha = math.sin(w0) / (2.0 * q)
    cw = math.cos(w0)
    return biquad_filter(x, (1.0 + cw) * 0.5, -(1.0 + cw), (1.0 + cw) * 0.5,
                         1.0 + alpha, -2.0 * cw, 1.0 - alpha)


def rb_bandpass(x: np.ndarray, fc: float, q: float = 1.5) -> np.ndarray:
    fc = float(np.clip(fc, 30.0, SR * 0.45))
    w0 = 2.0 * math.pi * fc / SR
    alpha = math.sin(w0) / (2.0 * q)
    cw = math.cos(w0)
    return biquad_filter(x, alpha, 0.0, -alpha,
                         1.0 + alpha, -2.0 * cw, 1.0 - alpha)


def rb_peaking(x: np.ndarray, fc: float, q: float, gain_db: float) -> np.ndarray:
    if abs(gain_db) < 0.05:
        return x
    A = 10.0 ** (gain_db / 40.0)
    w0 = 2.0 * math.pi * float(np.clip(fc, 30.0, SR * 0.45)) / SR
    alpha = math.sin(w0) / (2.0 * q)
    cw = math.cos(w0)
    return biquad_filter(x, 1.0 + alpha * A, -2.0 * cw, 1.0 - alpha * A,
                         1.0 + alpha / A, -2.0 * cw, 1.0 - alpha / A)


def tv_svf_bandpass(x: np.ndarray, fc_arr: np.ndarray, q: float = 1.5) -> np.ndarray:
    xs = x.tolist()
    fcs = np.clip(fc_arr, 40.0, SR * 0.36).tolist()
    out = [0.0] * len(xs)
    low = 0.0
    band = 0.0
    damp = 1.0 / max(0.55, q)
    k = 2.0 * math.pi / SR
    for i in range(len(xs)):
        f = 2.0 * math.sin(0.5 * k * fcs[i])
        if f > 0.85:
            f = 0.85
        xv = xs[i]
        fh = f * 0.5
        high = xv - low - damp * band
        band += fh * high
        low += fh * band
        high = xv - low - damp * band
        band += fh * high
        low += fh * band
        out[i] = band
    return np.asarray(out, dtype=np.float64)


def soft_sat(x: np.ndarray, drive: float = 1.15) -> np.ndarray:
    if drive <= 0.15:
        return x
    return np.tanh(x * drive) / math.tanh(drive)


def exp_env(t: np.ndarray, attack_s: float, decay_s: float) -> np.ndarray:
    att = np.clip(t / max(1e-5, attack_s), 0.0, 1.0)
    att = np.sqrt(att)
    dec = np.exp(-np.maximum(0.0, t - attack_s) / max(1e-5, decay_s))
    return att * dec


def place(buf: np.ndarray, sig: np.ndarray, start_s: float, gain: float = 1.0) -> None:
    i0 = int(round(start_s * SR))
    if i0 < 0:
        sig = sig[-i0:]
        i0 = 0
    if i0 >= len(buf) or len(sig) == 0:
        return
    n = min(len(sig), len(buf) - i0)
    buf[i0:i0 + n] += sig[:n] * gain


def pitch_sweep_sine(t: np.ndarray, f_start: float, f_end: float, tau: float) -> np.ndarray:
    phase = 2.0 * math.pi * (
        f_end * t + (f_start - f_end) * tau * (1.0 - np.exp(-t / max(1e-5, tau)))
    )
    return np.sin(phase)


def pink_noise(rng: np.random.Generator, n: int) -> np.ndarray:
    w = rng.standard_normal(n)
    spec = np.fft.rfft(w)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    safe_f = np.maximum(f, 20.0)
    scale = np.where(f > 20.0, 1.0 / np.sqrt(safe_f / 100.0), 0.0)
    y = np.fft.irfft(spec * scale, n=n)
    return y / (np.std(y) + 1e-9)


def brown_noise(rng: np.random.Generator, n: int) -> np.ndarray:
    w = rng.standard_normal(n)
    spec = np.fft.rfft(w)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    safe_f = np.maximum(f, 18.0)
    scale = np.where(f > 18.0, 1.0 / (safe_f / 80.0), 0.0)
    y = np.fft.irfft(spec * scale, n=n)
    return y / (np.std(y) + 1e-9)


def add_micro_room(x: np.ndarray, rng: np.random.Generator, wet: float = 0.055,
                   taps_ms=(7.5, 14.2, 24.5)) -> np.ndarray:
    y = x.copy()
    for k, ms in enumerate(taps_ms):
        d = int((ms + rng.uniform(-1.2, 1.2)) * SR / 1000.0)
        if d >= len(x) or d <= 0:
            continue
        g = wet * (0.62 ** k) * (1.0 if k % 2 == 0 else -0.78)
        tap = rb_lowpass(x, 3400.0 - 500.0 * k)
        y[d:] += tap[:-d] * g
    return y


def master_clip(x: np.ndarray, peak_db: float = -1.8, fade_out_ms: float = 28.0,
                drive: float = 1.08, highpass_hz: float = 38.0) -> np.ndarray:
    y = rb_highpass(x - np.mean(x), highpass_hz, 0.7)
    y = soft_sat(y, drive)
    pk = float(np.max(np.abs(y))) + 1e-12
    idx = np.where(np.abs(y) > pk * 0.02)[0]
    if len(idx):
        s = max(0, int(idx[0]) - int(0.0004 * SR))
        y = y[s:]
    fi = min(int(0.00035 * SR), len(y))
    if fi > 1:
        y[:fi] *= np.linspace(0.0, 1.0, fi)
    fo = min(int(fade_out_ms * SR / 1000.0), len(y))
    if fo > 2:
        y[-fo:] *= (np.cos(np.linspace(0.0, math.pi, fo)) * 0.5 + 0.5)
    pk = float(np.max(np.abs(y))) + 1e-12
    target = 10.0 ** (peak_db / 20.0)
    y = y * (target / pk)
    return np.clip(y, -0.95, 0.95)


def write_wav_and_mp3(x: np.ndarray, name: str) -> Path:
    TMP_DIR.mkdir(parents=True, exist_ok=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    wav_path = TMP_DIR / f"{name}.wav"
    mp3_path = OUT_DIR / f"{name}.mp3"
    pcm = np.clip(x * 32767.0, -32767.0, 32767.0).astype(np.int16)
    with wave.open(str(wav_path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    # Pure encode ONLY — never invoke buggy 2016 FFmpeg filterchains!
    cmd = [
        FFMPEG, "-hide_banner", "-loglevel", "error", "-y",
        "-i", str(wav_path),
        "-c:a", "libmp3lame", "-b:a", "192k", "-ar", str(SR), "-ac", "1",
        str(mp3_path),
    ]
    p = subprocess.run(cmd, capture_output=True, text=True)
    if p.returncode != 0:
        raise RuntimeError(f"FFmpeg encode failed for {name}: {p.stderr}")
    return mp3_path


# ---------------------------------------------------------------------------
# Pass 2 Sound Generators — Crisp, Weighty, Un-Compressed Bannerlord Realism
# ---------------------------------------------------------------------------

def gen_flesh_hit(idx: int) -> np.ndarray:
    """Tight, visceral Bannerlord '噗!' — dry punchy chest thud + leather bite + wet entry."""
    rng = np.random.default_rng(1100 + idx * 83)
    dur = rng.uniform(0.20, 0.25)
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    out = np.zeros(n, dtype=np.float64)

    # 1. Tight chest/ribcage thump (fast drop, short decay -> punchy, NOT boomy!)
    f0 = rng.uniform(175.0, 225.0)
    f1 = rng.uniform(62.0, 78.0)
    thump = pitch_sweep_sine(t, f0, f1, rng.uniform(0.018, 0.025))
    thump *= exp_env(t, 0.0008, rng.uniform(0.036, 0.048))
    out += thump * 1.10

    # 2. Padded leather / gambeson slap (300-1150 Hz tight burst)
    fc_l = np.linspace(rng.uniform(1050, 1450), rng.uniform(320, 460), n)
    leather = tv_svf_bandpass(pink_noise(rng, n), fc_l, q=1.05) * exp_env(t, 0.0007, rng.uniform(0.022, 0.032))
    out += leather * 0.90

    # 3. Clean wet tissue entry ("噗") — smooth short squelch, zero static fuzz
    fc_w = 2200.0 * np.exp(-t / 0.038) + rng.uniform(550.0, 760.0)
    wet_n = rb_lowpass(pink_noise(rng, n), 5200.0)
    wet = tv_svf_bandpass(wet_n, fc_w, q=1.55) * exp_env(t, 0.0018, rng.uniform(0.032, 0.045))
    mod = 0.6 + 0.55 * np.exp(-((t - rng.uniform(0.010, 0.022)) / 0.007) ** 2)
    out += wet * mod * 0.68

    # 4. Crisp bodkin arrowhead puncture snap
    snap = rb_bandpass(rng.standard_normal(n), rng.uniform(2600, 4100), q=1.2)
    out += snap * exp_env(t, 0.0003, rng.uniform(0.004, 0.0065)) * 0.48

    # 5. Tiny meaty body settle
    out += rb_lowpass(brown_noise(rng, n), 240.0) * exp_env(t, 0.006, 0.042) * 0.18

    out = rb_peaking(out, 130.0, 1.2, +3.0)
    out = rb_peaking(out, 390.0, 1.6, -2.5)
    out = rb_peaking(out, 1900.0, 1.2, +2.0)
    out = add_micro_room(out, rng, wet=0.045)
    return master_clip(out, peak_db=-1.6, fade_out_ms=26.0, drive=1.08, highpass_hz=45.0)


def gen_shield_thunk(idx: int) -> np.ndarray:
    """Dry thick solid oak plank '咚咔!' — unmistakable resonant wood knock + splinter crack."""
    rng = np.random.default_rng(2200 + idx * 101)
    dur = rng.uniform(0.24, 0.30)
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    out = np.zeros(n, dtype=np.float64)

    # 1. Higher, truer hollow oak board modal synthesis (sounds like OAK, not a kick drum!)
    base_f = rng.uniform(185.0, 240.0)
    modes = [
        (base_f * 0.78, 0.042, 0.72),  # shield body cavity
        (base_f * 1.00, 0.056, 1.00),  # primary oak plank knock
        (base_f * 1.72, 0.036, 0.64),  # cross-grain woody ring
        (base_f * 2.86, 0.022, 0.44),  # sharp wood clack ("咔")
        (base_f * 4.35, 0.013, 0.24),  # dry hardwood snap
    ]
    wood = np.zeros(n, dtype=np.float64)
    for mf, mdec, mg in modes:
        fm = mf * (1.0 + 0.11 * np.exp(-t / 0.009))
        ph = 2.0 * math.pi * np.cumsum(fm) / SR + rng.uniform(0.0, 0.3)
        wood += mg * np.sin(ph) * exp_env(t, 0.0005, mdec)
    out += wood * 0.92

    # 2. Hard arrow-head wood strike impulse (450-1300 Hz)
    knock = rb_bandpass(pink_noise(rng, n), rng.uniform(680, 1080), q=1.5)
    out += knock * exp_env(t, 0.0004, 0.015) * 0.85

    # 3. Crisp oak splinter crack ("咔!") + tiny wood chip pop
    crack_hi = rb_bandpass(rng.standard_normal(n), rng.uniform(2100, 3400), q=1.25)
    t_s1 = rng.uniform(0.006, 0.013)
    c_env = exp_env(t, 0.00025, 0.0052)
    c_env += 0.58 * np.where(t >= t_s1, exp_env(np.maximum(0.0, t - t_s1), 0.00025, 0.0038), 0.0)
    out += crack_hi * c_env * 0.92

    # 4. Subtle embedded shaft twang
    f_sh = rng.uniform(280.0, 355.0)
    shaft = np.sin(2.0 * math.pi * f_sh * t) * exp_env(t, 0.005, rng.uniform(0.032, 0.050))
    out += shaft * 0.12

    out = rb_peaking(out, 235.0, 1.3, +2.6)
    out = rb_peaking(out, 1650.0, 1.2, +2.5)
    out = add_micro_room(out, rng, wet=0.055)
    return master_clip(out, peak_db=-1.6, fade_out_ms=26.0, drive=1.05, highpass_hz=68.0)


def gen_headshot(idx: int) -> np.ndarray:
    """Signature Bannerlord '咔嚓噗!' — razor-crisp helmet/bone double crack + deep rewarding thud."""
    rng = np.random.default_rng(3300 + idx * 113)
    dur = rng.uniform(0.32, 0.39)
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    out = np.zeros(n, dtype=np.float64)

    # 1. Satisfying punchy chest/neck thud anchor
    sub = pitch_sweep_sine(t, rng.uniform(195, 235), rng.uniform(56, 68), 0.022)
    sub *= exp_env(t, 0.0008, rng.uniform(0.052, 0.068))
    out += sub * 0.88

    # 2. Primary crisp steel/skull CRACK ("咔!")
    c1 = rb_bandpass(rng.standard_normal(n), rng.uniform(2400, 3400), q=1.1)
    c1 += 0.65 * rb_bandpass(rng.standard_normal(n), rng.uniform(4500, 6200), q=1.35)
    out += c1 * exp_env(t, 0.0002, 0.0085) * 1.15

    # 3. Secondary bone-fracture snap ("嚓!") +16..23ms later
    t2 = rng.uniform(0.016, 0.023)
    ts = np.maximum(0.0, t - t2)
    m2 = (t >= t2).astype(np.float64)
    c2 = rb_bandpass(rng.standard_normal(n), rng.uniform(2000, 3000), q=1.3)
    c2 += 0.50 * rb_bandpass(rng.standard_normal(n), rng.uniform(3800, 5600), q=1.5)
    out += c2 * m2 * exp_env(ts, 0.00025, 0.0105) * 0.90

    # 4. Crisp short medieval steel spangenhelm resonance (subtle dopamine ping, never cartoonish)
    f_h1 = rng.uniform(1220, 1520)
    helm = (
        0.52 * np.sin(2.0 * math.pi * f_h1 * t) * exp_env(t, 0.0003, rng.uniform(0.075, 0.11)) +
        0.34 * np.sin(2.0 * math.pi * f_h1 * rng.uniform(1.58, 1.66) * t) * exp_env(t, 0.0003, rng.uniform(0.048, 0.070)) +
        0.20 * np.sin(2.0 * math.pi * f_h1 * rng.uniform(2.42, 2.55) * t) * exp_env(t, 0.0003, rng.uniform(0.028, 0.042))
    )
    out += helm * (0.28 if idx % 2 == 0 else 0.18)

    # 5. Tight wet core ("噗!") uniting crack and thud
    fc_w = 2200.0 * np.exp(-t / 0.036) + 520.0
    wet = tv_svf_bandpass(pink_noise(rng, n), fc_w, q=1.35) * exp_env(t, 0.0012, 0.038)
    out += wet * 0.65

    out = rb_peaking(out, 118.0, 1.2, +2.8)
    out = rb_peaking(out, 2850.0, 1.1, +3.6)
    out = rb_peaking(out, 5200.0, 1.3, +1.8)
    out = add_micro_room(out, rng, wet=0.065, taps_ms=(8.5, 16.5, 29.0))
    return master_clip(out, peak_db=-1.5, fade_out_ms=32.0, drive=1.08, highpass_hz=45.0)


def gen_bow_release(idx: int) -> np.ndarray:
    """Heavy warbow '嘣嗖!' — clean taut hemp string snap + limb kick + silky fletching rip."""
    rng = np.random.default_rng(4400 + idx * 91)
    dur = rng.uniform(0.28, 0.34)
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    out = np.zeros(n, dtype=np.float64)

    # 1. Clean taut bowstring twang (slightly higher, crisper tension drop)
    f0 = rng.uniform(134.0, 172.0)
    twang = np.zeros(n, dtype=np.float64)
    for ratio, dec, amp in [
        (1.00, rng.uniform(0.058, 0.082), 0.85),
        (2.02, 0.038, 0.48),
        (3.05, 0.025, 0.25),
        (4.12, 0.015, 0.12),
    ]:
        ft = f0 * ratio * (1.0 + 0.14 * np.exp(-t / 0.015))
        ph = 2.0 * math.pi * np.cumsum(ft) / SR
        twang += amp * np.sin(ph) * exp_env(t, 0.0004, dec)
    out += twang * 0.68

    # 2. Yew limb recoil thump
    limb = pitch_sweep_sine(t, rng.uniform(150, 185), rng.uniform(66, 82), 0.016)
    limb *= exp_env(t, 0.0006, 0.028)
    out += limb * 0.62

    # 3. Crisp leather-tab release snap
    snap = rb_bandpass(rng.standard_normal(n), rng.uniform(1800, 2900), q=1.2)
    out += snap * exp_env(t, 0.00025, 0.006) * 0.65

    # 4. Silky goose-feather air-rip whoosh ("嗖!")
    fc_wh = rng.uniform(700, 880) + rng.uniform(2100, 2900) * np.exp(-((t - 0.036) / 0.048) ** 2)
    wh_env = np.exp(-((t - 0.040) / rng.uniform(0.048, 0.064)) ** 2) * np.clip(t / 0.006, 0.0, 1.0)
    whoosh = tv_svf_bandpass(pink_noise(rng, n), fc_wh, q=1.1) * wh_env
    air = tv_svf_bandpass(rng.standard_normal(n), fc_wh * 1.55, q=1.45) * wh_env
    out += whoosh * 0.90 + air * 0.25

    out = rb_peaking(out, 155.0, 1.1, +2.0)
    out = rb_peaking(out, 2200.0, 1.0, +1.5)
    out = add_micro_room(out, rng, wet=0.04)
    return master_clip(out, peak_db=-1.8, fade_out_ms=34.0, drive=1.05, highpass_hz=55.0)


def _load_raw_g4_segment(filename: str, start_s: float, dur_s: float) -> np.ndarray:
    """Read a short mono slice from read-only G4 raw EzAudio WAV and resample to 44.1kHz."""
    p = Path(r"G:\我的云端硬盘\H3_Batch\IronBastion_G4\01_audio_out\sfx") / filename
    with wave.open(str(p), "rb") as wf:
        sr = wf.getframerate()
        ch = wf.getnchannels()
        raw = np.frombuffer(wf.readframes(wf.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
    if ch > 1:
        raw = raw.reshape(-1, ch).mean(axis=1)
    s0 = max(0, int(start_s * sr))
    e0 = min(len(raw), s0 + int(dur_s * sr))
    seg = raw[s0:e0]
    new_n = max(64, int(round(len(seg) * SR / sr)))
    res = np.interp(np.linspace(0.0, 1.0, new_n), np.linspace(0.0, 1.0, len(seg)), seg)
    pk = float(np.max(np.abs(res))) + 1e-12
    return res / pk


def gen_bow_draw(idx: int) -> np.ndarray:
    """Pass 3: Heavy, dry, tactile bent yew/ash wood creak + subtle leather pull (zero wind swell!)."""
    rng = np.random.default_rng(5590 + idx * 149)
    dur = 0.78 if idx == 0 else 0.74
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    out = np.zeros(n, dtype=np.float64)

    # Smooth tactile pull envelope (slow bend -> tight hold near end)
    env_pull = np.clip(t / 0.09, 0.0, 1.0) * (0.35 + 0.65 * (t / dur) ** 0.85)
    env_pull *= np.clip((dur - t) / 0.11, 0.0, 1.0)

    # 1. Core real G4 EzAudio bent-wood tension (restrained dry slice from bow_strain_0.wav!)
    # bow_strain_0.wav around 8.05-8.75s has genuine organic taut yew creak; variant 1 shifts slightly + subtle resample.
    if idx == 0:
        foley = _load_raw_g4_segment("bow_strain_0.wav", 7.98, 0.78)
    else:
        foley_src = _load_raw_g4_segment("bow_strain_0.wav", 8.08, 0.82)
        foley = np.interp(np.linspace(0.0, 1.0, n), np.linspace(0.0, 1.0, len(foley_src)), foley_src)
    if len(foley) < n:
        foley = np.pad(foley, (0, n - len(foley)))
    else:
        foley = foley[:n]
    # Remove airy hiss & keep deep taut bent-yew woody body (135-1650 Hz!)
    foley = rb_highpass(foley, 135.0, 0.75)
    foley = rb_lowpass(foley, 1650.0, 0.8)
    foley = rb_peaking(foley, 240.0 if idx == 0 else 210.0, 1.1, +5.0)
    foley = rb_peaking(foley, 680.0 if idx == 0 else 590.0, 1.4, -1.5)
    out += foley * env_pull * 0.90

    # 2. Sparse crisp dry wood-grain creak micro-pops (real ash/yew limb flexing under draw weight)
    tick_times = [0.14, 0.27, 0.36, 0.51, 0.59, 0.66] if idx == 0 else [0.11, 0.22, 0.34, 0.44, 0.56, 0.63]
    for k, tk in enumerate(tick_times):
        tk_j = tk + rng.uniform(-0.02, 0.02)
        ts = np.maximum(0.0, t - tk_j)
        m = (t >= tk_j).astype(np.float64)
        f_w = rng.uniform(360.0, 720.0) + 100.0 * (k / len(tick_times))
        w_imp = rb_bandpass(rng.standard_normal(n), f_w, q=4.5)
        w_imp += 0.48 * np.sin(2.0 * math.pi * f_w * 0.88 * ts)
        out += w_imp * m * exp_env(ts, 0.0004, rng.uniform(0.008, 0.017)) * rng.uniform(0.22, 0.42)

    # 3. Very subtle restrained leather glove / hemp string friction (NO breathy wind!)
    fc_f = 420.0 + 360.0 * (t / dur)
    leather = tv_svf_bandpass(pink_noise(rng, n), fc_f, q=2.2) * env_pull * 0.05
    out += leather

    out = rb_highpass(out, 115.0, 0.72)
    out = rb_lowpass(out, 2400.0, 0.75)
    return master_clip(out, peak_db=-5.0, fade_out_ms=65.0, drive=1.06, highpass_hz=110.0)


def gen_arrow_flyby(idx: int) -> np.ndarray:
    """Silky, chilling high-velocity Doppler '嗖——!' air slice past the ears."""
    rng = np.random.default_rng(6600 + idx * 151)
    dur = rng.uniform(0.25, 0.32)
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR

    t0 = dur * rng.uniform(0.40, 0.47)
    dist_t = (t - t0) / rng.uniform(0.044, 0.056)
    env = 1.0 / (1.0 + dist_t ** 2) ** 1.15
    env *= np.clip(t / 0.024, 0.0, 1.0) * np.clip((dur - t) / 0.045, 0.0, 1.0)

    cos_theta = -dist_t / np.sqrt(1.0 + dist_t ** 2)
    beta = rng.uniform(0.38, 0.48)
    doppler = 1.0 / (1.0 - beta * cos_theta)
    f_center = rng.uniform(1350.0, 1750.0) * doppler

    # Wide silky air slice (q=1.1 -> airy, never resonant/phasey!)
    jet = tv_svf_bandpass(pink_noise(rng, n), f_center, q=1.10) * env
    edge = tv_svf_bandpass(rng.standard_normal(n), f_center * 1.75, q=1.45) * env * 0.30
    # Very subtle eerie fletching whistle underneath (-26 dB relative)
    w_freq = f_center * rng.uniform(1.15, 1.30)
    whistle = np.sin(2.0 * math.pi * np.cumsum(w_freq) / SR) * (env ** 1.5) * 0.045
    whoomp = rb_lowpass(brown_noise(rng, n), 300.0) * (env ** 1.9) * 0.28

    out = jet + edge + whistle + whoomp
    out = rb_highpass(out, 160.0, 0.7)
    out = rb_lowpass(out, 9000.0, 0.7)
    return master_clip(out, peak_db=-2.2, fade_out_ms=34.0, drive=1.02, highpass_hz=140.0)


def gen_turf_thud(rng: np.random.Generator) -> np.ndarray:
    dur = rng.uniform(0.11, 0.16)
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    th = pitch_sweep_sine(t, rng.uniform(118, 152), rng.uniform(48, 60), 0.020)
    th *= exp_env(t, 0.0008, 0.028)
    gr = rb_bandpass(brown_noise(rng, n), rng.uniform(220, 420), 1.1) * exp_env(t, 0.001, 0.024)
    return rb_lowpass(th * 0.75 + gr * 0.55, 850.0)


def gen_arrow_rain_impact(idx: int, flesh_bank: list[np.ndarray],
                          shield_bank: list[np.ndarray],
                          head_bank: list[np.ndarray]) -> np.ndarray:
    """Crisp, un-mushed 0.85-1.02s '噗-咚-咔-噗-咚' volley barrage bed (clear discrete hits!)."""
    rng = np.random.default_rng(7700 + idx * 179)
    dur = rng.uniform(0.84, 1.00)
    n = int(dur * SR)
    out = np.zeros(n, dtype=np.float64)

    # Very subtle overhead arrow-shower air wash (-24 dB)
    fc_bed = 1650.0 * np.exp(-((np.arange(n) / SR - 0.16) / 0.34) ** 2) + 580.0
    bed_env = np.clip((np.arange(n) / SR) / 0.03, 0.0, 1.0) * np.exp(-np.arange(n) / SR / 0.45)
    out += tv_svf_bandpass(pink_noise(rng, n), fc_bed, q=0.85) * bed_env * 0.065

    # 13-15 well-spaced tactile impacts so each "噗! 咚! 咔!" pops clearly instead of smearing!
    count = int(rng.integers(13, 16))
    times = [0.0]
    for _ in range(count - 1):
        u = rng.beta(1.35, 2.35)
        times.append(0.03 + u * (dur - 0.24))
    times.sort()
    # Enforce >= 24ms minimum gap between primary impacts for crystal-clear staccato cascade
    for k in range(1, len(times)):
        if times[k] - times[k - 1] < 0.026:
            times[k] = min(dur - 0.18, times[k - 1] + rng.uniform(0.026, 0.052))

    for k, t_hit in enumerate(times):
        roll = rng.random()
        if roll < 0.44:
            clip = flesh_bank[int(rng.integers(0, len(flesh_bank)))]
            g = rng.uniform(0.28, 0.72)
        elif roll < 0.80:
            clip = shield_bank[int(rng.integers(0, len(shield_bank)))]
            g = rng.uniform(0.28, 0.68)
        elif roll < 0.90:
            clip = head_bank[int(rng.integers(0, len(head_bank)))]
            g = rng.uniform(0.22, 0.42)
        else:
            clip = gen_turf_thud(rng)
            g = rng.uniform(0.24, 0.44)

        rate = rng.uniform(0.87, 1.17)
        new_len = max(64, int(len(clip) / rate))
        res = np.interp(np.linspace(0.0, 1.0, new_len), np.linspace(0.0, 1.0, len(clip)), clip)
        # Spatial depth variance: closer hits bright, distant hits softly damped
        dist_lp = rng.uniform(2600.0, 11500.0) if g < 0.50 else rng.uniform(6500.0, 14000.0)
        res = rb_lowpass(res, dist_lp, 0.72)
        place(out, res, t_hit, g)

    out = add_micro_room(out, rng, wet=0.065, taps_ms=(9.0, 19.0, 34.0))
    return master_clip(out, peak_db=-1.6, fade_out_ms=60.0, drive=1.05, highpass_hz=45.0)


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
    only_draw = "--only-bow-draw" in sys.argv
    if only_draw:
        banks = [("bow_draw", [gen_bow_draw(i) for i in range(2)])]
    else:
        flesh_bank = [gen_flesh_hit(i) for i in range(4)]
        shield_bank = [gen_shield_thunk(i) for i in range(4)]
        head_bank = [gen_headshot(i) for i in range(4)]
        release_bank = [gen_bow_release(i) for i in range(4)]
        draw_bank = [gen_bow_draw(i) for i in range(2)]
        flyby_bank = [gen_arrow_flyby(i) for i in range(4)]
        rain_bank = [gen_arrow_rain_impact(i, flesh_bank, shield_bank, head_bank) for i in range(3)]
        banks = [
            ("flesh_hit", flesh_bank),
            ("shield_thunk", shield_bank),
            ("headshot", head_bank),
            ("bow_release", release_bank),
            ("bow_draw", draw_bank),
            ("arrow_flyby", flyby_bank),
            ("arrow_rain_impact", rain_bank),
        ]

    print(f"{'FILE':26s} {'SIZE':>7s} {'DUR':>8s} {'PEAK':>7s} {'MEAN':>7s}")
    print("-" * 60)
    total = 0
    for prefix, clips in banks:
        for i, x in enumerate(clips):
            name = f"{prefix}_{i}"
            mp3 = write_wav_and_mp3(x, name)
            dur, pk, mn = measure_mp3(mp3)
            print(f"{mp3.name:26s} {mp3.stat().st_size:6d}B {dur:6.0f}ms {pk:5.1f}dB {mn:5.1f}dB")
            if pk < -10.0:
                raise RuntimeError(f"SILENT/QUIET OUTPUT DETECTED: {mp3.name} pk={pk}dB")
            total += 1
    print(f"\nDONE v2: Generated and verified {total} Bannerlord arrow MP3 assets -> {OUT_DIR}")


if __name__ == "__main__":
    main()
