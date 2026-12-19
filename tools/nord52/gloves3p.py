"""Shared Blender 5.2.5 helper: attach conformal Fingerless 2K Stitched Leather Battle-Gloves
(Nord_BattleGloves) directly onto any Nord52 warrior's real MPFB2 hands so 3P hands match 1P 100%!
"""
from pathlib import Path
import bmesh
import bpy

OUT_DIR = Path(__file__).resolve().parents[2] / "assets" / "nord52"


def add_3p_battle_gloves(rig, body_obj):
    glove_obj = body_obj.copy()
    glove_obj.data = body_obj.data.copy()
    glove_obj.name = "Nord_BattleGloves"
    bpy.context.collection.objects.link(glove_obj)
    glove_obj.shape_key_clear()

    # Map polygon -> dominant bone name
    vg_names = {vg.index: vg.name for vg in glove_obj.vertex_groups}
    fore_spans = {}
    prox_spans = {}
    for side in ("Left", "Right"):
        bf = rig.data.bones.get(side + "ForeArm")
        if bf:
            fore_spans[side + "ForeArm"] = (bf.head_local.copy(), bf.tail_local.copy())
        for f in ("Index", "Middle", "Ring", "Pinky", "Thumb"):
            bp = rig.data.bones.get(f"{side}Hand{f}1")
            if bp:
                prox_spans[f"{side}Hand{f}1"] = (bp.head_local.copy(), bp.tail_local.copy())

    def proj_frac(pt, a, b):
        ab = b - a
        return (pt - a).dot(ab) / max(1e-6, ab.length_squared)

    keep = set()
    for poly in glove_obj.data.polygons:
        scores = {}
        for li in poly.loop_indices:
            v = glove_obj.data.vertices[glove_obj.data.loops[li].vertex_index]
            for g in v.groups:
                bn = vg_names.get(g.group, "")
                scores[bn] = scores.get(bn, 0.0) + g.weight
        db = max(scores.items(), key=lambda kv: kv[1])[0] if scores else ""
        if db in ("LeftHand", "RightHand"):
            keep.add(poly.index)
        elif db in prox_spans:
            a, b = prox_spans[db]
            if proj_frac(poly.center, a, b) <= 0.60:
                keep.add(poly.index)
        elif db in fore_spans:
            a, b = fore_spans[db]
            if proj_frac(poly.center, a, b) >= 0.80:
                keep.add(poly.index)

    bm = bmesh.new()
    bm.from_mesh(glove_obj.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * 0.0024
    bm.to_mesh(glove_obj.data)
    bm.free()

    bpy.ops.object.select_all(action="DESELECT")
    glove_obj.select_set(True)
    bpy.context.view_layer.objects.active = glove_obj
    sol = glove_obj.modifiers.new("GloveRim", "SOLIDIFY")
    sol.thickness = 0.0016
    sol.offset = 0.2
    bpy.ops.object.modifier_move_to_index(modifier="GloveRim", index=0)
    bpy.ops.object.modifier_apply(modifier="GloveRim")

    # Box-project clean UVs for 2K stitched leather battle-glove maps
    uv = glove_obj.data.uv_layers.active or glove_obj.data.uv_layers.new(name="UVMap")
    for poly in glove_obj.data.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            co = glove_obj.data.vertices[glove_obj.data.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                u, v = co.x * 6.8, co.y * 6.8
            elif ax >= ay:
                u, v = co.y * 6.8, co.z * 6.8
            else:
                u, v = co.x * 6.8, co.z * 6.8
            uv.data[li].uv = (u, v)

    mat = bpy.data.materials.new("Mat_NordBattleGloves")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.72
    bsdf.inputs["Metallic"].default_value = 0.0
    alb = OUT_DIR / "nord_glove_albedo_2k.jpg"
    nrm = OUT_DIR / "nord_glove_normal_2k.jpg"
    if alb.exists():
        ti = nt.nodes.new("ShaderNodeTexImage")
        ti.image = bpy.data.images.load(str(alb), check_existing=True)
        ti.image.name = alb.stem
        nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
    if nrm.exists():
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = bpy.data.images.load(str(nrm), check_existing=True)
        tn.image.name = nrm.stem
        tn.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = 1.0
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    glove_obj.data.materials.clear()
    glove_obj.data.materials.append(mat)
    print("ADDED_3P_GLOVES", len(glove_obj.data.polygons))
    return glove_obj
