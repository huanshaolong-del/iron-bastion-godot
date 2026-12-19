"""
Iron Bastion 3D — G4 Round-2B: Sculpt 4 visually-picked medieval props via TRELLIS-image-large (MIT)
+ Marigold Normals v0-1 & IID Appearance v1-1 PBR + re-enter official colab-gpu-keepalive-ops gentle keepalive!
"""
import gc
import io
import json
import os
import random
import shutil
import struct
import subprocess
import sys
import time
import urllib.request
import zipfile
from datetime import datetime
from pathlib import Path

os.chdir("/content")

DRIVE_ROOT = Path("/content/drive/MyDrive/H3_Batch/IronBastion_G4")
OUT_LOCAL = Path("/content/r2_out")
OUT_DRIVE = DRIVE_ROOT / "05_visual_remaster_out"
SHARE_DIR = Path("/content/r2_share")
SHARE_DIR.mkdir(parents=True, exist_ok=True)


def log(msg: str) -> None:
    print(f"[{datetime.now().strftime('%H:%M:%S')}] {msg}", flush=True)


def extract_glb_first_image(glb_path: Path, out_img: Path) -> bool:
    from PIL import Image
    data = glb_path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        return False
    json_len, json_type = struct.unpack_from("<II", data, 12)
    if json_type != 0x4E4F534A:
        return False
    gltf = json.loads(data[20 : 20 + json_len].decode("utf-8"))
    bin_off = 20 + json_len
    bin_len, bin_type = struct.unpack_from("<II", data, bin_off)
    if bin_type != 0x004E4942:
        return False
    bin_blob = data[bin_off + 8 : bin_off + 8 + bin_len]
    images = gltf.get("images", [])
    bvs = gltf.get("bufferViews", [])
    if not images:
        return False
    bv = bvs[images[0]["bufferView"]]
    raw = bin_blob[int(bv.get("byteOffset", 0)) : int(bv.get("byteOffset", 0)) + int(bv["byteLength"])]
    out_img.parent.mkdir(parents=True, exist_ok=True)
    Image.open(io.BytesIO(raw)).convert("RGB").save(out_img, quality=95)
    return True


def run_trellis_4props() -> None:
    log("=== STAGE R2B-1: TRELLIS-image-large (MIT) 4 Visually-Picked Medieval Props ===")
    venv_py = Path("/content/venv_3d/bin/python")
    worker_code = r'''
import os, sys, gc, time
from pathlib import Path
from PIL import Image
import torch
import torch.nn.functional as _F

os.environ["HF_HOME"] = "/content/hf_cache"
os.environ["HUGGINGFACE_HUB_CACHE"] = "/content/hf_cache/hub"
os.environ["ATTN_BACKEND"] = "xformers"
os.environ["SPARSE_ATTN_BACKEND"] = "xformers"
os.environ["SPCONV_ALGO"] = "native"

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
            _qi = query[:, _qs:_qe].transpose(1, 2)
            _ki = key[:, _ks:_ke].transpose(1, 2)
            _vi = value[:, _ks:_ke].transpose(1, 2)
            _oi = _F.scaled_dot_product_attention(_qi, _ki, _vi, dropout_p=p, scale=scale).transpose(1, 2)
            outs.append(_oi)
        return torch.cat(outs, dim=1).contiguous()

_xops.memory_efficient_attention = _blackwell_safe_mea

sys.path.insert(0, "/content/TRELLIS")
from trellis.pipelines import TrellisImageTo3DPipeline
from trellis.utils import postprocessing_utils

local_ckpt = "/content/trellis_ckpt"
if not Path(local_ckpt).exists():
    from huggingface_hub import snapshot_download
    snapshot_download("microsoft/TRELLIS-image-large", local_dir=local_ckpt)

pipe = TrellisImageTo3DPipeline.from_pretrained(local_ckpt)
pipe.cuda()

src_dir = Path("/content/r2_out/concepts")
dst_dir = Path("/content/r2_out/meshes_r2")
dst_dir.mkdir(parents=True, exist_ok=True)

# Visually curated best seeds from r2_all_visuals_qa.jpg!
props = [
    ("prop_medkit_chest",  "prop_medkit_chest_s1.png",  2201),
    ("prop_stone_brazier", "prop_stone_brazier_s0.png", 2202),
    ("prop_weapon_rack",   "prop_weapon_rack_s0.png",   2203),
    ("prop_supply_cart",   "prop_supply_cart_s0.png",   2204),
]

for pid, cname, seed in props:
    out_glb = dst_dir / f"{pid}.glb"
    if out_glb.exists() and out_glb.stat().st_size > 80_000:
        print(f"SKIP {pid}.glb", flush=True)
        continue
    t0 = time.time()
    im = Image.open(src_dir / cname).convert("RGB")
    outputs = pipe.run(
        im,
        seed=seed,
        sparse_structure_sampler_params={"steps": 12, "cfg_strength": 7.5},
        slat_sampler_params={"steps": 12, "cfg_strength": 3.0},
    )
    glb = postprocessing_utils.to_glb(
        outputs["gaussian"][0],
        outputs["mesh"][0],
        simplify=0.92,
        texture_size=1024,
    )
    glb.export(str(out_glb))
    print(f"SCULPTED {pid}.glb ({out_glb.stat().st_size//1024} KB) in {time.time()-t0:.1f}s", flush=True)
    del outputs, glb
    gc.collect()
    torch.cuda.empty_cache()
'''
    wpath = Path("/content/_r2b_trellis_worker.py")
    wpath.write_text(worker_code, encoding="utf-8")
    p = subprocess.run([str(venv_py), "-u", str(wpath)], check=False)
    log(f"TRELLIS R2B worker exited rc={p.returncode}")


def run_marigold_on_r2_meshes() -> None:
    import numpy as np
    import torch
    from PIL import Image
    from diffusers import MarigoldNormalsPipeline, MarigoldIntrinsicsPipeline

    log("=== STAGE R2B-2: Marigold Normals & IID Appearance PBR on 4 New Meshes ===")
    tex_in = OUT_LOCAL / "extracted_uv"
    tex_in.mkdir(parents=True, exist_ok=True)
    targets = []
    for pid in ("prop_medkit_chest", "prop_stone_brazier", "prop_weapon_rack", "prop_supply_cart"):
        gp = OUT_LOCAL / "meshes_r2" / f"{pid}.glb"
        if gp.exists():
            ep = tex_in / f"{pid}_albedo.png"
            if extract_glb_first_image(gp, ep):
                targets.append((f"prop_pbr/{pid}", ep))
    if not targets:
        log("WARN: No R2 meshes found for Marigold pass!")
        return

    npipe = MarigoldNormalsPipeline.from_pretrained("prs-eth/marigold-normals-v0-1", torch_dtype=torch.float16).to("cuda")
    for dst_stem, sp in targets:
        im = Image.open(sp).convert("RGB")
        res = npipe(im, num_inference_steps=4, ensemble_size=3)
        npipe.image_processor.visualize_normals(res.prediction)[0].save(OUT_LOCAL / f"{dst_stem}_normal.png")
        log(f"  NORMAL OK {dst_stem}_normal.png")
    del npipe
    gc.collect()
    torch.cuda.empty_cache()

    ipipe = MarigoldIntrinsicsPipeline.from_pretrained("prs-eth/marigold-iid-appearance-v1-1", torch_dtype=torch.float16).to("cuda")
    for dst_stem, sp in targets:
        im = Image.open(sp).convert("RGB")
        res = ipipe(im, num_inference_steps=4, ensemble_size=2)
        vis = ipipe.image_processor.visualize_intrinsics(res.prediction, ipipe.target_properties)[0]
        r_im, m_im = vis.get("roughness"), vis.get("metallicity")
        if r_im is not None and m_im is not None:
            r_arr = np.array(r_im.convert("L"), dtype=np.uint8)
            m_arr = np.array(m_im.convert("L"), dtype=np.uint8)
            a_gray = np.array(im.resize(r_im.size).convert("L"), dtype=np.float32) / 255.0
            ao_arr = np.clip((0.55 + 0.45 * a_gray) * 255.0, 90, 255).astype(np.uint8)
            Image.fromarray(np.stack([ao_arr, r_arr, m_arr], axis=-1), mode="RGB").save(OUT_LOCAL / f"{dst_stem}_orm.png")
            log(f"  ORM OK {dst_stem}_orm.png")
    del ipipe
    gc.collect()
    torch.cuda.empty_cache()


def bundle_meshes() -> None:
    zpath = SHARE_DIR / "iron_bastion_g4_r2_meshes.zip"
    with zipfile.ZipFile(zpath, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=5) as zf:
        for sub in ("meshes_r2", "prop_pbr"):
            sd = OUT_LOCAL / sub
            if sd.exists():
                for p in sorted(sd.rglob("*")):
                    if p.is_file() and (sub == "meshes_r2" or any(k in p.name for k in ("medkit", "brazier", "weapon_rack", "supply_cart"))):
                        zf.write(p, p.relative_to(OUT_LOCAL).as_posix())
    log(f"R2B_MESH_ZIP_READY {zpath} ({zpath.stat().st_size / 1024 / 1024:.2f} MB)")
    if DRIVE_ROOT.exists():
        OUT_DRIVE.mkdir(parents=True, exist_ok=True)
        for sub in ("meshes_r2", "prop_pbr"):
            sd = OUT_LOCAL / sub
            if sd.exists():
                for p in sd.rglob("*"):
                    if p.is_file():
                        dst = OUT_DRIVE / p.relative_to(OUT_LOCAL)
                        dst.parent.mkdir(parents=True, exist_ok=True)
                        shutil.copy2(p, dst)
        log(f"Synced 4 new meshes + PBR -> {OUT_DRIVE}")


def gentle_keepalive_loop() -> None:
    import torch
    MAX_IDLE_HOURS = 6.0
    last_real_work = time.time()
    log(f"💓 已开启标准温和热机保活 (colab-gpu-keepalive-ops) | 空闲每 3.5~5.5 分钟轻触 <0.03s/16MB 心跳 | 上限 {MAX_IDLE_HOURS}h")
    while True:
        busy = False
        try:
            with urllib.request.urlopen("http://127.0.0.1:8188/queue", timeout=2) as r:
                q = json.loads(r.read().decode())
                if len(q.get("queue_running", [])) > 0 or len(q.get("queue_pending", [])) > 0:
                    busy = True
        except Exception:
            pass
        if busy:
            last_real_work = time.time()
            log("🚀 检测到 ComfyUI 8188 活跃，保活自动让路...")
        else:
            idle_h = (time.time() - last_real_work) / 3600.0
            if idle_h >= MAX_IDLE_HOURS:
                log(f"⏰ 已连续空闲 {idle_h:.1f} 小时，达到安全上限，停止保活（不主动断机）。")
                break
            a = torch.randn(1024, 1024, device="cuda", dtype=torch.float16)
            _ = (a @ a.T).sum().item()
            del a
            torch.cuda.empty_cache()
            free_gb = torch.cuda.mem_get_info()[0] / (1024 ** 3)
            log(f"💓 温和心跳 OK | G4 显存可用 {free_gb:.1f} GB | 已空闲 {idle_h * 60:.0f} min")
        wait_s = int(random.uniform(210, 330))
        while wait_s > 0:
            time.sleep(min(45, wait_s))
            wait_s -= min(45, wait_s)


if __name__ == "__main__":
    run_trellis_4props()
    run_marigold_on_r2_meshes()
    bundle_meshes()
    gentle_keepalive_loop()
