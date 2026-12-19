"""
Clean, validate, scale, orient, and export the 7 QA-approved G4 TRELLIS 3D meshes
into D:\Games\IronBastion3D\iron-bastion-godot\assets\models\.
Run via:
  "D:\Games\blender-5.2.5-windows-x64\blender.exe" --background --python export_approved_g4_meshes.py
"""
import math
import os
from pathlib import Path

import bmesh
import bpy
import mathutils

SRC_DIR = Path(r"G:\我的云端硬盘\H3_Batch\IronBastion_G4\03_meshes_out")
PROJ_DIR = Path(r"D:\Games\IronBastion3D\iron-bastion-godot")

# Each job: (src_glb, dst_rel_path, target_h, scale_xyz_mult, rot_z_deg, pivot_mode, target_tris, tex_max, z_embed)
# Note Blender -> glTF/Godot Y-up:
#   Blender +X -> Godot +X
#   Blender +Z -> Godot +Y (Up)
#   Blender -Y -> Godot +Z (Forward toward valley / camera in preview)
#   Blender +Y -> Godot -Z (Toward castle wall / player at z=0 in gym)
JOBS = [
    ("prop_straw_dummy.glb",  "assets/models/props/training_dummy_hero.glb", 1.92, (0.95, 0.95, 1.0),   0.0, "base",        3000, 1024, 0.00),
    ("prop_arrow_barrel.glb", "assets/models/props/arrow_barrel_hero.glb",   1.22, (1.00, 1.00, 1.0),   0.0, "base",        2400, 1024, 0.00),
    ("prop_oil_cauldron.glb", "assets/models/props/oil_cauldron_hero.glb",   0.98, (1.00, 1.00, 1.0),   0.0, "base",        2200, 1024, 0.00),
    ("prop_gate_crest.glb",   "assets/models/props/gate_stone_crest.glb",    2.15, (1.00, 0.72, 1.0),   0.0, "back_center", 2200, 1024, 0.00),
    ("siege_tent.glb",        "assets/models/siege/siege_tent.glb",          3.30, (1.00, 1.00, 1.0),   0.0, "base",        2400, 1024, 0.06),
    ("siege_pavise.glb",      "assets/models/siege/pavise_barricade.glb",    1.92, (1.24, 1.00, 1.0),   0.0, "base",        1800, 1024, 0.04),
    ("siege_stakes.glb",      "assets/models/siege/chevaux_stakes.glb",      1.58, (1.12, 1.00, 1.0),   0.0, "base",        1800, 1024, 0.05),
]


def world_bounds(obj):
    pts = [obj.matrix_world @ mathutils.Vector(v) for v in obj.bound_box]
    mn = [min(p[i] for p in pts) for i in range(3)]
    mx = [max(p[i] for p in pts) for i in range(3)]
    return mn, mx


def clean_mesh_geometry(obj):
    me = obj.data
    me.validate(verbose=False, clean_customdata=False)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0015)
    bmesh.ops.dissolve_degenerate(bm, dist=0.0005, edges=bm.edges)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.validate(verbose=False, clean_customdata=False)
    me.update()


def process_one(job):
    src_name, dst_rel, target_h, smult, rot_z_deg, pivot_mode, target_tris, tex_max, z_embed = job
    src = SRC_DIR / src_name
    dst = PROJ_DIR / dst_rel
    dst.parent.mkdir(parents=True, exist_ok=True)
    if not src.exists():
        raise FileNotFoundError(f"Missing source mesh: {src}")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src))

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No mesh objects in {src}")

    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = dst.stem

    # Unparent and apply import transforms cleanly
    obj.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Initial mesh cleanup & validation BEFORE decimation
    clean_mesh_geometry(obj)

    # Rotate to desired facing
    if abs(rot_z_deg) > 1e-3:
        obj.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

    # Scale to exact target height + axis multiplier
    mn, mx = world_bounds(obj)
    cur_h = max(1e-5, mx[2] - mn[2])
    s = target_h / cur_h
    obj.scale = (s * smult[0], s * smult[1], s * smult[2])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    # Align pivot cleanly
    mn, mx = world_bounds(obj)
    cx = 0.5 * (mn[0] + mx[0])
    cy = 0.5 * (mn[1] + mx[1])
    cz = 0.5 * (mn[2] + mx[2])
    if pivot_mode == "base":
        obj.location = (-cx, -cy, -mn[2] - z_embed)
    elif pivot_mode == "back_center":
        # Rear stone back sits flush at Blender Y=0 (Godot Z=0), face extends into Blender -Y (Godot +Z)
        obj.location = (-cx, -mx[1] + 0.04, -cz)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)

    # Decimate safely while preserving UVs and silhouette
    tris_before = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    if tris_before > target_tris:
        mod = obj.modifiers.new("Decimate", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = max(0.04, min(0.99, float(target_tris) / float(tris_before)))
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)

    # Final validation after decimation so glTF export emits ZERO warnings!
    clean_mesh_geometry(obj)
    tris_after = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)

    # Shade smooth with clean normals
    bpy.ops.object.shade_smooth()

    # Clamp embedded texture size & tune PBR roughness slightly for medieval realism
    tex_info = []
    for img in list(bpy.data.images):
        w, h = img.size[0], img.size[1]
        if w > tex_max or h > tex_max:
            sc = tex_max / float(max(w, h))
            img.scale(max(16, int(round(w * sc))), max(16, int(round(h * sc))))
        img.pack()
        tex_info.append(f"{img.size[0]}x{img.size[1]}")

    for mat in bpy.data.materials:
        if mat and mat.use_nodes:
            for node in mat.node_tree.nodes:
                if node.type == "BSDF_PRINCIPLED":
                    # Avoid overly glossy plastic look on medieval stone/wood/canvas
                    r_inp = node.inputs.get("Roughness")
                    if r_inp and not r_inp.is_linked and r_inp.default_value < 0.58:
                        r_inp.default_value = 0.72
                    m_inp = node.inputs.get("Metallic")
                    if m_inp and not m_inp.is_linked and m_inp.default_value > 0.35:
                        m_inp.default_value = 0.18

    # Delete any stray cameras/lights
    for o in list(bpy.context.scene.objects):
        if o != obj:
            bpy.data.objects.remove(o, do_unlink=True)

    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=str(dst),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_image_quality=88,
    )

    mn2, mx2 = world_bounds(obj)
    sz = [mx2[i] - mn2[i] for i in range(3)]
    kb = dst.stat().st_size // 1024
    # Report in Godot coordinates: X=bl_X, Y=bl_Z, Z=-bl_Y
    print(
        f"EXPORTED {dst.name:28s} tris={tris_before:5d}->{tris_after:4d} "
        f"size={kb:4d}KB tex={tex_info} "
        f"godot_bbox=X[{mn2[0]:.2f},{mx2[0]:.2f}] Y[{mn2[2]:.2f},{mx2[2]:.2f}] Z[{-mx2[1]:.2f},{-mn2[1]:.2f}]"
    )


if __name__ == "__main__":
    for job in JOBS:
        process_one(job)
    print("ALL_7_APPROVED_MESHES_EXPORTED_OK")
