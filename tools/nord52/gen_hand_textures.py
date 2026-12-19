"""Generate studio-grade 2K Medieval Nordic Stitched Leather Battle-Glove PBR textures
(albedo, tangent-space normal, ORM) + Godot .import metadata (VRAM compress/mode=2).
Runs cleanly inside Blender 5.2.5 LTS bundled Python (numpy + bpy.data.images).
"""
import math
from pathlib import Path
import numpy as np
import bpy

assert bpy.app.version[:2] == (5, 2)

OUT = Path(__file__).resolve().parents[2] / "assets" / "nord52"
OUT.mkdir(parents=True, exist_ok=True)
N = 2048  # True 2K tileable oil-tanned Nordic saddle-leather glove detail (crisp at extreme 1P close-up!)


def value_noise_2d(grid_sz, seed):
    rng = np.random.default_rng(seed)
    g = rng.random((grid_sz, grid_sz), dtype=np.float32)
    coords = np.linspace(0.0, grid_sz, N, endpoint=False, dtype=np.float32)
    x0 = np.floor(coords).astype(np.int32) % grid_sz
    x1 = (x0 + 1) % grid_sz
    fx = coords - np.floor(coords)
    fx = fx * fx * (3.0 - 2.0 * fx)
    v00 = g[x0[:, None], x0[None, :]]
    v10 = g[x1[:, None], x0[None, :]]
    v01 = g[x0[:, None], x1[None, :]]
    v11 = g[x1[:, None], x1[None, :]]
    top = v00 * (1.0 - fx[None, :]) + v01 * fx[None, :]
    bot = v10 * (1.0 - fx[None, :]) + v11 * fx[None, :]
    return top * (1.0 - fx[:, None]) + bot * fx[:, None]


def save_img(name, arr_rgb, is_normal=False):
    h, w, _ = arr_rgb.shape
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[:, :, :3] = np.clip(arr_rgb, 0.0, 1.0)
    img = bpy.data.images.new(name, width=w, height=h, alpha=False)
    img.pixels = rgba.ravel().tolist()
    fp = OUT / name
    img.filepath_raw = str(fp)
    img.file_format = "JPEG"
    bpy.context.scene.render.image_settings.quality = 92
    img.save()
    bpy.data.images.remove(img)
    imp = fp.with_name(fp.name + ".import")
    if not imp.exists():
        imp.write_text(
            '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n'
            'compress/mode=2\ncompress/normal_map=' + ('1' if is_normal else '0') +
            '\nmipmaps/generate=true\ndetect_3d/compress_to=0\n',
            encoding="utf8",
        )
    print("WROTE", fp, fp.stat().st_size)


def main():
    # 1. Multi-octave tight oil-tanned Nordic saddle-leather pebble grain (true 2K!)
    n_macro = value_noise_2d(16, 101)
    n_med = value_noise_2d(48, 202)
    n_pebble1 = value_noise_2d(168, 303)
    n_pebble2 = value_noise_2d(336, 404)
    n_micro = value_noise_2d(640, 505)

    # Crisp cellular oil-tanned cowhide pebble domes (not fuzzy oversized bumps!)
    pebble = 1.0 - np.abs(n_pebble1 * 2.0 - 1.0)
    pebble = np.power(pebble, 1.65) * 0.60 + np.power(1.0 - np.abs(n_pebble2 * 2.0 - 1.0), 1.35) * 0.40

    # Natural knuckle/palm flexion creases (diagonal & horizontal taut hide folds)
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32) / float(N)
    warp = (n_med - 0.5) * 0.042 + (n_macro - 0.5) * 0.055
    crease_a = np.abs(np.sin((yy * 10.0 + xx * 1.6 + warp * 8.5) * math.pi))
    crease_b = np.abs(np.sin((yy * 19.0 - xx * 2.4 + warp * 11.5) * math.pi))
    creases = (1.0 - np.power(crease_a, 0.28)) * 0.58 + (1.0 - np.power(crease_b, 0.30)) * 0.34

    # Double-row saddle-stitched waxed-linen seam channels & edge welt grooves
    seam_mask = np.zeros((N, N), dtype=np.float32)
    stitch_bump = np.zeros((N, N), dtype=np.float32)
    stitch_thread = np.zeros((N, N), dtype=np.float32)
    for sc in (0.06, 0.50, 0.94):
        for off in (-0.006, 0.006):
            u_c = (sc + off) % 1.0
            du = np.minimum(np.abs(xx - u_c), 1.0 - np.abs(xx - u_c))
            groove = np.exp(-((du / 0.0028) ** 2))
            seam_mask = np.maximum(seam_mask, groove)
            dash = np.clip(np.sin(yy * 92.0 * math.pi), 0.0, 1.0)
            th = np.exp(-((du / 0.0014) ** 2)) * np.power(dash, 1.8)
            stitch_bump = np.maximum(stitch_bump, th)
            stitch_thread = np.maximum(stitch_thread, th)
        # Central leather welt seam crease between double stitch rows
        du_m = np.minimum(np.abs(xx - sc), 1.0 - np.abs(xx - sc))
        seam_mask = np.maximum(seam_mask, np.exp(-((du_m / 0.0022) ** 2)) * 1.15)

    # Battle scuffs, sword-hilt friction burnishing & edge wear
    scuff_n = value_noise_2d(64, 606)
    scratch = np.power(np.clip(1.0 - np.abs(np.sin((xx * 24.0 + yy * 13.0 + n_med * 3.5) * math.pi)), 0.0, 1.0), 14.0) * (scuff_n > 0.58)
    wear = np.clip((n_macro * 0.55 + scuff_n * 0.45 - 0.44) * 2.5 + scratch * 0.45, 0.0, 1.0)

    # Combine heightfield
    height = (
        0.50
        + (pebble - 0.5) * 0.22
        + (n_micro - 0.5) * 0.06
        + (n_macro - 0.5) * 0.12
        - creases * 0.24
        - seam_mask * 0.28
        - scratch * 0.12
        + stitch_bump * 0.36
    )
    height = np.clip(height, 0.0, 1.0)

    # 2. Deep Oil-Tanned Espresso/Umber Nordic Battle-Leather (burnished amber wear + ivory waxed linen thread)
    base_dark = np.array([0.095, 0.054, 0.032], dtype=np.float32)
    base_mid = np.array([0.195, 0.112, 0.064], dtype=np.float32)
    base_worn = np.array([0.33, 0.20, 0.112], dtype=np.float32)
    thread_col = np.array([0.70, 0.60, 0.42], dtype=np.float32)

    t_tone = np.clip(0.32 + (pebble - 0.45) * 0.78 + (n_macro - 0.5) * 0.42 - creases * 0.52, 0.0, 1.0)
    alb = base_dark[None, None, :] * (1.0 - t_tone[:, :, None]) + base_mid[None, None, :] * t_tone[:, :, None]
    alb = alb * (1.0 - wear[:, :, None] * 0.52) + base_worn[None, None, :] * (wear[:, :, None] * 0.52)
    alb *= (1.0 - seam_mask[:, :, None] * 0.48)
    alb = alb * (1.0 - stitch_thread[:, :, None] * 0.88) + thread_col[None, None, :] * (stitch_thread[:, :, None] * 0.88)
    alb_srgb = np.power(np.clip(alb, 0.0, 1.0), 1.0 / 2.2)
    save_img("nord_glove_albedo_2k.jpg", alb_srgb, is_normal=False)

    # 3. Crisp Tangent-Space Normal Map (OpenGL +Y up)
    dh_dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 6.2
    dh_dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 6.2
    nx = -dh_dx
    ny = -dh_dy
    nz = np.ones_like(height)
    inv_l = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nrm = np.stack([nx * inv_l * 0.5 + 0.5, ny * inv_l * 0.5 + 0.5, nz * inv_l * 0.5 + 0.5], axis=-1)
    save_img("nord_glove_normal_2k.jpg", nrm, is_normal=True)

    # 4. High-Contrast Oil-Leather ORM Map (R = AO, G = Roughness, B = Metallic)
    ao = np.clip(0.90 - creases * 0.38 - seam_mask * 0.42 + (pebble - 0.5) * 0.18, 0.22, 1.0)
    rough = np.clip(0.70 - wear * 0.28 + creases * 0.16 + seam_mask * 0.16 - (pebble - 0.5) * 0.16, 0.36, 0.94)
    metal = np.zeros_like(ao)
    orm = np.stack([ao, rough, metal], axis=-1)
    save_img("nord_glove_orm_2k.jpg", orm, is_normal=False)


if __name__ == "__main__":
    main()
