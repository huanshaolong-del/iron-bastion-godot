"""
Original Studio-Composed Medieval Siege Soundtrack Synthesizer for Iron Bastion 3D.
100% original procedural synthesis (NumPy + stdlib wave) — zero third-party samples,
zero copyright risk, seamless circular-reverb loops for Steam commercial release.
"""
import os
import wave
import numpy as np

SR = 22050
OUT_DIR = r"D:\Games\IronBastion3D\iron-bastion-godot\assets\audio"


def midi_to_hz(m: float) -> float:
    return 440.0 * (2.0 ** ((m - 69.0) / 12.0))


def add_wrap(buf: np.ndarray, start_idx: int, sig: np.ndarray, loop: bool = True) -> None:
    n_buf = buf.shape[0]
    n_sig = sig.shape[0]
    if loop:
        idx = (np.arange(n_sig) + start_idx) % n_buf
        np.add.at(buf, idx, sig)
    else:
        end = min(n_buf, start_idx + n_sig)
        if end > start_idx:
            buf[start_idx:end] += sig[: end - start_idx]


def lowpass_simple(x: np.ndarray, alpha: float) -> np.ndarray:
    """Fast vectorized-friendly 1-pole smooth lowpass via FFT for zero-aliasing warmth."""
    n = x.shape[0]
    freqs = np.fft.rfftfreq(n, d=1.0 / SR)
    # Soft musical rolloff at cutoff = alpha Hz
    H = 1.0 / np.sqrt(1.0 + (freqs / max(60.0, alpha)) ** 4)
    return np.fft.irfft(np.fft.rfft(x, axis=0) * H[:, None], n=n, axis=0)


def hall_reverb(stereo: np.ndarray, wet: float = 0.28, loop: bool = True) -> np.ndarray:
    """Warm medieval stone-hall multi-tap circular reverb (seamless across loop seam!)."""
    out = stereo.copy()
    taps = [
        (0.061, 0.24, 0.14),
        (0.113, 0.15, 0.22),
        (0.187, 0.17, 0.11),
        (0.271, 0.10, 0.16),
        (0.389, 0.11, 0.08),
        (0.523, 0.07, 0.09),
    ]
    n = stereo.shape[0]
    wet_buf = np.zeros_like(stereo)
    for d_s, gl, gr in taps:
        d = int(d_s * SR)
        if loop:
            shifted = np.roll(stereo, d, axis=0)
        else:
            shifted = np.zeros_like(stereo)
            if d < n:
                shifted[d:] = stereo[: n - d]
        wet_buf[:, 0] += shifted[:, 0] * gl + shifted[:, 1] * (gr * 0.45)
        wet_buf[:, 1] += shifted[:, 1] * gr + shifted[:, 0] * (gl * 0.45)
    wet_buf = lowpass_simple(wet_buf, 2200.0)
    return out * (1.0 - wet * 0.35) + wet_buf * wet


def war_drum(rng: np.random.Generator, accent: float = 1.0, pan: float = 0.0) -> np.ndarray:
    dur = 0.72
    t = np.arange(int(dur * SR)) / SR
    # Pitch drop 96Hz -> 43Hz for chest-thumping medieval taiko/war drum
    f_inst = 43.0 + 54.0 * np.exp(-t * 16.0)
    phase = 2.0 * np.pi * np.cumsum(f_inst) / SR
    body = (0.78 * np.sin(phase) + 0.22 * np.sin(phase * 1.52)) * np.exp(-t * 5.2)
    # Warm leather beater transient
    noise = rng.standard_normal(t.shape[0])
    slap = noise * np.exp(-t * 42.0) * 0.32
    mono = (body + slap) * accent * 0.72
    # Gentle attack smoothing (3ms)
    att = np.minimum(1.0, t / 0.003)
    mono *= att
    l = mono * (0.5 - 0.35 * pan)
    r = mono * (0.5 + 0.35 * pan)
    return np.stack([l, r], axis=1)


def frame_drum(rng: np.random.Generator, accent: float = 0.6, pan: float = 0.2) -> np.ndarray:
    dur = 0.28
    t = np.arange(int(dur * SR)) / SR
    f_inst = 135.0 + 65.0 * np.exp(-t * 28.0)
    phase = 2.0 * np.pi * np.cumsum(f_inst) / SR
    body = np.sin(phase) * np.exp(-t * 15.0) * 0.55
    snare = rng.standard_normal(t.shape[0]) * np.exp(-t * 30.0) * 0.45
    mono = (body + snare) * accent * 0.42 * np.minimum(1.0, t / 0.002)
    return np.stack([mono * (0.5 - 0.4 * pan), mono * (0.5 + 0.4 * pan)], axis=1)


def anvil_strike(accent: float = 0.35, pan: float = -0.35) -> np.ndarray:
    dur = 0.55
    t = np.arange(int(dur * SR)) / SR
    s = np.zeros_like(t)
    for freq, amp, dec in [(620.0, 0.45, 9.0), (1185.0, 0.32, 12.0), (1790.0, 0.22, 15.0), (2640.0, 0.14, 20.0)]:
        s += amp * np.sin(2.0 * np.pi * freq * t) * np.exp(-t * dec)
    mono = s * accent * 0.30 * np.minimum(1.0, t / 0.0015)
    return np.stack([mono * (0.5 - 0.45 * pan), mono * (0.5 + 0.45 * pan)], axis=1)


def string_note(midi: float, dur: float, gain: float = 0.24, attack: float = 0.18, release: float = 0.28, pan: float = 0.0) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    f0 = midi_to_hz(midi)
    vib = 1.0 + 0.004 * np.sin(2.0 * np.pi * 4.6 * t) * np.minimum(1.0, t / 0.4)
    # 2 gently detuned bowed voices for warm orchestral ensemble width
    s_l = np.zeros(n)
    s_r = np.zeros(n)
    for det, wl, wr in [(-0.0025, 0.65, 0.35), (0.0025, 0.35, 0.65)]:
        ph = 2.0 * np.pi * np.cumsum(f0 * (1.0 + det) * vib) / SR
        v = np.zeros(n)
        for h in range(1, 7):
            if f0 * h < 4200.0:
                v += (1.0 / (h ** 1.35)) * np.sin(ph * h)
        s_l += v * wl
        s_r += v * wr
    env = np.minimum(1.0, t / max(0.01, attack)) * np.minimum(1.0, (dur - t) / max(0.02, release))
    env = np.clip(env, 0.0, 1.0)
    s_l *= env * gain * (0.52 - 0.25 * pan)
    s_r *= env * gain * (0.52 + 0.25 * pan)
    return np.stack([s_l, s_r], axis=1)


def brass_horn(midi: float, dur: float, gain: float = 0.26, pan: float = 0.0) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    f0 = midi_to_hz(midi)
    # Subtle brass breath attack + gentle pitch settle
    pitch_env = 1.0 - 0.008 * np.exp(-t * 22.0) + 0.0025 * np.sin(2.0 * np.pi * 4.2 * t) * np.minimum(1.0, t / 0.35)
    ph = 2.0 * np.pi * np.cumsum(f0 * pitch_env) / SR
    bright = np.minimum(1.0, t / 0.14)
    s = (
        1.00 * np.sin(ph)
        + 0.62 * bright * np.sin(ph * 2.0)
        + 0.38 * bright * np.sin(ph * 3.0)
        + 0.20 * bright * np.sin(ph * 4.0)
        + 0.09 * bright * np.sin(ph * 5.0)
    )
    env = np.minimum(1.0, t / 0.11) * np.minimum(1.0, (dur - t) / 0.22)
    env = np.clip(env, 0.0, 1.0)
    mono = s * env * gain * 0.45
    return np.stack([mono * (0.5 - 0.32 * pan), mono * (0.5 + 0.32 * pan)], axis=1)


def save_wav(filename: str, stereo: np.ndarray, peak_db: float = -3.0) -> None:
    # Soft warm analog limiter + normalize to target dB
    stereo = np.tanh(stereo * 1.15)
    peak = float(np.max(np.abs(stereo))) + 1e-6
    target = 10.0 ** (peak_db / 20.0)
    stereo = np.clip(stereo * (target / peak), -0.99, 0.99)
    pcm = (stereo * 32767.0).astype(np.int16)
    path = os.path.join(OUT_DIR, filename)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    kb = os.path.getsize(path) / 1024.0
    print(f"WROTE {filename} ({stereo.shape[0]/SR:.2f}s, {kb:.1f} KB)")


def compose_menu() -> None:
    rng = np.random.default_rng(101)
    bpm = 72.0
    beat = 60.0 / bpm
    total_beats = 24  # 20.0s seamless 6-bar solemn northern theme (D Dorian)
    buf = np.zeros((int(round(total_beats * beat * SR)), 2), dtype=np.float64)

    # Deep northern cello pedal & harmonic bed: Dm -> C -> Bb -> C -> Dm -> Am
    chords = [
        (0, 4, [38, 45, 50, 57]),
        (4, 4, [36, 43, 48, 55]),
        (8, 4, [34, 41, 46, 53]),
        (12, 4, [36, 43, 48, 55]),
        (16, 4, [38, 45, 50, 57]),
        (20, 4, [33, 40, 45, 52]),
    ]
    for st, dur_b, notes in chords:
        for i, m in enumerate(notes):
            pan = -0.35 if i % 2 == 0 else 0.35
            add_wrap(buf, int(st * beat * SR), string_note(m, dur_b * beat * 1.06, 0.22 if i < 2 else 0.14, 0.45, 0.55, pan), True)

    # Solemn Northern Brass Horn melody
    melody = [
        (1.0, 2.5, 62), (3.5, 0.8, 64), (4.5, 2.5, 65), (7.0, 1.0, 64),
        (8.5, 2.5, 62), (11.0, 1.0, 57), (12.5, 2.8, 60), (15.5, 0.8, 62),
        (16.5, 3.0, 69), (19.5, 1.0, 67), (20.5, 3.0, 64),
    ]
    for st, dur_b, m in melody:
        add_wrap(buf, int(st * beat * SR), brass_horn(m, dur_b * beat, 0.22, 0.12), True)

    # Distant heartbeat fortress war drums
    for b in range(0, total_beats, 4):
        add_wrap(buf, int(b * beat * SR), war_drum(rng, 0.72, -0.1), True)
        add_wrap(buf, int((b + 2.5) * beat * SR), war_drum(rng, 0.45, 0.15), True)

    buf = hall_reverb(buf, wet=0.38, loop=True)
    save_wav("bgm_menu.wav", buf, peak_db=-4.5)


def compose_wall_siege() -> None:
    rng = np.random.default_rng(202)
    bpm = 120.0
    beat = 60.0 / bpm
    total_beats = 32  # 16.0s driving 8-bar siege battle loop (D Minor)
    buf = np.zeros((int(round(total_beats * beat * SR)), 2), dtype=np.float64)

    # Relentless Medieval War-Drum & Frame-Drum pattern
    for bar in range(8):
        b0 = bar * 4.0
        add_wrap(buf, int(b0 * beat * SR), war_drum(rng, 1.0, -0.15), True)
        add_wrap(buf, int((b0 + 1.5) * beat * SR), war_drum(rng, 0.82, 0.18), True)
        add_wrap(buf, int((b0 + 2.0) * beat * SR), frame_drum(rng, 0.75, -0.35), True)
        add_wrap(buf, int((b0 + 2.5) * beat * SR), frame_drum(rng, 0.55, 0.35), True)
        add_wrap(buf, int((b0 + 3.0) * beat * SR), war_drum(rng, 0.90, 0.10), True)
        if bar % 2 == 1:
            add_wrap(buf, int((b0 + 3.5) * beat * SR), war_drum(rng, 0.78, -0.22), True)

    # Galloping Low Cello Ostinato (Dm - Bb - C - A)
    roots = [38, 38, 34, 34, 36, 36, 33, 38]
    for bar, r in enumerate(roots):
        b0 = bar * 4.0
        for sub in [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5]:
            g = 0.25 if sub in [0.0, 1.5, 3.0] else 0.16
            add_wrap(buf, int((b0 + sub) * beat * SR), string_note(r, 0.44 * beat, g, 0.03, 0.10, -0.25), True)
            add_wrap(buf, int((b0 + sub) * beat * SR), string_note(r + 12, 0.44 * beat, g * 0.55, 0.04, 0.10, 0.25), True)

    # Heroic Battlement Brass Theme
    horns = [
        (0.0, 1.8, 62), (2.0, 1.8, 69), (4.0, 1.4, 67), (5.5, 2.2, 65),
        (8.0, 1.8, 62), (10.0, 1.8, 70), (12.0, 1.4, 69), (13.5, 2.2, 65),
        (16.0, 1.8, 67), (18.0, 1.8, 72), (20.0, 1.4, 70), (21.5, 2.2, 69),
        (24.0, 1.8, 64), (26.0, 1.8, 69), (28.0, 3.6, 62),
    ]
    for st, dur_b, m in horns:
        add_wrap(buf, int(st * beat * SR), brass_horn(m, dur_b * beat, 0.30, 0.08), True)
        add_wrap(buf, int(st * beat * SR), brass_horn(m - 12, dur_b * beat, 0.18, -0.18), True)

    buf = hall_reverb(buf, wet=0.28, loop=True)
    save_wav("bgm_wall.wav", buf, peak_db=-3.0)


def compose_courtyard_stand() -> None:
    rng = np.random.default_rng(303)
    bpm = 134.0
    beat = 60.0 / bpm
    total_beats = 32  # ~14.33s frantic desperate Last Stand loop (C# Minor / Phrygian)
    buf = np.zeros((int(round(total_beats * beat * SR)), 2), dtype=np.float64)

    # Double-time war drums + iron shield/anvil strikes!
    for bar in range(8):
        b0 = bar * 4.0
        for sub, acc, p in [(0.0, 1.05, -0.1), (0.75, 0.72, 0.2), (1.5, 0.92, -0.2), (2.0, 0.85, 0.15), (3.0, 1.0, -0.12), (3.5, 0.85, 0.22)]:
            add_wrap(buf, int((b0 + sub) * beat * SR), war_drum(rng, acc, p), True)
        add_wrap(buf, int((b0 + 1.0) * beat * SR), frame_drum(rng, 0.85, -0.4), True)
        add_wrap(buf, int((b0 + 2.5) * beat * SR), frame_drum(rng, 0.85, 0.4), True)
        if bar % 2 == 0:
            add_wrap(buf, int((b0 + 2.0) * beat * SR), anvil_strike(0.45, -0.38 if bar % 4 == 0 else 0.38), True)

    # Urgent driving string ostinato (C#m -> D -> B -> G#7)
    roots = [37, 37, 38, 38, 35, 35, 32, 37]
    for bar, r in enumerate(roots):
        b0 = bar * 4.0
        for k in range(8):
            note = r + (0 if k % 2 == 0 else 7)
            add_wrap(buf, int((b0 + k * 0.5) * beat * SR), string_note(note, 0.42 * beat, 0.24, 0.02, 0.08, -0.3 if k % 2 == 0 else 0.3), True)

    # Desperate Heroic Brass Fanfare Calls
    calls = [
        (0.0, 1.5, 61), (1.5, 1.5, 68), (3.0, 1.0, 69), (4.0, 3.2, 68),
        (8.0, 1.5, 62), (9.5, 1.5, 69), (11.0, 1.0, 71), (12.0, 3.2, 68),
        (16.0, 1.5, 71), (17.5, 1.5, 73), (19.0, 1.0, 71), (20.0, 3.2, 68),
        (24.0, 1.8, 64), (26.0, 1.8, 67), (28.0, 3.5, 61),
    ]
    for st, dur_b, m in calls:
        add_wrap(buf, int(st * beat * SR), brass_horn(m, dur_b * beat, 0.32, 0.05), True)
        add_wrap(buf, int(st * beat * SR), brass_horn(m - 12, dur_b * beat, 0.22, -0.12), True)

    buf = hall_reverb(buf, wet=0.26, loop=True)
    save_wav("bgm_courtyard.wav", buf, peak_db=-2.8)


def compose_victory() -> None:
    rng = np.random.default_rng(404)
    dur = 9.5
    buf = np.zeros((int(dur * SR), 2), dtype=np.float64)

    # Triumphant timpani roll into D Major fanfare!
    for i in range(6):
        add_wrap(buf, int((0.10 + i * 0.14) * SR), war_drum(rng, 0.45 + i * 0.09, -0.2 + i * 0.08), False)
    for t_d in [1.0, 2.2, 3.4, 4.6]:
        add_wrap(buf, int(t_d * SR), war_drum(rng, 1.05, 0.0), False)

    # Soaring Victory Brass (D4 -> A4 -> B4 -> C#5 -> D5!)
    fanfare = [
        (1.0, 1.1, 62), (2.2, 1.1, 69), (3.4, 0.55, 71), (4.0, 0.55, 73), (4.6, 4.2, 74),
        (1.0, 1.1, 57), (2.2, 1.1, 62), (3.4, 1.1, 67), (4.6, 4.2, 69),
    ]
    for st, d_s, m in fanfare:
        add_wrap(buf, int(st * SR), brass_horn(m, d_s, 0.32, 0.10 if m > 68 else -0.14), False)

    # Lush D Major victory string swell
    for m, p in [(38, -0.35), (45, 0.35), (50, -0.2), (54, 0.2), (62, -0.15), (66, 0.15)]:
        add_wrap(buf, int(4.4 * SR), string_note(m, 4.6, 0.22, 0.35, 1.4, p), False)

    buf = hall_reverb(buf, wet=0.38, loop=False)
    save_wav("bgm_victory.wav", buf, peak_db=-3.0)


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    compose_menu()
    compose_wall_siege()
    compose_courtyard_stand()
    compose_victory()
    print("ALL_BGM_DONE")
