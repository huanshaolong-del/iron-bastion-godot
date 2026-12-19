#!/usr/bin/env python3
"""Iron Bastion 3D — Colab Pro+ G4 (RTX PRO 6000 Blackwell 96GB) Zero-Token Asset Factory.

100% Commercial-Safe (MIT / Apache-2.0) & 100% Ungated (ZERO HuggingFace Token):
  - Stage 1C (Voices): Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign (Apache-2.0) -> 48 ZH+EN commander lines
  - Stage 1B (SFX):    OpenSound/EzAudio s3_xl (MIT)                     -> 48 combat SFX + ambience
  - Stage 1A (BGM):    ACE-Music/ACE-Step-1.5 (MIT)                      -> 12 orchestral siege BGM tracks
  - Stage 2A (Ref 2D): black-forest-labs/FLUX.1-schnell (Apache-2.0)     -> 24 studio-gray weapon/prop concepts
  - Stage 3  (Art/Nrm):FLUX.1-schnell + prs-eth/marigold-normals-v0-1    -> 12 Steam key arts + 10 textures + 4 normals
  - Stage 2B (3D PBR): microsoft/TRELLIS.2-4B (MIT, isolated Py3.11 venv)
                       with automatic Apache-2.0 Step1X-3D & MIT TripoSG fallbacks -> 12 PBR GLB meshes

Rules enforced:
  - Model weights stay strictly on Colab local NVMe (/content/hf_cache) — NEVER written to Google Drive.
  - Only clean deliverables, QA contact sheets & compact progress logs are written to Drive.
  - NEVER calls runtime.unassign() or shuts down Colab (user manages shutdown manually).
"""
from __future__ import annotations

import argparse
import dataclasses
import gc
import glob
import hashlib
import inspect
import json
import os
if os.path.isdir("/content"):
    os.chdir("/content")
import shutil
import subprocess
import sys
import time
import traceback
from pathlib import Path
from typing import Any


DEFAULT_DRIVE_ROOT = "/content/drive/MyDrive/H3_Batch/IronBastion_G4"
LOG_FILE: Path | None = None
REPORT_FILE: Path | None = None
REPORT: dict[str, Any] = {}


def log(msg: str) -> None:
    ts = time.strftime("%H:%M:%S")
    line = f"[{ts}] {msg}"
    print(line, flush=True)
    if LOG_FILE is not None:
        try:
            LOG_FILE.parent.mkdir(parents=True, exist_ok=True)
            with LOG_FILE.open("a", encoding="utf-8") as f:
                f.write(line + "\n")
        except Exception:
            pass


def save_report() -> None:
    if REPORT_FILE is not None:
        try:
            REPORT["updated_at"] = time.strftime("%Y-%m-%d %H:%M:%S")
            REPORT_FILE.parent.mkdir(parents=True, exist_ok=True)
            REPORT_FILE.write_text(json.dumps(REPORT, ensure_ascii=False, indent=2), encoding="utf-8")
        except Exception as ex:
            log(f"WARN: failed saving report: {ex}")


def stable_seed(base: int, key: str, offset: int = 0) -> int:
    digest = hashlib.md5(key.encode("utf-8")).hexdigest()
    return base + (int(digest[:8], 16) % 100_000) + offset


def run_cmd(
    cmd: list[str] | str,
    cwd: str | None = None,
    env: dict[str, str] | None = None,
    timeout: int = 900,
    check: bool = False,
) -> subprocess.CompletedProcess:
    if cwd is None:
        cwd = "/content" if os.path.isdir("/content") else None
    shell = isinstance(cmd, str)
    label = cmd if shell else " ".join(cmd[:6])
    log(f"  $ {label}")
    res = subprocess.run(
        cmd,
        cwd=cwd,
        env=env,
        shell=shell,
        timeout=timeout,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )
    if res.returncode != 0:
        tail = "\n".join((res.stdout or "").splitlines()[-25:])
        log(f"  [rc={res.returncode}] tail:\n{tail}")
        if check:
            raise RuntimeError(f"Command failed (rc={res.returncode}): {label}")
    return res


def clear_gpu() -> None:
    gc.collect()
    try:
        import torch
        if torch.cuda.is_available():
            torch.cuda.empty_cache()
            torch.cuda.ipc_collect()
    except Exception:
        pass


def save_contact_sheet(
    image_paths: list[Path],
    out_path: Path,
    cols: int = 4,
    cell_w: int = 384,
    cell_h: int = 384,
) -> None:
    from PIL import Image, ImageDraw

    valid = [Path(p) for p in image_paths if Path(p).exists()]
    if not valid:
        return
    rows = (len(valid) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell_w, rows * cell_h), (24, 26, 30))
    draw = ImageDraw.Draw(sheet)
    for idx, p in enumerate(valid):
        try:
            im = Image.open(p).convert("RGB")
            im.thumbnail((cell_w - 8, cell_h - 28))
            r, c = divmod(idx, cols)
            x0 = c * cell_w + (cell_w - im.width) // 2
            y0 = r * cell_h + 4 + (cell_h - 28 - im.height) // 2
            sheet.paste(im, (x0, y0))
            draw.text((c * cell_w + 8, (r + 1) * cell_h - 22), p.stem[:38], fill=(245, 224, 150))
        except Exception as ex:
            log(f"  WARN contact_sheet skip {p.name}: {ex}")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path, quality=92)
    log(f"  Saved QA contact sheet: {out_path.name} ({len(valid)} tiles)")


def disk_summary(path: str = "/content") -> str:
    st = shutil.disk_usage(path)
    used_gb = st.used / (1024 ** 3)
    free_gb = st.free / (1024 ** 3)
    total_gb = st.total / (1024 ** 3)
    return f"used={used_gb:.1f}GB free={free_gb:.1f}GB total={total_gb:.1f}GB"


def vram_summary() -> str:
    try:
        import torch
        if torch.cuda.is_available():
            free_b, total_b = torch.cuda.mem_get_info()
            props = torch.cuda.get_device_properties(0)
            return f"{props.name} (sm_{props.major}{props.minor}) | Free VRAM: {free_b/1e9:.1f}/{total_b/1e9:.1f} GB"
    except Exception as ex:
        return f"VRAM check error: {ex}"
    return "CUDA unavailable"


# ---------------------------------------------------------------------------
# Stage 0: Reclaim /content NVMe & VRAM from previous Silvia3D/Cinema session
# ---------------------------------------------------------------------------
def stage_cleanup() -> dict[str, Any]:
    t0 = time.time()
    if os.path.isdir("/content"):
        os.chdir("/content")
    log("=== STAGE 0: Disk & VRAM Reclamation ===")
    log(f"Before cleanup -> Disk: {disk_summary()} | GPU: {vram_summary()}")

    # Terminate lingering background servers from previous notebook cells (never self/jupyter!)
    my_pids = {os.getpid(), os.getppid()}
    for pattern in ["h3d_factory.py", "ComfyUI/main.py", "cloudflared"]:
        try:
            out = subprocess.run(["pgrep", "-f", pattern], text=True, capture_output=True).stdout
            for line in out.splitlines():
                if line.strip().isdigit():
                    pid = int(line.strip())
                    if pid not in my_pids:
                        os.kill(pid, 9)
                        log(f"  Killed lingering process {pattern} (pid={pid})")
        except Exception:
            pass
    time.sleep(1.5)
    clear_gpu()

    # Delete obsolete caches/repos strictly inside /content or /root/.cache (NEVER Google Drive!)
    obsolete_globs = [
        "/content/Hunyuan3D-2.1",
        "/content/ComfyUI",
        "/content/silvia3d_out",
        "/content/h3d_factory.py",
        "/content/hf_cache/hub/models--Comfy-Org*",
        "/content/hf_cache/hub/models--tencent*",
        "/content/hf_cache/hub/models--Tencent*",
        "/root/.cache/huggingface/hub/models--Comfy-Org*",
        "/root/.cache/huggingface/hub/models--tencent*",
        "/root/.cache/huggingface/hub/models--Tencent*",
    ]
    removed = []
    for pat in obsolete_globs:
        for match in glob.glob(pat):
            p = Path(match)
            if str(p).startswith("/content/drive"):
                continue
            try:
                if p.is_dir():
                    shutil.rmtree(p, ignore_errors=True)
                elif p.exists():
                    p.unlink(missing_ok=True)
                removed.append(str(p))
                log(f"  Removed obsolete local cache: {p}")
            except Exception as ex:
                log(f"  WARN removing {p}: {ex}")

    log(f"After cleanup  -> Disk: {disk_summary()} | GPU: {vram_summary()}")

    # Install / update pure-Python runtime deps WITHOUT touching PyTorch/CUDA!
    # NOTE: qwen-tts pins older transformers==4.57.3, so we install qwen-tts ONLY inside stage_1c when needed.
    log("Installing/updating pure-Python dependencies (keeping system PyTorch+CUDA untouched)...")
    pkgs = [
        "transformers",
        "diffusers",
        "accelerate",
        "kernels",
        "huggingface_hub",
        "safetensors",
        "sentencepiece",
        "protobuf",
        "pillow",
        "soundfile",
        "librosa",
        "scipy",
        "einops",
        "timm",
        "loguru",
        "omegaconf",
        "pyyaml",
        "trimesh",
        "matplotlib",
        "ffmpy",
        "argbind",
        "julius",
        "flatten-dict",
        "pyloudnorm",
        "randomname",
        "markdown2",
        "pystoi",
        "toml",
        "vector-quantize-pytorch",
        "num2words",
        "pypinyin",
        "mutagen",
        "peft",
        "pydantic",
        "httpx",
    ]
    run_cmd([sys.executable, "-m", "pip", "install", "-q", "-U", *pkgs], timeout=300, check=False)

    # Verify imports in a CLEAN child subprocess (never pollute parent sys.modules!)
    chk = run_cmd([
        sys.executable, "-c",
        "import sys, torch, transformers, diffusers; "
        "from diffusers import ZImagePipeline, MarigoldNormalsPipeline; "
        "print(f'CLEAN IMPORT OK: Python {sys.version.split()[0]} | PyTorch {torch.__version__} | transformers {transformers.__version__} | diffusers {diffusers.__version__}')"
    ], timeout=120, check=False)
    for ln in (chk.stdout or "").splitlines()[-5:]:
        log("  " + ln)
    return {
        "removed": removed,
        "disk_after": disk_summary(),
        "gpu_after": vram_summary(),
        "elapsed_sec": round(time.time() - t0, 1),
    }


# ---------------------------------------------------------------------------
# Stage 1C: Qwen3-TTS VoiceDesign 1.7B (Apache-2.0) — 48 ZH+EN Commander Lines
# ---------------------------------------------------------------------------
def stage_1c_voice(jobs: dict[str, Any], out_audio: Path, skip_existing: bool) -> dict[str, Any]:
    t0 = time.time()
    log("=== STAGE 1C: Qwen3-TTS-12Hz-1.7B-VoiceDesign (Apache-2.0) ===")
    cfg = jobs["stage_1c_voice"]
    expected = []
    for line in cfg["lines"]:
        for lc in ("zh", "en"):
            for take in range(int(cfg["takes_per_line"])):
                expected.append((line, lc, take, out_audio / "voices" / lc / f"{line['id']}_{take}.wav"))

    todo = [item for item in expected if not (skip_existing and item[3].exists() and item[3].stat().st_size > 8_000)]
    if not todo:
        log(f"  All {len(expected)} voice takes already exist — skipping model load.")
        return {"total_ready": len(expected), "expected": len(expected), "generated_now": 0, "elapsed_sec": 0.1}

    import numpy as np
    import soundfile as sf
    import torch
    from qwen_tts import Qwen3TTSModel

    load_kwargs = {"device_map": "cuda:0", "dtype": torch.bfloat16}
    try:
        tts = Qwen3TTSModel.from_pretrained("Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign", **load_kwargs)
    except TypeError:
        tts = Qwen3TTSModel.from_pretrained(
            "Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign", device_map="cuda:0", torch_dtype=torch.bfloat16
        )

    done = 0
    errors = []
    for line, lang_code, take, out_wav in todo:
        lang_name = "Chinese" if lang_code == "zh" else "English"
        instruct = cfg["instruct_zh"] if lang_code == "zh" else cfg["instruct_en"]
        try:
            torch.manual_seed(stable_seed(9000, f"{line['id']}_{lang_code}", take * 131))
            wavs, sr = tts.generate_voice_design(
                text=line[lang_code],
                language=lang_name,
                instruct=instruct,
            )
            wav = np.asarray(wavs[0], dtype=np.float32)
            peak = float(np.max(np.abs(wav))) + 1e-6
            if peak > 0.98:
                wav = wav * (0.95 / peak)
            out_wav.parent.mkdir(parents=True, exist_ok=True)
            sf.write(str(out_wav), wav, sr)
            done += 1
            log(f"  [VOX {done}/{len(todo)}] {lang_code}/{out_wav.name} ({len(wav)/sr:.2f}s @ {sr}Hz, peak={peak:.2f})")
        except Exception as ex:
            errors.append(f"{lang_code}/{out_wav.name}: {ex}")
            log(f"  [VOX ERROR] {lang_code}/{out_wav.name}: {ex}")

    del tts
    clear_gpu()
    total_ready = sum(1 for item in expected if item[3].exists() and item[3].stat().st_size > 8_000)
    return {
        "total_ready": total_ready,
        "expected": len(expected),
        "generated_now": done,
        "errors": errors,
        "elapsed_sec": round(time.time() - t0, 1),
    }


# ---------------------------------------------------------------------------
# Stage 1B: OpenSound/EzAudio s3_xl (MIT) — 48 Medieval Combat SFX & Ambience
# ---------------------------------------------------------------------------
def stage_1b_sfx(jobs: dict[str, Any], out_audio: Path, skip_existing: bool) -> dict[str, Any]:
    t0 = time.time()
    log("=== STAGE 1B: OpenSound/EzAudio s3_xl (MIT) ===")
    import numpy as np
    import soundfile as sf
    import torch

    expected = []
    for sj in jobs["stage_1b_sfx"]:
        for k in range(int(sj["count"])):
            expected.append((sj, k, out_audio / "sfx" / f"{sj['id']}_{k}.wav"))
    todo = [item for item in expected if not (skip_existing and item[2].exists() and item[2].stat().st_size > 8_000)]
    if not todo:
        log(f"  All {len(expected)} SFX files already exist — skipping model load.")
        return {"total_ready": len(expected), "generated_now": 0, "elapsed_sec": 0.1}

    ez_dir = Path("/content/EzAudio")
    if not ez_dir.exists():
        run_cmd(["git", "clone", "--depth", "1", "https://github.com/haidog-yaqub/EzAudio.git", str(ez_dir)], check=True)

    # Check if EzAudio needs any small extra package (like audiotools/descript-audio-codec)
    req_file = ez_dir / "requirements.txt"
    if req_file.exists():
        extra_pkgs = []
        skip_prefixes = ("torch", "torchaudio", "torchvision", "gradio", "xformers", "flash", "triton", "numpy")
        for ln in req_file.read_text(encoding="utf-8", errors="ignore").splitlines():
            s = ln.strip().split("#")[0].strip()
            if not s or s.startswith("-"):
                continue
            pkg_name = s.split("==")[0].split(">=")[0].split("<=")[0].split("<")[0].strip().lower()
            if pkg_name in ("transformers", "diffusers", "accelerate", "huggingface-hub", "huggingface_hub"):
                continue
            if any(pkg_name.startswith(p) for p in skip_prefixes):
                continue
            extra_pkgs.append(s)
        if extra_pkgs:
            run_cmd([sys.executable, "-m", "pip", "install", "-q", *extra_pkgs], timeout=240, check=False)

    # Embedded descript-audiotools inside EzAudio requires these lightweight pure-Python packages
    ez_audiotools_deps = [
        "ffmpy", "argbind", "julius", "flatten-dict", "pyloudnorm", "randomname",
        "markdown2", "pystoi", "protobuf", "einops", "importlib_resources",
        "ipython", "tabulate", "tqdm", "rich",
    ]
    run_cmd([sys.executable, "-m", "pip", "install", "-q", *ez_audiotools_deps], timeout=180, check=False)

    if str(ez_dir) not in sys.path:
        sys.path.insert(0, str(ez_dir))
    from api.ezaudio import EzAudio

    orig_cwd = os.getcwd()
    os.chdir(str(ez_dir))
    done = 0
    errors = []
    try:
        ezaudio = EzAudio(model_name="s3_xl", device="cuda")
        sig = inspect.signature(ezaudio.generate_audio)
        valid_params = set(sig.parameters.keys())
        log(f"  EzAudio.generate_audio signature params: {sorted(valid_params)}")

        for sj, k, out_wav in todo:
            seed = stable_seed(7000, sj["id"], k * 37)
            try:
                torch.manual_seed(seed)
                kwargs: dict[str, Any] = {}
                if "ddim_steps" in valid_params:
                    kwargs["ddim_steps"] = 50
                elif "steps" in valid_params:
                    kwargs["steps"] = 50
                if "guidance_scale" in valid_params:
                    kwargs["guidance_scale"] = 5.0
                if "seed" in valid_params:
                    kwargs["seed"] = seed
                elif "random_seed" in valid_params:
                    kwargs["random_seed"] = seed
                if "length" in valid_params and sj.get("trim_sec", 0) >= 8.0:
                    kwargs["length"] = 10

                ret = ezaudio.generate_audio(sj["prompt"], **kwargs)
                if isinstance(ret, tuple) and len(ret) >= 2:
                    sr, wav = ret[0], ret[1]
                else:
                    sr, wav = 24000, ret
                wav = np.asarray(wav, dtype=np.float32)
                if wav.ndim > 1 and wav.shape[0] < wav.shape[-1] and wav.shape[0] <= 2:
                    wav = wav.T
                peak = float(np.max(np.abs(wav))) + 1e-6
                if peak > 0.98:
                    wav = wav * (0.95 / peak)
                out_wav.parent.mkdir(parents=True, exist_ok=True)
                sf.write(str(out_wav), wav, int(sr))
                done += 1
                log(f"  [SFX {done}/{len(todo)}] {out_wav.name} ({len(wav)/sr:.2f}s @ {sr}Hz)")
            except Exception as ex:
                errors.append(f"{out_wav.name}: {ex}")
                log(f"  [SFX ERROR] {out_wav.name}: {ex}")
        del ezaudio
    finally:
        os.chdir(orig_cwd)
        clear_gpu()

    total_ready = sum(1 for item in expected if item[2].exists() and item[2].stat().st_size > 8_000)
    return {
        "total_ready": total_ready,
        "expected": len(expected),
        "generated_now": done,
        "errors": errors,
        "elapsed_sec": round(time.time() - t0, 1),
    }


# ---------------------------------------------------------------------------
# Stage 1A: ACE-Music/ACE-Step-1.5 (MIT) — 12 Orchestral Siege BGM Tracks
# ---------------------------------------------------------------------------
STAGE1A_WORKER_CODE = r'''#!/usr/bin/env python3
"""Official Python 3.11 + PyTorch 2.8.0+cu128 + transformers 4.57.3 worker for ACE-Step 1.5 (MIT)."""
import dataclasses
import inspect
import json
import os
import shutil
import subprocess
import sys
import time
import traceback
from pathlib import Path

os.environ["HF_HOME"] = "/content/hf_cache"
os.environ["HUGGINGFACE_HUB_CACHE"] = "/content/hf_cache/hub"


def alog(msg: str) -> None:
    print(f"[1A {time.strftime('%H:%M:%S')}] {msg}", flush=True)


def main() -> None:
    cfg = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    ace_dir = Path(cfg["ace_dir"])
    out_bgm = Path(cfg["out_bgm"])
    summary_path = Path(cfg["summary_path"])
    skip_existing = bool(cfg["skip_existing"])
    tasks = cfg["tasks"]

    import torch
    import transformers
    alog(f"Worker Python {sys.version.split()[0]} | PyTorch {torch.__version__} | transformers {transformers.__version__}")

    sys.path.insert(0, str(ace_dir))
    os.chdir(str(ace_dir))

    from acestep.handler import AceStepHandler
    from acestep.inference import GenerationConfig, GenerationParams, generate_music
    from acestep.llm_inference import LLMHandler

    dit_handler = AceStepHandler()
    init_sig = inspect.signature(dit_handler.initialize_service)
    dit_kwargs = {
        "project_root": str(ace_dir),
        "config_path": "acestep-v15-turbo",
        "device": "cuda",
        "use_flash_attention": False,
    }
    dit_kwargs = {k: v for k, v in dit_kwargs.items() if k in init_sig.parameters}
    dit_res = dit_handler.initialize_service(**dit_kwargs)
    alog(f"DiT init: {str(dit_res)[:250]}")

    llm_handler = LLMHandler()
    ckpt_dir = str(ace_dir / "checkpoints")
    llm_sig = inspect.signature(llm_handler.initialize)
    llm_ok = False
    for lm_name in ("acestep-5Hz-lm-1.7B", "acestep-5Hz-lm-0.6B"):
        try:
            llm_kwargs = {
                "checkpoint_dir": ckpt_dir,
                "lm_model_path": lm_name,
                "backend": "pt",
                "device": "cuda",
            }
            llm_kwargs = {k: v for k, v in llm_kwargs.items() if k in llm_sig.parameters}
            llm_res = llm_handler.initialize(**llm_kwargs)
            alog(f"LLM init ({lm_name}): {str(llm_res)[:200]}")
            if isinstance(llm_res, tuple) and len(llm_res) >= 2 and llm_res[1] is False:
                continue
            if "Error initializing" in str(llm_res):
                continue
            llm_ok = True
            break
        except Exception as ex:
            alog(f"LLM init notice ({lm_name}): {ex}")

    gp_fields = {f.name for f in dataclasses.fields(GenerationParams)} if dataclasses.is_dataclass(GenerationParams) else set(inspect.signature(GenerationParams).parameters)
    gc_fields = {f.name for f in dataclasses.fields(GenerationConfig)} if dataclasses.is_dataclass(GenerationConfig) else set(inspect.signature(GenerationConfig).parameters)

    tmp_out = Path("/content/ace_tmp_out")
    tmp_out.mkdir(parents=True, exist_ok=True)
    done = 0
    errors = []

    for bj, seed in tasks:
        out_wav = out_bgm / f"{bj['id']}_seed{seed}.wav"
        if skip_existing and out_wav.exists() and out_wav.stat().st_size > 100_000:
            continue
        try:
            alog(f"Generating {out_wav.name} ({bj['duration_sec']}s)...")
            raw_p = {
                "caption": bj["tags"],
                "lyrics": bj.get("lyrics", "[instrumental]"),
                "instrumental": True,
                "duration": float(bj["duration_sec"]),
                "seed": int(seed),
                "thinking": bool(llm_ok),
                "inference_steps": 8,
                "guidance_scale": 1.0,
            }
            if "128 bpm" in bj["tags"]:
                raw_p["bpm"] = 128
            elif "140 bpm" in bj["tags"]:
                raw_p["bpm"] = 140
            params = GenerationParams(**{k: v for k, v in raw_p.items() if k in gp_fields})
            raw_c = {
                "batch_size": 1,
                "audio_format": "wav",
                "use_random_seed": False,
                "seeds": [int(seed)],
            }
            config = GenerationConfig(**{k: v for k, v in raw_c.items() if k in gc_fields})
            sub_dir = tmp_out / f"{bj['id']}_{seed}"
            if sub_dir.exists():
                shutil.rmtree(sub_dir, ignore_errors=True)
            sub_dir.mkdir(parents=True, exist_ok=True)

            res = generate_music(
                dit_handler=dit_handler,
                llm_handler=llm_handler,
                params=params,
                config=config,
                save_dir=str(sub_dir),
            )
            if hasattr(res, "success") and not res.success and raw_p.get("thinking"):
                alog(f"Retry {out_wav.name} with thinking=False...")
                raw_p["thinking"] = False
                params2 = GenerationParams(**{k: v for k, v in raw_p.items() if k in gp_fields})
                res = generate_music(
                    dit_handler=dit_handler,
                    llm_handler=llm_handler,
                    params=params2,
                    config=config,
                    save_dir=str(sub_dir),
                )
            if hasattr(res, "success") and not res.success:
                raise RuntimeError(getattr(res, "error", "unknown generate_music error"))
            gen_path = None
            if hasattr(res, "audios") and res.audios:
                first = res.audios[0]
                if isinstance(first, dict) and first.get("path"):
                    gen_path = Path(first["path"])
                elif isinstance(first, (str, Path)):
                    gen_path = Path(first)
            if gen_path is None or not gen_path.exists():
                found = sorted(sub_dir.glob("*.*"), key=lambda x: x.stat().st_size, reverse=True)
                audio_found = [x for x in found if x.suffix.lower() in (".wav", ".flac", ".mp3", ".ogg")]
                if audio_found:
                    gen_path = audio_found[0]
            if gen_path is None or not gen_path.exists():
                raise RuntimeError(f"No audio output in {sub_dir}")
            out_wav.parent.mkdir(parents=True, exist_ok=True)
            if gen_path.suffix.lower() == ".wav":
                shutil.copy2(gen_path, out_wav)
            else:
                subprocess.run(["ffmpeg", "-y", "-i", str(gen_path), "-ar", "44100", "-ac", "2", "-c:a", "pcm_s16le", str(out_wav)], check=True)
            done += 1
            alog(f"OK [{done}/{len(tasks)}] {out_wav.name} ({out_wav.stat().st_size/1e6:.2f} MB)")
        except Exception as ex:
            errors.append(f"{out_wav.name}: {ex}")
            alog(f"ERROR {out_wav.name}: {ex}\n{traceback.format_exc()[-500:]}")

    summary_path.write_text(json.dumps({"generated_now": done, "errors": errors}, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
'''


def stage_1a_bgm(jobs: dict[str, Any], out_audio: Path, skip_existing: bool) -> dict[str, Any]:
    t0 = time.time()
    log("=== STAGE 1A: ACE-Music/ACE-Step-1.5 (MIT, Official Python 3.11 + transformers 4.57.3 venv) ===")

    expected = []
    for bj in jobs["stage_1a_bgm"]:
        for seed in bj["seeds"]:
            expected.append((bj, int(seed), out_audio / "bgm" / f"{bj['id']}_seed{seed}.wav"))
    todo = [(bj, seed) for bj, seed, p in expected if not (skip_existing and p.exists() and p.stat().st_size > 100_000)]
    if not todo:
        log(f"  All {len(expected)} BGM tracks already exist — skipping model load.")
        return {"total_ready": len(expected), "generated_now": 0, "elapsed_sec": 0.1}

    ace_dir = Path("/content/ACE-Step-1.5")
    if not ace_dir.exists():
        run_cmd(["git", "clone", "--depth", "1", "https://github.com/ACE-Music/ACE-Step-1.5.git", str(ace_dir)], check=True)
    else:
        # Restore pristine upstream ACE-Step-1.5 code before running in official Py3.11 + transformers 4.57.3 venv!
        run_cmd(["git", "checkout", "--", "."], cwd=str(ace_dir), check=False)

    venv_dir = Path("/content/venv_ace")
    venv_py = venv_dir / "bin" / "python"
    if not venv_py.exists():
        log("Creating official ACE-Step 1.5 Python 3.11 venv (/content/venv_ace) via uv...")
        run_cmd([sys.executable, "-m", "pip", "install", "-q", "uv"], timeout=120, check=True)
        run_cmd(["uv", "venv", "--python", "3.11", "--seed", str(venv_dir)], timeout=120, check=True)
        run_cmd([
            "uv", "pip", "install", "--python", str(venv_py),
            "torch==2.8.0", "torchvision==0.23.0", "torchaudio==2.8.0",
            "--index-url", "https://download.pytorch.org/whl/cu128",
        ], timeout=420, check=True)
        run_cmd([
            "uv", "pip", "install", "--python", str(venv_py),
            "transformers==4.57.3", "diffusers==0.35.2", "accelerate", "peft",
            "safetensors", "huggingface_hub", "sentencepiece", "protobuf",
            "soundfile", "librosa", "scipy", "einops", "loguru", "toml",
            "vector-quantize-pytorch", "num2words", "pypinyin", "mutagen",
            "pydantic", "httpx", "torchcodec", "lightning", "typer", "tqdm", "pyyaml",
        ], timeout=300, check=False)
        run_cmd(["uv", "pip", "install", "--python", str(venv_py), "--no-deps", "-e", str(ace_dir)], timeout=120, check=False)

    worker_py = Path("/content/run_stage1a_worker.py")
    worker_py.write_text(STAGE1A_WORKER_CODE, encoding="utf-8")
    summary_path = Path("/content/stage1a_summary.json")
    cfg_path = Path("/content/stage1a_cfg.json")
    cfg_path.write_text(json.dumps({
        "ace_dir": str(ace_dir),
        "out_bgm": str(out_audio / "bgm"),
        "summary_path": str(summary_path),
        "skip_existing": skip_existing,
        "tasks": todo,
    }, ensure_ascii=False), encoding="utf-8")

    log(f"Launching ACE-Step 1.5 official Py3.11 worker for {len(todo)} tracks...")
    proc = subprocess.Popen(
        [str(venv_py), "-u", str(worker_py), str(cfg_path)],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    assert proc.stdout is not None
    for line in proc.stdout:
        log("  " + line.rstrip("\n"))
    rc = proc.wait()

    res_meta = json.loads(summary_path.read_text(encoding="utf-8")) if summary_path.exists() else {}
    total_ready = sum(1 for _, _, p in expected if p.exists() and p.stat().st_size > 100_000)
    return {
        "rc": rc,
        "total_ready": total_ready,
        "expected": len(expected),
        "generated_now": res_meta.get("generated_now", 0),
        "errors": res_meta.get("errors", []),
        "elapsed_sec": round(time.time() - t0, 1),
    }


# ---------------------------------------------------------------------------
# Stage 2A + Stage 3: Tongyi-MAI/Z-Image-Turbo + Marigold v0-1 (100% Ungated Apache-2.0)
# ---------------------------------------------------------------------------
def stage_2a_and_3(
    jobs: dict[str, Any],
    out_concepts: Path,
    out_art: Path,
    out_qa: Path,
    skip_existing: bool,
) -> dict[str, Any]:
    t0 = time.time()
    log("=== STAGE 2A + STAGE 3: Tongyi-MAI/Z-Image-Turbo + Marigold v0-1 (Ungated Apache-2.0) ===")
    import torch
    from diffusers import MarigoldNormalsPipeline, ZImagePipeline
    from PIL import Image

    concept_tasks = []
    for mj in jobs["stage_2_mesh3d"]:
        for s_idx, seed_base in enumerate([1001, 1002]):
            concept_tasks.append((mj, s_idx, stable_seed(seed_base, mj["id"]), out_concepts / f"{mj['id']}_s{s_idx}.png"))

    steam_tasks = []
    for aj in jobs["stage_3_steam_art"]:
        for seed in aj["seeds"]:
            steam_tasks.append((aj, int(seed), out_art / "steam" / f"{aj['id']}_seed{seed}.png"))

    tex_tasks = []
    for tj in jobs["stage_3_textures"]:
        for s_idx, seed_base in enumerate([2001, 2002]):
            tex_tasks.append((tj, s_idx, stable_seed(seed_base, tj["id"]), out_art / "textures" / f"{tj['id']}_albedo_s{s_idx}.png"))

    need_img = any(
        not (skip_existing and p.exists() and p.stat().st_size > 10_000)
        for p in ([x[3] for x in concept_tasks] + [x[2] for x in steam_tasks] + [x[3] for x in tex_tasks])
    )

    img_gen = 0
    engine_name = "Tongyi-MAI/Z-Image-Turbo"
    if need_img:
        log("Loading Tongyi-MAI/Z-Image-Turbo (Apache-2.0, ungated, bf16 on 96GB Blackwell)...")
        pipe = ZImagePipeline.from_pretrained("Tongyi-MAI/Z-Image-Turbo", torch_dtype=torch.bfloat16).to("cuda")
        pipe.set_progress_bar_config(disable=True)

        def _gen_one(prompt: str, width: int, height: int, seed: int):
            # Ensure dims divisible by 16 for DiT VAE
            w = max(512, (int(width) // 16) * 16)
            h = max(512, (int(height) // 16) * 16)
            gen = torch.Generator("cuda").manual_seed(int(seed))
            return pipe(
                prompt=prompt,
                width=w,
                height=h,
                num_inference_steps=9,
                guidance_scale=0.0,
                generator=gen,
            ).images[0]

        for mj, s_idx, seed, out_png in concept_tasks:
            if skip_existing and out_png.exists() and out_png.stat().st_size > 10_000:
                continue
            im = _gen_one(mj["prompt"], 1024, 1024, seed)
            out_png.parent.mkdir(parents=True, exist_ok=True)
            im.save(out_png)
            img_gen += 1
            log(f"  [CONCEPT {img_gen}] {out_png.name}")

        for aj, seed, out_png in steam_tasks:
            if skip_existing and out_png.exists() and out_png.stat().st_size > 10_000:
                continue
            im = _gen_one(aj["prompt"], int(aj["width"]), int(aj["height"]), seed)
            out_png.parent.mkdir(parents=True, exist_ok=True)
            im.save(out_png)
            img_gen += 1
            log(f"  [STEAM {img_gen}] {out_png.name}")

        for tj, s_idx, seed, out_png in tex_tasks:
            if skip_existing and out_png.exists() and out_png.stat().st_size > 10_000:
                continue
            sz = int(tj["size"])
            im = _gen_one(tj["prompt"], sz, sz, seed)
            out_png.parent.mkdir(parents=True, exist_ok=True)
            im.save(out_png)
            img_gen += 1
            log(f"  [TEX {img_gen}] {out_png.name}")

        del pipe
        clear_gpu()
    else:
        log("  All Z-Image concepts, Steam key arts & faction textures already exist — skipping image model load.")

    # Generate crisp tangent-space Normal Maps via Apache-2.0 prs-eth/marigold-normals-v0-1
    normal_pairs = [
        (p, p.with_name(p.stem.replace("_albedo_", "_normal_") + ".png"))
        for tj, _, _, p in tex_tasks
        if tj.get("make_normal") and p.exists()
    ]
    todo_nrm = [pair for pair in normal_pairs if not (skip_existing and pair[1].exists() and pair[1].stat().st_size > 10_000)]
    nrm_gen = 0
    if todo_nrm:
        log("Loading prs-eth/marigold-normals-v0-1 (Apache-2.0)...")
        nrm_pipe = MarigoldNormalsPipeline.from_pretrained("prs-eth/marigold-normals-v0-1", torch_dtype=torch.float16).to("cuda")
        nrm_pipe.set_progress_bar_config(disable=True)
        for src_p, dst_p in todo_nrm:
            res = nrm_pipe(Image.open(src_p).convert("RGB"))
            vis = nrm_pipe.image_processor.visualize_normals(res.prediction)[0]
            vis.save(dst_p)
            nrm_gen += 1
            log(f"  [NRM {nrm_gen}/{len(todo_nrm)}] {dst_p.name}")
        del nrm_pipe
        clear_gpu()

    # Build QA contact sheets
    save_contact_sheet([x[3] for x in concept_tasks], out_qa / "stage2a_weapon_prop_concepts.jpg", cols=4, cell_w=384, cell_h=384)
    save_contact_sheet([x[2] for x in steam_tasks], out_qa / "stage3_steam_keyart_sheet.jpg", cols=4, cell_w=480, cell_h=300)
    tex_and_nrm = [x[3] for x in tex_tasks] + [pair[1] for pair in normal_pairs if pair[1].exists()]
    save_contact_sheet(tex_and_nrm, out_qa / "stage3_faction_textures_sheet.jpg", cols=4, cell_w=384, cell_h=384)

    return {
        "image_engine": engine_name,
        "concepts_ready": sum(1 for x in concept_tasks if x[3].exists()),
        "steam_ready": sum(1 for x in steam_tasks if x[2].exists()),
        "textures_ready": sum(1 for x in tex_tasks if x[3].exists()),
        "normals_ready": sum(1 for _, dst in normal_pairs if dst.exists()),
        "images_generated_now": img_gen,
        "normals_generated_now": nrm_gen,
        "elapsed_sec": round(time.time() - t0, 1),
    }


# ---------------------------------------------------------------------------
# Stage 2B: Isolated Python 3.11 3D PBR Worker (TRELLIS.2 -> Step1X-3D -> TripoSG)
# ---------------------------------------------------------------------------
STAGE2B_WORKER_CODE = r'''#!/usr/bin/env python3
"""Isolated Python 3.11 + PyTorch cu128 3D PBR Worker for Stage 2B.
Engine waterfall (100% Commercial-Safe MIT / Apache-2.0, zero HF token):
  1. microsoft/TRELLIS.2-4B (MIT, native full PBR BaseColor/Roughness/Metallic)
  2. stepfun-ai/Step1X-3D   (Apache-2.0, watertight geometry + baked PBR textures)
  3. VAST-AI/TripoSG        (MIT, geometry fallback)
"""
import gc
import json
import os
import subprocess
import sys
import time
import traceback
from pathlib import Path

os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
os.environ["PYTORCH_CUDA_ALLOC_CONF"] = "expandable_segments:True"
os.environ["TORCH_CUDA_ARCH_LIST"] = "12.0"
os.environ["HF_HOME"] = "/content/hf_cache"
os.environ["HUGGINGFACE_HUB_CACHE"] = "/content/hf_cache/hub"
os.environ["ATTN_BACKEND"] = "sdpa"
os.environ["SPARSE_ATTN_BACKEND"] = "sdpa"
os.environ["SPCONV_ALGO"] = "native"


def wlog(msg: str) -> None:
    print(f"[2B {time.strftime('%H:%M:%S')}] {msg}", flush=True)


def run_step(cmd, cwd=None, timeout=360) -> bool:
    shell = isinstance(cmd, str)
    wlog(f"$ {cmd if shell else ' '.join(cmd[:8])}")
    try:
        res = subprocess.run(cmd, cwd=cwd, shell=shell, timeout=timeout, text=True,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if res.returncode != 0:
            tail = "\n".join((res.stdout or "").splitlines()[-20:])
            wlog(f"  rc={res.returncode} tail:\n{tail}")
            return False
        return True
    except Exception as ex:
        wlog(f"  cmd exception: {ex}")
        return False


def render_mesh_preview(glb_path: Path, out_png: Path) -> None:
    """Headless 2-angle preview via pure matplotlib (zero OpenGL/EGL crashes)."""
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from mpl_toolkits.mplot3d.art3d import Poly3DCollection
    import numpy as np
    import trimesh

    scene_or_mesh = trimesh.load(str(glb_path))
    if isinstance(scene_or_mesh, trimesh.Scene):
        mesh = scene_or_mesh.dump(concatenate=True)
    else:
        mesh = scene_or_mesh

    verts = np.asarray(mesh.vertices, dtype=np.float32)
    faces = np.asarray(mesh.faces, dtype=np.int32)
    if len(verts) == 0 or len(faces) == 0:
        return

    center = (verts.min(axis=0) + verts.max(axis=0)) * 0.5
    scale = float(np.max(verts.max(axis=0) - verts.min(axis=0))) + 1e-6
    verts = (verts - center) / scale

    # Downsample faces for fast preview plotting
    if len(faces) > 3500:
        step = max(1, len(faces) // 3500)
        faces_sub = faces[::step]
    else:
        faces_sub = faces

    tris = verts[faces_sub]
    # Simple Lambert directional shading + optional average vertex color
    v0, v1, v2 = tris[:, 0], tris[:, 1], tris[:, 2]
    nrm = np.cross(v1 - v0, v2 - v0)
    norm_len = np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-8
    nrm = nrm / norm_len
    light = np.array([0.45, 0.75, 0.48], dtype=np.float32)
    light /= np.linalg.norm(light)
    shade = np.clip(0.30 + 0.70 * np.abs(nrm @ light), 0.2, 1.0)

    base_rgb = np.array([0.74, 0.72, 0.68], dtype=np.float32)
    try:
        vis = mesh.visual
        if hasattr(vis, "to_color"):
            vc = vis.to_color()
            if hasattr(vc, "vertex_colors") and vc.vertex_colors is not None and len(vc.vertex_colors) == len(verts):
                fc = vc.vertex_colors[faces_sub, :3].astype(np.float32) / 255.0
                face_rgb = fc.mean(axis=1) * shade[:, None]
            else:
                face_rgb = base_rgb[None, :] * shade[:, None]
        else:
            face_rgb = base_rgb[None, :] * shade[:, None]
    except Exception:
        face_rgb = base_rgb[None, :] * shade[:, None]
    face_rgb = np.clip(face_rgb, 0.0, 1.0)

    fig = plt.figure(figsize=(6.4, 3.2), dpi=110, facecolor="#181a1e")
    for idx, (elev, azim, title) in enumerate([(18, -55, "3/4 View"), (12, 35, "Side/Back")]):
        ax = fig.add_subplot(1, 2, idx + 1, projection="3d", facecolor="#181a1e")
        poly = Poly3DCollection(tris, facecolors=face_rgb, linewidths=0.0, edgecolor="none")
        ax.add_collection3d(poly)
        ax.set_xlim(-0.55, 0.55)
        ax.set_ylim(-0.55, 0.55)
        ax.set_zlim(-0.55, 0.55)
        ax.view_init(elev=elev, azim=azim)
        ax.set_axis_off()
        ax.set_title(f"{glb_path.stem} ({title})\nv={len(verts)} f={len(faces)}", color="#f0dc96", fontsize=8)
    plt.tight_layout(pad=0.2)
    out_png.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out_png, facecolor="#181a1e")
    plt.close(fig)


def setup_trellis1() -> bool:
    """100% UNGATED MIT microsoft/TRELLIS-image-large (uses ungated Apache-2.0 DINOv2 + full textured GLB!)."""
    t1_dir = Path("/content/TRELLIS")
    if not t1_dir.exists():
        if not run_step(["git", "clone", "--recurse-submodules", "--depth", "1", "https://github.com/microsoft/TRELLIS.git", str(t1_dir)], timeout=240):
            return False

    if str(t1_dir) not in sys.path:
        sys.path.insert(0, str(t1_dir))

    # IMPORTANT: do NOT call .resolve() on sys.executable — keep /content/venv_3d/bin!
    py_bin = str(Path(sys.executable).parent)
    cuda_home = next((c for c in ("/usr/local/cuda", "/usr/local/cuda-13.0", "/usr/local/cuda-12.8", "/usr/local/cuda-12.6") if Path(c).exists()), "/usr/local/cuda")

    # Ensure exact torch-2.8.0+cu128 compatible xformers (needed by TRELLIS sparse windowed_attn!)
    xf_ok = run_step([sys.executable, "-c", "import xformers.ops as xops; print('XFORMERS_OK')"], timeout=30)
    if not xf_ok:
        for xf_ver in ("xformers==0.0.32.post2", "xformers==0.0.32.post1", "xformers==0.0.32"):
            if run_step([sys.executable, "-m", "pip", "install", "-q", "--no-deps", "--force-reinstall", xf_ver, "--index-url", "https://download.pytorch.org/whl/cu128"], timeout=120):
                if run_step([sys.executable, "-c", "import xformers.ops as xops; print('XFORMERS_OK')"], timeout=30):
                    xf_ok = True
                    break
    if xf_ok:
        os.environ["ATTN_BACKEND"] = "xformers"
        os.environ["SPARSE_ATTN_BACKEND"] = "xformers"
        # Bypass xformers Hopper-only FA3 kernel (invalid argument on Blackwell sm_120) via native Blackwell SDPA + CUTLASS!
        import torch
        import torch.nn.functional as _F
        import xformers.ops as _xops
        _orig_mea = _xops.memory_efficient_attention
        def _blackwell_safe_mea(query, key, value, attn_bias=None, p=0.0, scale=None, **kwargs):
            if attn_bias is None:
                return _F.scaled_dot_product_attention(
                    query.transpose(1, 2), key.transpose(1, 2), value.transpose(1, 2),
                    dropout_p=p, scale=scale,
                ).transpose(1, 2).contiguous()
            try:
                return _orig_mea(query, key, value, attn_bias=attn_bias, p=p, scale=scale, op=_xops.fmha.cutlass.FwOp)
            except Exception:
                q_starts = list(attn_bias.q_seqinfo.seqstart_py)
                k_starts = list(attn_bias.k_seqinfo.seqstart_py) if hasattr(attn_bias, "k_seqinfo") else q_starts
                outs = []
                for _i in range(len(q_starts) - 1):
                    _qs, _qe = q_starts[_i], q_starts[_i + 1]
                    _ks, _ke = k_starts[_i], k_starts[_i + 1]
                    _oi = _F.scaled_dot_product_attention(
                        query[:, _qs:_qe].transpose(1, 2),
                        key[:, _ks:_ke].transpose(1, 2),
                        value[:, _ks:_ke].transpose(1, 2),
                        dropout_p=p, scale=scale,
                    ).transpose(1, 2)
                    outs.append(_oi)
                return torch.cat(outs, dim=1).contiguous()
        _xops.memory_efficient_attention = _blackwell_safe_mea
        wlog("Verified xformers.ops with Blackwell sm_120 SDPA/CUTLASS safe dispatch -> ATTN_BACKEND=xformers!")
    else:
        os.environ["ATTN_BACKEND"] = "sdpa"
        os.environ["SPARSE_ATTN_BACKEND"] = "sdpa"
        wlog("WARN: xformers unavailable, falling back to sdpa")

    # Install prebuilt binary spconv + open3d in Python 3.11 venv!
    if not run_step([sys.executable, "-c", "import spconv"], timeout=30):
        for sp_pkg in ("spconv-cu126", "spconv-cu124", "spconv-cu120"):
            if run_step([sys.executable, "-m", "pip", "install", "-q", sp_pkg], timeout=120):
                break

    if not run_step([sys.executable, "-c", "import open3d"], timeout=30):
        run_step([sys.executable, "-m", "pip", "install", "-q", "open3d"], timeout=180)

    run_step([
        sys.executable, "-m", "pip", "install", "-q",
        "easydict", "xatlas", "pyvista", "pymeshfix", "igraph", "plyfile",
        "rembg", "onnxruntime-gpu", "opencv-python-headless", "imageio", "imageio-ffmpeg",
        "scikit-image", "scipy", "trimesh", "timm", "einops", "ninja", "wheel", "setuptools",
        "git+https://github.com/EasternJournalist/utils3d.git@9a4eb15e4021b67b12c460c7057d642626897ec8",
    ], timeout=240)

    # Patch PyTorch 2.8+cu128 _check_cuda_version in venv_3d so Colab's CUDA 13.0 nvcc compiles sm_120 extensions cleanly!
    try:
        import torch.utils.cpp_extension as _ce
        _ce_path = Path(_ce.__file__)
        _ce_src = _ce_path.read_text(encoding="utf-8")
        _marker = "def _check_cuda_version(compiler_name: str, compiler_version: TorchVersion) -> None:"
        if _marker in _ce_src and "return  # patched_cu130" not in _ce_src:
            _ce_src = _ce_src.replace(_marker, _marker + "\n    return  # patched_cu130")
            _ce_path.write_text(_ce_src, encoding="utf-8")
            wlog(f"Patched _check_cuda_version in {_ce_path} for cu128/nvcc13.0 compatibility!")
    except Exception as _ex_ce:
        wlog(f"cpp_extension patch notice: {_ex_ce}")

    # Pin setuptools<75 for legacy setup.py CUDA extensions (nvdiffrast / mip-splatting / diffoctreerast)
    run_step([sys.executable, "-m", "pip", "install", "-q", "setuptools<75", "wheel"], timeout=90)

    # Compile nvdiffrast + mipgaussian + diffoctreerast DIRECTLY with sys.executable into /content/venv_3d!
    build_env = os.environ.copy()
    build_env["PATH"] = f"{py_bin}:{build_env.get('PATH', '')}"
    build_env["TORCH_CUDA_ARCH_LIST"] = "12.0"
    build_env["MAX_JOBS"] = "8"
    build_env["CUDA_HOME"] = cuda_home
    ext_specs = [
        ("nvdiffrast", "https://github.com/NVlabs/nvdiffrast.git", "/tmp/ext_nvdiffrast", ""),
        ("diff_gaussian_rasterization", "https://github.com/autonomousvision/mip-splatting.git", "/tmp/ext_mipsplat", "submodules/diff-gaussian-rasterization"),
        ("diffoctreerast", "https://github.com/JeffreyXiang/diffoctreerast.git", "/tmp/ext_diffoctreerast", ""),
    ]
    for mod_name, repo_url, dst_dir, sub_rel in ext_specs:
        if not run_step([sys.executable, "-c", f"import {mod_name}"], timeout=30):
            if not Path(dst_dir).exists():
                run_step(["git", "clone", "--recurse-submodules", "--depth", "1", repo_url, dst_dir], timeout=180)
            pkg_dir = str(Path(dst_dir) / sub_rel) if sub_rel else dst_dir
            wlog(f"Building {mod_name} into {py_bin} from {pkg_dir}...")
            res = subprocess.run(
                [sys.executable, "-m", "pip", "install", "-v", "--no-deps", "--no-build-isolation", pkg_dir],
                env=build_env,
                timeout=360,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
            )
            if res.returncode != 0:
                wlog(f"  {mod_name} build rc={res.returncode} tail:\n" + "\n".join((res.stdout or "").splitlines()[-25:]))
                if mod_name == "nvdiffrast" and (Path(dst_dir) / "nvdiffrast").exists():
                    sys.path.insert(0, dst_dir)
                    wlog(f"  Added pure-python nvdiffrast path {dst_dir} to sys.path")
            else:
                wlog(f"  {mod_name} compiled & installed OK into {py_bin}!")

    # Ensure kaolin: try wheel first, otherwise install pure-PyTorch inference shim for FlexiCubes!
    if not run_step([sys.executable, "-c", "import kaolin"], timeout=30):
        run_step([sys.executable, "-m", "pip", "install", "-q", "kaolin", "-f", "https://nvidia-kaolin.s3.us-east-2.amazonaws.com/torch-2.8.0_cu128.html"], timeout=120)
    if not run_step([sys.executable, "-c", "import kaolin"], timeout=30):
        wlog("Installing pure-PyTorch kaolin inference shim for TRELLIS FlexiCubes...")
        kdir = t1_dir / "kaolin"
        (kdir / "utils").mkdir(parents=True, exist_ok=True)
        (kdir / "ops" / "mesh").mkdir(parents=True, exist_ok=True)
        (kdir / "__init__.py").write_text("from . import utils, ops\n", encoding="utf-8")
        (kdir / "utils" / "__init__.py").write_text("from . import testing\n", encoding="utf-8")
        (kdir / "utils" / "testing.py").write_text(
            "def check_tensor(*args, **kwargs):\n    return True\n", encoding="utf-8"
        )
        (kdir / "ops" / "__init__.py").write_text("from . import mesh\n", encoding="utf-8")
        (kdir / "ops" / "mesh" / "__init__.py").write_text(
            "import torch\n"
            "def index_vertices_by_faces(vertices_features, faces):\n"
            "    if vertices_features.dim() == 3:\n"
            "        b, _, c = vertices_features.shape\n"
            "        idx = faces.reshape(-1)\n"
            "        return vertices_features[:, idx, :].reshape(b, faces.shape[0], faces.shape[1], c)\n"
            "    return vertices_features[faces]\n",
            encoding="utf-8",
        )

    # Verify import cleanly
    try:
        from trellis.pipelines import TrellisImageTo3DPipeline
        from trellis.utils import postprocessing_utils
        wlog(f"microsoft/TRELLIS-image-large (MIT, 100% ungated) import verified! ATTN={os.environ.get('ATTN_BACKEND')}")
        return True
    except Exception as ex:
        wlog(f"TRELLIS v1 setup unavailable: {ex}\n{traceback.format_exc()[-600:]}")
        return False


def setup_step1x3d() -> bool:
    s1_dir = Path("/content/Step1X-3D")
    if not s1_dir.exists():
        if not run_step(["git", "clone", "--depth", "1", "https://github.com/stepfun-ai/Step1X-3D.git", str(s1_dir)], timeout=180):
            return False
    sys.path.insert(0, str(s1_dir))
    try:
        from step1x3d_geometry.models.pipelines.pipeline import Step1X3DGeometryPipeline
        from step1x3d_texture.pipelines.step1x_3d_texture_synthesis_pipeline import Step1X3DTexturePipeline
        return True
    except Exception:
        pass
    req = s1_dir / "requirements.txt"
    if req.exists():
        # Filter out torch to keep cu128 torch intact
        pkgs = []
        for ln in req.read_text(encoding="utf-8", errors="ignore").splitlines():
            s = ln.strip().split("#")[0].strip()
            if s and not s.startswith("-") and not s.lower().startswith(("torch", "xformers")):
                pkgs.append(s)
        if pkgs:
            run_step([sys.executable, "-m", "pip", "install", "-q", *pkgs], timeout=300)
    # Build Step1X-3D custom rasterizer if present
    rast_dir = s1_dir / "step1x3d_texture" / "custom_rasterizer"
    if rast_dir.exists():
        run_step([sys.executable, "-m", "pip", "install", "-q", "--no-build-isolation", "."], cwd=str(rast_dir), timeout=240)
    try:
        from step1x3d_geometry.models.pipelines.pipeline import Step1X3DGeometryPipeline
        from step1x3d_texture.pipelines.step1x_3d_texture_synthesis_pipeline import Step1X3DTexturePipeline
        wlog("Step1X-3D import verified!")
        return True
    except Exception as ex:
        wlog(f"Step1X-3D setup unavailable: {ex}")
        return False


def main() -> None:
    cfg_path = Path(sys.argv[1])
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    jobs = cfg["jobs"]
    out_concepts = Path(cfg["out_concepts"])
    out_meshes = Path(cfg["out_meshes"])
    out_qa = Path(cfg["out_qa"])
    skip_existing = bool(cfg["skip_existing"])
    picks_path = Path(cfg["drive_root"]) / "00_manifest" / "concept_picks.json"
    picks = json.loads(picks_path.read_text(encoding="utf-8-sig")) if picks_path.exists() else {}

    import torch
    import trimesh
    from PIL import Image

    wlog(f"Worker Python {sys.version.split()[0]} | PyTorch {torch.__version__} | CUDA {torch.version.cuda}")

    todo = []
    for mj in jobs["stage_2_mesh3d"]:
        out_glb = out_meshes / f"{mj['id']}.glb"
        if skip_existing and out_glb.exists() and out_glb.stat().st_size > 20_000:
            continue
        pick_variant = picks.get(mj["id"], "s0")
        ref_png = out_concepts / f"{mj['id']}_{pick_variant}.png"
        if not ref_png.exists():
            ref_png = out_concepts / f"{mj['id']}_s0.png"
        if ref_png.exists():
            todo.append((mj, ref_png, out_glb))

    engine_used = "none"
    errors = []
    if todo:
        if setup_trellis1():
            engine_used = "TRELLIS-image-large (MIT)"
            from huggingface_hub import snapshot_download
            from trellis.pipelines import TrellisImageTo3DPipeline
            from trellis.utils import postprocessing_utils

            ckpt_local = "/content/trellis1_ckpt"
            wlog("Downloading microsoft/TRELLIS-image-large locally to avoid HF relative-path lookup bug...")
            snapshot_download("microsoft/TRELLIS-image-large", local_dir=ckpt_local)
            wlog("Loading microsoft/TRELLIS-image-large (MIT, 100% ungated) onto Blackwell GPU...")
            pipe = TrellisImageTo3DPipeline.from_pretrained(ckpt_local)
            pipe.cuda()
            for idx, (mj, ref_png, out_glb) in enumerate(todo, 1):
                try:
                    wlog(f"[{idx}/{len(todo)}] TRELLIS-image-large sculpting {mj['id']} from {ref_png.name}...")
                    im_in = Image.open(ref_png).convert("RGB")
                    outputs = pipe.run(
                        im_in,
                        seed=42 + idx,
                        sparse_structure_sampler_params={"steps": 16, "cfg_strength": 7.5},
                        slat_sampler_params={"steps": 16, "cfg_strength": 3.0},
                    )
                    glb = postprocessing_utils.to_glb(
                        outputs["gaussian"][0],
                        outputs["mesh"][0],
                        simplify=0.95,
                        texture_size=int(mj["tex_size"]),
                    )
                    glb.export(str(out_glb))
                    chk = trimesh.load(str(out_glb), force="mesh")
                    vc = len(chk.vertices) if hasattr(chk, "vertices") else 0
                    fc = len(chk.faces) if hasattr(chk, "faces") else 0
                    wlog(f"  OK {out_glb.name}: verts={vc}, faces={fc}, size={out_glb.stat().st_size/1024:.1f}KB")
                    if vc < 300:
                        errors.append(f"{mj['id']}: degenerate mesh (verts={vc})")
                        out_glb.unlink(missing_ok=True)
                except Exception as ex:
                    errors.append(f"{mj['id']}: {ex}")
                    wlog(f"  ERROR {mj['id']}: {ex}\n{traceback.format_exc()[-500:]}")
            del pipe
            gc.collect()
            torch.cuda.empty_cache()

        elif setup_step1x3d():
            engine_used = "Step1X-3D (Apache-2.0)"
            from step1x3d_geometry.models.pipelines.pipeline import Step1X3DGeometryPipeline
            from step1x3d_texture.pipelines.step1x_3d_texture_synthesis_pipeline import Step1X3DTexturePipeline

            wlog("Loading stepfun-ai/Step1X-3D Geometry + Texture pipelines...")
            geo_pipe = Step1X3DGeometryPipeline.from_pretrained(
                "stepfun-ai/Step1X-3D", subfolder="Step1X-3D-Geometry-1300m"
            ).to("cuda")
            tex_pipe = Step1X3DTexturePipeline.from_pretrained(
                "stepfun-ai/Step1X-3D", subfolder="Step1X-3D-Texture"
            ).to("cuda")
            for idx, (mj, ref_png, out_glb) in enumerate(todo, 1):
                try:
                    wlog(f"[{idx}/{len(todo)}] Step1X-3D sculpting {mj['id']}...")
                    raw_path = Path(f"/content/{mj['id']}_raw.glb")
                    g_out = geo_pipe(str(ref_png), guidance_scale=7.5, num_inference_steps=50)
                    g_out.mesh[0].export(str(raw_path))
                    untex = trimesh.load(str(raw_path))
                    tex_mesh = tex_pipe(str(ref_png), untex)
                    tex_mesh.export(str(out_glb))
                    chk = trimesh.load(str(out_glb), force="mesh")
                    wlog(f"  OK {out_glb.name}: verts={len(chk.vertices)}, size={out_glb.stat().st_size/1024:.1f}KB")
                except Exception as ex:
                    errors.append(f"{mj['id']}: {ex}")
                    wlog(f"  ERROR {mj['id']}: {ex}")
            del geo_pipe, tex_pipe
            gc.collect()
            torch.cuda.empty_cache()

        else:
            engine_used = "TripoSG (MIT fallback)"
            tsg_dir = Path("/content/TripoSG")
            if not tsg_dir.exists():
                run_step(["git", "clone", "--depth", "1", "https://github.com/VAST-AI-Research/TripoSG.git", str(tsg_dir)])
            run_step([sys.executable, "-m", "pip", "install", "-q", "-r", str(tsg_dir / "requirements.txt")])
            for idx, (mj, ref_png, out_glb) in enumerate(todo, 1):
                wlog(f"[{idx}/{len(todo)}] TripoSG sculpting {mj['id']}...")
                run_step([
                    sys.executable, str(tsg_dir / "scripts" / "inference_triposg.py"),
                    "--image-input", str(ref_png), "--output-path", str(out_glb),
                ], cwd=str(tsg_dir), timeout=240)

    # Render QA previews for all finished GLBs
    preview_dir = Path("/content/mesh_previews")
    preview_dir.mkdir(parents=True, exist_ok=True)
    previews = []
    ready_files = []
    for mj in jobs["stage_2_mesh3d"]:
        glb = out_meshes / f"{mj['id']}.glb"
        if glb.exists() and glb.stat().st_size > 10_000:
            ready_files.append(glb.name)
            pv = preview_dir / f"{mj['id']}.png"
            try:
                render_mesh_preview(glb, pv)
                if pv.exists():
                    previews.append(pv)
            except Exception as ex:
                wlog(f"  preview skip {mj['id']}: {ex}")

    if previews:
        from PIL import Image
        cols = 3
        cell_w, cell_h = 640, 320
        rows = (len(previews) + cols - 1) // cols
        sheet = Image.new("RGB", (cols * cell_w, rows * cell_h), (24, 26, 30))
        for idx, p in enumerate(previews):
            im = Image.open(p).convert("RGB")
            im.thumbnail((cell_w, cell_h))
            r, c = divmod(idx, cols)
            sheet.paste(im, (c * cell_w, r * cell_h))
        sheet_out = out_qa / "stage2b_meshes_sheet.jpg"
        sheet.save(sheet_out, quality=92)
        wlog(f"Saved 3D QA sheet: {sheet_out.name} ({len(previews)} meshes)")

    out_summary = Path(cfg["summary_path"])
    out_summary.write_text(json.dumps({
        "engine": engine_used,
        "ready_files": ready_files,
        "expected": len(jobs["stage_2_mesh3d"]),
        "errors": errors,
    }, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
'''


def stage_2b_mesh3d(
    jobs: dict[str, Any],
    drive_root: Path,
    out_concepts: Path,
    out_meshes: Path,
    out_qa: Path,
    skip_existing: bool,
) -> dict[str, Any]:
    t0 = time.time()
    log("=== STAGE 2B: 3D PBR Asset Generation (Isolated Python 3.11 + PyTorch cu128) ===")

    # Check if all 12 meshes already exist
    existing = [mj["id"] for mj in jobs["stage_2_mesh3d"] if (out_meshes / f"{mj['id']}.glb").exists() and (out_meshes / f"{mj['id']}.glb").stat().st_size > 20_000]
    if skip_existing and len(existing) == len(jobs["stage_2_mesh3d"]):
        log(f"  All {len(existing)} 3D GLBs already exist — skipping venv build.")
        return {"engine": "cached", "ready_files": [f"{x}.glb" for x in existing], "elapsed_sec": 0.1}

    # Use isolated Python 3.11 venv (/content/venv_3d + torch 2.8.0+cu128) where spconv/xformers/open3d have native cp311 wheels!
    venv_dir = Path("/content/venv_3d")
    venv_py = venv_dir / "bin" / "python"
    if not venv_py.exists():
        log("Creating isolated Python 3.11 venv (/content/venv_3d) with PyTorch cu128 for Blackwell sm_120...")
        run_cmd([sys.executable, "-m", "pip", "install", "-q", "uv"], timeout=120, check=True)
        run_cmd(["uv", "venv", "--python", "3.11", "--seed", str(venv_dir)], timeout=180, check=True)
        run_cmd([
            "uv", "pip", "install", "--python", str(venv_py),
            "torch==2.8.0", "torchvision==0.23.0",
            "--index-url", "https://download.pytorch.org/whl/cu128",
        ], timeout=420, check=True)

    log("Ensuring base 3D packages in /content/venv_3d via uv...")
    run_cmd([
        "uv", "pip", "install", "--python", str(venv_py),
        "ninja", "wheel", "setuptools", "packaging", "cython",
        "pillow", "imageio", "imageio-ffmpeg", "tqdm", "easydict",
        "opencv-python-headless", "scipy", "scikit-image", "trimesh",
        "rembg", "onnxruntime-gpu", "transformers", "diffusers", "accelerate",
        "huggingface_hub", "safetensors", "timm", "einops", "plyfile",
        "xatlas", "zstandard", "kornia", "matplotlib", "pyyaml", "omegaconf",
        "open3d", "pyvista", "pymeshfix", "igraph", "spconv-cu126",
    ], timeout=360, check=False)
    worker_py_exe = venv_py

    worker_py = Path("/content/run_stage2b_worker.py")
    worker_py.write_text(STAGE2B_WORKER_CODE, encoding="utf-8")
    summary_path = Path("/content/stage2b_summary.json")
    cfg_path = Path("/content/stage2b_cfg.json")
    cfg_path.write_text(json.dumps({
        "jobs": jobs,
        "drive_root": str(drive_root),
        "out_concepts": str(out_concepts),
        "out_meshes": str(out_meshes),
        "out_qa": str(out_qa),
        "skip_existing": skip_existing,
        "summary_path": str(summary_path),
    }, ensure_ascii=False), encoding="utf-8")

    log(f"Launching 3D worker via {worker_py_exe} (streaming live logs)...")
    proc = subprocess.Popen(
        [str(worker_py_exe), "-u", str(worker_py), str(cfg_path)],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    assert proc.stdout is not None
    for line in proc.stdout:
        log("  " + line.rstrip("\n"))
    rc = proc.wait()
    log(f"Stage 2B worker exited with rc={rc}")

    result: dict[str, Any] = {"rc": rc, "elapsed_sec": round(time.time() - t0, 1)}
    if summary_path.exists():
        result.update(json.loads(summary_path.read_text(encoding="utf-8")))
    return result


# ---------------------------------------------------------------------------
# Main Orchestrator
# ---------------------------------------------------------------------------
def main() -> None:
    global LOG_FILE, REPORT_FILE, REPORT

    parser = argparse.ArgumentParser(description="Iron Bastion 3D — Colab G4 Zero-Token Asset Factory")
    parser.add_argument("--drive-root", default=DEFAULT_DRIVE_ROOT)
    parser.add_argument("--stages", default="cleanup,1c,1b,1a,2a3,2b",
                        help="Comma-separated stages: cleanup,1c,1b,1a,2a3,2b")
    parser.add_argument("--force", action="store_true", help="Regenerate even if output file exists")
    parser.add_argument("--worker-stage", default="", help="Internal: run single isolated stage in child process")
    parser.add_argument("--worker-result", default="", help="Internal: JSON path for child stage result")
    args = parser.parse_args()

    # Keep all HF / Torch caches strictly on Colab local NVMe
    if os.path.isdir("/content"):
        os.chdir("/content")
    os.environ["HF_HOME"] = "/content/hf_cache"
    os.environ["HUGGINGFACE_HUB_CACHE"] = "/content/hf_cache/hub"
    os.environ["TORCH_HOME"] = "/content/hf_cache/torch"
    os.environ["TORCH_CUDA_ARCH_LIST"] = "12.0"
    os.environ["TOKENIZERS_PARALLELISM"] = "false"
    os.environ["PYTORCH_CUDA_ALLOC_CONF"] = "expandable_segments:True"

    drive_root = Path(args.drive_root)
    manifest_path = drive_root / "00_manifest" / "iron_bastion_g4_jobs.json"
    out_audio = drive_root / "01_audio_out"
    out_concepts = drive_root / "02_concepts_out"
    out_meshes = drive_root / "03_meshes_out"
    out_art = drive_root / "04_steam_art_out"
    out_qa = drive_root / "99_qa_sheets"

    for d in [
        out_audio / "bgm",
        out_audio / "sfx",
        out_audio / "voices" / "zh",
        out_audio / "voices" / "en",
        out_concepts,
        out_meshes,
        out_art / "steam",
        out_art / "textures",
        out_qa,
    ]:
        d.mkdir(parents=True, exist_ok=True)

    LOG_FILE = out_qa / "live_progress.log"
    REPORT_FILE = out_qa / "run_report.json"

    assert manifest_path.exists(), f"Missing manifest at {manifest_path}!"
    jobs = json.loads(manifest_path.read_text(encoding="utf-8"))
    skip_existing = not args.force

    dispatch = {
        "cleanup": lambda: stage_cleanup(),
        "1c": lambda: stage_1c_voice(jobs, out_audio, skip_existing),
        "1b": lambda: stage_1b_sfx(jobs, out_audio, skip_existing),
        "1a": lambda: stage_1a_bgm(jobs, out_audio, skip_existing),
        "2a3": lambda: stage_2a_and_3(jobs, out_concepts, out_art, out_qa, skip_existing),
        "2b": lambda: stage_2b_mesh3d(jobs, drive_root, out_concepts, out_meshes, out_qa, skip_existing),
    }

    # Internal child worker mode: executes one stage with 100% clean sys.modules & GPU memory!
    if args.worker_stage:
        st = args.worker_stage.strip().lower()
        res_out = Path(args.worker_result)
        try:
            res = dispatch[st]()
            res_out.write_text(json.dumps({"ok": True, **res}, ensure_ascii=False, indent=2), encoding="utf-8")
        except Exception as ex:
            tb = traceback.format_exc()
            log(f"!!! STAGE {st} FAILED: {ex}\n{tb[-1200:]}")
            res_out.write_text(json.dumps({"ok": False, "error": str(ex), "traceback": tb[-1500:]}, ensure_ascii=False, indent=2), encoding="utf-8")
            sys.exit(1)
        return

    # Trim log if > 300 KB
    if LOG_FILE.exists() and LOG_FILE.stat().st_size > 300_000:
        LOG_FILE.write_text("", encoding="utf-8")

    stages = [s.strip().lower() for s in args.stages.split(",") if s.strip()]
    REPORT = {
        "project": "Iron Bastion 3D",
        "started_at": time.strftime("%Y-%m-%d %H:%M:%S"),
        "stages_requested": stages,
        "status": "running",
        "stages": {},
    }
    save_report()

    log("=" * 72)
    log("IRON BASTION 3D — COLAB G4 ZERO-TOKEN ASSET FACTORY STARTING (ISOLATED SUBPROCESS MODE)")
    log(f"Manifest: {manifest_path}")

    for st in stages:
        if st not in dispatch:
            log(f"WARN: unknown stage '{st}', skipping.")
            continue
        REPORT["current_stage"] = st
        save_report()
        res_file = Path(f"/content/stage_res_{st}.json")
        res_file.unlink(missing_ok=True)
        cmd = [
            sys.executable, "-u", str(Path(__file__).resolve()),
            "--drive-root", str(drive_root),
            "--worker-stage", st,
            "--worker-result", str(res_file),
        ]
        if args.force:
            cmd.append("--force")
        proc = subprocess.run(cmd, cwd="/content")
        if res_file.exists():
            st_res = json.loads(res_file.read_text(encoding="utf-8"))
        else:
            st_res = {"ok": proc.returncode == 0, "rc": proc.returncode}
        REPORT["stages"][st] = st_res
        log(f"--- STAGE {st} FINISHED (ok={st_res.get('ok')}): {json.dumps(st_res, ensure_ascii=False)[:300]} ---")
        save_report()

    REPORT["current_stage"] = "completed"
    REPORT["status"] = "completed"
    REPORT["finished_at"] = time.strftime("%Y-%m-%d %H:%M:%S")
    save_report()
    log("=" * 72)
    log("ALL REQUESTED STAGES FINISHED! G4 RUNTIME INTENTIONALLY LEFT ACTIVE (NO UNASSIGN).")
    log(f"Report saved to: {REPORT_FILE}")


if __name__ == "__main__":
    main()
