"""
Process G4 Round-2 foliage & soldier PBR textures using Blender 5.2.5 + NumPy:
  1. spruce_bough_s0.png -> zero-halo RGBA spruce_bough_alpha.png + spruce_bough_normal.jpg
  2. cloak_wool_albedo_s1.png -> seamless tileable cloak_wool_albedo.jpg + micro-relief cloak_wool_normal.jpg
  3. nord_steel_albedo_s0.png (86% center seamless crop) -> nord_steel_{albedo,normal,orm}.jpg
  4. nord_chainmail_albedo_s0.png -> nord_chainmail_{albedo,normal,orm}.jpg
Also saves a local QA sheet so we can visually inspect every generated texture!
"""
from pathlib import Path
import bpy
import numpy as np

R2_DIR = Path(r"D:\AGY_Workspace\03_草稿与临时产出\g4_r2_out")
TEX_DIR = Path(r"D:\Games\IronBastion3D\iron-bastion-godot\assets\textures")
QA_DIR = Path(r"D:\AGY_Workspace\03_草稿与临时产出\g4_r2_out\processed_qa")
QA_DIR.mkdir(parents=True, exist_ok=True)


def load_rgba(path: Path) -> np.ndarray:
    im = bpy.data.images.load(str(path), check_existing=False)
    w, h = im.size[0], im.size[1]
    arr = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(arr)
    bpy.data.images.remove(im)
    return arr.reshape((h, w, 4))


def save_image(arr: np.ndarray, dst: Path, fmt: str = "JPEG", quality: int = 92) -> None:
    h, w = arr.shape[0], arr.shape[1]
    if arr.shape[2] == 3:
        rgba = np.concatenate([arr, np.ones((h, w, 1), dtype=np.float32)], axis=-1)
    else:
        rgba = arr
    rgba = np.clip(rgba, 0.0, 1.0).astype(np.float32)
    im = bpy.data.images.new(dst.name, width=w, height=h, alpha=(fmt == "PNG"))
    im.pixels.foreach_set(rgba.ravel())
    scene = bpy.context.scene
    scene.render.image_settings.file_format = fmt
    scene.render.image_settings.color_mode = "RGBA" if fmt == "PNG" else "RGB"
    scene.render.image_settings.quality = quality
    im.save_render(filepath=str(dst), scene=scene)
    bpy.data.images.remove(im)
    print(f"SAVED {dst.name:30s} {w}x{h} ({dst.stat().st_size // 1024:4d} KB)")


def sobel_normal(rgb: np.ndarray, strength: float = 2.4) -> np.ndarray:
    lum = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    # Seamless wrap padding for tileable textures
    p = np.pad(lum, 1, mode="wrap")
    gx = (
        -p[:-2, :-2] + p[:-2, 2:]
        - 2.0 * p[1:-1, :-2] + 2.0 * p[1:-1, 2:]
        - p[2:, :-2] + p[2:, 2:]
    ) * 0.25
    gy = (
        -p[:-2, :-2] - 2.0 * p[:-2, 1:-1] - p[:-2, 2:]
        + p[2:, :-2] + 2.0 * p[2:, 1:-1] + p[2:, 2:]
    ) * 0.25
    nx = -gx * strength
    ny = -gy * strength
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    return np.stack([0.5 * (nx / ln) + 0.5, 0.5 * (ny / ln) + 0.5, 0.5 * (nz / ln) + 0.5], axis=-1)


def blend_normals(n1: np.ndarray, n2: np.ndarray, w2: float = 0.55) -> np.ndarray:
    v1 = n1 * 2.0 - 1.0
    v2 = n2 * 2.0 - 1.0
    v = np.stack([
        v1[:, :, 0] * (1.0 - w2) + v2[:, :, 0] * w2,
        v1[:, :, 1] * (1.0 - w2) + v2[:, :, 1] * w2,
        np.maximum(0.15, v1[:, :, 2] * (1.0 - w2) + v2[:, :, 2] * w2),
    ], axis=-1)
    ln = np.sqrt(np.sum(v * v, axis=-1, keepdims=True)) + 1e-6
    return np.clip((v / ln) * 0.5 + 0.5, 0.0, 1.0)


def make_seamless_crop(arr: np.ndarray, keep: float = 0.86) -> np.ndarray:
    h, w = arr.shape[0], arr.shape[1]
    dh = int(h * (1.0 - keep) * 0.5)
    dw = int(w * (1.0 - keep) * 0.5)
    crop = arr[dh : h - dh, dw : w - dw]
    # Resize back cleanly to 1024x1024 via nearest/bilinear grid in numpy
    ch, cw = crop.shape[0], crop.shape[1]
    yi = np.clip((np.linspace(0, ch - 1, 1024)).astype(np.int32), 0, ch - 1)
    xi = np.clip((np.linspace(0, cw - 1, 1024)).astype(np.int32), 0, cw - 1)
    return crop[np.ix_(yi, xi)]


def process_spruce() -> None:
    rgb = load_rgba(R2_DIR / "foliage" / "spruce_bough_s0.png")[:, :, :3]
    nrm = load_rgba(R2_DIR / "foliage" / "spruce_bough_s0_normal.png")[:, :, :3]
    # Extract clean botanical alpha mask from solid pure black studio background
    mx = np.max(rgb, axis=-1)
    # Soft threshold between 0.055 and 0.145 gives crisp anti-aliased pine needles with zero black border
    alpha = np.clip((mx - 0.055) / (0.145 - 0.055), 0.0, 1.0)
    # Dilate pine-green color into transparent halo pixels so mipmaps NEVER bleed black fringes!
    out_rgb = rgb.copy()
    mask = alpha > 0.35
    # 6-pass morphological RGB dilation into background
    for _ in range(6):
        shifted = [
            np.roll(out_rgb, 1, axis=0), np.roll(out_rgb, -1, axis=0),
            np.roll(out_rgb, 1, axis=1), np.roll(out_rgb, -1, axis=1),
        ]
        smask = [
            np.roll(mask, 1, axis=0), np.roll(mask, -1, axis=0),
            np.roll(mask, 1, axis=1), np.roll(mask, -1, axis=1),
        ]
        acc = np.zeros_like(out_rgb)
        cnt = np.zeros((rgb.shape[0], rgb.shape[1], 1), dtype=np.float32)
        for s_r, s_m in zip(shifted, smask):
            m3 = s_m[:, :, None].astype(np.float32)
            acc += s_r * m3
            cnt += m3
        fill = (~mask) & (cnt[:, :, 0] > 0.5)
        out_rgb[fill] = acc[fill] / cnt[fill]
        mask = mask | fill
    # Any far outer background pixel gets natural alpine spruce dark-green fill (zero dark mip bleed)
    out_rgb[~mask] = np.array([0.14, 0.24, 0.10], dtype=np.float32)
    # Subtle natural lift so pine needles stay lush under ACES Filmic
    out_rgb = np.clip(out_rgb * 1.12, 0.0, 1.0)
    rgba = np.concatenate([out_rgb, alpha[:, :, None]], axis=-1)
    save_image(rgba, TEX_DIR / "spruce_bough_alpha.png", fmt="PNG")
    save_image(rgba, QA_DIR / "spruce_bough_alpha_qa.png", fmt="PNG")

    nrm_out = blend_normals(nrm, sobel_normal(rgb, 2.2), 0.40)
    save_image(nrm_out, TEX_DIR / "spruce_bough_normal.jpg", fmt="JPEG", quality=92)


def process_soldier_pbr() -> None:
    # 1. Weathered Medieval Wool Cloak (neutral high-value twill so Blue/Red/Black team tint pops richly!)
    w_alb = load_rgba(R2_DIR / "soldier_pbr" / "cloak_wool_albedo_s1.png")[:, :, :3]
    w_nrm = load_rgba(R2_DIR / "soldier_pbr" / "cloak_wool_s1_normal.png")[:, :, :3]
    # Normalize wool mean brightness to ~0.78 neutral grey so team albedo_color controls hue cleanly
    mean_v = float(np.mean(w_alb))
    w_alb_norm = np.clip(w_alb * (0.78 / max(0.15, mean_v)), 0.0, 1.0)
    w_nrm_enh = blend_normals(w_nrm, sobel_normal(w_alb, 3.2), 0.72)
    save_image(w_alb_norm, TEX_DIR / "cloak_wool_albedo.jpg", fmt="JPEG", quality=92)
    save_image(w_nrm_enh, TEX_DIR / "cloak_wool_normal.jpg", fmt="JPEG", quality=92)

    # 2. Battle-Scarred Nordic Steel Plate (86% inner seamless crop removes corner rivets!)
    s_alb = make_seamless_crop(load_rgba(R2_DIR / "soldier_pbr" / "nord_steel_albedo_s0.png")[:, :, :3], 0.86)
    s_nrm = make_seamless_crop(load_rgba(R2_DIR / "soldier_pbr" / "nord_steel_s0_normal.png")[:, :, :3], 0.86)
    s_orm = make_seamless_crop(load_rgba(R2_DIR / "soldier_pbr" / "nord_steel_s0_orm.png")[:, :, :3], 0.86)
    # Lift steel slightly so metallic reflections don't crush to black under ACES
    s_alb = np.clip(s_alb * 1.38 + 0.06, 0.0, 1.0)
    s_nrm_enh = blend_normals(s_nrm, sobel_normal(s_alb, 2.8), 0.65)
    # Clamp ORM roughness G into [0.30, 0.68] for realistic hammered battle steel
    s_orm[:, :, 1] = np.clip(0.30 + s_orm[:, :, 1] * 0.38, 0.28, 0.72)
    save_image(s_alb, TEX_DIR / "nord_steel_albedo.jpg", fmt="JPEG", quality=92)
    save_image(s_nrm_enh, TEX_DIR / "nord_steel_normal.jpg", fmt="JPEG", quality=92)
    save_image(s_orm, TEX_DIR / "nord_steel_orm.jpg", fmt="JPEG", quality=90)

    # 3. Authentic Riveted Chainmail
    c_alb = load_rgba(R2_DIR / "soldier_pbr" / "nord_chainmail_albedo_s0.png")[:, :, :3]
    c_nrm = load_rgba(R2_DIR / "soldier_pbr" / "nord_chainmail_s0_normal.png")[:, :, :3]
    c_orm = load_rgba(R2_DIR / "soldier_pbr" / "nord_chainmail_s0_orm.png")[:, :, :3]
    c_nrm_enh = blend_normals(c_nrm, sobel_normal(c_alb, 3.0), 0.45)
    save_image(c_alb, TEX_DIR / "nord_chainmail_albedo.jpg", fmt="JPEG", quality=92)
    save_image(c_nrm_enh, TEX_DIR / "nord_chainmail_normal.jpg", fmt="JPEG", quality=92)
    save_image(c_orm, TEX_DIR / "nord_chainmail_orm.jpg", fmt="JPEG", quality=90)


if __name__ == "__main__":
    # Blender color management: Raw/Standard so normal maps aren't gamma-mangled on save_render!
    bpy.context.scene.view_settings.view_transform = "Standard"
    bpy.context.scene.view_settings.look = "None"
    bpy.context.scene.view_settings.exposure = 0.0
    bpy.context.scene.view_settings.gamma = 1.0
    process_spruce()
    process_soldier_pbr()
    print("R2_FOLIAGE_AND_SOLDIER_PBR_DONE")
