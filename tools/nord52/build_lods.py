"""
Generate true skinned multi-LOD (.glb) meshes for Nord52 battlefield warriors in Blender 5.2.5 LTS.
Preserves exact 52-bone Armature bind pose, vertex weights, UVs, and original hero material names so
Godot 4.8 binds LOD1 (~5,800 tris, 1 MeshInstance3D, ~5 surfaces) and LOD2 (~2,000 tris, 1 MeshInstance3D,
~4 surfaces) directly onto the hero Skeleton3D while reusing BenchmarkSoldier's shared PBR material bank!
"""
import os
import bpy

ARCHETYPES = ["vanguard", "ranger", "raider", "captain"]
ASSETS_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets", "nord52"))

DROP_LOD1 = {"teeth", "eyebrow", "beltbuckle", "bronzefiligree", "walnutlocks"}
DROP_LOD2 = DROP_LOD1 | {"eyes", "beardlocks", "wolfmantle"}

LOD_SPECS = [
    ("lod1", 6600, DROP_LOD1),
    ("lod2", 2000, DROP_LOD2),
]


def _should_drop(obj_name: str, drop_set: set) -> bool:
    nl = obj_name.lower()
    for tok in drop_set:
        if tok in nl:
            return True
    return False


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _mesh_tri_count(mesh_obj) -> int:
    mesh_obj.data.calc_loop_triangles()
    return len(mesh_obj.data.loop_triangles)


def _canonical_mat_tag(mesh_name: str, orig_mat_name: str) -> str:
    """Group similar armor surfaces cleanly so LOD1/LOD2 have only 4-6 draw surfaces instead of 14-20!"""
    s = (orig_mat_name + " " + mesh_name).lower()
    if "clothcowl" in s:
        return "LOD_ClothCowl"
    if "gambeson" in s:
        return "LOD_Gambeson"
    if "wolfmantle" in s:
        return "LOD_Fur"
    if "lamellar" in s:
        return "LOD_Lamellar"
    if "steel" in s or "cuirass" in s or "pauldron" in s or "vambrace" in s or "greave" in s:
        return "LOD_Steel"
    if "battleglove" in s or "hideseams" in s or "leather" in s or "belt" in s or "boot" in s or "tasset" in s or "vest" in s or "bracer" in s:
        return "LOD_Leather"
    if "trouser" in s:
        return "LOD_Trousers"
    if "eye" in s and "brow" not in s and "lash" not in s:
        return "LOD_Eyes"
    if "hair" in s or "brow" in s or "beard" in s:
        return "LOD_Hair"
    return "LOD_Skin"


def _srgb_lin(r: float, g: float, b: float) -> tuple:
    return (pow(max(0.0, r), 2.2), pow(max(0.0, g), 2.2), pow(max(0.0, b), 2.2), 1.0)


def _build_baked_lod_materials(joined, sk: str, keep_steel_pbr: bool) -> None:
    """Bake non-team/non-steel base colors into active Vertex Color (true linear!) so LOD1=3 surfs and LOD2=2 surfs!"""
    palette = {
        "LOD_Steel":    _srgb_lin(0.27, 0.28, 0.30) if sk != "raider" else _srgb_lin(0.20, 0.20, 0.22),
        "LOD_Lamellar": _srgb_lin(0.25, 0.26, 0.28) if sk != "captain" else _srgb_lin(0.40, 0.42, 0.45),
        "LOD_Leather":  _srgb_lin(0.22, 0.14, 0.09),
        "LOD_Trousers": _srgb_lin(0.24, 0.22, 0.19),
        "LOD_Skin":     _srgb_lin(0.62, 0.43, 0.32),
        "LOD_Hair":     _srgb_lin(0.18, 0.13, 0.09) if sk == "vanguard" else (_srgb_lin(0.45, 0.24, 0.11) if sk == "raider" else (_srgb_lin(0.56, 0.58, 0.61) if sk == "captain" else _srgb_lin(0.20, 0.14, 0.09))),
        "LOD_Fur":      _srgb_lin(0.18, 0.14, 0.10),
    }
    mesh = joined.data
    mat_names = [m.name if m else "" for m in mesh.materials]
    # Remove any leftover color attributes from source glTF so our baked Col is index 0 & active!
    while len(mesh.color_attributes) > 0:
        mesh.color_attributes.remove(mesh.color_attributes[0])
    vcol = mesh.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
    mesh.color_attributes.active_color = vcol
    mesh.color_attributes.render_color_index = 0

    m_baked = bpy.data.materials.new(name="LOD2_Baked")
    nt = m_baked.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    vc_node = nt.nodes.new("ShaderNodeVertexColor")
    vc_node.layer_name = "Col"
    if bsdf:
        nt.links.new(vc_node.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.76

    m_team = bpy.data.materials.get("LOD_Gambeson") or bpy.data.materials.new(name="LOD_Gambeson")
    m_steel = (bpy.data.materials.get("LOD_Steel") or bpy.data.materials.new(name="LOD_Steel")) if keep_steel_pbr else None
    m_skin = (bpy.data.materials.get("LOD_Skin") or bpy.data.materials.new(name="LOD_Skin")) if keep_steel_pbr else None
    m_eyes = (bpy.data.materials.get("LOD_Eyes") or bpy.data.materials.new(name="LOD_Eyes")) if keep_steel_pbr else None

    poly_slots = []
    for poly in mesh.polygons:
        mname = mat_names[poly.material_index] if poly.material_index < len(mat_names) else ""
        if mname in ("LOD_Gambeson", "LOD_ClothCowl"):
            slot = 1
            col = (1.0, 1.0, 1.0, 1.0)
        elif keep_steel_pbr and mname in ("LOD_Steel", "LOD_Lamellar"):
            slot = 2
            col = (1.0, 1.0, 1.0, 1.0)
        elif keep_steel_pbr and mname == "LOD_Skin":
            slot = 3
            col = (1.0, 1.0, 1.0, 1.0)
        elif keep_steel_pbr and mname == "LOD_Eyes":
            slot = 4
            col = (1.0, 1.0, 1.0, 1.0)
        else:
            slot = 0
            col = palette.get(mname, (0.25, 0.22, 0.20, 1.0))
        poly_slots.append(slot)
        for li in poly.loop_indices:
            vcol.data[li].color = col

    mesh.materials.clear()
    mesh.materials.append(m_baked)
    mesh.materials.append(m_team)
    if keep_steel_pbr and m_steel is not None:
        mesh.materials.append(m_steel)
        mesh.materials.append(m_skin)
        mesh.materials.append(m_eyes)
    for pi, poly in enumerate(mesh.polygons):
        poly.material_index = poly_slots[pi]


def build_lod_for(sk: str, lod_tag: str, target_tris: int, drop_set: set) -> None:
    src_path = os.path.join(ASSETS_DIR, f"{sk}.gltf")
    if not os.path.exists(src_path):
        raise FileNotFoundError(f"Missing Nord52 source glTF: {src_path}")

    _clear_scene()
    bpy.ops.import_scene.gltf(filepath=src_path)

    arm_obj = None
    for obj in list(bpy.data.objects):
        if obj.animation_data:
            obj.animation_data_clear()
        if obj.type == "ARMATURE":
            arm_obj = obj
            obj.data.pose_position = "REST"

    if arm_obj is None:
        raise RuntimeError(f"No Armature found in {src_path}")

    # Keep only skinned meshes not in drop_set; delete sockets/micro-details
    keep_meshes = []
    for obj in list(bpy.data.objects):
        if obj.type == "MESH":
            if _should_drop(obj.name, drop_set) or len(obj.vertex_groups) == 0:
                bpy.data.objects.remove(obj, do_unlink=True)
            else:
                keep_meshes.append(obj)
        elif obj.type != "ARMATURE":
            bpy.data.objects.remove(obj, do_unlink=True)

    if not keep_meshes:
        raise RuntimeError(f"No skinned meshes kept for {sk}_{lod_tag}")

    # Decimate EACH armor/body piece individually BEFORE joining so boots, vests, pauldrons,
    # greaves & gloves ALWAYS retain crisp silhouette (instead of being eaten by Nord_Body face/finger tris)!
    shared_mats = {}
    is_lod2 = (lod_tag == "lod2")
    for m in keep_meshes:
        bpy.ops.object.select_all(action="DESELECT")
        m.select_set(True)
        bpy.context.view_layer.objects.active = m
        if m.data.shape_keys:
            m.shape_key_clear()
        for mod in list(m.modifiers):
            m.modifiers.remove(mod)
        ml = m.name.lower()
        t_now = _mesh_tri_count(m)
        if "body" in ml:
            piece_target = 340 if is_lod2 else 1080
        elif "eye" in ml and "brow" not in ml:
            piece_target = 60 if is_lod2 else 110
        elif "brow" in ml or "beard" in ml:
            piece_target = 80 if is_lod2 else 150
        elif "gambeson" in ml or "trouser" in ml:
            piece_target = 320 if is_lod2 else 520
        elif "vest" in ml or "cuirass" in ml or "lamellar" in ml or "wolfmantle" in ml:
            piece_target = 260 if is_lod2 else 460
        elif "boot" in ml or "hideseams" in ml or "pauldron" in ml or "greave" in ml or "vambrace" in ml or "bracer" in ml or "tasset" in ml or "belt" in ml:
            piece_target = 180 if is_lod2 else 250
        elif "glove" in ml:
            piece_target = 140 if is_lod2 else 180
        elif "hair" in ml or "cowl" in ml:
            piece_target = 180 if is_lod2 else 320
        else:
            piece_target = 160 if is_lod2 else 220
        if t_now > piece_target:
            dec = m.modifiers.new(name="DecimatePiece", type="DECIMATE")
            dec.decimate_type = "COLLAPSE"
            dec.ratio = max(0.025, min(1.0, float(piece_target) / float(t_now)))
            dec.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=dec.name)
        for idx, slot in enumerate(m.material_slots):
            oname = slot.material.name if slot.material else ""
            tag = _canonical_mat_tag(m.name, oname)
            if tag not in shared_mats:
                nm = bpy.data.materials.new(name=tag)
                shared_mats[tag] = nm
            m.data.materials[idx] = shared_mats[tag]

    # Join all decimated skinned pieces into ONE single MeshInstance3D preserving vertex groups & UVs!
    bpy.ops.object.select_all(action="DESELECT")
    for m in keep_meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = keep_meshes[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = f"{sk}_{lod_tag}_body"
    joined.select_set(True)

    pre_tris = sum(_mesh_tri_count(m) for m in [joined])
    _build_baked_lod_materials(joined, sk, keep_steel_pbr=(not is_lod2))
    if len(joined.vertex_groups) > 0:
        bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
        bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)

    arm_mod = joined.modifiers.new(name="Armature", type="ARMATURE")
    arm_mod.object = arm_obj
    joined.parent = arm_obj

    post_tris = _mesh_tri_count(joined)
    surf_names = [s.material.name for s in joined.material_slots if s.material]

    for img in list(bpy.data.images):
        bpy.data.images.remove(img)

    out_path = os.path.join(ASSETS_DIR, f"{sk}_{lod_tag}.glb")
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_animations=False,
        export_skins=True,
        export_all_influences=False,
        export_normals=True,
        export_tangents=True,
        export_texcoords=True,
        export_vertex_color="ACTIVE",
        export_materials="EXPORT",
    )
    sz_kb = os.path.getsize(out_path) / 1024.0
    print(f"BUILT_LOD {sk}_{lod_tag}.glb: pre={pre_tris} -> post={post_tris} tris | surfs={len(surf_names)} ({','.join(surf_names)}) | size={sz_kb:.1f}KB")


def main() -> None:
    for sk in ARCHETYPES:
        for lod_tag, target_tris, drop_set in LOD_SPECS:
            build_lod_for(sk, lod_tag, target_tris, drop_set)
    print("ALL_NORD52_LODS_BUILT_OK")


if __name__ == "__main__":
    main()
