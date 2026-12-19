r"""Headless Blender 5.2.5 LTS Cleaner & Optimizer for TRELLIS.2 / TripoSG 3D Assets.

Strictly enforces RX 590 triangle budgets, real-world meters scale, exact weapon grip / floor
origins, clean normals, and Godot 4.8-ready glTF/GLB export!

Run via Blender 5.2.5 LTS:
  & 'D:\Games\blender-5.2.5-windows-x64\blender.exe' --background --python tools/g4_pipeline/clean_g4_meshes.py -- --src "G:\我的云端硬盘\H3_Batch\IronBastion_G4\03_meshes_out"
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import bpy
from mathutils import Vector

PROJECT = Path(__file__).resolve().parents[2]
JOBS_PATH = Path(__file__).parent / "iron_bastion_g4_jobs.json"


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _join_all_meshes() -> bpy.types.Object:
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError("No mesh objects imported from GLB!")
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.active_object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def _mesh_tri_count(obj: bpy.types.Object) -> int:
    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    me = ev.to_mesh()
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    ev.to_mesh_clear()
    return n


def _clean_and_export(src_glb: Path, job: dict) -> None:
    _clear_scene()
    bpy.ops.import_scene.gltf(filepath=str(src_glb))
    obj = _join_all_meshes()
    obj.name = job["id"]

    # 1. Remove duplicate vertices & degenerate faces
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0005)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    # 2. Enforce strict RX 590 triangle budget via Decimate modifier
    raw_tris = _mesh_tri_count(obj)
    target_tris = int(job["target_tris"])
    if raw_tris > target_tris:
        ratio = max(0.02, float(target_tris) / float(raw_tris))
        mod = obj.modifiers.new(name="RX590Decimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)

    # 3. Scale to exact real-world meters (height along Blender +Z -> glTF +Y!)
    bb = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    xs = [v.x for v in bb]
    ys = [v.y for v in bb]
    zs = [v.z for v in bb]
    cur_h = max(1e-4, max(zs) - min(zs))
    scale_f = float(job["real_height_m"]) / cur_h
    obj.scale = (scale_f, scale_f, scale_f)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    # 4. Exact origin alignment matching IronBastion3D conventions
    bb = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    xs = [v.x for v in bb]
    ys = [v.y for v in bb]
    zs = [v.z for v in bb]
    cx, cy, cz = (min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, (min(zs) + max(zs)) * 0.5
    mode = job.get("align_mode", "bottom_center")
    if mode == "bottom_center":
        shift = Vector((-cx, -cy, -min(zs)))
    elif mode == "sword_grip":
        # Sword grip sits ~18% up from pommel (matches nord_sword.gltf leather grip at Y=0, blade up +Y!)
        grip_z = min(zs) + (max(zs) - min(zs)) * 0.175
        shift = Vector((-cx, -cy, -grip_z))
    elif mode == "center_back":
        shift = Vector((-cx, -max(ys), -cz))
    else:
        shift = Vector((-cx, -cy, -cz))
    obj.location += shift
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)

    # Smooth shade with sharp-edge auto-angle look
    bpy.ops.object.shade_smooth()

    # 5. Resize embedded textures to budget (tex_size) to save RX 590 VRAM & PCK size!
    max_tex = int(job.get("tex_size", 1024))
    for img in bpy.data.images:
        if img.size[0] > max_tex or img.size[1] > max_tex:
            img.scale(min(max_tex, img.size[0]), min(max_tex, img.size[1]))

    final_tris = _mesh_tri_count(obj)
    dst = PROJECT / job["target_rel"]
    dst.parent.mkdir(parents=True, exist_ok=True)
    export_fmt = "GLTF_SEPARATE" if dst.suffix.lower() == ".gltf" else "GLB"
    bpy.ops.export_scene.gltf(
        filepath=str(dst),
        export_format=export_fmt,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_yup=True,
    )
    print(f"  [MESH] {job['id']:20s} {raw_tris:7d} -> {final_tris:5d} tris (budget {target_tris}) -> {dst.relative_to(PROJECT)}")


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True, help="Folder containing G4 03_meshes_out/<id>.glb")
    ap.add_argument("--only", default="", help="Optional comma-separated subset of job ids")
    args = ap.parse_args(argv)
    src_dir = Path(args.src)
    only_set = {x.strip() for x in args.only.split(",") if x.strip()}
    jobs = json.loads(JOBS_PATH.read_text(encoding="utf8"))["stage_2_mesh3d"]

    done = 0
    for j in jobs:
        if only_set and j["id"] not in only_set:
            continue
        cand = src_dir / f"{j['id']}.glb"
        if not cand.exists():
            print(f"  [SKIP] missing {cand}")
            continue
        _clean_and_export(cand, j)
        done += 1
    print(f"G4_MESH_CLEAN_DONE count={done}")


if __name__ == "__main__":
    main()
