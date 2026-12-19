#!/usr/bin/env python3
"""
Blender 4.0 Headless Architectural Medieval Fortress Sculptor!
Builds `assets/models/fortress/iron_bastion_fortress.glb` with REAL architectural stone masonry:
- Battered sloped defensive stone talus + horizontal stone stringcourses
- Projecting corbeled stone machicolations (overhanging battlements!)
- Beveled chamfered crenelated merlons with coping capstones & carved arrow slits
- Monumental Twin-Turret Gothic Arched Gatehouse with voussoir arch, riveted oak gates,
  iron portcullis spikes, timber war-gallery hoarding, and steep pitched medieval slate roof!
- Twin Flanking Octagonal/Cylindrical Stone Watchtowers (X = +-32m, Y = 12.6m) with corbel rings,
  timber turret posts & conical slate spire roofs!
- Towering Rear Inner Citadel Keep (Z = -26m, Y = 26m) + courtyard flank walls!
- Clean world-scale box UV projection on EVERY face -> binds 100% seamlessly to Poly Haven PBR!
"""
import math
import os
from pathlib import Path
import bpy
import bmesh
from mathutils import Matrix, Vector

OUT_GLB = str(Path(__file__).resolve().parents[1] / "assets" / "models" / "fortress" / "iron_bastion_fortress.glb")
os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)

# Coordinate convention:
# Blender uses Z-up, glTF exporter converts cleanly to Godot Y-up (-Z forward -> wait:
# in Blender +Y is depth -> glTF -Z; -Y is forward -> glTF +Z!
# Let's build using helper function to_bl(x, y_up, z_fwd) = (x, -z_fwd, y_up) so that AFTER glTF Y-up export,
# every coordinate (x, y, z) lands at the EXACT Godot world coordinate (x, y, z)!!
# Verify: Blender (x, -z, y) -> glTF (+X=x, +Y=y, +Z=-(-z)=z) -> EXACT 1:1 MATCH!

def to_bl(x, y, z):
    return Vector((x, -z, y))


def make_mat(name, base_col=(0.5, 0.5, 0.5, 1.0), rough=0.8, metal=0.0):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = base_col
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    return m


MATS = {
    "stone":  make_mat("Mat_StoneWall",  (0.45, 0.44, 0.41, 1.0), 0.88, 0.0),
    "trim":   make_mat("Mat_StoneTrim",  (0.50, 0.48, 0.44, 1.0), 0.84, 0.0),
    "slate":  make_mat("Mat_SlateRoof",  (0.20, 0.22, 0.25, 1.0), 0.72, 0.05),
    "oak":    make_mat("Mat_OakPlank",   (0.30, 0.22, 0.15, 1.0), 0.85, 0.0),
    "gate":   make_mat("Mat_GateWood",   (0.24, 0.18, 0.13, 1.0), 0.82, 0.08),
    "iron":   make_mat("Mat_DarkIron",   (0.16, 0.17, 0.19, 1.0), 0.48, 0.88),
    "banner": make_mat("Mat_BannerBlue", (0.14, 0.26, 0.46, 1.0), 0.90, 0.0),
    "flame":  make_mat("Mat_EmberCoal",  (0.95, 0.38, 0.08, 1.0), 0.50, 0.0),
}

# Accumulate bmeshes per material for ultra-fast GPU batching (only 7 draw calls for the ENTIRE fortress!)
BM = {k: bmesh.new() for k in MATS}


def add_box(mat_key, cx, cy, cz, sx, sy, sz, rot_x=0.0, rot_y=0.0, rot_z=0.0, bevel=0.0):
    bm = BM[mat_key]
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0)
    # Scale in Godot coords -> Blender coords (sx, sz, sy)
    for v in tmp.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sz, v.co.z * sy))
    if bevel > 0.0:
        bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=bevel, segments=2, affect='EDGES', clamp_overlap=True)
    # Apply Euler rotations in Godot space -> Blender space
    # Godot rot_y (around Y_up) = Blender rot Z; Godot rot_x (around X) = Blender rot X; Godot rot_z (around Z_fwd) = Blender rot -Y
    rot_m = Matrix.Rotation(rot_y, 4, 'Z') @ Matrix.Rotation(rot_x, 4, 'X') @ Matrix.Rotation(-rot_z, 4, 'Y')
    trans_m = Matrix.Translation(to_bl(cx, cy, cz)) @ rot_m
    bmesh.ops.transform(tmp, matrix=trans_m, verts=tmp.verts)
    # Merge into target bmesh
    vmap = {}
    for v in tmp.verts:
        vmap[v] = bm.verts.new(v.co)
    for f in tmp.faces:
        try:
            bm.faces.new([vmap[v] for v in f.verts])
        except ValueError:
            pass
    tmp.free()


def add_prism(mat_key, x0, x1, y0, y1, z_front0, z_back0, z_front1, z_back1):
    """Trapezoidal architectural stone prism (for battered wall talus, corbels & pitched roof slopes!)."""
    bm = BM[mat_key]
    pts = [
        to_bl(x0, y0, z_front0), to_bl(x1, y0, z_front0),
        to_bl(x1, y0, z_back0),  to_bl(x0, y0, z_back0),
        to_bl(x0, y1, z_front1), to_bl(x1, y1, z_front1),
        to_bl(x1, y1, z_back1),  to_bl(x0, y1, z_back1),
    ]
    vs = [bm.verts.new(p) for p in pts]
    faces = [
        (0, 3, 2, 1),  # bottom
        (4, 5, 6, 7),  # top
        (0, 1, 5, 4),  # front (+Z)
        (2, 3, 7, 6),  # back (-Z)
        (3, 0, 4, 7),  # left (-X)
        (1, 2, 6, 5),  # right (+X)
    ]
    for f in faces:
        try:
            bm.faces.new([vs[i] for i in f])
        except ValueError:
            pass


def add_cylinder(mat_key, cx, cy, cz, r_bot, r_top, height, segs=12, rot_x=0.0, rot_y=0.0, rot_z=0.0):
    bm = BM[mat_key]
    tmp = bmesh.new()
    bmesh.ops.create_cone(
        tmp, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r_bot, radius2=r_top, depth=height
    )
    rot_m = Matrix.Rotation(rot_y, 4, 'Z') @ Matrix.Rotation(rot_x, 4, 'X') @ Matrix.Rotation(-rot_z, 4, 'Y')
    trans_m = Matrix.Translation(to_bl(cx, cy, cz)) @ rot_m
    bmesh.ops.transform(tmp, matrix=trans_m, verts=tmp.verts)
    vmap = {v: bm.verts.new(v.co) for v in tmp.verts}
    for f in tmp.faces:
        try:
            bm.faces.new([vmap[v] for v in f.verts])
        except ValueError:
            pass
    tmp.free()


def add_hipped_roof(mat_key, cx, y_base, cz, w, d, h, ridge_w):
    """True pitched medieval hipped slate roof (NEVER a flat black slab!)."""
    bm = BM[mat_key]
    hw, hd, hrw = w * 0.5, d * 0.5, ridge_w * 0.5
    pts = [
        to_bl(cx - hw, y_base, cz + hd),      # 0 front-left
        to_bl(cx + hw, y_base, cz + hd),      # 1 front-right
        to_bl(cx + hw, y_base, cz - hd),      # 2 back-right
        to_bl(cx - hw, y_base, cz - hd),      # 3 back-left
        to_bl(cx - hrw, y_base + h, cz),      # 4 ridge-left
        to_bl(cx + hrw, y_base + h, cz),      # 5 ridge-right
    ]
    vs = [bm.verts.new(p) for p in pts]
    faces = [
        (0, 3, 2, 1),  # soffit underside
        (0, 1, 5, 4),  # front slope
        (2, 3, 4, 5),  # back slope
        (3, 0, 4),     # left hip
        (1, 2, 5),     # right hip
    ]
    for f in faces:
        try:
            bm.faces.new([vs[i] for i in f])
        except ValueError:
            pass


# ==================== 1. MAIN BATTERED CURTAIN WALL (X: -30..+30, Y: 0..9.5, Z: -5.8..0) ====================
WALL_H = 9.5

# Left & right wall bodies (leave arched gate recess centered at X in [-3.1, +3.1], Y in [0, 5.8])
for x0, x1 in [(-31.0, -3.1), (3.1, 31.0)]:
    # Sloped defensive stone talus apron (0..3.6m): widens outward to Z=+1.55 at base!
    add_prism("stone", x0, x1, -2.0, 3.6, 1.55, -5.8, 0.15, -5.8)
    # Main vertical masonry curtain wall (3.6..9.15m)
    add_box("stone", (x0 + x1) * 0.5, 6.38, -2.85, x1 - x0, 5.55, 5.9, bevel=0.05)
    # Carved horizontal stringcourse stone molding at Y=3.65m and Y=8.95m
    add_box("trim", (x0 + x1) * 0.5, 3.65, 0.22, x1 - x0, 0.34, 0.42, bevel=0.04)
    add_box("trim", (x0 + x1) * 0.5, 8.95, 0.28, x1 - x0, 0.36, 0.58, bevel=0.05)

# Wall upper bridge above gate archway (X: -3.1..+3.1, Y: 5.7..9.15)
add_box("stone", 0.0, 7.45, -2.85, 6.2, 3.45, 5.9, bevel=0.04)
add_box("trim", 0.0, 8.95, 0.28, 6.4, 0.36, 0.58, bevel=0.05)

# Weathered Oak Rampart Fighting Deck (Y = 9.50m!) & Rear Timber Balustrade
add_box("oak", 0.0, WALL_H - 0.16, -2.85, 62.4, 0.32, 5.4, bevel=0.02)
# Heavy oak deck joist beams sticking cleanly out the rear face
for x in range(-28, 29, 4):
    add_box("oak", x, WALL_H - 0.45, -2.9, 0.36, 0.42, 6.2, bevel=0.02)
    # Rear safety timber railing posts
    add_box("oak", x, WALL_H + 0.58, -5.35, 0.22, 1.15, 0.22, bevel=0.02)
add_box("oak", 0.0, WALL_H + 1.05, -5.35, 60.0, 0.16, 0.20, bevel=0.02)
add_box("oak", 0.0, WALL_H + 0.52, -5.35, 60.0, 0.14, 0.16, bevel=0.02)

# Projecting Stone Corbels supporting Machicolations along the entire curtain wall!
for x in [i * 1.8 for i in range(-16, 17)]:
    if abs(x) < 4.5:
        continue
    add_prism("trim", x - 0.22, x + 0.22, 8.05, 8.95, 0.10, -0.35, 0.56, -0.35)

# Heavy Buttress Pilasters with beveled pitched stone weatherings
for bx in [-24.5, -19.5, -11.0, -7.2, 7.2, 11.0, 19.5, 24.5]:
    add_prism("trim", bx - 0.78, bx + 0.78, -2.0, 4.2, 2.05, 0.0, 0.85, 0.0)
    add_box("trim", bx, 6.5, 0.38, 1.38, 4.8, 0.85, bevel=0.05)
    add_prism("trim", bx - 0.72, bx + 0.72, 8.8, 9.35, 0.82, 0.0, 0.22, 0.0)

# Chamfered Stone Battlement Parapet + Crenelated Merlons with Beveled Coping Capstones!
# Leave ONLY the single narrow central siege breach open (x: -1.46 .. +1.46) matching 1:1 with physics colliders!
merlon_xs = [-26.2, -23.0, -19.8, -16.6, -13.4, -10.2, -7.0, -3.6, 3.6, 7.0, 10.2, 13.4, 16.6, 19.8, 23.0, 26.2]
# Continuous waist-high stone parapet wall (0.80m tall: blocks walking through, cleanly jumpable, clear archer sightlines!)
for seg_x0, seg_x1 in [(-28.4, -1.46), (1.46, 28.4)]:
    add_box("stone", (seg_x0 + seg_x1) * 0.5, WALL_H + 0.36, 0.16, seg_x1 - seg_x0, 0.72, 0.74, bevel=0.04)
    add_box("trim", (seg_x0 + seg_x1) * 0.5, WALL_H + 0.76, 0.16, seg_x1 - seg_x0 + 0.06, 0.12, 0.84, bevel=0.03)

# Low stone threshold curb at central siege ladder breach so siege ladder hooks crisply onto stone!
add_box("trim", 0.0, WALL_H + 0.14, 0.16, 3.0, 0.28, 0.80, bevel=0.04)

# Tall beveled merlons with carved capstones
for mx in merlon_xs:
    add_box("stone", mx, WALL_H + 1.32, 0.16, 1.48, 1.02, 0.76, bevel=0.04)
    add_box("trim", mx, WALL_H + 1.88, 0.16, 1.66, 0.16, 0.88, bevel=0.04)


# ==================== 2. MONUMENTAL TWIN-TURRET GOTHIC GATEHOUSE (Centered X = 0) ====================
# Recessed Pointed Gothic Stone Archway (X in [-3.1, +3.1], Y in [0, 5.8])
# Arch jamb pillars + Flanking Octagonal Gatehouse Turrets seated cleanly at Z = -4.55 (leaving wide 2.4m continuous battlement walkway in front!)
for side in (-1, 1):
    add_box("trim", side * 2.85, 2.8, 0.15, 0.95, 5.6, 1.25, bevel=0.06)
    tx = side * 5.6
    tz = -4.55
    add_cylinder("stone", tx, 5.0, tz, 2.20, 1.95, 14.0, segs=8)
    add_cylinder("trim", tx, 11.9, tz, 2.05, 2.35, 0.75, segs=8)
    add_cylinder("stone", tx, 13.4, tz, 2.32, 2.32, 2.4, segs=8)
    add_cylinder("trim", tx, 14.7, tz, 2.48, 2.48, 0.25, segs=8)
    # Conical medieval slate turret roof!
    add_cylinder("slate", tx, 16.9, tz, 2.75, 0.08, 4.2, segs=8)
    add_cylinder("iron", tx, 19.4, tz, 0.08, 0.02, 1.1, segs=6)

# Radiating Stone Voussoir Arch Blocks forming pointed medieval gate arch
arch_segs = 11
for i in range(arch_segs):
    a = (i + 0.5) / arch_segs * math.pi
    ax = math.cos(a) * 2.75
    ay = 3.55 + math.sin(a) * 2.35
    add_box("trim", ax, ay, 0.28, 0.92, 0.62, 1.12, rot_z=a - math.pi * 0.5, bevel=0.04)

# Heavy Iron-Studded Double Oak Castle Gate recessed inside arch
add_box("gate", 0.0, 2.85, -1.05, 5.2, 5.7, 0.45, bevel=0.03)
add_box("iron", 0.0, 2.85, -0.78, 0.18, 5.6, 0.12)
for hy in (1.1, 2.8, 4.4):
    add_box("iron", 0.0, hy, -0.78, 5.1, 0.20, 0.12, bevel=0.02)

# Forged Iron Portcullis Grate hanging menacingly in upper archway!
for px in (-2.0, -1.2, -0.4, 0.4, 1.2, 2.0):
    add_box("iron", px, 4.2, -0.35, 0.12, 3.1, 0.12)
    add_cylinder("iron", px, 2.52, -0.35, 0.02, 0.09, 0.34, segs=4)
for py in (3.1, 4.1, 5.1):
    add_box("iron", 0.0, py, -0.35, 4.6, 0.14, 0.14)

# Upper Gatehouse Stone Hall + Overhanging Timber War-Gallery + STEEP SLATE HIPPED ROOF! (Situated cleanly behind breach deck at Z = -4.2..-9.6!)
add_box("stone", 0.0, 12.2, -6.8, 12.6, 5.8, 5.8, bevel=0.06)
add_box("trim", 0.0, 15.1, -6.8, 13.0, 0.34, 6.2, bevel=0.05)
# Timber-framed overhang brattice gallery
add_box("oak", 0.0, 16.0, -6.8, 13.4, 1.55, 6.6, bevel=0.03)
for gx in range(-6, 7, 2):
    add_box("oak", gx, 15.6, -3.35, 0.24, 2.2, 0.24, bevel=0.02)
    add_box("oak", gx, 14.5, -3.7, 0.22, 1.4, 0.22, rot_x=0.55, bevel=0.02)
# Steep pitched medieval slate hipped roof (13.8m -> 19.6m ridge!)
add_hipped_roof("slate", 0.0, 16.75, -6.8, 14.8, 7.8, 4.1, 8.4)
add_box("trim", 0.0, 20.88, -6.8, 8.6, 0.22, 0.28, bevel=0.03)
for side in (-1, 1):
    add_cylinder("iron", side * 4.1, 21.5, -6.8, 0.09, 0.02, 1.3, segs=6)


# ==================== 3. TWIN FLANKING OCTAGONAL STONE WATCHTOWERS (X = +-32.0m, Y = 12.6m) ====================
TOWER_X = 32.0
TOWER_DECK_Y = 12.2

for side in (-1, 1):
    tx = side * TOWER_X
    # Massive battered stone tower base & shaft
    add_cylinder("stone", tx, 1.6, -2.0, 6.2, 5.1, 6.2, segs=10)
    add_cylinder("stone", tx, 8.2, -2.0, 5.1, 4.9, 7.8, segs=10)
    # Projecting stone corbelled parapet gallery
    add_cylinder("trim", tx, 11.65, -2.0, 4.9, 5.55, 0.90, segs=10)
    # Tower oak archer floor deck (Y = 12.2m!)
    add_cylinder("oak", tx, TOWER_DECK_Y - 0.10, -2.0, 5.35, 5.35, 0.24, segs=10)
    # Ring of 9 chamfered battlements + continuous 0.78m waist-high stone parapet ring around tower deck
    # (Explicitly leaves the ramp entrance open: k=0 on West tower, k=5 on East tower -> ZERO walking through stone!)
    skip_k = 0 if side < 0 else 5
    for k in range(10):
        if k == skip_k:
            continue
        ang = (k / 10.0) * math.pi * 2.0
        mx = tx + math.cos(ang) * 5.05
        mz = -2.0 + math.sin(ang) * 5.05
        # Continuous jumpable waist-high parapet sill connecting embrasures
        add_box("stone", mx, TOWER_DECK_Y + 0.36, mz, 3.22, 0.72, 0.68, rot_y=-ang + math.pi * 0.5, bevel=0.03)
        add_box("trim", mx, TOWER_DECK_Y + 0.76, mz, 3.28, 0.12, 0.76, rot_y=-ang + math.pi * 0.5, bevel=0.02)
        # Tall merlon cap flanking the embrasures
        add_box("stone", mx, TOWER_DECK_Y + 1.32, mz, 1.55, 1.02, 0.70, rot_y=-ang + math.pi * 0.5, bevel=0.04)
        add_box("trim", mx, TOWER_DECK_Y + 1.88, mz, 1.72, 0.16, 0.82, rot_y=-ang + math.pi * 0.5, bevel=0.03)
    # 6 heavy oak turret canopy pillars supporting a dramatic open-sided conical slate roof (archers stay 100% visible shooting underneath!)
    for k in range(6):
        ang = (k / 6.0) * math.pi * 2.0 + 0.3
        px = tx + math.cos(ang) * 4.25
        pz = -2.0 + math.sin(ang) * 4.25
        add_box("oak", px, TOWER_DECK_Y + 2.35, pz, 0.34, 4.7, 0.34, bevel=0.02)
    add_cylinder("oak", tx, TOWER_DECK_Y + 4.7, -2.0, 4.65, 4.65, 0.38, segs=10)
    # Tall conical weathered slate roof + iron spire finial!
    add_cylinder("slate", tx, TOWER_DECK_Y + 7.55, -2.0, 5.65, 0.12, 5.5, segs=10)
    add_cylinder("iron", tx, TOWER_DECK_Y + 10.9, -2.0, 0.10, 0.02, 1.6, segs=6)


# ==================== 4. TOWERING INNER CITADEL KEEP & COURTYARD (Behind the Ramparts!) ====================
# Massive Norman Stone Keep at Z = -26m rising 26m into the cloudy northern sky!
add_prism("stone", -12.5, 12.5, -2.0, 6.0, -16.5, -35.5, -17.8, -34.2)
add_box("stone", 0.0, 14.5, -26.0, 23.0, 17.5, 16.4, bevel=0.08)
add_box("trim", 0.0, 23.4, -26.0, 23.8, 0.55, 17.2, bevel=0.06)
add_hipped_roof("slate", 0.0, 23.65, -26.0, 24.4, 17.8, 6.2, 12.0)
for sx in (-1, 1):
    for sz in (-1, 1):
        kx = sx * 11.4
        kz = -26.0 + sz * 8.1
        add_cylinder("stone", kx, 13.5, kz, 3.0, 2.75, 25.0, segs=8)
        add_cylinder("trim", kx, 25.9, kz, 2.8, 3.15, 0.7, segs=8)
        add_cylinder("slate", kx, 28.9, kz, 3.5, 0.10, 5.4, segs=8)

# Courtyard Side Connecting Walls (enclose the stronghold cleanly on left & right behind towers!)
for side in (-1, 1):
    add_box("stone", side * 32.0, 5.2, -16.0, 4.2, 11.5, 26.0, bevel=0.06)
    add_box("oak", side * 29.8, 9.4, -16.0, 1.6, 0.30, 24.0)

# Rampart Wrought-Iron Fire Braziers (positions match warm flickering OmniLights in Godot!)
for bx, by, bz in [(-7.2, WALL_H, -0.35), (7.2, WALL_H, -0.35), (-20.0, WALL_H, -0.35), (20.0, WALL_H, -0.35), (-29.2, TOWER_DECK_Y, 0.8), (29.2, TOWER_DECK_Y, 0.8)]:
    add_cylinder("iron", bx, by + 0.55, bz, 0.34, 0.24, 1.1, segs=8)
    add_cylinder("iron", bx, by + 1.25, bz, 0.30, 0.54, 0.48, segs=8)
    add_cylinder("flame", bx, by + 1.44, bz, 0.38, 0.22, 0.22, segs=8)

# Tall Flagpoles along battlements & gatehouse (waving cloth banners are driven by vertex wind shader in Godot!)
for fx, fy, fz in [(-11.0, WALL_H, -0.5), (11.0, WALL_H, -0.5), (-32.0, TOWER_DECK_Y + 0.2, 2.0), (32.0, TOWER_DECK_Y + 0.2, 2.0), (-5.6, 14.8, -3.1), (5.6, 14.8, -3.1)]:
    add_cylinder("oak", fx, fy + 3.4, fz, 0.08, 0.055, 6.8, segs=6)
    add_box("oak", fx + 0.65, fy + 6.45, fz, 1.35, 0.07, 0.07)


# ==================== WORLD-SCALE TRIPLANAR / BOX UV PROJECTION + EXPORT ====================
UV_SCALES = {
    "stone":  0.26,  # ~3.8m per tile -> rich detailed masonry blocks!
    "trim":   0.34,
    "slate":  0.42,
    "oak":    0.45,
    "gate":   0.38,
    "iron":   0.70,
    "banner": 0.50,
    "flame":  1.00,
}

for key, bm in BM.items():
    if len(bm.verts) == 0:
        bm.free()
        continue
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv_layer = bm.loops.layers.uv.verify()
    sc = UV_SCALES[key]
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * sc, co.y * sc
            elif ax >= ay and ax >= az:
                u, v = co.y * sc, co.z * sc
            else:
                u, v = co.x * sc, co.z * sc
            loop[uv_layer].uv = (u, v)

    mesh = bpy.data.meshes.new(f"Fortress_{key}")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(MATS[key])
    # Smooth shading only on cylindrical iron/towers; crisp beveled flat/auto-smooth on masonry!
    obj = bpy.data.objects.new(f"Fortress_{key}", mesh)
    bpy.context.collection.objects.link(obj)

bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,
    export_format='GLB',
    export_yup=True,
    export_materials='EXPORT',
    export_normals=True,
    export_texcoords=True,
)
print(f"Exported architectural fortress -> {OUT_GLB} ({os.path.getsize(OUT_GLB)/1024:.1f} KB)")
