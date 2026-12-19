extends Node3D
class_name NordFPRig

## AAA First-Person Anatomical Nord52 Arms, Stitched Fingerless Battle-Gloves,
## Forged Knuckle Plates, Dark-Oak Shield, Arming Sword & Live Recurve Fire-Bow Rig!
## Driven by 60-FPS Blender 5.2.5 LTS Camera-Space Bezier-Baked Skeletal Clips (fp_arms.gltf)
## with smooth pose crossfading, live bowstring-to-finger lock & synced Skyrim camera momentum!

const FP_ARMS_SCENE := preload("res://assets/nord52/fp_arms.gltf")
const GLOVE_ALB := preload("res://assets/nord52/nord_glove_albedo_2k.jpg")
const GLOVE_NRM := preload("res://assets/nord52/nord_glove_normal_2k.jpg")
const GLOVE_ORM := preload("res://assets/nord52/nord_glove_orm_2k.jpg")
const SKIN_ROUGH := preload("res://assets/nord52/nord_skin_rough.jpg")
const STEEL_ALB := preload("res://assets/textures/armor_steel_albedo.jpg")
const STEEL_NRM := preload("res://assets/textures/armor_steel_normal.jpg")
const STEEL_ORM := preload("res://assets/textures/armor_steel_orm.jpg")
const CLOTH_ALB := preload("res://assets/textures/gambeson_cloth_albedo.jpg")
const CLOTH_NRM := preload("res://assets/textures/gambeson_cloth_normal.jpg")

const BASE_MODEL_POS := Vector3(0.0, -1.61, 0.14)
# Scale around the eye; even the extended blade should fit inside the wall clearance.
const FP_VIEWMODEL_SCALE := 0.24
const BOW_VIEWMODEL_SCALE := 0.40

const BOW_HOOK_IN_RSOCK := Vector3(0.004, 0.020, 0.046)

var pbr_ref: PBRMaterials
var fire_fx_ref
var model_root: Node3D
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var left_sock: Node3D
var right_sock: Node3D

# Public compatibility references for CharacterGym & SiegePlayer
var left_group: Node3D
var shield_node: Node3D
var sword_node: Node3D
var _arc := ImmediateMesh.new()
var _arc_material := StandardMaterial3D.new()
var _edge_history: Array[Vector3] = []
var _last_cut := ""
var _last_cut_u := 0.0
var _last_cut_pose: Dictionary
var _blend_from: Dictionary
var _blend_age := 0.0
var _bounce := 0.0
var bow_node: SoldierBow
var bow_tip_flame: Node3D
var fire_arrows_on: bool = true:
	set(v):
		fire_arrows_on = v
		if bow_tip_flame and is_instance_valid(bow_tip_flame):
			bow_tip_flame.visible = v

# Skeleton bone indices & cached baked clip track tables (clip_name -> {bone_idx: track_idx})
var _b_lhand := -1
var _b_rhand := -1
var _clip_tracks: Dictionary = {}
var _clip_objs: Dictionary = {}
var _active_bones: Array[int] = []

# Smooth state & active OneShot clip playback
var _cur_stance := "shield"
var _has_shield := true
var _smooth_raise := 0.0
var _smooth_sprint := 0.0
var _smooth_draw := 0.0
var _idle_clock := 0.0
var _sprint_clock := 0.0

var _oneshot_clip := ""
var _oneshot_t := 0.0
var _oneshot_dur := 0.0
var _oneshot_speed := 1.0
var _oneshot_fade_in := 0.05
var _oneshot_fade_out := 0.10

# External Gameplay-Driven Action Sync (eliminates 1P/3P timing drift & view-switch stale replay!)
var _ext_action_bound := false
var _ext_action_active := false
var _ext_action_clip := ""
var _ext_action_u := 0.0

# Synced Skyrim 1P camera pitch/yaw/roll weight impulse (radians) + spring viewmodel physics!
var _cam_rot_offset := Vector3.ZERO
var _prev_release := 0.0
var _spring_lag := Vector2.ZERO
var _spring_lag_vel := Vector2.ZERO
var _air_arm_y := 0.0
var _strafe_arm_x := 0.0
var _land_jolt := 0.0
var _eagle_smooth := 0.0
var _hold_charge_smooth := 0.0

# Cached mesh groups for per-archetype material restyling
var _vamb_meshes: Array[MeshInstance3D] = []
var _sleeve_meshes: Array[MeshInstance3D] = []
var _glove_meshes: Array[MeshInstance3D] = []
var _plate_meshes: Array[MeshInstance3D] = []
var _brass_meshes: Array[MeshInstance3D] = []
var _skin_meshes: Array[MeshInstance3D] = []

func build(pbr: PBRMaterials, fire_fx = null) -> void:
	pbr_ref = pbr
	fire_fx_ref = fire_fx

	model_root = FP_ARMS_SCENE.instantiate() as Node3D
	model_root.name = "FPNordArmsRoot"
	model_root.rotation = Vector3(0.0, PI, 0.0)
	model_root.position = BASE_MODEL_POS
	add_child(model_root)

	skeleton = _find_type(model_root, Skeleton3D) as Skeleton3D
	anim_player = _find_type(model_root, AnimationPlayer) as AnimationPlayer
	left_sock = model_root.find_child("LeftGripSocket", true, false) as Node3D
	right_sock = model_root.find_child("RightGripSocket", true, false) as Node3D

	if skeleton:
		_b_lhand = skeleton.find_bone("LeftHand")
		_b_rhand = skeleton.find_bone("RightHand")
		skeleton.reset_bone_poses()
		skeleton.force_update_all_bone_transforms()

	_cache_baked_clips()
	_classify_and_upgrade_meshes()
	_build_weapons()
	apply_archetype_style("vanguard")
	set_stance("shield", true)

func _cache_baked_clips() -> void:
	_clip_tracks.clear()
	_clip_objs.clear()
	_active_bones.clear()
	if not anim_player or not skeleton:
		return
	var seen_bones := {}
	for cname in anim_player.get_animation_list():
		if cname == "RESET":
			continue
		var clip := anim_player.get_animation(cname)
		var bmap := {}
		for ti in range(clip.get_track_count()):
			if clip.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
				continue
			var ps := String(clip.track_get_path(ti))
			var colon := ps.find(":")
			if colon < 0:
				continue
			var bname := ps.substr(colon + 1)
			var bi := skeleton.find_bone(bname)
			if bi >= 0:
				bmap[bi] = ti
				seen_bones[bi] = true
		_clip_tracks[cname] = bmap
		_clip_objs[cname] = clip
	for bi in seen_bones.keys():
		_active_bones.append(int(bi))

func _classify_and_upgrade_meshes() -> void:
	for ch in model_root.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2.5
		var nm := mi.name.to_lower()
		var mat0_name := ""
		if mi.mesh and mi.mesh.get_surface_count() > 0:
			var sm := mi.mesh.surface_get_material(0)
			if sm:
				mat0_name = sm.resource_name.to_lower()
		var key := nm + " " + mat0_name
		if "vambrace" in key:
			_vamb_meshes.append(mi)
		elif "gambeson" in key:
			_sleeve_meshes.append(mi)
		elif "battleglove" in key or "wriststrap" in key:
			_glove_meshes.append(mi)
		elif "knuckleplate" in key or "gauntletsteel" in key:
			_plate_meshes.append(mi)
		elif "brass" in key:
			_brass_meshes.append(mi)
		elif "skin" in key or "body" in key:
			_skin_meshes.append(mi)

func apply_archetype_style(skin_key: String) -> void:
	for mi in _skin_meshes:
		if not mi.mesh or mi.mesh.get_surface_count() == 0:
			continue
		var sm := mi.mesh.surface_get_material(0)
		if sm is StandardMaterial3D:
			var m := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m.albedo_color = Color(0.96, 0.91, 0.86)
			m.roughness = 0.82
			m.roughness_texture = SKIN_ROUGH
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			m.metallic = 0.0
			m.metallic_specular = 0.32
			m.normal_scale = 1.28
			m.subsurf_scatter_enabled = true
			m.subsurf_scatter_strength = 0.22
			m.subsurf_scatter_skin_mode = true
			mi.set_surface_override_material(0, m)

	var glove_mat := StandardMaterial3D.new()
	glove_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	glove_mat.albedo_texture = GLOVE_ALB
	glove_mat.normal_enabled = true
	glove_mat.normal_texture = GLOVE_NRM
	glove_mat.normal_scale = 1.85
	glove_mat.roughness_texture = GLOVE_ORM
	glove_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	glove_mat.ao_enabled = true
	glove_mat.ao_texture = GLOVE_ORM
	glove_mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	glove_mat.ao_light_affect = 0.72
	glove_mat.metallic = 0.0
	glove_mat.roughness = 0.80
	glove_mat.metallic_specular = 0.34
	glove_mat.uv1_scale = Vector3(1.5, 1.5, 1.0)
	if skin_key == "ranger":
		glove_mat.albedo_color = Color(0.95, 0.82, 0.64)
	elif skin_key == "raider":
		glove_mat.albedo_color = Color(0.68, 0.62, 0.56)
	elif skin_key == "captain":
		glove_mat.albedo_color = Color(0.84, 0.64, 0.56)
	else:
		glove_mat.albedo_color = Color(0.88, 0.78, 0.68)
	for mi in _glove_meshes:
		mi.material_override = glove_mat

	var steel_mat := StandardMaterial3D.new()
	steel_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	steel_mat.albedo_texture = STEEL_ALB
	steel_mat.normal_enabled = true
	steel_mat.normal_texture = STEEL_NRM
	steel_mat.normal_scale = 1.40
	steel_mat.roughness_texture = STEEL_ORM
	steel_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	steel_mat.ao_enabled = true
	steel_mat.ao_texture = STEEL_ORM
	steel_mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	steel_mat.uv1_scale = Vector3(1.8, 1.8, 1.0)
	if skin_key == "captain":
		steel_mat.albedo_color = Color(0.94, 0.96, 1.02)
		steel_mat.metallic = 0.90
		steel_mat.roughness = 0.42
	elif skin_key == "raider":
		steel_mat.albedo_color = Color(0.46, 0.48, 0.52)
		steel_mat.metallic = 0.82
		steel_mat.roughness = 0.68
	elif skin_key == "ranger":
		steel_mat.albedo_color = Color(0.56, 0.58, 0.60)
		steel_mat.metallic = 0.78
		steel_mat.roughness = 0.58
	else:
		steel_mat.albedo_color = Color(0.62, 0.65, 0.70)
		steel_mat.metallic = 0.86
		steel_mat.roughness = 0.54
	for mi in _plate_meshes:
		mi.material_override = steel_mat
	for mi in _vamb_meshes:
		mi.material_override = glove_mat if skin_key == "ranger" else steel_mat

	var brass_mat := StandardMaterial3D.new()
	brass_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	brass_mat.normal_enabled = true
	brass_mat.normal_texture = STEEL_NRM
	brass_mat.normal_scale = 0.65
	brass_mat.albedo_color = Color(0.86, 0.68, 0.30) if skin_key != "raider" else Color(0.36, 0.38, 0.42)
	brass_mat.metallic = 0.90
	brass_mat.roughness = 0.34 if skin_key != "raider" else 0.58
	for mi in _brass_meshes:
		mi.material_override = brass_mat

	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	sleeve_mat.albedo_texture = CLOTH_ALB
	sleeve_mat.normal_enabled = true
	sleeve_mat.normal_texture = CLOTH_NRM
	sleeve_mat.normal_scale = 1.90
	sleeve_mat.roughness = 0.88
	sleeve_mat.metallic = 0.0
	sleeve_mat.uv1_scale = Vector3(4.5, 4.5, 1.0)
	if skin_key == "ranger":
		sleeve_mat.albedo_color = Color(0.24, 0.42, 0.22)
	elif skin_key == "captain":
		sleeve_mat.albedo_color = Color(0.38, 0.14, 0.14)
	elif skin_key == "raider":
		sleeve_mat.albedo_color = Color(0.26, 0.23, 0.21)
	else:
		sleeve_mat.albedo_color = Color(0.34, 0.38, 0.41)
	for mi in _sleeve_meshes:
		mi.visible = (skin_key != "raider")
		mi.material_override = sleeve_mat

func _build_weapons() -> void:
	left_group = Node3D.new()
	left_group.name = "FPShieldAnchor"
	if left_sock:
		left_sock.add_child(left_group)
	else:
		add_child(left_group)

	shield_node = NordWeapons.build_nord_shield(pbr_ref, true)
	shield_node.position = Vector3(0.0, 0.0, 0.056)
	shield_node.scale = Vector3.ONE * 0.56
	left_group.add_child(shield_node)

	bow_node = SoldierBow.new()
	bow_node.fp_right_shelf = true
	bow_node.build(pbr_ref, false)
	NordWeapons.swap_bow_arrow(bow_node, pbr_ref, false)
	for mi in bow_node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if bow_node.nocked_arrow and fire_fx_ref:
		bow_tip_flame = fire_fx_ref.attach_arrow_flame(bow_node.nocked_arrow, Vector3(0.0, 0.0, 0.475), 0.095, false)
		bow_tip_flame.visible = fire_arrows_on
	bow_node.scale = Vector3.ONE * 0.72
	bow_node.visible = false
	if left_sock:
		left_sock.add_child(bow_node)

	if right_sock:
		sword_node = NordWeapons.build_nord_sword(false)
		sword_node.scale = Vector3.ONE * 0.92
		# Align crossguard & sharp cutting edge (+-Z) squarely with knuckles (+Z in RightGripSocket) so every slash cuts edge-first!
		sword_node.rotation = Vector3(0.0, 0.08, 0.0)
		right_sock.add_child(sword_node)
		# One short translucent streak in view space, shared across all strikes.
		var streak := MeshInstance3D.new()
		streak.mesh = _arc
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_arc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_arc_material.vertex_color_use_as_albedo = true
		_arc_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_arc_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		add_child(streak)

func set_stance(weapon_stance: String, has_shield := true) -> void:
	var changed := (_cur_stance != weapon_stance or _has_shield != has_shield)
	var desired_scale := BOW_VIEWMODEL_SCALE if weapon_stance == "bow" else FP_VIEWMODEL_SCALE
	if not is_equal_approx(scale.x, desired_scale):
		scale = Vector3.ONE * desired_scale
	_cur_stance = weapon_stance
	_has_shield = has_shield
	if bow_node:
		bow_node.visible = (weapon_stance == "bow")
	if sword_node:
		sword_node.visible = (weapon_stance != "bow")
	if left_group:
		left_group.visible = (weapon_stance == "shield" and has_shield)
	if changed:
		_end_cut()
		_oneshot_clip = ""
		_oneshot_t = 0.0
		_oneshot_dur = 0.0

func _play_oneshot(clip_name: String, speed := 1.0, fade_in := 0.045, fade_out := 0.09) -> void:
	if not _clip_objs.has(clip_name):
		return
	var clip: Animation = _clip_objs[clip_name]
	_oneshot_clip = clip_name
	_oneshot_t = 0.0
	_oneshot_dur = maxf(0.05, clip.length)
	_oneshot_speed = speed
	_oneshot_fade_in = fade_in
	_oneshot_fade_out = fade_out

func trigger_sword_swing(kind := 0) -> void:
	if kind == 1:
		_play_oneshot("fp_sh_slash_l2r", 1.15, 0.035, 0.09)
	elif kind == 2:
		_play_oneshot("fp_sh_heavy", 1.10, 0.045, 0.11)
	elif kind == 3:
		_play_oneshot("fp_sh_slash_up", 1.15, 0.035, 0.09)
	else:
		_play_oneshot("fp_sh_slash_r2l", 1.15, 0.035, 0.09)

func trigger_shield_bash() -> void:
	_play_oneshot("fp_sh_bash", 1.08, 0.035, 0.08)

func trigger_block_impact(heavy := false) -> void:
	_play_oneshot("fp_sh_block_hit", 0.95 if heavy else 1.18, 0.025, 0.08)

func trigger_parry_snap() -> void:
	_play_oneshot("fp_sh_parry", 1.08, 0.025, 0.10)

func trigger_equip_draw() -> void:
	_play_oneshot("fp_bow_equip" if _cur_stance == "bow" else "fp_sh_equip", 1.05, 0.02, 0.09)

func sync_external_action(clip_name: String, u: float, active: bool) -> void:
	_ext_action_bound = true
	_ext_action_active = active and clip_name != "" and _clip_objs.has(clip_name)
	_ext_action_clip = clip_name if _ext_action_active else ""
	_ext_action_u = clampf(u, 0.0, 1.0) if _ext_action_active else 0.0
	if _ext_action_active:
		# Clear any stale standalone oneshot so switching views never replays old clips
		_oneshot_clip = ""
		_oneshot_t = 0.0
		_oneshot_dur = 0.0

func clear_oneshot() -> void:
	_oneshot_clip = ""
	_oneshot_t = 0.0
	_oneshot_dur = 0.0
	_ext_action_active = false
	_ext_action_clip = ""
	_ext_action_u = 0.0

func is_action_playing() -> bool:
	if _ext_action_bound:
		return _ext_action_active
	return _oneshot_clip != ""

func get_current_action_name() -> String:
	if _ext_action_bound:
		return _ext_action_clip
	return _oneshot_clip

func get_action_progress() -> float:
	if _ext_action_bound:
		return _ext_action_u if _ext_action_active else -1.0
	if _oneshot_clip != "" and _oneshot_dur > 0.0001:
		return clampf(_oneshot_t / _oneshot_dur, 0.0, 1.0)
	return -1.0

func get_camera_rot_offset() -> Vector3:
	return _cam_rot_offset

func _sample_clip_pose(clip_name: String, t_sec: float, loop := false) -> Dictionary:
	var out := {}
	if not _clip_objs.has(clip_name):
		return out
	var clip: Animation = _clip_objs[clip_name]
	var bmap: Dictionary = _clip_tracks[clip_name]
	var dur := maxf(0.001, clip.length)
	var sample_t := fposmod(t_sec, dur) if loop else clampf(t_sec, 0.0, dur)
	for bi in bmap.keys():
		out[int(bi)] = clip.rotation_track_interpolate(int(bmap[bi]), sample_t)
	return out

func _blend_poses(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	if w <= 0.0005 or b.is_empty():
		return a
	if w >= 0.9995 or a.is_empty():
		return b
	var out := a.duplicate()
	for bi in b.keys():
		if out.has(bi):
			out[bi] = (out[bi] as Quaternion).slerp(b[bi] as Quaternion, w)
		else:
			out[bi] = b[bi]
	return out

func get_bow_hook_world_pos() -> Vector3:
	if right_sock and is_inside_tree():
		return right_sock.to_global(BOW_HOOK_IN_RSOCK)
	return global_position

func _apply_pose_to_skeleton(pose: Dictionary) -> void:
	skeleton.reset_bone_poses()
	for bi in pose.keys():
		skeleton.set_bone_pose_rotation(int(bi), (pose[bi] as Quaternion).normalized())
	skeleton.force_update_all_bone_transforms()
	if left_sock and _b_lhand >= 0 and left_sock.get_parent() is BoneAttachment3D:
		(left_sock.get_parent() as BoneAttachment3D).transform = skeleton.get_bone_global_pose(_b_lhand)
	if right_sock and _b_rhand >= 0 and right_sock.get_parent() is BoneAttachment3D:
		(right_sock.get_parent() as BoneAttachment3D).transform = skeleton.get_bone_global_pose(_b_rhand)

func _compute_oneshot_cam_impulse(clip_name: String, u: float) -> Vector3:
	# Authentic Skyrim subtle camera momentum (pitch X, yaw Y, roll Z in radians) synced to baked keyframes!
	if clip_name == "fp_sh_slash_r2l":
		var wind := sin(clampf(u / 0.26, 0.0, 1.0) * PI)
		var strike := sin(clampf((u - 0.24) / 0.42, 0.0, 1.0) * PI) if u > 0.24 else 0.0
		return Vector3(-0.026 * strike + 0.012 * wind, 0.024 * strike - 0.016 * wind, 0.032 * wind - 0.052 * strike)
	elif clip_name == "fp_sh_slash_l2r":
		var wind := sin(clampf(u / 0.26, 0.0, 1.0) * PI)
		var strike := sin(clampf((u - 0.24) / 0.42, 0.0, 1.0) * PI) if u > 0.24 else 0.0
		return Vector3(-0.022 * strike, -0.024 * strike + 0.016 * wind, -0.030 * wind + 0.052 * strike)
	elif clip_name == "fp_sh_slash_up":
		var wind := sin(clampf(u / 0.26, 0.0, 1.0) * PI)
		var strike := sin(clampf((u - 0.24) / 0.42, 0.0, 1.0) * PI) if u > 0.24 else 0.0
		return Vector3(-0.016 * wind + 0.032 * strike, -0.020 * strike + 0.012 * wind, -0.022 * wind + 0.044 * strike)
	elif clip_name == "fp_sh_heavy":
		var wind := sin(clampf(u / 0.40, 0.0, 1.0) * PI)
		var slam := sin(clampf((u - 0.39) / 0.36, 0.0, 1.0) * PI) if u > 0.39 else 0.0
		return Vector3(0.036 * wind - 0.072 * slam, 0.022 * slam - 0.014 * wind, 0.028 * wind - 0.058 * slam)
	elif clip_name == "fp_sh_bash":
		var shove := sin(clampf((u - 0.14) / 0.42, 0.0, 1.0) * PI) if u > 0.14 else 0.0
		return Vector3(-0.026 * shove, -0.014 * shove, -0.032 * shove)
	elif clip_name == "fp_sh_parry":
		var snap := sin(clampf(u / 0.50, 0.0, 1.0) * PI)
		return Vector3(0.028 * snap, 0.018 * snap, 0.044 * snap)
	elif clip_name == "fp_sh_block_hit":
		var jolt := sin(clampf(u / 0.48, 0.0, 1.0) * PI)
		return Vector3(0.028 * jolt, -0.010 * jolt, 0.030 * jolt)
	elif clip_name == "fp_bow_release":
		var kick := sin(clampf(u / 0.45, 0.0, 1.0) * PI)
		return Vector3(0.024 * kick, -0.005 * kick, -0.014 * kick)
	return Vector3.ZERO

func _advance_oneshot(dt: float) -> float:
	if _oneshot_clip == "":
		return 0.0
	_oneshot_t += dt * _oneshot_speed
	if _oneshot_t >= _oneshot_dur:
		_oneshot_clip = ""
		_oneshot_t = 0.0
		_oneshot_dur = 0.0
		return 0.0
	var w_in := clampf(_oneshot_t / maxf(0.001, _oneshot_fade_in), 0.0, 1.0)
	var rem := _oneshot_dur - _oneshot_t
	var w_out := clampf(rem / maxf(0.001, _oneshot_fade_out), 0.0, 1.0)
	return smoothstep(0.0, 1.0, minf(w_in, w_out))

func trigger_landing_jolt(intensity: float) -> void:
	_land_jolt = maxf(_land_jolt, clampf(intensity, 0.0, 1.0))

func _step_viewmodel_spring(lag_target: Vector2, strafe_tilt: float, vel_y: float, dt: float) -> void:
	# Second-order underdamped Skyrim weapon-weight spring (organic flick settle & vertical air inertia!)
	var k := 165.0
	var damp := 19.5
	var accel := (lag_target - _spring_lag) * k - _spring_lag_vel * damp
	_spring_lag_vel += accel * dt
	_spring_lag = (_spring_lag + _spring_lag_vel * dt).limit_length(0.22)
	var target_air_y := clampf(-vel_y * 0.0042, -0.028, 0.032)
	_air_arm_y = lerpf(_air_arm_y, target_air_y, minf(1.0, dt * 11.0))
	_strafe_arm_x = lerpf(_strafe_arm_x, clampf(strafe_tilt, -1.0, 1.0), minf(1.0, dt * 10.0))
	_land_jolt = lerpf(_land_jolt, 0.0, minf(1.0, dt * 12.0))

func blade_contact(blocked: bool, heavy: bool) -> void:
	# Only confirmed sword contacts push the grip back. A shield checks it harder.
	_bounce = 0.044 if blocked else (0.027 if heavy else 0.015)

func _end_cut() -> void:
	if not _edge_history.is_empty():
		_arc.clear_surfaces()
		_edge_history.clear()
	_last_cut = ""
	_last_cut_pose = {}
	_blend_from = {}
	_bounce = 0.0

func _draw_edge(clip: String, u: float) -> void:
	var delta_u := u - _last_cut_u
	_last_cut_u = u
	_arc.clear_surfaces()
	var heavy := clip == "fp_sh_heavy"
	if delta_u <= 0.0 or delta_u > 0.10:
		_edge_history.clear()
	if u < (0.38 if heavy else 0.26) or u > (0.68 if heavy else 0.64):
		_edge_history.clear()
		return
	var local := global_transform.affine_inverse() * sword_node.global_transform
	var tip := local * Vector3(0, 0.97, 0)
	var heel := local * Vector3(0, 0.28, 0)
	if _edge_history.size() >= 10:
		_edge_history.pop_front()
		_edge_history.pop_front()
	_edge_history.append(heel)
	_edge_history.append(tip)
	var n := _edge_history.size()
	if n < 4:
		return
	var speed := smoothstep(0.024, 0.19, tip.distance_to(_edge_history[n-3]))
	if speed < 0.01:
		return
	_arc.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _arc_material)
	for j in range(0,n,2):
		var fade := float(j) / float(n - 2)
		_arc.surface_set_color(Color(0.74, 0.82, 0.90, 0.0))
		_arc.surface_add_vertex(_edge_history[j])
		_arc.surface_set_color(Color(0.92, 0.96, 1.0, (0.34 if heavy else 0.28) * speed * fade * fade))
		_arc.surface_add_vertex(_edge_history[j+1])
	_arc.surface_end()

func update_shield_state(
	raising: bool, bob: float, t: float, lag: Vector2, dt: float, sprinting := false,
	strafe_tilt: float = 0.0, vel_y: float = 0.0, stride_phase: float = -1.0, hold_charge: float = 0.0
) -> void:
	if not skeleton:
		return
	_idle_clock += dt
	_sprint_clock += dt * (1.20 if sprinting else 0.72)
	_step_viewmodel_spring(lag, strafe_tilt, vel_y, dt)
	_hold_charge_smooth = lerpf(_hold_charge_smooth, clampf(hold_charge, 0.0, 1.0), minf(1.0, dt * 18.0))

	# Check BOTH external gameplay-driven actions AND standalone oneshots so sprinting NEVER fights a slash/heavy/bash/parry!
	var cur_act_clip := _ext_action_clip if (_ext_action_bound and _ext_action_active) else _oneshot_clip
	var active_swing := (cur_act_clip in ["fp_sh_slash_r2l", "fp_sh_slash_l2r", "fp_sh_slash_up", "fp_sh_heavy", "fp_sh_bash", "fp_sh_parry", "fp_sh_equip"])
	var raise_target := 1.0 if (raising and _has_shield and _cur_stance == "shield" and cur_act_clip != "fp_sh_equip") else 0.0
	var raise_speed := 17.5 if raise_target > _smooth_raise else 14.0
	_smooth_raise = lerpf(_smooth_raise, raise_target, minf(1.0, dt * raise_speed))
	_smooth_sprint = lerpf(_smooth_sprint, 1.0 if (sprinting and not raising and not active_swing) else 0.0, minf(1.0, dt * 12.0))

	# Keep gloved fist locked dead-center on oak handle while opening left view cleanly at idle -> bracing up on guard!
	if shield_node:
		var sh_scale := lerpf(0.55, 0.63, _smooth_raise)
		shield_node.scale = Vector3.ONE * sh_scale
		shield_node.position = Vector3(0.0, 0.0, lerpf(0.050, 0.058, _smooth_raise))

	var base_idle_name := "fp_sh_idle" if (_cur_stance == "shield" and _has_shield) else "fp_sw_idle"
	var pose := _sample_clip_pose(base_idle_name, _idle_clock, true)
	if _smooth_sprint > 0.01:
		pose = _blend_poses(pose, _sample_clip_pose("fp_sh_sprint", _sprint_clock, true), _smooth_sprint)
	if _smooth_raise > 0.01:
		pose = _blend_poses(pose, _sample_clip_pose("fp_sh_guard", _idle_clock, true), _smooth_raise)

	var os_w := 0.0
	var active_clip := ""
	var active_u := 0.0
	if _ext_action_bound:
		if _ext_action_active and _ext_action_clip != "":
			active_clip = _ext_action_clip
			active_u = _ext_action_u
			var w_in := clampf(active_u / 0.07, 0.0, 1.0)
			var w_out := clampf((1.0 - active_u) / 0.14, 0.0, 1.0)
			os_w = smoothstep(0.0, 1.0, minf(w_in, w_out))
	else:
		os_w = _advance_oneshot(dt)
		if os_w > 0.001 and _oneshot_clip != "":
			active_clip = _oneshot_clip
			active_u = clampf(_oneshot_t / maxf(0.001, _oneshot_dur), 0.0, 1.0)

	var target_cam := Vector3.ZERO
	if os_w > 0.001 and active_clip != "" and _clip_objs.has(active_clip):
		var ac_obj: Animation = _clip_objs[active_clip]
		var os_pose := _sample_clip_pose(active_clip, active_u * ac_obj.length, false)
		pose = _blend_poses(pose, os_pose, os_w)
		target_cam = _compute_oneshot_cam_impulse(active_clip, active_u)

	# Smooth organic camera momentum & Skyrim figure-8 viewmodel bob + spring look inertia + strafe/air/land weight!
	_cam_rot_offset = _cam_rot_offset.lerp(target_cam, minf(1.0, dt * 24.0))
	var guard_damp := 1.0 - _smooth_raise * 0.58
	var ph := stride_phase if stride_phase >= 0.0 else (t * lerpf(7.4, 10.6, _smooth_sprint))
	var bx := cos(ph) * lerpf(0.010, 0.020, _smooth_sprint) * bob * guard_damp
	var by := absf(sin(ph)) * lerpf(0.010, 0.020, _smooth_sprint) * bob * guard_damp
	var sx := clampf(_spring_lag.x * 0.16, -0.044, 0.044) * guard_damp
	var sy := clampf(_spring_lag.y * 0.13, -0.034, 0.034) * guard_damp
	var strafe_off := -_strafe_arm_x * 0.016 * guard_damp
	var land_drop := -_land_jolt * 0.038
	var charge_coil := _hold_charge_smooth * 0.018
	model_root.position = BASE_MODEL_POS + Vector3(sx + strafe_off - bx, -sy - by + _air_arm_y + land_drop + charge_coil * 0.6, charge_coil)
	model_root.rotation = Vector3(-sy * 0.52 - _land_jolt * 0.08 + _air_arm_y * 1.4, PI - sx * 0.72, sx * 0.52 - _strafe_arm_x * 0.045 * guard_damp)

	var cutting := active_clip.begins_with("fp_sh_slash_") or active_clip == "fp_sh_heavy"
	if cutting:
		if active_clip != _last_cut or active_u < _last_cut_u:
			# Long press upgrades a live cut. Start from its actual hand pose.
			_blend_from = _last_cut_pose
			_blend_age = 0.0
			_edge_history.clear()
			_last_cut = active_clip
			_bounce = 0.0
		if not _blend_from.is_empty():
			_blend_age += dt
			pose = _blend_poses(_blend_from, pose, smoothstep(0.0, 0.085, _blend_age))
			if _blend_age >= 0.085:
				_blend_from = {}
		_last_cut_pose = pose
		var contact := 0.50 if active_clip == "fp_sh_heavy" else (0.43 if active_clip == "fp_sh_slash_up" else 0.42)
		var kick := _bounce * sin(PI * clampf((active_u - contact) / 0.19, 0.0, 1.0))
		model_root.position += Vector3(0, kick * 0.30, kick)
		model_root.rotation.x += kick * 0.72
	elif _last_cut != "":
		_end_cut()
	_apply_pose_to_skeleton(pose)
	if cutting and sword_node:
		_draw_edge(active_clip, active_u)

func update_bow_state(
	draw: float, release: float, nock: float, fatigue: float, bob: float, t: float, lag: Vector2, dt: float,
	sprinting := false, has_arrow := true, strafe_tilt: float = 0.0, vel_y: float = 0.0, stride_phase: float = -1.0, eagle_eye: float = 0.0, aim_dist: float = 20.0
) -> void:
	if not skeleton:
		return
	_idle_clock += dt
	_sprint_clock += dt * (1.16 if sprinting else 0.72)
	_step_viewmodel_spring(lag, strafe_tilt, vel_y, dt)
	_eagle_smooth = lerpf(_eagle_smooth, clampf(eagle_eye, 0.0, 1.0), minf(1.0, dt * 10.0))
	var draw_rate := 13.5 if draw >= _smooth_draw else 24.0
	_smooth_draw = lerpf(_smooth_draw, draw, minf(1.0, dt * draw_rate))
	var d := _smooth_draw
	var d_ease := d * d * (3.0 - 2.0 * d)
	var cur_act_clip := _ext_action_clip if (_ext_action_bound and _ext_action_active) else _oneshot_clip
	_smooth_sprint = lerpf(_smooth_sprint, 1.0 if (sprinting and d < 0.05 and release < 0.05 and cur_act_clip != "fp_bow_equip") else 0.0, minf(1.0, dt * 11.0))

	# Trigger baked bow release OneShot right on release pulse edge!
	if release > 0.35 and _prev_release <= 0.35:
		_play_oneshot("fp_bow_release", 1.05, 0.02, 0.10)
	_prev_release = release

	# Base pose: idle -> sprint -> scrubbed 60-FPS Blender fp_bow_draw curve!
	var pose := _sample_clip_pose("fp_bow_idle", _idle_clock, true)
	if _smooth_sprint > 0.01:
		pose = _blend_poses(pose, _sample_clip_pose("fp_bow_sprint", _sprint_clock, true), _smooth_sprint)

	# Scrubbed reload arc (nock 0 -> 1 when not drawing AND player actually has arrows!)
	var reload_w := 0.0
	if has_arrow and nock < 0.98 and d < 0.08 and _clip_objs.has("fp_bow_reload"):
		var rel_clip: Animation = _clip_objs["fp_bow_reload"]
		var rel_pose := _sample_clip_pose("fp_bow_reload", clampf(nock, 0.0, 1.0) * rel_clip.length, false)
		reload_w = smoothstep(0.0, 0.08, nock) * (1.0 - smoothstep(0.90, 0.99, nock))
		pose = _blend_poses(pose, rel_pose, reload_w)

	# Live draw curve scrubbed cleanly by d_ease (0..1)!
	if d_ease > 0.005 and _clip_objs.has("fp_bow_draw"):
		var draw_clip: Animation = _clip_objs["fp_bow_draw"]
		var draw_pose := _sample_clip_pose("fp_bow_draw", d_ease * draw_clip.length, false)
		pose = _blend_poses(pose, draw_pose, smoothstep(0.0, 0.06, d_ease))

	# Active OneShot (bow release recoil / equip raise)
	var os_w := 0.0
	var active_clip := ""
	var active_u := 0.0
	if _ext_action_bound:
		if _ext_action_active and _ext_action_clip != "":
			active_clip = _ext_action_clip
			active_u = _ext_action_u
			var w_in := clampf(active_u / 0.07, 0.0, 1.0)
			var w_out := clampf((1.0 - active_u) / 0.14, 0.0, 1.0)
			os_w = smoothstep(0.0, 1.0, minf(w_in, w_out))
		elif release > 0.02 and _clip_objs.has("fp_bow_release"):
			active_clip = "fp_bow_release"
			active_u = clampf(1.0 - release, 0.0, 1.0)
			os_w = smoothstep(0.0, 1.0, clampf(release * 4.0, 0.0, 1.0))
	else:
		os_w = _advance_oneshot(dt)
		if os_w > 0.001 and _oneshot_clip != "":
			active_clip = _oneshot_clip
			active_u = clampf(_oneshot_t / maxf(0.001, _oneshot_dur), 0.0, 1.0)

	var target_cam := Vector3.ZERO
	if os_w > 0.001 and active_clip != "" and _clip_objs.has(active_clip):
		var ac_obj: Animation = _clip_objs[active_clip]
		var os_pose := _sample_clip_pose(active_clip, active_u * ac_obj.length, false)
		pose = _blend_poses(pose, os_pose, os_w)
		target_cam = _compute_oneshot_cam_impulse(active_clip, active_u)

	_cam_rot_offset = _cam_rot_offset.lerp(target_cam, minf(1.0, dt * 24.0))

	# Subtle Skyrim breathing sway + Eagle Eye 75% steady-aim stabilization + progressive over-hold tremor + spring look lag!
	var steady_mul := lerpf(1.0, 0.24, _eagle_smooth)
	var tremor := Vector3(sin(t * 19.5), cos(t * 16.0), 0.0) * (0.0036 * fatigue * d_ease * steady_mul)
	var ph := stride_phase if stride_phase >= 0.0 else (t * lerpf(6.8, 10.2, _smooth_sprint))
	var aim_damp := (1.0 - d_ease * 0.72) * lerpf(1.0, 0.35, _eagle_smooth)
	var bx := cos(ph) * lerpf(0.008, 0.018, _smooth_sprint) * bob * aim_damp
	var by := absf(sin(ph)) * lerpf(0.008, 0.016, _smooth_sprint) * bob * aim_damp
	var sx := clampf(_spring_lag.x * 0.13, -0.036, 0.036) * (1.0 - d_ease * 0.48) * lerpf(1.0, 0.55, _eagle_smooth)
	var sy := clampf(_spring_lag.y * 0.11, -0.028, 0.028) * (1.0 - d_ease * 0.48) * lerpf(1.0, 0.55, _eagle_smooth)
	var strafe_off := -_strafe_arm_x * 0.012 * aim_damp
	var land_drop := -_land_jolt * 0.032 * (1.0 - d_ease * 0.5)
	# Subtle Eagle Eye tuck closer into cheek sightline!
	var eagle_pull := Vector3(0.008, 0.006, 0.018) * (_eagle_smooth * d_ease)
	model_root.position = BASE_MODEL_POS + Vector3(sx + strafe_off - bx, -sy - by + _air_arm_y * (1.0 - d_ease * 0.45) + land_drop, 0.0) + tremor + eagle_pull
	model_root.rotation = Vector3(-sy * 0.38 - _land_jolt * 0.06, PI - sx * 0.54, sx * 0.38 - _strafe_arm_x * 0.032 * aim_damp)

	_apply_pose_to_skeleton(pose)

	# Lock bowstring & arrow nock LIVE to the 3-finger hook during early draw, then smoothly converge
	# the visual 3D arrow shaft straight through SHELF_PT_FP onto the exact center crosshair sightline (0.0 deg aim error)!
	if bow_node and left_sock and right_sock and _b_lhand >= 0 and _b_rhand >= 0:
		var rel_kick := sin(clampf(release, 0.0, 1.0) * PI)
		var string_vib := sin(t * 58.0) * rel_kick * 0.012
		var sk_to_rig := skeleton.transform
		var cur_p: Node = skeleton.get_parent()
		while cur_p != null and cur_p != self:
			if cur_p is Node3D:
				sk_to_rig = (cur_p as Node3D).transform * sk_to_rig
			cur_p = cur_p.get_parent()
		var bow_in_rig := sk_to_rig * skeleton.get_bone_global_pose(_b_lhand) * left_sock.transform * bow_node.transform
		var r_grip_rig := sk_to_rig * skeleton.get_bone_global_pose(_b_rhand) * right_sock.transform
		var r_hook_rig := r_grip_rig * BOW_HOOK_IN_RSOCK
		var hand_nock_local := bow_in_rig.affine_inverse() * r_hook_rig
		hand_nock_local.x = clampf(hand_nock_local.x, -0.28, 0.28)
		hand_nock_local.y = clampf(hand_nock_local.y, -0.22, 0.22)
		hand_nock_local.z = clampf(hand_nock_local.z, -0.78, -0.18)

		# Exact camera-space crosshair convergence at live aim distance (3.5..35m) so 1P arrow tip aligns straight onto target!
		var shelf_rig: Vector3 = bow_in_rig * SoldierBow.SHELF_PT_FP
		var aim_target_rig := Vector3(0.0, 0.0, -clampf(aim_dist, 3.5, 35.0) / maxf(0.05, scale.x))
		var ideal_dir_rig := (aim_target_rig - shelf_rig).normalized()
		var bow_s := maxf(0.1, bow_in_rig.basis.get_scale().length() / 1.7320508)
		var draw_len := clampf((SoldierBow.SHELF_PT_FP - hand_nock_local).length(), 0.34, 0.66)
		var ideal_nock_rig := shelf_rig - ideal_dir_rig * (draw_len * bow_s)
		var ideal_nock_local := bow_in_rig.affine_inverse() * ideal_nock_rig
		var aim_w := smoothstep(0.06, 0.32, d_ease)
		var aligned_nock := hand_nock_local.lerp(ideal_nock_local, aim_w)

		var brace := SoldierBow.BRACE_NOCK + Vector3(string_vib, 0.0, 0.0)
		var nock_local := brace.lerp(aligned_nock, smoothstep(0.08, 0.24, d_ease))
		var show_arr := has_arrow and (nock > 0.36)
		bow_node._apply_string_and_arrow(nock_local, show_arr, t)
		if bow_tip_flame and is_instance_valid(bow_tip_flame):
			bow_tip_flame.visible = fire_arrows_on and show_arr

func _find_type(n: Node, t) -> Node:
	if is_instance_of(n, t):
		return n
	for c in n.get_children():
		var r := _find_type(c, t)
		if r:
			return r
	return null

func _exit_tree() -> void:
	BenchmarkSoldier.detach_materials(self)
