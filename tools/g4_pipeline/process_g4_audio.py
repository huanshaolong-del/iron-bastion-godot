r"""Local Audio Post-Processor for Iron Bastion 3D G4 Asset Factory.

Takes approved raw audio from G:\我的云端硬盘\H3_Batch\IronBastion_G4\01_audio_out\
(or any local staged folder) and produces Godot 4.8 DX12-ready assets:
  - BGM: Seamless tail->head crossfade loop, -16 LUFS loudnorm, 44.1kHz Stereo PCM16 WAV
         (+ enforces Godot .import compress/mode=0 & edit/loop_mode=2 to avoid QOA crash!)
  - SFX: Leading/trailing silence trim, -1.5 dBTP limiter, clean fade-out, 44.1kHz PCM16 WAV
  - Voices (ZH/EN): Outdoor battlement short-reverb EQ + -12 LUFS loudnorm, 44.1kHz Mono PCM16 WAV

Usage:
  python tools/g4_pipeline/process_g4_audio.py --src "G:\我的云端硬盘\H3_Batch\IronBastion_G4\01_audio_out" --picks "picks.json"
"""
from __future__ import annotations

import argparse
import json
import shutil
import subprocess
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[2]
AUDIO_ROOT = PROJECT / "assets" / "audio"
FFMPEG = Path(r"C:\MediaToolkit\ffmpeg.exe")
if not FFMPEG.exists():
    FFMPEG = Path(shutil.which("ffmpeg") or "ffmpeg")


def _run_ffmpeg(args: list[str]) -> None:
    cmd = [str(FFMPEG), "-y", "-hide_banner", "-loglevel", "error"] + args
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError(f"FFmpeg failed: {' '.join(cmd)}\n{res.stderr}")


def _probe_duration(path: Path) -> float:
    ffprobe = FFMPEG.with_name("ffprobe.exe") if FFMPEG.suffix == ".exe" else Path(shutil.which("ffprobe") or "ffprobe")
    cmd = [
        str(ffprobe), "-v", "error", "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1", str(path),
    ]
    out = subprocess.check_output(cmd, text=True).strip()
    return float(out)


def process_bgm(src_wav: Path, dst_wav: Path, loop: bool, xfade_sec: float = 2.5) -> None:
    dst_wav.parent.mkdir(parents=True, exist_ok=True)
    dur = _probe_duration(src_wav)
    if loop and dur > xfade_sec * 3.0:
        # Seamless crossfade: wrap the final xfade_sec over the opening xfade_sec!
        body_end = dur - xfade_sec
        flt = (
            f"[0:a]loudnorm=I=-16:TP=-1.5:LRA=10,asplit=2[main][tail];"
            f"[main]atrim=start=0:end={body_end:.3f},asetpts=PTS-STARTPTS,"
            f"afade=t=in:st=0:d={xfade_sec:.3f}:curve=qsin[m];"
            f"[tail]atrim=start={body_end:.3f}:end={dur:.3f},asetpts=PTS-STARTPTS,"
            f"afade=t=out:st=0:d={xfade_sec:.3f}:curve=qsin[t];"
            f"[m][t]amix=inputs=2:duration=first:dropout_transition=0:normalize=0,"
            f"alimiter=limit=0.89[out]"
        )
        _run_ffmpeg([
            "-i", str(src_wav),
            "-filter_complex", flt, "-map", "[out]",
            "-ar", "44100", "-ac", "2", "-c:a", "pcm_s16le", str(dst_wav),
        ])
    else:
        _run_ffmpeg([
            "-i", str(src_wav),
            "-af", "loudnorm=I=-16:TP=-1.5:LRA=10,afade=t=out:st=" + f"{max(0.5, dur - 1.5):.3f}:d=1.5",
            "-ar", "44100", "-ac", "2", "-c:a", "pcm_s16le", str(dst_wav),
        ])
    _ensure_godot_wav_import(dst_wav, loop=loop)
    print(f"  [BGM] {src_wav.name} -> {dst_wav.relative_to(PROJECT)} (loop={loop})")


def process_sfx(src_wav: Path, dst_path: Path, max_sec: float, loop: bool = False) -> None:
    dst_path.parent.mkdir(parents=True, exist_ok=True)
    if loop:
        dur = _probe_duration(src_wav)
        xf = min(1.5, dur * 0.2)
        body_end = max(1.0, dur - xf)
        flt = (
            f"[0:a]loudnorm=I=-20:TP=-2.0:LRA=8,asplit=2[a][b];"
            f"[a]atrim=0:{body_end:.3f},asetpts=PTS-STARTPTS,afade=t=in:st=0:d={xf:.3f}[m];"
            f"[b]atrim={body_end:.3f}:{dur:.3f},asetpts=PTS-STARTPTS,afade=t=out:st=0:d={xf:.3f}[t];"
            f"[m][t]amix=inputs=2:duration=first:normalize=0[out]"
        )
        codec = ["-c:a", "libvorbis", "-q:a", "5"] if dst_path.suffix == ".ogg" else ["-c:a", "pcm_s16le"]
        _run_ffmpeg(["-i", str(src_wav), "-filter_complex", flt, "-map", "[out]", "-ar", "44100", "-ac", "2"] + codec + [str(dst_path)])
    else:
        af = (
            f"silenceremove=start_periods=1:start_duration=0.02:start_threshold=-42dB,"
            f"atrim=0:{max_sec:.2f},afade=t=out:st={max(0.1, max_sec - 0.12):.2f}:d=0.12,"
            f"alimiter=limit=0.84"
        )
        codec = ["-c:a", "libmp3lame", "-b:a", "192k"] if dst_path.suffix == ".mp3" else ["-c:a", "pcm_s16le"]
        _run_ffmpeg(["-i", str(src_wav), "-af", af, "-ar", "44100", "-ac", "1"] + codec + [str(dst_path)])
    if dst_path.suffix == ".wav":
        _ensure_godot_wav_import(dst_path, loop=loop)
    print(f"  [SFX] {src_wav.name} -> {dst_path.relative_to(PROJECT)}")


def process_voice(src_wav: Path, dst_wav: Path) -> None:
    dst_wav.parent.mkdir(parents=True, exist_ok=True)
    # Outdoor medieval stone wall acoustic presence: high-pass rumble cut, crisp presence boost, subtle stone early echo!
    af = (
        "silenceremove=start_periods=1:start_duration=0.02:start_threshold=-40dB,"
        "highpass=f=95,equalizer=f=2800:width_type=q:width=1.2:g=2.5,"
        "aecho=0.85:0.75:38|76:0.18|0.09,"
        "loudnorm=I=-12:TP=-1.5:LRA=7,alimiter=limit=0.88"
    )
    _run_ffmpeg(["-i", str(src_wav), "-af", af, "-ar", "44100", "-ac", "1", "-c:a", "pcm_s16le", str(dst_wav)])
    _ensure_godot_wav_import(dst_wav, loop=False)
    print(f"  [VOX] {src_wav.name} -> {dst_wav.relative_to(PROJECT)}")


def _ensure_godot_wav_import(wav_path: Path, loop: bool) -> None:
    imp = Path(str(wav_path) + ".import")
    if not imp.exists():
        return
    txt = imp.read_text(encoding="utf8")
    lines = []
    for line in txt.splitlines():
        if line.startswith("compress/mode="):
            lines.append("compress/mode=0")  # Mandatory PCM16 (avoids Godot 4.8 QOA loop_end crash!)
        elif line.startswith("edit/loop_mode="):
            lines.append("edit/loop_mode=2" if loop else "edit/loop_mode=0")
        else:
            lines.append(line)
    imp.write_text("\n".join(lines) + "\n", encoding="utf8")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True, help="Folder containing G4 01_audio_out/{bgm,sfx,voices}")
    ap.add_argument("--picks", default="", help="Optional JSON mapping job_id -> chosen filename")
    args = ap.parse_args()
    src_root = Path(args.src)
    picks = json.loads(Path(args.picks).read_text(encoding="utf8")) if args.picks and Path(args.picks).exists() else {}
    jobs = json.loads((Path(__file__).parent / "iron_bastion_g4_jobs.json").read_text(encoding="utf8"))

    bgm_dir = src_root / "bgm"
    for bj in jobs["stage_1a_bgm"]:
        chosen = picks.get(bj["id"])
        cand = (bgm_dir / chosen) if chosen else next(iter(sorted(bgm_dir.glob(f"{bj['id']}_seed*.wav"))), None)
        if cand and cand.exists():
            process_bgm(cand, PROJECT / bj["target_rel"], bool(bj["loop"]))

    sfx_dir = src_root / "sfx"
    foley_keys = {"step_stone", "step_land", "unsheathe_steel", "bow_equip", "parry_ring", "eagle_breath", "stamina_low"}
    for sj in jobs["stage_1b_sfx"]:
        sid = sj["id"]
        files = sorted(sfx_dir.glob(f"{sid}_*.wav"))
        if sid == "battle_ambience" and files:
            process_sfx(files[0], AUDIO_ROOT / "battle_ambience.ogg", float(sj["trim_sec"]), loop=True)
            continue
        for idx, f in enumerate(files[: int(sj["count"])]):
            if sid in foley_keys:
                dst = AUDIO_ROOT / "foley" / (f"{sid}_{idx}.wav" if int(sj["count"]) > 1 else f"{sid}.wav")
            else:
                dst = AUDIO_ROOT / (f"{sid}_{idx}.wav")
            process_sfx(f, dst, float(sj["trim_sec"]), loop=bool(sj.get("loop", False)))

    vox_dir = src_root / "voices"
    if vox_dir.exists():
        for lang in ("zh", "en"):
            for f in sorted((vox_dir / lang).glob("*.wav")) if (vox_dir / lang).exists() else []:
                process_voice(f, AUDIO_ROOT / "voices" / f"cmd_{lang}" / f.name)

    print("G4_AUDIO_POSTPROD_DONE")


if __name__ == "__main__":
    main()
