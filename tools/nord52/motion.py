"""Bake 100% Real Human Motion-Capture (Mixamo Knight / Pro Longbow / MeleeLib + Drop-In FBX/GLB Inbox)
into the Nord52 52-bone glTF warrior roster via canonical T-pose world-delta retargeting in Blender 5.2.5 LTS.
No hand-typed puppet combat angles; drop any new Mixamo .fbx/.glb into tools/nord52/mocap_inbox/<slot>.fbx to override!
"""
import hashlib
import json
import os
import shutil
import struct
import sys
from pathlib import Path
from mathutils import Euler, Matrix, Quaternion, Vector as V

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import retarget_mocap as rm  # noqa: E402

X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))


def asq(q):
    return [q.x, q.y, q.z, q.w]


def quat(n):
    x, y, z, w = n.get("rotation", [0, 0, 0, 1])
    return Quaternion((w, x, y, z)).normalized()


# Curated Real-Human Mocap Manifest for all 3P Nord52 animation slots.
# Each tuple: (slot_name, builtin_clip_name, kwargs_for_retarget_clip)
MOCAP_SLOTS = [
    # --- Core Armed Locomotion & Base ---
    ("resting",      "knight_idle",       dict(out_dur=2.56, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),
    ("walk",         "knight_walk",       dict(out_dur=1.10, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),
    ("jog",          "knight_run",        dict(out_dur=0.72, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),
    ("stride_walk",  "knight_walk",       dict(out_dur=1.10, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),
    ("stride_jog",   "knight_run",        dict(out_dur=0.72, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),
    ("jump_take",    "knight_jump",       dict(trim=(0.00, 0.22), out_dur=0.20, loop=False, in_place=True, xz_lunge_scale=0.0, floor_lock=True)),
    ("jump_air",     "knight_jump",       dict(trim=(0.22, 0.60), out_dur=0.44, loop=False, in_place=True, xz_lunge_scale=0.0, floor_lock=False, airborne_y_scale=0.45)),
    ("jump_land",    "knight_jump",       dict(trim=(0.60, 0.86), out_dur=0.28, loop=False, in_place=True, xz_lunge_scale=0.0, floor_lock=True)),
    ("climb_ladder", "melee_ladder",      dict(out_dur=0.88, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),

    # --- Combat Stances (Full-body real human mocap!) ---
    ("carry",        "knight_idle",       dict(out_dur=2.56, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),
    ("guard",        "melee_guard",       dict(out_dur=1.34, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True,
                                               world_post_euler={"LeftArm": (-0.16, -0.26, 0.0), "LeftForeArm": (-0.22, 0.28, 0.0), "LeftHand": (-0.36, 1.38, 0.0)})),
    ("single",       "melee_light_idle",  dict(out_dur=1.42, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),

    # --- Archery (Mixamo Pro Longbow: relaxed hip idle/walk/run -> authentic sideways aim-walk & full-draw -> crisp release!) ---
    ("bow_low",       "archer_idle",       dict(out_dur=4.40, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),
    ("bow_high",      "archer_overdraw",   dict(out_dur=3.40, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),
    ("bow_move_walk", "archer_walk",       dict(out_dur=1.10, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),
    ("bow_move_jog",  "archer_run",        dict(out_dur=0.72, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),
    ("bow_walk",      "archer_aim_walk",   dict(out_dur=1.18, loop=True,  in_place=True, xz_lunge_scale=0.0,  floor_lock=True)),
    ("bow_release",   "archer_shoot",      dict(trim=(0.00, 0.66), out_dur=0.58, loop=False, in_place=True, xz_lunge_scale=0.10, floor_lock=True)),

    # --- Sword & Shield Active Combat OneShots (Trimmed to punchy Skyrim combat cadence with recovery!) ---
    ("swing_a",      "knight_slash_a",     dict(trim=(0.16, 1.48), out_dur=0.80, loop=False, in_place=True, xz_lunge_scale=0.62, floor_lock=True)),
    ("swing_b",      "knight_slash_b",     dict(trim=(0.18, 1.60), out_dur=0.82, loop=False, in_place=True, xz_lunge_scale=0.52, floor_lock=True)),
    ("swing_c",      "melee_uppercut",     dict(trim=(0.12, 1.24), out_dur=0.78, loop=False, in_place=True, xz_lunge_scale=0.38, floor_lock=True)),
    ("chop_heavy",   "brute_chop_heavy",   dict(trim=(0.14, 1.42), out_dur=0.94, loop=False, in_place=True, xz_lunge_scale=0.85, floor_lock=True,
                                                lunge_push=(0.36, 0.58, 0.22, 0.11))),
    ("sprint_slash", "melee_slash1",       dict(trim=(0.08, 1.04), out_dur=0.72, loop=False, in_place=True, xz_lunge_scale=0.35, floor_lock=True)),
    ("bash",         "knight_shield_bash", dict(trim=(0.00, 0.68), out_dur=0.52, loop=False, in_place=True, xz_lunge_scale=0.0,  floor_lock=True,
                                                world_post_euler={"LeftForeArm": (0.0, 0.35, 0.0), "LeftHand": (0.0, 1.28, 0.0)},
                                                lunge_push=(0.10, 0.42, 0.18, 0.03))),
    ("reel",         "knight_react",       dict(trim=(0.00, 0.70), out_dur=0.54, loop=False, in_place=True, xz_lunge_scale=0.25, floor_lock=True)),
    ("parry_recoil", "melee_parried",      dict(trim=(0.00, 1.18), out_dur=0.84, loop=False, in_place=True, xz_lunge_scale=0.25, floor_lock=True)),
]


def build(here, stage, src_glb="atelier.glb", out_stem="vanguard", skin_rough_name="nord_skin_rough.jpg"):
    import bpy
    assert bpy.app.version[:2] == (5, 2), "Requires Blender 5.2 LTS"

    assets = here.parents[1] / "assets"
    out = assets / "nord52"
    out.mkdir(exist_ok=True)
    src = (stage / src_glb).read_bytes()
    off = 20 + struct.unpack_from("<I", src, 12)[0]
    d = json.loads(src[20:off])
    main = src[off + 8:]
    views = d["bufferViews"]

    # Images live outside the mesh; reuse existing VRAM-compressed textures where possible.
    imgviews = set()
    for im in d["images"]:
        iv = im.pop("bufferView")
        imgviews.add(iv)
        vi = views[iv]
        a = vi.get("byteOffset", 0)
        data = main[a:a + vi["byteLength"]]
        ext = ".png" if im.pop("mimeType") == "image/png" else ".jpg"
        name = im["name"] + ext
        common = assets / "textures" / name
        if common.exists() and common.read_bytes() == data:
            im["uri"] = "../textures/" + name
        else:
            target_im = out / name
            if not target_im.exists() or target_im.read_bytes() != data:
                target_im.write_bytes(data)
            im["uri"] = name

    rough_src = stage / skin_rough_name
    if rough_src.exists():
        rough_dst = out / skin_rough_name
        if not rough_dst.exists() or rough_dst.read_bytes() != rough_src.read_bytes():
            shutil.copyfile(rough_src, rough_dst)

    for m in d["materials"]:
        if m["name"] in ("Mat_NordSteel", "Mat_NordSteelBright", "Mat_NordIron"):
            pmr = m.get("pbrMetallicRoughness", {})
            if "metallicRoughnessTexture" in pmr:
                m["occlusionTexture"] = {"index": pmr["metallicRoughnessTexture"]["index"], "strength": 0.77}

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
    assert len(joints) == 52, f"Expected 52 Nord52 joints, got {len(joints)}"
    rest = {k: quat(nodes[ids[k]]) for k in joints}
    tr = {k: V(nodes[ids[k]]["translation"]) for k in joints}

    # Build LeftGripSocket & RightGripSocket inside hand bones
    palm = {}
    for side, s in [("Left", 1), ("Right", -1)]:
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

    def add(name, seconds, poses):
        ss, cc = [], []
        times = accessor([i * seconds / (len(poses) - 1) for i in range(len(poses))], "SCALAR")
        for k in poses[0]:
            if k == "loc":
                path = "translation"
                bone = "Hips"
                output = accessor([list(p[k]) for p in poses], "VEC3")
            else:
                bone = k
                path = "rotation"
                qs = []
                for p in poses:
                    q = p[k].normalized()
                    if qs and q.dot(qs[-1]) < 0:
                        q.negate()
                    qs.append(q)
                output = accessor([asq(q) for q in qs], "VEC4")
            cc.append(dict(sampler=len(ss), target=dict(node=ids[bone], path=path)))
            ss.append(dict(input=times, output=output, interpolation="LINEAR"))
        d["animations"].append(dict(name=name, samplers=ss, channels=cc))

    # Build canonical Nord52 T-pose context ONCE for this warrior's exact proportions
    nord_ctx = rm.build_nord52_tpose(nodes, ids, rest, tr)
    mocap_cache = {}

    for slot_name, builtin_clip, kwargs in MOCAP_SLOTS:
        cache_key = (slot_name, builtin_clip)
        if cache_key not in mocap_cache:
            mocap_cache[cache_key] = rm.load_slot_mocap(here, slot_name, builtin_clip)
        dur, poses = rm.retarget_clip(mocap_cache[cache_key], nord_ctx, **kwargs)
        add(slot_name, dur, poses)

    # Bake 30-finger articulated grip poses (glove / loose / string) layered cleanly in NordMotion
    for name in ("glove", "loose", "string"):
        p = {}
        for side, s in [("Left", 1), ("Right", -1)]:
            for j, f in enumerate(("Index", "Middle", "Ring", "Pinky", "Thumb")):
                gp = Quaternion()
                base = side + "Hand" + f
                for i in range(3):
                    k = base + str(i + 1)
                    g = gp @ rest[k]
                    curl = -s
                    if f == "Thumb":
                        vec = [(0.46, 0.06, 0.88), (0.88, -0.16, 0.48), (-0.22, -0.76, 0.58)][i]
                    else:
                        vec = [(0.90, 0.0, 0.38), (0.80, 0.0, -0.60), (-0.22, 0.0, -0.96)][i]
                        if j == 3:
                            vec = [(0.82, 0.07, 0.44), (0.74, 0.0, -0.64), (-0.14, 0.0, -0.98)][i]
                        if name == "string" and s == -1:
                            vec = [(0.63, 0.0, 0.80), (0.94, 0.0, -0.13), (0.14, 0.0, -0.96)][i]
                    target = palm[side] @ V((vec[0] * curl, vec[1], vec[2])).normalized()
                    q = (g @ Y).rotation_difference(target) @ g
                    if name == "loose" and s == 1:
                        q = g.slerp(q, 0.56)
                    p[k] = gp.inverted() @ q
                    gp = q
        add(name, 1.0, [p, p])

    d.setdefault("asset", {})["generator"] = "Nord52-Mocap-" + hashlib.md5(buf).hexdigest()[:12]
    d["buffers"] = [dict(byteLength=len(buf), uri=out_stem + ".bin")]
    (out / (out_stem + ".bin")).write_bytes(buf)
    (out / (out_stem + ".gltf")).write_text(json.dumps(d, separators=(",", ":")), encoding="utf8")
    for f in out.iterdir():
        if f.suffix not in (".png", ".jpg"):
            continue
        cfg = f.with_name(f.name + ".import")
        if not cfg.exists():
            cfg.write_text(
                '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n'
                'compress/mode=2\ncompress/normal_map=' + ("1" if "normal" in f.name else "0") +
                "\nmipmaps/generate=true\ndetect_3d/compress_to=0\n"
            )
    print("NORD_MOCAP_READY", out_stem, len(d["animations"]), len(buf), [a["uri"] for a in d["images"]])


if __name__ == "__main__":
    stage = Path(os.environ.get("NORD_STAGE", r"D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52"))
    if os.environ.get("NORD_ALL_ROSTER", "0") == "1":
        jobs = [
            (stage, "atelier.glb", "vanguard"),
            (stage / "roster", "ranger_atelier.glb", "ranger"),
            (stage / "roster", "raider_atelier.glb", "raider"),
            (stage / "roster", "captain_atelier.glb", "captain"),
        ]
        missing = [str(stg / glb) for stg, glb, _ in jobs if not (stg / glb).exists()]
        if missing:
            raise FileNotFoundError(
                "Missing Nord52 intermediate stage GLB(s) required for NORD_ALL_ROSTER=1:\n  - "
                + "\n  - ".join(missing)
                + "\nRegenerate with tools/nord52/build.ps1 (for atelier.glb) and tools/nord52/build_roster.py (for roster/*_atelier.glb), "
                + "or restore from D:\\AGY_Workspace\\_backups\\v250_baseline_20261213\\blender_stage_deps\\."
            )
        for stg, glb, stem in jobs:
            build(HERE, stg, src_glb=glb, out_stem=stem, skin_rough_name="nord_skin_rough.jpg")
    else:
        src_glb = os.environ.get("NORD_SRC_GLB", "atelier.glb")
        if not (stage / src_glb).exists():
            raise FileNotFoundError(
                f"Missing intermediate stage GLB: {stage / src_glb}. "
                "Regenerate with tools/nord52/build.ps1 or restore from backup blender_stage_deps."
            )
        build(
            HERE,
            stage,
            src_glb=src_glb,
            out_stem=os.environ.get("NORD_OUT_STEM", "vanguard"),
            skin_rough_name=os.environ.get("NORD_SKIN_ROUGH", "nord_skin_rough.jpg"),
        )
