extends Node3D
class_name BenchmarkSoldier

# Standalone "0号标杆小兵" (Skyrim / 老滚5 Benchmark Character Module)
# Designed to be inspected, polished, and verified in complete isolation inside CharacterGym
# before rolling out cleanly to both Player Hero & all battlefield soldiers!

const Motion := preload("res://scripts/nord_motion.gd")
var motion: Motion
var takeoff := 0.0
var recovery := 0.0
var jump_phase := "ground"
var _is_vanguard := false
var _face: MeshInstance3D
var _blink := -1
var _feather: StandardMaterial3D
var marks := preload("res://scripts/nord_marks.gd").new()
var fire_fx
var burn_timer := 0.0
var burn_tick := 0.0
var burn_dps := 12.0
var body_burning := false
var burn_rig: Node3D
var bow_tip_flame: Node3D
var fire_arrows_enabled := true
var bow_has_arrow := true
const MAX_BODY_ARROWS := 24
const SKINS := {
	"vanguard": {"label":"霜境卫士", "label_en":"Frostguard", "path":"res://assets/nord52/vanguard.gltf","height":1.89,"is_multipbr":true,"is_nord52":true},
	"ranger":   {"label":"苍林游侠", "label_en":"Marksman", "path":"res://assets/nord52/ranger.gltf","height":1.83,"is_multipbr":true,"is_nord52":true,"default_stance":"bow"},
	"raider":   {"label":"破盾狂战", "label_en":"Shieldbreaker", "path":"res://assets/nord52/raider.gltf","height":1.93,"is_multipbr":true,"is_nord52":true,"default_stance":"shield"},
	"captain":  {"label":"铁壁百夫长", "label_en":"Bastion Captain", "path":"res://assets/nord52/captain.gltf","height":1.91,"is_multipbr":true,"is_nord52":true,"default_stance":"shield"},
}

static func skin_label(sk: String) -> String:
	var cfg: Dictionary = SKINS.get(sk, SKINS["vanguard"])
	return GameSettings.t(String(cfg.get("label", "霜境卫士")), String(cfg.get("label_en", "Frostguard")))

const LOOP_CLIPS := ["idle_shield", "idle_combat", "jog", "sprint", "climb", "bow_draw", "crossbow_aim", "shield_block"]

var pbr_ref: PBRMaterials
var pbr_shader: Shader
var detail_steel_n: Texture2D
var detail_steel_orm: Texture2D
var detail_cloth_n: Texture2D

var skin_key: String = "vanguard"
var _is_multipbr: bool = false
var weapon_stance: String = "shield" # "shield" | "bow" | "sword_only"
var use_skyrim_pbr: bool = true

var model_root: Node3D
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var head_attach: BoneAttachment3D
var torso_attach: BoneAttachment3D
var left_sock: Node3D
var right_sock: Node3D

var shield_node: Node3D
var sword_node: Node3D
var soldier_bow: SoldierBow
var cape_mesh: MeshInstance3D
var cape_mat: ShaderMaterial
var team_cloak_node: Node3D
var black_hood_node: Node3D
var black_hooded_sniper: bool = false
var quiver_node: Node3D
var stuck_shield_arrows: Array[Node3D] = []
var stuck_body_arrows: Array[Node3D] = []
const MAX_SHIELD_ARROWS := 30
const MAX_AI_SHIELD_ARROWS := 14
const MAX_AI_BODY_ARROWS := 8
const MAX_AI_SHIELD_FLAMES := 2
const MAX_AI_BODY_FLAMES := 1
var shield_arrow_dmg_mul: float = 1.0
var shield_block_dot_override: float = -2.0
var skip_stuck_marks: bool = false
var skip_burn_vfx: bool = false

# Cached bone indices
var _b_spine0 := -1
var _b_spine := -1
var _b_spine2 := -1
var _b_head := -1
var _b_larm := -1
var _b_lfore := -1
var _b_lhand := -1
var _b_rarm := -1
var _b_rfore := -1
var _b_rhand := -1
var _b_lthigh := -1
var _b_lcalf := -1
var _b_rthigh := -1
var _b_rcalf := -1
var _r_finger_bones: Array[int] = []
var _r_thumb_bones: Array[int] = []
var _l_finger_bones: Array[int] = []
var _l_thumb_bones: Array[int] = []

# Gameplay & Animation State
var scale_mult: float = 1.0
var hp: float = 200.0
var max_hp: float = 200.0
var shield_hp: float = 260.0
var max_shield_hp: float = 260.0
var dead: bool = false
var downed_pose: bool = false

var feet_pos: Vector3 = Vector3.ZERO
var ground_y: float = 0.0
var external_physics: bool = false
var is_battlefield_ai: bool = false
var jump_launch_pending: bool = false
var allow_lethal: bool = false
var enemy_team: bool = false
var _shadow_casters: Array[MeshInstance3D] = []
var _lod0_meshes: Array[MeshInstance3D] = []
var _lod1_mi: MeshInstance3D = null
var _lod2_mi: MeshInstance3D = null
var _cur_lod_tier: int = 0
var _hero_class_mats: Dictionary = {}
var vel_y: float = 0.0
var on_ground: bool = true
var land_dip: float = 0.0
var _air_grace_t: float = 0.0
var _was_ground_ext: bool = true
var facing_yaw: float = 0.0

var raising_shield: bool = false
var _smooth_block: float = 0.0
var _smooth_draw: float = 0.0
var _bow_drawing: bool = false
var _bow_charge: float = 0.0
var _bow_release_t: float = 0.0
var _bow_nock_t: float = 1.0
var _move_mode: String = "idle" # "idle" | "walk" | "run" | "sprint"
var _current_base: String = ""
var _one_shot_rem: float = 0.0
var _bash_anim_t: float = 0.0
var _bash_anim_dur: float = 0.34
var _combo_idx: int = 0
var _anim_time: float = 0.0
var _impact_recoil: float = 0.0
var gait_scale := 1.0
var _aim_correction := Quaternion.IDENTITY
var _impact_lean: float = 0.0
var _impact_side: float = 0.0

var original_mats: Dictionary = {} # MeshInstance3D -> Array[Material]
var skyrim_mats: Dictionary = {}   # MeshInstance3D -> Array[ShaderMaterial]

# Shared material bank across all Nord52 instances (cuts 350+ duplicate materials down to ~40 total!)
static var _skin_mat_bank: Dictionary = {}
static var _quiver_cache: Dictionary = {}
static var _team_cloak_mats: Dictionary = {}
static var _team_cloak_mesh: ArrayMesh = null
static var _black_hood_mesh: ArrayMesh = null
static var _black_hood_mat: StandardMaterial3D = null
static var _lod_cache: Dictionary = {}

static func clear_shared_caches() -> void:
	_skin_mat_bank.clear()
	_quiver_cache.clear()
	_team_cloak_mats.clear()
	_team_cloak_mesh = null
	_black_hood_mesh = null
	_black_hood_mat = null
	_lod_cache.clear()
	Motion.clear_ai_cache()
	NordWeapons.clear_cache()

static func shared_cache_stats() -> Dictionary:
	var w := NordWeapons.cache_stats()
	return {"skin_mats": _skin_mat_bank.size(), "weapon_mats": w["mats"], "weapon_meshes": w["meshes"]}

func setup(pbr: PBRMaterials, initial_skin := "vanguard") -> void:
	pbr_ref = pbr
	_feather = (pbr.mats["Mat_Linen"] as StandardMaterial3D).duplicate() as StandardMaterial3D
	_feather.albedo_color = Color(.48,.38,.28)
	pbr_shader = load("res://assets/shaders/skyrim_character_pbr.gdshader") as Shader
	detail_steel_n = load("res://assets/textures/nord_steel_normal.jpg") as Texture2D
	detail_steel_orm = load("res://assets/textures/nord_steel_orm.jpg") as Texture2D
	detail_cloth_n = load("res://assets/textures/cloak_wool_normal.jpg") as Texture2D
	load_skin(initial_skin)

func load_skin(new_key: String) -> void:
	if not SKINS.has(new_key):
		return
	skin_key = new_key
	motion = null
	_face = null
	_blink = -1
	_is_vanguard = bool(SKINS[new_key].get("is_nord52", false))
	marks = preload("res://scripts/nord_marks.gd").new()
	takeoff = 0.0
	recovery = 0.0
	jump_phase = "ground"
	dead = false
	_one_shot_rem = 0.0
	_bash_anim_t = 0.0
	_current_base = ""
	clear_arrows()
	if model_root and is_instance_valid(model_root):
		detach_materials(model_root)
		model_root.queue_free()
	if cape_mesh and is_instance_valid(cape_mesh):
		cape_mesh.queue_free()
	if team_cloak_node and is_instance_valid(team_cloak_node):
		team_cloak_node.queue_free()
		team_cloak_node = null
	if black_hood_node and is_instance_valid(black_hood_node):
		black_hood_node.queue_free()
		black_hood_node = null
	if quiver_node and is_instance_valid(quiver_node):
		quiver_node.queue_free()
	original_mats.clear()
	skyrim_mats.clear()
	_shadow_casters.clear()
	_lod0_meshes.clear()
	_lod1_mi = null
	_lod2_mi = null
	_cur_lod_tier = 0
	_hero_class_mats.clear()

	var spec: Dictionary = SKINS[skin_key]
	_is_multipbr = bool(spec.get("is_multipbr", false))
	var ps := load(String(spec["path"])) as PackedScene
	if not ps:
		return
	model_root = ps.instantiate() as Node3D
	add_child(model_root)

	# Normalize exact height to target human stature
	var min_y := 1e6
	var max_y := -1e6
	var stack: Array[Node] = [model_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mi.extra_cull_margin = 2.0
			var aabb := mi.get_aabb()
			min_y = minf(min_y, aabb.position.y)
			max_y = maxf(max_y, aabb.position.y + aabb.size.y)
			_build_dual_materials(mi)
			if is_battlefield_ai:
				var mn_l := mi.name.to_lower()
				if "teeth" in mn_l or (black_hooded_sniper and ("hair" in mn_l or "walnutlocks" in mn_l)):
					# Hide interior teeth & hair under sculpted black hood so zero hair clips out!
					mi.visible = false
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				else:
					_lod0_meshes.append(mi)
					if "eyes" in mn_l or "eyebrows" in mn_l or "beltbuckle" in mn_l:
						mi.visibility_range_end = 18.0
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					elif "bronzefiligree" in mn_l:
						mi.visibility_range_end = 20.0
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					elif "walnutlocks" in mn_l or "beardlocks" in mn_l:
						mi.visibility_range_end = 22.0
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					elif "wolfmantle" in mn_l:
						mi.visibility_range_end = 26.0
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					else:
						_shadow_casters.append(mi)
			else:
				_shadow_casters.append(mi)
			if _is_vanguard and not is_battlefield_ai and mi.mesh and mi.get_blend_shape_count()>0:
				_face = mi
				_blink = mi.find_blend_shape_by_name("Blink")
		for c in n.get_children():
			stack.append(c)
	var h := maxf(0.5, max_y - min_y)
	if not _is_multipbr and h > 20.0:
		h *= 0.01
		min_y *= 0.01
	var target_h := float(spec["height"])
	var norm_s := target_h / (clampf(h, 1.4, 2.3) if _is_multipbr else h)
	scale_mult = target_h / 1.82
	model_root.scale = Vector3.ONE * norm_s
	model_root.position.y = -min_y * norm_s if not _is_multipbr else 0.0

	skeleton = _find_type(model_root, Skeleton3D) as Skeleton3D
	anim_player = _find_type(model_root, AnimationPlayer) as AnimationPlayer
	if anim_player:
		for cname in LOOP_CLIPS:
			if anim_player.has_animation(cname):
				anim_player.get_animation(cname).loop_mode = Animation.LOOP_LINEAR
		anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

	if skeleton:
		_b_spine0 = skeleton.find_bone("Spine")
		_b_spine = skeleton.find_bone("Spine01")
		_b_spine2 = skeleton.find_bone("Spine02")
		_b_head = skeleton.find_bone("Head")
		_b_larm = skeleton.find_bone("LeftArm")
		_b_lfore = skeleton.find_bone("LeftForeArm")
		_b_lhand = skeleton.find_bone("LeftHand")
		_b_rarm = skeleton.find_bone("RightArm")
		_b_rfore = skeleton.find_bone("RightForeArm")
		_b_rhand = skeleton.find_bone("RightHand")
		_b_lthigh = skeleton.find_bone("LeftUpLeg")
		_b_lcalf = skeleton.find_bone("LeftLeg")
		_b_rthigh = skeleton.find_bone("RightUpLeg")
		_b_rcalf = skeleton.find_bone("RightLeg")

		_r_finger_bones.clear()
		_r_thumb_bones.clear()
		_l_finger_bones.clear()
		_l_thumb_bones.clear()
		for fname in ["Index", "Middle", "Ring", "Pinky"]:
			for seg in ["1", "2", "3"]:
				var rb := skeleton.find_bone("RightHand" + fname + seg)
				if rb >= 0: _r_finger_bones.append(rb)
				var lb := skeleton.find_bone("LeftHand" + fname + seg)
				if lb >= 0: _l_finger_bones.append(lb)
		for seg in ["1", "2", "3"]:
			var rt := skeleton.find_bone("RightHandThumb" + seg)
			if rt >= 0: _r_thumb_bones.append(rt)
			var lt := skeleton.find_bone("LeftHandThumb" + seg)
			if lt >= 0: _l_thumb_bones.append(lt)

		if _b_head >= 0:
			head_attach = BoneAttachment3D.new()
			head_attach.bone_name = "Head"
			skeleton.add_child(head_attach)
		if _b_spine >= 0:
			torso_attach = BoneAttachment3D.new()
			torso_attach.bone_name = "Spine01"
			skeleton.add_child(torso_attach)

	marks.bind(skeleton)
	left_sock = model_root.find_child("LeftGripSocket", true, false) as Node3D
	right_sock = model_root.find_child("RightGripSocket", true, false) as Node3D

	# Mount Dark-Oak War-Shield + Live Recurve Bow + Sculpted Blender 5.2.5 Nordic Steel Sword (via shared NordWeapons!)
	if left_sock:
		shield_node = NordWeapons.build_nord_shield(pbr_ref, false)
		if enemy_team:
			var sh_face := shield_node.find_child("Shield_Face", true, false) as MeshInstance3D
			if sh_face:
				sh_face.set_surface_override_material(0, pbr_ref.shield_enemy_mat)
		shield_node.position = Vector3(0.0, 0.02, 0.055) if _is_vanguard else Vector3(0.0, 0.02, 0.08)
		shield_node.rotation = Vector3.ZERO if _is_vanguard else Vector3(0.0,PI*.45,0.0)
		shield_node.scale = Vector3.ONE * 0.82
		left_sock.add_child(shield_node)

		soldier_bow = SoldierBow.new()
		soldier_bow.build(pbr_ref, false)
		NordWeapons.swap_bow_arrow(soldier_bow, pbr_ref, true)
		if soldier_bow.nocked_arrow and fire_fx:
			bow_tip_flame = fire_fx.attach_arrow_flame(soldier_bow.nocked_arrow, Vector3(0.0, 0.0, 0.36), 0.20, false)
			bow_tip_flame.visible = fire_arrows_enabled
		soldier_bow.rotation = Vector3.ZERO if _is_vanguard else Vector3(0.0,0.0,-PI*.5+.14)
		left_sock.add_child(soldier_bow)

	if right_sock:
		sword_node = NordWeapons.build_nord_sword(true)
		right_sock.add_child(sword_node)

	if _is_vanguard:
		motion = Motion.new()
		motion.setup(model_root, anim_player, skin_key, is_battlefield_ai)
		if is_battlefield_ai:
			_apply_static_ai_grip()
	if fire_fx and (burn_rig == null or not is_instance_valid(burn_rig)):
		burn_rig = fire_fx.create_body_burn_rig(self)
	_build_team_cloak()
	if black_hooded_sniper:
		_build_black_hood()
	_build_back_quiver()
	if is_battlefield_ai and _is_vanguard and skeleton != null:
		_attach_skinned_lods()
	set_skyrim_pbr_enabled(use_skyrim_pbr)
	set_weapon_stance(weapon_stance)
	_play_base("idle_shield" if weapon_stance == "shield" else "idle_combat", 1.0, 0.0)

func _build_dual_materials(mi: MeshInstance3D) -> void:
	if not mi.mesh:
		return
	var orig_arr: Array = []
	var sky_arr: Array = []
	for s in range(mi.mesh.get_surface_count()):
		var sm := mi.mesh.surface_get_material(s)
		if sm is StandardMaterial3D:
			if _is_multipbr:
				var mname := (sm.resource_name + " " + mi.name).to_lower()
				var outfit_tag := "K" if black_hooded_sniper else ("R" if enemy_team else "B")
				var is_black_piece := black_hooded_sniper and ("clothcowl" in mname or "hideseams" in mname or "leather" in mname or "belt" in mname or "boot" in mname or "tasset" in mname or "vest" in mname or "bracer" in mname or "battleglove" in mname or "trouser" in mname or "collar" in mname or "fur" in mname)
				var bank_key := ("TEAM_GAMBESON|%s" % outfit_tag) if ("gambeson" in mname) else ("%s|%s|%d%s" % [skin_key, mname, s, ("|" + outfit_tag) if ("clothcowl" in mname or is_black_piece) else ""])
				if _skin_mat_bank.has(bank_key):
					var cached: Dictionary = _skin_mat_bank[bank_key]
					orig_arr.append(cached["orig"])
					sky_arr.append(cached["sky"])
					_record_hero_class_mat(mname, cached["sky"])
					continue
			var std := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
			std.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if _is_multipbr:
				# Multi-material studio PBR rig (MPFB2 Nord Warrior): enhance each dedicated anatomical & armor material!
				var mname := (sm.resource_name + " " + mi.name).to_lower()
				var outfit_tag := "K" if black_hooded_sniper else ("R" if enemy_team else "B")
				var is_black_piece := black_hooded_sniper and ("clothcowl" in mname or "hideseams" in mname or "leather" in mname or "belt" in mname or "boot" in mname or "tasset" in mname or "vest" in mname or "bracer" in mname or "battleglove" in mname or "trouser" in mname or "collar" in mname or "fur" in mname)
				var bank_key := ("TEAM_GAMBESON|%s" % outfit_tag) if ("gambeson" in mname) else ("%s|%s|%d%s" % [skin_key, mname, s, ("|" + outfit_tag) if ("clothcowl" in mname or is_black_piece) else ""])
				var enhanced := std.duplicate() as StandardMaterial3D
				enhanced.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				# Baseline for A/B comparison keeps alpha cutout for hair/brows but flattens SSS & armor roughness
				std.roughness = 0.85
				std.metallic = 0.0
				if "hair" in mname or "brow" in mname or "lash" in mname:
					std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					std.alpha_scissor_threshold = 0.25
					std.cull_mode = BaseMaterial3D.CULL_DISABLED

				if _is_vanguard and ("lamellar" in mname or "filigree" in mname or "walnutlocks" in mname or "beardlocks" in mname or "wolfmantle" in mname or "hideseams" in mname or "clothcowl" in mname):
					if "wolfmantle" in mname or "walnutlocks" in mname or "beardlocks" in mname:
						var pile := ShaderMaterial.new()
						pile.shader = preload("res://assets/nord52/pile.gdshader")
						var is_b := ("walnutlocks" in mname or "beardlocks" in mname)
						pile.set_shader_parameter("fibre_count", 26.0 if is_b else 34.0)
						pile.set_shader_parameter("is_beard", 1.0 if is_b else 0.0)
						_skin_mat_bank[bank_key] = {"orig": std, "sky": pile}
						orig_arr.append(std)
						sky_arr.append(pile)
						continue
					if "clothcowl" in mname:
						enhanced.albedo_texture = preload("res://assets/textures/cloak_wool_albedo.jpg")
						enhanced.normal_enabled = true
						enhanced.normal_texture = detail_cloth_n
						enhanced.normal_scale = 1.45
						enhanced.uv1_scale = Vector3(3.4, 2.0, 1.0)
						enhanced.roughness = 0.93
						enhanced.metallic = 0.0
						enhanced.metallic_specular = 0.06
						enhanced.albedo_color = Color(0.11, 0.115, 0.135) if black_hooded_sniper else (Color(0.76, 0.13, 0.10) if enemy_team else Color(0.12, 0.29, 0.64))
					if "lamellar" in mname or "filigree" in mname:
						enhanced.normal_enabled = true
						enhanced.normal_texture = detail_steel_n
						enhanced.normal_scale = 1.18
						enhanced.roughness_texture = detail_steel_orm
						enhanced.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
						enhanced.ao_enabled = true
						enhanced.ao_texture = detail_steel_orm
						enhanced.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
						enhanced.ao_light_affect = 0.64
						if skin_key == "captain":
							enhanced.roughness = 0.40
							enhanced.metallic = 0.90
							enhanced.albedo_color = Color(1.36, 1.40, 1.46)
						elif skin_key == "raider":
							enhanced.roughness = 0.64
							enhanced.metallic = 0.84
							enhanced.normal_scale = 1.26
							enhanced.albedo_color = Color(1.06, 1.08, 1.12)
						else:
							enhanced.roughness = 0.62
							enhanced.metallic = 0.84
							enhanced.albedo_color = Color(1.12, 1.15, 1.20)
						enhanced.albedo_texture = preload("res://assets/textures/nord_steel_albedo.jpg")
						enhanced.uv1_scale = Vector3(2.35,.64,1)
						if "filigree" in mname:
							if skin_key == "raider":
								# Hammered blackened iron spikes & belt ring (textured forged metal!)
								enhanced.albedo_texture = preload("res://assets/textures/nord_steel_albedo.jpg")
								enhanced.roughness = 0.46
								enhanced.metallic = 0.88
								enhanced.albedo_color = Color(0.76, 0.78, 0.82)
							elif skin_key == "captain":
								enhanced.albedo_texture = null
								enhanced.roughness = 0.30
								enhanced.metallic = 0.90
								enhanced.albedo_color = Color(1.14, 0.92, 0.54)
							else:
								enhanced.albedo_texture = null
								enhanced.roughness = 0.50
								enhanced.metallic = 0.72
					if "hideseams" in mname:
						enhanced.normal_enabled = true
						enhanced.normal_texture = preload("res://assets/textures/archer_leather_normal.jpg")
						enhanced.normal_scale = 1.48
						enhanced.uv1_scale = Vector3(3.4, 2.2, 1.0)
						enhanced.albedo_texture = preload("res://assets/textures/archer_leather_albedo.jpg")
						enhanced.roughness = 0.74
						enhanced.metallic_specular = 0.24
						if black_hooded_sniper:
							enhanced.albedo_color = Color(0.24, 0.23, 0.26)
						elif skin_key == "captain":
							enhanced.albedo_color = Color(1.95, 1.55, 1.55)
						elif skin_key == "ranger":
							enhanced.albedo_color = Color(1.52, 1.66, 1.48)
						else:
							enhanced.albedo_color = Color(1.36, 1.46, 1.52)
					enhanced.vertex_color_use_as_albedo = true
					std.vertex_color_use_as_albedo = true
					enhanced.cull_mode = BaseMaterial3D.CULL_DISABLED
				elif "skin" in mname or "nord_body" in mname:
					enhanced.albedo_color = Color(0.99, 0.96, 0.94)
					enhanced.roughness = 0.62
					if _is_vanguard:
						enhanced.roughness_texture = preload("res://assets/nord52/nord_skin_rough.jpg")
						enhanced.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
						enhanced.roughness = 0.90
					enhanced.metallic = 0.0
					enhanced.metallic_specular = 0.34
					enhanced.normal_scale = 1.12
					enhanced.subsurf_scatter_enabled = true
					enhanced.subsurf_scatter_strength = 0.22
					enhanced.subsurf_scatter_skin_mode = true
				elif "eye" in mname and "brow" not in mname and "lash" not in mname:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					enhanced.albedo_color = Color(.86,.82,.75) if _is_vanguard else Color.WHITE
					enhanced.roughness = 0.03
					enhanced.metallic = 0.0
					enhanced.metallic_specular = 0.88
					enhanced.clearcoat_enabled = true
					enhanced.clearcoat = 1.0
					enhanced.clearcoat_roughness = 0.02
					# Subtle AAA eye-socket bounce light so iris & sclera gleam naturally under deep Nord brow!
					if enhanced.albedo_texture:
						enhanced.emission_enabled = true
						enhanced.emission_texture = enhanced.albedo_texture
						enhanced.emission_energy_multiplier = .045 if _is_vanguard else .16
				elif "brow" in mname:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					if skin_key == "captain":
						enhanced.albedo_color = Color(0.62, 0.60, 0.58)
					elif skin_key == "raider":
						enhanced.albedo_color = Color(0.46, 0.25, 0.14)
					elif skin_key == "ranger":
						enhanced.albedo_color = Color(0.32, 0.22, 0.14)
					else:
						enhanced.albedo_color = Color(0.28, 0.20, 0.14)
					enhanced.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					enhanced.cull_mode = BaseMaterial3D.CULL_DISABLED
					enhanced.roughness = 0.82
					enhanced.metallic = 0.0
					enhanced.metallic_specular = 0.16
				elif "lash" in mname:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					enhanced.albedo_color = Color(0.16, 0.12, 0.09)
					enhanced.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					enhanced.cull_mode = BaseMaterial3D.CULL_DISABLED
					enhanced.roughness = 0.88
					enhanced.metallic = 0.0
				elif "hair" in mname:
					if skin_key == "raider":
						enhanced.albedo_color = Color(0.92, 0.76, 0.48)
					elif skin_key == "captain":
						enhanced.albedo_color = Color(0.86, 0.87, 0.90)
					elif skin_key == "ranger":
						enhanced.albedo_color = Color(0.62, 0.46, 0.31)
					else:
						enhanced.albedo_color = Color(0.56, 0.47, 0.38) if _is_vanguard else Color(.64,.50,.36)
					enhanced.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
					enhanced.cull_mode = BaseMaterial3D.CULL_DISABLED
					enhanced.roughness = 0.64
					enhanced.metallic = 0.0
					enhanced.metallic_specular = 0.28
					enhanced.normal_scale = 1.45
				elif "collar" in mname or "fur" in mname:
					# archer_leather_albedo is already rich dark brown -> lift multiplier so fur/leather grain reads clearly!
					enhanced.albedo_color = Color(0.10, 0.10, 0.12) if black_hooded_sniper else (Color(.30,.24,.18) if _is_vanguard else Color(.94,.80,.66))
					enhanced.metallic = 0.0
					enhanced.roughness = 0.90
					enhanced.metallic_specular = 0.10
					enhanced.normal_scale = 1.35
				elif "steel" in mname or "cuirass" in mname or "pauldron" in mname or "vambrace" in mname or "greave" in mname:
					enhanced.albedo_texture = preload("res://assets/textures/nord_steel_albedo.jpg")
					enhanced.uv1_scale = Vector3(2.4, 2.4, 1.0)
					enhanced.normal_enabled = true
					enhanced.normal_texture = detail_steel_n
					enhanced.roughness_texture = detail_steel_orm
					enhanced.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
					enhanced.ao_enabled = true
					enhanced.ao_texture = detail_steel_orm
					enhanced.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
					enhanced.ao_light_affect = 0.65
					if skin_key == "captain":
						enhanced.albedo_color = Color(1.06, 1.08, 1.12)
						enhanced.metallic = 0.90
						enhanced.roughness = 0.44
					elif skin_key == "raider":
						enhanced.albedo_color = Color(0.76, 0.78, 0.82)
						enhanced.metallic = 0.84
						enhanced.roughness = 0.68
					else:
						enhanced.albedo_color = Color(0.94, 0.97, 1.02)
						enhanced.metallic = 0.86
						enhanced.roughness = 0.62 if _is_vanguard else 0.42
					enhanced.normal_scale = 1.40
				elif "brass" in mname or "buckle" in mname:
					enhanced.albedo_color = Color(0.98, 0.78, 0.34)
					enhanced.metallic = 0.94
					enhanced.roughness = 0.26
				elif "battleglove" in mname:
					enhanced.albedo_texture = preload("res://assets/nord52/nord_glove_albedo_2k.jpg")
					enhanced.normal_enabled = true
					enhanced.normal_texture = preload("res://assets/nord52/nord_glove_normal_2k.jpg")
					enhanced.normal_scale = 1.55
					enhanced.roughness_texture = preload("res://assets/nord52/nord_glove_orm_2k.jpg")
					enhanced.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
					enhanced.ao_enabled = true
					enhanced.ao_texture = enhanced.roughness_texture
					enhanced.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
					enhanced.ao_light_affect = 0.60
					enhanced.metallic = 0.0
					enhanced.roughness = 0.84
					enhanced.metallic_specular = 0.24
					if black_hooded_sniper:
						enhanced.albedo_color = Color(0.24, 0.23, 0.25)
					elif skin_key == "ranger":
						enhanced.albedo_color = Color(0.95, 0.82, 0.64)
					elif skin_key == "raider":
						enhanced.albedo_color = Color(0.68, 0.62, 0.56)
					elif skin_key == "captain":
						enhanced.albedo_color = Color(0.84, 0.64, 0.56)
					else:
						enhanced.albedo_color = Color(0.88, 0.78, 0.68)
				elif "leather" in mname or "belt" in mname or "boot" in mname or "tasset" in mname or "vest" in mname or "bracer" in mname:
					if enhanced.normal_texture == null:
						enhanced.normal_enabled = true
						enhanced.normal_texture = preload("res://assets/textures/archer_leather_normal.jpg")
						enhanced.uv1_scale = Vector3(2.6, 2.6, 1.0)
					if enhanced.roughness_texture == null:
						var l_orm := preload("res://assets/textures/archer_leather_orm.jpg")
						enhanced.roughness_texture = l_orm
						enhanced.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
						enhanced.ao_enabled = true
						enhanced.ao_texture = l_orm
						enhanced.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
						enhanced.ao_light_affect = 0.55
					if black_hooded_sniper:
						enhanced.albedo_color = Color(0.20, 0.19, 0.22)
					elif skin_key == "ranger":
						enhanced.albedo_color = Color(0.78, 0.60, 0.42)
					elif skin_key == "raider":
						enhanced.albedo_color = Color(0.50, 0.41, 0.34)
					else:
						enhanced.albedo_color = Color(0.62, 0.58, 0.54) if _is_vanguard else Color(.96,.80,.64)
					enhanced.metallic = 0.0
					enhanced.roughness = 0.68
					enhanced.metallic_specular = 0.28
					enhanced.normal_scale = 1.50
				elif "gambeson" in mname:
					enhanced.albedo_texture = preload("res://assets/textures/cloak_wool_albedo.jpg")
					enhanced.normal_enabled = true
					enhanced.normal_texture = detail_cloth_n
					enhanced.uv1_scale = Vector3(4.2, 4.2, 1.0)
					# Clear Blue Team (Royal Nord Cobalt) vs Red Team (Crimson Scarlet) vs Elite Black-Hooded Watchtower Sniper!
					if black_hooded_sniper:
						enhanced.albedo_color = Color(0.11, 0.115, 0.135)
					elif enemy_team:
						enhanced.albedo_color = Color(0.58, 0.11, 0.09)
					else:
						enhanced.albedo_color = Color(0.11, 0.21, 0.42)
					enhanced.metallic = 0.0
					enhanced.roughness = 0.90
					enhanced.metallic_specular = 0.10
					enhanced.normal_scale = 1.50
				elif "trouser" in mname:
					enhanced.albedo_texture = preload("res://assets/textures/cloak_wool_albedo.jpg")
					enhanced.normal_enabled = true
					enhanced.normal_texture = detail_cloth_n
					enhanced.uv1_scale = Vector3(4.4, 4.4, 1.0)
					if black_hooded_sniper:
						enhanced.albedo_color = Color(0.15, 0.155, 0.18)
					elif skin_key == "ranger":
						enhanced.albedo_color = Color(0.46, 0.44, 0.37)
					elif skin_key == "raider":
						enhanced.albedo_color = Color(0.40, 0.36, 0.32)
					elif skin_key == "captain":
						enhanced.albedo_color = Color(0.44, 0.46, 0.54)
					else:
						enhanced.albedo_color = Color(0.48, 0.46, 0.43) if _is_vanguard else Color(.64,.58,.52)
					enhanced.metallic = 0.0
					enhanced.roughness = 0.92
					enhanced.metallic_specular = 0.08
					enhanced.normal_scale = 1.65
				_skin_mat_bank[bank_key] = {"orig": std, "sky": enhanced}
				orig_arr.append(std)
				sky_arr.append(enhanced)
				_record_hero_class_mat(mname, enhanced)
			else:
				# Legacy single-atlas AI mesh: A/B compare flat roughness vs zoned micro-detail shader
				std.roughness = 0.85
				orig_arr.append(std)

				var sh := ShaderMaterial.new()
				sh.shader = pbr_shader
				if std.albedo_texture:
					sh.set_shader_parameter("albedo_tex", std.albedo_texture)
				if std.normal_texture:
					sh.set_shader_parameter("normal_tex", std.normal_texture)
				if std.roughness_texture:
					sh.set_shader_parameter("orm_tex", std.roughness_texture)
				elif std.metallic_texture:
					sh.set_shader_parameter("orm_tex", std.metallic_texture)
				sh.set_shader_parameter("detail_steel_normal", detail_steel_n)
				sh.set_shader_parameter("detail_steel_orm", detail_steel_orm)
				sh.set_shader_parameter("detail_cloth_normal", detail_cloth_n)
				sky_arr.append(sh)
		else:
			orig_arr.append(sm)
			sky_arr.append(sm)
	original_mats[mi] = orig_arr
	skyrim_mats[mi] = sky_arr

func set_skyrim_pbr_enabled(enabled: bool) -> void:
	use_skyrim_pbr = enabled
	var src: Dictionary = skyrim_mats if enabled else original_mats
	for mi in src.keys():
		if is_instance_valid(mi):
			var arr: Array = src[mi]
			for s in range(arr.size()):
				(mi as MeshInstance3D).set_surface_override_material(s, arr[s])

func _get_team_cloak_mat(is_red: bool, is_black_hood := false) -> StandardMaterial3D:
	var k := "black" if is_black_hood else ("red" if is_red else "blue")
	if _team_cloak_mats.has(k):
		return _team_cloak_mats[k] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_texture = preload("res://assets/textures/cloak_wool_albedo.jpg")
	m.normal_enabled = true
	m.normal_texture = detail_cloth_n
	m.normal_scale = 1.55
	m.uv1_scale = Vector3(3.8, 4.6, 1.0)
	m.roughness = 0.94
	m.metallic = 0.0
	m.metallic_specular = 0.06
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	# Weathered Skyrim Hold-Guard Woven Wool (Crimson Red vs Royal Nord Blue vs Elite Obsidian Black Tower Sniper!)
	if is_black_hood:
		m.albedo_color = Color(0.085, 0.092, 0.112)
	else:
		m.albedo_color = Color(0.56, 0.10, 0.085) if is_red else Color(0.10, 0.20, 0.40)
	_team_cloak_mats[k] = m
	return m

func _get_black_hood_mat() -> StandardMaterial3D:
	if _black_hood_mat != null:
		return _black_hood_mat
	var m := StandardMaterial3D.new()
	m.albedo_texture = preload("res://assets/textures/cloak_wool_albedo.jpg")
	m.normal_enabled = true
	m.normal_texture = detail_cloth_n
	m.normal_scale = 1.65
	m.uv1_scale = Vector3(3.6, 3.6, 1.0)
	m.roughness = 0.94
	m.metallic = 0.0
	m.metallic_specular = 0.06
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.052, 0.056, 0.070)
	_black_hood_mat = m
	return m

static func _get_black_hood_mesh() -> ArrayMesh:
	if _black_hood_mesh != null:
		return _black_hood_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add_tri := func(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
		st.set_color(ca); st.set_uv(Vector2(a.x * 3.0 + 0.5, a.y * 3.0)); st.add_vertex(a)
		st.set_color(cb); st.set_uv(Vector2(b.x * 3.0 + 0.5, b.y * 3.0)); st.add_vertex(b)
		st.set_color(cc); st.set_uv(Vector2(c.x * 3.0 + 0.5, c.y * 3.0)); st.add_vertex(c)
	var add_quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
		add_tri.call(a, b, c, ca, cb, cc)
		add_tri.call(a, c, d, ca, cc, cd)

	# Sculpted medieval pointed shadow-ranger hood wrapping head + neck/shoulders with overhanging brow peak!
	# Character-space coordinates (ranger height=1.83m: neck~1.54, face~1.69, skull crown~1.83, +Z forward)
	var rings := [
		{"y": 1.485, "z_c": -0.015, "rx": 0.175, "rz": 0.160, "ang_open": 0.58, "shade": 0.72}, # Shoulder cowl rim
		{"y": 1.565, "z_c": -0.010, "rx": 0.148, "rz": 0.148, "ang_open": 0.72, "shade": 0.82}, # Neck fold
		{"y": 1.665, "z_c":  0.002, "rx": 0.136, "rz": 0.156, "ang_open": 0.88, "shade": 0.92}, # Cheek/jaw drape
		{"y": 1.765, "z_c":  0.006, "rx": 0.134, "rz": 0.168, "ang_open": 0.84, "shade": 1.00}, # Brow/temple arch
		{"y": 1.845, "z_c": -0.008, "rx": 0.105, "rz": 0.176, "ang_open": 0.28, "shade": 1.08}, # Crown overhang peak
	]
	var segs := 14
	for r in range(rings.size() - 1):
		var r0: Dictionary = rings[r]
		var r1: Dictionary = rings[r + 1]
		var s0: float = float(r0["shade"])
		var s1: float = float(r1["shade"])
		var o0: float = float(r0["ang_open"])
		var o1: float = float(r1["ang_open"])
		for si in range(segs):
			var u0 := float(si) / float(segs)
			var u1 := float(si + 1) / float(segs)
			var a0 := lerpf(o0, TAU - o0, u0)
			var a1 := lerpf(o0, TAU - o0, u1)
			var b0 := lerpf(o1, TAU - o1, u0)
			var b1 := lerpf(o1, TAU - o1, u1)
			var p00 := Vector3(sin(a0) * float(r0["rx"]), float(r0["y"]), float(r0["z_c"]) + cos(a0) * float(r0["rz"]))
			var p01 := Vector3(sin(a1) * float(r0["rx"]), float(r0["y"]), float(r0["z_c"]) + cos(a1) * float(r0["rz"]))
			var p10 := Vector3(sin(b0) * float(r1["rx"]), float(r1["y"]), float(r1["z_c"]) + cos(b0) * float(r1["rz"]))
			var p11 := Vector3(sin(b1) * float(r1["rx"]), float(r1["y"]), float(r1["z_c"]) + cos(b1) * float(r1["rz"]))
			add_quad.call(p00, p01, p11, p10, Color(s0, s0, s0), Color(s0, s0, s0), Color(s1, s1, s1), Color(s1, s1, s1))

	# Cap the top crown smoothly & pull the rear into an unmistakable pointed medieval ranger hood tail!
	var rtop: Dictionary = rings[rings.size() - 1]
	var o_top: float = float(rtop["ang_open"])
	var apex := Vector3(0.0, 1.882, -0.035)
	var tail_tip := Vector3(0.0, 1.785, -0.275)
	var front_peak := Vector3(0.0, 1.855, 0.178)
	var c_top := Color(1.08, 1.08, 1.08)
	var c_apex := Color(1.14, 1.14, 1.14)
	var c_tail := Color(0.84, 0.84, 0.84)
	for si in range(segs):
		var u0 := float(si) / float(segs)
		var u1 := float(si + 1) / float(segs)
		var b0 := lerpf(o_top, TAU - o_top, u0)
		var b1 := lerpf(o_top, TAU - o_top, u1)
		var p0 := Vector3(sin(b0) * float(rtop["rx"]), float(rtop["y"]), float(rtop["z_c"]) + cos(b0) * float(rtop["rz"]))
		var p1 := Vector3(sin(b1) * float(rtop["rx"]), float(rtop["y"]), float(rtop["z_c"]) + cos(b1) * float(rtop["rz"]))
		if absf(u0 - 0.5) < 0.22 or absf(u1 - 0.5) < 0.22:
			add_tri.call(p0, p1, tail_tip, c_top, c_top, c_tail)
			add_tri.call(p0, tail_tip, apex, c_top, c_tail, c_apex)
			add_tri.call(tail_tip, p1, apex, c_tail, c_top, c_apex)
		else:
			add_tri.call(p0, p1, apex, c_top, c_top, c_apex)
	# Overhanging pointed front brow peak
	var pl_front := Vector3(sin(o_top) * float(rtop["rx"]), float(rtop["y"]), float(rtop["z_c"]) + cos(o_top) * float(rtop["rz"]))
	var pr_front := Vector3(sin(TAU - o_top) * float(rtop["rx"]), float(rtop["y"]), float(rtop["z_c"]) + cos(TAU - o_top) * float(rtop["rz"]))
	add_tri.call(pr_front, pl_front, front_peak, c_top, c_top, c_apex)
	add_tri.call(pl_front, apex, front_peak, c_top, c_apex, c_apex)
	add_tri.call(apex, pr_front, front_peak, c_apex, c_top, c_apex)

	st.generate_normals()
	_black_hood_mesh = st.commit()
	return _black_hood_mesh

func _build_black_hood() -> void:
	if not _is_vanguard or head_attach == null or not is_instance_valid(head_attach) or skeleton == null or _b_head < 0:
		return
	black_hood_node = Node3D.new()
	black_hood_node.name = "BlackRangerHood"
	var sk_xf := Transform3D.IDENTITY
	var cur: Node = skeleton
	while cur != null and cur != self:
		if cur is Node3D:
			sk_xf = (cur as Node3D).transform * sk_xf
		cur = cur.get_parent()
	var bone_xf := sk_xf * skeleton.get_bone_global_rest(_b_head)
	black_hood_node.transform = bone_xf.affine_inverse()
	var mi := MeshInstance3D.new()
	mi.mesh = _get_black_hood_mesh()
	mi.material_override = _get_black_hood_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 1.2
	black_hood_node.add_child(mi)
	head_attach.add_child(black_hood_node)

static func _get_team_cloak_mesh() -> ArrayMesh:
	if _team_cloak_mesh != null:
		return _team_cloak_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add_quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u0: float, v0: float, u1: float, v1: float, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
		st.set_color(ca); st.set_uv(Vector2(u0, v0)); st.add_vertex(a)
		st.set_color(cb); st.set_uv(Vector2(u1, v0)); st.add_vertex(b)
		st.set_color(cc); st.set_uv(Vector2(u1, v1)); st.add_vertex(c)
		st.set_color(ca); st.set_uv(Vector2(u0, v0)); st.add_vertex(a)
		st.set_color(cc); st.set_uv(Vector2(u1, v1)); st.add_vertex(c)
		st.set_color(cd); st.set_uv(Vector2(u0, v1)); st.add_vertex(d)
	# 1. Pleated, gravity-draped Skyrim Hold-Guard back cloak (hangs naturally close to armor with cloth folds & weathered hem!)
	var rows := [
		{"y": 1.46, "z": -0.145, "hw": 0.205, "curve": 0.055, "pleat": 0.005, "v": 0.00, "shade": 1.02},
		{"y": 1.24, "z": -0.168, "hw": 0.218, "curve": 0.048, "pleat": 0.015, "v": 0.30, "shade": 0.96},
		{"y": 0.98, "z": -0.186, "hw": 0.232, "curve": 0.040, "pleat": 0.020, "v": 0.65, "shade": 0.86},
		{"y": 0.72, "z": -0.202, "hw": 0.246, "curve": 0.032, "pleat": 0.024, "v": 1.00, "shade": 0.68},
	]
	var cols := 6
	for r in range(rows.size() - 1):
		var r0: Dictionary = rows[r]
		var r1: Dictionary = rows[r + 1]
		for ci in range(cols):
			var t0 := float(ci) / float(cols)
			var t1 := float(ci + 1) / float(cols)
			var e0 := absf(t0 * 2.0 - 1.0)
			var e1 := absf(t1 * 2.0 - 1.0)
			var x00 := lerpf(-float(r0["hw"]), float(r0["hw"]), t0)
			var x01 := lerpf(-float(r0["hw"]), float(r0["hw"]), t1)
			var x10 := lerpf(-float(r1["hw"]), float(r1["hw"]), t0)
			var x11 := lerpf(-float(r1["hw"]), float(r1["hw"]), t1)
			# Wrap edges gently forward (+Z) around back & carve 3 vertical medieval wool drapery folds!
			var z00 := float(r0["z"]) + e0 * e0 * float(r0["curve"]) + cos(t0 * 3.0 * PI) * float(r0["pleat"])
			var z01 := float(r0["z"]) + e1 * e1 * float(r0["curve"]) + cos(t1 * 3.0 * PI) * float(r0["pleat"])
			var z10 := float(r1["z"]) + e0 * e0 * float(r1["curve"]) + cos(t0 * 3.0 * PI) * float(r1["pleat"])
			var z11 := float(r1["z"]) + e1 * e1 * float(r1["curve"]) + cos(t1 * 3.0 * PI) * float(r1["pleat"])
			var f0 := 0.90 + 0.14 * cos(t0 * 3.0 * PI)
			var f1 := 0.90 + 0.14 * cos(t1 * 3.0 * PI)
			var s0: float = float(r0["shade"])
			var s1: float = float(r1["shade"])
			add_quad.call(
				Vector3(x00, float(r0["y"]), z00),
				Vector3(x01, float(r0["y"]), z01),
				Vector3(x11, float(r1["y"]), z11),
				Vector3(x10, float(r1["y"]), z10),
				t0, float(r0["v"]), t1, float(r1["v"]),
				Color(s0 * f0, s0 * f0, s0 * f0), Color(s0 * f1, s0 * f1, s0 * f1),
				Color(s1 * f1, s1 * f1, s1 * f1), Color(s1 * f0, s1 * f0, s1 * f0)
			)
	# 2. Paired shoulder mantle & front chest heraldic tabard straps (unmistakable Blue vs Red from straight ahead!)
	var c_top := Color(0.98, 0.98, 0.98)
	var c_mid := Color(0.90, 0.90, 0.90)
	var c_bot := Color(0.74, 0.74, 0.74)
	for sgn: float in [-1.0, 1.0]:
		var xi: float = sgn * 0.105
		var xo: float = sgn * 0.210
		add_quad.call(
			Vector3(xi, 1.465, -0.140), Vector3(xo, 1.455, -0.115),
			Vector3(xo, 1.500,  0.010), Vector3(xi, 1.510,  0.010),
			0.0, 0.0, 0.35, 0.25, c_mid, c_mid, c_top, c_top
		)
		add_quad.call(
			Vector3(xi, 1.510,  0.010), Vector3(xo, 1.500,  0.010),
			Vector3(xo, 1.420,  0.155), Vector3(xi, 1.430,  0.155),
			0.0, 0.25, 0.35, 0.50, c_top, c_top, c_mid, c_mid
		)
		add_quad.call(
			Vector3(xi, 1.430,  0.155), Vector3(xo, 1.420,  0.155),
			Vector3(xo * 0.88, 1.135, 0.175), Vector3(xi * 0.92, 1.135, 0.175),
			0.0, 0.50, 0.35, 1.00, c_mid, c_mid, c_bot, c_bot
		)
	st.generate_normals()
	_team_cloak_mesh = st.commit()
	return _team_cloak_mesh

func _build_team_cloak() -> void:
	if not _is_vanguard or torso_attach == null or not is_instance_valid(torso_attach) or skeleton == null or _b_spine < 0:
		return
	team_cloak_node = Node3D.new()
	team_cloak_node.name = "TeamHeraldicCloak"
	var sk_xf := Transform3D.IDENTITY
	var cur: Node = skeleton
	while cur != null and cur != self:
		if cur is Node3D:
			sk_xf = (cur as Node3D).transform * sk_xf
		cur = cur.get_parent()
	var bone_xf := sk_xf * skeleton.get_bone_global_rest(_b_spine)
	team_cloak_node.transform = bone_xf.affine_inverse()
	var mi := MeshInstance3D.new()
	mi.mesh = _get_team_cloak_mesh()
	mi.material_override = _get_team_cloak_mat(enemy_team, black_hooded_sniper)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 1.2
	team_cloak_node.add_child(mi)
	torso_attach.add_child(team_cloak_node)

func _get_shared_quiver_meshes() -> Dictionary:
	if _quiver_cache.has("body"):
		return _quiver_cache
	# Merge the 25-node quiver (leather tube + 3 brass bands + 7 arrows + 14 fletch fins)
	# into 1 shared 4-surface ArrayMesh -> cuts 25 draw calls per archer down to 1 single node!
	var st_leather := SurfaceTool.new(); st_leather.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_brass := SurfaceTool.new(); st_brass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wood := SurfaceTool.new(); st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_fletch := SurfaceTool.new(); st_fletch.begin(Mesh.PRIMITIVE_TRIANGLES)

	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.064; cyl.bottom_radius = 0.045; cyl.height = 0.52; cyl.radial_segments = 10
	st_leather.append_from(cyl, 0, Transform3D.IDENTITY)

	for by: float in [-0.17, 0.06, 0.22]:
		var bc := CylinderMesh.new()
		var br := lerpf(0.047, 0.066, (by + 0.26) / 0.52) + 0.004
		bc.top_radius = br; bc.bottom_radius = br; bc.height = 0.025; bc.radial_segments = 10
		st_brass.append_from(bc, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, by, 0.0)))

	var shaft_m := CylinderMesh.new()
	shaft_m.top_radius = 0.0042; shaft_m.bottom_radius = 0.0042; shaft_m.height = 0.22; shaft_m.radial_segments = 5
	var fletch_m := BoxMesh.new()
	fletch_m.size = Vector3(0.032, 0.095, 0.003)
	var slots := [
		Vector2(0.0, 0.0), Vector2(0.026, 0.012), Vector2(-0.024, 0.015),
		Vector2(0.018, -0.022), Vector2(-0.020, -0.018), Vector2(0.030, -0.008), Vector2(-0.006, 0.028),
	]
	for idx in range(slots.size()):
		var sl: Vector2 = slots[idx]
		var axf := Transform3D(Basis.from_euler(Vector3(sl.y * 2.2, float(idx) * 0.9, -sl.x * 2.2)), Vector3(sl.x, 0.28 + float(idx % 3) * 0.018, sl.y))
		st_wood.append_from(shaft_m, 0, axf)
		for fin_rot: float in [0.0, PI * 0.5]:
			var fxf := axf * Transform3D(Basis.from_euler(Vector3(0.0, fin_rot, 0.0)), Vector3(0.0, 0.065, 0.0))
			st_fletch.append_from(fletch_m, 0, fxf)

	var combined := ArrayMesh.new()
	st_leather.commit(combined)
	st_brass.commit(combined)
	st_wood.commit(combined)
	st_fletch.commit(combined)
	combined.surface_set_material(0, pbr_ref.mats["Mat_Leather"])
	combined.surface_set_material(1, pbr_ref.mats["Mat_BrassTrim"])
	combined.surface_set_material(2, pbr_ref.mats["Mat_YewWood"])
	var fletch_red := StandardMaterial3D.new()
	fletch_red.albedo_color = Color(0.56, 0.16, 0.12)
	fletch_red.roughness = 0.88
	combined.surface_set_material(3, fletch_red)
	_quiver_cache["body"] = combined
	return _quiver_cache

func _apply_static_ai_grip() -> void:
	# Apply natural closed-fist grip ONCE to the 30 finger bones so 22-bone AI AnimationTree never wastes CPU on fingers!
	if skeleton == null:
		return
	var curl_q := Quaternion.from_euler(Vector3(0.72, 0.0, 0.0))
	var thumb_q := Quaternion.from_euler(Vector3(0.32, 0.0, 0.25))
	for bi in _r_finger_bones:
		skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_rest(bi).basis.get_rotation_quaternion() * curl_q).normalized())
	for bi in _l_finger_bones:
		skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_rest(bi).basis.get_rotation_quaternion() * curl_q).normalized())
	for bi in _r_thumb_bones:
		skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_rest(bi).basis.get_rotation_quaternion() * thumb_q).normalized())
	for bi in _l_thumb_bones:
		skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_rest(bi).basis.get_rotation_quaternion() * thumb_q).normalized())

func _record_hero_class_mat(mname: String, mat: Material) -> void:
	if "clothcowl" in mname:
		_hero_class_mats["LOD_ClothCowl"] = mat
	elif "gambeson" in mname:
		_hero_class_mats["LOD_Gambeson"] = mat
	elif "lamellar" in mname:
		_hero_class_mats["LOD_Lamellar"] = mat
	elif "steel" in mname or "cuirass" in mname or "pauldron" in mname or "vambrace" in mname or "greave" in mname:
		if not _hero_class_mats.has("LOD_Steel"):
			_hero_class_mats["LOD_Steel"] = mat
	elif "leather" in mname or "belt" in mname or "boot" in mname or "tasset" in mname or "vest" in mname or "bracer" in mname or "battleglove" in mname:
		if not _hero_class_mats.has("LOD_Leather"):
			_hero_class_mats["LOD_Leather"] = mat
	elif "trouser" in mname:
		_hero_class_mats["LOD_Trousers"] = mat
	elif "hair" in mname:
		_hero_class_mats["LOD_Hair"] = mat
	elif "eye" in mname and "brow" not in mname and "lash" not in mname:
		_hero_class_mats["LOD_Eyes"] = mat
	elif "skin" in mname or "nord_body" in mname:
		_hero_class_mats["LOD_Skin"] = mat

func _get_lod_fur_mat() -> StandardMaterial3D:
	var fkey := "lod_fur_black" if black_hooded_sniper else "lod_fur"
	if _team_cloak_mats.has(fkey):
		return _team_cloak_mats[fkey] as StandardMaterial3D
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.10, 0.105, 0.12) if black_hooded_sniper else Color(0.24, 0.19, 0.14)
	fm.roughness = 0.94
	fm.metallic = 0.0
	fm.normal_enabled = true
	fm.normal_texture = preload("res://assets/textures/archer_leather_normal.jpg")
	fm.normal_scale = 1.2
	_team_cloak_mats[fkey] = fm
	return fm

func _load_lod_resource(sk: String, lod_tag: String) -> Dictionary:
	var key := "%s|%s" % [sk, lod_tag]
	if _lod_cache.has(key):
		return _lod_cache[key] as Dictionary
	var path := "res://assets/nord52/%s_%s.glb" % [sk, lod_tag]
	if not ResourceLoader.exists(path):
		_lod_cache[key] = {}
		return {}
	var ps := load(path) as PackedScene
	if ps == null:
		_lod_cache[key] = {}
		return {}
	var inst := ps.instantiate()
	var mi := _find_type(inst, MeshInstance3D) as MeshInstance3D
	var res := {}
	if mi != null and mi.mesh != null:
		res = {
			"mesh": mi.mesh,
			"skin": mi.skin,
			"xf": mi.transform,
		}
	inst.free()
	_lod_cache[key] = res
	return res

func _get_lod2_baked_mat() -> StandardMaterial3D:
	var bkey := "lod2_baked_black" if black_hooded_sniper else "lod2_baked"
	if _team_cloak_mats.has(bkey):
		return _team_cloak_mats[bkey] as StandardMaterial3D
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.albedo_color = Color(0.30, 0.31, 0.35) if black_hooded_sniper else Color.WHITE
	bm.roughness = 0.80
	bm.metallic = 0.06
	bm.metallic_specular = 0.28
	_team_cloak_mats[bkey] = bm
	return bm

func _get_lod1_fast_face_mat(sname: String) -> Material:
	# Lightweight non-SSS / non-clearcoat textured face & eye materials for LOD1 so mid-range warriors
	# retain 100% crisp 2K facial textures & eyes WITHOUT triggering expensive full-screen SSS blur!
	var bkey := "lod1_fast|%s|%s" % [skin_key, sname]
	if _team_cloak_mats.has(bkey):
		return _team_cloak_mats[bkey] as Material
	var src := _hero_class_mats.get(sname, null) as StandardMaterial3D
	if src == null:
		return null
	var m := StandardMaterial3D.new()
	m.albedo_color = src.albedo_color
	m.albedo_texture = src.albedo_texture
	m.metallic = 0.0
	if sname == "LOD_Eyes":
		m.roughness = 0.08
		m.metallic_specular = 0.80
		if src.albedo_texture != null:
			m.emission_enabled = true
			m.emission_texture = src.albedo_texture
			m.emission_energy_multiplier = 0.10
	else:
		m.roughness = 0.72
		m.metallic_specular = 0.24
	_team_cloak_mats[bkey] = m
	return m

func _build_lod_instance(lod_tag: String) -> MeshInstance3D:
	var data := _load_lod_resource(skin_key, lod_tag)
	if data.is_empty():
		return null
	var mi := MeshInstance3D.new()
	mi.name = "%s_%s" % [skin_key, lod_tag]
	mi.mesh = data["mesh"] as Mesh
	if data["skin"] != null:
		mi.skin = data["skin"] as Skin
	mi.transform = data["xf"] as Transform3D
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2.0
	mi.visible = false
	skeleton.add_child(mi)
	mi.skeleton = NodePath("..")
	var fallback_m: Material = _hero_class_mats.get("LOD_Leather", _get_lod_fur_mat())
	for s in range(mi.mesh.get_surface_count()):
		var sm := mi.mesh.surface_get_material(s)
		var sname := sm.resource_name if sm != null else ""
		var chosen: Material = null
		if sname == "LOD2_Baked":
			chosen = _get_lod2_baked_mat()
		elif sname == "LOD_Fur":
			chosen = _get_lod_fur_mat()
		elif sname == "LOD_Skin" or sname == "LOD_Eyes":
			chosen = _get_lod1_fast_face_mat(sname)
			if chosen == null and _hero_class_mats.has(sname):
				chosen = _hero_class_mats[sname] as Material
		elif _hero_class_mats.has(sname):
			chosen = _hero_class_mats[sname] as Material
		else:
			chosen = fallback_m
		mi.set_surface_override_material(s, chosen)
	return mi

func _attach_skinned_lods() -> void:
	_lod1_mi = _build_lod_instance("lod1")
	_lod2_mi = _build_lod_instance("lod2")
	_cur_lod_tier = 0

func set_lod_tier(tier: int) -> void:
	if not is_battlefield_ai or (_lod1_mi == null and _lod2_mi == null):
		return
	var clamped := clampi(tier, 0, 2)
	if clamped == 2 and _lod2_mi == null:
		clamped = 1 if _lod1_mi != null else 0
	elif clamped == 1 and _lod1_mi == null:
		clamped = 0
	if clamped == _cur_lod_tier:
		return
	_cur_lod_tier = clamped
	var show_hero := (clamped == 0)
	for hm in _lod0_meshes:
		if is_instance_valid(hm):
			hm.visible = show_hero
	if _lod1_mi and is_instance_valid(_lod1_mi):
		_lod1_mi.visible = (clamped == 1)
	if _lod2_mi and is_instance_valid(_lod2_mi):
		_lod2_mi.visible = (clamped == 2)

func set_shadow_casting(enabled: bool) -> void:
	var mode_sh := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for smi in _shadow_casters:
		if is_instance_valid(smi):
			smi.cast_shadow = mode_sh

func _build_back_quiver() -> void:
	quiver_node = Node3D.new()
	quiver_node.name = "HeroQuiver"
	quiver_node.position = Vector3(-0.16, 1.30, -0.22)
	quiver_node.rotation = Vector3(0.14, 0.0, 0.34)
	add_child(quiver_node)
	var qmi := MeshInstance3D.new()
	qmi.mesh = _get_shared_quiver_meshes()["body"] as ArrayMesh
	qmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_battlefield_ai:
		qmi.visibility_range_end = 18.0
	quiver_node.add_child(qmi)

func can_use_shield() -> bool:
	return (not dead) and weapon_stance == "shield" and shield_hp > 0.0

func set_weapon_stance(st: String) -> void:
	weapon_stance = st
	if shield_node:
		shield_node.visible = can_use_shield()
	if sword_node:
		sword_node.visible = (st == "shield" or st == "sword_only")
	if soldier_bow:
		soldier_bow.visible = (st == "bow")
	if quiver_node:
		quiver_node.visible = (st == "bow")
	if not can_use_shield():
		raising_shield = false
	if st != "bow":
		_bow_drawing = false
		_bow_charge = 0.0

func trigger_jump() -> void:
	if dead or not on_ground:
		return
	if motion:
		if takeoff > 0 or recovery > 0: return
		takeoff = .20
		jump_phase = "jump_take"
		return
	if external_physics:
		jump_launch_pending = true
	else:
		vel_y = 7.4
	on_ground = false

func trigger_instant_jump(launch_vy := 6.5) -> void:
	# Instant frame-1 Skyrim 1P/player jump (zero 200ms 3P crouch windup latency while staying M1 grounding compliant!)
	if dead:
		return
	on_ground = false
	_was_ground_ext = false
	_air_grace_t = 0.2
	takeoff = 0.0
	recovery = 0.0
	jump_launch_pending = false
	vel_y = launch_vy
	jump_phase = "jump_air"

func snap_grounded_state() -> void:
	vel_y = 0.0
	on_ground = true
	_was_ground_ext = true
	_air_grace_t = 0.0
	takeoff = 0.0
	recovery = 0.0
	land_dip = 0.0
	jump_launch_pending = false
	jump_phase = "ground"

func sync_external_ground(now_floor: bool, pre_vy: float, dt: float, is_climbing := false) -> void:
	# Decouples physical grounding ("exit jump_air") from landing cushion intensity ("jump_land").
	# Safe across spawns, micro-drops, stairs, ladder crests, teleports, restarts, and distant 30Hz LOD!
	on_ground = now_floor
	if is_climbing:
		_air_grace_t = 0.0
		takeoff = 0.0
		recovery = 0.0
		jump_phase = "ground"
		_was_ground_ext = true
		return
	if now_floor:
		_air_grace_t = 0.0
		if jump_phase == "jump_air":
			if absf(pre_vy) >= 2.6:
				notify_landed(absf(pre_vy))
			else:
				vel_y = 0.0
				recovery = 0.0
				land_dip = 0.0
				jump_phase = "ground"
		elif not _was_ground_ext and takeoff <= 0.0 and absf(pre_vy) >= 3.2:
			notify_landed(absf(pre_vy))
		elif jump_phase == "jump_take" and takeoff <= 0.0 and not jump_launch_pending:
			jump_phase = "ground"
	else:
		if takeoff <= 0.0:
			_air_grace_t += dt
			# Enter jump_air immediately on real upward launch or fast drop; tolerate <0.14s micro floor seams!
			if jump_phase == "jump_take" or vel_y > 1.0 or vel_y < -2.6 or _air_grace_t >= 0.14:
				jump_phase = "jump_air"
	_was_ground_ext = now_floor

func notify_landed(impact_speed: float) -> void:
	vel_y = 0.0
	on_ground = true
	_was_ground_ext = true
	_air_grace_t = 0.0
	land_dip = clampf(impact_speed * 0.025, 0.05, 0.22)
	if motion:
		if impact_speed >= 2.2:
			jump_phase = "jump_land"
			recovery = .28
		else:
			jump_phase = "ground"
			recovery = 0.0

func trigger_slash(heavy := false, sprinting := false) -> void:
	if dead or weapon_stance == "bow":
		return
	_combo_idx += 1
	if motion:
		if heavy:
			motion.play_once("chop_heavy", 1.02)
		elif sprinting and anim_player and anim_player.has_animation("sprint_slash"):
			motion.play_once("sprint_slash", 1.08)
		else:
			var step_i := (_combo_idx - 1) % 3
			var c_name := "swing_a" if step_i == 0 else ("swing_b" if step_i == 1 else "swing_c")
			motion.play_once(c_name, 1.08)
		return
	var clip := "slash_heavy" if heavy else ("slash_b" if _combo_idx % 2 == 0 else "slash_a")
	_play_one_shot(clip, 1.15 if heavy else 1.32, 0.06)

func trigger_action_clip(tp_clip: String, rate := 1.0) -> void:
	if dead or tp_clip == "":
		return
	if motion:
		motion.play_once(tp_clip, rate)
		return
	_play_one_shot("slash_heavy" if tp_clip == "chop_heavy" else "slash_a", rate, 0.05)

func cancel_active_motion() -> void:
	if motion:
		motion.reset()

func trigger_shield_bash() -> void:
	if not can_use_shield():
		return
	if motion: motion.play_once("bash")
	_bash_anim_t = _bash_anim_dur
	_impact_recoil = 0.20

func trigger_parry_recoil() -> void:
	if dead:
		return
	if motion:
		motion.play_once("parry_recoil", 0.96)
		return
	_play_one_shot("hit_head", 1.0, 0.04)

func trigger_stagger(is_head := false) -> void:
	if dead:
		return
	if motion:
		motion.play_once("reel")
		return
	_play_one_shot("hit_head" if is_head else "hit_chest", 1.25, 0.05)

func set_bow_draw(is_drawing: bool, charge: float) -> void:
	_bow_drawing = is_drawing
	_bow_charge = clampf(charge, 0.0, 1.0)
	if is_drawing:
		_bow_nock_t = maxf(_bow_nock_t, 0.45)

func trigger_bow_release() -> void:
	_bow_drawing = false
	_bow_charge = 0.0
	_bow_release_t = 1.0
	_bow_nock_t = 0.0
	_impact_recoil = maxf(_impact_recoil, 0.14)
	_impact_lean = 0.06
	_impact_side = 0.04
	if motion and anim_player and anim_player.has_animation("bow_release"):
		motion.play_once("bow_release", 1.05)

func set_fire_arrows_enabled(enabled: bool) -> void:
	fire_arrows_enabled = enabled
	if bow_tip_flame and is_instance_valid(bow_tip_flame):
		bow_tip_flame.visible = enabled

func clear_arrows() -> void:
	burn_timer = 0.0
	burn_tick = 0.0
	body_burning = false
	if burn_rig and is_instance_valid(burn_rig):
		burn_rig.visible = false
	for a in stuck_shield_arrows:
		if is_instance_valid(a):
			detach_materials(a)
			a.queue_free()
	stuck_shield_arrows.clear()
	for a in stuck_body_arrows:
		if is_instance_valid(a):
			detach_materials(a)
			a.queue_free()
	stuck_body_arrows.clear()

func reset_full() -> void:
	dead = false
	downed_pose = false
	shield_arrow_dmg_mul = 1.0
	shield_block_dot_override = -2.0
	skip_stuck_marks = false
	skip_burn_vfx = false
	takeoff = 0.0
	recovery = 0.0
	jump_phase = "ground"
	if motion: motion.reset()
	hp = max_hp
	shield_hp = max_shield_hp
	feet_pos = Vector3.ZERO
	position = Vector3.ZERO
	vel_y = 0.0
	on_ground = true
	land_dip = 0.0
	_one_shot_rem = 0.0
	_bash_anim_t = 0.0
	_impact_recoil = 0.0
	_impact_side = 0.0
	_impact_lean = 0.0
	_smooth_block = 0.0
	_smooth_draw = 0.0
	_bow_charge = 0.0
	_bow_drawing = false
	_bow_release_t = 0.0
	_bow_nock_t = 1.0
	_aim_correction = Quaternion.IDENTITY
	gait_scale = 1.0
	burn_timer = 0.0
	burn_tick = 0.0
	body_burning = false
	if burn_rig and is_instance_valid(burn_rig):
		burn_rig.visible = false
	if model_root:
		model_root.rotation = Vector3.ZERO
		model_root.position.x = 0.0
		model_root.position.z = 0.0
	clear_arrows()
	set_weapon_stance(weapon_stance)
	_play_base("idle_shield" if weapon_stance == "shield" else "idle_combat", 1.0, 0.05)

func receive_arrow_hit(vel: Vector3, world_pos: Vector3, raw_dmg: float, is_head: bool, arrow_ps: PackedScene, part := "Spine01", surface := Vector3.INF, is_fire := false, preserve_swing := false) -> Dictionary:
	if dead:
		return {"blocked": false, "dmg": 0.0, "fire_dmg": 0.0, "ignited": false, "front_dot": 0.0}
	var u_fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y)).normalized()
	var flat_inc := Vector3(-vel.x, 0.0, -vel.z)
	var inc_dir := flat_inc.normalized() if flat_inc.length_squared() > 0.001 else u_fwd
	var front_dot := u_fwd.dot(inc_dir)
	var min_dot := shield_block_dot_override if shield_block_dot_override > -1.5 else (0.24 if raising_shield else 0.42)
	var is_frontal := front_dot >= min_dot
	var sh_ready := (weapon_stance == "shield" and shield_hp > 0.0 and shield_node != null and shield_node.visible)

	# Strict Directional Shield Check: FRONTAL raised shield blocks & bristles with arrows; SIDE/REAR = 0% block!
	var blocked := false
	var stick_pt := surface
	var storm_ai := is_battlefield_ai and GameSettings.is_arrow_storm()
	if is_frontal and sh_ready and raising_shield:
		if surface.is_finite():
			blocked = (not is_head) or (randf() < 0.30)
		elif storm_ai and (not is_head) and front_dot >= 0.24 and randf() < 0.88:
			# Mount & Blade Bannerlord Arrow-Storm shield canopy: raised shields actively intercept plunging
			# wall arrows across the frontal cone so advancing shields visibly turn into arrow porcupines!
			blocked = true
			var loc := shield_node.to_local(world_pos)
			var r2d := Vector2(loc.x, loc.y)
			if r2d.length() > 0.31:
				r2d = r2d.normalized() * randf_range(0.10, 0.31)
			elif r2d.length() < 0.03:
				r2d = Vector2(randf_range(-0.24, 0.24), randf_range(-0.24, 0.24))
			stick_pt = Vector3(r2d.x, r2d.y, 0.0)

	if blocked:
		var sh_cost := (raw_dmg * 0.42 + (14.0 if is_fire else 0.0)) * shield_arrow_dmg_mul
		shield_hp = maxf(0.0, shield_hp - sh_cost)
		_impact_recoil = 0.28
		_impact_lean = 0.13
		_impact_side = randf_range(-0.18, 0.18)
		var mit_dmg := roundf(raw_dmg * (0.08 if storm_ai else 0.16))
		var fire_singe := (2.0 if storm_ai else 6.0) if is_fire else 0.0
		var min_hp := 0.0 if allow_lethal else 1.0
		hp = maxf(min_hp, hp - (mit_dmg + fire_singe))
		var did_ignite := is_fire and ((not storm_ai) or shield_hp <= 25.0)
		if did_ignite:
			burn_timer = maxf(burn_timer, 1.8)
		if arrow_ps and shield_node and not skip_stuck_marks and stick_pt.is_finite():
			place_shield_mark(stick_pt, arrow_ps, is_fire)
		if shield_hp <= 0.0 and shield_node:
			shield_node.visible = false
		return {"blocked": true, "dmg": mit_dmg, "fire_dmg": fire_singe, "ignited": did_ignite, "front_dot": front_dot}
	else:
		var mult := 2.2 if is_head else 1.0
		var phys_dmg := roundf(raw_dmg * mult)
		var fire_burst := 18.0 if is_fire else 0.0
		var final_dmg := phys_dmg + fire_burst
		var min_hp2 := 0.0 if (allow_lethal or not is_fire) else 1.0
		hp = maxf(min_hp2, hp - final_dmg)
		if is_fire:
			burn_timer = maxf(burn_timer, 5.0)
			burn_dps = 12.0
			body_burning = true
		if not preserve_swing:
			trigger_stagger(is_head)
		_impact_recoil = 0.275
		_impact_lean = 0.085 if preserve_swing else 0.18
		_impact_side = clampf(-global_basis.x.normalized().dot(vel.normalized()), -0.6, 0.6)
		if arrow_ps and not skip_stuck_marks:
			place_body_mark(part, world_pos, vel.normalized(), arrow_ps, is_fire)
		return {"blocked": false, "dmg": phys_dmg, "fire_dmg": fire_burst, "ignited": is_fire, "front_dot": front_dot}

func _rotate_torso(bone: int, amount: float) -> void:
	if bone < 0:
		return
	# The mocap torso is side-on. Express one skeleton-space swing in each
	# bone's local frame, applying the child first so each gets its share.
	var basis_q := skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion()
	var turn := Quaternion.IDENTITY.slerp(_aim_correction, amount)
	var local := basis_q.inverse() * turn * basis_q
	skeleton.set_bone_pose_rotation(bone, (skeleton.get_bone_pose_rotation(bone) * local).normalized())

func _align_draw(dt: float, pitch: float) -> void:
	if not soldier_bow or not left_sock or not right_sock or _b_rhand < 0 or _b_lhand < 0:
		return
	if _smooth_draw <= 0.35 and absf(_aim_correction.w) >= 0.999999:
		return
	var desired := Quaternion.IDENTITY
	if _smooth_draw > 0.35:
		var bow := skeleton.get_bone_global_pose(_b_lhand) * left_sock.transform * soldier_bow.transform
		var grip := skeleton.get_bone_global_pose(_b_rhand) * right_sock.transform
		var axis := (bow * SoldierBow.SHELF_PT - grip.origin).normalized()
		var target := (skeleton.global_basis.inverse() * global_basis * Vector3(0,sin(pitch),cos(pitch))).normalized()
		if axis.length_squared() > 0.9:
			var turn := Quaternion(axis, target)
			var limit := minf(1.0, 0.85 / maxf(0.001, turn.get_angle()))
			desired = Quaternion.IDENTITY.slerp(turn, limit * smoothstep(0.35, 0.86, _smooth_draw))
	_aim_correction = _aim_correction.slerp(desired, 1.0 - exp(-dt * 25.0)).normalized()
	if absf(_aim_correction.w) < 0.999999:
		_rotate_torso(_b_spine2, 0.23)
		_rotate_torso(_b_spine, 0.37)
		_rotate_torso(_b_spine0, 0.40)

func step(dt: float, move_mode: String, target_yaw: float, aim_pitch := 0.0) -> void:
	if dead:
		return
	_anim_time += dt
	_move_mode = move_mode

	if takeoff > 0:
		takeoff = maxf(0,takeoff-dt)
		if takeoff <= 0:
			if external_physics:
				jump_launch_pending = true
			else:
				vel_y = 5.22
			on_ground = false
			jump_phase = "jump_air"
	elif recovery > 0:
		recovery = maxf(0,recovery-dt)
		if recovery <= 0: jump_phase = "ground"
	if not external_physics:
		# Self-contained vertical jump & gravity physics for CharacterGym!
		if not on_ground:
			vel_y -= 20.5 * dt
			feet_pos.y += vel_y * dt
			if feet_pos.y <= ground_y:
				var imp := absf(vel_y)
				feet_pos.y = ground_y
				notify_landed(imp)
		land_dip = maxf(0.0, land_dip - dt * 1.6)
		position = Vector3(feet_pos.x, feet_pos.y - (0.0 if motion else land_dip * 0.5), feet_pos.z)
	else:
		# Parent CharacterBody3D drives genuine Jolt Physics transform, gravity & ground contact!
		# Hard invariant: never stay stuck in jump_air when physically on_ground or climbing!
		if move_mode == "climb":
			jump_phase = "ground"
			takeoff = 0.0
			recovery = 0.0
			_air_grace_t = 0.0
		elif on_ground and jump_phase == "jump_air":
			jump_phase = "ground"
			recovery = 0.0
		land_dip = maxf(0.0, land_dip - dt * 1.6)
		var target_y := -0.66 if downed_pose else -(0.0 if motion else land_dip * 0.5)
		position = Vector3(0.0, lerpf(position.y, target_y, minf(1.0, dt * 12.0)) if (downed_pose or absf(position.y) > 0.01) else target_y, 0.0)

	# Enforce single shield availability truth + stow all upright weapons while in downed crawl posture!
	if downed_pose:
		raising_shield = false
		if shield_node:
			shield_node.visible = false
		if sword_node:
			sword_node.visible = false
		if soldier_bow:
			soldier_bow.visible = false
	else:
		if not can_use_shield():
			raising_shield = false
		if shield_node:
			shield_node.visible = can_use_shield()
		if sword_node:
			sword_node.visible = (weapon_stance != "bow")
		if soldier_bow:
			soldier_bow.visible = (weapon_stance == "bow")

	# Smooth stance yaw + Skyrim shield-block shoulder twist + bow draw/release/nock follow-through!
	var is_sh_blk := (can_use_shield() and raising_shield)
	_smooth_block = lerpf(_smooth_block, 1.0 if is_sh_blk else 0.0, minf(1.0, dt * 13.0))
	var draw_spd := 11.5 if (_bow_drawing and _bow_charge >= _smooth_draw) else 20.0
	_smooth_draw = lerpf(_smooth_draw, _bow_charge if (weapon_stance == "bow" and _bow_drawing) else 0.0, minf(1.0, dt * draw_spd))
	_bow_release_t = maxf(0.0, _bow_release_t - dt * 3.8)
	_bow_nock_t = minf(1.0, _bow_nock_t + dt * 1.55)
	if _bash_anim_t > 0.0:
		_bash_anim_t = maxf(0.0, _bash_anim_t - dt)

	var stance_twist := 0.0
	if not motion:
		if weapon_stance == "shield":
			stance_twist = lerpf(-0.04, 0.22, _smooth_block)
		elif weapon_stance == "bow":
			# Legacy rig procedural twist (Nord52 real Mixamo mocap already has authentic sideways stance!)
			stance_twist = lerpf(-0.24, -0.52, _smooth_draw) + 0.06 * sin(_bow_release_t * PI)
	facing_yaw = target_yaw
	rotation.y = lerp_angle(rotation.y, target_yaw + stance_twist, minf(1.0, dt * 12.0))

	if motion:
		var state := "resting"
		var speed := 1.0
		if move_mode == "climb":
			state = "climb_ladder"
			speed = 1.05
		elif jump_phase != "ground":
			state = jump_phase
		elif move_mode == "walk":
			state = "walk"
		elif move_mode != "idle":
			state = "jog"
			speed = 1.32 if move_mode == "sprint" else (.89 if is_sh_blk else 1.04)
		if is_battlefield_ai and state in ["jog","walk","climb_ladder"]:
			speed *= gait_scale
		motion.step(dt,state,weapon_stance,_smooth_block,_smooth_draw,speed)
		if weapon_stance == "bow" and skeleton:
			_align_draw(dt, aim_pitch)
		else:
			_aim_correction = Quaternion.IDENTITY
		if _face and _blink>=0:
			var phase:=fmod(_anim_time+1.11,3.91)
			_face.set_blend_shape_value(_blink,smoothstep(0,.065,phase)*(1.-smoothstep(.078,.16,phase)))
		skeleton.force_update_all_bone_transforms()
		if weapon_stance == "bow" and right_sock and soldier_bow:
			var grip := skeleton.global_transform * skeleton.get_bone_global_pose(_b_rhand) * right_sock.transform
			var left := skeleton.global_transform * skeleton.get_bone_global_pose(_b_lhand) * left_sock.transform
			var at := (left * soldier_bow.transform).affine_inverse() * grip.origin
			var show_3p_arr := bow_has_arrow and (_bow_nock_t >= 0.40)
			soldier_bow._apply_string_and_arrow(SoldierBow.BRACE_NOCK.lerp(at, smoothstep(.02,.37,_smooth_draw)), show_3p_arr, _anim_time)
			if bow_tip_flame and is_instance_valid(bow_tip_flame):
				bow_tip_flame.visible = fire_arrows_enabled and show_3p_arr
	else:
		_legacy_step(dt,move_mode,is_sh_blk,aim_pitch)

	# Impact & Recoil Micro-Spring + Clear Downed Kneeling/Slumped 3P Posture
	if downed_pose and model_root:
		model_root.rotation.x = lerpf(model_root.rotation.x, 0.62, minf(1.0, dt * 10.0))
		model_root.rotation.z = lerpf(model_root.rotation.z, 0.14, minf(1.0, dt * 10.0))
	elif _impact_recoil > 0.0:
		_impact_recoil = maxf(0.0, _impact_recoil - dt)
		var rec := sin(minf(1.0, _impact_recoil * 3.5) * PI)
		if model_root:
			model_root.rotation.x = -rec * _impact_lean
			model_root.rotation.z = rec * _impact_side * 0.18
	elif model_root:
		model_root.rotation.x = lerpf(model_root.rotation.x, 0.0, minf(1.0, dt * 10.0))
		model_root.rotation.z = lerpf(model_root.rotation.z, 0.0, minf(1.0, dt * 10.0))

	# Live Burning DoT Damage & Ember Emission!
	if burn_timer > 0.0:
		burn_timer = maxf(0.0, burn_timer - dt)
		burn_tick += dt
		while burn_tick >= 0.5:
			burn_tick -= 0.5
			var min_burn_hp := 0.0 if allow_lethal else 1.0
			hp = maxf(min_burn_hp, hp - roundf(burn_dps * 0.5))
		if burn_rig and is_instance_valid(burn_rig):
			burn_rig.visible = body_burning and (not skip_burn_vfx)
		if fire_fx and not skip_burn_vfx:
			var emb_pos := shield_node.global_position if (not body_burning and shield_node and shield_node.visible) else (global_position + Vector3(0.0, 1.25, 0.0))
			fire_fx.emit_burn_embers(emb_pos)
	elif burn_rig and is_instance_valid(burn_rig):
		body_burning = false
		burn_rig.visible = false

func step_burn_dot_only(dt: float) -> void:
	if dead or burn_timer <= 0.0:
		return
	burn_timer = maxf(0.0, burn_timer - dt)
	burn_tick += dt
	while burn_tick >= 0.5:
		burn_tick -= 0.5
		var min_burn_hp := 0.0 if allow_lethal else 1.0
		hp = maxf(min_burn_hp, hp - roundf(burn_dps * 0.5))
	if burn_timer <= 0.0:
		body_burning = false
		if burn_rig and is_instance_valid(burn_rig):
			burn_rig.visible = false

func _legacy_step(dt: float,move_mode: String,is_sh_blk: bool,aim_pitch: float) -> void:
	# Select clean base locomotion clip
	if not dead:
		if _one_shot_rem > 0.0:
			_one_shot_rem -= dt
		else:
			if weapon_stance == "bow" and move_mode == "idle":
				if anim_player and anim_player.has_animation("bow_draw"):
					if _current_base != "bow_draw" or anim_player.current_animation != "bow_draw":
						_current_base = "bow_draw"
						anim_player.speed_scale = 0.0
						anim_player.play("bow_draw", 0.0)
					var cl := anim_player.get_animation("bow_draw").length
					anim_player.seek(lerpf(0.02, cl * 0.70, _smooth_draw), true)
			elif move_mode == "walk":
				_play_base("jog", 0.68, 0.16)
			elif move_mode == "run":
				_play_base("jog" if is_sh_blk else "sprint", 1.15 if is_sh_blk else 0.96, 0.16)
			elif move_mode == "sprint":
				_play_base("sprint", 1.14, 0.14)
			else:
				_play_base("idle_shield" if weapon_stance == "shield" else "idle_combat", 0.95, 0.18)

	if anim_player and not (weapon_stance == "bow" and move_mode == "idle" and _one_shot_rem <= 0.0):
		anim_player.advance(dt)

	# Apply Skyrim Procedural Upper-Body & Leg Polish (ZERO chicken-wing, ZERO crouch-hunch, ZERO hand clipping!)
	if not dead and skeleton and is_inside_tree():
		_apply_skyrim_pose_polish(dt, aim_pitch)

func _apply_skyrim_pose_polish(_dt: float, aim_pitch: float) -> void:
	# 1. Spine posture: upright noble bearing + slight forward lean when blocking or sprinting!
	if _b_spine >= 0:
		var q_sp := skeleton.get_bone_pose_rotation(_b_spine)
		var brace_pitch := 0.10 * _smooth_block + (0.08 if _move_mode == "sprint" else 0.0)
		var pitch_q := Quaternion.from_euler(Vector3(clampf(-aim_pitch * 0.16 + brace_pitch, -0.22, 0.24), 0.0, 0.0))
		skeleton.set_bone_pose_rotation(_b_spine, (q_sp * pitch_q).normalized())

	# 2. Airborne Jump Pose (subtle athletic knee tuck while jumping!)
	if not on_ground and _b_lthigh >= 0 and _b_rthigh >= 0:
		var air_w := clampf(1.0 - absf(vel_y) / 14.0, 0.35, 1.0)
		_aim_bone_segment(_b_lthigh, _b_lcalf, Vector3(0.06, -0.78, 0.62).normalized(), 0.55 * air_w)
		_aim_bone_segment(_b_rthigh, _b_rcalf, Vector3(-0.06, -0.92, 0.38).normalized(), 0.45 * air_w)

	if _one_shot_rem > 0.0:
		return

	var is_moving := (_move_mode != "idle")
	var freq := 6.5 if _move_mode == "walk" else (9.2 if _move_mode == "run" else 11.2)
	var amp := 0.18 if _move_mode == "walk" else (0.32 if _move_mode == "run" else 0.42)
	var sw := sin(_anim_time * freq) * amp if is_moving else 0.0

	if weapon_stance == "bow":
		SoldierBow.apply_archer_pose_correction(skeleton, _smooth_draw, aim_pitch)
		_apply_finger_grip(true, true)
		if soldier_bow and soldier_bow.visible:
			if right_sock and is_instance_valid(right_sock):
				soldier_bow.update_draw_world(right_sock.global_position, _smooth_draw, true, _anim_time)
			else:
				soldier_bow.update_draw_local(_smooth_draw, true, _anim_time)
		return

	if weapon_stance == "shield" and shield_node and shield_node.visible:
		var b := _smooth_block
		# Shield Bash kinetic forward punch!
		var bash_p := 0.0
		if _bash_anim_t > 0.0:
			var u := 1.0 - (_bash_anim_t / _bash_anim_dur)
			bash_p = sin(minf(1.0, u * 2.4) * PI) if u < 0.42 else maxf(0.0, 1.0 - (u - 0.42) / 0.58) * 0.25
			b = maxf(b, 0.85)

		# Left Arm: Relaxed flank carry <-> Skyrim Centered Horizontal Chest Shield-Block ("顶盾")
		var l_arm_idle := Vector3(0.32, -0.84, 0.42 + sw * 0.55).normalized()
		var l_fore_idle := Vector3(0.08, -0.22, 0.97).normalized()
		var l_arm_blk := Vector3(0.06 - 0.12 * bash_p, -0.44 + 0.14 * bash_p, 0.90 + 0.16 * bash_p).normalized()
		var l_fore_blk := Vector3(-0.94 + 0.28 * bash_p, 0.12, 0.32 + 0.34 * bash_p).normalized()
		_aim_bone_segment(_b_larm, _b_lfore, l_arm_idle.lerp(l_arm_blk, b).normalized(), 1.0)
		_aim_bone_segment(_b_lfore, _b_lhand, l_fore_idle.lerp(l_fore_blk, b).normalized(), 1.0)

		var elbow_w := skeleton.to_global(skeleton.get_bone_global_pose(_b_lfore).origin)
		var hand_w := skeleton.to_global(skeleton.get_bone_global_pose(_b_lhand).origin)
		var mid_fore := elbow_w.lerp(hand_w, lerpf(0.55, 0.74, b))
		var u_basis := global_transform.basis.orthonormalized()
		var sh_n_idle := Vector3(0.74, 0.04, 0.67).normalized()
		var sh_n_blk := Vector3(0.10, 0.16, 0.98).normalized()
		var sh_n := sh_n_idle.lerp(sh_n_blk, b).normalized()
		var sh_up := Vector3(-0.08 * b, 0.98, -0.16 * b).normalized()
		var sh_off := Vector3(0.11, -0.05, 0.09).lerp(Vector3(0.0, -0.05, 0.18 + 0.14 * bash_p), b)
		var cur_scale := shield_node.global_basis.get_scale()
		shield_node.global_position = mid_fore + u_basis * (sh_off * scale_mult)
		shield_node.global_basis = Basis.looking_at((u_basis * sh_n).normalized(), (u_basis * sh_up).normalized(), true).scaled(cur_scale)

		# Right Arm (Sword Hand — 明确区分左手顶盾、右手持剑戒备，握拳紧握剑柄!):
		var r_arm_idle := Vector3(-0.30, -0.86, -0.18 - sw * 0.85).normalized()
		var r_fore_idle := Vector3(-0.12, -0.18, 0.98).normalized()
		var r_arm_blk := Vector3(-0.34, -0.82, -0.44 - sw * 0.25).normalized()
		var r_fore_blk := Vector3(-0.16, -0.06, 0.98).normalized()
		_aim_bone_segment(_b_rarm, _b_rfore, r_arm_idle.lerp(r_arm_blk, b).normalized(), 1.0)
		_aim_bone_segment(_b_rfore, _b_rhand, r_fore_idle.lerp(r_fore_blk, b).normalized(), 1.0)
		_apply_finger_grip(true, true)
	else:
		# Sword-only (no shield): relaxed Skyrim one-handed stance & natural athletic swing (ZERO raised hands!)
		var r_arm := Vector3(-0.30, -0.86, -0.16 - sw * 0.90).normalized()
		var r_fore := Vector3(-0.12, -0.14, 0.98).normalized()
		var l_arm := Vector3(0.28, -0.86, 0.14 + sw * 0.90).normalized()
		var l_fore := Vector3(-0.14, 0.12, 0.98).normalized()
		_aim_bone_segment(_b_rarm, _b_rfore, r_arm, 1.0)
		_aim_bone_segment(_b_rfore, _b_rhand, r_fore, 1.0)
		_aim_bone_segment(_b_larm, _b_lfore, l_arm, 1.0)
		_aim_bone_segment(_b_lfore, _b_lhand, l_fore, 1.0)
		_apply_finger_grip(true, false)

func _apply_finger_grip(clench_right: bool, clench_left: bool) -> void:
	# Probed exact palm-inward curl axis per skeleton standard:
	# - MPFB2 Mixamo (_is_multipbr): +Z curls RightHand inward, -Z curls LeftHand inward!
	# - Legacy AI viking.glb rigs: -X curls both hands inward!
	var curl_r := Quaternion.from_euler(Vector3(0.0, 0.0, 1.08)) if _is_multipbr else Quaternion.from_euler(Vector3(-1.12, 0.0, 0.0))
	var curl_l := Quaternion.from_euler(Vector3(0.0, 0.0, -1.08)) if _is_multipbr else Quaternion.from_euler(Vector3(-1.12, 0.0, 0.0))
	var curl_r_thumb := Quaternion.from_euler(Vector3(0.25, -0.35, 0.55)) if _is_multipbr else Quaternion.from_euler(Vector3(-0.35, 0.45, -0.35))
	var curl_l_thumb := Quaternion.from_euler(Vector3(0.25, 0.35, -0.55)) if _is_multipbr else Quaternion.from_euler(Vector3(-0.35, -0.45, 0.35))
	if clench_right:
		for bi in _r_finger_bones:
			skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_rest(bi).basis.get_rotation_quaternion() * curl_r).normalized())
		for bi in _r_thumb_bones:
			skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_rest(bi).basis.get_rotation_quaternion() * curl_r_thumb).normalized())
	if clench_left:
		for bi in _l_finger_bones:
			skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_rest(bi).basis.get_rotation_quaternion() * curl_l).normalized())
		for bi in _l_thumb_bones:
			skeleton.set_bone_pose_rotation(bi, (skeleton.get_bone_rest(bi).basis.get_rotation_quaternion() * curl_l_thumb).normalized())

func _aim_bone_segment(b_idx: int, child_idx: int, desired_dir_local: Vector3, w: float) -> void:
	if b_idx < 0 or child_idx < 0 or w <= 0.01:
		return
	var gp := skeleton.get_bone_global_pose(b_idx)
	var cp := skeleton.get_bone_global_pose(child_idx)
	var cur_dir := cp.origin - gp.origin
	if cur_dir.length_squared() < 1e-6:
		return
	cur_dir = cur_dir.normalized()
	var sk_basis_inv := skeleton.global_transform.basis.orthonormalized().inverse()
	var unit_basis := global_transform.basis.orthonormalized()
	var sk_des := (sk_basis_inv * unit_basis * desired_dir_local.normalized()).normalized()
	var delta_q := Quaternion(cur_dir, sk_des)
	var new_gb := Basis(delta_q) * gp.basis.orthonormalized()
	var parent_idx := skeleton.get_bone_parent(b_idx)
	var parent_gb := skeleton.get_bone_global_pose(parent_idx).basis.orthonormalized() if parent_idx >= 0 else Basis.IDENTITY
	var target_local_q := (parent_gb.inverse() * new_gb).get_rotation_quaternion()
	var cur_local_q := skeleton.get_bone_pose_rotation(b_idx)
	skeleton.set_bone_pose_rotation(b_idx, cur_local_q.slerp(target_local_q, w).normalized())

func _play_base(anim_name: String, speed := 1.0, blend := 0.16) -> void:
	if motion or dead or not anim_player:
		return
	if _current_base == anim_name and anim_player.is_playing():
		anim_player.speed_scale = speed
		return
	if anim_player.has_animation(anim_name):
		_current_base = anim_name
		anim_player.speed_scale = speed
		anim_player.play(anim_name, blend)

func _play_one_shot(anim_name: String, speed := 1.2, blend := 0.06) -> void:
	if dead or not anim_player or not anim_player.has_animation(anim_name):
		return
	var clip := anim_player.get_animation(anim_name)
	clip.loop_mode = Animation.LOOP_NONE
	anim_player.speed_scale = speed
	anim_player.play(anim_name, blend)
	_one_shot_rem = maxf(0.18, clip.length / maxf(0.2, speed))

func _find_type(n: Node, t) -> Node:
	if is_instance_of(n, t):
		return n
	for c in n.get_children():
		var r := _find_type(c, t)
		if r:
			return r
	return null

static func detach_materials(branch: Node) -> void:
	# Keep references alive until every instance has been disconnected from its mesh.
	var held: Array[Material] = []
	for child in branch.find_children("*","MeshInstance3D",true,false):
		var mi := child as MeshInstance3D
		if not mi.mesh: continue
		for i in range(mi.mesh.get_surface_count()):
			var mat := mi.get_surface_override_material(i)
			if mat:
				held.append(mat)
				mi.set_surface_override_material(i,null)
		if mi.material_override:
			held.append(mi.material_override)
			mi.material_override=null

func _count_stuck_flames(arr: Array[Node3D]) -> int:
	var n := 0
	for a in arr:
		if is_instance_valid(a) and bool(a.get_meta("has_flame", false)):
			n += 1
	return n

func place_body_mark(part: String, pos: Vector3, dir: Vector3, ps: PackedScene, is_fire := false) -> void:
	if skip_stuck_marks or not marks.anchors.has(part):
		return
	var model := ps.instantiate() as Node3D
	style_mark(model)
	model.set_meta("fire", is_fire)
	marks.mount(part, pos, dir, model)
	var allow_flame := is_fire and fire_fx != null and (not is_battlefield_ai or _count_stuck_flames(stuck_body_arrows) < MAX_AI_BODY_FLAMES)
	if allow_flame:
		fire_fx.attach_arrow_flame(model, Vector3(0.0, 0.0, 0.24), 0.22, false)
		model.set_meta("has_flame", true)
	stuck_body_arrows.append(model)
	var body_cap := MAX_AI_BODY_ARROWS if is_battlefield_ai else MAX_BODY_ARROWS
	while stuck_body_arrows.size() > body_cap:
		var old_b := stuck_body_arrows.pop_front() as Node3D
		if is_instance_valid(old_b):
			detach_materials(old_b)
			old_b.queue_free()

func place_shield_mark(pt: Vector3, ps: PackedScene, is_fire := false) -> void:
	if skip_stuck_marks or shield_node == null:
		return
	var model := ps.instantiate() as Node3D
	style_mark(model)
	model.set_meta("fire", is_fire)
	shield_node.add_child(model)
	model.position = Vector3(pt.x, pt.y, .38)
	model.rotation = Vector3(pt.y * .35, PI - pt.x * .38, pt.y * 18)
	model.scale = Vector3.ONE * .92
	var allow_flame := is_fire and fire_fx != null and (not is_battlefield_ai or _count_stuck_flames(stuck_shield_arrows) < MAX_AI_SHIELD_FLAMES)
	if allow_flame:
		fire_fx.attach_arrow_flame(model, Vector3(0.0, 0.0, 0.30), 0.22, false)
		model.set_meta("has_flame", true)
	stuck_shield_arrows.append(model)
	var shield_cap := MAX_AI_SHIELD_ARROWS if is_battlefield_ai else MAX_SHIELD_ARROWS
	while stuck_shield_arrows.size() > shield_cap:
		var old_s := stuck_shield_arrows.pop_front() as Node3D
		if is_instance_valid(old_s):
			detach_materials(old_s)
			old_s.queue_free()

func test_shield(start: Vector3,finish: Vector3) -> Vector3:
	if not raising_shield or weapon_stance!="shield" or shield_hp<=0 or not shield_node or not shield_node.visible: return Vector3.INF
	var a:=shield_node.to_local(start)
	var b:=shield_node.to_local(finish)
	if a.z < 0 or b.z>0 or a.z-b.z<.000001:return Vector3.INF
	var pt:=a.lerp(b,a.z/(a.z-b.z))
	return pt if pt.length_squared()<.4225*.4225 else Vector3.INF

func style_mark(model: Node3D) -> void:
	NordWeapons.style_nord_arrow(model, pbr_ref, true, false)
