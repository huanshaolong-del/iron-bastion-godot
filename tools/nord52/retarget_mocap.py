"""Universal Real-Human Mocap Retargeter for Nord52 (52-bone MPFB2/Mixamo-compatible skeleton).

Supports two sources seamlessly:
1. Built-in curated real-human mocap clips (tools/nord52/mocap_clips/*.json.gz), extracted in
   Godot SkeletonProfileHumanoid canonical T-pose world-delta format (+X=Left, +Y=Up, +Z=Forward).
2. Drop-in Mixamo .fbx or Quaternius/glTF .glb files placed in tools/nord52/mocap_inbox/<slot>.{fbx,glb},
   imported directly via Blender 5.2.5 LTS and converted into identical T-pose world-deltas!

Core retargeting math (rotation-delta invariant to bone local roll/axis conventions):
    Q_target_global(b, t) = Q_delta_world(b, t) @ Q_nord52_tpose_global(b)
    Q_target_local(b, t)  = Q_target_global(parent(b), t)^-1 @ Q_target_global(b, t)
"""
from __future__ import annotations

import gzip
import json
import math
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from mathutils import Euler, Matrix, Quaternion, Vector as V

# Map Godot SkeletonProfileHumanoid bone names -> Nord52 52-bone names
HUMANOID_TO_NORD = {
    "Hips": "Hips",
    "Spine": "Spine02",
    "Chest": "Spine01",
    "UpperChest": "Spine",
    "Neck": "neck",
    "Head": "Head",
    "LeftShoulder": "LeftShoulder",
    "LeftUpperArm": "LeftArm",
    "LeftLowerArm": "LeftForeArm",
    "LeftHand": "LeftHand",
    "RightShoulder": "RightShoulder",
    "RightUpperArm": "RightArm",
    "RightLowerArm": "RightForeArm",
    "RightHand": "RightHand",
    "LeftUpperLeg": "LeftUpLeg",
    "LeftLowerLeg": "LeftLeg",
    "LeftFoot": "LeftFoot",
    "LeftToes": "LeftToeBase",
    "RightUpperLeg": "RightUpLeg",
    "RightLowerLeg": "RightLeg",
    "RightFoot": "RightFoot",
    "RightToes": "RightToeBase",
}

# Hierarchical evaluation order (strictly parent before child!)
NORD_BODY_ORDER = [
    "Hips",
    "Spine02", "Spine01", "Spine", "neck", "Head",
    "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
    "RightShoulder", "RightArm", "RightForeArm", "RightHand",
    "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
    "RightUpLeg", "RightLeg", "RightFoot", "RightToeBase",
]

NORD_TO_HUMANOID = {v: k for k, v in HUMANOID_TO_NORD.items()}

# Aliases for direct Blender FBX/GLB drop-in imports (Mixamo / UE5 / Quaternius UAL)
FBX_BONE_ALIASES = {
    "hips": "Hips", "pelvis": "Hips",
    "spine": "Spine", "spine_01": "Spine",
    "spine1": "Chest", "spine_02": "Chest", "chest": "Chest",
    "spine2": "UpperChest", "spine_03": "UpperChest", "upperchest": "UpperChest",
    "neck": "Neck", "neck_01": "Neck",
    "head": "Head",
    "leftshoulder": "LeftShoulder", "clavicle_l": "LeftShoulder",
    "leftarm": "LeftUpperArm", "upperarm_l": "LeftUpperArm", "leftupperarm": "LeftUpperArm",
    "leftforearm": "LeftLowerArm", "lowerarm_l": "LeftLowerArm", "leftlowerarm": "LeftLowerArm",
    "lefthand": "LeftHand", "hand_l": "LeftHand",
    "rightshoulder": "RightShoulder", "clavicle_r": "RightShoulder",
    "rightarm": "RightUpperArm", "upperarm_r": "RightUpperArm", "rightupperarm": "RightUpperArm",
    "rightforearm": "RightLowerArm", "lowerarm_r": "RightLowerArm", "rightlowerarm": "RightLowerArm",
    "righthand": "RightHand", "hand_r": "RightHand",
    "leftupleg": "LeftUpperLeg", "thigh_l": "LeftUpperLeg", "leftupperleg": "LeftUpperLeg",
    "leftleg": "LeftLowerLeg", "calf_l": "LeftLowerLeg", "leftlowerleg": "LeftLowerLeg",
    "leftfoot": "LeftFoot", "foot_l": "LeftFoot",
    "lefttoebase": "LeftToes", "ball_l": "LeftToes", "lefttoes": "LeftToes",
    "rightupleg": "RightUpperLeg", "thigh_r": "RightUpperLeg", "rightupperleg": "RightUpperLeg",
    "rightleg": "RightLowerLeg", "calf_r": "RightLowerLeg", "rightlowerleg": "RightLowerLeg",
    "rightfoot": "RightFoot", "foot_r": "RightFoot",
    "righttoebase": "RightToes", "ball_r": "RightToes", "righttoes": "RightToes",
}


def _quat_from_xyzw(arr) -> Quaternion:
    return Quaternion((float(arr[3]), float(arr[0]), float(arr[1]), float(arr[2]))).normalized()


def _align_chain_bone(cur_g: Quaternion, cur_dir: V, target_dir: V,
                      cur_ref: Optional[V] = None, target_ref: Optional[V] = None) -> Quaternion:
    """Compute exact global orientation aligning cur_dir -> target_dir, plus optional twist alignment."""
    d0 = cur_dir.normalized()
    d1 = target_dir.normalized()
    swing = d0.rotation_difference(d1)
    q = (swing @ cur_g).normalized()
    if cur_ref is not None and target_ref is not None:
        r0 = (swing @ cur_ref)
        r0 = r0 - d1 * r0.dot(d1)
        r1 = target_ref - d1 * target_ref.dot(d1)
        if r0.length > 1e-4 and r1.length > 1e-4:
            r0.normalize()
            r1.normalize()
            twist = r0.rotation_difference(r1)
            q = (twist @ q).normalized()
    return q


def build_nord52_tpose(nodes: list, ids: Dict[str, int], rest: Dict[str, Quaternion], tr: Dict[str, V]) -> dict:
    """Compute Nord52's exact canonical T-pose global orientations & parent map matching
    Godot SkeletonProfileHumanoid / Mixamo T-pose (+X=Left, +Y=Up, +Z=Forward, palms down -Y, thumbs +Z)."""
    parent: Dict[str, Optional[str]] = {}
    for n in nodes:
        for ci in n.get("children", []):
            parent[nodes[ci]["name"]] = n["name"]

    # First evaluate native Nord52 rest global rotations & positions
    grot_rest: Dict[str, Quaternion] = {}
    gpos_rest: Dict[str, V] = {}

    def eval_rest(name: str):
        if name in grot_rest:
            return
        n = nodes[ids[name]]
        pn = parent.get(name)
        lq = rest[name] if name in rest else _quat_from_xyzw(n.get("rotation", [0, 0, 0, 1]))
        lt = tr[name] if name in tr else V(n.get("translation", [0, 0, 0]))
        if pn and pn in ids:
            eval_rest(pn)
            grot_rest[name] = (grot_rest[pn] @ lq).normalized()
            gpos_rest[name] = gpos_rest[pn] + grot_rest[pn] @ lt
        else:
            grot_rest[name] = lq
            gpos_rest[name] = lt

    for k in rest:
        eval_rest(k)

    # Start from native upright torso/spine/head rest poses
    tpose_g: Dict[str, Quaternion] = {k: grot_rest[k].copy() for k in NORD_BODY_ORDER}

    # Straighten Legs into exact vertical T-pose along -Y, feet flat forward +Z
    for side in ("Left", "Right"):
        up = side + "UpLeg"
        lo = side + "Leg"
        ft = side + "Foot"
        tb = side + "ToeBase"
        # Thigh: align bone vector -> (0, -1, 0), knee forward ref -> +Z
        d_up = (gpos_rest[lo] - gpos_rest[up]).normalized()
        tpose_g[up] = _align_chain_bone(grot_rest[up], d_up, V((0, -1, 0)))
        # Shin: align bone vector -> (0, -1, 0)
        d_lo = (gpos_rest[ft] - gpos_rest[lo]).normalized()
        tpose_g[lo] = _align_chain_bone(grot_rest[lo], d_lo, V((0, -1, 0)))
        # Foot: align foot->toe vector -> (0, 0, +1), ankle up -> +Y
        d_ft = (gpos_rest[tb] - gpos_rest[ft]).normalized()
        tpose_g[ft] = _align_chain_bone(grot_rest[ft], d_ft, V((0, 0, 1)))
        tpose_g[tb] = tpose_g[ft].copy()

    # Straighten Arms from Nord52's bent-elbow A-pose into exact horizontal T-pose along +/-X
    # with palm facing DOWN (-Y) and thumb/index knuckle axis pointing FORWARD (+Z)!
    for side, sx in (("Left", 1.0), ("Right", -1.0)):
        sh = side + "Shoulder"
        ar = side + "Arm"
        fa = side + "ForeArm"
        ha = side + "Hand"
        mid = ha + "Middle1"
        idx = ha + "Index1"
        pnk = ha + "Pinky1"

        arm_axis = V((sx, 0.0, 0.0))
        thumb_fwd = V((0.0, 0.0, 1.0))

        # Clavicle: level horizontally along +/-X
        d_sh = (gpos_rest[ar] - gpos_rest[sh]).normalized()
        tpose_g[sh] = _align_chain_bone(grot_rest[sh], d_sh, arm_axis)

        # Compute exact knuckle vector (Index1 - Pinky1) in rest global space -> must point +Z in T-pose!
        knuckle_rest = (gpos_rest[idx] - gpos_rest[pnk]).normalized()
        d_ha = (gpos_rest[mid] - gpos_rest[ha]).normalized()
        tpose_g[ha] = _align_chain_bone(grot_rest[ha], d_ha, arm_axis, knuckle_rest, thumb_fwd)

        # Forearm: align ForeArm->Hand to +/-X, and twist so its wrist-to-hand continuity matches T-pose hand!
        # Compute how much twist takes rest ForeArm -> rest Hand, then match ForeArm's transverse axis to +Z!
        d_fa = (gpos_rest[ha] - gpos_rest[fa]).normalized()
        # Use rest knuckle projected perpendicular to forearm as consistent forearm twist reference
        tpose_g[fa] = _align_chain_bone(grot_rest[fa], d_fa, arm_axis, knuckle_rest, thumb_fwd)

        # Upper arm: align Arm->ForeArm to +/-X, elbow bend axis (+Z in rest) -> horizontal back (-Z bend / +Z front)
        # In Nord52 rest pose, forearm bends forward (+Z) so the plane normal (arm x forearm) gives exact elbow hinge!
        d_ar = (gpos_rest[fa] - gpos_rest[ar]).normalized()
        # Forearm bends forward in rest pose: component of d_fa perpendicular to d_ar points toward elbow crease (+Z in T-pose!)
        crease_rest = d_fa - d_ar * d_fa.dot(d_ar)
        if crease_rest.length > 1e-4:
            tpose_g[ar] = _align_chain_bone(grot_rest[ar], d_ar, arm_axis, crease_rest.normalized(), thumb_fwd)
        else:
            tpose_g[ar] = _align_chain_bone(grot_rest[ar], d_ar, arm_axis)

    # Measure exact standing hip height in T-pose for floor locking
    hips_y = gpos_rest["Hips"].y
    foot_y = min(gpos_rest["LeftFoot"].y, gpos_rest["RightFoot"].y)
    # Distance from Hips to bottom of boot sole (~0.077m below LeftFoot joint)
    sole_offset = max(0.068, foot_y)

    return {
        "parent": parent,
        "grot_rest": grot_rest,
        "gpos_rest": gpos_rest,
        "tpose_g": tpose_g,
        "hips_y": hips_y,
        "sole_offset": sole_offset,
        "tr": tr,
    }


def _eval_nord_foot_min_y(local_pose: Dict[str, Quaternion], tr: Dict[str, V], sole_offset: float) -> Tuple[float, V, V]:
    """Compute exact lowest boot point relative to Hips=(0,0,0) so feet lock cleanly on the floor."""
    g_hips = local_pose["Hips"]
    lows = []
    feet_pos = {}
    for side in ("Left", "Right"):
        up, lo, ft, tb = side + "UpLeg", side + "Leg", side + "Foot", side + "ToeBase"
        p = g_hips @ tr[up]
        g = g_hips @ local_pose[up]
        p = p + g @ tr[lo]
        g = g @ local_pose[lo]
        p = p + g @ tr[ft]
        g = g @ local_pose[ft]
        feet_pos[side] = p.copy()
        tip = p + g @ tr[tb]
        lows.append(p.y - sole_offset)
        lows.append(tip.y - sole_offset * 0.48)
    return min(lows), feet_pos["Left"], feet_pos["Right"]


def load_mocap_json(path: Path) -> dict:
    if path.suffix == ".gz":
        with gzip.open(path, "rt", encoding="utf8") as f:
            return json.load(f)
    return json.loads(path.read_text(encoding="utf8"))


def import_blender_mocap_file(path: Path) -> Optional[dict]:
    """Direct Blender 5.2.5 importer for user drop-in Mixamo .fbx or Quaternius .glb in mocap_inbox/."""
    import bpy

    before = set(bpy.data.objects)
    if path.suffix.lower() == ".fbx":
        bpy.ops.import_scene.fbx(filepath=str(path), automatic_bone_orientation=False, use_anim=True)
    elif path.suffix.lower() in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=str(path))
    else:
        return None

    new_objs = [o for o in bpy.data.objects if o not in before]
    arm = next((o for o in new_objs if o.type == "ARMATURE"), None)
    if not arm or not arm.animation_data or not arm.animation_data.action:
        for o in new_objs:
            bpy.data.objects.remove(o, do_unlink=True)
        return None

    # Map bone names (strip mixamorig: prefix & normalize)
    bone_map: Dict[str, str] = {}
    for b in arm.data.bones:
        clean = b.name.split(":")[-1].replace(" ", "").replace("-", "").lower()
        if clean in FBX_BONE_ALIASES:
            bone_map[FBX_BONE_ALIASES[clean]] = b.name

    if "Hips" not in bone_map:
        for o in new_objs:
            bpy.data.objects.remove(o, do_unlink=True)
        return None

    # Convert Blender Z-up (+Y back / -Y forward) -> Godot/glTF Y-up (+Z forward, +X left)
    # Mixamo FBX in Blender faces -Y, +X is character Left, +Z is Up -> Rotate X by -90° then Y by 180°:
    # Let's determine forward dynamically from Foot -> Toes in rest pose!
    bpy.context.view_layer.update()
    wm = arm.matrix_world
    def b_to_g(vec: V) -> V:
        # Blender (+X right? wait: convert Z-up to Y-up: (x, z, -y))
        return V((vec.x, vec.z, -vec.y))

    # Measure rest toe forward direction to pick exact 0 or 180 deg Y alignment
    q_z2y = Euler((-math.pi * 0.5, 0.0, 0.0), "XYZ").to_quaternion()
    lfoot = arm.data.bones.get(bone_map.get("LeftFoot", ""))
    ltoe = arm.data.bones.get(bone_map.get("LeftToes", ""))
    yaw_fix = Quaternion()
    if lfoot and ltoe:
        d_ft = q_z2y @ (wm.to_3x3() @ (ltoe.head_local - lfoot.head_local))
        if d_ft.z < 0.0:
            yaw_fix = Euler((0.0, math.pi, 0.0), "XYZ").to_quaternion()
    conv_q = (yaw_fix @ q_z2y).normalized()

    # Rest global rotations in Godot Y-up +Z-forward space
    rest_g: Dict[str, Quaternion] = {}
    for hname, bname in bone_map.items():
        b = arm.data.bones[bname]
        mg = (wm @ b.matrix_local).to_quaternion().normalized()
        rest_g[hname] = (conv_q @ mg).normalized()

    act = arm.animation_data.action
    f0 = int(round(act.frame_range[0]))
    f1 = int(round(act.frame_range[1]))
    fps = bpy.context.scene.render.fps or 30.0
    frames = []
    for fr in range(f0, f1 + 1):
        bpy.context.scene.frame_set(fr)
        bpy.context.view_layer.update()
        deltas = {}
        for hname, bname in bone_map.items():
            pb = arm.pose.bones[bname]
            mg = (wm @ pb.matrix).to_quaternion().normalized()
            cur_g = (conv_q @ mg).normalized()
            dw = (cur_g @ rest_g[hname].inverted()).normalized()
            deltas[hname] = [dw.x, dw.y, dw.z, dw.w]
        pb_h = arm.pose.bones[bone_map["Hips"]]
        hp = conv_q @ (wm @ pb_h.matrix.translation)
        frames.append({
            "t": (fr - f0) / float(fps),
            "hips": [hp.x, hp.y, hp.z],
            "deltas": deltas,
        })

    # Clean up temporary imported armature & meshes
    for o in new_objs:
        bpy.data.objects.remove(o, do_unlink=True)

    return {
        "source": path.name,
        "clip": path.stem,
        "name": path.stem,
        "duration": max(0.05, (f1 - f0) / float(fps)),
        "fps": float(fps),
        "rest_hips_y": 0.93,
        "frames": frames,
    }


def _sample_mocap_frame(frames: List[dict], t_sec: float) -> dict:
    """Smooth quaternion slerp + linear hips sampling at arbitrary time t_sec."""
    if t_sec <= frames[0]["t"]:
        return frames[0]
    if t_sec >= frames[-1]["t"]:
        return frames[-1]
    # Binary search
    lo, hi = 0, len(frames) - 1
    while lo + 1 < hi:
        mid = (lo + hi) // 2
        if frames[mid]["t"] <= t_sec:
            lo = mid
        else:
            hi = mid
    f0, f1 = frames[lo], frames[hi]
    dt = max(1e-6, f1["t"] - f0["t"])
    w = (t_sec - f0["t"]) / dt
    hp0, hp1 = V(f0["hips"]), V(f1["hips"])
    hips = hp0.lerp(hp1, w)
    deltas = {}
    d0, d1 = f0["deltas"], f1["deltas"]
    for k in d0:
        q0 = _quat_from_xyzw(d0[k])
        q1 = _quat_from_xyzw(d1[k]) if k in d1 else q0
        q = q0.slerp(q1, w)
        deltas[k] = [q.x, q.y, q.z, q.w]
    return {"t": t_sec, "hips": [hips.x, hips.y, hips.z], "deltas": deltas}


def retarget_clip(
    mocap: dict,
    nord_ctx: dict,
    out_dur: Optional[float] = None,
    trim: Optional[Tuple[float, float]] = None,
    fps: int = 30,
    loop: bool = False,
    in_place: bool = True,
    xz_lunge_scale: float = 0.0,
    floor_lock: bool = True,
    yaw_offset_deg: float = 0.0,
    hips_y_bias: float = 0.0,
    airborne_y_scale: float = 1.0,
    bone_post_euler: Optional[Dict[str, Tuple[float, float, float]]] = None,
    world_post_euler: Optional[Dict[str, Tuple[float, float, float]]] = None,
    lunge_push: Optional[Tuple[float, float, float, float]] = None,
) -> Tuple[float, List[dict]]:
    """Retarget a real human mocap clip cleanly onto Nord52's 52-bone skeleton.

    Returns (duration_seconds, list_of_pose_dicts) ready for motion.py's add(name, seconds, poses).
    """
    frames = mocap["frames"]
    total_dur = float(mocap["duration"])
    t0 = 0.0 if trim is None else max(0.0, min(total_dur, trim[0]))
    t1 = total_dur if trim is None else max(t0 + 0.03, min(total_dur, trim[1]))
    span = t1 - t0
    dur = span if out_dur is None else float(out_dur)
    n_samples = max(6, int(round(dur * fps)) + 1)

    tpose_g: Dict[str, Quaternion] = nord_ctx["tpose_g"]
    parent: Dict[str, Optional[str]] = nord_ctx["parent"]
    tr: Dict[str, V] = nord_ctx["tr"]
    nord_hips_y: float = nord_ctx["hips_y"]
    sole_offset: float = nord_ctx["sole_offset"]
    src_ref_hips_y = float(mocap.get("rest_hips_y", 0.93))
    if src_ref_hips_y < 0.80:
        # Mixamo skeleton actual standing hips height is ~0.93m (SkeletonProfileHumanoid ref is 0.75m)
        src_ref_hips_y = 0.93
    height_scale = nord_hips_y / src_ref_hips_y

    yaw_q = Euler((0.0, math.radians(yaw_offset_deg), 0.0), "XYZ").to_quaternion()

    # Measure baseline Hips X/Z from first frame for clean in-place stabilization
    f_start = _sample_mocap_frame(frames, t0)
    h0 = V(f_start["hips"])

    raw_poses: List[dict] = []
    for i in range(n_samples):
        u = i / float(n_samples - 1)
        t_src = t0 + span * u
        fr = _sample_mocap_frame(frames, t_src)
        deltas = fr["deltas"]

        # 1. Compute target global rotation for every body bone from T-pose world-deltas!
        g_cur: Dict[str, Quaternion] = {}
        for nb in NORD_BODY_ORDER:
            hb = NORD_TO_HUMANOID[nb]
            if hb in deltas:
                dw = _quat_from_xyzw(deltas[hb])
                if abs(yaw_offset_deg) > 1e-4:
                    dw = (yaw_q @ dw).normalized()
                g_cur[nb] = (dw @ tpose_g[nb]).normalized()
            else:
                # Fallback to parent's delta if a clip omits UpperChest/Toes
                pn = parent.get(nb)
                if pn and pn in g_cur:
                    p_dw = (g_cur[pn] @ tpose_g[pn].inverted()).normalized()
                    g_cur[nb] = (p_dw @ tpose_g[nb]).normalized()
                else:
                    g_cur[nb] = tpose_g[nb].copy()

        # 2. Convert global rotations -> local Nord52 glTF quaternions
        pose: Dict[str, object] = {}
        for nb in NORD_BODY_ORDER:
            if world_post_euler and nb in world_post_euler:
                wx, wy, wz = world_post_euler[nb]
                g_cur[nb] = (Euler((wx, wy, wz), "XYZ").to_quaternion() @ g_cur[nb]).normalized()
            pn = parent.get(nb)
            if pn and pn in g_cur:
                lq = (g_cur[pn].inverted() @ g_cur[nb]).normalized()
            else:
                lq = g_cur[nb].normalized()
            if bone_post_euler and nb in bone_post_euler:
                ex, ey, ez = bone_post_euler[nb]
                lq = (lq @ Euler((ex, ey, ez), "XYZ").to_quaternion()).normalized()
                # Re-sync g_cur for children of this adjusted bone
                if pn and pn in g_cur:
                    g_cur[nb] = (g_cur[pn] @ lq).normalized()
                else:
                    g_cur[nb] = lq
            pose[nb] = lq

        # 3. Root Hips translation: floor-locked for grounded clips, scaled vertical delta for jumps
        hp = V(fr["hips"])
        d_hp = yaw_q @ (hp - h0)
        if in_place:
            hx = d_hp.x * height_scale * xz_lunge_scale
            hz = d_hp.z * height_scale * xz_lunge_scale
        else:
            hx = d_hp.x * height_scale
            hz = d_hp.z * height_scale

        min_y_rel, _, _ = _eval_nord_foot_min_y(pose, tr, sole_offset)
        if floor_lock:
            hy = -min_y_rel + hips_y_bias
        else:
            # Airborne / jumping: preserve real vertical jump arc above standing floor!
            hy = max(-min_y_rel, nord_hips_y + (hp.y - src_ref_hips_y) * height_scale * airborne_y_scale) + hips_y_bias

        if lunge_push is not None:
            # Optional smooth forward combat weight drive: (u_start, u_peak, push_z, drop_y)
            u0, upk, pz, dy = lunge_push
            if u > u0:
                if u <= upk:
                    w_l = (u - u0) / max(1e-5, upk - u0)
                    w_l = w_l * w_l * (3.0 - 2.0 * w_l)
                else:
                    w_l = 1.0 - (u - upk) / max(1e-5, 1.0 - upk)
                    w_l = max(0.0, w_l)
                    w_l = w_l * w_l * (3.0 - 2.0 * w_l)
                hz += pz * w_l
                hy -= dy * w_l

        pose["loc"] = V((hx, hy, hz))
        raw_poses.append(pose)

    # 4. Seamless cyclic crossfade for looping clips (eliminates any loop hitch!)
    if loop and len(raw_poses) >= 8:
        blend_n = max(3, min(6, len(raw_poses) // 6))
        p_first = raw_poses[0]
        p_last = raw_poses[-1]
        for k in range(blend_n):
            # Smoothly pull the tail frames toward p_first so frame[-1] == frame[0]
            alpha = (k + 1) / float(blend_n)
            alpha = alpha * alpha * (3.0 - 2.0 * alpha)
            idx = len(raw_poses) - blend_n + k
            cur = raw_poses[idx]
            blended = {}
            for bn in NORD_BODY_ORDER:
                blended[bn] = cur[bn].slerp(p_first[bn], alpha)
            blended["loc"] = cur["loc"].lerp(p_first["loc"], alpha)
            raw_poses[idx] = blended

    return dur, raw_poses


def load_slot_mocap(here: Path, slot_name: str, builtin_name: str) -> dict:
    """Check tools/nord52/mocap_inbox/<slot_name>.{fbx,glb,gltf} first; fall back to built-in mocap_clips/."""
    inbox = here / "mocap_inbox"
    if inbox.exists():
        for ext in (".fbx", ".glb", ".gltf"):
            cand = inbox / f"{slot_name}{ext}"
            if cand.exists():
                imported = import_blender_mocap_file(cand)
                if imported:
                    print(f"MOCAP_INBOX_OVERRIDE: {slot_name} <- {cand.name}")
                    return imported
    clip_dir = here / "mocap_clips"
    gz = clip_dir / f"{builtin_name}.json.gz"
    if gz.exists():
        return load_mocap_json(gz)
    raw = clip_dir / f"{builtin_name}.json"
    if raw.exists():
        return load_mocap_json(raw)
    raise FileNotFoundError(f"Missing mocap clip '{builtin_name}' for slot '{slot_name}' in {clip_dir}")
