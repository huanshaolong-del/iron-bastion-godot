"""Iron Bastion 3D — Blender 5.2 LTS + MPFB 2.0.18 Multi-Archetype Warrior Factory.
Builds 3 brand-new distinct Skyrim/Bannerlord-grade Nord52 warriors alongside 'vanguard':
  1. ranger  (苍林游侠): Lean agile archer, clean-shaven scarred hunter face, green eyes,
                         swept short04 hair, forest-green cloth cowl, studded leather brigandine,
                         asymmetrical left bow-arm pauldron & hunting boots.
  2. raider  (破盾狂战): Towering muscular scarred berserker, indigo woad eye warpaint, ice eyes,
                         blonde warrior top-knot + braided/forked blonde beard, heavy asymmetrical
                         spiked iron pauldron, blackened leather/iron war-harness & wolf pelt.
  3. captain (铁壁百夫长): Tall silver-haired veteran officer, weathered noble face, deep-blue eyes,
                          trimmed salt-and-pepper beard, bright silver-steel & gold royal cuirass,
                          sculpted steel gorget, triple-tiered pauldrons & crimson gold-trimmed surcoat.
All archetypes share the exact 52-bone rig, Blink morph target, VRAM-compressed external textures,
and the Option A 21-clip CMU + torso-driven combat motion library!
"""
import os
import sys
import math
import random
from math import sin, cos, pi
from pathlib import Path

import bpy
import bmesh
import numpy as np
import addon_utils
from mathutils import Vector

assert bpy.app.version[:2] == (5, 2), "Iron Bastion requires Blender 5.2 LTS"

HERE = Path(__file__).resolve().parent
PROJECT_ROOT = HERE.parents[1]
TEX_DIR = str(PROJECT_ROOT / "assets" / "textures")
STAGE = Path(os.environ.get("NORD_STAGE", r"D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52"))
ROSTER_STAGE = STAGE / "roster"
ROSTER_STAGE.mkdir(parents=True, exist_ok=True)

sys.dont_write_bytecode = True
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
import motion as nord_motion


def log(msg):
    print(f"[ROSTER52] {msg}", flush=True)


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


def tint(c, t):
    return tuple(x * t for x in c)


def world_pt(p):
    return Vector((p[0], -p[2], p[1]))


def local_pt(p):
    return Vector((p.x, p.z, -p.y))


class DetailMesh:
    """Modular sculpted medieval armor/beard/cowl builder (character-space X=left, Y=up, Z=forward)."""
    def __init__(self, name, rough, metal, rig, rng):
        self.v, self.f, self.b, self.c = [], [], [], []
        self.coords = []
        self.name, self.rough, self.metal = name, rough, metal
        self.rig, self.rng = rig, rng

    def ring(self, pts, bone, color, prev=None):
        r = len(self.v)
        for j, p in enumerate(pts):
            self.coords.append((j / len(pts), 0.0 if prev is None else self.coords[prev][1] + 0.333))
            self.v.append(world_pt(p))
            self.b.append(bone)
            self.c.append((*color, 1.0))
        if prev is not None:
            for i in range(len(pts)):
                j = (i + 1) % len(pts)
                self.f.append((prev + i, prev + j, r + j, r + i))
        return r

    def band(self, bone, c, layers, n=28):
        last = None
        for x, y, z, rx, rz in layers:
            last = self.ring(
                [(x + rx * sin(i * 2 * pi / n), y, z + rz * cos(i * 2 * pi / n)) for i in range(n)],
                bone, c, last
            )

    def stud(self, bone, p, rad, c):
        x, y, z = p
        self.band(bone, c, [(x, y + h * rad, z, rad * w, rad * w) for h, w in ((-1, .05), (-.6, .82), (.22, 1), (.82, .56), (1, .04))], 7)

    def spike(self, bone, p, direction, length, base_r, c):
        p0 = Vector(p)
        d = Vector(direction).normalized()
        self.cord(bone, c, [p0, p0 + d * (length * 0.45), p0 + d * (length * 0.85), p0 + d * length], [base_r, base_r * 0.62, base_r * 0.22, base_r * 0.04], 6)

    def cord(self, bone, c, path, radii, n=6):
        path = list(map(Vector, path))
        last = None
        normal = Vector((0, 0, 1))
        for i, (pt, r) in enumerate(zip(path, radii)):
            t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            if abs(t.dot(normal)) > 0.985:
                normal = Vector((1, 0, 0))
            a = t.cross(normal).normalized()
            normal = a.cross(t).normalized()
            last = self.ring([pt + r * (a * sin(j * 2 * pi / n) + normal * cos(j * 2 * pi / n)) for j in range(n)], bone, c, last)

    def ribbon(self, bone, c, path, radii):
        start = len(self.v)
        angle = math.atan2(path[0][0], path[0][2]) + self.rng.uniform(-0.22, 0.22)
        side = Vector((cos(angle), 0.0, -sin(angle)))
        for row, (pt, r) in enumerate(zip(path, radii)):
            t = row / max(1, len(path) - 1)
            for j in range(3):
                self.coords.append((0.5 * j, t))
                self.v.append(world_pt(Vector(pt) + side * ((j - 1) * r) + Vector((0, 0, r * 0.16 * (j % 2)))))
                self.b.append(bone)
                self.c.append((*tint(c, 0.72 + t * 0.56), 1.0))
                if j > 0 and row > 0:
                    a = start + row * 3 + j
                    self.f.append((a - 4, a - 1, a, a - 3))

    def finish(self, hips_z):
        if not self.f:
            return None
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.v, [], self.f)
        mesh.update()
        col = mesh.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
        for i, x in enumerate(self.c):
            col.data[i].color = x
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        mat = bpy.data.materials.new(self.name)
        mat.diffuse_color = (1, 1, 1, 1)
        mat.roughness = self.rough
        mat.metallic = self.metal
        mat.use_nodes = True
        nt = mat.node_tree
        v = nt.nodes.new('ShaderNodeVertexColor')
        v.layer_name = 'Col'
        bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
        bsdf.inputs['Roughness'].default_value = self.rough
        bsdf.inputs['Metallic'].default_value = self.metal
        nt.links.new(v.outputs['Color'], bsdf.inputs['Base Color'])
        mesh.materials.append(mat)
        for face in mesh.polygons:
            face.use_smooth = True
        for b in sorted(set(self.b)):
            assert self.rig.data.bones.get(b), f"Missing bone {b}"
            obj.vertex_groups.new(name=b).add([i for i, k in enumerate(self.b) if k == b], 1.0, "REPLACE")
        if 'Hips' in obj.vertex_groups:
            hip = obj.vertex_groups['Hips']
            thigh = [obj.vertex_groups.new(name=side + 'UpLeg') for side in ('Right', 'Left')]
            for i, bone in enumerate(self.b):
                if bone != 'Hips' or self.v[i].z > hips_z + 0.01:
                    continue
                weight = min(0.97, max(0.0, (hips_z + 0.01 - self.v[i].z) / 0.195))
                thigh[int(self.v[i].x > 0.0)].add([i], weight, 'REPLACE')
                hip.add([i], 1.0 - weight, 'REPLACE')
        obj.parent = self.rig
        obj.modifiers.new("Skin", "ARMATURE").object = self.rig
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        uv = mesh.uv_layers.new(name='DetailUV')
        for poly in mesh.polygons:
            coords = [self.coords[mesh.loops[li].vertex_index] for li in poly.loop_indices]
            wrap = max(v[0] for v in coords) - min(v[0] for v in coords) > 0.5
            for li, (u, v_c) in zip(poly.loop_indices, coords):
                uv.data[li].uv = (u + float(wrap and u == 0), v_c)
        log(f"    Detail {self.name:20s}: {len(mesh.polygons)} faces")
        return obj


ARCHETYPES = {
    "ranger": {
        "seed": 3101,
        "macro": {"gender": 1.0, "age": 0.38, "muscle": 0.68, "weight": 0.45, "height": 0.54, "proportions": 0.56},
        "skin_src": ("middleage_caucasian_male", "middleage_lightskinned_male_diffuse.png"),
        "skin_grade": (0.80, 0.72, 0.65),
        "stubble_strength": 0.24,
        "stubble_col": (0.24, 0.17, 0.12),
        "warpaint": "hunter_smudge",
        "scar": "brow_nick",
        "eye_tex": "green_eye.png",
        "brow": ("eyebrow012", "eyebrow012.mhclo", "eyebrow012.png"),
        "hair": ("short02", "short02.mhclo", "short02_diffuse.png", "short02_normal.png"),
        "face_targets": [
            ("head/head-fat-decr.target.gz", 0.52),
            ("chin/chin-bones-incr.target.gz", 0.38),
            ("chin/chin-prominent-incr.target.gz", 0.28),
            ("eyebrows/eyebrows-trans-forward.target.gz", 0.36),
            ("eyebrows/eyebrows-trans-down.target.gz", 0.28),
            ("cheek/l-cheek-bones-incr.target.gz", 0.56),
            ("cheek/r-cheek-bones-incr.target.gz", 0.56),
            ("eyes/l-eye-push1-in.target.gz", 0.18),
            ("eyes/r-eye-push1-in.target.gz", 0.18),
        ],
    },
    "raider": {
        "seed": 7702,
        "macro": {"gender": 1.0, "age": 0.74, "muscle": 0.96, "weight": 0.66, "height": 0.70, "proportions": 0.66},
        "skin_src": ("middleage_caucasian_male", "middleage_lightskinned_male_diffuse.png"),
        "skin_grade": (0.76, 0.65, 0.58),
        "stubble_strength": 0.52,
        "stubble_col": (0.34, 0.28, 0.19),
        "warpaint": "indigo_band",
        "scar": "nose_slash",
        "eye_tex": "ice_eye.png",
        "brow": ("eyebrow012", "eyebrow012.mhclo", "eyebrow012.png"),
        "hair": ("rehmanpolanski_hair_bun_brown", "rehmanpolanski_hair_bun_brown.mhclo", "Hair_bun_brown.png", None),
        "face_targets": [
            ("head/head-square.target.gz", 0.68),
            ("head/head-fat-decr.target.gz", 0.30),
            ("chin/chin-bones-incr.target.gz", 0.72),
            ("chin/chin-width-incr.target.gz", 0.62),
            ("chin/chin-prominent-incr.target.gz", 0.48),
            ("eyebrows/eyebrows-trans-forward.target.gz", 0.64),
            ("eyebrows/eyebrows-trans-down.target.gz", 0.44),
            ("eyebrows/eyebrows-angle-down.target.gz", 0.42),
            ("cheek/l-cheek-bones-incr.target.gz", 0.50),
            ("cheek/r-cheek-bones-incr.target.gz", 0.50),
            ("eyes/l-eye-bag-incr.target.gz", 0.36),
            ("eyes/r-eye-bag-incr.target.gz", 0.36),
        ],
    },
    "captain": {
        "seed": 9903,
        "macro": {"gender": 1.0, "age": 0.78, "muscle": 0.80, "weight": 0.54, "height": 0.66, "proportions": 0.64},
        "skin_src": ("old_caucasian_male", "old_lightskinned_male_diffuse.png"),
        "skin_grade": (0.78, 0.70, 0.63),
        "stubble_strength": 0.34,
        "stubble_col": (0.38, 0.37, 0.36),
        "warpaint": "none",
        "scar": "cheek_veteran",
        "eye_tex": "deepblue_eye.png",
        "brow": ("eyebrow012", "eyebrow012.mhclo", "eyebrow012.png"),
        "hair": ("short02", "short02.mhclo", "short02_diffuse.png", "short02_normal.png"),
        "face_targets": [
            ("head/head-square.target.gz", 0.42),
            ("head/head-fat-decr.target.gz", 0.46),
            ("chin/chin-bones-incr.target.gz", 0.52),
            ("chin/chin-width-incr.target.gz", 0.34),
            ("chin/chin-prominent-incr.target.gz", 0.42),
            ("chin/chin-cleft-incr.target.gz", 0.32),
            ("eyebrows/eyebrows-trans-forward.target.gz", 0.44),
            ("eyebrows/eyebrows-trans-down.target.gz", 0.28),
            ("eyebrows/eyebrows-angle-down.target.gz", 0.22),
            ("cheek/l-cheek-bones-incr.target.gz", 0.54),
            ("cheek/r-cheek-bones-incr.target.gz", 0.54),
            ("eyes/l-eye-bag-incr.target.gz", 0.34),
            ("eyes/r-eye-bag-incr.target.gz", 0.34),
        ],
    },
}


def build_archetype(arch_id):
    cfg = ARCHETYPES[arch_id]
    rng = random.Random(cfg["seed"])
    log(f"================ BUILDING ARCHETYPE: {arch_id.upper()} ================")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.locationservice import LocationService
    from bl_ext.user_default.mpfb.services.targetservice import TargetService

    macro = TargetService.get_default_macro_info_dict()
    for k, v in cfg["macro"].items():
        macro[k] = v
    macro["race"] = {"african": 0.0, "asian": 0.0, "caucasian": 1.0}

    basemesh = HumanService.create_human(
        mask_helpers=True, detailed_helpers=True, extra_vertex_groups=True,
        feet_on_ground=True, scale=0.1, macro_detail_dict=macro,
    )
    basemesh.name = "Nord_Body"

    targets_root = LocationService.get_mpfb_data("targets")
    for rel, w in cfg["face_targets"]:
        fp = os.path.join(targets_root, rel.replace("/", os.sep))
        if os.path.exists(fp):
            TargetService.load_target(basemesh, fp, weight=w)
    TargetService.bake_targets(basemesh)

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
    c_leye = vg_centroid(basemesh, "joint-l-eye")
    c_reye = vg_centroid(basemesh, "joint-r-eye")
    c_ut = vg_centroid(basemesh, "helper-upper-teeth")
    c_lt = vg_centroid(basemesh, "helper-lower-teeth")
    c_jaw = vg_centroid(basemesh, "joint-jaw")
    eye_z = 0.5 * (c_leye.z + c_reye.z) if (c_leye and c_reye) else (max_z - 0.115)
    mouth_z = 0.5 * (c_ut.z + c_lt.z) if (c_ut and c_lt) else (max_z - 0.168)
    chin_z = (c_jaw.z - 0.055) if c_jaw else (max_z - 0.225)
    face_front_y = c_leye.y if c_leye else -0.135
    eye_sep_x = abs(c_leye.x) if c_leye else 0.032
    log(f"  Height={max_z - min_z:.3f}m | eye_z={eye_z:.3f} mouth_z={mouth_z:.3f} chin_z={chin_z:.3f} face_y={face_front_y:.3f}")

    # 2. Craft bespoke 2K skin albedo + micro-pore normal map!
    skin_dir, skin_file = cfg["skin_src"]
    src_skin_png = os.path.join(LocationService.get_mpfb_data("skins"), skin_dir, skin_file)
    img_src = bpy.data.images.load(src_skin_png)
    w_img, h_img = img_src.size[0], img_src.size[1]
    px = np.array(img_src.pixels[:], dtype=np.float32).reshape((h_img, w_img, 4))

    uv_layer = basemesh.data.uv_layers.active.data
    stubble_mask = np.zeros((h_img, w_img), dtype=np.float32)
    scar_mask = np.zeros((h_img, w_img), dtype=np.float32)
    paint_mask = np.zeros((h_img, w_img), dtype=np.float32)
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
                # Stubble mask
                in_jaw = (v.z >= chin_z - 0.008 and v.z <= mouth_z + 0.012 and abs(v.x) <= 0.078 and v.y < face_front_y + 0.036)
                in_sideburn = (v.z >= mouth_z - 0.010 and v.z <= eye_z + 0.004 and abs(v.x) >= 0.056 and abs(v.x) <= 0.084 and v.y < face_front_y + 0.046)
                in_stache = (v.z >= mouth_z + 0.005 and v.z <= mouth_z + 0.019 and abs(v.x) <= 0.034 and v.y < face_front_y - 0.006)
                on_lips = (abs(v.z - mouth_z) < 0.012 and abs(v.x) < 0.032 and v.y < face_front_y - 0.001)
                if (in_jaw or in_sideburn or in_stache) and not on_lips:
                    r = 8
                    stubble_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 1.0

                # Archetype-specific scars!
                if cfg["scar"] == "brow_nick":
                    if v.x < -0.016 and v.x > -0.052 and v.z > eye_z - 0.006 and v.z < eye_z + 0.034 and v.y < face_front_y + 0.02:
                        if abs(v.x + 0.032 - 0.3 * (v.z - eye_z)) < 0.0036:
                            r = 3
                            scar_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 1.0
                elif cfg["scar"] == "nose_slash":
                    if abs(v.x) < 0.058 and v.z > mouth_z + 0.012 and v.z < eye_z + 0.022 and v.y < face_front_y + 0.022:
                        if abs((v.z - (eye_z - 0.020)) + 0.55 * v.x) < 0.0045:
                            r = 4
                            scar_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 1.0
                elif cfg["scar"] == "cheek_veteran":
                    if v.x > 0.020 and v.x < 0.068 and v.z > chin_z + 0.015 and v.z < eye_z - 0.010 and v.y < face_front_y + 0.025:
                        if abs((v.z - (mouth_z + 0.014)) - 0.65 * (v.x - 0.044)) < 0.0038:
                            r = 3
                            scar_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 1.0

                # Archetype-specific Skyrim warpaint!
                if cfg["warpaint"] == "indigo_band":
                    # Iconic Viking/Skyrim woad band across eyes, nose bridge & temples!
                    if abs(v.x) < 0.072 and v.z > eye_z - 0.024 and v.z < eye_z + 0.024 and v.y < face_front_y + 0.030:
                        r = 8
                        paint_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 0.85
                elif cfg["warpaint"] == "hunter_smudge":
                    # Subtle charcoal anti-glare hunter streaks under cheekbones
                    if abs(v.x) > 0.018 and abs(v.x) < 0.056 and v.z > eye_z - 0.028 and v.z < eye_z - 0.010 and v.y < face_front_y + 0.022:
                        r = 6
                        paint_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 0.50

                if abs(abs(v.x) - eye_sep_x) < 0.017 and abs(v.z - (eye_z + 0.005)) < 0.0045 and v.y < face_front_y + 0.015:
                    r = 4
                    lash_rim_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 0.85
                if abs(v.x) < 0.012 and v.z > eye_z + 0.008 and v.z < eye_z + 0.036 and v.y < face_front_y + 0.015:
                    if min(abs(v.x - 0.0045), abs(v.x + 0.0045)) < 0.0025:
                        r = 3
                        wrinkle_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 0.75
                if abs(v.x) < 0.058 and v.z > mouth_z + 0.016 and v.z < eye_z + 0.006 and v.y < face_front_y + 0.025:
                    r = 10
                    blush_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 0.55
                if abs(v.z - eye_z) < 0.020 and abs(v.x) > 0.015 and abs(v.x) < 0.052 and v.y < face_front_y + 0.022:
                    r = 7
                    brow_mask[max(0, vi - r):min(h_img, vi + r + 1), max(0, ui - r):min(w_img, ui + r + 1)] = 0.45

    stubble_soft = np.clip(blur_2d(stubble_mask, 3, 9), 0.0, 1.0)
    brow_soft = np.clip(blur_2d(brow_mask, 2, 8), 0.0, 1.0)
    scar_soft = np.clip(blur_2d(scar_mask, 2, 2), 0.0, 1.0)
    paint_soft = np.clip(blur_2d(paint_mask, 3, 7), 0.0, 1.0)
    lash_soft = np.clip(blur_2d(lash_rim_mask, 2, 3), 0.0, 1.0)
    wrinkle_soft = np.clip(blur_2d(wrinkle_mask, 2, 2), 0.0, 1.0)
    blush_soft = np.clip(blur_2d(blush_mask, 3, 14), 0.0, 1.0)

    np_rng = np.random.default_rng(cfg["seed"])
    grain = np_rng.normal(0.0, 1.0, (h_img, w_img)).astype(np.float32)
    mottle = blur_2d(np_rng.normal(0.0, 1.0, (h_img, w_img)).astype(np.float32), 2, 10)
    mottle_fine = blur_2d(np_rng.normal(0.0, 1.0, (h_img, w_img)).astype(np.float32), 1, 2)
    stubble_fine = np.clip(0.36 + 0.64 * np_rng.random((h_img, w_img)).astype(np.float32), 0.0, 1.0)
    stubble_dots = np.clip(stubble_fine * (0.68 + 0.32 * blur_2d(stubble_fine, 1, 1)), 0.0, 1.0)

    rgb = px[:, :, :3].copy()
    rgb = np.clip(rgb * np.array(cfg["skin_grade"], dtype=np.float32), 0.0, 1.0)
    rgb *= (1.0 + np.clip(mottle * 0.26 + mottle_fine * 0.14, -0.07, 0.07))[:, :, None]
    rgb[:, :, 0] = np.clip(rgb[:, :, 0] + blush_soft * 0.045, 0.0, 1.0)
    rgb[:, :, 1] = np.clip(rgb[:, :, 1] - blush_soft * 0.012, 0.0, 1.0)
    rgb[:, :, 2] = np.clip(rgb[:, :, 2] - blush_soft * 0.018, 0.0, 1.0)
    rgb *= (1.0 - brow_soft[:, :, None] * 0.14)
    rgb *= (1.0 - lash_soft[:, :, None] * 0.42)
    rgb *= (1.0 - wrinkle_soft[:, :, None] * 0.16)

    # Stubble
    st_col = np.array(cfg["stubble_col"], dtype=np.float32)
    st_w = (stubble_soft * stubble_dots * cfg["stubble_strength"])[:, :, None]
    rgb = rgb * (1.0 - st_w) + st_col[None, None, :] * st_w

    # Warpaint (with weathered organic blotchy wear so it looks hand-smeared in woad/ash!)
    if cfg["warpaint"] != "none":
        paint_wear = np.clip(0.70 + 0.35 * mottle + 0.20 * mottle_fine, 0.25, 1.0)
        if cfg["warpaint"] == "indigo_band":
            p_col = np.array([0.07, 0.11, 0.20], dtype=np.float32)
            pw = (paint_soft * paint_wear * 0.72)[:, :, None]
        else:
            p_col = np.array([0.12, 0.11, 0.10], dtype=np.float32)
            pw = (paint_soft * paint_wear * 0.48)[:, :, None]
        rgb = rgb * (1.0 - pw) + p_col[None, None, :] * pw

    # Scar
    scar_halo = np.clip(blur_2d(scar_soft, 2, 4) - scar_soft * 0.7, 0.0, 1.0)
    rgb *= (1.0 - scar_halo[:, :, None] * 0.25)
    scar_col = np.array([0.74, 0.50, 0.44], dtype=np.float32)
    sc_w = (scar_soft * 0.68)[:, :, None]
    rgb = rgb * (1.0 - sc_w) + scar_col[None, None, :] * sc_w

    px[:, :, :3] = np.clip(rgb, 0.0, 1.0)
    px[:, :, 3] = 1.0

    skin_alb_path = str(ROSTER_STAGE / f"{arch_id}_skin_albedo_2k.jpg")
    img_alb = bpy.data.images.new(f"{arch_id}_skin_albedo_2k", width=w_img, height=h_img, alpha=False)
    img_alb.pixels.foreach_set(px.ravel())
    img_alb.filepath_raw = skin_alb_path
    img_alb.file_format = "JPEG"
    bpy.context.scene.render.image_settings.quality = 94
    img_alb.save()

    height_map = (rgb[:, :, 0] * 0.4 + rgb[:, :, 1] * 0.4 + rgb[:, :, 2] * 0.2) * 0.52
    height_map += grain * (0.055 + 0.09 * stubble_soft) + mottle_fine * 0.08
    height_map -= scar_soft * 0.38 + wrinkle_soft * 0.24
    gx = np.roll(height_map, -1, axis=1) - np.roll(height_map, 1, axis=1)
    gy = np.roll(height_map, -1, axis=0) - np.roll(height_map, 1, axis=0)
    nx, ny, nz = -gx * 3.0, -gy * 3.0, np.ones_like(gx)
    inv_l = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    n_rgba = np.ones((h_img, w_img, 4), dtype=np.float32)
    n_rgba[:, :, 0] = np.clip((nx * inv_l) * 0.5 + 0.5, 0.0, 1.0)
    n_rgba[:, :, 1] = np.clip((ny * inv_l) * 0.5 + 0.5, 0.0, 1.0)
    n_rgba[:, :, 2] = np.clip((nz * inv_l) * 0.5 + 0.5, 0.0, 1.0)

    skin_nrm_path = str(ROSTER_STAGE / f"{arch_id}_skin_normal_2k.jpg")
    img_nrm = bpy.data.images.new(f"{arch_id}_skin_normal_2k", width=w_img, height=h_img, alpha=False)
    img_nrm.colorspace_settings.name = "Non-Color"
    img_nrm.pixels.foreach_set(n_rgba.ravel())
    img_nrm.filepath_raw = skin_nrm_path
    img_nrm.file_format = "JPEG"
    img_nrm.save()
    bpy.data.images.remove(img_alb)
    bpy.data.images.remove(img_nrm)
    bpy.data.images.remove(img_src)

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
            ti.image.name = Path(alb_path).stem
            nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
            if alpha_mode:
                nt.links.new(ti.outputs["Alpha"], bsdf.inputs["Alpha"])
                mat.blend_method = alpha_mode
        if nrm_path and os.path.exists(nrm_path):
            tn = nt.nodes.new("ShaderNodeTexImage")
            tn.image = bpy.data.images.load(nrm_path, check_existing=True)
            tn.image.name = Path(nrm_path).stem
            tn.image.colorspace_settings.name = "Non-Color"
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nm.inputs["Strength"].default_value = 0.90
            nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        if orm_path and os.path.exists(orm_path):
            to = nt.nodes.new("ShaderNodeTexImage")
            to.image = bpy.data.images.load(orm_path, check_existing=True)
            to.image.name = Path(orm_path).stem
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

    # 3. Attach Mixamo 52-bone rig BEFORE eyes/brows/hair
    rig = HumanService.add_builtin_rig(basemesh, "mixamo", import_weights=True)
    rig.name = "Armature"

    # 4. Equip high-poly eyes (cornea dome culled!), eyebrows, teeth & archetype hairstyle!
    mpfb_data = LocationService.get_mpfb_data()
    eye_obj = HumanService.add_mhclo_asset(
        os.path.join(mpfb_data, "eyes", "high-poly", "high-poly.mhclo"),
        basemesh, asset_type="Eyes", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True
    )
    if eye_obj:
        eye_obj.name = "Nord_Eyes"
        bm_e = bmesh.new()
        bm_e.from_mesh(eye_obj.data)
        uv_e = bm_e.loops.layers.uv.active
        cornea = [f for f in bm_e.faces if (sum(l[uv_e].uv.x for l in f.loops) / len(f.loops) > 0.78 and sum(l[uv_e].uv.y for l in f.loops) / len(f.loops) < 0.22)] if uv_e else []
        if cornea:
            bmesh.ops.delete(bm_e, geom=cornea, context="FACES")
            loose_e = [v for v in bm_e.verts if not v.link_faces]
            if loose_e:
                bmesh.ops.delete(bm_e, geom=loose_e, context="VERTS")
            bm_e.to_mesh(eye_obj.data)
        bm_e.free()
        eye_tex = os.path.join(mpfb_data, "eyes", "materials", cfg["eye_tex"])
        eye_obj.data.materials.clear()
        eye_obj.data.materials.append(make_pbr_mat("Mat_NordEyes", eye_tex, None, None, rough=0.05, metal=0.0))

    b_dir, b_mhclo, b_png = cfg["brow"]
    brow_obj = HumanService.add_mhclo_asset(
        os.path.join(mpfb_data, "eyebrows", b_dir, b_mhclo),
        basemesh, asset_type="Eyebrows", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True
    )
    if brow_obj:
        brow_obj.name = "Nord_Eyebrows"
        brow_obj.data.materials.clear()
        brow_obj.data.materials.append(make_pbr_mat("Mat_NordEyebrows", os.path.join(mpfb_data, "eyebrows", b_dir, b_png), None, None, rough=0.86, metal=0.0, alpha_mode="BLEND"))

    teeth_obj = HumanService.add_mhclo_asset(
        os.path.join(mpfb_data, "teeth", "teeth_base", "teeth_base.mhclo"),
        basemesh, asset_type="Teeth", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True
    )
    if teeth_obj:
        teeth_obj.name = "Nord_Teeth"

    h_dir, h_mhclo, h_png, h_nrm = cfg["hair"]
    hair_obj = HumanService.add_mhclo_asset(
        os.path.join(mpfb_data, "hair", h_dir, h_mhclo),
        basemesh, asset_type="Hair", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True
    )
    if hair_obj:
        hair_obj.name = "Nord_Hair"
        hair_obj.data.materials.clear()
        hair_diff_path = os.path.join(mpfb_data, "hair", h_dir, h_png)
        if arch_id == "captain":
            # Synthesize authentic grizzled iron-silver veteran commander hair from short02_diffuse.png!
            h_img = bpy.data.images.load(hair_diff_path, check_existing=False)
            hw, hh = h_img.size[0], h_img.size[1]
            hpx = np.array(h_img.pixels[:], dtype=np.float32).reshape((hh, hw, 4))
            lum = hpx[:, :, 0] * 0.299 + hpx[:, :, 1] * 0.587 + hpx[:, :, 2] * 0.114
            # Grizzled salt-and-pepper iron-silver veteran commander hair (natural contrast, not snow-white!)
            silver = np.clip(np.power(lum, 0.78) * 1.24 + 0.08, 0.0, 0.84)
            hpx[:, :, 0] = silver * 0.94
            hpx[:, :, 1] = silver * 0.95
            hpx[:, :, 2] = np.clip(silver * 1.00, 0.0, 0.88)
            sil_path = str(ROSTER_STAGE / "captain_hair_silver.png")
            s_img = bpy.data.images.new("captain_hair_silver", width=hw, height=hh, alpha=True)
            s_img.pixels = hpx.ravel().tolist()
            s_img.filepath_raw = sil_path
            s_img.file_format = "PNG"
            s_img.save()
            hair_diff_path = sil_path
        hair_obj.data.materials.append(make_pbr_mat(
            "Mat_NordHair",
            hair_diff_path,
            os.path.join(mpfb_data, "hair", h_dir, h_nrm) if h_nrm else None,
            None, rough=0.74, metal=0.0, alpha_mode="BLEND"
        ))

    # 5. Strip helpers & tailor fitted base underlayers (gambeson/tunic, trousers, vambraces, shin greaves, boots)
    for mod in list(basemesh.modifiers):
        if mod.type == "MASK":
            basemesh.modifiers.remove(mod)
    bm_clean = bmesh.new()
    bm_clean.from_mesh(basemesh.data)
    bm_clean.verts.ensure_lookup_table()
    non_body = [v for v in bm_clean.verts if v.index not in body_vert_set]
    if non_body:
        bmesh.ops.delete(bm_clean, geom=non_body, context="VERTS")
    bm_clean.to_mesh(basemesh.data)
    bm_clean.free()

    valid_bone_names = {b.name for b in rig.data.bones}
    bone_span = {}
    for b in rig.data.bones:
        h = rig.matrix_world @ b.head_local
        t = rig.matrix_world @ b.tail_local
        vec = t - h
        ln = max(1e-5, vec.length)
        bone_span[b.name] = (h, t, vec / ln, ln)

    def ensure_clean_skin_weights(obj):
        for vg in list(obj.vertex_groups):
            if vg.name not in valid_bone_names:
                obj.vertex_groups.remove(vg)
        bone_mids = [(bn, 0.5 * (h + t)) for bn, (h, t, _, _) in bone_span.items() if not any(tag in bn for tag in ("HandIndex", "HandMiddle", "HandRing", "HandPinky", "HandThumb"))]
        for v in obj.data.vertices:
            tot = sum(g.weight for g in v.groups)
            if tot < 0.01:
                best_bn = min(bone_mids, key=lambda item: (v.co - item[1]).length_squared)[0]
                vg = obj.vertex_groups.get(best_bn) or obj.vertex_groups.new(name=best_bn)
                vg.add([v.index], 1.0, "REPLACE")
            elif abs(tot - 1.0) > 0.005:
                inv = 1.0 / tot
                for g in v.groups:
                    g.weight *= inv

    ensure_clean_skin_weights(basemesh)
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
        h, _, d, ln = bone_span[bname]
        return (pt - h).dot(d) / ln

    def face_weight_sum(poly, bns):
        return sum(sum(vert_bone_weights.get(vid, {}).get(bn, 0.0) for bn in bns) for vid in poly.vertices) / max(1, len(poly.vertices))

    def face_dom_bone(poly):
        counts = {}
        for vid in poly.vertices:
            bn = vert_dom_bone.get(vid, "")
            counts[bn] = counts.get(bn, 0) + 1
        return max(counts.items(), key=lambda kv: kv[1])[0]

    mat_gambeson = make_pbr_mat("Mat_NordGambeson", os.path.join(TEX_DIR, "gambeson_cloth_albedo.jpg"), os.path.join(TEX_DIR, "gambeson_cloth_normal.jpg"), None, rough=0.90, metal=0.0)
    mat_trousers = make_pbr_mat("Mat_NordTrousers", os.path.join(TEX_DIR, "gambeson_cloth_albedo.jpg"), os.path.join(TEX_DIR, "gambeson_cloth_normal.jpg"), None, rough=0.94, metal=0.0)
    mat_steel = make_pbr_mat("Mat_NordSteel", os.path.join(TEX_DIR, "armor_steel_albedo.jpg"), os.path.join(TEX_DIR, "armor_steel_normal.jpg"), os.path.join(TEX_DIR, "armor_steel_orm.jpg"), rough=0.34, metal=0.90)
    mat_leather = make_pbr_mat("Mat_NordLeather", os.path.join(TEX_DIR, "archer_leather_albedo.jpg"), os.path.join(TEX_DIR, "archer_leather_normal.jpg"), None, rough=0.72, metal=0.0)

    def extract_shell(name, keep_fn, displace_m, thickness_m, mat, uv_scale=2.5, smooth_iters=3, boundary_smooth=6):
        dup = basemesh.copy()
        dup.data = basemesh.data.copy()
        dup.name = name
        bpy.context.collection.objects.link(dup)
        keep_idx = {poly.index for poly in basemesh.data.polygons if keep_fn(poly)}
        bm = bmesh.new()
        bm.from_mesh(dup.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for i, f in enumerate(bm.faces) if i not in keep_idx], context="FACES")
        loose = [v for v in bm.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.normal_update()
        if boundary_smooth > 0:
            bv = [v for v in bm.verts if v.is_boundary]
            if bv:
                for _ in range(boundary_smooth):
                    bmesh.ops.smooth_vert(bm, verts=bv, factor=0.55, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.normal_update()
        for v in bm.verts:
            v.co += v.normal * displace_m
        for _ in range(smooth_iters):
            bmesh.ops.smooth_vert(bm, verts=bm.verts[:], factor=0.38, use_axis_x=True, use_axis_y=True, use_axis_z=True)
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
        return dup

    neck_z = bone_span["mixamorig:Neck"][0].z
    hips_z = bone_span["mixamorig:Hips"][0].z
    waist_z = bone_span["mixamorig:Spine"][0].z
    lleg_y = 0.5 * (bone_span["mixamorig:LeftLeg"][0].y + bone_span["mixamorig:LeftLeg"][1].y)

    TORSO_B = {"mixamorig:Hips", "mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2"}
    ARM_B = {"mixamorig:LeftShoulder", "mixamorig:RightShoulder", "mixamorig:LeftArm", "mixamorig:RightArm", "mixamorig:LeftForeArm", "mixamorig:RightForeArm"}
    HAND_B = {bn for bn in bone_span if "Hand" in bn}
    HEAD_NECK_B = {"mixamorig:Head", "mixamorig:Neck"}

    # Base Tunic / Sleeves (raider has sleeveless right muscular bicep exposed for berserker silhouette!)
    if arch_id == "raider":
        extract_shell(
            "Nord_Gambeson",
            lambda p: (
                (face_dom_bone(p) in TORSO_B or face_dom_bone(p) in {"mixamorig:LeftShoulder", "mixamorig:LeftArm"} or
                 (face_dom_bone(p) in {"mixamorig:LeftUpLeg", "mixamorig:RightUpLeg"} and p.center.z >= hips_z - 0.28))
                and p.center.z <= neck_z - 0.032
                and p.center.x >= -0.142
                and not (face_dom_bone(p) == "mixamorig:LeftArm" and bone_frac(p.center, "mixamorig:LeftArm") > 0.55)
            ),
            displace_m=0.011, thickness_m=0.006, mat=mat_gambeson, uv_scale=2.8
        )
    else:
        extract_shell(
            "Nord_Gambeson",
            lambda p: (
                (face_dom_bone(p) in TORSO_B or face_dom_bone(p) in ARM_B or
                 (face_dom_bone(p) in {"mixamorig:LeftUpLeg", "mixamorig:RightUpLeg"} and p.center.z >= hips_z - 0.28))
                and p.center.z <= neck_z - 0.018
                and face_weight_sum(p, HAND_B) < 0.22
                and not (face_dom_bone(p) == "mixamorig:LeftForeArm" and bone_frac(p.center, "mixamorig:LeftForeArm") > 0.90)
                and not (face_dom_bone(p) == "mixamorig:RightForeArm" and bone_frac(p.center, "mixamorig:RightForeArm") > 0.90)
            ),
            displace_m=0.011, thickness_m=0.006, mat=mat_gambeson, uv_scale=2.8
        )

    extract_shell(
        "Nord_Trousers",
        lambda p: (
            face_dom_bone(p) in {"mixamorig:Hips", "mixamorig:LeftUpLeg", "mixamorig:RightUpLeg"}
            or (face_dom_bone(p) == "mixamorig:LeftLeg" and bone_frac(p.center, "mixamorig:LeftLeg") < 0.50)
            or (face_dom_bone(p) == "mixamorig:RightLeg" and bone_frac(p.center, "mixamorig:RightLeg") < 0.50)
        ),
        displace_m=0.013, thickness_m=0.005, mat=mat_trousers, uv_scale=2.6
    )

    # Under-cuirass shell (leather brigandine for ranger/raider, forged steel for captain!)
    cuirass_mat = mat_steel if arch_id == "captain" else mat_leather
    c_max_x = 0.185 if arch_id == "raider" else 0.24
    c_bones = {"mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2"} if arch_id == "raider" else {"mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2", "mixamorig:LeftShoulder", "mixamorig:RightShoulder"}
    extract_shell(
        "Nord_SteelCuirass" if arch_id == "captain" else "Nord_LeatherVest",
        lambda p: (
            face_dom_bone(p) in c_bones
            and face_weight_sum(p, {"mixamorig:LeftArm", "mixamorig:RightArm"}) < 0.24
            and p.center.z >= waist_z - 0.04 and p.center.z <= neck_z - 0.045 and abs(p.center.x) <= c_max_x
        ),
        displace_m=0.020, thickness_m=0.008, mat=cuirass_mat, uv_scale=2.3, smooth_iters=4, boundary_smooth=8
    )

    # Vambraces (archer has heavy leather left bow-bracer & light right cuff; raider/captain have steel/iron!)
    vamb_mat = mat_leather if arch_id == "ranger" else mat_steel
    extract_shell(
        "Nord_SteelVambraces" if arch_id != "ranger" else "Nord_LeatherBracers",
        lambda p: (
            (face_dom_bone(p) == "mixamorig:LeftForeArm" and 0.14 <= bone_frac(p.center, "mixamorig:LeftForeArm") <= 0.88)
            or (face_dom_bone(p) == "mixamorig:RightForeArm" and (0.48 if arch_id == "ranger" else 0.16) <= bone_frac(p.center, "mixamorig:RightForeArm") <= 0.88)
        ),
        displace_m=0.018, thickness_m=0.006, mat=vamb_mat, uv_scale=3.2, boundary_smooth=6
    )

    # Boot upper shaft (lower toe/foot will be replaced by clean sculpted atelier boots!)
    extract_shell(
        "Nord_LeatherBoots",
        lambda p: (
            ((face_dom_bone(p) == "mixamorig:LeftLeg" and bone_frac(p.center, "mixamorig:LeftLeg") >= 0.24)
             or (face_dom_bone(p) == "mixamorig:RightLeg" and bone_frac(p.center, "mixamorig:RightLeg") >= 0.24))
            and p.center.z >= 0.115
        ),
        displace_m=0.016, thickness_m=0.006, mat=mat_leather, uv_scale=2.6, boundary_smooth=6
    )
    if arch_id in ("captain", "raider"):
        extract_shell(
            "Nord_SteelGreaves",
            lambda p: (
                ((face_dom_bone(p) == "mixamorig:LeftLeg" and 0.14 <= bone_frac(p.center, "mixamorig:LeftLeg") <= 0.84)
                 or (face_dom_bone(p) == "mixamorig:RightLeg" and 0.14 <= bone_frac(p.center, "mixamorig:RightLeg") <= 0.84))
                and p.center.y < lleg_y + 0.025
            ),
            displace_m=0.024, thickness_m=0.007, mat=mat_steel, uv_scale=3.0, boundary_smooth=6
        )

    # Cull covered under-skin (for raider keep bare muscular arms visible!)
    keep_skin = set()
    for poly in basemesh.data.polygons:
        db = face_dom_bone(poly)
        keep = (
            db in HEAD_NECK_B
            or poly.center.z >= neck_z - 0.06
            or db in HAND_B
            or face_weight_sum(poly, HAND_B) > 0.08
            or (db == "mixamorig:LeftForeArm" and bone_frac(poly.center, "mixamorig:LeftForeArm") >= 0.78)
            or (db == "mixamorig:RightForeArm" and bone_frac(poly.center, "mixamorig:RightForeArm") >= 0.78)
        )
        if arch_id == "raider":
            if db in {"mixamorig:RightArm", "mixamorig:RightForeArm"} or (db == "mixamorig:LeftArm" and bone_frac(poly.center, "mixamorig:LeftArm") > 0.42) or db == "mixamorig:LeftForeArm":
                keep = True
        if keep:
            keep_skin.add(poly.index)
    bm_b = bmesh.new()
    bm_b.from_mesh(basemesh.data)
    bm_b.faces.ensure_lookup_table()
    bmesh.ops.delete(bm_b, geom=[f for i, f in enumerate(bm_b.faces) if i not in keep_skin], context="FACES")
    loose_b = [v for v in bm_b.verts if not v.link_faces]
    if loose_b:
        bmesh.ops.delete(bm_b, geom=loose_b, context="VERTS")
    bm_b.to_mesh(basemesh.data)
    bm_b.free()

    for extra_o in [eye_obj, brow_obj, teeth_obj, hair_obj]:
        if extra_o:
            ensure_clean_skin_weights(extra_o)

    # 6. Rename Mixamo bones to project standard BEFORE adding sculpted Atelier armor details!
    BONE_RENAME = {
        "mixamorig:Hips": "Hips", "mixamorig:Spine": "Spine02", "mixamorig:Spine1": "Spine01",
        "mixamorig:Spine2": "Spine", "mixamorig:Neck": "neck", "mixamorig:Head": "Head",
    }
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in rig.data.edit_bones:
        if eb.name in BONE_RENAME:
            eb.name = BONE_RENAME[eb.name]
        elif eb.name.startswith("mixamorig:"):
            eb.name = eb.name.replace("mixamorig:", "")
    bpy.ops.object.mode_set(mode="OBJECT")
    assert len(rig.data.bones) == 52

    # Measure character-space bone anchors (X=left, Y=up, Z=forward) so EVERY sculpted piece fits exact body height!
    p_hips = local_pt(rig.data.bones["Hips"].head_local)
    p_sp02 = local_pt(rig.data.bones["Spine02"].head_local)
    p_sp01 = local_pt(rig.data.bones["Spine01"].head_local)
    p_sp   = local_pt(rig.data.bones["Spine"].head_local)
    p_neck = local_pt(rig.data.bones["neck"].head_local)
    p_larm = local_pt(rig.data.bones["LeftArm"].head_local)
    p_rarm = local_pt(rig.data.bones["RightArm"].head_local)
    p_rfore = local_pt(rig.data.bones["RightForeArm"].head_local)
    s_scale = (max_z - min_z) / 1.882

    # 7. Bespoke Blender 5.2 Sculpted Modular Armor, Boots, Gorget/Cowl & Beard per Archetype!
    plate = DetailMesh('Lamellar', 0.36 if arch_id == 'captain' else 0.44, 0.84 if arch_id == 'captain' else 0.76, rig, rng)
    trim  = DetailMesh('BronzeFiligree', 0.34 if arch_id == 'captain' else 0.46, 0.88 if arch_id == 'captain' else 0.78, rig, rng)
    cloth = DetailMesh('HideSeams', 0.82, 0.02, rig, rng)
    cowl  = DetailMesh('ClothCowl', 0.90, 0.0, rig, rng)
    locks = DetailMesh('BeardLocks', 0.84, 0.0, rig, rng)
    fur   = DetailMesh('WolfMantle', 0.94, 0.0, rig, rng)

    # Palette per archetype!
    if arch_id == "ranger":
        metal_c = (0.19, 0.21, 0.22)
        trim_c  = (0.24, 0.15, 0.06)   # Aged brass buckles
        hide_c  = (0.10, 0.055, 0.026) # Warm forest saddle leather
        skirt_c = (0.045, 0.085, 0.040)# Deep ranger moss green!
        cowl_c  = (0.032, 0.062, 0.028)# Rich dark forest woven cowl
    elif arch_id == "raider":
        metal_c = (0.12, 0.13, 0.15)   # Blackened crude forged iron
        trim_c  = (0.12, 0.13, 0.14)   # Dark hammered forged iron spikes & rings (NOT white!)
        hide_c  = (0.055, 0.032, 0.022)# Dark smoked boar hide
        skirt_c = (0.08, 0.048, 0.032) # Dark weathered leather war-skirt
        cowl_c  = (0.06, 0.05, 0.04)
    else:  # captain
        metal_c = (0.34, 0.37, 0.42)   # Burnished royal silver-steel!
        trim_c  = (0.28, 0.17, 0.055)  # Authentic antique burnished royal gold!
        hide_c  = (0.07, 0.035, 0.024) # Dark oiled officer leather
        skirt_c = (0.24, 0.036, 0.032) # Deep royal crimson-red surcoat skirt!
        cowl_c  = (0.36, 0.40, 0.45)

    # A. Structured Sculpted Boots & Ankle Straps (for ALL 3 archetypes!)
    for side, sg in [('Left', 1), ('Right', -1)]:
        foot = local_pt(rig.data.bones[side + 'Foot'].head_local)
        lo = local_pt(rig.data.bones[side + 'Leg'].head_local)
        x = foot.x

        def welt(color, levels):
            last = None
            for height, center, width, depth in levels:
                toe = []
                for j in range(32):
                    a = 2 * pi * j / 32
                    def rounded(w): return math.copysign(abs(w) ** 0.72, w)
                    z = center + depth * rounded(cos(a))
                    toe.append((x + width * rounded(sin(a)) * (1 + 0.10 * cos(a)), height + 0.006 * max(0.0, (z - 0.16) / 0.076) ** 2, z))
                last = cloth.ring(toe, side + "Foot", color, last)

        welt((0.035, 0.020, 0.012), [(-0.005, 0.077, 0.001, 0.001), (-0.003, 0.077, 0.070 * s_scale, 0.150 * s_scale), (0.010, 0.077, 0.075 * s_scale, 0.156 * s_scale), (0.022, 0.077, 0.071 * s_scale, 0.153 * s_scale)])
        boot_up_c = metal_c if arch_id == "captain" else tint(hide_c, 1.35)
        target_boot = plate if arch_id == "captain" else cloth
        last_b = None
        for height, center, width, depth in [
            (0.018, 0.077, 0.068 * s_scale, 0.152 * s_scale), (0.048, 0.077, 0.070 * s_scale, 0.151 * s_scale),
            (0.078, 0.040, 0.064 * s_scale, 0.105 * s_scale), (0.118, 0.015, 0.063 * s_scale, 0.078 * s_scale),
            (0.156, 0.009, 0.066 * s_scale, 0.074 * s_scale),
        ]:
            toe = []
            for j in range(28):
                a = 2 * pi * j / 28
                def rounded(w): return math.copysign(abs(w) ** 0.72, w)
                z = center + depth * rounded(cos(a))
                toe.append((x + width * rounded(sin(a)) * (1 + 0.10 * cos(a)), height, z))
            last_b = target_boot.ring(toe, side + "Foot", boot_up_c, last_b)

        # Shin cuff / straps
        for h in [foot.y + 0.07, foot.y + 0.14, foot.y + 0.30]:
            cent = foot.lerp(lo, max(0.0, min(1.0, (h - foot.y) / max(0.1, lo.y - foot.y))))
            rr = (0.076 if h > foot.y + 0.22 else 0.066) * s_scale
            strap_c = trim_c if (arch_id == "captain" and h > foot.y + 0.22) else tint(hide_c, 0.90)
            target_s = trim if (arch_id == "captain" and h > foot.y + 0.22) else cloth
            target_s.band(side + 'Leg', strap_c, [(cent.x, h + y, cent.z, rr * w, rr * 1.15 * w) for y, w in [(-0.016, 0.93), (-0.012, 1.09), (0.012, 1.09), (0.016, 0.94)]], 22)

    # B. Heavy War-Belt & Front Buckle (adapted to character hips height!)
    belt_y = p_sp02.y - 0.04 * s_scale
    bw = (0.218 if arch_id == "raider" else (0.194 if arch_id == "ranger" else 0.208)) * s_scale
    bd = (0.168 if arch_id == "raider" else (0.148 if arch_id == "ranger" else 0.158)) * s_scale
    cloth.band('Hips', hide_c, [(0, belt_y + y, 0.038, bw * w, bd * w) for y, w in [(-0.045, 0.91), (-0.036, 1.02), (0.036, 1.03), (0.045, 0.93)]])
    for i in range(16):
        t = i * 2 * pi / 16
        trim.stud('Hips', (bw * 1.02 * sin(t), belt_y, 0.038 + bd * 1.02 * cos(t)), 0.0085 * s_scale, trim_c)
    # Buckle ring
    trim.cord('Hips', trim_c, [(0.040 * s_scale * sin(i * pi / 12), belt_y + 0.040 * s_scale * cos(i * pi / 12), 0.044 + bd * 1.05) for i in range(25)], [0.006 * s_scale] * 25, 6)
    trim.stud('Hips', (0, belt_y, 0.046 + bd * 1.05), 0.016 * s_scale, trim_c)

    # C. Archetype-Specific Chest, Pauldrons, Collar/Cowl, Skirt & Beard!
    chest_y0 = p_sp02.y + 0.03 * s_scale
    chest_z = 0.032

    if arch_id == "ranger":
        # 1. Cross-laced Studded Leather Brigandine Chest Harness (sleek archer chest!)
        for sg in (-1, 1):
            path = [(0.145 * sg * s_scale, p_neck.y - 0.06 * s_scale, 0.125), (0.095 * sg * s_scale, p_sp01.y + 0.05, 0.175), (-0.01 * sg, p_sp01.y - 0.03, 0.192), (-0.115 * sg * s_scale, belt_y + 0.03, 0.165)]
            cloth.cord('Spine01', tint(hide_c, 1.15), path, [0.022, 0.025, 0.024, 0.022], 8)
            for pt in path[1:3]:
                trim.stud('Spine01', (pt[0], pt[1], pt[2] + 0.021), 0.006, trim_c)
        # Brass brigandine rivet rows across chest
        for row in range(3):
            ry = chest_y0 + 0.05 + row * 0.072 * s_scale
            for a in (-0.82, -0.42, 0.0, 0.42, 0.82):
                trim.stud('Spine01', (0.188 * s_scale * sin(a), ry, chest_z + 0.152 * s_scale * cos(a) + 0.004), 0.0055, trim_c)
        # 2. Asymmetrical Left Bow-Arm Leather-and-Steel Archery Pauldron (Right arm clean for draw!)
        lx, ly = p_larm.x + 0.055 * s_scale, p_larm.y - 0.02 * s_scale
        cloth.band('LeftArm', tint(hide_c, 1.2), [(lx, ly + h, 0.012, 0.122 * s_scale * w, 0.138 * s_scale * w) for h, w in [(-0.04, 0.88), (-0.02, 1.0), (0.04, 0.96), (0.09, 0.72), (0.12, 0.06)]], 24)
        trim.band('LeftArm', trim_c, [(lx, ly + h, 0.012, 0.123 * s_scale * w, 0.140 * s_scale * w) for h, w in [(-0.02, 0.99), (-0.012, 1.03), (-0.004, 0.99)]], 24)
        for a in (-1.2, -0.4, 0.4, 1.2):
            trim.stud('LeftArm', (lx + 0.124 * s_scale * sin(a), ly + 0.015, 0.012 + 0.140 * s_scale * cos(a)), 0.006, trim_c)
        # 3. Clean Sculpted Forest-Green Cloth Hooded Cowl sitting cleanly below jawline around collarbones!
        cowl.band('Spine', cowl_c, [
            (0, p_neck.y - 0.14 * s_scale, 0.016, 0.245 * s_scale, 0.180 * s_scale),
            (0, p_neck.y - 0.09 * s_scale, 0.016, 0.232 * s_scale, 0.170 * s_scale),
            (0, p_neck.y - 0.04 * s_scale, 0.015, 0.155 * s_scale, 0.138 * s_scale),
            (0, p_neck.y - 0.01 * s_scale, 0.012, 0.114 * s_scale, 0.115 * s_scale),
            (0, p_neck.y - 0.015 * s_scale, 0.010, 0.095 * s_scale, 0.098 * s_scale),
        ], 32)
        # 4. Split Forest-Green & Leather Ranger Tasset Skirt (light & agile!)
        for sign in (-1, 1):
            for i in range(5):
                a = sign * (0.14 + 0.25 * i)
                col_p = skirt_c if i % 2 == 0 else hide_c
                drop = p_hips.y - 0.28 * s_scale + 0.04 * abs(a)
                def rpanel(t, w):
                    u = a + sign * 0.11 * w
                    return ((bw * 1.02 + 0.055 * t) * sin(u), belt_y - 0.02 - (belt_y - 0.02 - drop) * t, 0.038 + (bd * 1.02 + 0.052 * t) * cos(u))
                st = len(cloth.v)
                for j, t in enumerate((0, 0.3, 0.65, 1.0)):
                    for k in range(5):
                        w = k / 2 - 1
                        cloth.v.append(world_pt(rpanel(t, w)))
                        cloth.b.append('Hips')
                        cloth.c.append((*tint(col_p, 1.0 - 0.35 * abs(w) ** 4), 1.0))
                        cloth.coords.append((k * 0.08, t))
                        n = st + j * 5 + k
                        if j and k:
                            cloth.f.append((n - 6, n - 5, n, n - 1))

    elif arch_id == "raider":
        # 1. Heavy Iron-Banded Blackened War-Harness across massive chest
        for k in range(2):
            y = chest_y0 + 0.02 + 0.105 * k * s_scale
            rad = (0.214 + 0.012 * k) * s_scale
            dep = (0.168 + 0.006 * k) * s_scale
            plate.band('Spine01' if k else 'Spine02', tint(metal_c, 1.0 + 0.15 * k), [(0, y + h, chest_z, rad * w, dep * w) for h, w in [(0, .92), (.01, 1.01), (.065, 1.01), (.085, .95)]])
            for a in (-0.95, -0.48, 0.0, 0.48, 0.95):
                trim.stud('Spine01' if k else 'Spine02', (rad * 1.01 * sin(a), y + 0.038, chest_z + dep * 1.01 * cos(a) + 0.004), 0.0085, trim_c)
        # Diagonal heavy boar-hide baldric strap
        baldric = [(0.165 * s_scale, p_neck.y - 0.04 * s_scale, 0.135), (0.055 * s_scale, p_sp01.y + 0.04, 0.195), (-0.08 * s_scale, p_sp02.y + 0.06, 0.192), (-0.18 * s_scale, belt_y + 0.02, 0.150)]
        cloth.cord('Spine01', hide_c, baldric, [0.030, 0.033, 0.032, 0.028], 8)
        for pt in baldric[1:3]:
            trim.stud('Spine01', (pt[0], pt[1], pt[2] + 0.028), 0.010, trim_c)
        # 2. MASSIVE Asymmetrical Spiked Iron Left Shoulder Pauldron (iconic siege berserker!)
        lx, ly = p_larm.x + 0.045 * s_scale, p_larm.y - 0.04 * s_scale
        for j in range(2):
            rx = (0.138 + j * 0.026) * s_scale
            plate.band('LeftArm', tint(metal_c, 1.15 + 0.2 * j), [(lx - 0.02 * j, ly + j * 0.075 * s_scale + h, 0.016, rx * w, rx * 1.16 * w) for h, w in [(0, .88), (.01, 1.0), (.055, .98), (.11, .80), (.15, .05)]], 26)
        # 3 Forged Dark-Iron Shoulder Spikes on Left Pauldron!
        for a, elev in [(-0.4, 0.55), (0.35, 0.72), (1.1, 0.48)]:
            sp_base = (lx + 0.142 * s_scale * sin(a), ly + 0.105 * s_scale, 0.016 + 0.160 * s_scale * cos(a))
            trim.spike('LeftArm', sp_base, (0.75 + 0.3 * sin(a), elev, 0.45 * cos(a)), 0.068 * s_scale, 0.013 * s_scale, trim_c)
        # Centered Forged Iron Bicep Ring strictly on exact RightArm midpoint!
        rb_mid = p_rarm.lerp(p_rfore, 0.52)
        trim.band('RightArm', trim_c, [(rb_mid.x, rb_mid.y + h, rb_mid.z, 0.064 * s_scale * w, 0.064 * s_scale * w) for h, w in [(-0.018, .95), (-0.013, 1.03), (0.013, 1.03), (0.018, .95)]], 18)
        # 3. Draped Charcoal Wolf-Pelt Back/Shoulder Mantle: textured dark hide backing + fine downward tufts!
        cloth.band('Spine', (0.042, 0.036, 0.032), [
            (0, p_neck.y - 0.16 * s_scale, -0.005, 0.252 * s_scale, 0.174 * s_scale),
            (0, p_neck.y - 0.09 * s_scale, 0.005, 0.258 * s_scale, 0.178 * s_scale),
            (0, p_neck.y - 0.038 * s_scale, 0.010, 0.180 * s_scale, 0.142 * s_scale),
            (0, p_neck.y - 0.018 * s_scale, 0.010, 0.112 * s_scale, 0.106 * s_scale),
        ], 28)
        for i in range(740):
            a = i * 2.39996
            t = rng.random()
            dx, dz = sin(a), cos(a)
            y_drop = 0.032 if dz > 0.15 else 0.0
            st_p = Vector((dx * (0.128 + 0.088 * t) * s_scale, p_neck.y - 0.016 - 0.040 * t - y_drop, 0.012 + dz * (0.114 + 0.046 * t) * s_scale))
            v = Vector((dx * (0.062 + 0.052 * t), -0.082 - 0.090 * t, dz * (0.048 + 0.022 * t)))
            fc = tint(rng.choice([(0.062, 0.056, 0.050), (0.095, 0.088, 0.078), (0.038, 0.035, 0.032)]), rng.uniform(0.65, 1.12))
            fur.ribbon('Spine', fc, [st_p, st_p + v * 0.40 + Vector((0.012 * dx, 0.0, 0.014 * dz)), st_p + v * 0.78, st_p + v], [0.0046, 0.0074, 0.0050, 0.0007])
        # 4. Rugged Split Leather War-Skirt Panels
        for sign in (-1, 1):
            for i in range(6):
                a = sign * (0.11 + 0.215 * i)
                col_p = tint(skirt_c, 1.08 - 0.14 * (i % 2))
                drop = p_hips.y - 0.30 * s_scale + 0.05 * abs(a)
                def bpanel(t, w):
                    u = a + sign * 0.10 * w
                    return ((bw * 1.02 + 0.06 * t) * sin(u), belt_y - 0.02 - (belt_y - 0.02 - drop) * t, 0.038 + (bd * 1.02 + 0.055 * t) * cos(u))
                st = len(cloth.v)
                for j, t in enumerate((0, 0.3, 0.65, 1.0)):
                    for k in range(5):
                        w = k / 2 - 1
                        cloth.v.append(world_pt(bpanel(t, w)))
                        cloth.b.append('Hips')
                        cloth.c.append((*tint(col_p, 1.0 - 0.38 * abs(w) ** 4), 1.0))
                        cloth.coords.append((k * 0.07, t))
                        n = st + j * 5 + k
                        if j and k:
                            cloth.f.append((n - 6, n - 5, n, n - 1))
                trim.stud('Hips', bpanel(0.82, 0.0), 0.007, trim_c)
        # 5. Long Sculpted Copper-Auburn Forked Nordic Raider Beard (clean dense strands, ZERO flat band!)
        beard_base = (0.112, 0.050, 0.022)
        for sign in (-1, 1):
            for i in range(220):
                t = (i + rng.random()) / 220
                x = 0.078 * t
                f_z = (-face_front_y) + 0.018 - 0.055 * t * t
                h = mouth_z - 0.018 + 0.060 * (t ** 2.3) + rng.uniform(-0.005, 0.007)
                st_p = Vector((sign * x, h, f_z - 0.002))
                fork_x = sign * (0.022 + 0.042 * t)
                en_p = Vector((fork_x, chin_z - 0.092 + 0.088 * (t ** 1.6) + rng.uniform(-0.007, 0.007), f_z + 0.006 - 0.014 * t))
                bc = tint(beard_base, rng.uniform(0.66, 1.35)) if i % 9 else (0.17, 0.090, 0.040)
                locks.ribbon('Head', bc, [st_p, st_p.lerp(en_p, 0.34) + Vector((0.004 * sign, -0.002, 0.012)), st_p.lerp(en_p, 0.72) + Vector((0.004 * sign, 0, 0.007)), en_p], [0.0032, 0.0048, 0.0036, 0.0006])
            for i in range(36):
                a = i / 36
                mz = (-face_front_y) + 0.028
                locks.ribbon('Head', tint(beard_base, rng.uniform(0.55, 1.45)), [
                    (0.0002 * sign, mouth_z + 0.012 + 0.004 * a, mz),
                    ((0.016 * a) * sign, mouth_z + 0.006, mz + 0.003),
                    ((0.030 * a) * sign, mouth_z - 0.005 * a, mz + 0.001),
                    ((0.046 * a) * sign, mouth_z - 0.032 * a * a, mz - 0.007 * a),
                ], [0.0026, 0.0038, 0.0035, 0.0010])

    else:  # captain — Royal Silver-Steel & Gold Heavy Officer!
        # 1. Layered Burnished Silver-Steel Royal Plate Cuirass + Gold Filigree Ribs
        for k in range(3):
            y = chest_y0 + 0.075 * k * s_scale
            rad = (0.198 + 0.011 * k) * s_scale
            dep = (0.158 + 0.006 * k) * s_scale
            bn = ['Spine02', 'Spine01', 'Spine01'][k]
            plate.band(bn, tint(metal_c, 0.94 + 0.12 * k), [(0, y + h, chest_z, rad * w, dep * w) for h, w in [(0, .91), (.006, 1.0), (.016, 1.02), (.072, 1.01), (.108, .95)]])
            trim.band(bn, tint(trim_c, 0.92), [(0, y + h, chest_z, rad * w, dep * w) for h, w in [(.008, 1.01), (.014, 1.032), (.020, 1.01)]])
            for a in (-0.92, -0.48, 0.0, 0.48, 0.92):
                trim.stud(bn, (rad * 1.015 * sin(a), y + 0.036, chest_z + dep * 1.015 * cos(a) + 0.003), 0.0065, trim_c)
        # Ornate Royal Chest Medallion with Crimson Ruby Center!
        med_y, med_z = p_sp.y + 0.01, chest_z + 0.186 * s_scale
        for rd, f in [(0.048 * s_scale, 1.0), (0.034 * s_scale, 0.68)]:
            trim.cord('Spine', tint(trim_c, f), [(rd * sin(i * pi / 12), med_y + rd * cos(i * pi / 12), med_z) for i in range(25)], [0.0062 * s_scale] * 25, 6)
        trim.stud('Spine', (0, med_y, med_z), 0.018 * s_scale, trim_c)
        plate.stud('Spine', (0, med_y, med_z + 0.010), 0.012 * s_scale, (0.42, 0.03, 0.03))
        # 2. Sleek Sculpted Steel Knight Gorget with Antique Gold Rim (clean clearance below jawline!)
        plate.band('Spine', metal_c, [
            (0, p_neck.y - 0.11 * s_scale, 0.018, 0.220 * s_scale, 0.164 * s_scale),
            (0, p_neck.y - 0.055 * s_scale, 0.016, 0.158 * s_scale, 0.136 * s_scale),
            (0, p_neck.y - 0.012 * s_scale, 0.014, 0.110 * s_scale, 0.112 * s_scale),
            (0, p_neck.y + 0.010 * s_scale, 0.012, 0.102 * s_scale, 0.106 * s_scale),
        ], 32)
        trim.band('Spine', trim_c, [
            (0, p_neck.y + 0.005 * s_scale, 0.012, 0.104 * s_scale, 0.108 * s_scale),
            (0, p_neck.y + 0.012 * s_scale, 0.012, 0.107 * s_scale, 0.111 * s_scale),
            (0, p_neck.y + 0.017 * s_scale, 0.012, 0.103 * s_scale, 0.107 * s_scale),
        ], 32)
        # 3. Sleek Historical Two-Tier Royal Silver-Steel & Gold Knight Pauldrons (realistic proportions!)
        for side, sg in [('Left', 1), ('Right', -1)]:
            arm = side + 'Arm'
            base_x = (p_larm.x if sg > 0 else p_rarm.x) + sg * 0.036 * s_scale
            base_y = (p_larm.y if sg > 0 else p_rarm.y) - 0.055 * s_scale
            for j in range(2):
                px_c = base_x - sg * 0.022 * j * s_scale
                py_c = base_y + j * 0.070 * s_scale
                rad = (0.102 + j * 0.016) * s_scale
                plate.band(arm, tint(metal_c, 0.96 + 0.12 * j), [(px_c, py_c + h, 0.015, rad * w, rad * 1.16 * w) for h, w in [(0, .88), (.008, 1.0), (.045, .98), (.090, .82), (.13, .05)]], 26)
                trim.band(arm, trim_c, [(px_c, py_c + h, 0.015, rad * w, rad * 1.16 * w) for h, w in [(.006, .99), (.012, 1.024), (.018, .99)]], 26)
        # 4. Royal Crimson-Red & Gold-Trimmed Pleated Officer Surcoat Skirt!
        for sign in (-1, 1):
            for i in range(6):
                a = sign * (0.107 + 0.214 * i)
                col_p = tint(skirt_c, 1.08 - 0.10 * (i % 2))
                drop = p_hips.y - 0.34 * s_scale + 0.055 * abs(a)
                def cpanel(t, w):
                    u = a + sign * 0.102 * w
                    return ((bw * 1.02 + 0.065 * t) * sin(u), belt_y - 0.02 - (belt_y - 0.02 - drop) * t, 0.038 + (bd * 1.02 + 0.060 * t) * cos(u))
                st = len(cloth.v)
                for j, t in enumerate((0, 0.25, 0.57, 0.84, 1.0)):
                    for k in range(5):
                        w = k / 2 - 1
                        cloth.v.append(world_pt(cpanel(t, w)))
                        cloth.b.append('Hips')
                        cloth.c.append((*tint(col_p, 1.0 - 0.35 * abs(w) ** 4), 1.0))
                        cloth.coords.append((k * 0.067, t))
                        n = st + j * 5 + k
                        if j and k:
                            cloth.f.append((n - 6, n - 5, n, n - 1))
                for t in (0.91, 0.96):
                    trim.cord("Hips", trim_c, [cpanel(t, w / 4) for w in range(-4, 5)], [0.0024 * s_scale] * 9)
                trim.stud("Hips", cpanel(0.84, 0.0), 0.006, trim_c)
        # 5. Distinguished Salt-and-Pepper Veteran Commander Beard (clean dense strands, ZERO flat band!)
        beard_base = (0.145, 0.148, 0.155)
        for sign in (-1, 1):
            for i in range(215):
                t = (i + rng.random()) / 215
                x = 0.075 * t
                f_z = (-face_front_y) + 0.019 - 0.054 * t * t
                h = mouth_z - 0.020 + 0.056 * (t ** 2.3) + rng.uniform(-0.005, 0.006)
                st_p = Vector((sign * x, h, f_z - 0.002))
                en_p = Vector((sign * x * 0.78, chin_z - 0.030 + 0.058 * (t ** 1.7), f_z - 0.003))
                bc = tint(beard_base, rng.uniform(0.62, 1.32)) if i % 4 else (0.072, 0.070, 0.075)
                locks.ribbon('Head', bc, [st_p, st_p.lerp(en_p, 0.42) + Vector((0.003 * sign, 0, 0.010)), en_p], [0.0032, 0.0046, 0.0007])
            for i in range(36):
                a = i / 36
                mz = (-face_front_y) + 0.029
                locks.ribbon('Head', tint(beard_base, rng.uniform(0.58, 1.35)), [
                    (0.0002 * sign, mouth_z + 0.012 + 0.004 * a, mz),
                    ((0.015 * a) * sign, mouth_z + 0.006 + 0.002 * a, mz + 0.0035),
                    ((0.028 * a) * sign, mouth_z - 0.004 * a, mz + 0.0015),
                    ((0.043 * a) * sign, mouth_z - 0.024 * a * a, mz - 0.006 * a),
                ], [0.0026, 0.0038, 0.0036, 0.0010])

    for batch in (plate, trim, cloth, cowl, fur, locks):
        batch.finish(p_hips.y)

    # Attach matching 3P conformal Fingerless 2K Stitched Leather Battle-Gloves on real MPFB2 hands!
    from gloves3p import add_3p_battle_gloves
    add_3p_battle_gloves(rig, basemesh)

    # 8. Eyelid Blink Morph Target (anchored directly to measured eye_z & face_front_y!)
    if basemesh.data.shape_keys is None:
        basemesh.shape_key_add(name="Basis")
    blink = basemesh.shape_key_add(name="Blink", from_mix=False)
    for v in blink.data:
        x, y, z = v.co
        dx = (abs(x) - eye_sep_x) / 0.017
        if abs(dx) >= 1.0 or y > face_front_y - 0.004 or abs(z - eye_z) > 0.014:
            continue
        w = (1.0 - dx ** 4) * min(1.0, ((face_front_y - 0.004) - y) / 0.007)
        if z > eye_z - 0.0005:
            lift = -0.0074 * min(1.0, (eye_z + 0.012 - z) / 0.007)
        else:
            lift = 0.0028 * min(1.0, (z - (eye_z - 0.013)) / 0.007)
        v.co.z += lift * w
        v.co.y -= 0.0016 * w

    # 9. Export intermediate GLB & run Option A motion.build() -> assets/nord52/<arch_id>.gltf + .bin!
    bpy.ops.object.select_all(action='DESELECT')
    for ob in [rig] + [obj for obj in bpy.data.objects if obj.parent == rig and obj.type == 'MESH']:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = rig
    glb_name = f"{arch_id}_atelier.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(ROSTER_STAGE / glb_name),
        export_format='GLB',
        use_selection=True,
        export_skins=True,
        export_animations=False,
        export_morph=True,
        export_tangents=True,
        export_normals=True,
        export_texcoords=True,
        export_materials='EXPORT',
    )
    nord_motion.build(HERE, ROSTER_STAGE, src_glb=glb_name, out_stem=arch_id, skin_rough_name="nord_skin_rough.jpg")
    log(f"  DONE ARCHETYPE: assets/nord52/{arch_id}.gltf!")


if __name__ == "__main__":
    raw_args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    targets = raw_args if raw_args else ["ranger", "raider", "captain"]
    for t in targets:
        build_archetype(t)
    log(f"ALL ROSTER ARCHETYPES BUILT: {targets}")
