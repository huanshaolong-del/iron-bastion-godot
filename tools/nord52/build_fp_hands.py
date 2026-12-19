"""Build dedicated AAA First-Person Anatomical Nord52 Arms, Stitched Fingerless Battle-Gloves,
Forged Knuckle Plates & Weathered Hand Skin (assets/nord52/fp_arms.gltf + .bin) in Blender 5.2.5 LTS.
Zero edits to main_siege.gd, fp_sword_shield.gd, or fp_bow.gd!
"""
import json
import math
import os
import shutil
import struct
from math import cos, pi, sin
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector as V

assert bpy.app.version[:2] == (5, 2), "Requires Blender 5.2 LTS"

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
ASSETS = PROJECT / "assets"
TEX_DIR = ASSETS / "textures"
OUT_DIR = ASSETS / "nord52"
STAGE = Path(os.environ.get("NORD_STAGE", r"D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52"))

X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))


def rot(x=0.0, y=0.0, z=0.0):
    return Euler((x, y, z), "XYZ").to_quaternion()


def asq(q):
    return [q.x, q.y, q.z, q.w]


def quat_from_node(n):
    x, y, z, w = n.get("rotation", [0, 0, 0, 1])
    return Quaternion((w, x, y, z)).normalized()


def write_import_cfg(fp: Path, is_normal=False):
    imp = fp.with_name(fp.name + ".import")
    imp.write_text(
        '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n'
        'compress/mode=2\ncompress/normal_map=' + ('1' if is_normal else '0') +
        '\nmipmaps/generate=true\ndetect_3d/compress_to=0\n',
        encoding="utf8",
    )


def enhance_hand_skin_textures(body_obj, rig):
    """Paint weathered Nordic knuckle creases, warm knuckle flush, dorsal tendon/vein tone &
    battle grit directly onto the MPFB2 hand UV islands (leaving face/body untouched!)."""
    src_alb = OUT_DIR / "nord_skin_albedo_2k.jpg"
    src_nrm = OUT_DIR / "nord_skin_normal_2k.jpg"
    dst_alb = OUT_DIR / "nord_hand_skin_albedo_2k.jpg"
    dst_nrm = OUT_DIR / "nord_hand_skin_normal_2k.jpg"

    img_a = bpy.data.images.load(str(src_alb), check_existing=False)
    img_n = bpy.data.images.load(str(src_nrm), check_existing=False)
    w, h = img_a.size[0], img_a.size[1]
    alb = np.array(img_a.pixels[:], dtype=np.float32).reshape((h, w, 4))
    nw, nh = img_n.size[0], img_n.size[1]
    nrm = np.array(img_n.pixels[:], dtype=np.float32).reshape((nh, nw, 4))

    # Collect hand joint 3D centers -> UV pixels for authentic knuckle creases & fingernail tips!
    uv_layer = body_obj.data.uv_layers.active
    joint_pts = []
    tip_pts = []
    hand_pts = []
    for side in ("Left", "Right"):
        bh = rig.data.bones.get(side + "Hand")
        if bh:
            hand_pts.append(bh.head_local.lerp(bh.tail_local, 0.65))
        for f in ("Index", "Middle", "Ring", "Pinky", "Thumb"):
            for k in ("1", "2", "3"):
                b = rig.data.bones.get(f"{side}Hand{f}{k}")
                if b:
                    joint_pts.append((b.head_local.copy(), 0.014 if k == "1" else 0.011))
                    if k == "3":
                        tip_pts.append((b.tail_local.copy(), 0.010))

    hand_vgs = {vg.index for vg in body_obj.vertex_groups if "Hand" in vg.name or "ForeArm" in vg.name}
    knuckle_uvs = []
    tip_uvs = []
    back_uvs = []
    for poly in body_obj.data.polygons:
        c = poly.center
        # Quick arm filter
        if abs(c.x) < 0.25:
            continue
        vis = [body_obj.data.loops[li].vertex_index for li in poly.loop_indices]
        if not any(any(g.group in hand_vgs and g.weight > 0.35 for g in body_obj.data.vertices[vi].groups) for vi in vis):
            continue
        u_avg = sum(uv_layer.data[li].uv.x for li in poly.loop_indices) / len(poly.loop_indices)
        v_avg = sum(uv_layer.data[li].uv.y for li in poly.loop_indices) / len(poly.loop_indices)
        for jp, rad in joint_pts:
            if (c - jp).length < rad:
                knuckle_uvs.append((u_avg, v_avg))
                break
        for tp, rad in tip_pts:
            if (c - tp).length < rad:
                tip_uvs.append((u_avg, v_avg))
                break
        for hp in hand_pts:
            if (c - hp).length < 0.048:
                back_uvs.append((u_avg, v_avg))
                break

    # Build subtle multi-scale battle-worn hand skin micro-variation mask
    rng = np.random.default_rng(5299)
    grit_lo = rng.normal(0.0, 1.0, (h // 16, w // 16)).astype(np.float32)
    grit_lo = np.repeat(np.repeat(grit_lo, 16, axis=0), 16, axis=1)
    # Paint knuckle blush + crease darkening + micro battle-wear onto UV map!
    k_mask = np.zeros((h, w), dtype=np.float32)
    t_mask = np.zeros((h, w), dtype=np.float32)
    b_mask = np.zeros((h, w), dtype=np.float32)

    def splat(mask, uvs, r_px):
        yy, xx = np.ogrid[-r_px:r_px + 1, -r_px:r_px + 1]
        kern = np.exp(-((xx * xx + yy * yy) / (0.38 * r_px * r_px))).astype(np.float32)
        for u, vv in uvs:
            cx = int(np.clip(u * w, r_px, w - r_px - 1))
            cy = int(np.clip(vv * h, r_px, h - r_px - 1))
            patch = mask[cy - r_px:cy + r_px + 1, cx - r_px:cx + r_px + 1]
            np.maximum(patch, kern, out=patch)

    splat(k_mask, knuckle_uvs, 14)
    splat(t_mask, tip_uvs, 9)
    splat(b_mask, back_uvs, 22)

    # Fine knuckle crease horizontal ripples in UV space
    gy, gx = np.mgrid[0:h, 0:w].astype(np.float32)
    ripple = np.sin(gy * 0.42 + grit_lo * 2.2) * np.sin(gx * 0.25 + grit_lo * 1.8)
    crease_dark = np.clip(ripple * 0.5 + 0.5, 0.0, 1.0)

    # Apply subtle realistic warrior hand tone:
    # - Warm reddish-brown weathered knuckle blush + dark skin-fold creases
    # - Slight battle dust/grit in creases + subtle pale keratin tint on fingertips/nails
    # - Subtle cool vascular tone on back of hand
    alb[:, :, 0] = np.clip(alb[:, :, 0] * (1.0 + k_mask * 0.06 - k_mask * crease_dark * 0.14 - b_mask * 0.04) + t_mask * 0.05, 0.0, 1.0)
    alb[:, :, 1] = np.clip(alb[:, :, 1] * (1.0 - k_mask * 0.06 - k_mask * crease_dark * 0.16 - b_mask * 0.03) + t_mask * 0.04, 0.0, 1.0)
    alb[:, :, 2] = np.clip(alb[:, :, 2] * (1.0 - k_mask * 0.09 - k_mask * crease_dark * 0.15 + b_mask * 0.02) + t_mask * 0.04, 0.0, 1.0)
    # Add fine weathered hand-grit variation across hands
    hand_all = np.clip(k_mask + b_mask + t_mask, 0.0, 1.0)
    grit_mod = np.clip(1.0 + grit_lo * 0.045 * hand_all, 0.85, 1.12)
    alb[:, :, :3] = np.clip(alb[:, :, :3] * grit_mod[:, :, None], 0.0, 1.0)

    # Enhance hand normal map with crisp knuckle crease grooves
    if nw == w and nh == h:
        k_bump = k_mask * crease_dark * 0.28 + hand_all * grit_lo * 0.04
        dnx = (np.roll(k_bump, -1, axis=1) - np.roll(k_bump, 1, axis=1)) * 1.6
        dny = (np.roll(k_bump, -1, axis=0) - np.roll(k_bump, 1, axis=0)) * 1.6
        nrm[:, :, 0] = np.clip(nrm[:, :, 0] - dnx, 0.0, 1.0)
        nrm[:, :, 1] = np.clip(nrm[:, :, 1] - dny, 0.0, 1.0)

    img_a.pixels = alb.ravel().tolist()
    img_a.filepath_raw = str(dst_alb)
    img_a.file_format = "JPEG"
    bpy.context.scene.render.image_settings.quality = 92
    img_a.save()
    write_import_cfg(dst_alb, is_normal=False)

    img_n.pixels = nrm.ravel().tolist()
    img_n.filepath_raw = str(dst_nrm)
    img_n.file_format = "JPEG"
    img_n.save()
    write_import_cfg(dst_nrm, is_normal=True)
    bpy.data.images.remove(img_a)
    bpy.data.images.remove(img_n)
    print("HAND_SKIN_ENHANCED", dst_alb.name, dst_nrm.name, len(knuckle_uvs), len(tip_uvs))
    return dst_alb, dst_nrm


def make_pbr_mat(name, alb_path, nrm_path=None, orm_path=None, rough=0.72, metal=0.0, col=(1, 1, 1, 1)):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if alb_path and Path(alb_path).exists():
        ti = nt.nodes.new("ShaderNodeTexImage")
        ti.image = bpy.data.images.load(str(alb_path), check_existing=True)
        ti.image.name = Path(alb_path).stem
        nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
    if nrm_path and Path(nrm_path).exists():
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = bpy.data.images.load(str(nrm_path), check_existing=True)
        tn.image.name = Path(nrm_path).stem
        tn.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = 1.0
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    if orm_path and Path(orm_path).exists():
        to = nt.nodes.new("ShaderNodeTexImage")
        to.image = bpy.data.images.load(str(orm_path), check_existing=True)
        to.image.name = Path(orm_path).stem
        to.image.colorspace_settings.name = "Non-Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(to.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        if metal > 0.05:
            nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    return mat


def add_box_uv(mesh_obj, scale=6.0):
    uv = mesh_obj.data.uv_layers.active or mesh_obj.data.uv_layers.new(name="UVMap")
    for poly in mesh_obj.data.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            co = mesh_obj.data.vertices[mesh_obj.data.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            uv.data[li].uv = (u, v)


def build_detail_gauntlet_parts(rig, glove_obj, mat_plate, mat_brass, mat_strap):
    """Build conformal dorsal hammered-steel knuckle plates (extracted directly from glove dorsal faces —
    ZERO floating!), flush brass knuckle studs, vambrace brass cuff bands & leather wrist cinch straps!"""
    def make_obj(name, verts, faces, bones, mat):
        m = bpy.data.meshes.new(name)
        m.from_pydata(verts, [], faces)
        m.update()
        obj = bpy.data.objects.new(name, m)
        bpy.context.collection.objects.link(obj)
        obj.data.materials.append(mat)
        for f in m.polygons:
            f.use_smooth = True
        bm = bmesh.new()
        bm.from_mesh(m)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(m)
        bm.free()
        add_box_uv(obj, scale=8.0)
        for bname in sorted(set(bones)):
            vg = obj.vertex_groups.new(name=bname)
            vg.add([i for i, b in enumerate(bones) if b == bname], 1.0, "REPLACE")
        obj.parent = rig
        obj.modifiers.new("Armature", "ARMATURE").object = rig
        return obj

    bv, bf, bb = [], [], []
    sv, sf, sb = [], [], []

    def add_ring_strip(verts, faces, bones, rings, bname):
        base = len(verts)
        n_seg = len(rings[0])
        for r in rings:
            for pt in r:
                verts.append(pt)
                bones.append(bname)
        for ri in range(len(rings) - 1):
            for j in range(n_seg):
                jn = (j + 1) % n_seg
                a = base + ri * n_seg + j
                b = base + ri * n_seg + jn
                c = base + (ri + 1) * n_seg + jn
                d = base + (ri + 1) * n_seg + j
                faces.append((a, b, c, d))

    def add_stud(verts, faces, bones, center, normal, rad, h, bname):
        ref = V((0, 0, 1)) if abs(normal.z) < 0.9 else V((1, 0, 0))
        tx = normal.cross(ref).normalized()
        ty = normal.cross(tx).normalized()
        rings = []
        for frac_h, frac_r in ((0.0, 1.0), (0.55, 0.86), (0.92, 0.42), (1.0, 0.05)):
            rings.append([
                center + normal * (h * frac_h) + (tx * cos(j * 2 * pi / 8) + ty * sin(j * 2 * pi / 8)) * (rad * frac_r)
                for j in range(8)
            ])
        add_ring_strip(verts, faces, bones, rings, bname)

    # Compute true outward dorsal normal on each hand directly from wrist->middle & index->pinky!
    dorsal_by_side = {}
    for side, sg in (("Left", 1.0), ("Right", -1.0)):
        b_fore = rig.data.bones[side + "ForeArm"]
        b_hand = rig.data.bones[side + "Hand"]
        b_idx = rig.data.bones[side + "HandIndex1"]
        b_mid = rig.data.bones[side + "HandMiddle1"]
        b_rng = rig.data.bones[side + "HandRing1"]
        b_pnk = rig.data.bones[side + "HandPinky1"]

        f_head, f_tail = b_fore.head_local.copy(), b_fore.tail_local.copy()
        f_axis = (f_tail - f_head).normalized()
        f_ref = V((0, 0, 1)) if abs(f_axis.z) < 0.9 else V((1, 0, 0))
        f_tx = f_axis.cross(f_ref).normalized()
        f_ty = f_axis.cross(f_tx).normalized()

        # 1. Rolled antique-brass vambrace wrist & elbow cuff rings
        for t_pos, rad_xy in ((0.18, 0.056), (0.84, 0.042)):
            c = f_head.lerp(f_tail, t_pos)
            rings = []
            for dz, rm in ((-0.007, 0.96), (-0.003, 1.035), (0.003, 1.035), (0.007, 0.96)):
                rings.append([
                    c + f_axis * dz + (f_tx * cos(j * 2 * pi / 20) + f_ty * sin(j * 2 * pi / 20)) * (rad_xy * rm)
                    for j in range(20)
                ])
            add_ring_strip(bv, bf, bb, rings, side + "ForeArm")

        # 2. Stitched leather cinch straps around vambrace & wrist
        for t_pos, rad_xy in ((0.38, 0.053), (0.68, 0.046), (0.94, 0.039)):
            c = f_head.lerp(f_tail, t_pos)
            rings = []
            for dz, rm in ((-0.010, 0.96), (-0.007, 1.04), (0.007, 1.04), (0.010, 0.96)):
                rings.append([
                    c + f_axis * dz + (f_tx * cos(j * 2 * pi / 20) + f_ty * sin(j * 2 * pi / 20)) * (rad_xy * rm)
                    for j in range(20)
                ])
            add_ring_strip(sv, sf, sb, rings, side + "ForeArm")

        # True dorsal direction in Blender A-pose: back of hand faces OUTWARD (+X on Left, -X on Right) & UP (+Z)!
        h_fwd = (b_mid.head_local - b_hand.head_local).normalized()
        h_across = (b_idx.head_local - b_pnk.head_local).normalized()
        h_dorsal = h_fwd.cross(h_across).normalized()
        # Outward side vector: (+sg, 0, 0.4) — verify dot > 0 so it NEVER flips toward palm!
        if h_dorsal.dot(V((sg, 0.0, 0.45))) < 0.0:
            h_dorsal = -h_dorsal
        dorsal_by_side[side] = (b_hand.head_local.copy(), b_mid.head_local.copy(), h_dorsal, (b_idx, b_mid, b_rng, b_pnk))

    # 3. Extract CONFORMAL Hammered-Steel Dorsal Plates directly from outer dorsal faces of glove_obj!
    plate_obj = glove_obj.copy()
    plate_obj.data = glove_obj.data.copy()
    plate_obj.name = "FP_KnucklePlates"
    bpy.context.collection.objects.link(plate_obj)

    vg_names = {vg.index: vg.name for vg in plate_obj.vertex_groups}
    keep_plate = set()
    stud_hits = []
    for poly in plate_obj.data.polygons:
        c = poly.center
        side = "Left" if c.x > 0.0 else "Right"
        h_wrist, h_mid, h_dorsal, k_bones = dorsal_by_side[side]
        # Check polygon is on back-of-hand zone (between wrist+22% and MCP knuckles) facing outward dorsal!
        hm = h_mid - h_wrist
        t_proj = (c - h_wrist).dot(hm) / max(1e-6, hm.length_squared)
        if 0.24 <= t_proj <= 1.02 and poly.normal.dot(h_dorsal) > 0.48:
            # Verify dominant bone is Hand or proximal finger1
            scores = {}
            for li in poly.loop_indices:
                v = plate_obj.data.vertices[plate_obj.data.loops[li].vertex_index]
                for g in v.groups:
                    bn = vg_names.get(g.group, "")
                    scores[bn] = scores.get(bn, 0.0) + g.weight
            db = max(scores.items(), key=lambda kv: kv[1])[0] if scores else ""
            if db == side + "Hand" or db in {f"{side}HandIndex1", f"{side}HandMiddle1", f"{side}HandRing1", f"{side}HandPinky1"}:
                keep_plate.add(poly.index)
                stud_hits.append((side, c.copy(), poly.normal.copy()))

    bm = bmesh.new()
    bm.from_mesh(plate_obj.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep_plate], context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.normal_update()
    # Snug +1.6mm conformal metal plate directly hugging the leather glove back!
    for v in bm.verts:
        v.co += v.normal * 0.0016
    bm.to_mesh(plate_obj.data)
    bm.free()

    bpy.ops.object.select_all(action="DESELECT")
    plate_obj.select_set(True)
    bpy.context.view_layer.objects.active = plate_obj
    sol = plate_obj.modifiers.new("PlateThick", "SOLIDIFY")
    sol.thickness = 0.0020
    sol.offset = 0.5
    bpy.ops.object.modifier_move_to_index(modifier="PlateThick", index=0)
    bpy.ops.object.modifier_apply(modifier="PlateThick")
    add_box_uv(plate_obj, scale=6.5)
    plate_obj.data.materials.clear()
    plate_obj.data.materials.append(mat_plate)

    # 4. Place 4 flush Antique-Brass Knuckle Studs directly on the closest dorsal plate polygon above each MCP joint!
    for side, (_, _, h_dorsal, k_bones) in dorsal_by_side.items():
        side_pts = [(p, n) for (s, p, n) in stud_hits if s == side]
        if not side_pts:
            continue
        for kb in k_bones:
            best_p, best_n = min(side_pts, key=lambda pn: (pn[0] - (kb.head_local + h_dorsal * 0.014)).length_squared)
            add_stud(bv, bf, bb, best_p + best_n * 0.0028, best_n, 0.0040, 0.0030, side + "Hand")

    o_brass = make_obj("FP_GauntletBrass", bv, bf, bb, mat_brass)
    o_strap = make_obj("FP_WristStraps", sv, sf, sb, mat_strap)
    return [plate_obj, o_brass, o_strap]


def build_fp_arms():
    bpy.ops.wm.open_mainfile(filepath=str(STAGE / "nord_master52.blend"))
    rig = bpy.data.objects["Armature"]
    body = bpy.data.objects["Nord_Body"]

    # 1. Enhance 2K hand skin detail (knuckle folds, warm blush, battle grit, nails)
    hand_alb, hand_nrm = enhance_hand_skin_textures(body, rig)

    # 2. Remove all non-arm objects cleanly!
    keep_objs = {"Armature", "Nord_Body", "Nord_Gambeson", "Nord_SteelVambraces"}
    for obj in list(bpy.data.objects):
        if obj.name not in keep_objs:
            bpy.data.objects.remove(obj, do_unlink=True)

    # 3. Assign enhanced hand skin material to Nord_Body
    mat_hand_skin = make_pbr_mat("Mat_FPHandSkin", hand_alb, hand_nrm, None, rough=0.62, metal=0.0)
    body.data.materials.clear()
    body.data.materials.append(mat_hand_skin)

    # Build studio PBR materials for Fingerless Battle-Gloves, Forged Plates & Brass Trim
    mat_glove = make_pbr_mat(
        "Mat_FPBattleGlove",
        OUT_DIR / "nord_glove_albedo_2k.jpg",
        OUT_DIR / "nord_glove_normal_2k.jpg",
        OUT_DIR / "nord_glove_orm_2k.jpg",
        rough=0.68, metal=0.0,
    )
    mat_plate = make_pbr_mat(
        "Mat_FPGauntletSteel",
        TEX_DIR / "armor_steel_albedo.jpg",
        TEX_DIR / "armor_steel_normal.jpg",
        TEX_DIR / "armor_steel_orm.jpg",
        rough=0.52, metal=0.84,
    )
    mat_brass = make_pbr_mat(
        "Mat_FPGauntletBrass",
        None,
        TEX_DIR / "armor_steel_normal.jpg",
        None,
        rough=0.34, metal=0.90, col=(0.74, 0.56, 0.24, 1.0),
    )

    # Helper to query dominant bone of a polygon
    def dom_bone_map(obj):
        vg_names = {vg.index: vg.name for vg in obj.vertex_groups}
        res = {}
        for poly in obj.data.polygons:
            scores = {}
            for li in poly.loop_indices:
                v = obj.data.vertices[obj.data.loops[li].vertex_index]
                for g in v.groups:
                    bn = vg_names.get(g.group, "")
                    scores[bn] = scores.get(bn, 0.0) + g.weight
            res[poly.index] = max(scores.items(), key=lambda kv: kv[1])[0] if scores else ""
        return res

    ARM_BONES = {
        "LeftArm", "LeftForeArm", "LeftHand",
        "RightArm", "RightForeArm", "RightHand",
    } | {
        f"{s}Hand{f}{k}"
        for s in ("Left", "Right")
        for f in ("Index", "Middle", "Ring", "Pinky", "Thumb")
        for k in ("1", "2", "3")
    }
    SLEEVE_BONES = {"LeftArm", "LeftForeArm", "RightArm", "RightForeArm"}
    GLOVE_BONES = {
        "LeftHand", "RightHand",
        "LeftHandIndex1", "LeftHandMiddle1", "LeftHandRing1", "LeftHandPinky1", "LeftHandThumb1",
        "RightHandIndex1", "RightHandMiddle1", "RightHandRing1", "RightHandPinky1", "RightHandThumb1",
    }

    # 4. Crop Nord_Body to ONLY Left & Right Forearms + Hands (real MPFB2 high-poly hands!)
    bm_dom = dom_bone_map(body)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.faces.ensure_lookup_table()
    drop_body = [f for f in bm.faces if bm_dom.get(f.index, "") not in ARM_BONES]
    bmesh.ops.delete(bm, geom=drop_body, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(body.data)
    bm.free()

    # 5. Crop Nord_Gambeson to ONLY Left & Right Arm Sleeves!
    gamb = bpy.data.objects["Nord_Gambeson"]
    gm_dom = dom_bone_map(gamb)
    bm = bmesh.new()
    bm.from_mesh(gamb.data)
    bm.faces.ensure_lookup_table()
    drop_gamb = [f for f in bm.faces if gm_dom.get(f.index, "") not in SLEEVE_BONES]
    bmesh.ops.delete(bm, geom=drop_gamb, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(gamb.data)
    bm.free()

    # 6. Duplicate conformal Fingerless Leather Battle-Gloves directly from real MPFB2 hands!
    body.shape_key_clear()
    glove_obj = body.copy()
    glove_obj.data = body.data.copy()
    glove_obj.name = "FP_BattleGloves"
    bpy.context.collection.objects.link(glove_obj)
    glove_obj.shape_key_clear()

    # Measure bone spans for wrist & proximal-finger trim so distal knuckles & fingertips stay EXPOSED!
    fore_spans = {}
    prox_spans = {}
    for side in ("Left", "Right"):
        bf = rig.data.bones[side + "ForeArm"]
        fore_spans[side + "ForeArm"] = (bf.head_local.copy(), bf.tail_local.copy())
        for f in ("Index", "Middle", "Ring", "Pinky", "Thumb"):
            bp = rig.data.bones[f"{side}Hand{f}1"]
            prox_spans[f"{side}Hand{f}1"] = (bp.head_local.copy(), bp.tail_local.copy())

    def proj_frac(pt, a, b):
        ab = b - a
        return (pt - a).dot(ab) / max(1e-6, ab.length_squared)

    gl_dom = dom_bone_map(glove_obj)
    keep_gl = set()
    for poly in glove_obj.data.polygons:
        db = gl_dom.get(poly.index, "")
        if db in ("LeftHand", "RightHand"):
            keep_gl.add(poly.index)
        elif db in prox_spans:
            a, b = prox_spans[db]
            if proj_frac(poly.center, a, b) <= 0.62:
                keep_gl.add(poly.index)
        elif db in fore_spans:
            a, b = fore_spans[db]
            if proj_frac(poly.center, a, b) >= 0.80:
                keep_gl.add(poly.index)

    bm = bmesh.new()
    bm.from_mesh(glove_obj.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep_gl], context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.normal_update()
    # Displace snug +2.4mm outward along anatomical hand surface normals!
    for v in bm.verts:
        v.co += v.normal * 0.0024
    bm.to_mesh(glove_obj.data)
    bm.free()

    # Add crisp thick stitched leather rim via Solidify modifier BEFORE Armature (applied cleanly!)
    bpy.ops.object.select_all(action="DESELECT")
    glove_obj.select_set(True)
    bpy.context.view_layer.objects.active = glove_obj
    sol = glove_obj.modifiers.new("ThickRim", "SOLIDIFY")
    sol.thickness = 0.0018
    sol.offset = 0.2
    bpy.ops.object.modifier_move_to_index(modifier="ThickRim", index=0)
    bpy.ops.object.modifier_apply(modifier="ThickRim")
    add_box_uv(glove_obj, scale=6.8)
    glove_obj.data.materials.clear()
    glove_obj.data.materials.append(mat_glove)

    # 7. Add Conformal Dorsal Hammered-Steel Knuckle Plates, Flush Brass Studs & Wrist Straps!
    detail_objs = build_detail_gauntlet_parts(rig, glove_obj, mat_plate, mat_brass, mat_glove)

    # 8. Export intermediate GLB -> pack external textures + bake 30-finger grip poses into fp_arms.gltf!
    bpy.ops.object.select_all(action="DESELECT")
    export_objs = [rig, body, gamb, bpy.data.objects["Nord_SteelVambraces"], glove_obj] + detail_objs
    for ob in export_objs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = rig
    raw_glb = STAGE / "fp_arms_raw.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(raw_glb),
        export_format="GLB",
        use_selection=True,
        export_skins=True,
        export_animations=False,
        export_morph=False,
        export_tangents=True,
        export_normals=True,
        export_texcoords=True,
        export_materials="EXPORT",
    )
    pack_fp_gltf(raw_glb)


def pack_fp_gltf(raw_glb: Path):
    """Unpack external VRAM-compressed textures, inject Left/RightGripSocket, and bake crisp
    30-finger articulated grip clips (fist / bow_draw / loose) into assets/nord52/fp_arms.gltf."""
    src = raw_glb.read_bytes()
    off = 20 + struct.unpack_from("<I", src, 12)[0]
    d = json.loads(src[20:off])
    main = src[off + 8:]
    views = d["bufferViews"]

    imgviews = set()
    for im in d.get("images", []):
        iv = im.pop("bufferView")
        imgviews.add(iv)
        vi = views[iv]
        a = vi.get("byteOffset", 0)
        data = main[a:a + vi["byteLength"]]
        ext = ".png" if im.pop("mimeType") == "image/png" else ".jpg"
        name = im["name"] + ext
        common = TEX_DIR / name
        local = OUT_DIR / name
        if common.exists() and common.read_bytes() == data:
            im["uri"] = "../textures/" + name
        elif local.exists():
            im["uri"] = name
        else:
            local.write_bytes(data)
            write_import_cfg(local, is_normal=("normal" in name))
            im["uri"] = name

    buf = bytearray()

    def append(data):
        idx = len(buf)
        buf.extend(data)
        buf.extend(b"\x00" * (-len(buf) % 4))
        return idx

    newviews = []
    renum = {}
    for i, view in enumerate(views):
        if i in imgviews:
            continue
        a = view.get("byteOffset", 0)
        view["byteOffset"] = append(main[a:a + view["byteLength"]])
        renum[i] = len(newviews)
        newviews.append(view)
    for acc in d["accessors"]:
        refs = [acc] + list(acc.get("sparse", {}).get(k, {}) for k in ("indices", "values"))
        for ref in refs:
            if "bufferView" in ref:
                ref["bufferView"] = renum[ref["bufferView"]]
    d["bufferViews"] = newviews

    nodes = d["nodes"]
    ids = {n["name"]: i for i, n in enumerate(nodes)}
    joints = [nodes[j]["name"] for j in d["skins"][0]["joints"]]
    rest = {k: quat_from_node(nodes[ids[k]]) for k in joints}
    tr = {k: V(nodes[ids[k]]["translation"]) for k in joints}

    palm = {}
    for side, s in (("Left", 1), ("Right", -1)):
        h = side + "Hand"
        y = (tr[h + "Index1"] - tr[h + "Pinky1"]).normalized()
        x = y.cross(Y).normalized()
        z = x.cross(y).normalized()
        palm[side] = Matrix((x, y, z)).transposed().to_quaternion()
        pos = tr[h + "Middle1"] * 0.80 - x * (s * 0.022)
        nodes[ids[h]].setdefault("children", []).append(len(nodes))
        nodes.append(dict(name=side + "GripSocket", translation=list(pos), rotation=asq(palm[side])))

    def accessor(data, kind):
        flat = data if kind == "SCALAR" else [p for row in data for p in row]
        packed = struct.pack("<%df" % len(flat), *flat)
        a = dict(bufferView=len(newviews), componentType=5126, count=len(data), type=kind)
        if kind == "SCALAR":
            a.update(min=[min(data)], max=[max(data)])
        newviews.append(dict(buffer=0, byteOffset=append(packed), byteLength=len(packed)))
        d["accessors"].append(a)
        return len(d["accessors"]) - 1

    d["animations"] = []

    def add_anim(name, poses):
        ss, cc = [], []
        times = accessor([0.0, 1.0], "SCALAR")
        for k in poses[0]:
            qs = [p[k].normalized() for p in poses]
            if qs[1].dot(qs[0]) < 0:
                qs[1].negate()
            cc.append(dict(sampler=len(ss), target=dict(node=ids[k], path="rotation")))
            ss.append(dict(input=times, output=accessor([asq(q) for q in qs], "VEC4"), interpolation="LINEAR"))
        d["animations"].append(dict(name=name, samplers=ss, channels=cc))

    # Bake crisp 30-finger articulated grip poses:
    # - fist: strong sword & shield grip (tight fingers + opposable thumb lock!)
    # - bow_draw: left wraps riser with thumb-saddle arrow shelf; right hooks bowstring in Mediterranean 3-finger draw!
    # - loose: relaxed athletic half-fist on empty left hand
    for name in ("fist", "bow_draw", "loose"):
        p = {}
        for side, s in (("Left", 1), ("Right", -1)):
            for j, f in enumerate(("Index", "Middle", "Ring", "Pinky", "Thumb")):
                gp = Quaternion()
                base = side + "Hand" + f
                for i in range(3):
                    k = base + str(i + 1)
                    g = gp @ rest[k]
                    curl = -s
                    if f == "Thumb":
                        if name == "bow_draw" and s == 1:
                            # Left thumb wraps high over upper-left riser forming authentic arrow shelf!
                            vec = [(0.35, 0.25, 0.90), (0.68, 0.05, 0.72), (0.20, -0.35, 0.91)][i]
                        elif name == "bow_draw" and s == -1:
                            # Right thumb relaxed tucked inside palm!
                            vec = [(0.52, -0.10, 0.85), (0.85, -0.25, 0.46), (0.20, -0.78, 0.58)][i]
                        else:
                            vec = [(0.46, 0.06, 0.88), (0.88, -0.16, 0.48), (-0.22, -0.76, 0.58)][i]
                    else:
                        vec = [(0.92, 0.0, 0.34), (0.82, 0.0, -0.58), (-0.24, 0.0, -0.95)][i]
                        if j == 3:
                            vec = [(0.84, 0.07, 0.42), (0.76, 0.0, -0.62), (-0.16, 0.0, -0.98)][i]
                        if name == "bow_draw" and s == -1:
                            # Mediterranean 3-finger string hook on Index/Middle/Ring; Pinky curled snugly!
                            if j < 3:
                                vec = [(0.58, 0.0, 0.82), (0.94, 0.0, -0.18), (0.18, 0.0, -0.96)][i]
                            else:
                                vec = [(0.92, 0.08, 0.32), (0.80, 0.0, -0.58), (-0.24, 0.0, -0.95)][i]
                    target = palm[side] @ V((vec[0] * curl, vec[1], vec[2])).normalized()
                    q = (g @ Y).rotation_difference(target) @ g
                    if name == "loose" and s == 1:
                        q = g.slerp(q, 0.55)
                    p[k] = gp.inverted() @ q
                    gp = q
        add_anim(name, [p, p])

    d["buffers"] = [dict(byteLength=len(buf), uri="fp_arms.bin")]
    (OUT_DIR / "fp_arms.bin").write_bytes(buf)
    (OUT_DIR / "fp_arms.gltf").write_text(json.dumps(d, separators=(",", ":")), encoding="utf8")
    print("FP_ARMS_READY", len(d["animations"]), len(buf), [im["uri"] for im in d["images"]])


if __name__ == "__main__":
    build_fp_arms()
