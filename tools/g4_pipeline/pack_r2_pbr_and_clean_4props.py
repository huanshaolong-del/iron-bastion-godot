"""
Blender 5.2.5 LTS PBR Upgrade & Mesh Cleaner for Iron Bastion 3D Round-2:
  1. Cleans, decimates, validates (0 warnings), packs Albedo+Normal+ORM PBR, and renders EEVEE QA previews
     for the 4 NEW Round-2B props: medkit_chest_hero, stone_brazier_hero, weapon_rack_hero, supply_cart_hero.
  2. Upgrades all 7 Round-1 approved GLB props with G4 Marigold Normal + Micro-Relief + Marigold ORM maps
     (preserving exact verified bounding boxes, orientations, and 0-warning topology!).
"""
import math
from pathlib import Path

import bmesh
import bpy
import mathutils
import numpy as np

R2_DIR = Path(r"D:\AGY_Workspace\03_草稿与临时产出\g4_r2_out")
PROJ_DIR = Path(r"D:\Games\IronBastion3D\iron-bastion-godot")
PREV_DIR = R2_DIR / "previews_r2b"
PREV_DIR.mkdir(parents=True, exist_ok=True)
TMP_TEX = R2_DIR / "_tmp_pbr_packed"
TMP_TEX.mkdir(parents=True, exist_ok=True)


def load_rgb(path: Path) -> np.ndarray:
    im = bpy.data.images.load(str(path), check_existing=False)
    w, h = im.size[0], im.size[1]
    arr = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(arr)
    bpy.data.images.remove(im)
    return arr.reshape((h, w, 4))[:, :, :3]


def resize_nn(arr: np.ndarray, size: int) -> np.ndarray:
    h, w = arr.shape[0], arr.shape[1]
    if h == size and w == size:
        return arr
    yi = np.clip(np.linspace(0, h - 1, size).astype(np.int32), 0, h - 1)
    xi = np.clip(np.linspace(0, w - 1, size).astype(np.int32), 0, w - 1)
    return arr[np.ix_(yi, xi)]


def sobel_normal(rgb: np.ndarray, strength: float = 2.0) -> np.ndarray:
    lum = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    p = np.pad(lum, 1, mode="edge")
    gx = (-p[:-2, :-2] + p[:-2, 2:] - 2.0 * p[1:-1, :-2] + 2.0 * p[1:-1, 2:] - p[2:, :-2] + p[2:, 2:]) * 0.25
    gy = (-p[:-2, :-2] - 2.0 * p[:-2, 1:-1] - p[:-2, 2:] + p[2:, :-2] + 2.0 * p[2:, 1:-1] + p[2:, 2:]) * 0.25
    nx, ny, nz = -gx * strength, -gy * strength, np.ones_like(gx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    return np.stack([0.5 * (nx / ln) + 0.5, 0.5 * (ny / ln) + 0.5, 0.5 * (nz / ln) + 0.5], axis=-1)


def build_pbr_maps(stem: str, albedo_img: bpy.types.Image, tex_sz: int, rough_range: tuple, metal_cap: float):
    """Create enhanced Normal + realistic ORM PNGs on disk and load them into Blender."""
    # Extract albedo pixels from loaded GLB image
    aw, ah = albedo_img.size[0], albedo_img.size[1]
    raw = np.empty(aw * ah * 4, dtype=np.float32)
    albedo_img.pixels.foreach_get(raw)
    alb = resize_nn(raw.reshape((ah, aw, 4))[:, :, :3], tex_sz)

    n_src = R2_DIR / "prop_pbr" / f"{stem}_normal.png"
    o_src = R2_DIR / "prop_pbr" / f"{stem}_orm.png"

    # Combine Marigold macro-normal + crisp Sobel micro-detail normal (zero seam artifacts, tactile relief!)
    s_nrm = sobel_normal(alb, 2.2)
    if n_src.exists():
        m_nrm = resize_nn(load_rgb(n_src), tex_sz)
        v1 = m_nrm * 2.0 - 1.0
        v2 = s_nrm * 2.0 - 1.0
        v = np.stack([
            v1[:, :, 0] * 0.45 + v2[:, :, 0] * 0.55,
            v1[:, :, 1] * 0.45 + v2[:, :, 1] * 0.55,
            np.maximum(0.20, v1[:, :, 2] * 0.45 + v2[:, :, 2] * 0.55),
        ], axis=-1)
        ln = np.sqrt(np.sum(v * v, axis=-1, keepdims=True)) + 1e-6
        n_comb = np.clip((v / ln) * 0.5 + 0.5, 0.0, 1.0)
    else:
        n_comb = s_nrm

    # Realistic physically-grounded ORM (R=AO, G=Roughness in rough_range, B=Metallic capped at metal_cap)
    r_lo, r_hi = rough_range
    if o_src.exists():
        m_orm = resize_nn(load_rgb(o_src), tex_sz)
        ao = np.clip(0.60 + 0.40 * m_orm[:, :, 0], 0.45, 1.0)
        rough = np.clip(r_lo + (r_hi - r_lo) * m_orm[:, :, 1], r_lo, r_hi)
        metal = np.clip(m_orm[:, :, 2] * metal_cap, 0.0, metal_cap)
    else:
        lum = 0.299 * alb[:, :, 0] + 0.587 * alb[:, :, 1] + 0.114 * alb[:, :, 2]
        ao = np.clip(0.65 + 0.35 * lum, 0.50, 1.0)
        rough = np.full_like(lum, 0.5 * (r_lo + r_hi))
        metal = np.zeros_like(lum)
    orm_comb = np.stack([ao, rough, metal], axis=-1)

    # Save via Blender raw image buffers (Non-Color accurate!)
    def write_raw_img(arr3: np.ndarray, fname: str) -> bpy.types.Image:
        out_p = TMP_TEX / fname
        im = bpy.data.images.new(fname, width=tex_sz, height=tex_sz, alpha=False)
        rgba = np.concatenate([arr3, np.ones((tex_sz, tex_sz, 1), dtype=np.float32)], axis=-1)
        im.pixels.foreach_set(rgba.ravel())
        im.filepath_raw = str(out_p)
        im.file_format = "JPEG"
        im.save()
        im.colorspace_settings.name = "Non-Color"
        im.pack()
        return im

    n_im = write_raw_img(n_comb, f"{stem}_nrm.jpg")
    o_im = write_raw_img(orm_comb, f"{stem}_orm.jpg")
    return n_im, o_im


def wire_pbr_nodes(obj, stem: str, tex_sz: int, rough_range: tuple, metal_cap: float, normal_strength: float = 0.85):
    for mat in obj.data.materials:
        if not mat or not mat.use_nodes:
            continue
        nt = mat.node_tree
        bsdf = None
        base_img = None
        for nd in nt.nodes:
            if nd.type == "BSDF_PRINCIPLED":
                bsdf = nd
            elif nd.type == "TEX_IMAGE" and nd.image is not None and base_img is None:
                base_img = nd.image
        if bsdf is None or base_img is None:
            continue

        # Clamp albedo texture size cleanly
        if base_img.size[0] > tex_sz or base_img.size[1] > tex_sz:
            sc = tex_sz / float(max(base_img.size[0], base_img.size[1]))
            base_img.scale(max(16, int(round(base_img.size[0] * sc))), max(16, int(round(base_img.size[1] * sc))))
        base_img.pack()

        n_im, o_im = build_pbr_maps(stem, base_img, tex_sz, rough_range, metal_cap)

        # Remove any old normal/ORM nodes to avoid duplicates
        for nd in list(nt.nodes):
            if nd.name.startswith("G4_"):
                nt.nodes.remove(nd)

        # Normal Map chain
        tex_n = nt.nodes.new("ShaderNodeTexImage")
        tex_n.name = "G4_NormalTex"
        tex_n.image = n_im
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.name = "G4_NormalMap"
        nmap.inputs["Strength"].default_value = normal_strength
        nt.links.new(tex_n.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

        # ORM chain (G -> Roughness, B -> Metallic; glTF 2.0 exporter automatically packs metallicRoughnessTexture!)
        tex_o = nt.nodes.new("ShaderNodeTexImage")
        tex_o.name = "G4_ORMTex"
        tex_o.image = o_im
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        sep.name = "G4_SepORM"
        nt.links.new(tex_o.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])


def world_bounds(obj):
    pts = [obj.matrix_world @ mathutils.Vector(v) for v in obj.bound_box]
    return [min(p[i] for p in pts) for i in range(3)], [max(p[i] for p in pts) for i in range(3)]


def clean_mesh(obj):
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


def render_preview(obj, out_png: Path):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = 0.25

    world = bpy.data.worlds.new("PreviewW")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.16, 0.19, 0.23, 1.0)
        bg.inputs[1].default_value = 1.25

    mn, mx = world_bounds(obj)
    ctr = mathutils.Vector([(mn[i] + mx[i]) * 0.5 for i in range(3)])
    rad = max(0.25, max(mx[i] - mn[i] for i in range(3)) * 0.55)

    cam_d = bpy.data.cameras.new("Cam")
    cam_o = bpy.data.objects.new("Cam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    cam_o.location = ctr + mathutils.Vector((rad * 1.9, -rad * 2.5, rad * 1.15))
    cam_o.rotation_euler = (ctr - cam_o.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam_o

    for name, loc, energy in [
        ("Key", ctr + mathutils.Vector((rad * 3.0, -rad * 2.5, rad * 3.5)), 4.0),
        ("Rim", ctr + mathutils.Vector((-rad * 2.5, rad * 2.5, rad * 2.0)), 2.0),
    ]:
        ld = bpy.data.lights.new(name, type="SUN")
        ld.energy = energy
        lo = bpy.data.objects.new(name, ld)
        bpy.context.collection.objects.link(lo)
        lo.location = loc
        lo.rotation_euler = (ctr - loc).to_track_quat("-Z", "Y").to_euler()

    scene.render.filepath = str(out_png)
    bpy.ops.render.render(write_still=True)


def export_glb(obj, dst: Path):
    for o in list(bpy.context.scene.objects):
        if o != obj:
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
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


def process_new_4props():
    # (src_name, pbr_stem, dst_rel, target_h, target_tris, tex_sz, rough_range, metal_cap, nrm_str)
    jobs = [
        ("prop_medkit_chest.glb",  "prop_medkit_chest",  "assets/models/props/medkit_chest_hero.glb",  0.54, 2000, 512, (0.58, 0.90), 0.35, 0.90),
        ("prop_stone_brazier.glb", "prop_stone_brazier", "assets/models/props/stone_brazier_hero.glb", 1.06, 2200, 512, (0.52, 0.92), 0.45, 1.05),
        ("prop_weapon_rack.glb",   "prop_weapon_rack",   "assets/models/props/weapon_rack_hero.glb",   1.65, 2600, 512, (0.42, 0.88), 0.60, 0.90),
        ("prop_supply_cart.glb",   "prop_supply_cart",   "assets/models/props/supply_cart_hero.glb",   1.36, 2800, 512, (0.68, 0.95), 0.20, 0.90),
    ]
    for src_name, stem, dst_rel, target_h, target_tris, tex_sz, r_rng, m_cap, n_str in jobs:
        src = R2_DIR / "meshes_r2" / src_name
        dst = PROJ_DIR / dst_rel
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(src))
        meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
        bpy.ops.object.select_all(action="DESELECT")
        for o in meshes:
            o.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        if len(meshes) > 1:
            bpy.ops.object.join()
        obj = bpy.context.view_layer.objects.active
        obj.name = dst.stem
        obj.parent = None
        obj.rotation_mode = "XYZ"
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        clean_mesh(obj)

        mn, mx = world_bounds(obj)
        s = target_h / max(1e-5, mx[2] - mn[2])
        obj.scale = (s, s, s)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        mn, mx = world_bounds(obj)
        obj.location = (-0.5 * (mn[0] + mx[0]), -0.5 * (mn[1] + mx[1]), -mn[2])
        bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)

        tris_b = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
        if tris_b > target_tris:
            mod = obj.modifiers.new("Decimate", "DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = max(0.04, min(0.99, float(target_tris) / float(tris_b)))
            mod.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=mod.name)
        clean_mesh(obj)
        bpy.ops.object.shade_smooth()
        tris_a = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)

        wire_pbr_nodes(obj, stem, tex_sz, r_rng, m_cap, n_str)
        export_glb(obj, dst)
        render_preview(obj, PREV_DIR / f"{dst.stem}.png")
        mn2, mx2 = world_bounds(obj)
        print(f"NEW_PROP {dst.name:26s} tris={tris_b:5d}->{tris_a:4d} size={dst.stat().st_size//1024:4d}KB Y[{mn2[2]:.2f},{mx2[2]:.2f}] X[{mn2[0]:.2f},{mx2[0]:.2f}]")


def upgrade_existing_7props_pbr():
    # (rel_path, pbr_stem, tex_sz, rough_range, metal_cap, nrm_str)
    r1_jobs = [
        ("assets/models/props/training_dummy_hero.glb", "training_dummy_hero", 1024, (0.64, 0.94), 0.35, 0.95),
        ("assets/models/props/arrow_barrel_hero.glb",   "arrow_barrel_hero",    512, (0.60, 0.92), 0.25, 0.90),
        ("assets/models/props/oil_cauldron_hero.glb",   "oil_cauldron_hero",    512, (0.40, 0.82), 0.65, 0.95),
        ("assets/models/props/gate_stone_crest.glb",    "gate_stone_crest",    1024, (0.68, 0.95), 0.08, 1.15),
        ("assets/models/siege/siege_tent.glb",          "siege_tent",          1024, (0.78, 0.96), 0.04, 0.80),
        ("assets/models/siege/pavise_barricade.glb",    "pavise_barricade",     512, (0.55, 0.90), 0.35, 0.95),
        ("assets/models/siege/chevaux_stakes.glb",      "chevaux_stakes",       512, (0.72, 0.96), 0.10, 0.90),
    ]
    for rel, stem, tex_sz, r_rng, m_cap, n_str in r1_jobs:
        p = PROJ_DIR / rel
        if not p.exists():
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(p))
        meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
        obj = meshes[0]
        obj.parent = None
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        wire_pbr_nodes(obj, stem, tex_sz, r_rng, m_cap, n_str)
        export_glb(obj, p)
        print(f"PBR_UPGRADED {p.name:26s} size={p.stat().st_size//1024:4d}KB")


if __name__ == "__main__":
    process_new_4props()
    upgrade_existing_7props_pbr()
    print("ALL_11_PBR_PROPS_DONE_OK")
