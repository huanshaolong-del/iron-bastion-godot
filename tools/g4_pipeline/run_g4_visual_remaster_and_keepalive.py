"""
Iron Bastion 3D — Colab G4 Round-2 Visual Remaster + Gentle Keep-Alive Daemon
100% Zero-HF-Token & Commercial-Safe (MIT / Apache-2.0):
  1. Marigold Normals v0-1 + IID Appearance v1-1 on all 7 Round-1 approved TRELLIS props
  2. Z-Image-Turbo + Marigold PBR for:
     - Botanical Alpine Spruce foliage (552 valley trees!)
     - Seamless medieval herringbone wool cloak (64-80 soldiers!)
     - Seamless battle-scarred hammered Nordic steel & chainmail (64-80 soldiers!)
     - 4 new solid medieval courtyard/battlefield props (Medkit Chest, Stone Brazier, Weapon Rack, Supply Cart)
     - 2 wide 16:9 promotional paintings (Wall Breach Clash & Inner Keep Last Stand)
  3. TRELLIS-image-large (/content/venv_3d) sculpting of the 4 new 3D props + Marigold PBR on their baked UVs
  4. Bundle ZIP -> Drive + read-only cloudflared quick-tunnel -> Gentle Queue-Aware Keep-Alive (colab-gpu-keepalive-ops)
"""
import gc
import json
import os
import random
import re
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
R1_MESHES = DRIVE_ROOT / "03_meshes_out"
OUT_LOCAL = Path("/content/r2_out")
OUT_DRIVE = DRIVE_ROOT / "05_visual_remaster_out"
SHARE_DIR = Path("/content/r2_share")

for d in (OUT_LOCAL, SHARE_DIR):
    d.mkdir(parents=True, exist_ok=True)


def log(msg: str) -> None:
    ts = datetime.now().strftime("%H:%M:%S")
    print(f"[{ts}] {msg}", flush=True)


def extract_glb_first_image(glb_path: Path, out_img: Path) -> bool:
    """Extract first embedded texture (PNG/JPEG) from a binary GLB without external deps."""
    data = glb_path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        return False
    json_len, json_type = struct.unpack_from("<II", data, 12)
    if json_type != 0x4E4F534A:
        return False
    gltf = json.loads(data[20 : 20 + json_len].decode("utf-8"))
    bin_off = 20 + json_len
    if bin_off + 8 > len(data):
        return False
    bin_len, bin_type = struct.unpack_from("<II", data, bin_off)
    if bin_type != 0x004E4942:
        return False
    bin_blob = data[bin_off + 8 : bin_off + 8 + bin_len]
    images = gltf.get("images", [])
    bvs = gltf.get("bufferViews", [])
    if not images:
        return False
    bv_idx = images[0].get("bufferView")
    if bv_idx is None:
        return False
    bv = bvs[bv_idx]
    off = int(bv.get("byteOffset", 0))
    ln = int(bv.get("byteLength", 0))
    raw = bin_blob[off : off + ln]
    from PIL import Image
    import io
    im = Image.open(io.BytesIO(raw)).convert("RGB")
    out_img.parent.mkdir(parents=True, exist_ok=True)
    im.save(out_img, quality=95)
    return True


def run_zimage_stage() -> None:
    import torch
    from diffusers import ZImagePipeline

    log("=== STAGE R2-1: Z-Image-Turbo (Apache-2.0) Foliage, Soldier PBR, 4 Prop Concepts & 2 Promo Arts ===")
    pipe = ZImagePipeline.from_pretrained("Tongyi-MAI/Z-Image-Turbo", torch_dtype=torch.bfloat16)
    pipe.to("cuda")

    jobs = [
        # Botanical spruce foliage (pure black bg for razor-sharp alpha cutout)
        ("foliage/spruce_bough_s0.png", 1024, 1024, 1101,
         "Single realistic northern alpine spruce conifer branch cluster with lush dark emerald pine needles and natural brown woody twigs spreading in a fan shape, isolated centered on pure solid jet-black background, flat orthographic botanical specimen studio photo, crisp needle silhouette, zero shadow, zero text, no snow"),
        ("foliage/spruce_bough_s1.png", 1024, 1024, 1102,
         "Botanical studio specimen of a dense northern European spruce fir pine bough with rich forest-green needles and branching brown twigs radiating upward, centered cleanly with margin on pure solid black background, razor sharp detail, flat even lighting, no text, no watermark"),
        ("foliage/spruce_bough_s2.png", 1024, 1024, 1103,
         "Isolated dark green alpine pine spruce twig cluster with layered feathery needle sprays and rustic brown bark stem, completely surrounded by solid pitch-black background, flat top-down botanical texture atlas photo, crisp edges, zero text"),

        # Soldier tileable PBR textures (neutral albedo so Godot team tinting works cleanly!)
        ("soldier_pbr/cloak_wool_albedo_s0.png", 1024, 1024, 1201,
         "Seamless tileable overhead flat PBR albedo texture scan of heavy medieval coarse woven herringbone wool cloak cloth, neutral medium-light warm grey undyed wool weave with subtle thread slubs, soft folds grain, and faint aged patina, completely flat even orthographic lighting, full-bleed edge-to-edge, zero borders, zero text"),
        ("soldier_pbr/cloak_wool_albedo_s1.png", 1024, 1024, 1202,
         "Full-bleed seamless orthographic PBR fabric texture of thick rustic Nordic woven wool twill textile in neutral silver-grey, crisp visible yarn weave and subtle weathering, uniform flat shadowless lighting, game material scan, no borders, no text"),
        ("soldier_pbr/nord_steel_albedo_s0.png", 1024, 1024, 1203,
         "Full-bleed seamless overhead orthographic PBR metal texture of battle-scarred dark hammered Nordic forged steel plate armor, subtle hammer dimples, fine sword scratches, dark soot patina in crevices, flat even studio lighting, game material scan, no borders, no text"),
        ("soldier_pbr/nord_chainmail_albedo_s0.png", 1024, 1024, 1204,
         "Full-bleed seamless overhead orthographic PBR texture of authentic medieval riveted blackened steel chainmail armor rings tightly interlocked, worn metallic edges and dark oiled steel links, flat even lighting, game material texture, no borders, no text"),

        # 4 new chunky solid medieval props (neutral light-grey studio backdrop for TRELLIS!)
        ("concepts/prop_medkit_chest_s0.png", 1024, 1024, 1301,
         "3D game prop asset, front three-quarter view of a sturdy medieval oak wood apothecary field medkit supply chest, chunky rectangular iron-bound wooden box with dark wrought-iron corner brackets, weathered painted dark red heraldic cross emblem on the flat lid and front panel, solid grounded shape, isolated centered on plain solid neutral light-grey studio background, soft even studio lighting, zero text"),
        ("concepts/prop_medkit_chest_s1.png", 1024, 1024, 1302,
         "Medieval battlefield healer wooden supply chest, heavy oak timber box reinforced with riveted black iron bands and iron clasp, bold crimson red cross painted on wood, compact solid chunky silhouette, centered isolated on clean solid neutral grey studio background, realistic PBR game prop render, zero text"),

        ("concepts/prop_stone_brazier_s0.png", 1024, 1024, 1303,
         "3D game prop asset, front three-quarter view of a monumental medieval fortress fire brazier, thick heavy octagonal carved grey granite stone pedestal column supporting a wide shallow dark wrought-iron bowl filled with charred black coals and faint glowing red embers, sturdy solid base, centered isolated on clean solid neutral light-grey studio background, realistic PBR game asset, zero text"),
        ("concepts/prop_stone_brazier_s1.png", 1024, 1024, 1304,
         "Medieval stone castle battlement fire brazier, wide solid square carved stone plinth pedestal topped with a riveted blackened iron coal basin holding dark burnt charcoal logs, chunky solid architectural game prop, centered on plain neutral grey background, even studio lighting, zero text"),

        ("concepts/prop_weapon_rack_s0.png", 1024, 1024, 1305,
         "3D game prop asset, front three-quarter view of a sturdy medieval heavy oak timber weapon rack stand, thick wooden A-frame holding three steel medieval arming swords upright and one round iron-rimmed wooden shield leaning solidly against the front base, chunky grounded military camp prop, centered isolated on clean solid neutral grey studio background, zero text"),
        ("concepts/prop_weapon_rack_s1.png", 1024, 1024, 1306,
         "Medieval garrison timber sword and shield rack, heavy weathered oak wood stand with iron brackets holding four broadswords and a heater shield resting on the bottom plank, compact solid game asset, isolated on plain neutral light-grey studio background, zero text"),

        ("concepts/prop_supply_cart_s0.png", 1024, 1024, 1307,
         "3D game prop asset, three-quarter view of a rustic medieval wooden two-wheeled siege supply handcart loaded with banded oak barrels and tied burlap grain sacks, thick sturdy oak spoked wheels and short pulling shafts, grounded solid silhouette, centered isolated on clean solid neutral light-grey studio background, realistic game asset, zero text"),
        ("concepts/prop_supply_cart_s1.png", 1024, 1024, 1308,
         "Medieval fortress wooden supply wagon cart packed tightly with wooden crates, oak barrel and canvas sacks, heavy timber frame and thick iron-rimmed wooden wheels, compact solid game prop, isolated on plain neutral grey studio background, zero text"),

        # 2 wide 16:9 epic promotional illustrations (zero text!)
        ("promo/promo_wall_clash_wide_s0.png", 1536, 864, 1401,
         "Epic dark medieval castle siege oil painting in Bannerlord and Skyrim cinematic realism, heroic royal blue surcoat defender knights with round oak shields and steel broadswords fiercely holding a narrow stone battlement breach against crimson-cloaked raiders swarming up wooden siege ladders, storm of flaming arrows streaking across dramatic golden-amber stormy mountain sky, volumetric smoke and sparks, ultra detailed realistic lighting, absolutely no text, no logos, no watermark"),
        ("promo/promo_keep_last_stand_wide_s0.png", 1536, 864, 1402,
         "Dramatic medieval inner castle courtyard last stand cinematic key art painting, royal blue armored commander and northern archers rallying around a tall wind-swept navy blue wolf banner lit by flickering iron fire braziers inside a towering rain-slicked stone citadel keep at dusk, crimson invaders charging down wooden courtyard stairs under flaming arrows, painterly AAA video game key art, absolutely no text, no logos, no watermark"),
    ]

    for rel, w, h, seed, prompt in jobs:
        dst = OUT_LOCAL / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        if dst.exists() and dst.stat().st_size > 15_000:
            log(f"  SKIP existing {rel}")
            continue
        gen = torch.Generator("cuda").manual_seed(seed)
        img = pipe(
            prompt=prompt,
            width=w,
            height=h,
            num_inference_steps=9,
            guidance_scale=0.0,
            generator=gen,
        ).images[0]
        img.save(dst)
        log(f"  OK {rel} ({w}x{h})")

    del pipe
    gc.collect()
    torch.cuda.empty_cache()


def run_trellis_4props_stage() -> None:
    log("=== STAGE R2-2: TRELLIS-image-large (MIT) 4 New Courtyard/Battlefield Props ===")
    venv_py = Path("/content/venv_3d/bin/python")
    if not venv_py.exists():
        log("WARN: /content/venv_3d missing, skipping TRELLIS stage")
        return

    worker_code = r'''
import os, sys, gc, time
from pathlib import Path
from PIL import Image
import torch
import torch.nn.functional as F

os.environ["ATTN_BACKEND"] = "xformers"
os.environ["SPCONV_ALGO"] = "native"

import xformers.ops as xops
def _sdpa_mea(q, k, v, attn_bias=None, p=0.0, scale=None, op=None):
    qt = q.transpose(1, 2).contiguous()
    kt = k.transpose(1, 2).contiguous()
    vt = v.transpose(1, 2).contiguous()
    out = F.scaled_dot_product_attention(qt, kt, vt, attn_mask=attn_bias, dropout_p=p, scale=scale)
    return out.transpose(1, 2).contiguous()
xops.memory_efficient_attention = _sdpa_mea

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

props = [
    ("prop_medkit_chest",  "prop_medkit_chest_s0.png",  2101),
    ("prop_stone_brazier", "prop_stone_brazier_s0.png", 2102),
    ("prop_weapon_rack",   "prop_weapon_rack_s0.png",   2103),
    ("prop_supply_cart",   "prop_supply_cart_s0.png",   2104),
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
    wpath = Path("/content/_r2_trellis_worker.py")
    wpath.write_text(worker_code, encoding="utf-8")
    p = subprocess.run([str(venv_py), "-u", str(wpath)], check=False)
    log(f"TRELLIS R2 worker exited rc={p.returncode}")


def run_marigold_pbr_stage() -> None:
    import numpy as np
    import torch
    from PIL import Image
    from diffusers import MarigoldNormalsPipeline

    log("=== STAGE R2-3: Marigold Normals v0-1 & IID Appearance v1-1 PBR Maps (All 11 Props + Foliage + Soldier Fabrics) ===")

    # 1. Extract embedded UV albedo textures from Round-1 (7 approved) & Round-2 (4 new) GLBs
    tex_in = OUT_LOCAL / "extracted_uv"
    tex_in.mkdir(parents=True, exist_ok=True)

    r1_approved = [
        ("prop_straw_dummy.glb",  "training_dummy_hero"),
        ("prop_arrow_barrel.glb", "arrow_barrel_hero"),
        ("prop_oil_cauldron.glb", "oil_cauldron_hero"),
        ("prop_gate_crest.glb",   "gate_stone_crest"),
        ("siege_tent.glb",        "siege_tent"),
        ("siege_pavise.glb",      "pavise_barricade"),
        ("siege_stakes.glb",      "chevaux_stakes"),
    ]
    targets = []  # (stem_id, src_img_path)

    for gname, stem in r1_approved:
        gp = R1_MESHES / gname
        if gp.exists():
            ep = tex_in / f"{stem}_albedo.png"
            if extract_glb_first_image(gp, ep):
                targets.append((f"prop_pbr/{stem}", ep))
                log(f"  Extracted R1 UV: {gname} -> {ep.name}")

    for pid in ("prop_medkit_chest", "prop_stone_brazier", "prop_weapon_rack", "prop_supply_cart"):
        gp = OUT_LOCAL / "meshes_r2" / f"{pid}.glb"
        if gp.exists():
            ep = tex_in / f"{pid}_albedo.png"
            if extract_glb_first_image(gp, ep):
                targets.append((f"prop_pbr/{pid}", ep))
                log(f"  Extracted R2 UV: {pid}.glb -> {ep.name}")

    for rel_src, dst_stem in [
        ("foliage/spruce_bough_s0.png",          "foliage/spruce_bough_s0"),
        ("foliage/spruce_bough_s1.png",          "foliage/spruce_bough_s1"),
        ("foliage/spruce_bough_s2.png",          "foliage/spruce_bough_s2"),
        ("soldier_pbr/cloak_wool_albedo_s0.png", "soldier_pbr/cloak_wool_s0"),
        ("soldier_pbr/cloak_wool_albedo_s1.png", "soldier_pbr/cloak_wool_s1"),
        ("soldier_pbr/nord_steel_albedo_s0.png", "soldier_pbr/nord_steel_s0"),
        ("soldier_pbr/nord_chainmail_albedo_s0.png", "soldier_pbr/nord_chainmail_s0"),
    ]:
        sp = OUT_LOCAL / rel_src
        if sp.exists():
            targets.append((dst_stem, sp))

    # 2. Marigold Normals v0-1 (Apache-2.0, ungated!)
    npipe = MarigoldNormalsPipeline.from_pretrained("prs-eth/marigold-normals-v0-1", torch_dtype=torch.float16).to("cuda")
    for dst_stem, sp in targets:
        out_n = OUT_LOCAL / f"{dst_stem}_normal.png"
        out_n.parent.mkdir(parents=True, exist_ok=True)
        if out_n.exists():
            continue
        im = Image.open(sp).convert("RGB")
        res = npipe(im, num_inference_steps=4, ensemble_size=3)
        n_img = npipe.image_processor.visualize_normals(res.prediction)[0]
        n_img.save(out_n)
        log(f"  NORMAL OK {dst_stem}_normal.png")
    del npipe
    gc.collect()
    torch.cuda.empty_cache()

    # 3. Marigold IID Appearance v1-1 (Apache-2.0, ungated — predicts Roughness & Metallicity!)
    try:
        from diffusers import MarigoldIntrinsicsPipeline
        ipipe = MarigoldIntrinsicsPipeline.from_pretrained(
            "prs-eth/marigold-iid-appearance-v1-1", torch_dtype=torch.float16
        ).to("cuda")
        for dst_stem, sp in targets:
            out_orm = OUT_LOCAL / f"{dst_stem}_orm.png"
            out_orm.parent.mkdir(parents=True, exist_ok=True)
            if out_orm.exists():
                continue
            im = Image.open(sp).convert("RGB")
            res = ipipe(im, num_inference_steps=4, ensemble_size=2)
            vis = ipipe.image_processor.visualize_intrinsics(res.prediction, ipipe.target_properties)[0]
            # Extract roughness & metallicity images -> pack standard glTF/Godot ORM (R=AO, G=Roughness, B=Metallic)
            r_im = vis.get("roughness")
            m_im = vis.get("metallicity")
            if r_im is not None and m_im is not None:
                r_arr = np.array(r_im.convert("L"), dtype=np.uint8)
                m_arr = np.array(m_im.convert("L"), dtype=np.uint8)
                # Gentle ambient occlusion proxy from luminance of albedo
                a_gray = np.array(im.resize(r_im.size).convert("L"), dtype=np.float32) / 255.0
                ao_arr = np.clip((0.55 + 0.45 * a_gray) * 255.0, 90, 255).astype(np.uint8)
                orm = np.stack([ao_arr, r_arr, m_arr], axis=-1)
                Image.fromarray(orm, mode="RGB").save(out_orm)
                log(f"  ORM OK {dst_stem}_orm.png")
        del ipipe
        gc.collect()
        torch.cuda.empty_cache()
    except Exception as e:
        log(f"WARN: Marigold IID Appearance skipped ({e}); normals still 100% ready!")


def make_qa_sheet() -> None:
    from PIL import Image, ImageDraw
    imgs = sorted([p for p in OUT_LOCAL.rglob("*.png") if "extracted_uv" not in str(p)])
    if not imgs:
        return
    cols = 5
    tw, th = 320, 320
    rows = (len(imgs) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * tw, rows * th), (22, 26, 32))
    draw = ImageDraw.Draw(sheet)
    for idx, p in enumerate(imgs):
        im = Image.open(p).convert("RGB")
        im.thumbnail((tw - 10, th - 26))
        x = (idx % cols) * tw + 5
        y = (idx // cols) * th + 22
        sheet.paste(im, (x, y))
        lbl = str(p.relative_to(OUT_LOCAL))[:38]
        draw.rectangle([x, y - 18, x + tw - 10, y], fill=(12, 14, 18))
        draw.text((x + 4, y - 15), lbl, fill=(255, 232, 165))
    sheet.save(OUT_LOCAL / "r2_all_visuals_qa.jpg", quality=90)
    log(f"QA sheet saved ({len(imgs)} images)")


def bundle_and_serve() -> None:
    # 1. Sync to Google Drive (if mounted)
    if DRIVE_ROOT.exists():
        OUT_DRIVE.mkdir(parents=True, exist_ok=True)
        for p in OUT_LOCAL.rglob("*"):
            if p.is_file():
                rel = p.relative_to(OUT_LOCAL)
                dst = OUT_DRIVE / rel
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(p, dst)
        log(f"Synced all R2 outputs -> {OUT_DRIVE}")

    # 2. Bundle compact ZIP in /content/r2_share/ for instant zero-lag download
    zpath = SHARE_DIR / "iron_bastion_g4_r2.zip"
    with zipfile.ZipFile(zpath, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=5) as zf:
        for p in sorted(OUT_LOCAL.rglob("*")):
            if p.is_file() and "extracted_uv" not in str(p):
                zf.write(p, p.relative_to(OUT_LOCAL).as_posix())
    log(f"ZIP_READY {zpath} ({zpath.stat().st_size / 1024 / 1024:.2f} MB)")

    # 3. Start read-only local HTTP server + cloudflared quick-tunnel (colab-gpu-keepalive-ops standard!)
    subprocess.Popen(
        [sys.executable, "-m", "http.server", "8765", "--bind", "127.0.0.1", "--directory", str(SHARE_DIR)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    cf = shutil.which("cloudflared")
    if not cf:
        cf_bin = Path("/usr/local/bin/cloudflared")
        if not cf_bin.exists():
            subprocess.run(
                ["curl", "-sSL", "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64", "-o", str(cf_bin)],
                check=False,
            )
            cf_bin.chmod(0o755)
        cf = str(cf_bin)
    cf_log = Path("/content/cf_r2.log")
    with open(cf_log, "w") as f:
        subprocess.Popen([cf, "tunnel", "--url", "http://127.0.0.1:8765", "--protocol", "http2"], stdout=f, stderr=f)
    url = ""
    for _ in range(25):
        time.sleep(1.0)
        txt = cf_log.read_text(errors="ignore")
        m = re.search(r"https://[a-zA-Z0-9\-]+\.trycloudflare\.com", txt)
        if m:
            url = m.group(0)
            break
    if url:
        log(f"R2_DOWNLOAD_URL={url}/iron_bastion_g4_r2.zip")
        if DRIVE_ROOT.exists():
            try:
                (OUT_DRIVE / "r2_download_url.txt").write_text(url + "/iron_bastion_g4_r2.zip\n", encoding="utf-8")
            except Exception:
                pass
    else:
        log("WARN: cloudflared URL not detected within 25s (Drive sync still complete)")


def gentle_keepalive_loop() -> None:
    """Official colab-gpu-keepalive-ops gentle queue-aware keep-alive (zero waste, zero GPU overload)."""
    import torch

    MAX_IDLE_HOURS = 6.0
    last_real_work = time.time()
    log(f"💓 进入温和热机保活 | 空闲时每 3.5~5.5 分钟轻触 <0.03s/16MB CUDA 心跳 | 安全上限 {MAX_IDLE_HOURS}h")

    while True:
        # Optional remote drop-in trigger if Drive mounted
        r3_job = DRIVE_ROOT / "00_manifest" / "r3_job.py"
        if r3_job.exists():
            log("🚀 检测到 r3_job.py，暂停心跳并执行新渲染任务...")
            last_real_work = time.time()
            subprocess.run([sys.executable, "-u", str(r3_job)], check=False)
            try:
                r3_job.rename(r3_job.with_suffix(".py.done"))
            except Exception:
                pass
            continue

        # Queue-aware yield if ComfyUI 8188 happens to be busy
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
            log("🚀 检测到 8188 队列活跃，保活自动让路...")
        else:
            idle_h = (time.time() - last_real_work) / 3600.0
            if idle_h >= MAX_IDLE_HOURS:
                log(f"⏰ 已连续空闲 {idle_h:.1f} 小时达到安全上限，停止保活循环（未主动断机）。")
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
    log("=== IRON BASTION 3D · G4 ROUND-2 VISUAL REMASTER + KEEPALIVE START ===")
    run_zimage_stage()
    run_trellis_4props_stage()
    run_marigold_pbr_stage()
    make_qa_sheet()
    bundle_and_serve()
    log("=== ROUND-2 COMPLETE — TRANSITIONING TO GENTLE KEEPALIVE ===")
    gentle_keepalive_loop()
