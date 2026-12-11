#!/usr/bin/env python3
"""
Blender 4.0 Headless Sculptor for:
1. Rolling 3D Northern Calradian Alpine Siege Valley Terrain (with 4-channel vertex-color PBR splat weights!)
2. Heavy Medieval Siege Engines (Wheeled 3-Story Siege Tower, Roofed Battering Ram, Iron-Hooked Siege Ladder,
   Draped Medieval War Tent, Archer Pavise Mantlet, Sharpened Chevaux-de-Frise Stakes)
3. Museum-Grade Sculpted 3D Medieval Weapons & Shields (Arming Sword, Bearded Dane Axe, 2H Halberd,
   Laminated Recurve Warbow, Steel-Prod Siege Crossbow, Domed Oak Nord/Imperial Shields, Feathered War Arrow)
"""
import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = "/home/antigravity/iron-bastion-godot/assets/models"
ENV_DIR = os.path.join(ROOT, "env")
SIEGE_DIR = os.path.join(ROOT, "siege")
WEP_DIR = os.path.join(ROOT, "weapons")
for d in (ENV_DIR, SIEGE_DIR, WEP_DIR):
    os.makedirs(d, exist_ok=True)


def to_bl(x, y, z):
    return Vector((x, -z, y))


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, col=(0.5, 0.5, 0.5, 1.0), rough=0.8, metal=0.0):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    return m


def apply_box_uv(bm, scale=0.5):
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for lp in f.loops:
            c = lp.vert.co
            if az >= ax and az >= ay:
                lp[uv_layer].uv = (c.x * scale, c.y * scale)
            elif ax >= ay and ax >= az:
                lp[uv_layer].uv = (c.y * scale, c.z * scale)
            else:
                lp[uv_layer].uv = (c.x * scale, c.z * scale)


def merge_bmesh(dst, src):
    vmap = {v: dst.verts.new(v.co) for v in src.verts}
    for f in src.faces:
        try:
            dst.faces.new([vmap[v] for v in f.verts])
        except ValueError:
            pass
    src.free()


def add_box(bm, cx, cy, cz, sx, sy, sz, rx=0.0, ry=0.0, rz=0.0, bevel=0.0):
    t = bmesh.new()
    bmesh.ops.create_cube(t, size=1.0)
    for v in t.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sz, v.co.z * sy))
    if bevel > 0.0:
        bmesh.ops.bevel(t, geom=list(t.edges), offset=bevel, segments=2, affect='EDGES', clamp_overlap=True)
    rot_m = Matrix.Rotation(ry, 4, 'Z') @ Matrix.Rotation(rx, 4, 'X') @ Matrix.Rotation(-rz, 4, 'Y')
    bmesh.ops.transform(t, matrix=Matrix.Translation(to_bl(cx, cy, cz)) @ rot_m, verts=t.verts)
    merge_bmesh(bm, t)


def add_cyl(bm, cx, cy, cz, r1, r2, h, segs=12, rx=0.0, ry=0.0, rz=0.0):
    t = bmesh.new()
    bmesh.ops.create_cone(t, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=h)
    rot_m = Matrix.Rotation(ry, 4, 'Z') @ Matrix.Rotation(rx, 4, 'X') @ Matrix.Rotation(-rz, 4, 'Y')
    bmesh.ops.transform(t, matrix=Matrix.Translation(to_bl(cx, cy, cz)) @ rot_m, verts=t.verts)
    merge_bmesh(bm, t)


def export_bmeshes(out_path, parts, uv_scales, smooth_keys=()):
    for key, (bm, mat) in parts.items():
        if len(bm.verts) == 0:
            bm.free()
            continue
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        apply_box_uv(bm, uv_scales.get(key, 1.0))
        mesh = bpy.data.meshes.new(key)
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(mat)
        if key in smooth_keys:
            mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        obj = bpy.data.objects.new(key, mesh)
        bpy.context.collection.objects.link(obj)
    bpy.ops.export_scene.gltf(
        filepath=out_path, export_format='GLB', export_yup=True,
        export_materials='EXPORT', export_normals=True, export_texcoords=True, export_colors=True
    )
    print(f"  Exported {os.path.basename(out_path):24s} ({os.path.getsize(out_path)/1024:.1f} KB)")


# ==================== 1. ROLLING 3D CALRADIAN SIEGE VALLEY TERRAIN ====================
def build_siege_valley():
    reset_scene()
    mat = make_mat("Mat_SiegeValleyTerrain", (0.4, 0.35, 0.28, 1.0), 0.92, 0.0)
    bm = bmesh.new()
    N = 128
    SIZE = 280.0
    HALF = SIZE * 0.5

    def terrain_height(x, z):
        # Broad open siege valley & courtyard floor around fortress, rising organically into craggy ridged Alpine ranges!
        dx_arena = max(0.0, abs(x) - 36.0)
        dz_front = max(0.0, z - 46.0)
        dz_back = max(0.0, -48.0 - z)
        arena_dist = math.hypot(dx_arena * 0.90, max(dz_front * 0.68, dz_back * 0.62))

        # Ridged multi-octave FBM alpine mountain ranges (craggy realistic ridges, NEVER pointy cones!)
        ridge_base = max(0.0, (arena_dist - 4.0) * 0.34)
        ridge_pow = min(34.0, (ridge_base ** 1.15) * 0.85)
        r1 = 1.0 - abs(math.sin(x * 0.026 + z * 0.019 + 0.8))
        r2 = 1.0 - abs(math.cos(x * 0.055 - z * 0.044 - 0.3))
        r3 = math.sin(x * 0.11 + z * 0.085) * 0.5 + 0.5
        r4 = math.cos(x * 0.21 - z * 0.17) * 0.22
        fbm = 0.52 * r1 + 0.30 * r2 + 0.18 * r3
        mountain = ridge_pow * (0.55 + 0.68 * fbm) + max(0.0, arena_dist - 12.0) * 0.11 * r4

        # Subtle battlefield wheel-ruts & shallow siege trenches in the mud approach (Z in [12, 46])
        mud_mask = max(0.0, min(1.0, (z - 11.0) / 8.0)) * max(0.0, min(1.0, (48.0 - z) / 10.0)) * max(0.0, 1.0 - abs(x) / 38.0)
        mud_bump = (math.sin(x * 0.35) * math.cos(z * 0.28) * 0.22 + math.sin(x * 0.85 + z * 0.5) * 0.09) * mud_mask

        # Flatten strictly to Y=0.0 directly under fortress walls & ladder feet
        flat_x = max(0.0, min(1.0, (abs(x) - 36.0) / 12.0))
        flat_z = max(0.0, min(1.0, (z - 12.5) / 8.0)) if z > 0 else max(0.0, min(1.0, (-44.0 - z) / 14.0))
        flat_gate = max(flat_x, flat_z)
        return (mountain + mud_bump) * flat_gate

    grid = []
    for iz in range(N + 1):
        row = []
        z = -HALF + (iz / N) * SIZE
        for ix in range(N + 1):
            x = -HALF + (ix / N) * SIZE
            y = terrain_height(x, z)
            v = bm.verts.new(to_bl(x, y, z))
            row.append((v, x, y, z))
        grid.append(row)

    for iz in range(N):
        for ix in range(N):
            v00 = grid[iz][ix][0]
            v10 = grid[iz][ix + 1][0]
            v11 = grid[iz + 1][ix + 1][0]
            v01 = grid[iz + 1][ix][0]
            f = bm.faces.new((v00, v10, v11, v01))
            f.normal_update()
            if f.normal.z < 0.0:
                f.normal_flip()

    bm.normal_update()
    uv_layer = bm.loops.layers.uv.verify()
    col_layer = bm.loops.layers.color.verify()

    for f in bm.faces:
        for lp in f.loops:
            co = lp.vert.co  # Blender (x, -z, y)
            gx, gy, gz = co.x, co.z, -co.y
            lp[uv_layer].uv = (gx * 0.14, gz * 0.14)
            slope = 1.0 - max(0.0, min(1.0, lp.vert.normal.z))  # 0=flat, 1=vertical cliff
            # 4-channel PBR splat weights:
            # R = wet churned siege mud (approach corridor & ladder zone)
            # G = trampled gravel/rocky trail
            # B = northern alpine moss/grass valley slopes
            # A = steep exposed granite cliff rock
            in_corridor = max(0.0, 1.0 - abs(gx) / 34.0) * max(0.0, min(1.0, (gz + 6.0) / 12.0)) * max(0.0, min(1.0, (55.0 - gz) / 18.0))
            w_cliff = max(0.0, min(1.0, (slope - 0.18) * 3.8 + max(0.0, gy - 16.0) * 0.04))
            w_mud = in_corridor * (1.0 - w_cliff) * 0.88
            w_trail = (0.35 + 0.35 * math.sin(gx * 0.11 + gz * 0.09)) * (1.0 - w_cliff) * (0.45 + 0.45 * in_corridor)
            w_grass = max(0.0, 1.0 - w_cliff - w_mud * 0.85) * max(0.15, min(1.0, (abs(gx) - 18.0) / 22.0 + max(0.0, gz - 34.0) / 22.0 + max(0.0, gy - 1.5) * 0.25))
            s = max(0.001, w_mud + w_trail + w_grass + w_cliff)
            lp[col_layer] = (w_mud / s, w_trail / s, w_grass / s, w_cliff / s)

    mesh = bpy.data.meshes.new("SiegeValleyTerrain")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    obj = bpy.data.objects.new("SiegeValleyTerrain", mesh)
    bpy.context.collection.objects.link(obj)
    out = os.path.join(ENV_DIR, "siege_valley.glb")
    bpy.ops.export_scene.gltf(
        filepath=out, export_format='GLB', export_yup=True,
        export_materials='EXPORT', export_normals=True, export_texcoords=True, export_colors=True
    )
    print(f"  Exported siege_valley.glb          ({os.path.getsize(out)/1024:.1f} KB)")


# ==================== 2. HEAVY MEDIEVAL SIEGE ENGINES ====================
def build_siege_tower():
    reset_scene()
    oak = bmesh.new()
    iron = bmesh.new()
    hide = bmesh.new()
    # Heavy wheeled base chassis (4.4m wide x 5.2m long)
    for sx in (-1.9, 1.9):
        add_box(oak, sx, 1.05, 0.0, 0.38, 0.42, 5.4, bevel=0.02)
    for sz in (-2.2, 0.0, 2.2):
        add_box(oak, 0.0, 1.05, sz, 4.3, 0.36, 0.38, bevel=0.02)
    # 4 massive oak spoked iron-rimmed siege wheels!
    for sx in (-2.25, 2.25):
        for sz in (-1.7, 1.7):
            add_cyl(oak, sx, 0.95, sz, 0.95, 0.95, 0.28, segs=14, rz=math.pi * 0.5)
            add_cyl(iron, sx, 0.95, sz, 0.98, 0.98, 0.22, segs=14, rz=math.pi * 0.5)
            add_cyl(iron, sx, 0.95, sz, 0.22, 0.22, 0.42, segs=8, rz=math.pi * 0.5)
    # 4 tall tapered corner timber masts (1.0m -> 11.2m tall!)
    for sx in (-1.85, 1.85):
        for sz in (-1.95, 1.95):
            add_box(oak, sx * 0.92, 6.1, sz * 0.92, 0.30, 10.4, 0.30, rx=sz * -0.025, rz=sx * 0.022, bevel=0.02)
    # 3 fighting decks + diagonal timber X-bracing + rawhide arrow-proof plank plating on front & sides!
    for dy in (3.6, 6.8, 9.8):
        add_box(oak, 0.0, dy, 0.0, 3.6, 0.24, 3.8, bevel=0.02)
    # Protective timber side & front planking (leaving rear open for climbing stairs!)
    add_box(oak, 0.0, 5.8, -1.92, 3.6, 8.8, 0.16, bevel=0.01)
    for sx in (-1.78, 1.78):
        add_box(oak, sx, 5.8, 0.0, 0.16, 8.8, 3.8, bevel=0.01)
    # Wet ox-hide fireproof armor shields bolted to front face
    for hy in (2.8, 5.4, 8.0):
        add_box(hide, 0.0, hy, -2.05, 3.3, 2.1, 0.08, bevel=0.01)
        add_box(iron, 0.0, hy + 1.0, -2.06, 3.4, 0.10, 0.10)
    # Top crenellated assault parapet + hinged drop drawbridge facing -Z toward wall!
    add_box(oak, 0.0, 10.6, 1.7, 3.5, 1.5, 0.18)
    add_box(oak, 0.0, 10.9, -2.15, 3.0, 2.9, 0.18, rx=0.22, bevel=0.02)
    for sx in (-1.35, 1.35):
        add_box(iron, sx, 10.9, -2.15, 0.12, 2.9, 0.22, rx=0.22)

    parts = {
        "Tower_Oak":  (oak, make_mat("Mat_OakPlank", (0.30, 0.22, 0.15, 1.0), 0.86, 0.0)),
        "Tower_Iron": (iron, make_mat("Mat_DarkIron", (0.16, 0.17, 0.19, 1.0), 0.48, 0.86)),
        "Tower_Hide": (hide, make_mat("Mat_Rawhide", (0.28, 0.20, 0.16, 1.0), 0.92, 0.0)),
    }
    export_bmeshes(os.path.join(SIEGE_DIR, "siege_tower.glb"), parts, {"Tower_Oak": 0.45, "Tower_Iron": 0.8, "Tower_Hide": 0.5})


def build_battering_ram():
    reset_scene()
    oak = bmesh.new()
    iron = bmesh.new()
    # Heavy wheeled A-frame siege tortoise roof + suspended iron-capped oak ram log!
    for sx in (-1.55, 1.55):
        add_box(oak, sx, 0.72, 0.0, 0.30, 0.32, 5.2, bevel=0.02)
        for sz in (-1.7, 1.7):
            add_cyl(oak, sx * 1.15, 0.65, sz, 0.65, 0.65, 0.22, segs=12, rz=math.pi * 0.5)
            add_cyl(iron, sx * 1.15, 0.65, sz, 0.68, 0.68, 0.16, segs=12, rz=math.pi * 0.5)
        for sz in (-2.0, 0.0, 2.0):
            add_box(oak, sx * 0.78, 1.95, sz, 0.22, 2.6, 0.22, rz=sx * 0.24, bevel=0.01)
    # Pitched heavy oak tortoise armor roof slabs
    for side in (-1, 1):
        add_box(oak, side * 0.95, 2.35, 0.0, 2.25, 0.20, 5.6, rz=side * 0.72, bevel=0.02)
    add_box(oak, 0.0, 3.18, 0.0, 0.32, 0.30, 5.6, bevel=0.02)
    # Massive iron-capped oak battering log suspended beneath ridge!
    add_cyl(oak, 0.0, 1.25, -0.35, 0.34, 0.30, 6.4, segs=10, rx=math.pi * 0.5)
    add_cyl(iron, 0.0, 1.25, -3.55, 0.36, 0.26, 0.78, segs=10, rx=math.pi * 0.5)
    for cz in (-1.8, 1.2):
        add_box(iron, 0.0, 2.2, cz, 0.10, 1.85, 0.10)

    parts = {
        "Ram_Oak":  (oak, make_mat("Mat_OakPlank", (0.30, 0.22, 0.15, 1.0), 0.86, 0.0)),
        "Ram_Iron": (iron, make_mat("Mat_DarkIron", (0.16, 0.17, 0.19, 1.0), 0.45, 0.88)),
    }
    export_bmeshes(os.path.join(SIEGE_DIR, "battering_ram.glb"), parts, {"Ram_Oak": 0.48, "Ram_Iron": 0.8})


def build_siege_ladder():
    reset_scene()
    oak = bmesh.new()
    iron = bmesh.new()
    # Normalized 1.0m wide x 10.0m tall vertical ladder (scaled per breach in Godot!)
    H = 10.0
    for sx in (-0.50, 0.50):
        add_box(oak, sx, H * 0.5, 0.0, 0.11, H, 0.14, bevel=0.015)
        # Curved forged-iron wall grappling hook at top!
        add_box(iron, sx, H + 0.18, -0.18, 0.08, 0.12, 0.48, bevel=0.01)
        add_box(iron, sx, H - 0.05, -0.40, 0.08, 0.46, 0.10, bevel=0.01)
        # Iron reinforcement bands
        for ry in (1.5, 5.0, 8.5):
            add_box(iron, sx, ry, 0.0, 0.13, 0.12, 0.16)
    # 26 mortised round oak rungs
    for i in range(26):
        y = 0.35 + i * 0.37
        add_cyl(oak, 0.0, y, 0.0, 0.036, 0.036, 1.02, segs=8, rz=math.pi * 0.5)

    parts = {
        "Ladder_Oak":  (oak, make_mat("Mat_OakPlank", (0.32, 0.24, 0.16, 1.0), 0.86, 0.0)),
        "Ladder_Iron": (iron, make_mat("Mat_DarkIron", (0.16, 0.17, 0.19, 1.0), 0.45, 0.88)),
    }
    export_bmeshes(os.path.join(SIEGE_DIR, "siege_ladder.glb"), parts, {"Ladder_Oak": 0.6, "Ladder_Iron": 1.0})


def build_war_tent():
    reset_scene()
    canvas = bmesh.new()
    oak = bmesh.new()
    # Authentic medieval rectangular A-frame / ridged knight war pavilion with sagging cloth folds (NOT a circus cone!)
    W, L, H_WALL, H_PEAK = 4.6, 6.0, 1.75, 3.85
    # Draped sagging roof + side walls subdivided for organic fabric sag
    segs_x, segs_z = 8, 10
    for side in (-1, 1):
        # Sloped roof panel with gentle gravity catenary sag
        grid = []
        for iz in range(segs_z + 1):
            uz = iz / segs_z
            z = (uz - 0.5) * L
            row = []
            for ix in range(segs_x + 1):
                ux = ix / segs_x  # 0 at ridge, 1 at eave
                x = side * ux * (W * 0.5)
                sag = -math.sin(ux * math.pi) * 0.14 - math.sin(uz * math.pi * 3.0) * 0.03 * ux
                y = H_PEAK + (H_WALL - H_PEAK) * ux + sag
                row.append(canvas.verts.new(to_bl(x, y, z)))
            grid.append(row)
        for iz in range(segs_z):
            for ix in range(segs_x):
                v00, v10, v11, v01 = grid[iz][ix], grid[iz][ix + 1], grid[iz + 1][ix + 1], grid[iz + 1][ix]
                canvas.faces.new((v00, v01, v11, v10) if side > 0 else (v00, v10, v11, v01))
        # Side skirt wall
        add_box(canvas, side * (W * 0.5), H_WALL * 0.5, 0.0, 0.06, H_WALL, L)
    # Rear gable wall
    add_box(canvas, 0.0, H_WALL * 0.5, -L * 0.5, W, H_WALL, 0.06)
    # Timber ridge pole & upright masts
    add_cyl(oak, 0.0, H_PEAK * 0.5, -L * 0.5, 0.07, 0.06, H_PEAK + 0.4, segs=8)
    add_cyl(oak, 0.0, H_PEAK * 0.5, L * 0.5, 0.07, 0.06, H_PEAK + 0.4, segs=8)
    add_cyl(oak, 0.0, H_PEAK, 0.0, 0.06, 0.06, L + 0.5, segs=8, rx=math.pi * 0.5)

    parts = {
        "Tent_Canvas": (canvas, make_mat("Mat_TentCanvas", (0.58, 0.50, 0.39, 1.0), 0.94, 0.0)),
        "Tent_Oak":    (oak, make_mat("Mat_OakPlank", (0.30, 0.22, 0.15, 1.0), 0.86, 0.0)),
    }
    export_bmeshes(os.path.join(SIEGE_DIR, "siege_tent.glb"), parts, {"Tent_Canvas": 0.4, "Tent_Oak": 0.6})


def build_pavise_and_stakes():
    reset_scene()
    oak = bmesh.new()
    iron = bmesh.new()
    # Heavy siege archer timber mantlet shield wall on angled props
    for i in range(5):
        add_box(oak, (i - 2) * 0.44, 1.05, 0.0, 0.41, 2.05, 0.10, rx=-0.22, bevel=0.01)
    for hy in (0.45, 1.55):
        add_box(iron, 0.0, hy, -0.06, 2.25, 0.10, 0.12, rx=-0.22)
    for sx in (-0.8, 0.8):
        add_box(oak, sx, 0.72, 0.52, 0.12, 1.65, 0.12, rx=0.52)
    parts = {
        "Pavise_Oak":  (oak, make_mat("Mat_OakPlank", (0.30, 0.22, 0.15, 1.0), 0.86, 0.0)),
        "Pavise_Iron": (iron, make_mat("Mat_DarkIron", (0.16, 0.17, 0.19, 1.0), 0.45, 0.88)),
    }
    export_bmeshes(os.path.join(SIEGE_DIR, "pavise_barricade.glb"), parts, {"Pavise_Oak": 0.55, "Pavise_Iron": 0.8})

    reset_scene()
    oak = bmesh.new()
    iron = bmesh.new()
    add_cyl(oak, 0.0, 0.68, 0.0, 0.13, 0.13, 3.2, segs=8, rz=math.pi * 0.5)
    for i in range(6):
        x = -1.25 + i * 0.50
        ang = 0.68 if i % 2 == 0 else -0.68
        add_cyl(oak, x, 0.78, 0.0, 0.06, 0.012, 2.1, segs=6, rx=ang)
        add_cyl(iron, x, 0.78 + math.cos(ang) * 0.92, math.sin(ang) * 0.92, 0.028, 0.004, 0.28, segs=4, rx=ang)
    parts = {
        "Stakes_Oak":  (oak, make_mat("Mat_OakPlank", (0.30, 0.22, 0.15, 1.0), 0.88, 0.0)),
        "Stakes_Iron": (iron, make_mat("Mat_DarkIron", (0.18, 0.18, 0.20, 1.0), 0.42, 0.88)),
    }
    export_bmeshes(os.path.join(SIEGE_DIR, "chevaux_stakes.glb"), parts, {"Stakes_Oak": 0.6, "Stakes_Iron": 1.0})


# ==================== 3. SCULPTED HISTORICAL 3D MEDIEVAL WEAPONS & SHIELDS ====================
# Anatomical grip convention (matches RightGripSocket / LeftGripSocket in every character GLB!):
#   (0, 0, 0) = palm center, +Y = blade/shaft up, +Z = sharp cutting edge / shield outer face!
def build_weapons():
    # 1. Arming Sword
    reset_scene()
    steel, iron, leather = bmesh.new(), bmesh.new(), bmesh.new()
    # Leather cord grip + steel wheel pommel + curved crossguard
    add_cyl(leather, 0, 0.0, 0, 0.017, 0.018, 0.18, segs=8)
    add_cyl(iron, 0, -0.115, 0, 0.032, 0.032, 0.026, segs=12, rx=math.pi * 0.5)
    add_box(iron, 0, 0.10, 0, 0.032, 0.026, 0.24, bevel=0.005)
    # Tapered diamond cross-section blade (cutting edges along +-Z!)
    rings = [
        (0.11, 0.009, 0.032),
        (0.55, 0.008, 0.025),
        (0.84, 0.005, 0.015),
    ]
    rverts = []
    for y, rx, rz in rings:
        rverts.append([
            steel.verts.new(to_bl(0, y, rz)),
            steel.verts.new(to_bl(rx, y, 0)),
            steel.verts.new(to_bl(0, y, -rz)),
            steel.verts.new(to_bl(-rx, y, 0)),
        ])
    tip = steel.verts.new(to_bl(0, 0.98, 0))
    for i in range(len(rverts) - 1):
        for k in range(4):
            k2 = (k + 1) % 4
            steel.faces.new((rverts[i][k], rverts[i + 1][k], rverts[i + 1][k2], rverts[i][k2]))
    for k in range(4):
        k2 = (k + 1) % 4
        steel.faces.new((rverts[-1][k], tip, rverts[-1][k2]))
    export_bmeshes(os.path.join(WEP_DIR, "arming_sword.glb"), {
        "Sword_Steel":   (steel, make_mat("Mat_Steel", (0.72, 0.75, 0.78, 1.0), 0.24, 0.95)),
        "Sword_Iron":    (iron, make_mat("Mat_DarkIron", (0.28, 0.29, 0.31, 1.0), 0.42, 0.88)),
        "Sword_Leather": (leather, make_mat("Mat_Leather", (0.20, 0.13, 0.08, 1.0), 0.85, 0.0)),
    }, {"Sword_Steel": 1.2, "Sword_Iron": 1.5, "Sword_Leather": 2.0})

    # 2. Bearded Dane Axe
    reset_scene()
    steel, oak = bmesh.new(), bmesh.new()
    add_cyl(oak, 0, 0.36, 0, 0.019, 0.022, 1.04, segs=8)
    # Bearded crescent axe head facing +Z
    add_box(steel, 0, 0.80, 0.06, 0.028, 0.10, 0.14, bevel=0.004)
    add_box(steel, 0, 0.78, 0.16, 0.014, 0.26, 0.11, bevel=0.005)
    add_box(steel, 0, 0.74, 0.21, 0.006, 0.30, 0.04, bevel=0.002)
    export_bmeshes(os.path.join(WEP_DIR, "dane_axe.glb"), {
        "Axe_Steel": (steel, make_mat("Mat_Steel", (0.68, 0.71, 0.74, 1.0), 0.28, 0.94)),
        "Axe_Oak":   (oak, make_mat("Mat_OakPlank", (0.28, 0.20, 0.13, 1.0), 0.82, 0.0)),
    }, {"Axe_Steel": 1.2, "Axe_Oak": 1.0})

    # 3. 2-Handed Medieval Halberd
    reset_scene()
    steel, oak = bmesh.new(), bmesh.new()
    add_cyl(oak, 0, 0.65, 0, 0.021, 0.023, 2.25, segs=8)
    add_box(steel, 0, 1.58, 0.09, 0.020, 0.34, 0.20, bevel=0.005)  # Crescent axe blade +Z
    add_box(steel, 0, 1.60, -0.10, 0.016, 0.08, 0.18, rx=0.25, bevel=0.004)  # Rear armor-piercing fluke -Z
    add_cyl(steel, 0, 1.94, 0.0, 0.026, 0.003, 0.42, segs=4)  # Top thrusting spike
    export_bmeshes(os.path.join(WEP_DIR, "halberd.glb"), {
        "Halberd_Steel": (steel, make_mat("Mat_Steel", (0.72, 0.75, 0.78, 1.0), 0.25, 0.95)),
        "Halberd_Oak":   (oak, make_mat("Mat_OakPlank", (0.26, 0.19, 0.12, 1.0), 0.82, 0.0)),
    }, {"Halberd_Steel": 1.2, "Halberd_Oak": 0.9})

    # 4. Laminated Composite Recurve Warbow
    reset_scene()
    yew, horn, string_bm = bmesh.new(), bmesh.new(), bmesh.new()
    pts = [
        (0, -0.62, -0.05), (0, -0.46, -0.12), (0, -0.22, -0.25),
        (0, 0.0, -0.27),
        (0, 0.22, -0.25), (0, 0.46, -0.12), (0, 0.62, -0.05),
    ]
    # Note: in LeftGripSocket, bow grip sits at (0,0,0), bow curves forward (+Z) -> shift +0.27 Z!
    pts = [(x, y, -(z + 0.27)) for (x, y, z) in pts]
    for i in range(len(pts) - 1):
        p0, p1 = Vector(pts[i]), Vector(pts[i + 1])
        mid = (p0 + p1) * 0.5
        d = p1 - p0
        length = d.length
        pitch = math.atan2(d.z, d.y)
        r = 0.018 - abs(mid.y) * 0.012
        add_cyl(yew, mid.x, mid.y, mid.z, r, r * 0.94, length * 1.05, segs=8, rx=pitch)
    for tip_y, tip_z in ((-0.62, -0.22), (0.62, -0.22)):
        add_cyl(horn, 0, tip_y, tip_z, 0.010, 0.005, 0.06, segs=6)
    add_cyl(string_bm, 0, 0, -0.22, 0.0025, 0.0025, 1.22, segs=5)
    export_bmeshes(os.path.join(WEP_DIR, "warbow.glb"), {
        "Bow_Yew":    (yew, make_mat("Mat_YewWood", (0.42, 0.26, 0.14, 1.0), 0.58, 0.0)),
        "Bow_Horn":   (horn, make_mat("Mat_Horn", (0.76, 0.70, 0.58, 1.0), 0.42, 0.0)),
        "Bow_String": (string_bm, make_mat("Mat_Linen", (0.72, 0.68, 0.60, 1.0), 0.90, 0.0)),
    }, {"Bow_Yew": 1.5, "Bow_Horn": 2.0, "Bow_String": 2.0})

    # 5. Heavy Siege Crossbow
    reset_scene()
    oak, steel = bmesh.new(), bmesh.new()
    add_box(oak, 0, 0.02, 0.24, 0.055, 0.075, 0.78, bevel=0.008)  # Walnut tiller stock along +Z
    add_box(steel, 0, 0.04, 0.56, 0.76, 0.024, 0.032, bevel=0.004)  # Forged steel prod bow
    add_cyl(steel, 0, 0.02, 0.68, 0.07, 0.07, 0.02, segs=10)  # Foot stirrup
    export_bmeshes(os.path.join(WEP_DIR, "siege_crossbow.glb"), {
        "Xbow_Oak":   (oak, make_mat("Mat_OakPlank", (0.28, 0.19, 0.12, 1.0), 0.72, 0.0)),
        "Xbow_Steel": (steel, make_mat("Mat_Steel", (0.58, 0.62, 0.66, 1.0), 0.30, 0.92)),
    }, {"Xbow_Oak": 1.2, "Xbow_Steel": 1.5})

    # 6. Domed Iron-Rimmed Oak War Shield (Nord & Imperial share identical geometry, textured per faction in Godot!)
    reset_scene()
    face_bm, rim_bm = bmesh.new(), bmesh.new()
    R = 0.43
    segs = 24
    center_f = face_bm.verts.new(to_bl(0, 0, 0.048))
    center_b = face_bm.verts.new(to_bl(0, 0, -0.015))
    ring_f, ring_b = [], []
    for i in range(segs):
        a = (i / segs) * math.pi * 2.0
        x, y = math.cos(a) * R, math.sin(a) * R
        ring_f.append(face_bm.verts.new(to_bl(x, y, 0.008)))
        ring_b.append(face_bm.verts.new(to_bl(x, y, -0.018)))
    for i in range(segs):
        j = (i + 1) % segs
        face_bm.faces.new((center_f, ring_f[i], ring_f[j]))
        face_bm.faces.new((center_b, ring_b[j], ring_b[i]))
        face_bm.faces.new((ring_f[i], ring_b[i], ring_b[j], ring_f[j]))
    # Planar circular UV [0..1] on shield front so heraldic shield textures map dead-center!
    uv_l = face_bm.loops.layers.uv.verify()
    for f in face_bm.faces:
        for lp in f.loops:
            c = lp.vert.co
            lp[uv_l].uv = (c.x / (2 * R) + 0.5, c.z / (2 * R) + 0.5)
    # Iron umbo boss dome + iron outer rim + rear grip bar
    bmesh.ops.create_uvsphere(rim_bm, u_segments=14, v_segments=8, radius=0.092)
    bmesh.ops.transform(rim_bm, matrix=Matrix.Translation(to_bl(0, 0, 0.032)) @ Matrix.Scale(0.65, 4, Vector((0, 1, 0))), verts=rim_bm.verts)
    add_box(rim_bm, 0, 0, -0.045, 0.032, 0.24, 0.025)
    bmesh.ops.recalc_face_normals(face_bm, faces=face_bm.faces)
    bmesh.ops.recalc_face_normals(rim_bm, faces=rim_bm.faces)
    # Export shield keeping exact planar UVs on Shield_Face
    m_face = bpy.data.meshes.new("Shield_Face")
    face_bm.to_mesh(m_face); face_bm.free()
    m_face.materials.append(make_mat("Mat_ShieldFace", (0.85, 0.85, 0.85, 1.0), 0.78, 0.05))
    m_face.polygons.foreach_set("use_smooth", [True] * len(m_face.polygons))
    bpy.context.collection.objects.link(bpy.data.objects.new("Shield_Face", m_face))

    apply_box_uv(rim_bm, 2.0)
    m_rim = bpy.data.meshes.new("Shield_Boss")
    rim_bm.to_mesh(m_rim); rim_bm.free()
    m_rim.materials.append(make_mat("Mat_DarkIron", (0.35, 0.37, 0.40, 1.0), 0.36, 0.90))
    m_rim.polygons.foreach_set("use_smooth", [True] * len(m_rim.polygons))
    bpy.context.collection.objects.link(bpy.data.objects.new("Shield_Boss", m_rim))

    out_sh = os.path.join(WEP_DIR, "war_shield.glb")
    bpy.ops.export_scene.gltf(filepath=out_sh, export_format='GLB', export_yup=True, export_materials='EXPORT', export_normals=True, export_texcoords=True)
    print(f"  Exported war_shield.glb            ({os.path.getsize(out_sh)/1024:.1f} KB)")

    # 7. War Arrow (+Z forward)
    reset_scene()
    wood, steel, fletch = bmesh.new(), bmesh.new(), bmesh.new()
    add_cyl(wood, 0, 0, 0.0, 0.008, 0.009, 0.92, segs=6, rx=math.pi * 0.5)
    add_cyl(steel, 0, 0, 0.50, 0.022, 0.002, 0.12, segs=4, rx=math.pi * 0.5)
    for k in range(3):
        ang = k * (math.pi * 2.0 / 3.0)
        add_box(fletch, math.cos(ang) * 0.022, math.sin(ang) * 0.022, -0.37, 0.004, 0.042, 0.16, rz=ang)
    export_bmeshes(os.path.join(WEP_DIR, "war_arrow.glb"), {
        "Arrow_Wood":   (wood, make_mat("Mat_ArrowWood", (0.48, 0.35, 0.22, 1.0), 0.78, 0.0)),
        "Arrow_Head":   (steel, make_mat("Mat_Steel", (0.72, 0.75, 0.78, 1.0), 0.25, 0.95)),
        "Arrow_Fletch": (fletch, make_mat("Mat_Fletch", (0.82, 0.78, 0.72, 1.0), 0.90, 0.0)),
    }, {"Arrow_Wood": 1.0, "Arrow_Head": 2.0, "Arrow_Fletch": 2.0})


print("=== Sculpting Rolling Siege Valley, Siege Engines & Historical Medieval Weapons ===")
build_siege_valley()
build_siege_tower()
build_battering_ram()
build_siege_ladder()
build_war_tent()
build_pavise_and_stakes()
build_weapons()
print("All Blender 4.0 environment, siege engine & weapon GLBs ready!")
