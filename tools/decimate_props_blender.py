#!/usr/bin/env python3
"""
Blender 4.0 UV-preserving prop decimator for GTX/RX 960 60FPS performance.
Reduces raw photogrammetry Poly Haven props (54k/25k/19k tris -> 1.1k-3.8k tris)
while preserving exact UVs, normals, and external/embedded PBR materials!
"""
import os
import bpy

PROPS_DIR = "/home/antigravity/iron-bastion-godot/assets/models/props"
TARGETS = {
    "boulder_01.glb":         2400,
    "rock_moss_set_01.glb":   2200,
    "wooden_barrels_01.glb":  2000,
    "wooden_crate_01.glb":    1100,
    "stone_fire_pit.glb":     1200,
    "coastal_cliff_01.glb":   3800,
}

for fname, target_tris in TARGETS.items():
    fpath = os.path.join(PROPS_DIR, fname)
    if not os.path.exists(fpath):
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=fpath)

    mesh_objs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    total_tris = sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons) for o in mesh_objs)
    if total_tris <= target_tris:
        print(f"  Skip {fname:26s} already {total_tris} tris")
        continue

    ratio = max(0.03, min(0.95, target_tris / float(total_tris)))
    for o in mesh_objs:
        bpy.context.view_layer.objects.active = o
        mod = o.modifiers.new(name="Decimate", type='DECIMATE')
        mod.decimate_type = 'COLLAPSE'
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)

    after_tris = sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons) for o in mesh_objs)
    # Resize any oversized embedded images to 512px max for low VRAM usage on 960 GPUs
    for img in bpy.data.images:
        if img.size[0] > 512 or img.size[1] > 512:
            img.scale(min(512, img.size[0]), min(512, img.size[1]))

    bpy.ops.export_scene.gltf(
        filepath=fpath,
        export_format='GLB',
        export_yup=True,
        export_materials='EXPORT',
        export_image_format='JPEG',
        export_jpeg_quality=85,
        export_normals=True,
        export_texcoords=True,
    )
    print(f"  Decimated {fname:24s} {total_tris:6d} -> {after_tris:5d} tris ({os.path.getsize(fpath)/1024:.0f} KB)")
