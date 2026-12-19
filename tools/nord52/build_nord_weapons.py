"""Build Skyrim-grade Sculpted Medieval Nordic Steel Arming Sword (assets/nord52/nord_sword.gltf)
and Barbed Broadhead Feathered War Arrow (assets/nord52/nord_arrow.gltf) in Blender 5.2.5 LTS.
Drop-in exact coordinate match to arming_sword.glb & war_arrow.glb; frozen original GLBs stay untouched!
"""
import json
import math
import os
import struct
from math import cos, pi, sin
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector as V

assert bpy.app.version[:2] == (5, 2), "Requires Blender 5.2 LTS"

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
ASSETS = PROJECT / "assets"
TEX_DIR = ASSETS / "textures"
OUT_DIR = ASSETS / "nord52"
STAGE = Path(os.environ.get("NORD_STAGE", r"D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52"))
STAGE.mkdir(parents=True, exist_ok=True)


def make_mat(name, alb=None, nrm=None, orm=None, rough=0.45, metal=0.85, col=(0.8, 0.8, 0.8, 1.0)):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if alb and Path(alb).exists():
        ti = nt.nodes.new("ShaderNodeTexImage")
        ti.image = bpy.data.images.load(str(alb), check_existing=True)
        ti.image.name = Path(alb).stem
        nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
    if nrm and Path(nrm).exists():
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = bpy.data.images.load(str(nrm), check_existing=True)
        tn.image.name = Path(nrm).stem
        tn.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = 0.85
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    if orm and Path(orm).exists():
        to = nt.nodes.new("ShaderNodeTexImage")
        to.image = bpy.data.images.load(str(orm), check_existing=True)
        to.image.name = Path(orm).stem
        to.image.colorspace_settings.name = "Non-Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(to.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    return mat


def make_mesh_obj(name, verts, faces, mat, uv_scale=4.0, smooth=True):
    m = bpy.data.meshes.new(name)
    m.from_pydata(verts, [], faces)
    m.update()
    obj = bpy.data.objects.new(name, m)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    for f in m.polygons:
        f.use_smooth = smooth
    bm = bmesh.new()
    bm.from_mesh(m)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(m)
    bm.free()
    uv = m.uv_layers.new(name="UVMap")
    for poly in m.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            co = m.vertices[m.loops[li].vertex_index].co
            if ax >= ay and ax >= az:
                uv.data[li].uv = (co.y * uv_scale, co.z * uv_scale)
            elif ay >= az:
                uv.data[li].uv = (co.x * uv_scale, co.z * uv_scale)
            else:
                uv.data[li].uv = (co.x * uv_scale, co.y * uv_scale)
    return obj


def stitch_rings(verts, faces, rings, close_start=False, close_end=False):
    base = len(verts)
    n_seg = len(rings[0])
    for r in rings:
        verts.extend(r)
    for ri in range(len(rings) - 1):
        for j in range(n_seg):
            jn = (j + 1) % n_seg
            a = base + ri * n_seg + j
            b = base + ri * n_seg + jn
            c = base + (ri + 1) * n_seg + jn
            d = base + (ri + 1) * n_seg + j
            faces.append((a, b, c, d))
    if close_start:
        c_idx = len(verts)
        verts.append(sum((V(p) for p in rings[0]), V((0, 0, 0))) / n_seg)
        for j in range(n_seg):
            jn = (j + 1) % n_seg
            faces.append((c_idx, base + jn, base + j))
    if close_end:
        c_idx = len(verts)
        last = base + (len(rings) - 1) * n_seg
        verts.append(sum((V(p) for p in rings[-1]), V((0, 0, 0))) / n_seg)
        for j in range(n_seg):
            jn = (j + 1) % n_seg
            faces.append((c_idx, last + j, last + jn))


def export_clean_gltf(objs, stem):
    raw = STAGE / f"{stem}_raw.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(
        filepath=str(raw),
        export_format="GLB",
        use_selection=True,
        export_tangents=True,
        export_normals=True,
        export_texcoords=True,
        export_materials="EXPORT",
    )
    # Unpack external texture URIs (zero duplicate embedded textures!)
    src = raw.read_bytes()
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
        jpg_name = im["name"] + ".jpg"
        if (TEX_DIR / name).exists():
            im["uri"] = "../textures/" + name
        elif (TEX_DIR / jpg_name).exists():
            im["uri"] = "../textures/" + jpg_name
        elif (OUT_DIR / name).exists():
            im["uri"] = name
        elif (OUT_DIR / jpg_name).exists():
            im["uri"] = jpg_name
        else:
            (OUT_DIR / name).write_bytes(data)
            imp = OUT_DIR / (name + ".import")
            imp.write_text(
                '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n'
                'compress/mode=2\ncompress/normal_map=' + ('1' if 'normal' in name else '0') +
                '\nmipmaps/generate=true\ndetect_3d/compress_to=0\n',
                encoding="utf8",
            )
            im["uri"] = name
    buf = bytearray()
    newviews, renum = [], {}
    for i, view in enumerate(views):
        if i in imgviews:
            continue
        a = view.get("byteOffset", 0)
        idx = len(buf)
        buf.extend(main[a:a + view["byteLength"]])
        buf.extend(b"\x00" * (-len(buf) % 4))
        view["byteOffset"] = idx
        renum[i] = len(newviews)
        newviews.append(view)
    for acc in d["accessors"]:
        if "bufferView" in acc:
            acc["bufferView"] = renum[acc["bufferView"]]
    d["bufferViews"] = newviews
    d["buffers"] = [dict(byteLength=len(buf), uri=f"{stem}.bin")]
    (OUT_DIR / f"{stem}.bin").write_bytes(buf)
    (OUT_DIR / f"{stem}.gltf").write_text(json.dumps(d, separators=(",", ":")), encoding="utf8")
    print("WEAPON_READY", stem, len(buf), [im["uri"] for im in d.get("images", [])])


def build_nord_sword():
    """Sculpt Skyrim Nordic Steel Arming Sword (exact arming_sword.glb frame: +Z blade, Y crossguard, grip at origin)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat_blade = make_mat(
        "Mat_NordBladeSteel",
        TEX_DIR / "armor_steel_albedo.jpg",
        TEX_DIR / "armor_steel_normal.jpg",
        TEX_DIR / "armor_steel_orm.jpg",
        rough=0.26, metal=0.94,
    )
    mat_iron = make_mat(
        "Mat_NordHiltIron",
        TEX_DIR / "armor_steel_albedo.jpg",
        TEX_DIR / "armor_steel_normal.jpg",
        TEX_DIR / "armor_steel_orm.jpg",
        rough=0.46, metal=0.86,
    )
    mat_brass = make_mat(
        "Mat_NordHiltBrass",
        None, TEX_DIR / "armor_steel_normal.jpg", None,
        rough=0.30, metal=0.92, col=(0.78, 0.58, 0.24, 1.0),
    )
    mat_leather = make_mat(
        "Mat_NordHiltLeather",
        OUT_DIR / "nord_glove_albedo_2k.jpg",
        OUT_DIR / "nord_glove_normal_2k.jpg",
        None,
        rough=0.76, metal=0.0,
    )

    # 1. Sculpted Lenticular Fullered Double-Edged Steel Blade (z = 0.104 -> 0.985)
    bv, bf = [], []
    # Cross-section: 12 points around blade perimeter capturing sharp cutting edges, bevel shoulders,
    # and concave central fuller (blood groove) on BOTH faces!
    blade_rings = []
    stations = [
        (0.104, 0.0295, 0.0058, 0.0000),  # Ricasso shoulder seated in crossguard
        (0.132, 0.0290, 0.0056, 0.0018),  # Fuller begins cleanly
        (0.220, 0.0278, 0.0053, 0.0022),
        (0.360, 0.0260, 0.0049, 0.0021),
        (0.520, 0.0238, 0.0045, 0.0019),
        (0.680, 0.0212, 0.0041, 0.0012),  # Fuller smoothly fades out
        (0.760, 0.0196, 0.0038, 0.0000),  # Crisp diamond central ridge toward spear point!
        (0.840, 0.0168, 0.0033, -0.0005),
        (0.910, 0.0118, 0.0025, -0.0004),
        (0.960, 0.0055, 0.0014, -0.0002),
        (0.988, 0.0004, 0.0003, 0.0000),  # Razor spear tip
    ]
    for z, hw, ht, fuller in stations:
        # 12-point symmetric cross-section around blade (Y = edge-to-edge width, X = flat thickness)
        edge_x = max(0.0002, ht * 0.08)
        mid_y = hw * 0.52
        ful_y = hw * 0.24
        ful_x = max(0.0003, ht - fuller)
        sh_x = ht * 0.92
        ring = [
            (0.0,      hw,     z),  # Front cutting edge (+Y)
            (sh_x,     mid_y,  z),  # +X bevel shoulder
            (ful_x,    ful_y,  z),  # +X fuller edge
            (ful_x * (0.72 if fuller > 0 else 1.08), 0.0, z),  # +X center (concave fuller OR raised diamond ridge!)
            (ful_x,   -ful_y,  z),
            (sh_x,    -mid_y,  z),
            (0.0,     -hw,     z),  # Back cutting edge (-Y)
            (-sh_x,   -mid_y,  z),
            (-ful_x,  -ful_y,  z),
            (-ful_x * (0.72 if fuller > 0 else 1.08), 0.0, z),
            (-ful_x,   ful_y,  z),
            (-sh_x,    mid_y,  z),
        ]
        blade_rings.append(ring)
    stitch_rings(bv, bf, blade_rings, close_start=True, close_end=True)
    o_blade = make_mesh_obj("Sword_Steel", bv, bf, mat_blade, uv_scale=3.2, smooth=False)

    # 2. Sculpted Flared Medieval Nordic Crossguard (Quillons) + Rain-Guard Langet + Octagonal Wheel Pommel!
    iv, iface = [], []
    # A. Swept octagonal tapering quillons along Y (-0.118 -> +0.118), slightly curved upward toward blade!
    q_rings = []
    q_pts = [
        (-0.118, 0.114, 0.0115, 0.0135),  # Flared left finial
        (-0.104, 0.108, 0.0095, 0.0110),
        (-0.072, 0.101, 0.0105, 0.0115),
        (-0.032, 0.098, 0.0135, 0.0145),
        ( 0.000, 0.097, 0.0175, 0.0170),  # Thick sculpted central cross block
        ( 0.032, 0.098, 0.0135, 0.0145),
        ( 0.072, 0.101, 0.0105, 0.0115),
        ( 0.104, 0.108, 0.0095, 0.0110),
        ( 0.118, 0.114, 0.0115, 0.0135),  # Flared right finial
    ]
    for y, zc, rx, rz in q_pts:
        q_rings.append([(rx * cos(j * 2 * pi / 8 + pi / 8), y, zc + rz * sin(j * 2 * pi / 8 + pi / 8)) for j in range(8)])
    stitch_rings(iv, iface, q_rings, close_start=True, close_end=True)

    # B. Pointed Gothic/Nordic Rain-Guard Langet embracing the ricasso (z = 0.097 -> 0.142)!
    lang_rings = []
    for z, rx, ry in ((0.095, 0.016, 0.033), (0.114, 0.013, 0.027), (0.132, 0.009, 0.015), (0.146, 0.006, 0.002)):
        lang_rings.append([(rx * cos(j * 2 * pi / 8), ry * sin(j * 2 * pi / 8), z) for j in range(8)])
    stitch_rings(iv, iface, lang_rings, close_start=True, close_end=True)

    # C. Sculpted Chamfered Nordic Wheel Pommel (z = -0.090 -> -0.152, oriented flat in Y-Z plane!)
    # Built as a smooth chamfered wheel disc around X axis centered at (0, 0, -0.120)
    pom_rings = []
    pc_z = -0.120
    for x_off, r_yz in ((-0.016, 0.016), (-0.013, 0.025), (-0.006, 0.030), (0.006, 0.030), (0.013, 0.025), (0.016, 0.016)):
        pom_rings.append([(x_off, r_yz * cos(j * 2 * pi / 16), pc_z + r_yz * sin(j * 2 * pi / 16)) for j in range(16)])
    stitch_rings(iv, iface, pom_rings, close_start=True, close_end=True)
    # Peened tang nut at pommel bottom (z = -0.150 -> -0.159)
    nut_rings = [
        [(0.0065 * cos(j * 2 * pi / 8), 0.0065 * sin(j * 2 * pi / 8), -0.148) for j in range(8)],
        [(0.0075 * cos(j * 2 * pi / 8), 0.0075 * sin(j * 2 * pi / 8), -0.154) for j in range(8)],
        [(0.0040 * cos(j * 2 * pi / 8), 0.0040 * sin(j * 2 * pi / 8), -0.159) for j in range(8)],
    ]
    stitch_rings(iv, iface, nut_rings, close_start=True, close_end=True)
    o_iron = make_mesh_obj("Sword_Iron", iv, iface, mat_iron, uv_scale=7.5, smooth=True)

    # 3. Contoured Waisted Stitched-Leather Grip (z = -0.090 -> +0.088) with 3 cord-riser swells!
    lv, lf = [], []
    g_rings = []
    for k in range(17):
        t = k / 16.0
        z = -0.090 + t * 0.178
        # Classic medieval bottle/waisted oval sword grip + 3 tactile leather cord-riser rings!
        waist = 1.0 + 0.10 * sin(t * pi) - 0.06 * sin(t * 2 * pi)
        riser = 0.0016 * max(0.0, math.exp(-((t - 0.50) / 0.045) ** 2) + 0.7 * math.exp(-((t - 0.25) / 0.04) ** 2) + 0.7 * math.exp(-((t - 0.75) / 0.04) ** 2))
        rx = 0.0138 * waist + riser
        ry = 0.0178 * waist + riser
        g_rings.append([(rx * cos(j * 2 * pi / 16), ry * sin(j * 2 * pi / 16), z) for j in range(16)])
    stitch_rings(lv, lf, g_rings, close_start=True, close_end=True)
    o_leather = make_mesh_obj("Sword_Leather", lv, lf, mat_leather, uv_scale=8.0, smooth=True)

    # 4. Antique Burnished Brass Grip Collars, Guard End-Rings & Pommel Medallion Inlays!
    brv, brf = [], []
    # Top & bottom grip brass ferrules + center wire-wrap ring
    for zc, rx, ry, hh in ((-0.089, 0.0155, 0.0195, 0.006), (0.085, 0.0165, 0.0210, 0.007), (0.000, 0.0162, 0.0205, 0.0035)):
        rings = [
            [(rx * 0.94 * cos(j * 2 * pi / 16), ry * 0.94 * sin(j * 2 * pi / 16), zc - hh) for j in range(16)],
            [(rx * 1.04 * cos(j * 2 * pi / 16), ry * 1.04 * sin(j * 2 * pi / 16), zc) for j in range(16)],
            [(rx * 0.94 * cos(j * 2 * pi / 16), ry * 0.94 * sin(j * 2 * pi / 16), zc + hh) for j in range(16)],
        ]
        stitch_rings(brv, brf, rings, close_start=True, close_end=True)
    # Recessed brass medallions on BOTH sides of the wheel pommel!
    for sgn in (-1.0, 1.0):
        m_rings = [
            [(sgn * 0.0155, 0.0145 * cos(j * 2 * pi / 14), pc_z + 0.0145 * sin(j * 2 * pi / 14)) for j in range(14)],
            [(sgn * 0.0182, 0.0115 * cos(j * 2 * pi / 14), pc_z + 0.0115 * sin(j * 2 * pi / 14)) for j in range(14)],
            [(sgn * 0.0190, 0.0055 * cos(j * 2 * pi / 14), pc_z + 0.0055 * sin(j * 2 * pi / 14)) for j in range(14)],
        ]
        stitch_rings(brv, brf, m_rings, close_start=True, close_end=True)
    o_brass = make_mesh_obj("Sword_Brass", brv, brf, mat_brass, uv_scale=8.0, smooth=True)

    export_clean_gltf([o_blade, o_iron, o_leather, o_brass], "nord_sword")


def build_nord_arrow():
    """Sculpt Skyrim Barbed Broadhead & 3-Vane Shield-Cut Feathered War Arrow (exact war_arrow.glb frame:
    -Y = arrowhead tip, +Y = fletched nock tail -> in Godot +Z = tip, -Z = tail!)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat_wood = make_mat(
        "Mat_NordArrowWood",
        TEX_DIR / "archer_leather_albedo.jpg",
        TEX_DIR / "archer_leather_normal.jpg",
        None,
        rough=0.72, metal=0.0, col=(0.56, 0.34, 0.18, 1.0),
    )
    mat_head = make_mat(
        "Mat_NordArrowHead",
        TEX_DIR / "armor_steel_albedo.jpg",
        TEX_DIR / "armor_steel_normal.jpg",
        TEX_DIR / "armor_steel_orm.jpg",
        rough=0.38, metal=0.90,
    )
    mat_fletch = make_mat(
        "Mat_NordArrowFletch",
        TEX_DIR / "gambeson_cloth_albedo.jpg",
        TEX_DIR / "gambeson_cloth_normal.jpg",
        None,
        rough=0.86, metal=0.0, col=(0.68, 0.24, 0.18, 1.0),
    )

    # 1. Tapered Wooden Shaft (y = -0.455 -> +0.460) with subtle nock flare at tail!
    wv, wf = [], []
    s_rings = []
    for y, r in ((-0.455, 0.0046), (-0.300, 0.0054), (0.000, 0.0056), (0.340, 0.0052), (0.440, 0.0050), (0.458, 0.0058), (0.465, 0.0042)):
        s_rings.append([(r * cos(j * 2 * pi / 10), y, r * sin(j * 2 * pi / 10)) for j in range(10)])
    stitch_rings(wv, wf, s_rings, close_start=True, close_end=True)
    o_wood = make_mesh_obj("Arrow_Wood", wv, wf, mat_wood, uv_scale=4.0, smooth=True)

    # 2. Forged Socketed Barbed Medieval Broadhead (y = -0.565 -> -0.415)
    hv, hf = [], []
    # Tapered iron socket collar + dark pitch-wrap oil collar behind socket
    soc_rings = [
        [(0.0062 * cos(j * 2 * pi / 10), -0.415, 0.0062 * sin(j * 2 * pi / 10)) for j in range(10)],
        [(0.0066 * cos(j * 2 * pi / 10), -0.445, 0.0066 * sin(j * 2 * pi / 10)) for j in range(10)],
        [(0.0054 * cos(j * 2 * pi / 10), -0.468, 0.0054 * sin(j * 2 * pi / 10)) for j in range(10)],
    ]
    stitch_rings(hv, hf, soc_rings, close_start=True, close_end=True)
    # Razor 4-facet leaf/barbed broadhead blade (X = broad cutting wings, Z = spine thickness, Y = -0.452 -> -0.568!)
    bh_rings = [
        [(0.0175, -0.452, 0.0), (0.0, -0.456, 0.0048), (-0.0175, -0.452, 0.0), (0.0, -0.456, -0.0048)],  # Swept rear barbs!
        [(0.0155, -0.482, 0.0), (0.0, -0.482, 0.0052), (-0.0155, -0.482, 0.0), (0.0, -0.482, -0.0052)],
        [(0.0105, -0.518, 0.0), (0.0, -0.518, 0.0040), (-0.0105, -0.518, 0.0), (0.0, -0.518, -0.0040)],
        [(0.0048, -0.548, 0.0), (0.0, -0.548, 0.0022), (-0.0048, -0.548, 0.0), (0.0, -0.548, -0.0022)],
        [(0.0003, -0.568, 0.0), (0.0, -0.568, 0.0003), (-0.0003, -0.568, 0.0), (0.0, -0.568, -0.0003)],  # Needle tip
    ]
    stitch_rings(hv, hf, bh_rings, close_start=True, close_end=True)
    o_head = make_mesh_obj("Arrow_Head", hv, hf, mat_head, uv_scale=8.0, smooth=False)

    # 3. Three Sculpted Parabolic Medieval Shield-Cut Goose-Feather Vanes (120° apart, y = 0.282 -> 0.440)
    fv, ff = [], []
    # Smooth tapered feather profile (u=0 front quill -> u=1 curved shield-cut rear drop!)
    profile = [
        (0.282, 0.0052),
        (0.305, 0.0125),
        (0.338, 0.0185),
        (0.376, 0.0218),
        (0.412, 0.0225),
        (0.432, 0.0195),
        (0.442, 0.0060),
    ]
    for k in range(3):
        ang = k * (2.0 * pi / 3.0) + 0.52
        rx, rz = cos(ang), sin(ang)
        tx, tz = -sin(ang), cos(ang)
        thick = 0.0010
        base = len(fv)
        for y, h_out in profile:
            # Slight natural aerodynamic helical twist along vane!
            tw = (y - 0.36) * 0.012
            # 4 verts per slice: inner-left, outer-left, outer-right, inner-right (solid thin sculpted vane!)
            fv.append((rx * 0.0048 - tx * thick, y, rz * 0.0048 - tz * thick))
            fv.append((rx * h_out - tx * (thick * 0.35 + tw), y, rz * h_out - tz * (thick * 0.35 + tw)))
            fv.append((rx * h_out + tx * (thick * 0.35 - tw), y, rz * h_out + tz * (thick * 0.35 - tw)))
            fv.append((rx * 0.0048 + tx * thick, y, rz * 0.0048 + tz * thick))
        for si in range(len(profile) - 1):
            a = base + si * 4
            b = base + (si + 1) * 4
            ff.append((a + 0, a + 1, b + 1, b + 0))  # Side 1
            ff.append((a + 1, a + 2, b + 2, b + 1))  # Top curved crest
            ff.append((a + 2, a + 3, b + 3, b + 2))  # Side 2
        # Close rear shield-cut edge cleanly
        last = base + (len(profile) - 1) * 4
        ff.append((last + 0, last + 3, last + 2, last + 1))
    # Subtle crimson thread binding collars at front & rear of fletching!
    for cy in (0.280, 0.443):
        c_rings = [
            [(0.0062 * cos(j * 2 * pi / 10), cy - 0.005, 0.0062 * sin(j * 2 * pi / 10)) for j in range(10)],
            [(0.0065 * cos(j * 2 * pi / 10), cy + 0.005, 0.0065 * sin(j * 2 * pi / 10)) for j in range(10)],
        ]
        stitch_rings(fv, ff, c_rings, close_start=True, close_end=True)
    o_fletch = make_mesh_obj("Arrow_Fletch", fv, ff, mat_fletch, uv_scale=9.0, smooth=True)

    export_clean_gltf([o_wood, o_head, o_fletch], "nord_arrow")


if __name__ == "__main__":
    build_nord_sword()
    build_nord_arrow()
