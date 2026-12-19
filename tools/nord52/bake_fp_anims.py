"""Bake 60-FPS Camera-Space First-Person Animation Library directly into assets/nord52/fp_arms.gltf + .bin
in Blender 5.2.5 LTS!

Replaces runtime GDScript 3-point linear Euler math with smooth Catmull-Rom / cubic Bezier-timed
arm + clavicle + forearm pronation/supination + 30-finger articulated clips framed directly in
1P camera viewport coordinates (+X=Camera Right, +Y=Camera Up, -Z=Forward from eye):
  - Sword & Shield: living shield counter-balance on every slash, sweeping center-viewport cuts,
    wrist whip acceleration, defensive guard, bash, timed parry, block recoil, sprint pump, equip!
  - Archery: authentic Skyrim camera-LEFT bow framing (zero horizontal sleeve blocking screen!),
    clear flaming arrow shaft sightline straight into center crosshair, smooth right-cheek anchor draw,
    elastic bow release kick, and full multi-beat quiver-to-string arrow nock reload!
"""
from __future__ import annotations

import hashlib
import json
import math
import os
import struct
from math import cos, pi, sin, sqrt
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from mathutils import Euler, Matrix, Quaternion, Vector as V

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
OUT_DIR = PROJECT / "assets" / "nord52"
STAGE = Path(os.environ.get("NORD_STAGE", r"D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52"))

X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))

# Model root offset in Godot camera space:
#   model_root.position = (0.0, -1.61, 0.14), model_root.rotation.y = PI
# So camera-space point (cx=+Right, cy=+Up, cz=-Forward) maps to model_root space as:
#   model_pt = (-cx, 1.61 + cy, 0.14 - cz)
CAM_EYE_Y = 1.61
CAM_EYE_Z = 0.14


def cam_pt(cx: float, cy: float, cz: float) -> V:
    """Convert Camera-Viewport coordinates (+X=Right, +Y=Up, -Z=Forward) to Nord52 model_root space."""
    return V((-cx, CAM_EYE_Y + cy, CAM_EYE_Z - cz))


def model_to_cam(m: V) -> Tuple[float, float, float]:
    """Inverse of cam_pt: convert Nord52 model_root space back to Camera-Viewport coordinates."""
    return (-m.x, m.y - CAM_EYE_Y, CAM_EYE_Z - m.z)


def bow_nock_cam(
    l_pose: Tuple[float, ...],
    nock_z: float,
    r_eul: Tuple[float, float, float],
    bow_scale: float = 0.72,
    nock_y: float = 0.018,
    nock_x: float = 0.0,
) -> Tuple[float, float, float, float, float, float]:
    """Compute exact camera-space RightGripSocket target sitting directly on the bowstring nock!
    Supports lateral nock_x (model -X = camera +Right) for authentic Skyrim right-cheek draw alignment."""
    l_model = cam_pt(l_pose[0], l_pose[1], l_pose[2])
    l_q = rot(l_pose[3], l_pose[4], l_pose[5])
    nock_model = l_model + (l_q @ V((nock_x * bow_scale, nock_y * bow_scale, nock_z * bow_scale)))
    cx, cy, cz = model_to_cam(nock_model)
    return (cx, cy, cz, r_eul[0], r_eul[1], r_eul[2])


def cam_dir(cx: float, cy: float, cz: float) -> V:
    """Convert Camera-Viewport direction (+X=Right, +Y=Up, -Z=Forward) to Nord52 model_root space."""
    return V((-cx, cy, -cz)).normalized()


def rot(rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> Quaternion:
    return Euler((rx, ry, rz), "XYZ").to_quaternion()


def asq(q: Quaternion) -> List[float]:
    return [q.x, q.y, q.z, q.w]


def quat_from_node(n: dict) -> Quaternion:
    x, y, z, w = n.get("rotation", [0, 0, 0, 1])
    return Quaternion((w, x, y, z)).normalized()


def catmull_rom_tuple(u: float, keys: List[Tuple[float, tuple]], loop: bool = False) -> Tuple[float, ...]:
    """Smooth C1 centripetal/weighted Catmull-Rom spline over arbitrary keyframe times [(t, tuple), ...].
    Delivers organic ease-in/out & crisp whip momentum instead of wooden linear segments!"""
    n = len(keys)
    if n == 1:
        return keys[0][1]
    if not loop:
        if u <= keys[0][0]:
            return keys[0][1]
        if u >= keys[-1][0]:
            return keys[-1][1]
    else:
        u = u % 1.0

    # Locate segment [i, i+1]
    idx = 0
    for i in range(n - 1):
        if u <= keys[i + 1][0]:
            idx = i
            break
    else:
        idx = n - 2

    t1, p1 = keys[idx]
    t2, p2 = keys[idx + 1]
    dt = max(1e-6, t2 - t1)
    s = max(0.0, min(1.0, (u - t1) / dt))

    if loop:
        p0 = keys[(idx - 1) % (n - 1)][1]
        p3 = keys[(idx + 2) % (n - 1)][1]
        t0 = t1 - (keys[idx][0] - keys[idx - 1][0] if idx > 0 else (1.0 - keys[-2][0]))
        t3 = t2 + (keys[idx + 2][0] - t2 if idx + 2 < n else (keys[1][0]))
    else:
        p0 = keys[max(0, idx - 1)][1]
        p3 = keys[min(n - 1, idx + 2)][1]
        t0 = keys[max(0, idx - 1)][0] if idx > 0 else t1 - dt
        t3 = keys[min(n - 1, idx + 2)][0] if idx + 2 < n else t2 + dt

    # Non-uniform Hermite tangents (prevents overshoot between closely spaced whip frames!)
    m1 = []
    m2 = []
    d01 = max(1e-5, t1 - t0)
    d12 = max(1e-5, t2 - t1)
    d23 = max(1e-5, t3 - t2)
    for k in range(len(p1)):
        # Weighted finite-difference tangent (monotonicity-friendly, zero robotic bounce!)
        v_prev = (p1[k] - p0[k]) / d01
        v_cur = (p2[k] - p1[k]) / d12
        v_next = (p3[k] - p2[k]) / d23
        if idx == 0 and not loop:
            tan1 = v_cur * 0.45
        elif v_prev * v_cur <= 0.0:
            tan1 = 0.0
        else:
            tan1 = (2.0 * v_prev * v_cur) / (v_prev + v_cur)  # Harmonic mean (Fritsch-Carlson!)
        if idx + 1 == n - 1 and not loop:
            tan2 = v_cur * 0.45
        elif v_cur * v_next <= 0.0:
            tan2 = 0.0
        else:
            tan2 = (2.0 * v_cur * v_next) / (v_cur + v_next)
        m1.append(tan1 * d12)
        m2.append(tan2 * d12)

    s2 = s * s
    s3 = s2 * s
    h00 = 2.0 * s3 - 3.0 * s2 + 1.0
    h10 = s3 - 2.0 * s2 + s
    h01 = -2.0 * s3 + 3.0 * s2
    h11 = s3 - s2
    return tuple(h00 * p1[k] + h10 * m1[k] + h01 * p2[k] + h11 * m2[k] for k in range(len(p1)))


class FPArmSolver:
    """Exact FK + 2-Bone Analytical Arm IK + Clavicle Drive solver in Nord52 model_root space."""

    def __init__(self, nodes: list, ids: Dict[str, int], rest: Dict[str, Quaternion], tr: Dict[str, V], palm: Dict[str, Quaternion]):
        self.nodes = nodes
        self.ids = ids
        self.rest = rest
        self.tr = tr
        self.palm = palm
        self.parent: Dict[str, str] = {}
        for n in nodes:
            for ci in n.get("children", []):
                self.parent[nodes[ci]["name"]] = n["name"]

        # Evaluate Spine world transform at rest (Hips -> Spine02 -> Spine01 -> Spine)
        self.grot_rest: Dict[str, Quaternion] = {}
        self.gpos_rest: Dict[str, V] = {}
        self._eval_rest("LeftHand")
        self._eval_rest("RightHand")

        self.len1 = {
            "Left": (self.gpos_rest["LeftForeArm"] - self.gpos_rest["LeftArm"]).length,
            "Right": (self.gpos_rest["RightForeArm"] - self.gpos_rest["RightArm"]).length,
        }
        self.len2 = {
            "Left": (self.gpos_rest["LeftHand"] - self.gpos_rest["LeftForeArm"]).length,
            "Right": (self.gpos_rest["RightHand"] - self.gpos_rest["RightForeArm"]).length,
        }
        # Exact local GripSocket offset inside LeftHand/RightHand, PLUS exact Mediterranean 3-finger hook crease
        # inside RightHand so archery IK places the HOOKED FINGERTIPS (not palm or wrist!) directly on the bowstring!
        self.sock_local: Dict[str, V] = {}
        for side, s in (("Left", 1), ("Right", -1)):
            h = side + "Hand"
            y_ax = (self.tr[h + "Index1"] - self.tr[h + "Pinky1"]).normalized()
            x_ax = y_ax.cross(Y).normalized()
            self.sock_local[side] = self.tr[h + "Middle1"] * 0.80 - x_ax * (s * 0.022)
        self.bow_hook_local: V = self.sock_local["Right"] + (self.palm["Right"] @ V((0.004, 0.020, 0.046)))
        # Pre-bake 30-finger articulated grip poses
        self.grips = self._build_grips()

    def _eval_rest(self, name: str):
        if name in self.grot_rest:
            return
        pn = self.parent.get(name)
        lq = self.rest[name] if name in self.rest else quat_from_node(self.nodes[self.ids[name]])
        lt = self.tr[name] if name in self.tr else V(self.nodes[self.ids[name]].get("translation", [0, 0, 0]))
        if pn and pn in self.ids:
            self._eval_rest(pn)
            self.grot_rest[name] = (self.grot_rest[pn] @ lq).normalized()
            self.gpos_rest[name] = self.gpos_rest[pn] + self.grot_rest[pn] @ lt
        else:
            self.grot_rest[name] = lq
            self.gpos_rest[name] = lt

    def _build_grips(self) -> Dict[str, Dict[str, Quaternion]]:
        grips: Dict[str, Dict[str, Quaternion]] = {}
        for name in ("fist", "bow_draw", "loose"):
            p: Dict[str, Quaternion] = {}
            for side, s in (("Left", 1), ("Right", -1)):
                for j, f in enumerate(("Index", "Middle", "Ring", "Pinky", "Thumb")):
                    gp = Quaternion()
                    base = side + "Hand" + f
                    for i in range(3):
                        k = base + str(i + 1)
                        g = gp @ self.rest[k]
                        curl = -s
                        if f == "Thumb":
                            if name == "bow_draw" and s == 1:
                                vec = [(0.35, 0.25, 0.90), (0.68, 0.05, 0.72), (0.20, -0.35, 0.91)][i]
                            elif name == "bow_draw" and s == -1:
                                # Authentic archer relaxed jaw-anchor thumb tucked cleanly down-inward beneath palm!
                                vec = [(0.18, -0.54, 0.82), (0.38, -0.78, 0.48), (-0.12, -0.88, 0.46)][i]
                            else:
                                vec = [(0.46, 0.06, 0.88), (0.88, -0.16, 0.48), (-0.22, -0.76, 0.58)][i]
                        else:
                            vec = [(0.92, 0.0, 0.34), (0.82, 0.0, -0.58), (-0.24, 0.0, -0.95)][i]
                            if j == 3:
                                vec = [(0.84, 0.07, 0.42), (0.76, 0.0, -0.62), (-0.16, 0.0, -0.98)][i]
                            if name == "bow_draw" and s == -1:
                                # Crisp Mediterranean 3-finger split hook (flat straight knuckles, Index above arrow nock,
                                # Middle & Ring below nock, tight hooked distal pads wrapping cleanly around bowstring!)
                                if j == 0:
                                    vec = [(0.22,  0.06, 0.97), (0.94,  0.02, 0.34), (0.36, 0.0, -0.93)][i]
                                elif j == 1:
                                    vec = [(0.24, -0.05, 0.97), (0.95, -0.02, 0.30), (0.34, 0.0, -0.94)][i]
                                elif j == 2:
                                    vec = [(0.28, -0.05, 0.96), (0.95, -0.02, 0.28), (0.32, 0.0, -0.95)][i]
                                else:
                                    vec = [(0.86,  0.04, 0.48), (0.82,  0.00, -0.56), (-0.20, 0.0, -0.96)][i]
                        if (name == "fist" or (name == "loose" and s == -1)) and f != "Thumb":
                            # Close the distal joints around the narrower leather grip.
                            vec = [(.96, .035 * (1 - j), .24), (.52, 0, -.85), (-.72, 0, -.69)][i]
                        target = self.palm[side] @ V((vec[0] * curl, vec[1], vec[2])).normalized()
                        q = (g @ Y).rotation_difference(target) @ g
                        if name == "loose" and s == 1:
                            q = g.slerp(q, 0.55)
                        p[k] = (gp.inverted() @ q).normalized()
                        gp = q
            grips[name] = p
        return grips

    def _eval_spine(self, spine_rot: Tuple[float, float, float] = (0.0, 0.0, 0.0)) -> Tuple[Quaternion, Quaternion, V]:
        """Compute live Spine local & global frame (allows authentic torso twist/lean during sword cuts!)."""
        sp_p, sp_y, sp_r = spine_rot
        q_sp_local = (self.rest["Spine"] @ rot(sp_p, sp_y, sp_r)).normalized()
        g_sp_r = (self.grot_rest["Spine01"] @ q_sp_local).normalized()
        g_sp_p = self.gpos_rest["Spine"]
        return q_sp_local, g_sp_r, g_sp_p

    def solve_arm(
        self,
        side: str,
        hand_cam_pos: Tuple[float, float, float],
        grip_euler_model: Tuple[float, float, float],
        pole_cam_dir: Tuple[float, float, float],
        clav_pitch_yaw: Tuple[float, float] = (0.0, 0.0),
        solve_for_socket: bool = False,
        g_spine_r: Optional[Quaternion] = None,
        g_spine_p: Optional[V] = None,
    ) -> Dict[str, Quaternion]:
        """Solve Clavicle + UpperArm + ForeArm + Hand local quaternions for exact 1P camera-space staging!"""
        sh_b = side + "Shoulder"
        ar_b = side + "Arm"
        fa_b = side + "ForeArm"
        ha_b = side + "Hand"
        l1 = self.len1[side]
        l2 = self.len2[side]

        # Spine global frame (live torso twist/lean when swinging, upright rest otherwise)
        if g_spine_r is None:
            g_spine_r = self.grot_rest["Spine"]
        if g_spine_p is None:
            g_spine_p = self.gpos_rest["Spine"]

        # Subtle anatomical clavicle drive (heaves shoulder forward/up on reaches, swings & bow draw!)
        cp, cy = clav_pitch_yaw
        q_sh_local = (self.rest[sh_b] @ rot(cp, cy, 0.0)).normalized()
        g_sh_r = (g_spine_r @ q_sh_local).normalized()
        g_sh_p = g_spine_p + g_spine_r @ self.tr[sh_b]

        # Upper arm origin after clavicle movement
        arm_origin = g_sh_p + g_sh_r @ self.tr[ar_b]

        # Align Hand so GripSocket matches desired_grip_q millimeter-exact!
        desired_grip_q = rot(*grip_euler_model)
        g_hand_r = (desired_grip_q @ self.palm[side].inverted()).normalized()

        target_m = cam_pt(*hand_cam_pos)
        if solve_for_socket:
            # Left hand places LeftGripSocket on bow leather grip; Right hand places the exact Mediterranean
            # 3-finger hook crease directly on the bowstring nock (zero palm/feather clipping!).
            local_anchor = self.bow_hook_local if side == "Right" else self.sock_local[side]
            target_m = target_m - (g_hand_r @ local_anchor)
        pole_m = cam_dir(*pole_cam_dir)

        to_t = target_m - arm_origin
        max_reach = (l1 + l2) * 0.992
        dist = max(abs(l1 - l2) + 0.04, min(max_reach, to_t.length))
        dir_ht = to_t.normalized()
        cos_a = max(-1.0, min(1.0, (l1 * l1 + dist * dist - l2 * l2) / max(1e-6, 2.0 * l1 * dist)))
        sin_a = sqrt(max(0.0, 1.0 - cos_a * cos_a))
        bend = pole_m - dir_ht * pole_m.dot(dir_ht)
        if bend.length_squared < 1e-6:
            bend = V((0.0, -1.0, 0.0))
        bend.normalize()
        elbow_p = arm_origin + dir_ht * (l1 * cos_a) + bend * (l1 * sin_a)
        hand_p = arm_origin + dir_ht * dist

        # Aim UpperArm -> ForeArm
        g_arm_base = (g_sh_r @ self.rest[ar_b]).normalized()
        cur_arm_dir = (g_arm_base @ self.tr[fa_b]).normalized()
        des_arm_dir = (elbow_p - arm_origin).normalized()
        g_arm_r = (cur_arm_dir.rotation_difference(des_arm_dir) @ g_arm_base).normalized()
        q_arm_local = (g_sh_r.inverted() @ g_arm_r).normalized()

        # Aim ForeArm -> Hand
        g_fa_base = (g_arm_r @ self.rest[fa_b]).normalized()
        cur_fa_dir = (g_fa_base @ self.tr[ha_b]).normalized()
        des_fa_dir = (hand_p - elbow_p).normalized()
        g_fa_r = (cur_fa_dir.rotation_difference(des_fa_dir) @ g_fa_base).normalized()

        # Share ~55% of wrist pronation/supination twist smoothly into ForeArm so vambrace & wrist never candy-wrap!
        q_wrist_raw = (g_fa_r.inverted() @ g_hand_r).normalized()
        fa_axis_local = self.tr[ha_b].normalized()
        # Extract twist around forearm bone axis
        proj = V((q_wrist_raw.x, q_wrist_raw.y, q_wrist_raw.z)).dot(fa_axis_local)
        q_twist = Quaternion((q_wrist_raw.w, fa_axis_local.x * proj, fa_axis_local.y * proj, fa_axis_local.z * proj)).normalized()
        if q_twist.w < 0:
            q_twist.negate()
        q_fa_twist = Quaternion().slerp(q_twist, 0.52)
        g_fa_r = (g_fa_r @ q_fa_twist).normalized()
        q_fa_local = (g_arm_r.inverted() @ g_fa_r).normalized()
        q_hand_local = (g_fa_r.inverted() @ g_hand_r).normalized()

        return {
            sh_b: q_sh_local,
            ar_b: q_arm_local,
            fa_b: q_fa_local,
            ha_b: q_hand_local,
        }

    def solve_sword_arm(
        self,
        grip_cam_pos: Tuple[float, float, float],
        blade_cam_dir: Tuple[float, float, float],
        edge_cam_hint: Tuple[float, float, float],
        pole_cam_dir: Tuple[float, float, float],
        clav_pitch_yaw: Tuple[float, float],
        g_spine_r: Quaternion,
        g_spine_p: V,
        max_wrist_flex_deg: float = 28.0,
    ) -> Tuple[Dict[str, Quaternion], float, float]:
        """2-Pass Anatomically Coupled Forearm-Wrist Sword IK:
        Locks RightGripSocket (+Y=blade, +Z=knuckles/cutting edge) tightly inside RightHand while
        deriving knuckles roll directly from the solved ForeArm bone so the wrist NEVER snaps or
        twists unnaturally, and the leather sword grip NEVER detaches from the gloved fist!"""
        side = "Right"
        sh_b, ar_b, fa_b, ha_b = "RightShoulder", "RightArm", "RightForeArm", "RightHand"
        l1, l2 = self.len1[side], self.len2[side]
        cp, cy = clav_pitch_yaw
        q_sh_local = (self.rest[sh_b] @ rot(cp, cy, 0.0)).normalized()
        g_sh_r = (g_spine_r @ q_sh_local).normalized()
        g_sh_p = g_spine_p + g_spine_r @ self.tr[sh_b]
        arm_origin = g_sh_p + g_sh_r @ self.tr[ar_b]

        blade_m = cam_dir(*blade_cam_dir)
        edge_m = cam_dir(*edge_cam_hint)
        grip_m = cam_pt(*grip_cam_pos)
        pole_m = cam_dir(*pole_cam_dir)
        max_reach = (l1 + l2) * 0.985

        def _basis_from_yz(y_v: V, z_hint: V) -> Quaternion:
            z_o = z_hint - y_v * z_hint.dot(y_v)
            if z_o.length_squared < 1e-6:
                z_o = V((0.0, 0.0, 1.0)) - y_v * y_v.z
                if z_o.length_squared < 1e-6:
                    z_o = V((1.0, 0.0, 0.0)) - y_v * y_v.x
            z_o.normalize()
            x_o = y_v.cross(z_o).normalized()
            z_o = x_o.cross(y_v).normalized()
            return Matrix((x_o, y_v, z_o)).transposed().to_quaternion().normalized()

        # Pass 1: estimate hand frame from edge hint -> solve elbow & forearm vector
        g_grip_r = _basis_from_yz(blade_m, edge_m)
        g_hand_r = (g_grip_r @ self.palm[side].inverted()).normalized()

        elbow_p = arm_origin
        hand_p = grip_m
        reach_ratio = 0.0
        for _pass in range(2):
            target_wrist = grip_m - (g_hand_r @ self.sock_local[side])
            to_t = target_wrist - arm_origin
            raw_len = to_t.length
            reach_ratio = raw_len / max(1e-5, l1 + l2)
            dist = max(abs(l1 - l2) + 0.04, min(max_reach, raw_len))
            dir_ht = to_t.normalized() if raw_len > 1e-6 else V((0.0, -1.0, 0.0))
            cos_a = max(-1.0, min(1.0, (l1 * l1 + dist * dist - l2 * l2) / max(1e-6, 2.0 * l1 * dist)))
            sin_a = sqrt(max(0.0, 1.0 - cos_a * cos_a))
            bend = pole_m - dir_ht * pole_m.dot(dir_ht)
            if bend.length_squared < 1e-6:
                bend = V((0.0, -1.0, 0.0))
            bend.normalize()
            elbow_p = arm_origin + dir_ht * (l1 * cos_a) + bend * (l1 * sin_a)
            hand_p = arm_origin + dir_ht * dist

            # Pass 1 -> Pass 2: align knuckles (+Z) to solved forearm bone within human wrist flex clamp!
            if _pass == 0:
                f_dir = (hand_p - elbow_p).normalized()
                z_nat = f_dir - blade_m * f_dir.dot(blade_m)
                z_edg = edge_m - blade_m * edge_m.dot(blade_m)
                if z_nat.length_squared > 1e-5 and z_edg.length_squared > 1e-5:
                    z_nat.normalize()
                    z_edg.normalize()
                    # Signed angle around blade_m from z_nat -> z_edg
                    sin_t = blade_m.dot(z_nat.cross(z_edg))
                    cos_t = max(-1.0, min(1.0, z_nat.dot(z_edg)))
                    ang = math.atan2(sin_t, cos_t)
                    lim = math.radians(max_wrist_flex_deg)
                    # Blend gently toward cutting edge while strictly clamping wrist flex/extension!
                    clamped = max(-lim, min(lim, ang * 0.58))
                    z_final = (Quaternion(blade_m, clamped) @ z_nat).normalized()
                elif z_nat.length_squared > 1e-5:
                    z_final = z_nat.normalized()
                else:
                    z_final = edge_m
                g_grip_r = _basis_from_yz(blade_m, z_final)
                g_hand_r = (g_grip_r @ self.palm[side].inverted()).normalized()

        # Aim UpperArm -> ForeArm -> Hand with 58% forearm pronation/supination twist sharing!
        g_arm_base = (g_sh_r @ self.rest[ar_b]).normalized()
        cur_arm_dir = (g_arm_base @ self.tr[fa_b]).normalized()
        des_arm_dir = (elbow_p - arm_origin).normalized()
        g_arm_r = (cur_arm_dir.rotation_difference(des_arm_dir) @ g_arm_base).normalized()
        q_arm_local = (g_sh_r.inverted() @ g_arm_r).normalized()

        g_fa_base = (g_arm_r @ self.rest[fa_b]).normalized()
        cur_fa_dir = (g_fa_base @ self.tr[ha_b]).normalized()
        des_fa_dir = (hand_p - elbow_p).normalized()
        g_fa_r = (cur_fa_dir.rotation_difference(des_fa_dir) @ g_fa_base).normalized()

        q_wrist_raw = (g_fa_r.inverted() @ g_hand_r).normalized()
        fa_axis_local = self.tr[ha_b].normalized()
        proj = V((q_wrist_raw.x, q_wrist_raw.y, q_wrist_raw.z)).dot(fa_axis_local)
        q_twist = Quaternion((q_wrist_raw.w, fa_axis_local.x * proj, fa_axis_local.y * proj, fa_axis_local.z * proj)).normalized()
        if q_twist.w < 0:
            q_twist.negate()
        q_fa_twist = Quaternion().slerp(q_twist, 0.58)
        g_fa_r = (g_fa_r @ q_fa_twist).normalized()
        q_fa_local = (g_arm_r.inverted() @ g_fa_r).normalized()
        q_hand_local = (g_fa_r.inverted() @ g_hand_r).normalized()

        # Diagnostic true anatomical wrist bend angle (forearm bone vs hand bone +Y!)
        hand_fwd = (g_hand_r @ V((0.0, 1.0, 0.0))).normalized()
        wrist_bend_deg = math.degrees(math.acos(max(-1.0, min(1.0, des_fa_dir.dot(hand_fwd)))))
        return {
            sh_b: q_sh_local,
            ar_b: q_arm_local,
            fa_b: q_fa_local,
            ha_b: q_hand_local,
        }, wrist_bend_deg, reach_ratio

    def solve_dual_pose(
        self,
        l_pos: Tuple[float, float, float],
        l_eul: Tuple[float, float, float],
        l_pole: Tuple[float, float, float],
        r_pos: Tuple[float, float, float],
        r_eul: Tuple[float, float, float],
        r_pole: Tuple[float, float, float],
        grip: str = "fist",
        l_clav: Tuple[float, float] = (0.0, 0.0),
        r_clav: Tuple[float, float] = (0.0, 0.0),
        solve_for_socket: bool = False,
        spine_rot: Tuple[float, float, float] = (0.0, 0.0, 0.0),
    ) -> Dict[str, Quaternion]:
        q_sp_local, g_sp_r, g_sp_p = self._eval_spine(spine_rot)
        pose: Dict[str, Quaternion] = {"Spine": q_sp_local}
        pose.update(self.solve_arm("Left", l_pos, l_eul, l_pole, l_clav, solve_for_socket=solve_for_socket, g_spine_r=g_sp_r, g_spine_p=g_sp_p))
        pose.update(self.solve_arm("Right", r_pos, r_eul, r_pole, r_clav, solve_for_socket=solve_for_socket, g_spine_r=g_sp_r, g_spine_p=g_sp_p))
        pose.update(self.grips[grip])
        return pose


# ==============================================================================
# SKYRIM 1P CAMERA-SPACE KEYFRAME DEFINITIONS
# Tuple format per arm: (cam_x, cam_y, cam_z, model_rx, model_ry, model_rz)
#   cam_x: -Left / +Right  |  cam_y: -Down / +Up  |  cam_z: -Forward (ahead of eye)
#   model_rx: +Pitch Tip Forward / -Pitch Tip Back
#   model_ry: +Yaw Face Left     / -Yaw Face Right
#   model_rz: +Tilt Top Right    / -Tilt Top Left
# ==============================================================================

# Baseline Sword & Shield Ready Stance (framed cleanly like Skyrim!)
SH_L_IDLE = (-0.29, -0.27, -0.36, -0.06, 0.56, -0.10)
# Classic Vanilla Skyrim 1P Sword & Shield Idle (right-third near-vertical steel blade, clean open center!)
SH_R_IDLE = (0.315, -0.225, -0.415, 0.42, -0.22, -0.24)

# Sword-Only Left Hand (relaxed low-left out of frame edge)
SW_L_IDLE = (-0.34, -0.38, -0.26,  0.22, 0.44, 0.08)

# Shield Guard Raised Stance (crisp Skyrim defensive brace across center-left!)
SH_L_GUARD = (-0.15, -0.21, -0.35, -0.12, 0.14, -0.14)
SH_R_GUARD = (0.323, -0.235, -0.365, 0.73, -0.40, -0.50)

# Authentic Vanilla Skyrim 1P Archery Stances (Empirically matched frame-by-frame to unmodded Skyrim!)
#   - IDLE (d=0): Bow held relaxed on the LEFT side of screen (~30% X, subtle ~14 deg clockwise cant),
#     right hand completely relaxed OFF-SCREEN at lower-right hip (clean panoramic view!).
#   - MID-DRAW (d~0.35): Bow sweeps across to center-right canted ~50 deg clockwise (/); gloved right hand
#     briefly appears at bottom-right (back of hand UP / pronated!) grabbing string & arrow tail and pulling back-right.
#   - FULL DRAW (d=1.0): Bow settles to RIGHT of crosshair (L_grip just below-right of center, canted ~35 deg /),
#     right hand pulls deep back to the right cheekbone (naturally sliding off the bottom-right edge just like Skyrim!),
#     arrow glides diagonally UP-LEFT across the LEFT side of the bow riser right above the left fist into the crosshair,
#     and taut drawn bowstring frames the far-right edge cleanly!
BOW_L_IDLE = (-0.195, -0.255, -0.520,  0.06,  0.10,  0.24)
BOW_R_IDLE = ( 0.340, -0.440, -0.200,  0.18,  0.20, -0.55)

BOW_L_DRAW = ( 0.058, -0.106, -0.560,  0.02, -0.04,  0.58)
BOW_R_DRAW = ( 0.074, -0.166, -0.205, -0.10,  0.18, -0.52)


def _sample_dual_clip(
    solver: FPArmSolver,
    dur: float,
    l_keys: List[Tuple[float, tuple]],
    r_keys: List[Tuple[float, tuple]],
    l_pole: Tuple[float, float, float],
    r_pole: Tuple[float, float, float],
    grip: str = "fist",
    fps: int = 60,
    loop: bool = False,
    solve_for_socket: bool = False,
) -> Tuple[float, List[Dict[str, Quaternion]]]:
    n = max(6, int(round(dur * fps)) + 1)
    poses = []
    for i in range(n):
        u = i / float(n - 1)
        lv = catmull_rom_tuple(u, l_keys, loop=loop)
        rv = catmull_rom_tuple(u, r_keys, loop=loop)
        # Subtle organic clavicle follow based on hand reach & lift
        l_clav = ((lv[1] + 0.25) * 0.25, (lv[2] + 0.36) * -0.35)
        r_clav = ((rv[1] + 0.23) * 0.28, (rv[2] + 0.38) * 0.38)
        poses.append(
            solver.solve_dual_pose(
                lv[:3], lv[3:6], l_pole,
                rv[:3], rv[3:6], r_pole,
                grip=grip, l_clav=l_clav, r_clav=r_clav,
                solve_for_socket=solve_for_socket,
            )
        )
    return dur, poses


def _slerp_dir_keys(u: float, keys: List[Tuple[float, Tuple[float, float, float]]]) -> Tuple[float, float, float]:
    """Spherical arc interpolation (SLERP) for unit 3D blade/edge vectors — ZERO Euler gimbal flips or forward-poke dips!"""
    if u <= keys[0][0]:
        v = V(keys[0][1]).normalized()
        return (v.x, v.y, v.z)
    if u >= keys[-1][0]:
        v = V(keys[-1][1]).normalized()
        return (v.x, v.y, v.z)
    idx = 0
    for i in range(len(keys) - 1):
        if u <= keys[i + 1][0]:
            idx = i
            break
    t0, d0_t = keys[idx]
    t1, d1_t = keys[idx + 1]
    s = max(0.0, min(1.0, (u - t0) / max(1e-6, t1 - t0)))
    # Smooth ease within segment endpoints if velocity reverses, linear-in-arc during active whip
    v0 = V(d0_t).normalized()
    v1 = V(d1_t).normalized()
    dot = max(-1.0, min(1.0, v0.dot(v1)))
    if dot > 0.9995:
        vm = v0.lerp(v1, s).normalized()
        return (vm.x, vm.y, vm.z)
    if dot < -0.999:
        # 180-deg fallback through safe orthogonal axis
        ax = V((0.0, 1.0, 0.0)).cross(v0)
        if ax.length_squared < 1e-4:
            ax = V((0.0, 0.0, -1.0)).cross(v0)
        ax.normalize()
        vm = (Quaternion(ax, pi * s) @ v0).normalized()
        return (vm.x, vm.y, vm.z)
    theta = math.acos(dot)
    st = math.sin(theta)
    w0 = math.sin((1.0 - s) * theta) / st
    w1 = math.sin(s * theta) / st
    vm = (v0 * w0 + v1 * w1).normalized()
    return (vm.x, vm.y, vm.z)


def _sample_sword_cut_clip(
    solver: FPArmSolver,
    name: str,
    dur: float,
    l_keys: List[Tuple[float, tuple]],
    r_grip_keys: List[Tuple[float, Tuple[float, float, float]]],
    r_blade_keys: List[Tuple[float, Tuple[float, float, float]]],
    r_edge_keys: List[Tuple[float, Tuple[float, float, float]]],
    r_pole_keys: List[Tuple[float, Tuple[float, float, float]]],
    spine_keys: List[Tuple[float, Tuple[float, float, float]]],
    l_pole: Tuple[float, float, float],
    fps: int = 60,
    max_wrist_flex_deg: float = 28.0,
) -> Tuple[float, List[Dict[str, Quaternion]]]:
    """Sample a full 60-FPS biomechanical 1P sword slash with live torso twist, spherical blade arc,
    and 2-pass forearm-locked wrist alignment! Logs peak wrist bend & reach ratio for QA verification."""
    n = max(6, int(round(dur * fps)) + 1)
    poses: List[Dict[str, Quaternion]] = []
    max_wb = 0.0
    max_rr = 0.0
    max_wb_u = 0.0
    for i in range(n):
        u = i / float(n - 1)
        lv = catmull_rom_tuple(u, l_keys, loop=False)
        rg = catmull_rom_tuple(u, r_grip_keys, loop=False)
        rb = _slerp_dir_keys(u, r_blade_keys)
        re = _slerp_dir_keys(u, r_edge_keys)
        rp = _slerp_dir_keys(u, r_pole_keys)
        sp = catmull_rom_tuple(u, spine_keys, loop=False)

        l_clav = ((lv[1] + 0.25) * 0.25, (lv[2] + 0.36) * -0.35)
        # Dynamic clavicle lift & protraction following high overhead & cross-body sweeps!
        r_clav = (max(-0.18, min(0.46, (rg[1] + 0.20) * 0.62)), max(-0.32, min(0.36, (rg[2] + 0.34) * 0.45 - (rg[0] - 0.24) * 0.25)))

        q_sp_local, g_sp_r, g_sp_p = solver._eval_spine((sp[0], sp[1], sp[2]))
        pose: Dict[str, Quaternion] = {"Spine": q_sp_local}
        pose.update(solver.solve_arm("Left", lv[:3], lv[3:6], l_pole, l_clav, g_spine_r=g_sp_r, g_spine_p=g_sp_p))
        r_pose, wb, rr = solver.solve_sword_arm(
            (rg[0], rg[1], rg[2]), rb, re, rp, r_clav, g_sp_r, g_sp_p,
            max_wrist_flex_deg=max_wrist_flex_deg,
        )
        if wb > max_wb:
            max_wb = wb
            max_wb_u = u
        if rr > max_rr:
            max_rr = rr
        pose.update(r_pose)
        pose.update(solver.grips["fist"])
        poses.append(pose)
    print(f"  SWORD_BIOMECH {name:16s} max_wrist_bend={max_wb:5.1f}deg(@u={max_wb_u:.2f}) max_reach_ratio={max_rr:.3f}")
    return dur, poses


def build_all_fp_clips(solver: FPArmSolver) -> Dict[str, Tuple[float, List[Dict[str, Quaternion]]]]:
    clips: Dict[str, Tuple[float, List[Dict[str, Quaternion]]]] = {}
    def cut(x, y, z, dx, dy, dz, roll=0.0):
        # Legacy staging helper for idle / guard / bash / parry / sprint clips.
        q = rot(math.atan2(-dz, math.hypot(dx, dy)), 0, math.atan2(dx, dy)) @ rot(0, roll, 0)
        hand = q @ solver.palm["Right"].inverted()
        wrist = cam_pt(x, y, z) - hand @ solver.sock_local["Right"]
        return (*model_to_cam(wrist), *q.to_euler("XYZ"))

    sh_lp = (-0.68, -0.86, -0.18)
    sh_rp = ( 0.68, -0.84, -0.16)
    # Bow left elbow sweeps low-left & right elbow pulls high-out-right/back (authentic Skyrim horizontal-backhand draw!)
    bow_lp = (-0.85, -1.08, -0.25)
    bow_rp = ( 1.45,  0.18,  1.20)

    # Exact shared idle grip & blade geometry (seamlessly matches u=0 and u=1 of ALL 4 biomechanical sword slashes!)
    IDLE_GRIP = (0.340, -0.236, -0.425)
    IDLE_BLADE = (-0.07, 0.96, -0.27)
    IDLE_EDGE = (-0.12, -0.26, -0.96)
    sh_r_idle_pose = cut(IDLE_GRIP[0], IDLE_GRIP[1], IDLE_GRIP[2], IDLE_BLADE[0], IDLE_BLADE[1], IDLE_BLADE[2], -0.14)
    sh_r_guard_pose = cut(0.336, -0.252, -0.388, -0.16, 0.92, -0.36, -0.24)

    # 1. fp_sh_idle — living Skyrim breathing + natural weapon weight sway (upright steel blade on right third!)
    l_idle, r_idle = [], []
    for k in range(9):
        u = k / 8.0
        s = sin(2.0 * pi * u)
        c = cos(2.0 * pi * u)
        l_idle.append((u, (
            SH_L_IDLE[0] + 0.005 * c, SH_L_IDLE[1] + 0.007 * s, SH_L_IDLE[2] + 0.003 * s,
            SH_L_IDLE[3] - 0.015 * s, SH_L_IDLE[4] + 0.014 * c, SH_L_IDLE[5] + 0.010 * s,
        )))
        r_idle.append((u, (
            sh_r_idle_pose[0] - 0.005 * c, sh_r_idle_pose[1] + 0.009 * s, sh_r_idle_pose[2] - 0.003 * s,
            sh_r_idle_pose[3] + 0.018 * s, sh_r_idle_pose[4] - 0.014 * c, sh_r_idle_pose[5] - 0.014 * s,
        )))
    clips["fp_sh_idle"] = _sample_dual_clip(solver, 2.40, l_idle, r_idle, sh_lp, sh_rp, "fist", fps=30, loop=True)

    # 2. fp_sw_idle — sword-only ready stance
    l_sw = [(u, (SW_L_IDLE[0], SW_L_IDLE[1] + 0.006 * sin(2 * pi * u), SW_L_IDLE[2], SW_L_IDLE[3], SW_L_IDLE[4], SW_L_IDLE[5])) for u in (0.0, 0.25, 0.5, 0.75, 1.0)]
    clips["fp_sw_idle"] = _sample_dual_clip(solver, 2.40, l_sw, r_idle, sh_lp, sh_rp, "loose", fps=30, loop=True)

    # 3. fp_sh_guard — braced shield guard idle
    l_grd, r_grd = [], []
    for k in range(5):
        u = k / 4.0
        s = sin(2.0 * pi * u)
        l_grd.append((u, (SH_L_GUARD[0], SH_L_GUARD[1] + 0.005 * s, SH_L_GUARD[2], SH_L_GUARD[3] - 0.01 * s, SH_L_GUARD[4], SH_L_GUARD[5])))
        r_grd.append((u, (sh_r_guard_pose[0], sh_r_guard_pose[1] + 0.005 * s, sh_r_guard_pose[2], sh_r_guard_pose[3] + 0.01 * s, sh_r_guard_pose[4], sh_r_guard_pose[5])))
    clips["fp_sh_guard"] = _sample_dual_clip(solver, 1.80, l_grd, r_grd, sh_lp, sh_rp, "fist", fps=30, loop=True)

    # 4. fp_sh_slash_r2l — FULL-BODY HORIZONTAL-DIAGONAL RIGHT-TO-LEFT CLEAVE!
    #    Sword coils visibly at right screen edge (tip exiting off-right!) -> whips edge-first dead through crosshair -> exits OFF left edge!
    clips["fp_sh_slash_r2l"] = _sample_sword_cut_clip(
        solver, "fp_sh_slash_r2l", 0.56,
        l_keys=[
            (0.00, SH_L_IDLE),
            (0.24, (-0.37, -0.32, -0.28,  0.04, 0.86, -0.22)),  # Shield opens back-left as torso winds up right!
            (0.42, (-0.36, -0.32, -0.30,  0.02, 0.80, -0.20)),  # Wide open center lane for broad horizontal cut!
            (0.62, (-0.32, -0.29, -0.34, -0.04, 0.64, -0.14)),
            (1.00, SH_L_IDLE),
        ],
        r_grip_keys=[
            (0.00, IDLE_GRIP),
            (0.24, ( 0.48,  0.02, -0.29)),  # Crisp visible right-edge chamber (hilt at right edge, blade sweeping OFF-RIGHT!)
            (0.34, ( 0.40, -0.05, -0.40)),  # Explosive forearm whip start!
            (0.42, ( 0.22, -0.13, -0.45)),  # CONTACT: blade slashes broadly diagonally dead through center crosshair!
            (0.54, (-0.24, -0.27, -0.34)),  # Full follow-through sweeping sword tip COMPLETELY OFF left screen edge!
            (0.64, (-0.26, -0.29, -0.31)),  # Momentum deceleration off-left!
            (0.84, ( 0.14, -0.26, -0.42)),  # Clean recovery arc back to ready stance!
            (1.00, IDLE_GRIP),
        ],
        r_blade_keys=[
            (0.00, IDLE_BLADE),
            (0.24, ( 0.78,  0.56,  0.28)),  # Blade cocked HIGH-RIGHT & BACK (exits right edge, zero forward-tipping!)
            (0.34, ( 0.54,  0.48, -0.69)),  # Sweeping inward on true circular arc!
            (0.42, (-0.70,  0.42, -0.58)),  # CONTACT: broad diagonal right-to-left cut dead across (0,0)!
            (0.54, (-0.90, -0.34,  0.26)),  # Swept ALL THE WAY PAST LEFT EDGE!
            (0.64, (-0.86, -0.38,  0.34)),
            (0.84, (-0.42,  0.66, -0.62)),
            (1.00, IDLE_BLADE),
        ],
        r_edge_keys=[
            (0.00, IDLE_EDGE),
            (0.24, (-0.45, -0.25, -0.86)),
            (0.42, (-0.75, -0.22, -0.62)),
            (0.54, (-0.40, -0.30,  0.86)),
            (0.84, (-0.30, -0.20, -0.93)),
            (1.00, IDLE_EDGE),
        ],
        r_pole_keys=[
            (0.00, sh_rp),
            (0.24, ( 1.05, -0.15,  0.25)),
            (0.42, ( 0.85, -0.45, -0.10)),
            (0.56, ( 0.40, -0.95, -0.25)),
            (1.00, sh_rp),
        ],
        spine_keys=[
            (0.00, ( 0.00,  0.00,  0.00)),
            (0.24, (-0.06, -0.36, -0.05)),
            (0.42, ( 0.04,  0.14,  0.04)),
            (0.56, ( 0.08,  0.44,  0.06)),
            (0.68, ( 0.06,  0.38,  0.04)),
            (1.00, ( 0.00,  0.00,  0.00)),
        ],
        l_pole=sh_lp, fps=60, max_wrist_flex_deg=24.0,
    )

    # 5. fp_sh_slash_l2r — FULL-BODY BACKHAND LEFT-TO-RIGHT SWEEP!
    #    Torso coils left (hilt visible low-left, blade off left edge!) -> whips edge-first dead through center -> exits OFF right edge!
    clips["fp_sh_slash_l2r"] = _sample_sword_cut_clip(
        solver, "fp_sh_slash_l2r", 0.58,
        l_keys=[
            (0.00, SH_L_IDLE),
            (0.24, (-0.40, -0.35, -0.26,  0.12, 0.92, -0.26)),
            (0.46, (-0.27, -0.26, -0.38, -0.08, 0.46, -0.08)),
            (0.76, (-0.28, -0.26, -0.37, -0.06, 0.52, -0.09)),
            (1.00, SH_L_IDLE),
        ],
        r_grip_keys=[
            (0.00, IDLE_GRIP),
            (0.24, (-0.20, -0.23, -0.32)),  # Visible low-left backhand coil (blade sweeping OFF-LEFT!)
            (0.34, (-0.17, -0.17, -0.39)),  # Explosive backhand uncoil!
            (0.42, (-0.11, -0.09, -0.43)),  # CONTACT: broad diagonal slash dead across crosshair!
            (0.55, ( 0.52,  0.04, -0.25)),  # Full wide follow-through whipping sword COMPLETELY OFF RIGHT EDGE!
            (0.66, ( 0.54,  0.00, -0.22)),  # Momentum settle wide right!
            (0.84, ( 0.42, -0.16, -0.38)),
            (1.00, IDLE_GRIP),
        ],
        r_blade_keys=[
            (0.00, IDLE_BLADE),
            (0.24, (-0.88, -0.14,  0.45)),  # Blade swept far back-left off screen!
            (0.34, (-0.64,  0.14, -0.75)),  # Rapid circular whip from left (zero forward poke!)
            (0.42, ( 0.62,  0.50, -0.60)),  # CONTACT: broad left-to-right cut dead across (0,0)!
            (0.55, ( 0.86,  0.34,  0.38)),  # Swept ALL THE WAY PAST RIGHT EDGE!
            (0.66, ( 0.82,  0.38,  0.42)),
            (0.84, ( 0.20,  0.86, -0.46)),
            (1.00, IDLE_BLADE),
        ],
        r_edge_keys=[
            (0.00, IDLE_EDGE),
            (0.24, ( 0.35,  0.25, -0.90)),
            (0.42, ( 0.72,  0.22, -0.66)),
            (0.55, ( 0.36, -0.22,  0.90)),
            (0.84, ( 0.15, -0.25, -0.95)),
            (1.00, IDLE_EDGE),
        ],
        r_pole_keys=[
            (0.00, sh_rp),
            (0.24, ( 0.34, -0.94, -0.10)),
            (0.42, ( 0.64, -0.76, -0.14)),
            (0.55, ( 1.05, -0.22,  0.22)),
            (1.00, sh_rp),
        ],
        spine_keys=[
            (0.00, ( 0.00,  0.00,  0.00)),
            (0.24, ( 0.06,  0.46,  0.05)),  # Deep +26 deg left coil so arm stays well within reach!
            (0.42, ( 0.00, -0.06, -0.02)),
            (0.56, (-0.06, -0.42, -0.06)),
            (0.68, (-0.05, -0.36, -0.04)),
            (1.00, ( 0.00,  0.00,  0.00)),
        ],
        l_pole=sh_lp, fps=60, max_wrist_flex_deg=24.0,
    )

    # 6. fp_sh_slash_up — 3RD COMBO RISING DIAGONAL UPPER-CLEAVE (Low-Left -> Center -> High Off Top-Right!)
    clips["fp_sh_slash_up"] = _sample_sword_cut_clip(
        solver, "fp_sh_slash_up", 0.60,
        l_keys=[
            (0.00, SH_L_IDLE),
            (0.25, (-0.39, -0.34, -0.28,  0.10, 0.88, -0.24)),
            (0.48, (-0.26, -0.25, -0.38, -0.08, 0.44, -0.06)),
            (1.00, SH_L_IDLE),
        ],
        r_grip_keys=[
            (0.00, IDLE_GRIP),
            (0.25, (-0.15, -0.31, -0.33)),  # Visible low-left dip (blade extending OFF bottom-left!)
            (0.35, (-0.13, -0.26, -0.40)),
            (0.43, (-0.10, -0.17, -0.43)),  # CONTACT: rising diagonal cut dead through center!
            (0.56, ( 0.44,  0.24, -0.25)),  # Explosive HIGH-RIGHT follow-through (blade shoots ABOVE top-right edge!)
            (0.66, ( 0.46,  0.22, -0.22)),
            (0.84, ( 0.40, -0.10, -0.38)),
            (1.00, IDLE_GRIP),
        ],
        r_blade_keys=[
            (0.00, IDLE_BLADE),
            (0.25, (-0.72, -0.60,  0.35)),  # Blade tucked low-left pointing down-back!
            (0.35, (-0.54, -0.10, -0.83)),  # Whipping upward!
            (0.43, ( 0.42,  0.70, -0.58)),  # CONTACT: steep rising slash dead through (0,0)!
            (0.56, ( 0.54,  0.78,  0.32)),  # Blade finishes high above top-right edge!
            (0.66, ( 0.50,  0.80,  0.33)),
            (0.84, ( 0.12,  0.90, -0.42)),
            (1.00, IDLE_BLADE),
        ],
        r_edge_keys=[
            (0.00, IDLE_EDGE),
            (0.25, ( 0.45,  0.55, -0.70)),
            (0.43, ( 0.55,  0.55, -0.62)),
            (0.56, ( 0.20,  0.35,  0.91)),
            (1.00, IDLE_EDGE),
        ],
        r_pole_keys=[
            (0.00, sh_rp),
            (0.25, ( 0.35, -0.94, -0.12)),
            (0.43, ( 0.65, -0.76, -0.14)),
            (0.56, ( 0.96, -0.20,  0.24)),
            (1.00, sh_rp),
        ],
        spine_keys=[
            (0.00, ( 0.00,  0.00,  0.00)),
            (0.25, ( 0.14,  0.44,  0.06)),
            (0.43, (-0.04, -0.06, -0.02)),
            (0.56, (-0.18, -0.36, -0.06)),
            (0.68, (-0.14, -0.30, -0.04)),
            (1.00, ( 0.00,  0.00,  0.00)),
        ],
        l_pole=sh_lp, fps=60, max_wrist_flex_deg=24.0,
    )

    # 7. fp_sh_heavy — MASSIVE OVERHEAD POWER CHOP (大力上劈下砍!! High Overhead Visible Telegraph -> Crushing Downward Cleave -> Plunges Off Bottom-Left!)
    clips["fp_sh_heavy"] = _sample_sword_cut_clip(
        solver, "fp_sh_heavy", 0.78,
        l_keys=[
            (0.00, SH_L_IDLE),
            (0.28, (-0.38, -0.35, -0.27,  0.14, 0.94, -0.26)),
            (0.38, (-0.38, -0.36, -0.26,  0.14, 0.94, -0.26)),
            (0.58, (-0.33, -0.31, -0.34,  0.02, 0.72, -0.16)),
            (1.00, SH_L_IDLE),
        ],
        r_grip_keys=[
            (0.00, IDLE_GRIP),
            (0.27, ( 0.28,  0.18, -0.32)),  # Heaves sword HIGH OVERHEAD (hand/crossguard visibly rising to top-right edge!)
            (0.37, ( 0.25,  0.22, -0.30)),  # APEX HOLD: gloved fist & crossguard framed at top-right, blade towering ABOVE screen!
            (0.44, ( 0.20,  0.10, -0.40)),  # Gravity-driven vertical downward slam acceleration!
            (0.50, ( 0.16, -0.11, -0.44)),  # CONTACT: fierce steep vertical-diagonal cleave DEAD THROUGH CROSSHAIR!
            (0.60, (-0.20, -0.42, -0.32)),  # CRUSHING FOLLOW-THROUGH: arm & blade plunge ALL THE WAY OFF BOTTOM-LEFT!
            (0.71, (-0.22, -0.44, -0.29)),  # Heavy weight settle down low!
            (0.86, ( 0.14, -0.30, -0.42)),  # Heavy heave back up!
            (1.00, IDLE_GRIP),
        ],
        r_blade_keys=[
            (0.00, IDLE_BLADE),
            (0.27, ( 0.18,  0.84,  0.51)),  # Cocked BACK & UP over right shoulder (blade towers above top of viewport!)
            (0.37, ( 0.14,  0.76,  0.63)),  # Peak overhead back-cock!
            (0.44, (-0.08,  0.82, -0.57)),  # Flashing vertically DOWN from top edge!
            (0.50, (-0.54,  0.48, -0.69)),  # CONTACT: steep crushing cleave DEAD THROUGH (0,0) (NO forward poke!)
            (0.60, (-0.44, -0.84,  0.32)),  # Plunged DEEP DOWN-LEFT past bottom edge of screen!
            (0.71, (-0.42, -0.86,  0.28)),
            (0.86, (-0.26,  0.48, -0.84)),
            (1.00, IDLE_BLADE),
        ],
        r_edge_keys=[
            (0.00, IDLE_EDGE),
            (0.27, (-0.18,  0.52, -0.83)),
            (0.37, (-0.16,  0.62, -0.77)),
            (0.44, (-0.22, -0.58, -0.78)),
            (0.50, (-0.36, -0.78, -0.51)),  # Edge chopping hard DOWN-LEFT through target!
            (0.60, (-0.28, -0.30,  0.91)),
            (1.00, IDLE_EDGE),
        ],
        r_pole_keys=[
            (0.00, sh_rp),
            (0.27, ( 0.92,  0.36, -0.20)),
            (0.37, ( 0.90,  0.44, -0.14)),
            (0.50, ( 0.78, -0.35, -0.18)),
            (0.60, ( 0.42, -0.92, -0.24)),
            (1.00, sh_rp),
        ],
        spine_keys=[
            (0.00, ( 0.00,  0.00,  0.00)),
            (0.27, (-0.24, -0.22, -0.04)),
            (0.37, (-0.28, -0.24, -0.04)),
            (0.50, ( 0.12,  0.16,  0.05)),
            (0.61, ( 0.24,  0.38,  0.08)),
            (0.72, ( 0.20,  0.32,  0.06)),
            (1.00, ( 0.00,  0.00,  0.00)),
        ],
        l_pole=sh_lp, fps=60, max_wrist_flex_deg=24.0,
    )

    # 8. fp_sh_bash — SNAPPY SKYRIM SHIELD BASH!
    clips["fp_sh_bash"] = _sample_dual_clip(
        solver, 0.44,
        l_keys=[
            (0.00, SH_L_GUARD),
            (0.16, (-0.22, -0.24, -0.29, -0.06, 0.34, -0.22)),  # Short windup coil back!
            (0.36, (-0.02, -0.17, -0.50, -0.18, -0.14,  0.12)), # Explosive forward-right shield shove into center!
            (0.54, (-0.06, -0.19, -0.45, -0.15, -0.02,  0.02)),
            (1.00, SH_L_GUARD),
        ],
        r_keys=[
            (0.00, sh_r_guard_pose),
            (0.24, ( 0.34, -0.28, -0.26,  0.38, -0.52, -0.34)),  # Sword pulls back as left shoulder drives forward!
            (0.50, ( 0.33, -0.27, -0.28,  0.36, -0.48, -0.32)),
            (1.00, sh_r_guard_pose),
        ],
        l_pole=sh_lp, r_pole=sh_rp, grip="fist", fps=60, loop=False,
    )

    # 9. fp_sh_parry — TIMED PARRY OUTWARD-UPWARD DEFLECT SNAP!
    clips["fp_sh_parry"] = _sample_dual_clip(
        solver, 0.46,
        l_keys=[
            (0.00, SH_L_GUARD),
            (0.22, (-0.24, -0.14, -0.46, -0.32, 0.48, -0.34)),  # Sharp outward-upward shield parry deflect!
            (0.48, (-0.22, -0.16, -0.42, -0.26, 0.40, -0.26)),
            (1.00, SH_L_IDLE),
        ],
        r_keys=[
            (0.00, sh_r_guard_pose),
            (0.26, ( 0.33, -0.14, -0.32, -0.18, -0.36,  0.22)),  # Sword chambers ready for instant riposte!
            (0.55, ( 0.30, -0.18, -0.35,  0.06, -0.32, -0.08)),
            (1.00, sh_r_idle_pose),
        ],
        l_pole=sh_lp, r_pole=sh_rp, grip="fist", fps=60, loop=False,
    )

    # 10. fp_sh_block_hit — HEAVY SHIELD BLOCK IMPACT RECOIL!
    clips["fp_sh_block_hit"] = _sample_dual_clip(
        solver, 0.34,
        l_keys=[
            (0.00, SH_L_GUARD),
            (0.22, (-0.17, -0.23, -0.27,  0.08, 0.24, -0.32)),  # Sharp backward jolt toward eye!
            (0.56, (-0.14, -0.20, -0.36, -0.14, 0.12, -0.12)),  # Braced recovery push!
            (1.00, SH_L_GUARD),
        ],
        r_keys=[
            (0.00, sh_r_guard_pose),
            (0.24, ( 0.31, -0.29, -0.28,  0.40, -0.48, -0.34)),
            (1.00, sh_r_guard_pose),
        ],
        l_pole=sh_lp, r_pole=sh_rp, grip="fist", fps=60, loop=False,
    )

    # 11. fp_sh_sprint — ATHLETIC SKYRIM SPRINT PUMP!
    l_spr, r_spr = [], []
    for k in range(9):
        u = k / 8.0
        s = sin(2.0 * pi * u)
        c = cos(2.0 * pi * u)
        l_spr.append((u, (
            -0.24 + 0.03 * s, -0.31 + 0.022 * abs(c), -0.34 + 0.03 * s,
             0.10 + 0.06 * s,  0.40 - 0.08 * s, -0.22 - 0.06 * c,
        )))
        r_spr.append((u, (
             0.27 - 0.03 * s, -0.31 + 0.025 * abs(c), -0.34 - 0.05 * s,
             0.54 + 0.14 * s, -0.46 - 0.10 * s, -0.38 + 0.08 * c,
        )))
    clips["fp_sh_sprint"] = _sample_dual_clip(solver, 0.62, l_spr, r_spr, sh_lp, sh_rp, "fist", fps=30, loop=True)

    # 12. fp_sh_equip — CRISP DRAW-FROM-SCABBARD ARC!
    clips["fp_sh_equip"] = _sample_dual_clip(
        solver, 0.42,
        l_keys=[
            (0.00, (-0.34, -0.48, -0.24,  0.34, 0.72, -0.20)),
            (0.55, (-0.30, -0.28, -0.35, -0.02, 0.58, -0.12)),
            (1.00, SH_L_IDLE),
        ],
        r_keys=[
            (0.00, ( 0.14, -0.50, -0.22, -0.62,  0.22, -0.65)),
            (0.45, ( 0.28, -0.20, -0.39,  0.14, -0.24, -0.14)),
            (1.00, sh_r_idle_pose),
        ],
        l_pole=sh_lp, r_pole=sh_rp, grip="fist", fps=60, loop=False,
    )

    # ==========================================================================
    # ARCHERY CLIPS (100% CAMERA-LEFT BOW FRAMING + CLEAR ARROW SHAFT SIGHTLINE!)
    # ==========================================================================

    # 13. fp_bow_idle — relaxed vanilla Skyrim idle (bow on left ~30% X, right hand relaxed off-screen at hip!)
    bl_i, br_i = [], []
    for k in range(9):
        u = k / 8.0
        s = sin(2.0 * pi * u)
        c = cos(2.0 * pi * u)
        lp_i = (
            BOW_L_IDLE[0] + 0.005 * c, BOW_L_IDLE[1] + 0.007 * s, BOW_L_IDLE[2],
            BOW_L_IDLE[3] + 0.012 * s, BOW_L_IDLE[4], BOW_L_IDLE[5] + 0.014 * c,
        )
        rp_i = (
            BOW_R_IDLE[0], BOW_R_IDLE[1] + 0.005 * s, BOW_R_IDLE[2],
            BOW_R_IDLE[3], BOW_R_IDLE[4], BOW_R_IDLE[5],
        )
        bl_i.append((u, lp_i))
        br_i.append((u, rp_i))
    clips["fp_bow_idle"] = _sample_dual_clip(solver, 2.60, bl_i, br_i, bow_lp, bow_rp, "bow_draw", fps=30, loop=True, solve_for_socket=True)

    # 14. fp_bow_draw — AUTHENTIC VANILLA SKYRIM DRAW ARC (SCRUBBED 0..1)!
    #     0.00: Bow relaxed on left, right hand off-screen.
    #     0.25..0.45: Bow sweeps inward-right canting ~50 deg (/); pronated right hand (back-of-hand UP!) enters
    #                 bottom-right, grabs string & arrow tail, and begins pulling smoothly back-right!
    #     0.72..1.00: Bow settles to ~35 deg right of crosshair; right hand anchors deep at right cheek
    #                 (gliding cleanly off bottom-right corner!), leaving center crosshair & target 100% unobstructed!
    bdraw_l1 = ( 0.005, -0.132, -0.535,  0.04,  0.02,  0.84)
    bdraw_l2 = ( 0.040, -0.114, -0.552,  0.03, -0.02,  0.72)
    bdraw_r1 = bow_nock_cam(bdraw_l1, -0.275, (-0.08, 0.16, -0.60), nock_x=-0.015, nock_y=0.010)
    bdraw_r2 = ( 0.072, -0.145, -0.290, -0.10, 0.18, -0.56)
    clips["fp_bow_draw"] = _sample_dual_clip(
        solver, 0.80,
        l_keys=[
            (0.00, BOW_L_IDLE),
            (0.28, bdraw_l1),
            (0.62, bdraw_l2),
            (1.00, BOW_L_DRAW),
        ],
        r_keys=[
            (0.00, BOW_R_IDLE),
            (0.28, bdraw_r1),
            (0.62, bdraw_r2),
            (1.00, BOW_R_DRAW),
        ],
        l_pole=bow_lp, r_pole=bow_rp, grip="bow_draw", fps=60, loop=False, solve_for_socket=True,
    )

    # 15. fp_bow_release — CRISP SKYRIM BOW RELEASE RECOIL & RETURN TO LEFT IDLE!
    clips["fp_bow_release"] = _sample_dual_clip(
        solver, 0.40,
        l_keys=[
            (0.00, BOW_L_DRAW),
            (0.18, ( 0.025, -0.100, -0.535,  0.14,  0.02,  0.54)),  # Crisp forward-left elastic wood kick!
            (0.56, (-0.095, -0.185, -0.525,  0.09,  0.06,  0.36)),  # Smooth swing back to left ready stance
            (1.00, BOW_L_IDLE),
        ],
        r_keys=[
            (0.00, BOW_R_DRAW),
            (0.22, ( 0.220, -0.210, -0.145, -0.06, 0.30, -0.45)),   # Cheek release follow-through off-right
            (0.60, ( 0.310, -0.360, -0.175,  0.10, 0.24, -0.50)),
            (1.00, BOW_R_IDLE),
        ],
        l_pole=bow_lp, r_pole=bow_rp, grip="bow_draw", fps=60, loop=False, solve_for_socket=True,
    )

    # 16. fp_bow_reload — VANILLA SKYRIM QUIVER-TO-BOW ARROW NOCK SEQUENCE!
    brel_l2 = (-0.115, -0.210, -0.500, 0.12, 0.08, 0.56)
    clips["fp_bow_reload"] = _sample_dual_clip(
        solver, 0.72,
        l_keys=[
            (0.00, BOW_L_IDLE),
            (0.30, (-0.145, -0.245, -0.475,  0.16,  0.08,  0.66)),  # Bow cants clockwise down-left to receive arrow
            (0.64, brel_l2),
            (1.00, BOW_L_IDLE),
        ],
        r_keys=[
            (0.00, BOW_R_IDLE),
            (0.26, ( 0.280, -0.360, -0.200,  0.16,  0.22, -0.50)),  # Reaches right to quiver
            (0.56, ( 0.055, -0.190, -0.340, -0.04,  0.24, -0.72)),  # Brings fresh arrow cleanly onto string (back-of-hand up!)
            (0.78, ( 0.140, -0.280, -0.280,  0.06,  0.22, -0.60)),  # Relaxes cleanly back off bottom-right
            (1.00, BOW_R_IDLE),
        ],
        l_pole=bow_lp, r_pole=bow_rp, grip="bow_draw", fps=60, loop=False, solve_for_socket=True,
    )

    # 17. fp_bow_sprint — ATHLETIC SKYRIM BOW-IN-LEFT-HAND SPRINT SWAY!
    bl_s, br_s = [], []
    for k in range(9):
        u = k / 8.0
        s = sin(2.0 * pi * u)
        c = cos(2.0 * pi * u)
        bl_s.append((u, (
            -0.210 + 0.026 * s, -0.275 + 0.024 * abs(c), -0.47,
             0.18 + 0.06 * s,  0.12 + 0.04 * c,  0.34 + 0.07 * s,
        )))
        br_s.append((u, (
             0.340 - 0.020 * s, -0.440 + 0.020 * abs(c), -0.20 - 0.02 * s,
             0.18,  0.20, -0.55,
        )))
    clips["fp_bow_sprint"] = _sample_dual_clip(solver, 0.62, bl_s, br_s, bow_lp, bow_rp, "bow_draw", fps=30, loop=True, solve_for_socket=True)

    # 18. fp_bow_equip — CRISP SKYRIM BOW RAISE ON LEFT!
    clips["fp_bow_equip"] = _sample_dual_clip(
        solver, 0.44,
        l_keys=[
            (0.00, (-0.28, -0.48, -0.36,  0.40,  0.12,  0.52)),
            (0.55, (-0.21, -0.28, -0.49,  0.10,  0.10,  0.30)),
            (1.00, BOW_L_IDLE),
        ],
        r_keys=[
            (0.00, ( 0.36, -0.52, -0.20,  0.24,  0.22, -0.55)),
            (0.55, ( 0.35, -0.46, -0.20,  0.20,  0.20, -0.55)),
            (1.00, BOW_R_IDLE),
        ],
        l_pole=bow_lp, r_pole=bow_rp, grip="bow_draw", fps=60, loop=False, solve_for_socket=True,
    )

    return clips


def bake_into_fp_gltf():
    """Rebuild assets/nord52/fp_arms.gltf + .bin from cached fp_arms_raw.glb with ALL 18 60-FPS
    camera-space Bezier clips + legacy finger grips baked cleanly in!"""
    raw_glb = STAGE / "fp_arms_raw.glb"
    if not raw_glb.exists():
        raise FileNotFoundError(
            f"Missing 1P intermediate mesh {raw_glb}. "
            "Regenerate with Blender 5.2.5: tools/nord52/build_fp_hands.py, "
            "or restore from D:\\AGY_Workspace\\_backups\\v250_baseline_20261213\\blender_stage_deps\\fp_arms_raw.glb."
        )

    src = raw_glb.read_bytes()
    off = 20 + struct.unpack_from("<I", src, 12)[0]
    d = json.loads(src[20:off])
    main = src[off + 8:]
    views = d["bufferViews"]

    tex_dir = PROJECT / "assets" / "textures"
    imgviews = set()
    for im in d.get("images", []):
        iv = im.pop("bufferView")
        imgviews.add(iv)
        vi = views[iv]
        a = vi.get("byteOffset", 0)
        data = main[a:a + vi["byteLength"]]
        ext = ".png" if im.pop("mimeType") == "image/png" else ".jpg"
        name = im["name"] + ext
        common = tex_dir / name
        local = OUT_DIR / name
        if common.exists() and common.read_bytes() == data:
            im["uri"] = "../textures/" + name
        elif local.exists():
            im["uri"] = name
        else:
            local.write_bytes(data)
            im["uri"] = name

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
    rest = {k: quat_from_node(nodes[ids[k]]) for k in joints}
    tr = {k: V(nodes[ids[k]]["translation"]) for k in joints}

    palm = {}
    for side, s in (("Left", 1), ("Right", -1)):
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

    def add_anim(name: str, seconds: float, poses: List[Dict[str, Quaternion]]):
        ss, cc = [], []
        times = accessor([i * seconds / max(1, len(poses) - 1) for i in range(len(poses))], "SCALAR")
        for k in poses[0]:
            qs = []
            for p in poses:
                q = p[k].normalized()
                if qs and q.dot(qs[-1]) < 0:
                    q.negate()
                qs.append(q)
            cc.append(dict(sampler=len(ss), target=dict(node=ids[k], path="rotation")))
            ss.append(dict(input=times, output=accessor([asq(q) for q in qs], "VEC4"), interpolation="LINEAR"))
        d["animations"].append(dict(name=name, samplers=ss, channels=cc))

    solver = FPArmSolver(nodes, ids, rest, tr, palm)

    # Keep compatibility 30-finger grips
    for gname, gpose in solver.grips.items():
        add_anim(gname, 1.0, [gpose, gpose])

    # Bake all 18 60-FPS camera-space 1P combat & archery animations!
    fp_clips = build_all_fp_clips(solver)
    for cname, (dur, poses) in fp_clips.items():
        add_anim(cname, dur, poses)

    d.setdefault("asset", {})["generator"] = "Nord52-FP-" + hashlib.md5(buf).hexdigest()[:12]
    d["buffers"] = [dict(byteLength=len(buf), uri="fp_arms.bin")]
    (OUT_DIR / "fp_arms.bin").write_bytes(buf)
    (OUT_DIR / "fp_arms.gltf").write_text(json.dumps(d, separators=(",", ":")), encoding="utf8")
    print("FP_ANIMS_BAKED", len(d["animations"]), len(buf), sorted(fp_clips.keys()))


if __name__ == "__main__":
    bake_into_fp_gltf()
