"""Generate and AST-validate the zero-HF-token Colab Pro+ G4 Asset Factory Notebook
for Iron Bastion 3D (`Colab_G4_IronBastion_AssetFactory.ipynb`).

All 6 models are 100% UNGATED (zero HF token) and 100% commercial-safe (MIT / Apache-2.0):
  - Stage 1A (BGM):    ACE-Music/Ace-Step1.5 (MIT)
  - Stage 1B (SFX):    OpenSound/EzAudio s3_xl (MIT)
  - Stage 1C (Voices): Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign (Apache-2.0)
  - Stage 2A (2D Ref): black-forest-labs/FLUX.1-schnell (Apache-2.0)
  - Stage 2B (3D PBR): microsoft/TRELLIS.2-4B (MIT) + VAST-AI/TripoSG fallback (MIT)
  - Stage 3  (Art/Nrm):FLUX.1-schnell (Apache-2.0) + prs-eth/marigold-normals-v0-1 (Apache-2.0)
"""
from __future__ import annotations

import ast
import json
import shutil
from pathlib import Path

HERE = Path(__file__).resolve().parent
LOCAL_NB = HERE / "Colab_G4_IronBastion_AssetFactory.ipynb"
DRIVE_ROOT = Path(r"G:\我的云端硬盘\H3_Batch")


def _md(lines: list[str]) -> dict:
    return {
        "cell_type": "markdown",
        "metadata": {},
        "source": [ln + "\n" for ln in lines[:-1]] + ([lines[-1]] if lines else []),
    }


def _code(src: str) -> dict:
    # Preserve leading indentation when replacing Colab shell magics (!...) for Python AST validation!
    py_lines = [
        (ln[: len(ln) - len(ln.lstrip())] + "pass") if ln.lstrip().startswith(("!", "%")) else ln
        for ln in src.splitlines()
    ]
    ast.parse("\n".join(py_lines))
    lines = src.splitlines()
    return {
        "cell_type": "code",
        "execution_count": None,
        "metadata": {},
        "outputs": [],
        "source": [ln + "\n" for ln in lines[:-1]] + ([lines[-1]] if lines else []),
    }


def build_notebook() -> dict:
    cells = [
        _md([
            "# 《铁壁孤城 3D》Colab Pro+ G4（RTX PRO 6000 Blackwell 96GB）零 Token 开源游戏资产工厂",
            "",
            "- **免 HuggingFace Token**：全部 6 个模型均为公开免登录直拉，无需填任何密钥。",
            "- **100% Steam / itch 商业发行合规**：全套均为 **MIT / Apache-2.0** 协议，彻底规避非商用模型。",
            "- **零污染云盘**：全部 ~55 GB 模型仅缓存到 Colab 本地高速盘 `/content/hf_cache`，Google Drive `H3_Batch/IronBastion_G4/` 仅回传轻量成品与质检联系表。",
            "- **不自动关机**：全部阶段跑完后保持热机，由你自行决定何时释放算力。",
        ]),
        _code('''#@title 1. 挂载 Google Drive · 检查 G4 Blackwell GPU · 配置零 Token 本地高速缓存
import gc, json, os, shutil, subprocess, sys, time
from pathlib import Path

from google.colab import drive
drive.mount("/content/drive", force_remount=False)

# Model weights stay on Colab local NVMe (NEVER fill Google Drive!)
os.environ["HF_HOME"] = "/content/hf_cache"
os.environ["HUGGINGFACE_HUB_CACHE"] = "/content/hf_cache/hub"
os.environ["TORCH_HOME"] = "/content/hf_cache/torch"
os.environ["TORCH_CUDA_ARCH_LIST"] = "12.0"  # RTX PRO 6000 Blackwell (sm_120)
os.environ["TOKENIZERS_PARALLELISM"] = "false"

DRIVE_ROOT = Path("/content/drive/MyDrive/H3_Batch/IronBastion_G4")
MANIFEST_PATH = DRIVE_ROOT / "00_manifest" / "iron_bastion_g4_jobs.json"
OUT_AUDIO = DRIVE_ROOT / "01_audio_out"
OUT_CONCEPTS = DRIVE_ROOT / "02_concepts_out"
OUT_MESHES = DRIVE_ROOT / "03_meshes_out"
OUT_ART = DRIVE_ROOT / "04_steam_art_out"
OUT_QA = DRIVE_ROOT / "99_qa_sheets"

for d in [OUT_AUDIO / "bgm", OUT_AUDIO / "sfx", OUT_AUDIO / "voices" / "zh", OUT_AUDIO / "voices" / "en",
          OUT_CONCEPTS, OUT_MESHES, OUT_ART / "steam", OUT_ART / "textures", OUT_QA]:
    d.mkdir(parents=True, exist_ok=True)

assert MANIFEST_PATH.exists(), f"Missing manifest at {MANIFEST_PATH}! Sync Google Drive first."
JOBS = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))

import torch
print("PyTorch:", torch.__version__, "CUDA:", torch.version.cuda, "Available:", torch.cuda.is_available())
if torch.cuda.is_available():
    props = torch.cuda.get_device_properties(0)
    print(f"GPU: {props.name} | VRAM: {props.total_memory / 1e9:.1f} GB | CC: sm_{props.major}{props.minor}")
print("Manifest loaded:", JOBS["project"], JOBS["version"], "| zero_hf_token =", JOBS["zero_hf_token"])
'''),
        _code('''#@title 2. 总控开关（支持断点续跑，默认全开 Stage 1–3）
RUN_STAGE_1A_BGM = True            # ACE-Step 1.5 (MIT) -> 4首交响配乐 × 3 Seed (~2分钟)
RUN_STAGE_1B_SFX = True            # EzAudio s3_xl (MIT) -> 18类战斗拟音+战场底噪 (~6分钟)
RUN_STAGE_1C_VOICE = True          # Qwen3-TTS VoiceDesign (Apache-2.0) -> 48条中英双语将军号令 (~3分钟)
RUN_STAGE_2A_CONCEPTS = True       # FLUX.1-schnell (Apache-2.0) -> 12件武器/道具纯灰棚拍原画×2 Seed (~4分钟)
RUN_STAGE_2B_MESH3D = True         # TRELLIS.2-4B (MIT, 自动TripoSG兜底) -> 12件PBR 3D模型 (~16分钟)
RUN_STAGE_3_STEAM_AND_TEX = True   # FLUX.1-schnell + Marigold v0-1 (Apache-2.0) -> Steam头图 + 盾旗法线 (~8分钟)
SKIP_EXISTING = True               # 已生成的文件自动跳过，中断重跑零浪费

REPORT = {"started_at": time.strftime("%Y-%m-%d %H:%M:%S"), "stages": {}}

def clear_gpu():
    gc.collect()
    if torch.cuda.is_available():
        torch.cuda.empty_cache()
        torch.cuda.ipc_collect()

def save_contact_sheet(image_paths, out_path, cols=4, cell_w=384, cell_h=384):
    from PIL import Image, ImageDraw
    valid = [Path(p) for p in image_paths if Path(p).exists()]
    if not valid:
        return
    rows = (len(valid) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell_w, rows * cell_h), (24, 26, 30))
    draw = ImageDraw.Draw(sheet)
    for idx, p in enumerate(valid):
        im = Image.open(p).convert("RGB")
        im.thumbnail((cell_w - 8, cell_h - 26))
        r, c = divmod(idx, cols)
        x0 = c * cell_w + (cell_w - im.width) // 2
        y0 = r * cell_h + 4 + (cell_h - 26 - im.height) // 2
        sheet.paste(im, (x0, y0))
        draw.text((c * cell_w + 8, (r + 1) * cell_h - 20), p.stem[:36], fill=(240, 220, 150))
    sheet.save(out_path, quality=92)
    print("Saved QA sheet:", out_path)
'''),
        _code('''#@title 3. Stage 1A — ACE-Step 1.5 (MIT · 零 Token) 生成 4 首电影级交响守城配乐
if RUN_STAGE_1A_BGM:
    t0 = time.time()
    ace_dir = Path("/content/ACE-Step-1.5")
    if not ace_dir.exists():
        !git clone --depth 1 https://github.com/ACE-Music/ACE-Step-1.5.git /content/ACE-Step-1.5
    !pip -q install soundfile librosa huggingface_hub
    # Install ACE-Step 1.5 package in editable mode (keeps Colab cu128 PyTorch untouched!)
    !pip -q install --no-deps -e /content/ACE-Step-1.5 || true
    !pip -q install loguru einops transformers accelerate diffusers peft torchaudio scipy

    import soundfile as sf
    sys.path.insert(0, str(ace_dir))
    done_bgm = []
    # Support official ACE-Step 1.5 CLI/API cleanly across minor upstream refactors
    cli_py = next((p for p in [ace_dir / "acestep" / "cli.py", ace_dir / "infer.py"] if p.exists()), None)
    try:
        from acestep.handler import AceStepHandler
        handler = AceStepHandler()
        handler.initialize_service(project_root=str(ace_dir), config_path="acestep-v15-turbo", device="cuda")
        use_handler = True
    except Exception as ex:
        print("AceStepHandler fallback notice:", ex)
        use_handler = False

    for bj in JOBS["stage_1a_bgm"]:
        for seed in bj["seeds"]:
            out_wav = OUT_AUDIO / "bgm" / f"{bj['id']}_seed{seed}.wav"
            if SKIP_EXISTING and out_wav.exists() and out_wav.stat().st_size > 100_000:
                done_bgm.append(str(out_wav.name))
                continue
            print(f"[BGM] Generating {out_wav.name} ({bj['duration_sec']}s)...")
            if use_handler:
                res = handler.generate_music(
                    captions=bj["tags"],
                    lyrics=bj["lyrics"],
                    duration=float(bj["duration_sec"]),
                    seed=int(seed),
                    inference_steps=28,
                    guidance_scale=7.5,
                    save_dir=str(OUT_AUDIO / "bgm"),
                )
                gen_path = None
                if isinstance(res, dict) and res.get("audio_path"):
                    gen_path = Path(res["audio_path"])
                elif isinstance(res, (list, tuple)) and res:
                    gen_path = Path(res[0])
                if gen_path and gen_path.exists() and gen_path != out_wav:
                    shutil.copy2(gen_path, out_wav)
            else:
                cmd = [
                    sys.executable, "-m", "acestep.acestep_v15_pipeline",
                    "--prompt", bj["tags"], "--lyrics", bj["lyrics"],
                    "--duration", str(bj["duration_sec"]), "--seed", str(seed),
                    "--output", str(out_wav),
                ]
                subprocess.run(cmd, cwd=str(ace_dir), check=False)
            if out_wav.exists():
                done_bgm.append(out_wav.name)

    if use_handler:
        del handler
    clear_gpu()
    REPORT["stages"]["1a_bgm"] = {"files": done_bgm, "elapsed_sec": round(time.time() - t0, 1)}
    print("Stage 1A complete:", REPORT["stages"]["1a_bgm"])
'''),
        _code('''#@title 4. Stage 1B — OpenSound/EzAudio s3_xl (MIT · 零 Token) 生成 54 条战斗拟音 & 环境音
if RUN_STAGE_1B_SFX:
    t0 = time.time()
    ez_dir = Path("/content/EzAudio")
    if not ez_dir.exists():
        !git clone --depth 1 https://github.com/haidog-yaqub/EzAudio.git /content/EzAudio
    !pip -q install soundfile librosa timm einops transformers diffusers accelerate huggingface_hub safetensors

    import numpy as np, soundfile as sf
    sys.path.insert(0, str(ez_dir))
    from api.ezaudio import EzAudio

    ezaudio = EzAudio(model_name="s3_xl", device="cuda")
    done_sfx = []
    for sj in JOBS["stage_1b_sfx"]:
        sid = sj["id"]
        for k in range(int(sj["count"])):
            out_wav = OUT_AUDIO / "sfx" / f"{sid}_{k}.wav"
            if SKIP_EXISTING and out_wav.exists() and out_wav.stat().st_size > 8_000:
                done_sfx.append(out_wav.name)
                continue
            seed = 7000 + hash(sid) % 1000 + k * 37
            torch.manual_seed(seed)
            sr, wav = ezaudio.generate_audio(sj["prompt"], ddim_steps=50, guidance_scale=5.0)
            wav = np.asarray(wav, dtype=np.float32)
            peak = float(np.max(np.abs(wav))) + 1e-6
            if peak > 0.98:
                wav = wav * (0.95 / peak)
            sf.write(str(out_wav), wav, sr)
            done_sfx.append(out_wav.name)
            print(f"  [SFX] {out_wav.name} ({len(wav)/sr:.2f}s @ {sr}Hz)")

    del ezaudio
    clear_gpu()
    REPORT["stages"]["1b_sfx"] = {"count": len(done_sfx), "elapsed_sec": round(time.time() - t0, 1)}
    print("Stage 1B complete:", REPORT["stages"]["1b_sfx"])
'''),
        _code('''#@title 5. Stage 1C — Qwen3-TTS VoiceDesign 1.7B (Apache-2.0 · 零 Token) 生成 48 条中英双语将军号令
if RUN_STAGE_1C_VOICE:
    t0 = time.time()
    !pip -q install -U qwen-tts soundfile

    import soundfile as sf
    from qwen_tts import Qwen3TTSModel

    tts = Qwen3TTSModel.from_pretrained(
        "Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign",
        device_map="cuda:0",
        dtype=torch.bfloat16,
    )
    cfg = JOBS["stage_1c_voice"]
    done_vox = []
    for line in cfg["lines"]:
        for lang_code, lang_name, instruct in [
            ("zh", "Chinese", cfg["instruct_zh"]),
            ("en", "English", cfg["instruct_en"]),
        ]:
            for take in range(int(cfg["takes_per_line"])):
                out_wav = OUT_AUDIO / "voices" / lang_code / f"{line['id']}_{take}.wav"
                if SKIP_EXISTING and out_wav.exists() and out_wav.stat().st_size > 8_000:
                    done_vox.append(f"{lang_code}/{out_wav.name}")
                    continue
                torch.manual_seed(9000 + take * 131 + abs(hash(line["id"] + lang_code)) % 500)
                wavs, sr = tts.generate_voice_design(
                    text=line[lang_code],
                    language=lang_name,
                    instruct=instruct,
                )
                sf.write(str(out_wav), wavs[0], sr)
                done_vox.append(f"{lang_code}/{out_wav.name}")
                print(f"  [VOX] {lang_code}/{out_wav.name}: {line[lang_code]}")

    del tts
    clear_gpu()
    REPORT["stages"]["1c_voice"] = {"count": len(done_vox), "elapsed_sec": round(time.time() - t0, 1)}
    print("Stage 1C complete:", REPORT["stages"]["1c_voice"])
'''),
        _code('''#@title 6. Stage 2A — FLUX.1-schnell (Apache-2.0 · 零 Token) 批出 12 件武器/道具纯灰棚拍母图
if RUN_STAGE_2A_CONCEPTS:
    t0 = time.time()
    !pip -q install -U diffusers transformers accelerate sentencepiece protobuf pillow

    from diffusers import FluxPipeline

    pipe = FluxPipeline.from_pretrained("black-forest-labs/FLUX.1-schnell", torch_dtype=torch.bfloat16).to("cuda")
    concept_imgs = []
    for mj in JOBS["stage_2_mesh3d"]:
        for s_idx, seed in enumerate([1001, 1002]):
            out_png = OUT_CONCEPTS / f"{mj['id']}_s{s_idx}.png"
            if SKIP_EXISTING and out_png.exists():
                concept_imgs.append(out_png)
                continue
            gen = torch.Generator("cuda").manual_seed(seed + abs(hash(mj["id"])) % 500)
            img = pipe(
                mj["prompt"],
                width=1024,
                height=1024,
                num_inference_steps=4,
                guidance_scale=0.0,
                generator=gen,
            ).images[0]
            img.save(out_png)
            concept_imgs.append(out_png)
            print(f"  [CONCEPT] {out_png.name}")

    save_contact_sheet(concept_imgs, OUT_QA / "stage2a_weapon_prop_concepts.jpg", cols=4)
    del pipe
    clear_gpu()
    REPORT["stages"]["2a_concepts"] = {"count": len(concept_imgs), "elapsed_sec": round(time.time() - t0, 1)}
    print("Stage 2A complete:", REPORT["stages"]["2a_concepts"])
'''),
        _code('''#@title 7. Stage 2B — microsoft/TRELLIS.2-4B (MIT · 零 Token · Blackwell sm_120 兜底) 生成 12 件带 PBR 3D 模型
if RUN_STAGE_2B_MESH3D:
    t0 = time.time()
    t2_dir = Path("/content/TRELLIS.2")
    if not t2_dir.exists():
        !git clone --recursive --depth 1 https://github.com/microsoft/TRELLIS.2.git /content/TRELLIS.2
    !pip -q install ninja trimesh rembg onnxruntime-gpu scikit-image scipy imageio imageio-ffmpeg pillow
    # Try building TRELLIS.2 extensions for sm_120; if environment lacks wheel, gracefully fallback to VAST-AI/TripoSG (MIT)!
    trellis_ok = False
    try:
        !pip -q install spconv-cu120 || true
        !cd /content/TRELLIS.2 && pip -q install --no-build-isolation -e . || true
        sys.path.insert(0, str(t2_dir))
        from trellis2.pipelines import Trellis2ImageTo3DPipeline
        import o_voxel
        t2_pipe = Trellis2ImageTo3DPipeline.from_pretrained("microsoft/TRELLIS.2-4B")
        t2_pipe.cuda()
        trellis_ok = True
        print("TRELLIS.2-4B loaded successfully on Blackwell!")
    except Exception as ex:
        print("TRELLIS.2 Blackwell extension build failed -> auto-switching to MIT VAST-AI/TripoSG fallback:", ex)
        trellis_ok = False

    import trimesh
    from PIL import Image
    from rembg import remove

    if not trellis_ok:
        tsg_dir = Path("/content/TripoSG")
        if not tsg_dir.exists():
            !git clone --depth 1 https://github.com/VAST-AI-Research/TripoSG.git /content/TripoSG
        !pip -q install -r /content/TripoSG/requirements.txt || true
        sys.path.insert(0, str(tsg_dir))

    done_meshes = []
    for mj in JOBS["stage_2_mesh3d"]:
        out_glb = OUT_MESHES / f"{mj['id']}.glb"
        if SKIP_EXISTING and out_glb.exists() and out_glb.stat().st_size > 20_000:
            done_meshes.append(out_glb.name)
            continue
        # Pick s0 concept by default (user/agent can replace _s0 with _s1 and re-run this cell only!)
        ref_png = OUT_CONCEPTS / f"{mj['id']}_s0.png"
        if not ref_png.exists():
            continue
        im_clean = remove(Image.open(ref_png).convert("RGBA"))
        print(f"  [3D] Sculpting {mj['id']} from {ref_png.name}...")
        if trellis_ok:
            mesh = t2_pipe.run(im_clean)[0]
            try:
                glb = o_voxel.postprocess.to_glb(
                    vertices=mesh.vertices,
                    faces=mesh.faces,
                    attr_volume=mesh.attrs,
                    coords=mesh.coords,
                    attr_layout=mesh.layout,
                    voxel_size=mesh.voxel_size,
                    aabb=[[-0.5, -0.5, -0.5], [0.5, 0.5, 0.5]],
                    decimation_target=max(8000, int(mj["target_tris"]) * 3),
                    texture_size=int(mj["tex_size"]),
                )
                glb.export(str(out_glb))
            except Exception as ex_mc:
                # Blackwell sm_120 cumesh fallback: export clean raw geometry mesh directly via trimesh!
                print(f"    sm_120 cumesh fallback for {mj['id']}: {ex_mc}")
                tm = trimesh.Trimesh(
                    vertices=mesh.vertices.detach().cpu().numpy(),
                    faces=mesh.faces.detach().cpu().numpy(),
                )
                tm.export(str(out_glb))
            # Verify non-empty mesh (catch sm_120 empty-geometry bug!)
            check_tm = trimesh.load(str(out_glb), force="mesh")
            v_cnt = len(check_tm.vertices) if hasattr(check_tm, "vertices") else 0
            print(f"    verified {out_glb.name}: verts={v_cnt}, size={out_glb.stat().st_size/1024:.1f} KB")
            if v_cnt >= 300:
                done_meshes.append(out_glb.name)
        else:
            cmd = [sys.executable, "/content/TripoSG/scripts/inference_triposg.py",
                   "--image-input", str(ref_png), "--output-path", str(out_glb)]
            subprocess.run(cmd, cwd="/content/TripoSG", check=False)
            if out_glb.exists():
                done_meshes.append(out_glb.name)

    if trellis_ok:
        del t2_pipe
    clear_gpu()
    REPORT["stages"]["2b_mesh3d"] = {"engine": "TRELLIS.2-4B" if trellis_ok else "TripoSG", "files": done_meshes, "elapsed_sec": round(time.time() - t0, 1)}
    print("Stage 2B complete:", REPORT["stages"]["2b_mesh3d"])
'''),
        _code('''#@title 8. Stage 3 — FLUX.1-schnell + Marigold v0-1 (Apache-2.0 · 零 Token) 生成 Steam 7 套头图母板 & 阵营纹章法线
if RUN_STAGE_3_STEAM_AND_TEX:
    t0 = time.time()
    from diffusers import FluxPipeline, MarigoldNormalsPipeline
    from PIL import Image

    pipe = FluxPipeline.from_pretrained("black-forest-labs/FLUX.1-schnell", torch_dtype=torch.bfloat16).to("cuda")
    steam_imgs = []
    for aj in JOBS["stage_3_steam_art"]:
        for seed in aj["seeds"]:
            out_png = OUT_ART / "steam" / f"{aj['id']}_seed{seed}.png"
            if SKIP_EXISTING and out_png.exists():
                steam_imgs.append(out_png)
                continue
            gen = torch.Generator("cuda").manual_seed(int(seed))
            im = pipe(aj["prompt"], width=int(aj["width"]), height=int(aj["height"]),
                      num_inference_steps=4, guidance_scale=0.0, generator=gen).images[0]
            im.save(out_png)
            steam_imgs.append(out_png)
            print(f"  [STEAM] {out_png.name}")

    tex_imgs = []
    normal_targets = []
    for tj in JOBS["stage_3_textures"]:
        for s_idx, seed in enumerate([2001, 2002]):
            out_png = OUT_ART / "textures" / f"{tj['id']}_albedo_s{s_idx}.png"
            if SKIP_EXISTING and out_png.exists():
                tex_imgs.append(out_png)
                if tj.get("make_normal"):
                    normal_targets.append(out_png)
                continue
            gen = torch.Generator("cuda").manual_seed(seed + abs(hash(tj["id"])) % 500)
            sz = int(tj["size"])
            im = pipe(tj["prompt"], width=sz, height=sz, num_inference_steps=4, guidance_scale=0.0, generator=gen).images[0]
            im.save(out_png)
            tex_imgs.append(out_png)
            if tj.get("make_normal"):
                normal_targets.append(out_png)
            print(f"  [TEX] {out_png.name}")

    del pipe
    clear_gpu()

    # Derive crisp tangent-space Normal Maps via Apache-2.0 prs-eth/marigold-normals-v0-1
    if normal_targets:
        nrm_pipe = MarigoldNormalsPipeline.from_pretrained("prs-eth/marigold-normals-v0-1", torch_dtype=torch.float16).to("cuda")
        for tp in normal_targets:
            out_nrm = tp.with_name(tp.stem.replace("_albedo_", "_normal_") + ".png")
            if SKIP_EXISTING and out_nrm.exists():
                continue
            res = nrm_pipe(Image.open(tp).convert("RGB"))
            vis = nrm_pipe.image_processor.visualize_normals(res.prediction)[0]
            vis.save(out_nrm)
            print(f"  [NRM] {out_nrm.name}")
        del nrm_pipe
        clear_gpu()

    save_contact_sheet(steam_imgs, OUT_QA / "stage3_steam_keyart_sheet.jpg", cols=4, cell_w=480, cell_h=300)
    save_contact_sheet(tex_imgs, OUT_QA / "stage3_faction_textures_sheet.jpg", cols=4, cell_w=384, cell_h=384)
    REPORT["stages"]["3_steam_tex"] = {"steam": len(steam_imgs), "textures": len(tex_imgs), "elapsed_sec": round(time.time() - t0, 1)}
    print("Stage 3 complete:", REPORT["stages"]["3_steam_tex"])
'''),
        _code('''#@title 9. 汇总报告（不自动关机，方便你自行决定释放时机）
REPORT["finished_at"] = time.strftime("%Y-%m-%d %H:%M:%S")
rep_path = OUT_QA / "run_report.json"
rep_path.write_text(json.dumps(REPORT, ensure_ascii=False, indent=2), encoding="utf-8")
print("=== ALL ENABLED STAGES FINISHED ===")
print(json.dumps(REPORT, ensure_ascii=False, indent=2))
print(f"Outputs synced to Google Drive: {DRIVE_ROOT}")
print("NOTE: Runtime left active intentionally — disconnect manually when ready!")
'''),
    ]
    return {
        "nbformat": 4,
        "nbformat_minor": 5,
        "metadata": {
            "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
            "language_info": {"name": "python", "version": "3.11.0"},
            "accelerator": "GPU",
            "colab": {"provenance": [], "gpuType": "RTXPRO6000"},
        },
        "cells": cells,
    }


def main() -> None:
    nb = build_notebook()
    LOCAL_NB.write_text(json.dumps(nb, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Built & AST-verified Notebook: {LOCAL_NB} ({len(nb['cells'])} cells)")

    # Mirror clean deliverable Notebook + job manifest to authorized Colab Drive handoff folder!
    if DRIVE_ROOT.exists():
        drive_sub = DRIVE_ROOT / "IronBastion_G4" / "00_manifest"
        drive_sub.mkdir(parents=True, exist_ok=True)
        shutil.copy2(HERE / "iron_bastion_g4_jobs.json", drive_sub / "iron_bastion_g4_jobs.json")
        shutil.copy2(LOCAL_NB, DRIVE_ROOT / LOCAL_NB.name)
        print(f"Synced clean Notebook & manifest to: {DRIVE_ROOT}")


if __name__ == "__main__":
    main()
