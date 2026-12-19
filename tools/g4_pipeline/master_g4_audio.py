"""
Industrial FFmpeg Audio Mastering Pipeline for Iron Bastion 3D G4 Assets:
  - 4 ACE-Step 1.5 Orchestral Symphonies -> seamless loop 44.1kHz Stereo OGG (-q:a 6, -16 dB RMS)
  - 48 EzAudio s3_xl Combat SFX / Foley / Ambience -> zero-lag trimmed MP3 / PCM16 WAV / OGG
  - 48 Qwen3-TTS Bilingual (ZH + EN) Commander Voices -> outdoor battlement EQ/echo OGG (-13 dB RMS)
Uses exact 2-pass volumedetect RMS gain + transparent alimiter (preserves sharp combat transients).
"""
import concurrent.futures
import re
import subprocess
from pathlib import Path

FFMPEG = r"C:\MediaToolkit\ffmpeg.exe"
SRC_AUDIO = Path(r"G:\我的云端硬盘\H3_Batch\IronBastion_G4\01_audio_out")
DST_AUDIO = Path(r"D:\Games\IronBastion3D\iron-bastion-godot\assets\audio")

# Pick richest studio take per BGM theme (verified via task-8095 astats audit)
BGM_PICKS = [
    ("bgm_menu_seed202.wav",      "bgm_menu.ogg",      True,  -16.5),
    ("bgm_wall_seed222.wav",      "bgm_wall.ogg",      True,  -15.5),
    ("bgm_courtyard_seed353.wav", "bgm_courtyard.ogg", True,  -15.5),
    ("bgm_victory_seed282.wav",   "bgm_victory.ogg",   False, -15.5),
]

# Combat MP3 SFX: (src_stem_prefix, count, max_dur_s, target_rms_db, trim_db)
COMBAT_MP3_SPECS = [
    ("sword_swing",        4, 0.85, -14.5, -38),
    ("sword_clash",        4, 1.35, -13.5, -38),
    ("flesh_hit",          3, 0.80, -13.5, -38),
    ("headshot",           3, 1.00, -13.0, -38),
    ("shield_thunk",       4, 0.95, -13.5, -38),
    ("bow_draw",           2, 1.80, -16.5, -42),
    ("bow_strain",         2, 1.80, -17.5, -42),
    ("arrow_nock",         2, 0.70, -15.5, -40),
    ("bow_release",        3, 0.85, -14.0, -38),
    ("warhorn",            2, 4.50, -13.0, -42),
    ("arrow_storm_whoosh", 3, 2.80, -13.5, -42),
    ("oil_pour_roar",      2, 3.60, -13.5, -42),
]

# 1P Foley WAVs: (src_file, dst_rel, max_dur_s, target_rms_db, trim_db)
FOLEY_WAV_SPECS = [
    ("step_stone_0.wav",      "foley/step_stone_0.wav",    0.42, -17.5, -36),
    ("step_stone_1.wav",      "foley/step_stone_1.wav",    0.42, -17.5, -36),
    ("step_stone_2.wav",      "foley/step_stone_2.wav",    0.42, -17.5, -36),
    ("step_stone_3.wav",      "foley/step_stone_3.wav",    0.42, -17.5, -36),
    ("step_land_0.wav",       "foley/step_land.wav",       0.65, -15.5, -38),
    ("unsheathe_steel_0.wav", "foley/unsheathe_steel.wav", 1.15, -14.5, -40),
    ("bow_equip_0.wav",       "foley/bow_equip.wav",       0.90, -15.5, -40),
    ("parry_ring_0.wav",      "foley/parry_ring.wav",      1.65, -12.5, -40),
]


def run_ff(args, label):
    p = subprocess.run([FFMPEG, "-hide_banner", "-loglevel", "error", "-y"] + args, capture_output=True, text=True)
    if p.returncode != 0:
        raise RuntimeError(f"FFmpeg failed on {label}: {p.stderr.strip()}")
    return label


def measure_audio(path: Path, af_pre: str = "") -> tuple[float, float]:
    """Return (duration_s, mean_volume_db) after optional pre-filter."""
    cmd = [FFMPEG, "-hide_banner", "-i", str(path)]
    af = f"{af_pre},volumedetect" if af_pre else "volumedetect"
    cmd += ["-af", af, "-f", "null", "-"]
    p = subprocess.run(cmd, capture_output=True, text=True)
    dur = 10.0
    mean_db = -18.0
    m_dur = re.search(r"Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)", p.stderr)
    if m_dur:
        dur = float(m_dur.group(1)) * 3600.0 + float(m_dur.group(2)) * 60.0 + float(m_dur.group(3))
    m_vol = re.search(r"mean_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", p.stderr)
    if m_vol:
        mean_db = float(m_vol.group(1))
    return dur, mean_db


def gain_filter(mean_db: float, target_db: float, max_boost: float = 12.0) -> str:
    g = max(-14.0, min(max_boost, target_db - mean_db))
    return f"volume={g:.2f}dB,alimiter=limit=0.88:level=false:attack=3:release=40"


def process_bgm(src_name, dst_name, seamless_loop, target_db):
    src = SRC_AUDIO / "bgm" / src_name
    dst = DST_AUDIO / dst_name
    dur, mean_db = measure_audio(src)
    gf = gain_filter(mean_db, target_db, max_boost=8.0)
    if seamless_loop and dur > 12.0:
        xf = 2.5
        mid_dur = dur - 2.0 * xf
        # Separate inputs avoid FFmpeg asplit buffer deadlock on long files!
        fc = (
            f"[0:a]aresample=44100,aformat=channel_layouts=stereo,{gf}[tail];"
            f"[1:a]aresample=44100,aformat=channel_layouts=stereo,{gf}[head];"
            f"[2:a]aresample=44100,aformat=channel_layouts=stereo,{gf}[mid];"
            f"[tail][head]acrossfade=d={xf:.3f}:c1=tri:c2=tri[seam];"
            f"[seam][mid]concat=n=2:v=0:a=1[out]"
        )
        args = [
            "-ss", f"{dur - xf:.3f}", "-t", f"{xf:.3f}", "-i", str(src),
            "-ss", "0", "-t", f"{xf:.3f}", "-i", str(src),
            "-ss", f"{xf:.3f}", "-t", f"{mid_dur:.3f}", "-i", str(src),
            "-filter_complex", fc, "-map", "[out]", "-c:a", "libvorbis", "-q:a", "6", str(dst),
        ]
        run_ff(args, dst_name)
    else:
        fade_out_st = max(1.0, dur - 2.5)
        af = (
            f"aresample=44100,aformat=channel_layouts=stereo,{gf},"
            f"afade=t=in:st=0:d=0.05,afade=t=out:st={fade_out_st:.3f}:d=2.5"
        )
        run_ff(["-i", str(src), "-af", af, "-c:a", "libvorbis", "-q:a", "6", str(dst)], dst_name)
    out_dur, _ = measure_audio(dst)
    return f"BGM  {dst_name:22s} ({dst.stat().st_size // 1024:4d} KB, dur={out_dur:5.1f}s)"


def process_ambience():
    src = SRC_AUDIO / "sfx" / "battle_ambience_0.wav"
    dst = DST_AUDIO / "battle_ambience.ogg"
    dur, mean_db = measure_audio(src)
    gf = gain_filter(mean_db, -21.0, max_boost=8.0)
    xf = 1.6
    mid_dur = max(1.0, dur - 2.0 * xf)
    fc = (
        f"[0:a]aresample=44100,aformat=channel_layouts=stereo,highpass=f=35,{gf}[tail];"
        f"[1:a]aresample=44100,aformat=channel_layouts=stereo,highpass=f=35,{gf}[head];"
        f"[2:a]aresample=44100,aformat=channel_layouts=stereo,highpass=f=35,{gf}[mid];"
        f"[tail][head]acrossfade=d={xf:.3f}:c1=tri:c2=tri[seam];"
        f"[seam][mid]concat=n=2:v=0:a=1[out]"
    )
    args = [
        "-ss", f"{dur - xf:.3f}", "-t", f"{xf:.3f}", "-i", str(src),
        "-ss", "0", "-t", f"{xf:.3f}", "-i", str(src),
        "-ss", f"{xf:.3f}", "-t", f"{mid_dur:.3f}", "-i", str(src),
        "-filter_complex", fc, "-map", "[out]", "-c:a", "libvorbis", "-q:a", "5", str(dst),
    ]
    run_ff(args, "battle_ambience.ogg")
    out_dur, _ = measure_audio(dst)
    return f"AMB  battle_ambience.ogg    ({dst.stat().st_size // 1024:4d} KB, dur={out_dur:5.1f}s)"


def process_sfx(src: Path, dst: Path, max_dur: float, target_db: float, trim_db: int, is_wav: bool):
    dst.parent.mkdir(parents=True, exist_ok=True)
    af_pre = (
        f"aresample=44100,aformat=channel_layouts=mono,highpass=f=45,"
        f"silenceremove=start_periods=1:start_duration=0.005:start_threshold={trim_db}dB,"
        f"atrim=0:{max_dur:.3f},asetpts=PTS-STARTPTS,"
        f"areverse,silenceremove=start_periods=1:start_duration=0.02:start_threshold={trim_db - 4}dB,areverse"
    )
    _, mean_db = measure_audio(src, af_pre)
    gf = gain_filter(mean_db, target_db, max_boost=12.0)
    af = f"{af_pre},afade=t=in:st=0:d=0.005,{gf}"
    if is_wav:
        args = ["-i", str(src), "-af", af, "-c:a", "pcm_s16le", "-ar", "44100", "-ac", "1", str(dst)]
    else:
        args = ["-i", str(src), "-af", af, "-c:a", "libmp3lame", "-b:a", "160k", "-ar", "44100", "-ac", "1", str(dst)]
    run_ff(args, dst.name)
    # Fallback if aggressive silence trim produced an overly short file
    if dst.stat().st_size < 1400:
        af_fb_pre = f"aresample=44100,aformat=channel_layouts=mono,highpass=f=45,atrim=0:{max_dur:.3f},asetpts=PTS-STARTPTS"
        _, mean_fb = measure_audio(src, af_fb_pre)
        gf_fb = gain_filter(mean_fb, target_db, max_boost=12.0)
        af_fb = f"{af_fb_pre},afade=t=in:st=0:d=0.008,{gf_fb}"
        if is_wav:
            args = ["-i", str(src), "-af", af_fb, "-c:a", "pcm_s16le", "-ar", "44100", "-ac", "1", str(dst)]
        else:
            args = ["-i", str(src), "-af", af_fb, "-c:a", "libmp3lame", "-b:a", "160k", "-ar", "44100", "-ac", "1", str(dst)]
        run_ff(args, dst.name + "_fb")
    return f"SFX  {dst.name:28s} ({dst.stat().st_size / 1024.0:5.1f} KB)"


def process_voice(src: Path, dst: Path):
    dst.parent.mkdir(parents=True, exist_ok=True)
    af_pre = (
        "aresample=44100,aformat=channel_layouts=mono,"
        "highpass=f=95,equalizer=f=2800:width_type=o:width=1.4:g=2.5,"
        "silenceremove=start_periods=1:start_duration=0.01:start_threshold=-40dB,"
        "areverse,silenceremove=start_periods=1:start_duration=0.03:start_threshold=-44dB,areverse,"
        "aecho=0.84:0.86:48:0.13"
    )
    _, mean_db = measure_audio(src, af_pre)
    gf = gain_filter(mean_db, -13.5, max_boost=12.0)
    af = f"{af_pre},{gf}"
    run_ff(["-i", str(src), "-af", af, "-c:a", "libvorbis", "-q:a", "5", str(dst)], dst.name)
    return f"VOX  {dst.parent.name}/{dst.name:24s} ({dst.stat().st_size / 1024.0:5.1f} KB)"


def main():
    tasks = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
        for src_name, dst_name, loop_flag, target_db in BGM_PICKS:
            tasks.append(ex.submit(process_bgm, src_name, dst_name, loop_flag, target_db))
        tasks.append(ex.submit(process_ambience))
        for prefix, count, max_dur, target_db, trim_db in COMBAT_MP3_SPECS:
            for idx in range(count):
                src = SRC_AUDIO / "sfx" / f"{prefix}_{idx}.wav"
                dst = DST_AUDIO / f"{prefix}_{idx}.mp3"
                tasks.append(ex.submit(process_sfx, src, dst, max_dur, target_db, trim_db, False))
        for src_name, dst_rel, max_dur, target_db, trim_db in FOLEY_WAV_SPECS:
            src = SRC_AUDIO / "sfx" / src_name
            dst = DST_AUDIO / dst_rel
            tasks.append(ex.submit(process_sfx, src, dst, max_dur, target_db, trim_db, True))
        for lang in ("zh", "en"):
            src_dir = SRC_AUDIO / "voices" / lang
            dst_dir = DST_AUDIO / "voices" / f"cmd_{lang}"
            for wav in sorted(src_dir.glob("*.wav")):
                dst = dst_dir / (wav.stem + ".ogg")
                tasks.append(ex.submit(process_voice, wav, dst))

        results = []
        for fut in concurrent.futures.as_completed(tasks):
            results.append(fut.result())

    for line in sorted(results):
        print(line)

    # Remove old synthetic bgm_*.wav (already backed up in D:\AGY_Workspace\_backups\v285_pre_g4_20261217\audio\)
    for old_bgm in ("bgm_menu.wav", "bgm_wall.wav", "bgm_courtyard.wav", "bgm_victory.wav"):
        for suffix in ("", ".import"):
            p = DST_AUDIO / (old_bgm + suffix)
            if p.exists():
                p.unlink()
                print(f"REMOVED_LEGACY {p.name}")

    print(f"ALL_AUDIO_MASTERED_OK total={len(results)}")


if __name__ == "__main__":
    main()
