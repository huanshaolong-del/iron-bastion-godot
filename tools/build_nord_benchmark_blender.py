import os
import re
import sys
import math
import bpy
import bmesh
import numpy as np
import addon_utils
from mathutils import Vector, Matrix, Quaternion, Euler

from pathlib import Path

# Build only the editable source. Run tools/nord52/build.ps1 to produce the game assets.
if bpy.app.version[:2] != (5, 2):
    raise RuntimeError("Iron Bastion requires Blender 5.2 LTS")
PROJECT_ROOT = Path(__file__).resolve().parents[1]
TEX_DIR = str(PROJECT_ROOT / "assets/textures")
STAGE = Path(os.environ.get("NORD_STAGE", r"D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52"))
STAGE.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)

from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.locationservice import LocationService
from bl_ext.user_default.mpfb.services.targetservice import TargetService


def log(msg):
    print(f"[NORD_FACTORY] {msg}", flush=True)


# ------------------------------------------------------------------------------
# 1. Create Athletic Middle-Aged Skyrim Nord Male Base Mesh (~1.86m tall!)
# ------------------------------------------------------------------------------
log("1/7 Creating MPFB2 Skyrim Nord male base mesh...")
macro = TargetService.get_default_macro_info_dict()
macro["gender"] = 1.0       # Male
macro["age"] = 0.65         # Battle-hardened ~38yo Nord veteran
macro["muscle"] = 0.84      # Broad warrior shoulders & forearms
macro["weight"] = 0.56      # Solid heavy athletic build
macro["height"] = 0.62      # ~1.88m commanding Nord stature
macro["proportions"] = 0.62
macro["race"] = {"african": 0.0, "asian": 0.0, "caucasian": 1.0}

basemesh = HumanService.create_human(
    mask_helpers=True,
    detailed_helpers=True,
    extra_vertex_groups=True,
    feet_on_ground=True,
    scale=0.1,
    macro_detail_dict=macro,
)
basemesh.name = "Nord_Body"

# Sculpt masculine Skyrim Nord facial structure (stern brow, square jaw, chiseled cheeks)
targets_root = LocationService.get_mpfb_data("targets")
nord_face_targets = [
    ("head/head-square.target.gz", 0.48),
    ("head/head-fat-decr.target.gz", 0.40),
    ("chin/chin-bones-incr.target.gz", 0.58),
    ("chin/chin-width-incr.target.gz", 0.40),
    ("chin/chin-prominent-incr.target.gz", 0.36),
    ("chin/chin-cleft-incr.target.gz", 0.26),
    ("eyebrows/eyebrows-trans-forward.target.gz", 0.46),
    ("eyebrows/eyebrows-trans-down.target.gz", 0.32),
    ("eyebrows/eyebrows-angle-down.target.gz", 0.26),
    ("cheek/l-cheek-bones-incr.target.gz", 0.46),
    ("cheek/r-cheek-bones-incr.target.gz", 0.46),
    ("eyes/l-eye-push1-in.target.gz", 0.16),
    ("eyes/r-eye-push1-in.target.gz", 0.16),
    ("eyes/l-eye-bag-incr.target.gz", 0.22),
    ("eyes/r-eye-bag-incr.target.gz", 0.22),
]
loaded_t = 0
for rel, w in nord_face_targets:
    fp = os.path.join(targets_root, rel.replace("/", os.sep))
    if os.path.exists(fp):
        TargetService.load_target(basemesh, fp, weight=w)
        loaded_t += 1
TargetService.bake_targets(basemesh)
log(f"Baked {loaded_t} Skyrim Nord facial sculpture targets!")


def vg_centroid(obj, vg_name):
    vg = obj.vertex_groups.get(vg_name)
    if not vg:
        return None
    idx = vg.index
    pts = [v.co for v in obj.data.vertices if any(g.group == idx and g.weight > 0.1 for g in v.groups)]
    if not pts:
        return None
    c = Vector((0, 0, 0))
    for p in pts:
        c += p
    return c / len(pts)


body_vg = basemesh.vertex_groups.get("body")
body_vg_idx = body_vg.index if body_vg else -1
body_vert_set = {
    v.index for v in basemesh.data.vertices
    if any(g.group == body_vg_idx and g.weight > 0.5 for g in v.groups)
}

body_zs = [basemesh.data.vertices[i].co.z for i in body_vert_set]
min_z, max_z = min(body_zs), max(body_zs)
total_h = max_z - min_z

c_leye = vg_centroid(basemesh, "joint-l-eye")
c_reye = vg_centroid(basemesh, "joint-r-eye")
c_ut = vg_centroid(basemesh, "helper-upper-teeth")
c_lt = vg_centroid(basemesh, "helper-lower-teeth")
c_jaw = vg_centroid(basemesh, "joint-jaw")

eye_z = 0.5 * (c_leye.z + c_reye.z) if (c_leye and c_reye) else (max_z - 0.115)
mouth_z = 0.5 * (c_ut.z + c_lt.z) if (c_ut and c_lt) else (max_z - 0.168)
chin_z = (c_jaw.z - 0.055) if c_jaw else (max_z - 0.225)
face_front_y = c_leye.y if c_leye else -0.135
eye_sep_x = abs(c_leye.x) if c_leye else 0.034
log(f"Nord height={total_h:.3f}m | landmarks: eye_z={eye_z:.3f} eye_x={eye_sep_x:.3f} mouth_z={mouth_z:.3f} chin_z={chin_z:.3f} face_y={face_front_y:.3f}")


# ------------------------------------------------------------------------------
# 2. Craft 2048x2048 Weathered Skyrim Nord Skin Albedo + Wrinkle/Pore Normal Map
# ------------------------------------------------------------------------------
log("2/7 Crafting 2048x2048 weathered Skyrim Nord skin albedo & wrinkle/pore normal map...")
src_skin_png = os.path.join(
    LocationService.get_mpfb_data("skins"),
    "middleage_caucasian_male",
    "middleage_lightskinned_male_diffuse.png",
)
img_src = bpy.data.images.load(src_skin_png)
w_img, h_img = img_src.size[0], img_src.size[1]
px = np.array(img_src.pixels[:], dtype=np.float32).reshape((h_img, w_img, 4))

uv_layer = basemesh.data.uv_layers.active.data
stubble_mask = np.zeros((h_img, w_img), dtype=np.float32)
scar_mask = np.zeros((h_img, w_img), dtype=np.float32)
brow_mask = np.zeros((h_img, w_img), dtype=np.float32)
lash_rim_mask = np.zeros((h_img, w_img), dtype=np.float32)
wrinkle_mask = np.zeros((h_img, w_img), dtype=np.float32)
blush_mask = np.zeros((h_img, w_img), dtype=np.float32)

for poly in basemesh.data.polygons:
    if not all(vid in body_vert_set for vid in poly.vertices):
        continue
    for li in poly.loop_indices:
        v = basemesh.data.vertices[basemesh.data.loops[li].vertex_index].co
        if v.z < chin_z - 0.045 or v.y > face_front_y + 0.085:
            continue
        uv = uv_layer[li].uv
        ui = int(np.clip(uv.x * (w_img - 1), 0, w_img - 1))
        vi = int(np.clip(uv.y * (h_img - 1), 0, h_img - 1))

        if v.y < face_front_y + 0.048:
            # 1. Rugged 3-day Nordic stubble across jaw, chin, lower cheeks, mustache & sideburns
            in_jaw = (v.z >= chin_z - 0.008 and v.z <= mouth_z + 0.012 and abs(v.x) <= 0.078 and v.y < face_front_y + 0.036)
            in_sideburn = (v.z >= mouth_z - 0.010 and v.z <= eye_z + 0.004 and abs(v.x) >= 0.056 and abs(v.x) <= 0.084 and v.y < face_front_y + 0.046)
            in_stache = (v.z >= mouth_z + 0.005 and v.z <= mouth_z + 0.019 and abs(v.x) <= 0.034 and v.y < face_front_y - 0.006)
            on_lips = (abs(v.z - mouth_z) < 0.012 and abs(v.x) < 0.032 and v.y < face_front_y - 0.001)
            if (in_jaw or in_sideburn or in_stache) and not on_lips:
                cheek_fade = 1.0 - max(0.0, (v.z - (mouth_z - 0.012)) / 0.028) * 0.45
                if in_stache:
                    cheek_fade = 0.94
                w_st = max(0.28, min(1.0, cheek_fade))
                r = 8
                stubble_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = np.maximum(
                    stubble_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)], w_st
                )

            # 2. Iconic weathered diagonal Nord warrior scar across left cheek (+X side in Blender!)
            if v.x > 0.018 and v.x < 0.068 and v.z > mouth_z + 0.008 and v.z < eye_z + 0.034 and v.y < face_front_y + 0.025:
                near_eye_open = (abs(v.x - eye_sep_x) < 0.016 and abs(v.z - eye_z) < 0.010)
                if not near_eye_open:
                    line_d = abs((v.z - (eye_z - 0.014)) - 0.78 * (v.x - 0.042))
                    if line_d < 0.0042:
                        r = 4
                        scar_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = np.maximum(
                            scar_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)],
                            1.0 - line_d / 0.0042,
                        )

            # 3. Subtle natural masculine eyelid lash-rim (replaces cartoon feminine eyelash geometry!)
            if abs(abs(v.x) - eye_sep_x) < 0.017 and abs(v.z - (eye_z + 0.005)) < 0.0045 and v.y < face_front_y + 0.015:
                r = 4
                lash_rim_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 0.85

            # 4. Stern Nordic glabella frown lines (between brows) & weathered horizontal forehead creases
            if abs(v.x) < 0.012 and v.z > eye_z + 0.008 and v.z < eye_z + 0.036 and v.y < face_front_y + 0.015:
                d_glab = min(abs(v.x - 0.0045), abs(v.x + 0.0045))
                if d_glab < 0.0025:
                    r = 3
                    wrinkle_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 0.75
            if abs(v.x) < 0.048 and v.z > eye_z + 0.030 and v.z < eye_z + 0.068 and v.y < face_front_y + 0.020:
                wave = abs(math.sin((v.z - eye_z) * 280.0))
                if wave > 0.90:
                    r = 3
                    wrinkle_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = np.maximum(
                        wrinkle_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)], 0.35
                    )

            # 5. Wind-chapped Nordic warmth across nose bridge & upper cheekbones (kills plastic mannequin feel!)
            if abs(v.x) < 0.058 and v.z > mouth_z + 0.016 and v.z < eye_z + 0.006 and v.y < face_front_y + 0.025:
                r = 10
                blush_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 0.55

            # 6. Subtle orbital contour shading
            if abs(v.z - eye_z) < 0.020 and abs(v.x) > 0.015 and abs(v.x) < 0.052 and v.y < face_front_y + 0.022:
                r = 7
                brow_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 0.45


def blur_2d(arr, passes=3, rad=6):
    out = arr.copy()
    k = 2 * rad + 1
    for _ in range(passes):
        p = np.pad(out, ((0, 0), (rad, rad)), mode="edge")
        c = np.concatenate([np.zeros((out.shape[0], 1), dtype=np.float32), np.cumsum(p, axis=1)], axis=1)
        out = (c[:, k:] - c[:, :-k]) / k
        p = np.pad(out, ((rad, rad), (0, 0)), mode="edge")
        c = np.concatenate([np.zeros((1, out.shape[1]), dtype=np.float32), np.cumsum(p, axis=0)], axis=0)
        out = (c[k:, :] - c[:-k, :]) / k
    return out


stubble_soft = np.clip(blur_2d(stubble_mask, 3, 9), 0.0, 1.0)
brow_soft = np.clip(blur_2d(brow_mask, 2, 8), 0.0, 1.0)
scar_soft = np.clip(blur_2d(scar_mask, 2, 2), 0.0, 1.0)
lash_soft = np.clip(blur_2d(lash_rim_mask, 2, 3), 0.0, 1.0)
wrinkle_soft = np.clip(blur_2d(wrinkle_mask, 2, 2), 0.0, 1.0)
blush_soft = np.clip(blur_2d(blush_mask, 3, 14), 0.0, 1.0)

rng = np.random.default_rng(77)
grain = rng.normal(0.0, 1.0, (h_img, w_img)).astype(np.float32)
# Multi-scale organic mottled skin pigment variation so forehead & cheeks look alive under sunlight!
mottle = blur_2d(rng.normal(0.0, 1.0, (h_img, w_img)).astype(np.float32), 2, 10)
mottle_fine = blur_2d(rng.normal(0.0, 1.0, (h_img, w_img)).astype(np.float32), 1, 2)
stubble_fine = np.clip(0.36 + 0.64 * rng.random((h_img, w_img)).astype(np.float32), 0.0, 1.0)
stubble_dots = np.clip(stubble_fine * (0.68 + 0.32 * blur_2d(stubble_fine, 1, 1)), 0.0, 1.0)

rgb = px[:, :, :3].copy()
# Authentic sun-weathered Skyrim Nord outdoorsman skin tone (fixes blown-out bright forehead!)
rgb = np.clip(rgb * np.array([0.74, 0.71, 0.69], dtype=np.float32), 0.0, 1.0)
# Natural mottled complexion + subtle wind-chapped cheek/nose warmth
rgb *= (1.0 + np.clip(mottle * 0.28 + mottle_fine * 0.14, -0.07, 0.07))[:, :, None]
rgb[:, :, 0] = np.clip(rgb[:, :, 0] + blush_soft * 0.045, 0.0, 1.0)
rgb[:, :, 1] = np.clip(rgb[:, :, 1] - blush_soft * 0.012, 0.0, 1.0)
rgb[:, :, 2] = np.clip(rgb[:, :, 2] - blush_soft * 0.018, 0.0, 1.0)
# Subtle stern eye-socket contour, natural masculine lash-rim & glabella frown creases
rgb *= (1.0 - brow_soft[:, :, None] * 0.14)
rgb *= (1.0 - lash_soft[:, :, None] * 0.42)
rgb *= (1.0 - wrinkle_soft[:, :, None] * 0.16)
# Rugged weathered dark-chestnut Nordic 3-day stubble
stubble_col = np.array([0.16, 0.11, 0.08], dtype=np.float32)
st_w = (stubble_soft * stubble_dots * 0.54)[:, :, None]
rgb = rgb * (1.0 - st_w) + stubble_col[None, None, :] * st_w
# Iconic weathered pale-rose warrior battle scar across left cheek
scar_halo = np.clip(blur_2d(scar_soft, 2, 4) - scar_soft * 0.7, 0.0, 1.0)
rgb *= (1.0 - scar_halo[:, :, None] * 0.25)
scar_col = np.array([0.72, 0.50, 0.44], dtype=np.float32)
sc_w = (scar_soft * 0.65)[:, :, None]
rgb = rgb * (1.0 - sc_w) + scar_col[None, None, :] * sc_w

px[:, :, :3] = np.clip(rgb, 0.0, 1.0)
px[:, :, 3] = 1.0

skin_alb_path = os.path.join(str(STAGE), "nord_skin_albedo_2k.jpg")
img_alb = bpy.data.images.new("NordSkinAlbedo", width=w_img, height=h_img, alpha=False)
img_alb.pixels.foreach_set(px.ravel())
img_alb.filepath_raw = skin_alb_path
img_alb.file_format = "JPEG"
bpy.context.scene.render.image_settings.quality = 94
img_alb.save()

# Crisp 2K skin pore + frown wrinkle + stubble + recessed scar normal map!
height_map = (rgb[:, :, 0] * 0.4 + rgb[:, :, 1] * 0.4 + rgb[:, :, 2] * 0.2) * 0.52
height_map += grain * (0.014 + 0.035 * stubble_soft) + mottle_fine * 0.08
height_map -= scar_soft * 0.34 + wrinkle_soft * 0.22
gx = np.roll(height_map, -1, axis=1) - np.roll(height_map, 1, axis=1)
gy = np.roll(height_map, -1, axis=0) - np.roll(height_map, 1, axis=0)
nx = -gx * 3.0
ny = -gy * 3.0
nz = np.ones_like(nx)
inv_l = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
n_rgba = np.ones((h_img, w_img, 4), dtype=np.float32)
n_rgba[:, :, 0] = np.clip((nx * inv_l) * 0.5 + 0.5, 0.0, 1.0)
n_rgba[:, :, 1] = np.clip((ny * inv_l) * 0.5 + 0.5, 0.0, 1.0)
n_rgba[:, :, 2] = np.clip((nz * inv_l) * 0.5 + 0.5, 0.0, 1.0)

skin_nrm_path = os.path.join(str(STAGE), "nord_skin_normal_2k.jpg")
img_nrm = bpy.data.images.new("NordSkinNormal", width=w_img, height=h_img, alpha=False)
img_nrm.colorspace_settings.name = "Non-Color"
img_nrm.pixels.foreach_set(n_rgba.ravel())
img_nrm.filepath_raw = skin_nrm_path
img_nrm.file_format = "JPEG"
img_nrm.save()
rough = np.clip(0.72 - blush_soft*0.19 - brow_soft*0.21 + stubble_soft*0.16 + mottle_fine*0.12,0.35,0.95)
n_rgba[:,:,:3] = rough[:,:,None]
img_nrm.pixels.foreach_set(n_rgba.ravel())
img_nrm.filepath_raw = str(STAGE / "nord_skin_rough.jpg")
img_nrm.save()
bpy.data.images.remove(img_alb)
bpy.data.images.remove(img_nrm)
bpy.data.images.remove(img_src)
log(f"Saved 2K Weathered Nord Skin Albedo + Wrinkle/Pore Normal ({w_img}x{h_img})!")


def make_pbr_mat(name, alb_path, nrm_path=None, orm_path=None, rough=0.65, metal=0.0, alpha_mode=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if alb_path and os.path.exists(alb_path):
        ti = nt.nodes.new("ShaderNodeTexImage")
        ti.image = bpy.data.images.load(alb_path, check_existing=True)
        nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha_mode:
            nt.links.new(ti.outputs["Alpha"], bsdf.inputs["Alpha"])
            mat.surface_render_method = "BLENDED"
    if nrm_path and os.path.exists(nrm_path):
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = bpy.data.images.load(nrm_path, check_existing=True)
        tn.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = 0.90
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    if orm_path and os.path.exists(orm_path):
        to = nt.nodes.new("ShaderNodeTexImage")
        to.image = bpy.data.images.load(orm_path, check_existing=True)
        to.image.colorspace_settings.name = "Non-Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(to.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        if metal > 0.05:
            nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    return mat


mat_skin = make_pbr_mat("Mat_NordSkin", skin_alb_path, skin_nrm_path, None, rough=0.64, metal=0.0)
basemesh.data.materials.clear()
basemesh.data.materials.append(mat_skin)


# ------------------------------------------------------------------------------
# 3. Attach Mixamo Humanoid Rig BEFORE Eyes/Eyebrows/Hair (so MPFB2 auto-rigs!)
# ------------------------------------------------------------------------------
log("3/7 Adding MPFB2 Mixamo 52-bone Humanoid Rig (with all 30 finger bones)...")
rig = HumanService.add_builtin_rig(basemesh, "mixamo", import_weights=True)
rig.name = "Armature"


# ------------------------------------------------------------------------------
# 4. Equip High-Poly Steel-Blue Eyes (Cornea Dome Culled!), Masculine Brows & Wavy Nord Hair (short02)
# ------------------------------------------------------------------------------
log("4/7 Equipping realistic steel-blue eyes, masculine eyebrow012, teeth & rugged Nord hair (short02)...")
mpfb_data = LocationService.get_mpfb_data()

eye_obj = HumanService.add_mhclo_asset(
    os.path.join(mpfb_data, "eyes", "high-poly", "high-poly.mhclo"),
    basemesh, asset_type="Eyes", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True
)
eye_tex = os.path.join(mpfb_data, "eyes", "materials", "blue_eye.png")
if eye_obj:
    eye_obj.name = "Nord_Eyes"
    # CRITICAL FIX: Remove MPFB2 high-poly outer transparent cornea dome faces (UV corner u>0.80 & v<0.20)
    # which otherwise turn opaque black in real-time glTF! Godot clearcoat=1.0 provides crisp wet cornea glint!
    bm_e = bmesh.new()
    bm_e.from_mesh(eye_obj.data)
    uv_e = bm_e.loops.layers.uv.active
    cornea_faces = []
    if uv_e:
        for f in bm_e.faces:
            uc = sum(l[uv_e].uv.x for l in f.loops) / len(f.loops)
            vc = sum(l[uv_e].uv.y for l in f.loops) / len(f.loops)
            if uc > 0.78 and vc < 0.22:
                cornea_faces.append(f)
    if cornea_faces:
        bmesh.ops.delete(bm_e, geom=cornea_faces, context="FACES")
        loose_e = [v for v in bm_e.verts if not v.link_faces]
        if loose_e:
            bmesh.ops.delete(bm_e, geom=loose_e, context="VERTS")
        bm_e.to_mesh(eye_obj.data)
    bm_e.free()
    log(f"  Culled {len(cornea_faces)} opaque cornea-shell faces -> crisp sclera & steel-blue iris visible!")
    mat_eye = make_pbr_mat("Mat_NordEyes", eye_tex, None, None, rough=0.05, metal=0.0)
    eye_obj.data.materials.clear()
    eye_obj.data.materials.append(mat_eye)

brow_obj = HumanService.add_mhclo_asset(
    os.path.join(mpfb_data, "eyebrows", "eyebrow012", "eyebrow012.mhclo"),
    basemesh, asset_type="Eyebrows", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True
)
if brow_obj:
    brow_obj.name = "Nord_Eyebrows"
    b_tex = os.path.join(mpfb_data, "eyebrows", "eyebrow012", "eyebrow012.png")
    mat_brow = make_pbr_mat("Mat_NordEyebrows", b_tex, None, None, rough=0.86, metal=0.0, alpha_mode="BLEND")
    brow_obj.data.materials.clear()
    brow_obj.data.materials.append(mat_brow)

teeth_obj = HumanService.add_mhclo_asset(
    os.path.join(mpfb_data, "teeth", "teeth_base", "teeth_base.mhclo"),
    basemesh, asset_type="Teeth", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True
)
if teeth_obj:
    bpy.data.objects.remove(teeth_obj,do_unlink=True)
    teeth_obj = None

# Rugged wavy masculine Skyrim Nord hair ("short02" — includes real hair strand normal map!)
hair_dir = os.path.join(mpfb_data, "hair", "short02")
hair_obj = HumanService.add_mhclo_asset(
    os.path.join(hair_dir, "short02.mhclo"),
    basemesh, asset_type="Hair", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True
)
if hair_obj:
    hair_obj.name = "Nord_Hair"
    h_tex = os.path.join(hair_dir, "short02_diffuse.png")
    h_nrm = os.path.join(hair_dir, "short02_normal.png")
    mat_hair = make_pbr_mat("Mat_NordHair", h_tex, h_nrm, None, rough=0.72, metal=0.0, alpha_mode="BLEND")
    hair_obj.data.materials.clear()
    hair_obj.data.materials.append(mat_hair)
log("Equipped crisp steel-blue eyes, masculine eyebrow012, teeth & wavy Nord hair short02 (+ normal map)!")


# ------------------------------------------------------------------------------
# 5. Strip HelperGeometry & Tailor Heroic Skyrim Steel/Leather/Cloth Modular Armor!
# ------------------------------------------------------------------------------
log("5/7 Stripping MPFB2 helper cages & tailoring heroic Skyrim Nord armor pieces...")

for mod in list(basemesh.modifiers):
    if mod.type == "MASK":
        basemesh.modifiers.remove(mod)

bm_clean = bmesh.new()
bm_clean.from_mesh(basemesh.data)
bm_clean.verts.ensure_lookup_table()
non_body_verts = [v for v in bm_clean.verts if v.index not in body_vert_set]
if non_body_verts:
    bmesh.ops.delete(bm_clean, geom=non_body_verts, context="VERTS")
bm_clean.to_mesh(basemesh.data)
bm_clean.free()

# Purge ALL non-Mixamo vertex groups from basemesh FIRST so zero helper groups ever pollute armor or skin!
valid_bone_names = {b.name for b in rig.data.bones}
for vg in list(basemesh.vertex_groups):
    if vg.name not in valid_bone_names:
        basemesh.vertex_groups.remove(vg)

# Cache exact bone spans
bone_span = {}
for b in rig.data.bones:
    h = rig.matrix_world @ b.head_local
    t = rig.matrix_world @ b.tail_local
    vec = t - h
    ln = max(1e-5, vec.length)
    bone_span[b.name] = (h, t, vec / ln, ln)


def ensure_clean_skin_weights(obj):
    """Guarantee EVERY single vertex has strictly normalized non-zero weights on valid Mixamo bones (ZERO floor spikes!)."""
    # Remove any non-bone groups first
    for vg in list(obj.vertex_groups):
        if vg.name not in valid_bone_names:
            obj.vertex_groups.remove(vg)
    # Build bone midpoint list for nearest-bone fallback
    bone_mids = []
    for bn, (h, t, _, _) in bone_span.items():
        if not any(tag in bn for tag in ("HandIndex", "HandMiddle", "HandRing", "HandPinky", "HandThumb")):
            bone_mids.append((bn, 0.5 * (h + t)))

    fixed = 0
    for v in obj.data.vertices:
        tot = sum(g.weight for g in v.groups)
        if tot < 0.01:
            # Find nearest valid bone midpoint and assign weight 1.0!
            best_bn = min(bone_mids, key=lambda item: (v.co - item[1]).length_squared)[0]
            vg = obj.vertex_groups.get(best_bn) or obj.vertex_groups.new(name=best_bn)
            vg.add([v.index], 1.0, "REPLACE")
            fixed += 1
        elif abs(tot - 1.0) > 0.005:
            inv = 1.0 / tot
            for g in v.groups:
                g.weight *= inv
    return fixed


fixed_body = ensure_clean_skin_weights(basemesh)
log(f"Clean real body mesh: {len(basemesh.data.vertices)} verts (repaired {fixed_body} unweighted verts -> 0 floor spikes!)")

mixamo_vg_map = {vg.index: vg.name for vg in basemesh.vertex_groups}
vert_dom_bone = {}
vert_bone_weights = {}
for v in basemesh.data.vertices:
    best_b, best_w = "", 0.0
    bw = {}
    for g in v.groups:
        bn = mixamo_vg_map.get(g.group)
        if bn and g.weight > 0.01:
            bw[bn] = g.weight
            if g.weight > best_w:
                best_w = g.weight
                best_b = bn
    vert_dom_bone[v.index] = best_b
    vert_bone_weights[v.index] = bw


def bone_frac(pt, bname):
    if bname not in bone_span:
        return 0.5
    h, _, d, ln = bone_span[bname]
    return (pt - h).dot(d) / ln


def face_weight_sum(poly, bone_names):
    tot = 0.0
    for vid in poly.vertices:
        bw = vert_bone_weights.get(vid, {})
        for bn in bone_names:
            tot += bw.get(bn, 0.0)
    return tot / max(1, len(poly.vertices))


def face_dom_bone(poly):
    counts = {}
    for vid in poly.vertices:
        bn = vert_dom_bone.get(vid, "")
        counts[bn] = counts.get(bn, 0) + 1
    return max(counts.items(), key=lambda kv: kv[1])[0]


mat_gambeson = make_pbr_mat(
    "Mat_NordGambeson",
    os.path.join(TEX_DIR, "gambeson_cloth_albedo.jpg"),
    os.path.join(TEX_DIR, "gambeson_cloth_normal.jpg"),
    None, rough=0.90, metal=0.0
)
mat_trousers = make_pbr_mat(
    "Mat_NordTrousers",
    os.path.join(TEX_DIR, "gambeson_cloth_albedo.jpg"),
    os.path.join(TEX_DIR, "gambeson_cloth_normal.jpg"),
    None, rough=0.94, metal=0.0
)
mat_steel = make_pbr_mat(
    "Mat_NordSteel",
    os.path.join(TEX_DIR, "armor_steel_albedo.jpg"),
    os.path.join(TEX_DIR, "armor_steel_normal.jpg"),
    os.path.join(TEX_DIR, "armor_steel_orm.jpg"),
    rough=0.34, metal=0.90
)
mat_leather = make_pbr_mat(
    "Mat_NordLeather",
    os.path.join(TEX_DIR, "archer_leather_albedo.jpg"),
    os.path.join(TEX_DIR, "archer_leather_normal.jpg"),
    None, rough=0.72, metal=0.0
)
mat_collar = make_pbr_mat(
    "Mat_NordCollarFur",
    os.path.join(TEX_DIR, "archer_leather_albedo.jpg"),
    os.path.join(TEX_DIR, "gambeson_cloth_normal.jpg"),
    None, rough=0.88, metal=0.0
)
mat_brass = make_pbr_mat(
    "Mat_NordBrass",
    os.path.join(TEX_DIR, "armor_steel_albedo.jpg"),
    os.path.join(TEX_DIR, "armor_steel_normal.jpg"),
    os.path.join(TEX_DIR, "armor_steel_orm.jpg"),
    rough=0.28, metal=0.95
)


def extract_weighted_shell(name, keep_face_fn, displace_m, thickness_m, mat, uv_scale=2.4, smooth_iters=3, boundary_smooth=6, flare_fn=None):
    dup = basemesh.copy()
    dup.data = basemesh.data.copy()
    dup.name = name
    bpy.context.collection.objects.link(dup)

    keep_indices = {poly.index for poly in basemesh.data.polygons if keep_face_fn(poly)}

    bm = bmesh.new()
    bm.from_mesh(dup.data)
    bm.faces.ensure_lookup_table()
    to_del = [f for i, f in enumerate(bm.faces) if i not in keep_indices]
    bmesh.ops.delete(bm, geom=to_del, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.normal_update()

    # Smooth open boundary loops so collars, sleeve cuffs & hems are sleek clean curves (ZERO jagged teeth!)
    if boundary_smooth > 0:
        bverts = [v for v in bm.verts if v.is_boundary]
        if bverts:
            for _ in range(boundary_smooth):
                bmesh.ops.smooth_vert(bm, verts=bverts, factor=0.55, use_axis_x=True, use_axis_y=True, use_axis_z=True)

    bm.normal_update()
    for v in bm.verts:
        extra = flare_fn(v.co) if flare_fn else 0.0
        v.co += v.normal * (displace_m + extra)
    for _ in range(smooth_iters):
        bmesh.ops.smooth_vert(bm, verts=bm.verts[:], factor=0.40, use_axis_x=True, use_axis_y=True, use_axis_z=True)

    uv_lay = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_lay].uv = (co.x * uv_scale, co.y * uv_scale)
            elif ax >= ay:
                loop[uv_lay].uv = (co.y * uv_scale, co.z * uv_scale)
            else:
                loop[uv_lay].uv = (co.x * uv_scale, co.z * uv_scale)
    bm.to_mesh(dup.data)
    bm.free()

    for p in dup.data.polygons:
        p.use_smooth = True
    for m in list(dup.modifiers):
        if m.type == "ARMATURE":
            dup.modifiers.remove(m)
    if thickness_m > 0.0005 and len(dup.data.polygons) > 0:
        sol = dup.modifiers.new("Solidify", "SOLIDIFY")
        sol.thickness = thickness_m
        sol.offset = 1.0
        # NEVER enable use_even_offset=True on organic shells — sharp corners divide by sin(a/2) and spike to 25m!
        sol.use_even_offset = False
        sol.use_rim = True
        bpy.context.view_layer.objects.active = dup
        bpy.ops.object.modifier_apply(modifier=sol.name)

    ensure_clean_skin_weights(dup)
    dup.data.materials.clear()
    dup.data.materials.append(mat)
    dup.parent = rig
    am = dup.modifiers.new("Armature", "ARMATURE")
    am.object = rig
    log(f"  Tailored {name:22s}: {len(dup.data.polygons)} faces")
    return dup


neck_head_z = bone_span["mixamorig:Neck"][0].z
hips_z = bone_span["mixamorig:Hips"][0].z
waist_z = bone_span["mixamorig:Spine"][0].z
lleg_y = 0.5 * (bone_span["mixamorig:LeftLeg"][0].y + bone_span["mixamorig:LeftLeg"][1].y)

TORSO_BONES = {"mixamorig:Hips", "mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2"}
ARM_BONES = {"mixamorig:LeftShoulder", "mixamorig:RightShoulder", "mixamorig:LeftArm", "mixamorig:RightArm", "mixamorig:LeftForeArm", "mixamorig:RightForeArm"}
HAND_BONES = {bn for bn in bone_span if "Hand" in bn}
HEAD_NECK_BONES = {"mixamorig:Head", "mixamorig:Neck"}

# A. Padded Nordic Gambeson Tunic + Flared Mid-Thigh Surcoat Skirt (replaces skin-tight groin look!)
extract_weighted_shell(
    "Nord_Gambeson",
    lambda p: (
        (face_dom_bone(p) in TORSO_BONES or face_dom_bone(p) in ARM_BONES or
         (face_dom_bone(p) in {"mixamorig:LeftUpLeg", "mixamorig:RightUpLeg"} and p.center.z >= hips_z - 0.30))
        and p.center.z <= neck_head_z - 0.015
        and face_weight_sum(p, HAND_BONES) < 0.22
        and not (face_dom_bone(p) == "mixamorig:LeftForeArm" and bone_frac(p.center, "mixamorig:LeftForeArm") > 0.90)
        and not (face_dom_bone(p) == "mixamorig:RightForeArm" and bone_frac(p.center, "mixamorig:RightForeArm") > 0.90)
    ),
    displace_m=0.011, thickness_m=0.006, mat=mat_gambeson, uv_scale=2.8,
    flare_fn=lambda co: max(0.0, (hips_z - co.z) * 0.095)
)

# B. Heavy Matte Wool Trousers (relaxed medieval combat trousers, NOT shiny yoga pants!)
extract_weighted_shell(
    "Nord_Trousers",
    lambda p: (
        face_dom_bone(p) in {"mixamorig:Hips", "mixamorig:LeftUpLeg", "mixamorig:RightUpLeg"}
        or (face_dom_bone(p) == "mixamorig:LeftLeg" and bone_frac(p.center, "mixamorig:LeftLeg") < 0.48)
        or (face_dom_bone(p) == "mixamorig:RightLeg" and bone_frac(p.center, "mixamorig:RightLeg") < 0.48)
    ),
    displace_m=0.014, thickness_m=0.005, mat=mat_trousers, uv_scale=2.6
)

# C. Sculpted Skyrim Nordic Fur/Leather Collar Mantle (smoothly frames the neck with ZERO sawtooth!)
extract_weighted_shell(
    "Nord_CollarMantle",
    lambda p: (
        p.center.z <= neck_head_z + 0.005
        and p.center.z >= neck_head_z - 0.105
        and abs(p.center.x) <= 0.215
    ),
    displace_m=0.025, thickness_m=0.014, mat=mat_collar, uv_scale=3.4, smooth_iters=5, boundary_smooth=10
)

# D. Forged 2K Steel Nordic Cuirass (chest & back plate with sleek smoothed rim!)
extract_weighted_shell(
    "Nord_SteelCuirass",
    lambda p: (
        face_dom_bone(p) in {"mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2", "mixamorig:LeftShoulder", "mixamorig:RightShoulder"}
        and face_weight_sum(p, {"mixamorig:LeftArm", "mixamorig:RightArm"}) < 0.28
        and p.center.z >= waist_z - 0.04
        and p.center.z <= neck_head_z - 0.045
        and abs(p.center.x) <= 0.24
    ),
    displace_m=0.022, thickness_m=0.009, mat=mat_steel, uv_scale=2.2, smooth_iters=4, boundary_smooth=8
)

# E. Forged Steel Layered Pauldrons (bold Skyrim shoulder armor!)
extract_weighted_shell(
    "Nord_SteelPauldrons",
    lambda p: (
        (face_dom_bone(p) == "mixamorig:LeftArm" and bone_frac(p.center, "mixamorig:LeftArm") <= 0.48)
        or (face_dom_bone(p) == "mixamorig:RightArm" and bone_frac(p.center, "mixamorig:RightArm") <= 0.48)
        or (face_dom_bone(p) in {"mixamorig:LeftShoulder", "mixamorig:RightShoulder"} and abs(p.center.x) >= 0.145)
    ),
    displace_m=0.028, thickness_m=0.010, mat=mat_steel, uv_scale=2.6, smooth_iters=4, boundary_smooth=8
)

# F. Riveted Steel Forearm Vambraces
extract_weighted_shell(
    "Nord_SteelVambraces",
    lambda p: (
        (face_dom_bone(p) == "mixamorig:LeftForeArm" and 0.16 <= bone_frac(p.center, "mixamorig:LeftForeArm") <= 0.86)
        or (face_dom_bone(p) == "mixamorig:RightForeArm" and 0.16 <= bone_frac(p.center, "mixamorig:RightForeArm") <= 0.86)
    ),
    displace_m=0.018, thickness_m=0.007, mat=mat_steel, uv_scale=3.2, boundary_smooth=6
)

# G. Heavy Studded Leather War-Belt + Armored Leather Tasset Flaps over Hips!
extract_weighted_shell(
    "Nord_WarBelt",
    lambda p: (
        face_dom_bone(p) in {"mixamorig:Hips", "mixamorig:Spine", "mixamorig:Spine1"}
        and abs(p.center.z - (waist_z - 0.02)) <= 0.056
    ),
    displace_m=0.030, thickness_m=0.010, mat=mat_leather, uv_scale=3.0, boundary_smooth=6
)
extract_weighted_shell(
    "Nord_LeatherTassets",
    lambda p: (
        face_dom_bone(p) in {"mixamorig:Hips", "mixamorig:LeftUpLeg", "mixamorig:RightUpLeg"}
        and p.center.z <= waist_z - 0.05
        and p.center.z >= hips_z - 0.24
        and abs(p.center.x) >= 0.075
    ),
    displace_m=0.026, thickness_m=0.008, mat=mat_leather, uv_scale=3.0, boundary_smooth=8,
    flare_fn=lambda co: max(0.0, (waist_z - co.z) * 0.07)
)

# H. Embossed Brass Belt Buckle
extract_weighted_shell(
    "Nord_BeltBuckle",
    lambda p: (
        face_dom_bone(p) in {"mixamorig:Hips", "mixamorig:Spine", "mixamorig:Spine1"}
        and abs(p.center.z - (waist_z - 0.02)) <= 0.044
        and abs(p.center.x) <= 0.056
        and p.center.y < -0.05
    ),
    displace_m=0.042, thickness_m=0.008, mat=mat_brass, uv_scale=4.0, boundary_smooth=4
)

# I. Rugged Leather Boots + Forged Steel Shin Greaves
extract_weighted_shell(
    "Nord_LeatherBoots",
    lambda p: (
        face_dom_bone(p) in {"mixamorig:LeftFoot", "mixamorig:RightFoot", "mixamorig:LeftToeBase", "mixamorig:RightToeBase"}
        or (face_dom_bone(p) == "mixamorig:LeftLeg" and bone_frac(p.center, "mixamorig:LeftLeg") >= 0.20)
        or (face_dom_bone(p) == "mixamorig:RightLeg" and bone_frac(p.center, "mixamorig:RightLeg") >= 0.20)
    ),
    displace_m=0.016, thickness_m=0.007, mat=mat_leather, uv_scale=2.6, boundary_smooth=6
)
extract_weighted_shell(
    "Nord_SteelGreaves",
    lambda p: (
        (
            (face_dom_bone(p) == "mixamorig:LeftLeg" and 0.14 <= bone_frac(p.center, "mixamorig:LeftLeg") <= 0.84)
            or (face_dom_bone(p) == "mixamorig:RightLeg" and 0.14 <= bone_frac(p.center, "mixamorig:RightLeg") <= 0.84)
        )
        and p.center.y < lleg_y + 0.025
    ),
    displace_m=0.024, thickness_m=0.007, mat=mat_steel, uv_scale=3.0, boundary_smooth=6
)

# Cull covered torso/leg under-skin; keep 100% crisp Head, Neck, Collar, Both Hands & Wrists!
keep_skin_idx = set()
for poly in basemesh.data.polygons:
    db = face_dom_bone(poly)
    keep = (
        db in HEAD_NECK_BONES
        or poly.center.z >= neck_head_z - 0.06
        or db in HAND_BONES
        or face_weight_sum(poly, HAND_BONES) > 0.08
        or (db == "mixamorig:LeftForeArm" and bone_frac(poly.center, "mixamorig:LeftForeArm") >= 0.78)
        or (db == "mixamorig:RightForeArm" and bone_frac(poly.center, "mixamorig:RightForeArm") >= 0.78)
    )
    if keep:
        keep_skin_idx.add(poly.index)

bm_body = bmesh.new()
bm_body.from_mesh(basemesh.data)
bm_body.faces.ensure_lookup_table()
covered = [f for i, f in enumerate(bm_body.faces) if i not in keep_skin_idx]
bmesh.ops.delete(bm_body, geom=covered, context="FACES")
loose_b = [v for v in bm_body.verts if not v.link_faces]
if loose_b:
    bmesh.ops.delete(bm_body, geom=loose_b, context="VERTS")
bm_body.to_mesh(basemesh.data)
bm_body.free()

# Guarantee clean weights on Eyes, Eyebrows, Hair, Teeth too!
for extra_o in [eye_obj, brow_obj, teeth_obj, hair_obj]:
    if extra_o:
        ensure_clean_skin_weights(extra_o)


# ------------------------------------------------------------------------------
# 6. Rename Mixamo Bones to Project Standard
# ------------------------------------------------------------------------------
log("6/7 Standardizing bone names...")
BONE_RENAME = {
    "mixamorig:Hips": "Hips",
    "mixamorig:Spine": "Spine02",
    "mixamorig:Spine1": "Spine01",
    "mixamorig:Spine2": "Spine",
    "mixamorig:Neck": "neck",
    "mixamorig:Head": "Head",
}
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for eb in rig.data.edit_bones:
    if eb.name in BONE_RENAME:
        eb.name = BONE_RENAME[eb.name]
    elif eb.name.startswith("mixamorig:"):
        eb.name = eb.name.replace("mixamorig:", "")
bpy.ops.object.mode_set(mode="OBJECT")
assert loaded_t == 15 and len(rig.data.bones) == 52
bpy.ops.wm.save_as_mainfile(filepath=str(STAGE / "body52.blend"), compress=True)
print("NORD_BODY_OK", bpy.app.version)
