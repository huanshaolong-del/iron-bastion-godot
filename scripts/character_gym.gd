extends Node3D

const BenchmarkSoldier := preload("res://scripts/benchmark_soldier.gd")
const NordFPRig := preload("res://scripts/nord_fp_rig.gd")
const CombatAction := preload("res://scripts/combat_action.gd")
const BowAction := preload("res://scripts/bow_action.gd")

# Isolated character workshop. The live siege scene has no dependency on this script.

var pbr: PBRMaterials
var audio: AudioManager
var vfx: VFXManager
var fire_fx: NordFire
var fire_arrows_enabled: bool = true
var soldier: BenchmarkSoldier
var fp_rig: NordFPRig
var arrow_ps: PackedScene
var court := preload("res://scripts/nord_court.gd").new()
var _release := 0.0
var _nock := 1.0
var _lag := Vector2.ZERO
var _walk := 0.0
var _fp_dip := 0.0
var _held := 0.0
var _show_count := 0
var _show_elapsed := 0.0
var _shield_copies: Array[Node3D] = []
var _copy_source: Node3D

var cam: Camera3D
var sun_light: DirectionalLight3D
var rim_light: DirectionalLight3D
var torch_light: OmniLight3D
var world_env: WorldEnvironment

# Camera State: "orbit" | "tp" | "fp"
var cam_mode: String = "orbit"
var orbit_yaw: float = -0.34
var orbit_pitch: float = -0.14
var orbit_dist: float = 3.12
var orbit_height: float = 1.15
var dragging_orbit: bool = false
var mouse_captured: bool = false

var fp_yaw: float = 0.0
var fp_pitch: float = -0.06
var time_scale: float = 1.0
var paused: bool = false
var sim_time: float = 0.0
var light_preset: int = 0 # 0=Skyrim Rim, 1=Bright Noon, 2=Torch Dusk

# Showcase Lock Mode: "manual" or locked demo action!
var demo_action: String = "manual"
var demo_timer: float = 0.0
var manual_walk_toggle: bool = false

# Live Arrows in Gym
var arrows: Array[Dictionary] = []
var arrow_root: Node3D
var trail_mesh: CylinderMesh
var trail_mat: StandardMaterial3D
var fire_trail_mat: StandardMaterial3D

# Interactive Burning Straw Practice Dummy (shootable & melee-hittable in 1P/3P!)
var dummy_root: Node3D
var dummy_pos := Vector3(0.0, 0.0, 6.2)
var dummy_hp := 200.0
var dummy_burn_timer := 0.0
var dummy_burn_tick := 0.0
var dummy_burn_rig: Node3D
var dummy_arrows: Array[Node3D] = []
var _dummy_wobble := Vector2.ZERO
var _dummy_wobble_vel := Vector2.ZERO
var _dummy_respawn_t := 0.0

# Skyrim Combat Feel (unified CombatAction contact sync, micro hit-stop, camera punch, dynamic reticle)
const GYM_PARRY_WINDOW := 0.28 # 280ms timed parry practice window in Gym (Siege battle uses 240ms)
var combat_action := CombatAction.new()
var bow_action := BowAction.new()
var _hitstop_t := 0.0
var _cam_shake := 0.0
var _fov_punch := 0.0
var _hitmarker_t := 0.0
var _parry_window := 0.0
var _melee_pending := false

# Live AI Sparring Partner in CharacterGym (default OFF so automated showcase benchmarks remain untouched!)
var sparring_active: bool = false
var sparring_partner: BenchmarkSoldier
var _spar_archetypes: Array[String] = ["raider", "vanguard", "captain"]
var _spar_arch_idx: int = 0
var _spar_atk_cd: float = 1.4
var _spar_stagger_t: float = 0.0
var _spar_block_t: float = 0.0
var _spar_strafe_sign: float = 1.0
var _spar_strafe_t: float = 1.6
var _spar_swing_pending: bool = false
var _spar_swing_timer: float = 0.0
var _spar_swing_heavy: bool = false
var _spar_respawn_t: float = 0.0
var spar_parry_count: int = 0
var spar_ko_count: int = 0
var _lmb_held: bool = false
var _lmb_hold_t: float = 0.0
var _lmb_hold_upgraded: bool = false
var _attack_buf_t: float = 0.0
var _attack_buf_bash: bool = false
var _eagle_eye_w: float = 0.0
var _gym_stride_phase: float = 0.0
var _gym_step_half: int = 0
var _gym_strafe_in: float = 0.0
var _gym_strafe_roll: float = 0.0

# UI References
var ui_layer: CanvasLayer
var ui_panel: PanelContainer
var reticle_ctl: Control
var dummy_hp_panel: PanelContainer
var dummy_hp_fill: ColorRect
var dummy_hp_lbl: Label
var status_lbl: Label
var log_lbl: Label
var action_btns: Dictionary = {}
var skin_btns: Dictionary = {}
var stance_btns: Dictionary = {}
var cam_btns: Dictionary = {}
var speed_btns: Dictionary = {}
var light_btns: Dictionary = {}
var btn_pbr_toggle: Button
var btn_spar_toggle: Button
var btn_fire_toggle: Button

func _ready() -> void:
	randomize()
	pbr = PBRMaterials.new()
	arrow_ps = NordWeapons.ARROW_PS

	audio = AudioManager.new()
	add_child(audio)
	vfx = VFXManager.new()
	add_child(vfx)
	fire_fx = NordFire.new()
	add_child(fire_fx)

	arrow_root = Node3D.new()
	arrow_root.name = "GymArrows"
	add_child(arrow_root)
	_init_trail()

	_build_environment()
	_build_courtyard()

	cam = Camera3D.new()
	cam.fov = 52.0
	cam.near = 0.032
	cam.far = 220.0
	cam.current = true
	add_child(cam)

	fp_rig = NordFPRig.new()
	fp_rig.build(pbr, fire_fx)
	fp_rig.scale = Vector3.ONE * NordFPRig.FP_VIEWMODEL_SCALE
	fp_rig.fire_arrows_on = fire_arrows_enabled
	fp_rig.visible = false
	cam.add_child(fp_rig)

	soldier = BenchmarkSoldier.new()
	soldier.fire_fx = fire_fx
	soldier.fire_arrows_enabled = fire_arrows_enabled
	add_child(soldier)
	soldier.setup(pbr, "vanguard")
	_sync_fp_arm_style("vanguard")

	_build_ui()
	_apply_lighting(0)
	_set_cam_mode("orbit")

func _init_trail() -> void:
	trail_mesh = CylinderMesh.new()
	trail_mesh.top_radius = 0.016
	trail_mesh.bottom_radius = 0.001
	trail_mesh.height = 1.0
	trail_mesh.radial_segments = 5
	trail_mat = StandardMaterial3D.new()
	trail_mat.albedo_color = Color(1.0, 0.92, 0.72, 0.55)
	trail_mat.emission_enabled = true
	trail_mat.emission = Color(1.0, 0.88, 0.64)
	trail_mat.emission_energy_multiplier = 1.2
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	fire_trail_mat = StandardMaterial3D.new()
	fire_trail_mat.albedo_color = Color(1.0, 0.46, 0.08, 0.52)
	fire_trail_mat.emission_enabled = true
	fire_trail_mat.emission = Color(1.0, 0.38, 0.04)
	fire_trail_mat.emission_energy_multiplier = 2.8
	fire_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fire_trail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fire_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load("res://assets/textures/sky_siege_2k.hdr") as Texture2D
	sky_mat.energy_multiplier = 1.05
	sky.sky_material = sky_mat
	env.sky = sky
	env.sky_rotation = Vector3(0.0, -0.55, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = 0.90
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.ssao_enabled = true
	env.ssao_radius = 0.85
	env.ssao_intensity = 1.25
	env.fog_enabled = true
	env.fog_light_color = Color(0.32, 0.41, 0.54)
	env.fog_density = .0065
	env.fog_sky_affect = .09
	env.fog_aerial_perspective = .55
	env.adjustment_contrast = 1.062
	env.adjustment_saturation = .89

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_max_distance = 55.0
	sun_light.shadow_bias = 0.025
	sun_light.shadow_normal_bias = 0.9
	add_child(sun_light)

	rim_light = DirectionalLight3D.new()
	rim_light.shadow_enabled = false
	add_child(rim_light)

	torch_light = OmniLight3D.new()
	torch_light.light_color = Color(1.0, 0.56, 0.20)
	torch_light.light_energy = 3.2
	torch_light.omni_range = 14.0
	torch_light.position = Vector3(2.8, 2.0, 2.6)
	add_child(torch_light)

func _apply_lighting(preset: int) -> void:
	light_preset = preset
	world_env.environment.background_energy_multiplier=.36 if preset==2 else 1.
	world_env.environment.fog_light_color=Color(.25,.28,.39) if preset==2 else Color(.32,.41,.54)
	if preset == 0:
		# Skyrim Northern Golden Key + Cool Rim
		world_env.environment.tonemap_exposure = 0.96
		world_env.environment.ambient_light_energy = 0.72
		sun_light.light_color = Color(1.0, 0.88, 0.72)
		sun_light.light_energy = 1.58
		sun_light.look_at_from_position(Vector3(10.0, 12.0, 12.0), Vector3(0.0, 1.0, 0.0))
		rim_light.light_color = Color(0.64, 0.80, 1.0)
		rim_light.light_energy = 1.04
		rim_light.look_at_from_position(Vector3(-10.0, 7.0, -10.0), Vector3(0.0, 1.0, 0.0))
		torch_light.light_energy = 2.2
	elif preset == 1:
		# Bright Noon Texture Inspection Light
		world_env.environment.tonemap_exposure = 1.02
		world_env.environment.ambient_light_energy = 1.15
		sun_light.light_color = Color(1.0, 0.98, 0.94)
		sun_light.light_energy = 2.60
		sun_light.look_at_from_position(Vector3(5.0, 22.0, 9.0), Vector3(0.0, 1.0, 0.0))
		rim_light.light_color = Color(0.85, 0.90, 0.98)
		rim_light.light_energy = 0.55
		rim_light.look_at_from_position(Vector3(-8.0, 10.0, -8.0), Vector3(0.0, 1.0, 0.0))
		torch_light.light_energy = 0.0
	else:
		# Dramatic Skyrim Keep Dusk & Firelight
		world_env.environment.tonemap_exposure = 0.84
		world_env.environment.ambient_light_energy = 0.42
		sun_light.light_color = Color(0.55, 0.66, 0.88)
		sun_light.light_energy = 0.85
		sun_light.look_at_from_position(Vector3(-12.0, 10.0, -10.0), Vector3(0.0, 1.0, 0.0))
		rim_light.light_color = Color(0.95, 0.56, 0.24)
		rim_light.light_energy = 0.50
		rim_light.look_at_from_position(Vector3(9.0, 5.0, 8.0), Vector3(0.0, 1.0, 0.0))
		torch_light.light_energy = 6.8
	_refresh_btn_highlights()

func _build_courtyard() -> void:
	var env_root := Node3D.new()
	env_root.name = "CourtyardGym"
	add_child(env_root)

	# 1. Crisp 2K Cobblestone Circular Training Courtyard Floor (real 2K albedo/normal/orm!)
	var floor_mi := MeshInstance3D.new()
	var floor_cyl := CylinderMesh.new()
	floor_cyl.top_radius = 18.0
	floor_cyl.bottom_radius = 18.5
	floor_cyl.height = 0.4
	floor_cyl.radial_segments = 48
	floor_mi.mesh = floor_cyl
	floor_mi.position = Vector3(0.0, -0.2, 0.0)
	var cob_mat := StandardMaterial3D.new()
	cob_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	cob_mat.albedo_texture = load("res://assets/textures/courtyard_cobble_albedo.jpg") as Texture2D
	cob_mat.normal_enabled = true
	cob_mat.normal_texture = load("res://assets/textures/courtyard_cobble_normal.jpg") as Texture2D
	cob_mat.normal_scale = 1.25
	cob_mat.roughness_texture = load("res://assets/textures/courtyard_cobble_orm.jpg") as Texture2D
	cob_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	cob_mat.ao_enabled = true
	cob_mat.ao_texture = cob_mat.roughness_texture
	cob_mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	cob_mat.uv1_scale = Vector3(11,11,1)
	cob_mat.albedo_color = Color(.72,.76,.81)
	floor_mi.material_override = cob_mat
	env_root.add_child(floor_mi)

	# Outer grass meadow surround
	var grass_mi := MeshInstance3D.new()
	var gp := PlaneMesh.new()
	gp.size = Vector2(220.0, 220.0)
	grass_mi.mesh = gp
	grass_mi.position = Vector3(0.0, -0.22, 0.0)
	var g_mat := StandardMaterial3D.new()
	g_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	g_mat.albedo_texture = load("res://assets/textures/alpine_grass_albedo.jpg") as Texture2D
	g_mat.normal_enabled = true
	g_mat.normal_texture = load("res://assets/textures/alpine_grass_normal.jpg") as Texture2D
	g_mat.roughness = 0.94
	g_mat.uv1_scale = Vector3(28.0, 28.0, 1.0)
	grass_mi.material_override = g_mat
	env_root.add_child(grass_mi)

	add_child(court)
	court.build(pbr)
	_build_archery_dummy(env_root)

func _build_archery_dummy(env_root: Node3D) -> void:
	dummy_root = Node3D.new()
	dummy_root.name = "ArcheryTargetDummy"
	dummy_root.position = dummy_pos
	env_root.add_child(dummy_root)

	var dummy_ps := load("res://assets/models/props/training_dummy_hero.glb") as PackedScene
	if dummy_ps:
		var hero_dummy := dummy_ps.instantiate() as Node3D
		hero_dummy.name = "HeroStrawDummy"
		hero_dummy.rotation.y = PI
		dummy_root.add_child(hero_dummy)
		pbr.apply_to_tree(hero_dummy, true)
	else:
		var post := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.075
		pc.bottom_radius = 0.095
		pc.height = 1.85
		post.mesh = pc
		post.position = Vector3(0.0, 0.925, 0.0)
		post.material_override = pbr.mats["Mat_OakPlank"]
		dummy_root.add_child(post)

		var bar := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.88, 0.11, 0.11)
		bar.mesh = bb
		bar.position = Vector3(0.0, 1.38, 0.0)
		bar.material_override = pbr.mats["Mat_OakPlank"]
		dummy_root.add_child(bar)

		var straw_mat := StandardMaterial3D.new()
		straw_mat.albedo_texture = load("res://assets/textures/gambeson_cloth_albedo.jpg") as Texture2D
		straw_mat.normal_enabled = true
		straw_mat.normal_texture = load("res://assets/textures/gambeson_cloth_normal.jpg") as Texture2D
		straw_mat.albedo_color = Color(0.86, 0.72, 0.44)
		straw_mat.roughness = 0.94
		straw_mat.uv1_scale = Vector3(3.0, 2.5, 1.0)

		var straw := MeshInstance3D.new()
		var sc := CylinderMesh.new()
		sc.top_radius = 0.26
		sc.bottom_radius = 0.23
		sc.height = 0.76
		straw.mesh = sc
		straw.position = Vector3(0.0, 1.24, 0.0)
		straw.material_override = straw_mat
		dummy_root.add_child(straw)

	dummy_burn_rig = fire_fx.create_body_burn_rig(dummy_root, true)

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	ui_panel = PanelContainer.new()
	ui_panel.position = Vector2(12, 12)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.041, 0.065, 0.088, 0.92)
	sb.border_color = Color(0.80, 0.65, 0.34, 0.58)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	ui_panel.add_theme_stylebox_override("panel", sb)
	ui_layer.add_child(ui_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	ui_panel.add_child(vbox)

	var header := Label.new()
	header.text = GameSettings.t("铁 壁 孤 城  ·  演 武 场 与 实 战 陪 练", "IRON BASTION  ·  TRAINING GROUNDS")
	header.add_theme_font_size_override("font_size", 18)
	header.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44))
	vbox.add_child(header)

	status_lbl = Label.new()
	status_lbl.add_theme_font_size_override("font_size", 12)
	status_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 0.98))
	vbox.add_child(status_lbl)

	# 1. Camera Mode
	_add_sec_label(vbox, GameSettings.t("01   视角      V 切换   Tab 鼠标自由/瞄准   H 隐藏面板", "01   CAMERA   (V Toggle · Tab Free Cursor · H Hide UI)"))
	var r_cam := HBoxContainer.new()
	for pair in [["orbit", GameSettings.t("360°绕圈", "Orbit")], ["tp", GameSettings.t("右肩", "3P Shoulder")], ["fp", GameSettings.t("第一人称", "1P Arms")]]:
		var b := _make_btn(pair[1])
		b.pressed.connect(func(): _set_cam_mode(pair[0]))
		r_cam.add_child(b)
		cam_btns[pair[0]] = b
	var b_face := _make_btn(GameSettings.t("面部 (F)", "Face (F)"))
	b_face.pressed.connect(_snap_face_closeup)
	r_cam.add_child(b_face)
	var b_full := _make_btn(GameSettings.t("全身", "Full Body"))
	b_full.pressed.connect(_snap_fullbody)
	r_cam.add_child(b_full)
	vbox.add_child(r_cam)

	# 2. Skin & Material A/B
	_add_sec_label(vbox, GameSettings.t("02   兵种矩阵与实战入口", "02   WARRIOR CLASSES & NAVIGATION"))
	var r_skin := HBoxContainer.new()
	for pair in [["vanguard", GameSettings.t("霜境卫士", "Frostguard")], ["ranger", GameSettings.t("苍林游侠", "Marksman")], ["raider", GameSettings.t("破盾狂战", "Raider")], ["captain", GameSettings.t("铁壁百夫长", "Captain")]]:
		var b := _make_btn(pair[1])
		b.pressed.connect(func():
			clear_show()
			soldier.load_skin(pair[0])
			_sync_fp_arm_style(pair[0])
			var def_st: String = String(BenchmarkSoldier.SKINS[pair[0]].get("default_stance", ""))
			if def_st != "":
				soldier.set_weapon_stance(def_st)
			_refresh_btn_highlights()
			_set_log(GameSettings.t("已切换兵种：%s · 按 F 看面部，按 T 开启活兵陪练", "Switched class: %s · Press F for close-up, T to toggle live sparring") % pair[1])
		)
		r_skin.add_child(b)
		skin_btns[pair[0]] = b
	vbox.add_child(r_skin)

	var r_nav := HBoxContainer.new()
	var b_siege := _make_btn(GameSettings.t("▶ 前往城墙实战", "▶ Play Castle Siege"))
	b_siege.pressed.connect(func():
		_set_mouse_captured(false)
		get_tree().change_scene_to_file("res://scenes/nord_siege.tscn")
	)
	var b_menu := _make_btn(GameSettings.t("返回主菜单", "Main Menu"))
	b_menu.pressed.connect(func():
		_set_mouse_captured(false)
		get_tree().change_scene_to_file("res://scenes/nord_menu.tscn")
	)
	r_nav.add_child(b_siege)
	r_nav.add_child(b_menu)
	vbox.add_child(r_nav)

	var r_pbr := HBoxContainer.new()
	btn_pbr_toggle = _make_btn(GameSettings.t("分区材质：开", "PBR Detail: ON"))
	btn_pbr_toggle.pressed.connect(func():
		soldier.set_skyrim_pbr_enabled(not soldier.use_skyrim_pbr)
		btn_pbr_toggle.text = GameSettings.t("分区材质：开", "PBR Detail: ON") if soldier.use_skyrim_pbr else GameSettings.t("分区材质：关", "PBR Detail: OFF")
		_refresh_btn_highlights()
		_set_log(GameSettings.t("已切换材质模式：%s", "Material shader mode: %s") % (GameSettings.t("分区微细节 PBR 着色器", "Detailed Zone PBR Shader") if soldier.use_skyrim_pbr else GameSettings.t("基础粗糙度", "Basic Roughness")))
	)
	r_pbr.add_child(btn_pbr_toggle)
	btn_spar_toggle = _make_btn(GameSettings.t("活兵陪练：关 (T)", "Live Sparring: OFF (T)"))
	btn_spar_toggle.pressed.connect(func(): toggle_sparring(not sparring_active))
	r_pbr.add_child(btn_spar_toggle)
	vbox.add_child(r_pbr)

	# 3. Weapon Stance
	_add_sec_label(vbox, GameSettings.t("03   装备      X  切换", "03   LOADOUT   (X Switch)"))
	var r_st := HBoxContainer.new()
	for pair in [["shield", GameSettings.t("剑盾", "Sword & Shield")], ["bow", GameSettings.t("战弓", "Warbow")], ["sword_only", GameSettings.t("单手剑", "Sword Only")]]:
		var b := _make_btn(pair[1])
		b.pressed.connect(func():
			soldier.set_weapon_stance(pair[0])
			_refresh_btn_highlights()
			_set_log(GameSettings.t("切换持械：%s", "Switched loadout: %s") % pair[1])
		)
		r_st.add_child(b)
		stance_btns[pair[0]] = b
	vbox.add_child(r_st)

	# 4. Action Showcase Locks
	_add_sec_label(vbox, GameSettings.t("04   动作      手操时 WASD 移动，空格跳跃", "04   ACTIONS   (WASD Move · Space Jump)"))
	var row1 := HBoxContainer.new()
	for pair in [
		["manual", GameSettings.t("🎮 手操", "Manual")],
		["idle", GameSettings.t("站立待机", "Idle")],
		["walk", GameSettings.t("正常走", "Walk")],
		["run_open", GameSettings.t("慢跑", "Jog")],
		["sprint", GameSettings.t("全速冲刺", "Sprint")],
	]:
		var b := _make_btn(pair[1])
		b.pressed.connect(func(): _set_demo_action(pair[0]))
		row1.add_child(b)
		action_btns[pair[0]] = b
	vbox.add_child(row1)

	var row2 := HBoxContainer.new()
	for pair in [
		["block_idle", GameSettings.t("举盾待机", "Guard")],
		["block_walk", GameSettings.t("顶盾推进", "Guard Walk")],
		["slash", GameSettings.t("轻斩连击", "Slash")],
		["chop", GameSettings.t("重劈", "Heavy Chop")],
		["bash", GameSettings.t("盾击", "Shield Bash")],
	]:
		var b := _make_btn(pair[1])
		b.pressed.connect(func(): _set_demo_action(pair[0]))
		row2.add_child(b)
		action_btns[pair[0]] = b
	vbox.add_child(row2)

	var row3 := HBoxContainer.new()
	for pair in [
		["bow_aim", GameSettings.t("满弓瞄准", "Bow Full Draw")],
		["jump", GameSettings.t("跳跃循环", "Jump Cycle")],
	]:
		var b := _make_btn(pair[1])
		b.pressed.connect(func(): _set_demo_action(pair[0]))
		row3.add_child(b)
		action_btns[pair[0]] = b
	vbox.add_child(row3)

	# 5. Speed & Lighting
	_add_sec_label(vbox, GameSettings.t("05   播放与光照      L  换光      P  暂停", "05   SPEED & LIGHTING   (L Light · P Pause)"))
	var r_spd := HBoxContainer.new()
	for pair in [
		[1.0, "1.0×", "1.0"],
		[0.5, "0.5×", "0.5"],
		[0.25, GameSettings.t("0.25×慢放", "0.25× Slow"), "0.25"],
		[0.0, GameSettings.t("暂停(P)", "Pause (P)"), "pause"],
	]:
		var b := _make_btn(pair[1])
		var v: float = float(pair[0])
		b.pressed.connect(func():
			if v == 0.0:
				paused = not paused
			else:
				paused = false
				time_scale = v
			_refresh_btn_highlights()
		)
		r_spd.add_child(b)
		speed_btns[pair[2]] = b
	vbox.add_child(r_spd)

	var r_lgt := HBoxContainer.new()
	for pair in [
		[0, GameSettings.t("北境侧逆光", "Northern Rim")],
		[1, GameSettings.t("正午检验光", "Midday Sun")],
		[2, GameSettings.t("火把暮光", "Torch Dusk")],
	]:
		var b := _make_btn(pair[1])
		var idx: int = int(pair[0])
		b.pressed.connect(func(): _apply_lighting(idx))
		r_lgt.add_child(b)
		light_btns[idx] = b
	vbox.add_child(r_lgt)

	# 6. Arrow Direction, Fire Arrows & Combat Tests
	_add_sec_label(vbox, GameSettings.t("06   箭矢与火箭测试      1正面 / 2侧翼 / 3插满 / 4火箭齐射 (战弓左键直接射火箭!)", "06   ARROW & FIRE TESTS   (1 Front · 2 Flank · 3 Pin · 4 Fire Volley)"))
	var r_tst := HBoxContainer.new()
	var b_front := _make_btn(GameSettings.t("🏹 正面5箭(1)", "Front 5x (1)"))
	b_front.pressed.connect(fire_frontal_arrow_test)
	var b_side := _make_btn(GameSettings.t("🏹 90°侧箭(2)", "Flank 90° (2)"))
	b_side.pressed.connect(fire_flank_arrow_test)
	var b_fire := _make_btn(GameSettings.t("🔥 火箭齐射(4)", "Fire Volley (4)"))
	b_fire.pressed.connect(fire_incendiary_volley_test)
	var b_show := _make_btn(GameSettings.t("全身 24 (3)", "24 Pins (3)"))
	b_show.pressed.connect(show_marks)
	for b in [b_front, b_side, b_fire, b_show]:
		r_tst.add_child(b)
	vbox.add_child(r_tst)

	var r_tst2 := HBoxContainer.new()
	btn_fire_toggle = _make_btn(GameSettings.t("🔥 火箭特效/灼烧：开", "Fire Arrows: ON"))
	btn_fire_toggle.pressed.connect(func():
		fire_arrows_enabled = not fire_arrows_enabled
		fp_rig.fire_arrows_on = fire_arrows_enabled
		soldier.set_fire_arrows_enabled(fire_arrows_enabled)
		btn_fire_toggle.text = GameSettings.t("🔥 火箭特效/灼烧：开", "Fire Arrows: ON") if fire_arrows_enabled else GameSettings.t("⬜ 火箭特效/灼烧：关", "Fire Arrows: OFF")
		_refresh_btn_highlights()
		_set_log(GameSettings.t(
			"已切换箭矢模式：%s（切到「战弓」拉弓放箭可直接射向草人靶！）",
			"Arrow mode: %s (Equip Warbow and shoot the straw dummy!)"
		) % (GameSettings.t("烈焰火箭（附带火焰爆发与持续灼烧伤害）", "Flaming Arrows (Impact Burn + DoT)") if fire_arrows_enabled else GameSettings.t("普通铁箭", "Iron Bodkin Arrows")))
	)
	var b_clr := _make_btn(GameSettings.t("🧹 清箭灭火", "Clear Arrows"))
	b_clr.pressed.connect(func(): clear_show(); _set_log(GameSettings.t("已清空箭矢并扑灭火焰。", "Cleared stuck arrows and flames.")))
	var b_rst := _make_btn(GameSettings.t("↻ 重置(R)", "Reset (R)"))
	b_rst.pressed.connect(func(): clear_show(); soldier.reset_full(); _set_log(GameSettings.t("已重置位置、满血、满盾与靶人。", "Reset position, HP, shield, and target dummy.")))
	for b in [btn_fire_toggle, b_clr, b_rst]:
		r_tst2.add_child(b)
	vbox.add_child(r_tst2)

	log_lbl = Label.new()
	log_lbl.custom_minimum_size.x=360
	log_lbl.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	log_lbl.add_theme_font_size_override("font_size", 11)
	log_lbl.add_theme_color_override("font_color", Color(0.98, 0.88, 0.56))
	log_lbl.text = GameSettings.t("拖动环绕 · 滚轮缩放 · 1P/3P 自由鼠标瞄准 (Tab/Esc 释放光标点按钮 · 左键轻/长按重劈 · 右键举盾/弹反)", "Drag to Orbit · Scroll Zoom · 1P/3P Free Mouse Aim (Tab/Esc Free Cursor · LMB Slash/Hold Heavy · RMB Guard/Parry)")
	vbox.add_child(log_lbl)
	_build_skyrim_hud()
	_refresh_btn_highlights()

func _build_skyrim_hud() -> void:
	# 1. Minimal Skyrim Converging Hairline Crosshair + Gold Hit-Marker (shown in 1P/3P manual combat!)
	reticle_ctl = Control.new()
	reticle_ctl.name = "SkyrimReticle"
	reticle_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	reticle_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle_ctl.visible = false
	reticle_ctl.draw.connect(_draw_reticle)
	ui_layer.add_child(reticle_ctl)

	# 2. Sleek Skyrim Top-Center Target Dummy Health Bar (fades in when dummy takes damage or burns!)
	dummy_hp_panel = PanelContainer.new()
	dummy_hp_panel.name = "SkyrimTargetBar"
	dummy_hp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dummy_hp_panel.anchor_left = 0.5
	dummy_hp_panel.anchor_right = 0.5
	dummy_hp_panel.anchor_top = 0.0
	dummy_hp_panel.anchor_bottom = 0.0
	dummy_hp_panel.offset_left = -150
	dummy_hp_panel.offset_right = 150
	dummy_hp_panel.offset_top = 18
	dummy_hp_panel.offset_bottom = 58
	dummy_hp_panel.visible = false
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.05, 0.06, 0.08, 0.80)
	tsb.border_color = Color(0.82, 0.68, 0.36, 0.72)
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(2)
	tsb.content_margin_left = 10
	tsb.content_margin_right = 10
	tsb.content_margin_top = 5
	tsb.content_margin_bottom = 6
	dummy_hp_panel.add_theme_stylebox_override("panel", tsb)
	ui_layer.add_child(dummy_hp_panel)

	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 4)
	dummy_hp_panel.add_child(tvb)

	dummy_hp_lbl = Label.new()
	dummy_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dummy_hp_lbl.add_theme_font_size_override("font_size", 12)
	dummy_hp_lbl.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78))
	dummy_hp_lbl.text = GameSettings.t("草人箭靶 · 200 / 200", "Straw Dummy · 200 / 200")
	tvb.add_child(dummy_hp_lbl)

	var bar_bg := ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(276, 7)
	bar_bg.color = Color(0.14, 0.10, 0.10, 0.92)
	tvb.add_child(bar_bg)

	dummy_hp_fill = ColorRect.new()
	dummy_hp_fill.color = Color(0.76, 0.16, 0.12, 0.96)
	dummy_hp_fill.position = Vector2(1, 1)
	dummy_hp_fill.size = Vector2(274, 5)
	bar_bg.add_child(dummy_hp_fill)

func _draw_reticle() -> void:
	if not reticle_ctl or not soldier:
		return
	var c := reticle_ctl.size * 0.5
	var shadow := Color(0.0, 0.0, 0.0, 0.45)
	var ink := Color(0.96, 0.93, 0.85, 0.82)
	if soldier.weapon_stance == "bow":
		var draw_w := clampf(soldier._smooth_draw, 0.0, 1.0)
		var gap := lerpf(16.0, 4.5, draw_w)
		var ln := lerpf(7.5, 9.5, draw_w)
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var p0: Vector2 = c + d * gap
			var p1: Vector2 = c + d * (gap + ln)
			reticle_ctl.draw_line(p0 + Vector2(1, 1), p1 + Vector2(1, 1), shadow, 1.8, true)
			reticle_ctl.draw_line(p0, p1, ink, 1.35, true)
		reticle_ctl.draw_circle(c, 1.6, ink)
	else:
		# Skyrim minimalist sword/shield diamond pip (turns warm amber while guarding!)
		var col := Color(0.98, 0.82, 0.42, 0.86) if soldier.raising_shield else ink
		var r := 5.5 if soldier.raising_shield else 4.0
		var pts := PackedVector2Array([
			c + Vector2(0.0, -r), c + Vector2(r, 0.0),
			c + Vector2(0.0, r), c + Vector2(-r, 0.0), c + Vector2(0.0, -r),
		])
		reticle_ctl.draw_polyline(pts, shadow, 2.2, true)
		reticle_ctl.draw_polyline(pts, col, 1.3, true)
		reticle_ctl.draw_circle(c, 1.4, col)

	if _hitmarker_t > 0.005:
		var a := clampf(_hitmarker_t / 0.24, 0.0, 1.0)
		var hm := Color(1.0, 0.80, 0.26, 0.92 * a)
		var inner := 6.0 + (1.0 - a) * 3.5
		var outer := inner + 7.5
		for diag in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var dn: Vector2 = diag.normalized()
			reticle_ctl.draw_line(c + dn * inner, c + dn * outer, hm, 1.9, true)

func _add_sec_label(par: Control, txt: String) -> void:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color(.80,.72,.55))
	par.add_child(l)

func _make_btn(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	return b

func _style_btn(b: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.22, 0.24, 0.25, 0.96) if active else Color(0.11, 0.12, 0.15, 0.88)
	sb.border_color = Color(0.98, 0.82, 0.42, 0.95) if active else Color(0.55, 0.48, 0.32, 0.42)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_color_override("font_color", Color(1.0, 0.97, 0.86) if active else Color(0.88, 0.88, 0.86))

func _refresh_btn_highlights() -> void:
	for k in cam_btns.keys():
		_style_btn(cam_btns[k], cam_mode == k)
	for k in skin_btns.keys():
		_style_btn(skin_btns[k], soldier and soldier.skin_key == k)
	for k in stance_btns.keys():
		_style_btn(stance_btns[k], soldier and soldier.weapon_stance == k)
	for k in action_btns.keys():
		_style_btn(action_btns[k], demo_action == k)
	for k in light_btns.keys():
		_style_btn(light_btns[k], light_preset == k)
	_style_btn(speed_btns["1.0"], not paused and is_equal_approx(time_scale, 1.0))
	_style_btn(speed_btns["0.5"], not paused and is_equal_approx(time_scale, 0.5))
	_style_btn(speed_btns["0.25"], not paused and is_equal_approx(time_scale, 0.25))
	_style_btn(speed_btns["pause"], paused)
	if btn_pbr_toggle and soldier:
		_style_btn(btn_pbr_toggle, soldier.use_skyrim_pbr)
	if btn_spar_toggle:
		btn_spar_toggle.text = GameSettings.t("⚔ 活兵陪练：开 (T)", "⚔ Live Sparring: ON (T)") if sparring_active else GameSettings.t("⚔ 活兵陪练：关 (T)", "⚔ Live Sparring: OFF (T)")
		_style_btn(btn_spar_toggle, sparring_active)
	if btn_fire_toggle:
		_style_btn(btn_fire_toggle, fire_arrows_enabled)

func _set_log(txt: String) -> void:
	if log_lbl:
		log_lbl.text = txt

func _set_mouse_captured(cap: bool) -> void:
	mouse_captured = cap and (cam_mode != "orbit")
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mouse_captured else Input.MOUSE_MODE_VISIBLE

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_lmb_held = false
		_lmb_hold_t = 0.0
		_lmb_hold_upgraded = false
		dragging_orbit = false
		if soldier:
			soldier.raising_shield = false
		_set_mouse_captured(false)

func _set_cam_mode(cm: String) -> void:
	if cam_mode == "orbit" and cm != "orbit":
		fp_yaw = soldier.facing_yaw + PI
		fp_pitch = -0.05
	cam_mode = cm
	if cm == "fp":
		soldier.visible = false
		fp_rig.visible = true
		fp_rig.set_stance(soldier.weapon_stance, soldier.can_use_shield())
		fp_rig.sync_external_action(combat_action.fp_clip, combat_action.get_fp_u(), combat_action.active)
	else:
		soldier.visible = true
		fp_rig.visible = false
	_set_mouse_captured(cm != "orbit")
	_refresh_btn_highlights()

func _set_demo_action(act: String) -> void:
	demo_action = act
	demo_timer = 0.0
	if act == "block_idle" or act == "block_walk" or act == "bash":
		soldier.set_weapon_stance("shield")
		soldier.raising_shield = true
	elif act == "bow_aim":
		soldier.set_weapon_stance("bow")
		soldier.set_bow_draw(true, 1.0)
	elif act == "slash":
		if soldier.weapon_stance == "bow":
			soldier.set_weapon_stance("shield")
		soldier.raising_shield = false
		soldier.trigger_slash(false)
	elif act == "chop":
		if soldier.weapon_stance == "bow":
			soldier.set_weapon_stance("shield")
		soldier.raising_shield = false
		soldier.trigger_slash(true)
	elif act == "jump":
		soldier.trigger_jump()
	else:
		soldier.raising_shield = false
		soldier.set_bow_draw(false, 0.0)
	_refresh_btn_highlights()
	_set_log(GameSettings.t("%s    /    按 P 暂停，拖动鼠标检查姿态", "%s  /  Press P to Pause, drag mouse to inspect pose") % action_btns[act].text)

func fire_frontal_arrow_test() -> void:
	# Launch 5 arrows straight at the soldier's FRONT (test frontal shield arrow mitigation + pincushion visual!)
	var fwd := Vector3(sin(soldier.rotation.y), 0.0, cos(soldier.rotation.y)).normalized()
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	var base_p := soldier.feet_pos + Vector3(0.0, 1.15, 0.0)
	for i in range(5):
		var spread := (float(i) - 2.0) * 0.08
		var orig := base_p + fwd * (4.8 + float(i) * 0.65) + right * spread + Vector3(0.0, 0.35 + randf_range(-0.08, 0.08), 0.0)
		var vel := -fwd * 32.0 + Vector3(0.0, 0.6, 0.0)
		_spawn_gym_arrow(orig, vel, 38.0)
	audio.play_2d("bow_release", -4.0, 1.0)
	_set_log(GameSettings.t("🏹 正面5连箭射出！顶盾状态正面大幅减伤并密插盾面。", "5 frontal arrows fired! Raising shield mitigates damage and pins arrows."))

func fire_flank_arrow_test() -> void:
	# Launch 2 arrows from pure 90° RIGHT FLANK (zero shield block, 100% full damage!)
	var fwd := Vector3(sin(soldier.rotation.y), 0.0, cos(soldier.rotation.y)).normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x) # Character's exposed right sword flank!
	var base_p := soldier.feet_pos + Vector3(0.0, 1.15, 0.0)
	for i in range(2):
		var orig := base_p + right * (4.6 + float(i) * 0.7) + Vector3(0.0, 0.30, 0.0)
		var vel := -right * 32.0 + Vector3(0.0, 0.5, 0.0)
		_spawn_gym_arrow(orig, vel, 48.0)
	audio.play_2d("bow_release", -4.0, 1.08)
	_set_log(GameSettings.t("🏹 90°右侧翼冷箭射出！侧面绕开盾牌，0% 格挡全额吃伤！", "90° flank arrows fired! Bypasses shield for full damage."))

func fire_incendiary_volley_test() -> void:
	# Launch 3 blazing fire arrows cleanly aimed at chest/shield center (tests fiery flight trail + shield/body fire burst & burning DoT!)
	var fwd := Vector3(sin(soldier.rotation.y), 0.0, cos(soldier.rotation.y)).normalized()
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	var base_p := soldier.feet_pos + Vector3(0.0, 1.12, 0.0)
	for i in range(3):
		var spread := (float(i) - 1.0) * 0.075
		var orig := base_p + fwd * (4.9 + float(i) * 0.65) + right * spread + Vector3(0.0, 0.30 + randf_range(-0.04, 0.04), 0.0)
		var vel := -fwd * 31.5 + Vector3(0.0, 0.52, 0.0)
		_spawn_gym_arrow(orig, vel, 34.0, true, false)
	audio.play_2d("bow_release", -3.5, 0.94)
	_set_log(GameSettings.t("🔥 3 支烈焰火箭齐射！未举盾将触发火焰爆燃(+18火伤)并点燃全身持续灼烧(12伤/秒)！", "3 flaming arrows fired! Unblocked hits trigger fire burst (+18) and burning DoT (12/s)."))

func _ray_vs_cylinder(ro: Vector3, rd: Vector3, base_p: Vector3, y0: float, y1: float, rad: float, max_d: float) -> Dictionary:
	var rx := ro.x - base_p.x
	var rz := ro.z - base_p.z
	var dx := rd.x
	var dz := rd.z
	var a := dx * dx + dz * dz
	var best_t := INF
	if a > 1e-6:
		var b := rx * dx + rz * dz
		var c := rx * rx + rz * rz - rad * rad
		var disc := b * b - a * c
		if disc >= 0.0:
			var sq := sqrt(disc)
			var t0 := (-b - sq) / a
			var t1 := (-b + sq) / a
			if t1 >= 0.0:
				var t_hit := maxf(0.0, t0)
				if t_hit <= max_d:
					var py := ro.y + rd.y * t_hit
					if py >= base_p.y + y0 and py <= base_p.y + y1:
						best_t = t_hit
	if absf(rd.y) > 1e-4:
		for cap_y: float in [base_p.y + y1, base_p.y + y0]:
			var tc: float = (cap_y - ro.y) / rd.y
			if tc >= 0.0 and tc <= max_d and tc < best_t:
				var cx: float = ro.x + rd.x * tc - base_p.x
				var cz: float = ro.z + rd.z * tc - base_p.z
				if cx * cx + cz * cz <= rad * rad:
					best_t = tc
	if best_t < INF:
		return {"hit": true, "t": best_t, "pt": ro + rd * best_t}
	return {"hit": false, "t": INF, "pt": Vector3.ZERO}

func _compute_gym_aim_point_from(ro: Vector3, rd: Vector3) -> Dictionary:
	var best_t := 20.0
	var best_pt := ro + rd * 20.0
	if sparring_active and sparring_partner and is_instance_valid(sparring_partner) and _spar_respawn_t <= 0.0:
		var sr := _ray_vs_cylinder(ro, rd, sparring_partner.feet_pos, 0.12, 1.88, 0.34, 65.0)
		if bool(sr["hit"]) and float(sr["t"]) > 0.55 and float(sr["t"]) < best_t:
			best_t = float(sr["t"])
			best_pt = sr["pt"]
	if dummy_root:
		var dr := _ray_vs_cylinder(ro, rd, dummy_pos, 0.45, 1.92, 0.275, 65.0)
		if bool(dr["hit"]) and float(dr["t"]) > 0.55 and float(dr["t"]) < best_t:
			best_t = float(dr["t"])
			best_pt = dr["pt"]
	if rd.y < -0.005 and ro.y > 0.05:
		var tg := -ro.y / rd.y
		if tg > 1.0 and tg < 65.0 and tg < best_t:
			best_t = tg
			best_pt = ro + rd * tg
	return {"pt": best_pt, "dist": best_t}

func _launch_player_arrow(charge: float, is_fire: bool) -> void:
	const GYM_ARROW_GRAV := 7.2
	var spd := lerpf(38.0, 74.0, clampf(charge, 0.18, 1.0))
	var dmg := roundf(lerpf(28.0, 62.0, clampf(charge, 0.15, 1.0)))
	var orig: Vector3
	var aim_pt: Vector3
	var dir: Vector3
	if cam_mode == "fp":
		var c_fwd := (-cam.global_transform.basis.z).normalized()
		var aim_info := _compute_gym_aim_point_from(cam.global_position, c_fwd)
		aim_pt = aim_info["pt"]
		orig = cam.global_position + c_fwd * 0.48
		dir = (aim_pt - orig).normalized()
	elif cam_mode == "tp":
		var c_fwd := (-cam.global_transform.basis.z).normalized()
		var c_right := cam.global_transform.basis.x.normalized()
		var aim_info := _compute_gym_aim_point_from(cam.global_position, c_fwd)
		aim_pt = aim_info["pt"]
		orig = soldier.feet_pos + Vector3(0.0, 1.56, 0.0) + c_right * 0.16 + c_fwd * 0.58
		dir = (aim_pt - orig).normalized()
	else:
		dir = Vector3(sin(soldier.facing_yaw), 0.0, cos(soldier.facing_yaw)).normalized()
		orig = soldier.feet_pos + Vector3(0.0, 1.44, 0.0) + dir * 0.55
		aim_pt = orig + dir * 14.0
	var zero_dist := clampf((aim_pt - orig).length(), 1.2, 28.0)
	var zero_t := zero_dist / maxf(24.0, spd)
	var vel := dir * spd + Vector3.UP * (0.5 * GYM_ARROW_GRAV * zero_t)
	soldier.trigger_bow_release()
	_spawn_gym_arrow(orig, vel, dmg, is_fire, true)
	if is_fire:
		fire_fx.emit_flight_wake(orig, vel)
		fire_fx.emit_flight_wake(orig, vel)
		_set_log(GameSettings.t("🔥 射出烈焰火箭！(蓄力 %d%% · 初速 %.0f m/s · 测距 %.1fm)", "Flaming arrow released! (Draw %d%% · %.0f m/s · %.1fm)") % [int(charge * 100.0), spd, zero_dist])

func _spawn_gym_arrow(orig: Vector3, vel: Vector3, dmg: float, is_fire := false, from_player := false) -> void:
	var node := arrow_ps.instantiate() as Node3D
	soldier.style_mark(node)
	var tr := MeshInstance3D.new()
	tr.mesh = trail_mesh
	tr.material_override = fire_trail_mat if is_fire else trail_mat
	node.add_child(tr)
	if is_fire:
		fire_fx.attach_arrow_flame(node, Vector3(0.0, 0.0, 0.35), 0.25, true)
	arrow_root.add_child(node)
	node.position = orig
	NordWeapons.update_flight_visual(node, tr, vel, 0.0, is_fire, 1.0, 7.2)
	arrows.append({"node": node, "trail": tr, "pos": orig, "vel": vel, "dmg": dmg, "age": 0.0, "fire": is_fire, "from_player": from_player})

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_TAB:
				if cam_mode != "orbit":
					_set_mouse_captured(not mouse_captured)
					_set_log(GameSettings.t("🎯 自由鼠标瞄准已开启（按 Tab/Esc 释放光标点左侧按钮）", "Free mouse aim ON (Tab/Esc to release cursor)") if mouse_captured else GameSettings.t("🖱 光标已释放：可点击左侧面板，点击画面中央或按 Tab 恢复自由瞄准", "Cursor free: click UI buttons, or click viewport / press Tab to aim"))
			KEY_ESCAPE:
				if mouse_captured:
					_set_mouse_captured(false)
					_set_log(GameSettings.t("🖱 光标已释放：可点击左侧面板，点击画面中央或按 Tab 恢复自由瞄准", "Cursor free: click UI buttons, or click viewport / press Tab to aim"))
			KEY_H:
				ui_panel.visible = not ui_panel.visible
			KEY_V:
				var next_cm := "tp" if cam_mode == "orbit" else ("fp" if cam_mode == "tp" else "orbit")
				_set_cam_mode(next_cm)
			KEY_F:
				_snap_face_closeup()
			KEY_X:
				var was_attack := combat_action.is_attack_active()
				combat_action.cancel(true)
				_melee_pending = false
				if was_attack:
					soldier.cancel_active_motion()
				var next_st := "bow" if soldier.weapon_stance == "shield" else ("sword_only" if soldier.weapon_stance == "bow" else "shield")
				if next_st == "bow":
					bow_action.on_enter_bow_stance(99)
				else:
					bow_action.on_leave_bow_stance()
				soldier.set_weapon_stance(next_st)
				fp_rig.set_stance(next_st, soldier.can_use_shield())
				combat_action.start("equip_bow" if next_st == "bow" else "equip_shield")
				fp_rig.sync_external_action(combat_action.fp_clip, 0.0, true)
				audio.play_2d("bow_equip" if soldier.weapon_stance == "bow" else "unsheathe_steel", -4.5, randf_range(0.96, 1.05))
				_refresh_btn_highlights()
			KEY_SPACE:
				if cam_mode == "fp" and soldier.on_ground:
					soldier.trigger_instant_jump(6.6)
					audio.play_2d("step_stone", -9.5, 0.86, 0.05, 40)
				else:
					soldier.trigger_jump()
			KEY_P:
				paused = not paused
				_refresh_btn_highlights()
			KEY_L:
				_apply_lighting((light_preset + 1) % 3)
			KEY_1:
				fire_frontal_arrow_test()
			KEY_2:
				fire_flank_arrow_test()
			KEY_3:
				show_marks()
			KEY_4:
				fire_incendiary_volley_test()
			KEY_R:
				clear_show()
				soldier.reset_full()
				if sparring_active:
					_respawn_sparring_partner()
				_set_log(GameSettings.t("已重置战士与演武场状态。", "Reset warrior and Training Grounds."))
			KEY_T:
				toggle_sparring(not sparring_active)
			KEY_CAPSLOCK:
				manual_walk_toggle = not manual_walk_toggle

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if cam_mode == "orbit":
				orbit_dist = maxf(0.55, orbit_dist - 0.22)
			elif cam_mode == "tp":
				_set_cam_mode("fp")
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if cam_mode == "orbit":
				orbit_dist = minf(6.5, orbit_dist + 0.22)
			elif cam_mode == "fp":
				_set_cam_mode("tp")
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if cam_mode == "orbit":
				dragging_orbit = mb.pressed
			else:
				if mb.pressed and not mouse_captured:
					_set_mouse_captured(true)
				if soldier.can_use_shield():
					if mb.pressed and not soldier.raising_shield:
						_parry_window = GYM_PARRY_WINDOW # 280ms Skyrim timed parry practice window in Gym!
						if combat_action.active and combat_action.can_block_cancel():
							combat_action.cancel(false)
							_melee_pending = false
							_attack_buf_t = 0.0
							soldier.cancel_active_motion()
					soldier.raising_shield = mb.pressed
				elif soldier.weapon_stance == "shield":
					soldier.raising_shield = false
				elif soldier.weapon_stance == "bow" and mb.pressed and bow_action.is_drawing():
					if bow_action.cancel_draw(99):
						soldier.set_bow_draw(false, 0.0)
						audio.play_2d("arrow_nock", -9.0, 0.82)
				dragging_orbit = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if cam_mode == "orbit":
				dragging_orbit = mb.pressed
			elif mb.pressed:
				if not mouse_captured:
					_set_mouse_captured(true)
					return
				_lmb_held = true
				_lmb_hold_t = 0.0
				_lmb_hold_upgraded = false
				if soldier.weapon_stance == "shield" or soldier.weapon_stance == "sword_only":
					if not combat_action.can_start_attack():
						_attack_buf_t = 0.18
						_attack_buf_bash = (soldier.raising_shield and soldier.can_use_shield())
						return
					if soldier.raising_shield and soldier.can_use_shield():
						var sp_b := combat_action.start("bash")
						_melee_pending = true
						soldier.trigger_action_clip(String(sp_b["tp_clip"]), float(sp_b["tp_rate"]))
						fp_rig.sync_external_action(combat_action.fp_clip, 0.0, true)
						audio.play_2d("shield_thunk", -2.0, 0.82)
					else:
						var is_hvy := Input.is_key_pressed(KEY_SHIFT)
						var act_kind := "heavy" if is_hvy else combat_action.next_light_combo_kind()
						var sp := combat_action.start(act_kind)
						_melee_pending = true
						soldier.trigger_action_clip(String(sp["tp_clip"]), float(sp["tp_rate"]))
						fp_rig.sync_external_action(combat_action.fp_clip, 0.0, true)
				elif soldier.weapon_stance == "bow":
					var gbres := bow_action.press_draw(99)
					if bool(gbres["started_draw"]):
						soldier.set_bow_draw(true, bow_action.draw_charge)
			else:
				_lmb_held = false
				_lmb_hold_t = 0.0
				_lmb_hold_upgraded = false
				if soldier.weapon_stance == "bow":
					var grres := bow_action.release_draw(99)
					if bool(grres["fired"]):
						var shot_charge := float(grres["charge"])
						soldier.set_bow_draw(false, 0.0)
						_release = bow_action.get_release_pulse()
						_nock = 0.0
						_launch_player_arrow(shot_charge, fire_arrows_enabled)
						audio.play_2d("bow_release", -2.0, 1.0)

	if event is InputEventMouseMotion and (dragging_orbit or mouse_captured):
		var mm := event as InputEventMouseMotion
		if cam_mode == "orbit":
			orbit_yaw -= mm.relative.x * 0.006
			orbit_pitch = clampf(orbit_pitch - mm.relative.y * 0.005, -0.85, 0.65)
		else:
			var aim_mul := lerpf(1.0, 0.80, soldier._smooth_draw) if (soldier.weapon_stance == "bow" and soldier._smooth_draw > 0.05) else 1.0
			aim_mul = lerpf(aim_mul, 0.54, _eagle_eye_w)
			_lag = (_lag + mm.relative * (0.0022 * aim_mul)).limit_length(0.18)
			fp_yaw -= mm.relative.x * (0.0028 * aim_mul)
			fp_pitch = clampf(fp_pitch - mm.relative.y * (0.0028 * aim_mul), -1.15, 0.80)

func _process(raw_dt: float) -> void:
	var ui_dt := minf(raw_dt, 0.05)
	_hitmarker_t = maxf(0.0, _hitmarker_t - ui_dt)
	_cam_shake = maxf(0.0, _cam_shake - ui_dt * 0.14)
	_fov_punch = lerpf(_fov_punch, 0.0, minf(1.0, ui_dt * 15.0))
	_parry_window = maxf(0.0, _parry_window - ui_dt)
	var hitstop_scale := 1.0
	if _hitstop_t > 0.0:
		_hitstop_t = maxf(0.0, _hitstop_t - ui_dt)
		hitstop_scale = 0.08
	var dt := 0.0 if paused else ui_dt * time_scale * hitstop_scale
	sim_time += dt
	court.step(sim_time)
	_lag = _lag.lerp(Vector2.ZERO,1.0-exp(-dt*13))
	if demo_action == "manual":
		bow_action.step(dt, 99, 1.4, soldier.weapon_stance == "bow")
		_release = bow_action.get_release_pulse()
		_nock = bow_action.nock_progress
		_held = bow_action.hold_time
		soldier.bow_has_arrow = bow_action.show_arrow(99)
		soldier._bow_nock_t = bow_action.nock_progress
		if soldier.weapon_stance == "bow":
			soldier.set_bow_draw(bow_action.is_drawing(), bow_action.draw_charge)
	else:
		_release = maxf(0.0,_release-dt*4.5)
		_nock = minf(1.0,_nock+dt*1.63)
		_held = minf(8,_held+dt) if soldier._bow_drawing else 0.0
		soldier.bow_has_arrow = true

	if torch_light and torch_light.light_energy > 0.1:
		var base_e := 6.8 if light_preset == 2 else 2.2
		torch_light.light_energy = base_e * (0.90 + 0.14 * sin(sim_time * 13.0))

	var move_mode := "idle"
	var target_yaw := soldier.facing_yaw
	if dt > 0.0:
		if demo_action != "manual":
			demo_timer += dt
			match demo_action:
				"idle":
					move_mode = "idle"
				"walk":
					move_mode = "walk"
				"run_open":
					move_mode = "run"
					soldier.raising_shield = false
				"sprint":
					move_mode = "sprint"
					soldier.raising_shield = false
				"block_idle":
					move_mode = "idle"
					soldier.raising_shield = true
				"block_walk":
					move_mode = "run"
					soldier.raising_shield = true
				"slash":
					move_mode = "idle"
					if demo_timer >= 0.78:
						demo_timer = 0.0
						soldier.trigger_slash(false)
				"chop":
					move_mode = "idle"
					if demo_timer >= 1.14:
						demo_timer = 0.0
						soldier.trigger_slash(true)
				"bash":
					move_mode = "idle"
					soldier.raising_shield = true
					if demo_timer >= 0.85:
						demo_timer = 0.0
						soldier.trigger_shield_bash()
				"bow_aim":
					move_mode = "idle"
					soldier.set_bow_draw(true, clampf(sin(demo_timer * 1.4) * 0.5 + 0.65, 0.2, 1.0))
				"jump":
					move_mode = "idle"
					if soldier.on_ground and demo_timer >= 1.75:
						demo_timer = 0.0
						soldier.trigger_jump()
		else:
			if Input.is_key_pressed(KEY_C) and soldier.can_use_shield():
				soldier.raising_shield = true
			elif not soldier.can_use_shield() or (cam_mode == "orbit" and not Input.is_key_pressed(KEY_C)):
				soldier.raising_shield = false
			var ax := Vector2(
				float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
				float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
			).limit_length(1.0)
			var raw_str := 0.0
			if ax.length_squared() > 0.01:
				var ref_yaw := orbit_yaw if cam_mode == "orbit" else fp_yaw
				var fwd := Vector3(-sin(ref_yaw), 0.0, -cos(ref_yaw))
				var rgt := Vector3(cos(ref_yaw), 0.0, -sin(ref_yaw))
				var move_dir := (fwd * ax.y + rgt * ax.x).normalized()
				raw_str = clampf(ax.x, -1.0, 1.0)
				var sprinting := Input.is_key_pressed(KEY_SHIFT) and ax.y > 0.15 and not soldier.raising_shield and not soldier._bow_drawing
				var spd := 1.24 if manual_walk_toggle else (4.45 if sprinting else (2.35 if (soldier.raising_shield or soldier._bow_drawing) else 3.45))
				move_mode = "walk" if manual_walk_toggle else ("sprint" if sprinting else "run")
				soldier.feet_pos.x = clampf(soldier.feet_pos.x + move_dir.x * spd * dt, -14.5, 14.5)
				soldier.feet_pos.z = clampf(soldier.feet_pos.z + move_dir.z * spd * dt, -14.5, 14.5)
				if soldier.on_ground and cam_mode != "orbit":
					_gym_stride_phase += spd * dt * (2.28 if sprinting else 2.52)
					var gh := int(floor(_gym_stride_phase / PI))
					if gh != _gym_step_half:
						_gym_step_half = gh
						audio.play_2d("step_stone", -7.5 if sprinting else -10.5, randf_range(0.94, 1.08), 0.05, 160)
				if cam_mode == "orbit":
					target_yaw = atan2(move_dir.x, move_dir.z)
				else:
					target_yaw = fp_yaw + PI
			elif cam_mode != "orbit":
				target_yaw = fp_yaw + PI
			_gym_strafe_in = lerpf(_gym_strafe_in, raw_str, minf(1.0, dt * 11.0))

		soldier.step(dt, move_mode, target_yaw, fp_pitch if cam_mode != "orbit" else 0.0)
		_step_sparring(dt)
		_step_melee_hit(dt)
		_step_arrows(dt)
		_step_dummy_burn(dt)
		_step_dummy_reaction(dt)
		_step_show(dt)
		vfx.step(dt)
		fire_fx.step(dt, sim_time)

	_update_camera(ui_dt, move_mode != "idle", move_mode == "sprint")
	_update_skyrim_hud()
	if status_lbl:
		var burn_tag := (GameSettings.t("  🔥灼烧 %.1fs", "  BURN %.1fs") % soldier.burn_timer) if soldier.burn_timer > 0.05 else ""
		status_lbl.text = GameSettings.t(
			"%s   ·   生命 %d/%d%s   盾 %d   |   附着 %d / %d     %.2f×  %d FPS",
			"%s  ·  HP %d/%d%s  Shield %d  |  Arrows %d / %d   %.2f×  %d FPS"
		) % [
			BenchmarkSoldier.skin_label(soldier.skin_key),
			int(soldier.hp), int(soldier.max_hp), burn_tag, int(soldier.shield_hp),
			soldier.stuck_shield_arrows.size(), soldier.stuck_body_arrows.size(),
			0.0 if paused else time_scale,
			int(Engine.get_frames_per_second())
		]

func _step_melee_hit(dt: float) -> void:
	if soldier.weapon_stance != "bow":
		if _lmb_held and not _lmb_hold_upgraded and combat_action.can_upgrade_to_heavy():
			_lmb_hold_t += dt
			if _lmb_hold_t >= 0.175:
				_lmb_hold_upgraded = true
				var hsp := combat_action.upgrade_to_heavy()
				if not hsp.is_empty():
					soldier.trigger_action_clip(String(hsp["tp_clip"]), float(hsp["tp_rate"]))
					fp_rig.sync_external_action(combat_action.fp_clip, combat_action.get_fp_u(), true)
		if _attack_buf_t > 0.0:
			_attack_buf_t = maxf(0.0, _attack_buf_t - dt)
			if combat_action.can_start_attack():
				_attack_buf_t = 0.0
				if _attack_buf_bash and soldier.raising_shield and soldier.can_use_shield():
					var sp_b := combat_action.start("bash")
					_melee_pending = true
					soldier.trigger_action_clip(String(sp_b["tp_clip"]), float(sp_b["tp_rate"]))
					fp_rig.sync_external_action(combat_action.fp_clip, 0.0, true)
					audio.play_2d("shield_thunk", -2.0, 0.82)
				else:
					var sp := combat_action.start(combat_action.next_light_combo_kind())
					_melee_pending = true
					soldier.trigger_action_clip(String(sp["tp_clip"]), float(sp["tp_rate"]))
					fp_rig.sync_external_action(combat_action.fp_clip, 0.0, true)
	var act_ev := combat_action.step(dt)
	_melee_pending = combat_action.is_attack_active() and not combat_action.hit_consumed
	if bool(act_ev["swoosh"]) and not bool(act_ev["bash"]):
		var fk := int(act_ev["fp_kind"])
		var is_hvy := bool(act_ev["heavy"])
		audio.play_2d("sword_swing", -2.0, 0.86 if is_hvy else randf_range(0.96, 1.05))
		var dir_v := (-cam.global_transform.basis.z) if cam_mode != "orbit" else Vector3(sin(soldier.facing_yaw), 0.0, cos(soldier.facing_yaw))
		if cam_mode != "fp":
			vfx.spawn_steel_arc(soldier.feet_pos + Vector3(0.0, 1.35, 0.0), dir_v, fk, is_hvy)
		if is_hvy and demo_action == "manual":
			var lunge_dir := Vector3(dir_v.x, 0.0, dir_v.z)
			if lunge_dir.length_squared() > 0.001:
				lunge_dir = lunge_dir.normalized()
				var step_d := 0.34
				if sparring_active and sparring_partner and is_instance_valid(sparring_partner) and _spar_respawn_t <= 0.0:
					var sp_d := Vector2(sparring_partner.feet_pos.x - soldier.feet_pos.x, sparring_partner.feet_pos.z - soldier.feet_pos.z).length()
					step_d = minf(step_d, maxf(0.0, sp_d - 1.15))
				if dummy_root:
					var dm_d := Vector2(dummy_pos.x - soldier.feet_pos.x, dummy_pos.z - soldier.feet_pos.z).length()
					step_d = minf(step_d, maxf(0.0, dm_d - 1.05))
				soldier.feet_pos.x = clampf(soldier.feet_pos.x + lunge_dir.x * step_d, -14.5, 14.5)
				soldier.feet_pos.z = clampf(soldier.feet_pos.z + lunge_dir.z * step_d, -14.5, 14.5)
	if bool(act_ev["hit"]):
		_try_melee_dummy_hit(bool(act_ev["heavy"]), bool(act_ev["bash"]))

func _try_melee_dummy_hit(is_heavy: bool, is_bash: bool) -> bool:
	var p_eye := cam.global_position if cam_mode != "orbit" else (soldier.feet_pos + Vector3(0.0, 1.48, 0.0))
	var p_pos := soldier.feet_pos + Vector3(0.0, 1.24, 0.0)
	var fwd := ((-cam.global_transform.basis.z) if cam_mode != "orbit" else Vector3(sin(soldier.facing_yaw), 0.0, cos(soldier.facing_yaw))).normalized()
	var fwd_xz := Vector3(fwd.x, 0.0, fwd.z)
	if fwd_xz.length_squared() > 1e-4:
		fwd_xz = fwd_xz.normalized()
	else:
		fwd_xz = Vector3(sin(soldier.facing_yaw), 0.0, cos(soldier.facing_yaw)).normalized()
	var max_reach := 2.45 if is_bash else (2.85 if is_heavy else 2.65)
	var cam_extra := (p_eye - (soldier.feet_pos + Vector3(0.0, 1.56, 0.0))).length() if cam_mode == "tp" else 0.0
	var max_ray_d := max_reach + cam_extra + 0.35

	# 1. Check Live AI Sparring Partner FIRST when sparring mode is active!
	if sparring_active and sparring_partner and is_instance_valid(sparring_partner) and _spar_respawn_t <= 0.0:
		var s_pos := sparring_partner.feet_pos + Vector3(0.0, 1.24, 0.0)
		var s_flat := Vector3(s_pos.x - p_pos.x, 0.0, s_pos.z - p_pos.z)
		var s_dist := s_flat.length()
		if s_dist <= max_reach:
			var s_ray := _ray_vs_cylinder(p_eye, fwd, sparring_partner.feet_pos, 0.12, 1.88, 0.38, max_ray_d)
			var s_to3d := (s_pos - p_eye).normalized()
			var s_cone_ok := (s_dist <= 0.65) or (fwd.dot(s_to3d) >= 0.86)
			if bool(s_ray["hit"]) or s_cone_ok:
				var hit_dir := s_flat.normalized() if s_dist > 0.05 else fwd_xz
				var hit_pt: Vector3
				var is_head := false
				if bool(s_ray["hit"]):
					hit_pt = s_ray["pt"]
					is_head = (not is_bash) and (hit_pt.y >= sparring_partner.feet_pos.y + 1.54)
				else:
					var aim_y := clampf(p_eye.y + fwd.y * maxf(0.6, s_dist), sparring_partner.feet_pos.y + 0.35, sparring_partner.feet_pos.y + 1.72)
					hit_pt = Vector3(sparring_partner.feet_pos.x, aim_y, sparring_partner.feet_pos.z) - hit_dir * 0.28
				var s_fwd := Vector3(sin(sparring_partner.facing_yaw), 0.0, cos(sparring_partner.facing_yaw)).normalized()
				var blocked := (sparring_partner.raising_shield and sparring_partner.shield_hp > 0.0 and _spar_stagger_t <= 0.0 and s_fwd.dot(-hit_dir) > 0.25)
				var dmg := 20.0 if is_bash else ((68.0 if is_heavy else 38.0) * (1.25 if is_head else 1.0))
				if cam_mode == "fp" and not is_bash:
					fp_rig.blade_contact(blocked, is_heavy)
				if blocked and not is_bash:
					if is_heavy:
						sparring_partner.shield_hp = maxf(0.0, sparring_partner.shield_hp - 54.0)
						sparring_partner.hp = maxf(0.0, sparring_partner.hp - 24.0)
						_spar_stagger_t = 0.80
						_spar_block_t = 0.0
						sparring_partner.raising_shield = false
						_spar_swing_pending = false
						sparring_partner.trigger_stagger(false)
						vfx.spawn_sparks(hit_pt, 16)
						vfx.spawn_wood_splinters(hit_pt, hit_dir, 12, true)
						audio.play_2d("sword_clash", -1.2, 0.84)
						_set_log(GameSettings.t("💥 重劈震开陪练敌盾！对方失衡硬直，立刻追击连斩！", "Heavy Chop broke opponent's guard! Follow up now!"))
					else:
						sparring_partner.shield_hp = maxf(0.0, sparring_partner.shield_hp - 26.0)
						sparring_partner.hp = maxf(1.0, sparring_partner.hp - 8.0)
						sparring_partner._impact_recoil = 0.28
						vfx.spawn_sparks(hit_pt, 11)
						vfx.spawn_wood_splinters(hit_pt, hit_dir, 5, false)
						audio.play_2d("sword_clash", -1.5, randf_range(0.96, 1.08))
						_set_log(GameSettings.t("🛡 陪练武士举盾格挡！用长按左键重劈或盾击破防！", "Opponent blocked! Hold LMB for Heavy Chop or Shield Bash!"))
				else:
					if is_bash:
						_spar_stagger_t = 1.10
						_spar_block_t = 0.0
						sparring_partner.raising_shield = false
						_spar_swing_pending = false
						sparring_partner.trigger_stagger(true)
						vfx.spawn_sparks(hit_pt, 12)
						vfx.spawn_wood_splinters(hit_pt, hit_dir, 7, false)
						audio.play_2d("shield_thunk", -1.0, 0.80)
						_set_log(GameSettings.t("🛡 盾击破防命中陪练武士！对方硬直 1.1 秒！", "Shield Bash staggered opponent for 1.1s!"))
					else:
						sparring_partner.hp = maxf(0.0, sparring_partner.hp - dmg)
						if is_heavy:
							_spar_stagger_t = maxf(_spar_stagger_t, 0.55)
							_spar_swing_pending = false
						sparring_partner.trigger_stagger(is_heavy)
						vfx.spawn_blood(hit_pt, hit_dir * 4.5, is_heavy or is_head)
						audio.play_2d("headshot" if is_head else "flesh_hit", -1.2, 0.86 if is_heavy else 1.05)
						audio.call_out("hurt", hit_pt, randf_range(0.88, 1.04))
						var head_tag := GameSettings.t("🎯爆头 ", "HEADSHOT ") if is_head else ""
						_set_log(GameSettings.t("⚔ %s命中陪练武士！伤害 -%d（剩余 %d/%d）", "%sHit sparring warrior for -%d (%d/%d HP)") % [head_tag, int(dmg), int(sparring_partner.hp), int(sparring_partner.max_hp)])
				_hitstop_t = 0.048 if is_heavy else (0.036 if is_bash else 0.028)
				_cam_shake = 0.022 if is_heavy else (0.018 if is_bash else 0.011)
				_fov_punch = minf(_fov_punch, -2.5 if is_heavy else (-1.6 if is_bash else -0.9))
				_hitmarker_t = 0.24
				if sparring_partner.hp <= 0.01:
					spar_ko_count += 1
					_spar_respawn_t = 2.2
					_spar_swing_pending = false
					sparring_partner.raising_shield = false
					sparring_partner.trigger_parry_recoil()
					audio.play_2d("warhorn", -8.0, 1.15)
					_set_log(GameSettings.t("🏆 击败陪练武士（累计胜场 %d · 弹反 %d）！2.2 秒后换下一兵种再战！", "Sparring victory! (Wins %d · Parries %d) Next warrior in 2.2s.") % [spar_ko_count, spar_parry_count])
				return true

	if not dummy_root:
		return false
	var d_pos := dummy_pos + Vector3(0.0, 1.24, 0.0)
	var flat := Vector3(d_pos.x - p_pos.x, 0.0, d_pos.z - p_pos.z)
	var dist := flat.length()
	if dist > max_reach:
		return false
	var d_ray := _ray_vs_cylinder(p_eye, fwd, dummy_pos, 0.45, 1.92, 0.32, max_ray_d)
	var d_to3d := (d_pos - p_eye).normalized()
	var d_cone_ok := (dist <= 0.65) or (fwd.dot(d_to3d) >= 0.86)
	if not bool(d_ray["hit"]) and not d_cone_ok:
		return false
	var hit_dir := flat.normalized() if dist > 0.05 else fwd_xz
	var hit_pt: Vector3
	var is_head := false
	if bool(d_ray["hit"]):
		hit_pt = d_ray["pt"]
		is_head = (not is_bash) and (hit_pt.y >= dummy_pos.y + 1.60)
	else:
		var aim_y := clampf(p_eye.y + fwd.y * maxf(0.6, dist), dummy_pos.y + 0.55, dummy_pos.y + 1.78)
		hit_pt = Vector3(dummy_pos.x, aim_y, dummy_pos.z) - hit_dir * 0.27
	var dmg := 18.0 if is_bash else roundf((58.0 if is_heavy else 32.0) * (1.30 if is_head else 1.0))
	dummy_hp = maxf(0.0, dummy_hp - dmg)
	if cam_mode == "fp" and not is_bash:
		fp_rig.blade_contact(false, is_heavy)
	vfx.spawn_sparks(hit_pt, 16 if is_heavy else 10)
	if dummy_burn_timer > 0.05 and fire_fx:
		fire_fx.spawn_fire_burst(hit_pt, false)
	audio.play_2d("shield_thunk" if is_bash else ("headshot" if is_head else "flesh_hit"), -1.5, 0.82 if is_heavy else (0.90 if is_bash else 1.05))
	_hitstop_t = 0.048 if is_heavy else (0.036 if is_bash else 0.030)
	_cam_shake = 0.022 if is_heavy else (0.018 if is_bash else 0.011)
	_fov_punch = minf(_fov_punch, -2.4 if is_heavy else (-1.6 if is_bash else -0.9))
	_hitmarker_t = 0.24
	if is_bash or is_heavy:
		vfx.spawn_wood_splinters(hit_pt, hit_dir, 9 if is_heavy else 6, is_heavy)
	_kick_dummy(Vector2(hit_dir.x, hit_dir.z), 7.8 if is_heavy else (6.5 if is_bash else 4.8))
	var atk_name := GameSettings.t("盾击猛撞", "Shield Bash") if is_bash else ((GameSettings.t("🎯爆头重劈", "HEADSHOT Heavy") if is_heavy else GameSettings.t("🎯爆头轻斩", "HEADSHOT Slash")) if is_head else (GameSettings.t("重劈破甲", "Heavy Chop") if is_heavy else GameSettings.t("轻斩连击", "Light Slash")))
	if dummy_hp <= 0.01:
		_dummy_respawn_t = 2.0
		_set_log(GameSettings.t("⚔ %s命中靶人(-%d)！靶人已击碎，2 秒后自动修复（按 R 可立即重置）", "%s shattered dummy (-%d)! Respawning in 2s (R to reset).") % [atk_name, int(dmg)])
	else:
		_set_log(GameSettings.t("⚔ %s命中草人靶！伤害 -%d（剩余血量 %d/200）", "%s hit straw dummy for -%d (%d/200 HP)") % [atk_name, int(dmg), int(dummy_hp)])
	return true

func _kick_dummy(dir_xz: Vector2, strength: float) -> void:
	if dir_xz.length_squared() < 0.001:
		dir_xz = Vector2(0.0, 1.0)
	_dummy_wobble_vel += dir_xz.normalized() * strength

func _step_dummy_reaction(dt: float) -> void:
	if dummy_root:
		var accel := -145.0 * _dummy_wobble - 11.5 * _dummy_wobble_vel
		_dummy_wobble_vel += accel * dt
		_dummy_wobble = (_dummy_wobble + _dummy_wobble_vel * dt).limit_length(0.32)
		dummy_root.rotation = Vector3(_dummy_wobble.y, 0.0, -_dummy_wobble.x)
	if _dummy_respawn_t > 0.0:
		_dummy_respawn_t -= dt
		if _dummy_respawn_t <= 0.0:
			dummy_hp = 200.0
			dummy_burn_timer = 0.0
			for da in dummy_arrows:
				if is_instance_valid(da):
					da.queue_free()
			dummy_arrows.clear()

func _update_skyrim_hud() -> void:
	if reticle_ctl:
		var show_ret := (cam_mode != "orbit" and demo_action == "manual")
		reticle_ctl.visible = show_ret
		if show_ret:
			reticle_ctl.queue_redraw()
	if dummy_hp_panel:
		if sparring_active and sparring_partner and is_instance_valid(sparring_partner):
			dummy_hp_panel.visible = true
			var s_ratio := clampf(sparring_partner.hp / maxf(1.0, sparring_partner.max_hp), 0.0, 1.0)
			dummy_hp_fill.size.x = maxf(0.0, 274.0 * s_ratio)
			dummy_hp_fill.color = Color(0.95, 0.42, 0.10, 0.98) if sparring_partner.burn_timer > 0.05 else Color(0.84, 0.22, 0.16, 0.96)
			var s_lbl := BenchmarkSoldier.skin_label(sparring_partner.skin_key)
			var st_tag := GameSettings.t(" ⚡破防硬直", " STAGGERED") if _spar_stagger_t > 0.05 else (GameSettings.t(" 🛡举盾", " GUARDING") if sparring_partner.raising_shield else "")
			dummy_hp_lbl.text = GameSettings.t("⚔ 陪练·%s · %d/%d%s (弹反%d)", "Sparring · %s · %d/%d%s (Parries %d)") % [s_lbl, int(sparring_partner.hp), int(sparring_partner.max_hp), st_tag, spar_parry_count]
		else:
			var show_bar := (dummy_hp < 199.5 or dummy_burn_timer > 0.05)
			dummy_hp_panel.visible = show_bar
			if show_bar:
				var ratio := clampf(dummy_hp / 200.0, 0.0, 1.0)
				dummy_hp_fill.size.x = maxf(0.0, 274.0 * ratio)
				dummy_hp_fill.color = Color(0.95, 0.42, 0.10, 0.98) if dummy_burn_timer > 0.05 else Color(0.76, 0.16, 0.12, 0.96)
				var burn_s := (GameSettings.t("   🔥灼烧 %.1fs", "  BURN %.1fs") % dummy_burn_timer) if dummy_burn_timer > 0.05 else ""
				dummy_hp_lbl.text = GameSettings.t("草人箭靶 · %d / 200%s", "Straw Dummy · %d / 200%s") % [int(dummy_hp), burn_s]

func _step_dummy_burn(dt: float) -> void:
	if dummy_burn_timer > 0.0:
		dummy_burn_timer = maxf(0.0, dummy_burn_timer - dt)
		dummy_burn_tick += dt
		if dummy_burn_tick >= 0.5:
			dummy_burn_tick -= 0.5
			dummy_hp = maxf(0.0, dummy_hp - 7.0)
		if dummy_burn_rig and is_instance_valid(dummy_burn_rig):
			dummy_burn_rig.visible = true
		fire_fx.emit_burn_embers(dummy_pos + Vector3(0.0, 1.32, 0.0))
	elif dummy_burn_rig and is_instance_valid(dummy_burn_rig):
		dummy_burn_rig.visible = false

func _step_arrows(dt: float) -> void:
	for i in range(arrows.size() - 1, -1, -1):
		var a: Dictionary = arrows[i]
		a["age"] = float(a["age"]) + dt
		var prev: Vector3 = a["pos"]
		var vel: Vector3 = a["vel"]
		var is_fire: bool = bool(a.get("fire", false))
		var from_player: bool = bool(a.get("from_player", false))
		var pos: Vector3 = prev + vel * dt - Vector3.UP * (0.5 * 7.2 * dt * dt)
		vel.y -= 7.2 * dt
		a["pos"] = pos
		a["vel"] = vel
		var node: Node3D = a["node"]
		node.position = pos
		NordWeapons.update_flight_visual(node, a["trail"], vel, float(a["age"]), is_fire, 1.0, 7.2)
		if is_fire:
			fire_fx.emit_flight_wake(pos, vel)

		var hit := false
		# 0. Check hit on Live AI Sparring Partner if active!
		if from_player and sparring_active and sparring_partner and is_instance_valid(sparring_partner) and _spar_respawn_t <= 0.0:
			var s_surf := sparring_partner.test_shield(prev, pos)
			var s_samp := sparring_partner.marks.trace(prev, pos)
			if s_surf.is_finite() or not s_samp.is_empty():
				var s_part := String(s_samp.get("part", "Spine01"))
				var s_pt: Vector3 = sparring_partner.shield_node.to_global(s_surf) if s_surf.is_finite() else s_samp["pos"]
				var s_res := sparring_partner.receive_arrow_hit(vel, s_pt, float(a["dmg"]), s_part == "Head", arrow_ps, s_part, s_surf, is_fire)
				_hitmarker_t = 0.26
				if bool(s_res["blocked"]):
					vfx.spawn_sparks(s_pt, 12)
					vfx.spawn_wood_splinters(s_pt, vel, 6, false)
					audio.play_2d("shield_thunk", -2.5, randf_range(0.92, 1.08))
					_set_log(GameSettings.t("🛡 陪练武士举盾挡箭（-%d），盾面插箭 %d 支！", "Opponent blocked arrow (-%d), %d pinned on shield!") % [int(s_res["dmg"]), sparring_partner.stuck_shield_arrows.size()])
				else:
					vfx.spawn_blood(s_pt, vel, s_part == "Head")
					if is_fire:
						fire_fx.spawn_fire_burst(s_pt, true)
					audio.play_2d("headshot" if s_part == "Head" else "flesh_hit", -2.0, 1.0)
					_set_log(GameSettings.t("🏹 %s命中陪练武士！剩余血量 %d/%d", "%s hit opponent! (%d/%d HP)") % [GameSettings.t("🎯爆头", "HEADSHOT") if s_part == "Head" else GameSettings.t("箭矢", "Arrow"), int(sparring_partner.hp), int(sparring_partner.max_hp)])
				if sparring_partner.hp <= 0.01:
					spar_ko_count += 1
					_spar_respawn_t = 2.2
					sparring_partner.trigger_parry_recoil()
				hit = true

		# 1. Exact swept ray-vs-cylinder surface hit on Courtyard Target Dummy (ZERO parallax/vertical shift!)
		if not hit and from_player and dummy_root:
			var seg_v := pos - prev
			var seg_len := seg_v.length()
			var d_hit := _ray_vs_cylinder(prev, seg_v / maxf(1e-6, seg_len), dummy_pos, 0.48, 1.96, 0.285, seg_len) if seg_len > 1e-6 else {"hit": false}
			if bool(d_hit["hit"]):
				var surf_p: Vector3 = d_hit["pt"]
				var bull_dist := Vector2(surf_p.x - dummy_pos.x, surf_p.y - (dummy_pos.y + 1.26)).length()
				var is_bullseye := bull_dist <= 0.065
				var is_head := surf_p.y >= dummy_pos.y + 1.60
				var dmg := roundf(float(a["dmg"]) * (1.25 if (is_bullseye or is_head) else 1.0))
				var fire_dmg := 18.0 if is_fire else 0.0
				dummy_hp = maxf(0.0, dummy_hp - (dmg + fire_dmg))
				_hitmarker_t = 0.26
				_cam_shake = maxf(_cam_shake, 0.008)
				var stuck := arrow_ps.instantiate() as Node3D
				soldier.style_mark(stuck)
				dummy_root.add_child(stuck)
				var d_n := vel.normalized()
				_kick_dummy(Vector2(d_n.x, d_n.z), 4.6 if is_fire else 3.4)
				stuck.global_position = surf_p - d_n * 0.28
				stuck.global_basis = Basis.looking_at(d_n, Vector3.UP if absf(d_n.y) < 0.96 else Vector3.RIGHT, true)
				if is_fire:
					fire_fx.attach_arrow_flame(stuck, Vector3(0.0, 0.0, 0.24), 0.22, false)
					fire_fx.spawn_fire_burst(surf_p, true)
					dummy_burn_timer = 6.0
					audio.play_2d("headshot" if (is_bullseye or is_head) else "shield_thunk", -2.5, 0.92)
					var tag_f := GameSettings.t("🎯十环靶心！", "BULLSEYE! ") if is_bullseye else (GameSettings.t("🎯爆头！", "HEADSHOT! ") if is_head else "")
					_set_log(GameSettings.t("🔥 %s火箭命中靶人！穿刺 -%d + 火焰爆燃 -%d，起火灼烧 6 秒（%d/200）", "%sFlaming arrow hit dummy! (-%d + -%d fire · %d/200 HP)") % [tag_f, int(dmg), int(fire_dmg), int(dummy_hp)])
				else:
					vfx.spawn_sparks(surf_p, 10 if is_bullseye else 8)
					audio.play_2d("headshot" if (is_bullseye or is_head) else "shield_thunk", -3.0, 1.05)
					var tag_n := GameSettings.t("🎯十环靶心！", "BULLSEYE! ") if is_bullseye else (GameSettings.t("🎯爆头！", "HEADSHOT! ") if is_head else "")
					_set_log(GameSettings.t("🏹 %s箭矢命中靶人！伤害 -%d（剩余血量 %d/200）", "%sArrow hit dummy for -%d (%d/200 HP)") % [tag_n, int(dmg), int(dummy_hp)])
				dummy_arrows.append(stuck)
				if dummy_arrows.size() > 16:
					dummy_arrows.pop_front().queue_free()
				hit = true

		# 2. Check hit on the Benchmark Soldier (for incoming test arrows!)
		if not hit and not from_player:
			var surface := soldier.test_shield(prev, pos)
			var sample := soldier.marks.trace(prev, pos)
			if surface.is_finite() or not sample.is_empty():
				var part := String(sample.get("part", "Spine01"))
				pos = soldier.shield_node.to_global(surface) if surface.is_finite() else sample["pos"]
				var res := soldier.receive_arrow_hit(vel, pos, float(a["dmg"]), part == "Head", arrow_ps, part, surface, is_fire)
				if bool(res["blocked"]):
					vfx.spawn_sparks(pos, 14)
					vfx.spawn_wood_splinters(pos, vel, 6, false)
					if is_fire:
						fire_fx.spawn_fire_burst(pos, false)
						_set_log(GameSettings.t("🛡🔥 顶盾挡下火箭！减伤84%%(-%d) + 灼热穿透(-%d火伤)，火箭已燃着插在盾面（共%d支）！", "Shield blocked flaming arrow! 84%% reduced (-%d, +%d burn), %d pinned.") % [int(res["dmg"]), int(res["fire_dmg"]), soldier.stuck_shield_arrows.size()])
					else:
						_set_log(GameSettings.t("🛡 正面顶盾格挡成功！(dot=%.2f) 减伤84%%仅震伤 -%d，箭矢已插在盾面（共%d支）", "Frontal shield block! (dot=%.2f) -%d chip, %d pinned.") % [float(res["front_dot"]), int(res["dmg"]), soldier.stuck_shield_arrows.size()])
					audio.play_2d("shield_thunk", -2.5, randf_range(0.90, 1.08))
					combat_action.start("block_hit")
					if cam_mode == "fp":
						fp_rig.sync_external_action(combat_action.fp_clip, 0.0, true)
				else:
					vfx.spawn_blood(pos, vel, false)
					if is_fire:
						fire_fx.spawn_fire_burst(pos, true)
						_set_log(GameSettings.t("💥🔥 火箭穿肉爆燃！物理 -%d + 火焰爆燃 -%d，角色起火持续灼烧 5 秒 (12火伤/秒)！", "Unblocked flaming arrow! -%d pierce + -%d fire, burning 5s (12/s).") % [int(res["dmg"]), int(res["fire_dmg"])])
					else:
						_set_log(GameSettings.t("💥 侧面/未举盾穿肉命中！(dot=%.2f) 0%% 格挡，全额伤害 -%d！", "Flank/Unblocked hit! (dot=%.2f) 0%% block, full -%d dmg.") % [float(res["front_dot"]), int(res["dmg"])])
					audio.play_2d("flesh_hit", -2.0, 1.0)
				hit = true

		# 3. Ground/wall plant with lingering ground fire!
		if not hit and pos.y <= 0.05:
			if from_player or is_fire:
				fire_fx.plant_ground_fire_arrow(arrow_ps, soldier, Vector3(pos.x, 0.05, pos.z), vel, is_fire)
			hit = true

		if hit or float(a["age"]) > 3.2:
			node.queue_free()
			arrows.remove_at(i)

func _snap_face_closeup() -> void:
	_set_cam_mode("orbit")
	orbit_dist = .87
	orbit_yaw = 0.22
	orbit_pitch = -0.02
	_set_log(GameSettings.t("面部特写    /    拖动查看侧面，切换角色对比。", "Face close-up  /  Drag to orbit, switch classes to compare."))

func _snap_fullbody() -> void:
	_set_cam_mode("orbit")
	orbit_dist = 3.12
	orbit_yaw = 0.42
	orbit_pitch = -0.14
	_set_log(GameSettings.t("全身检视    /    向前滚动会自动对准脸部。", "Full body  /  Scroll forward to zoom onto face."))

func _update_camera(dt: float, moving: bool, sprinting := false) -> void:
	cam.h_offset = -orbit_dist*.255 if cam_mode=="orbit" and ui_panel.visible else 0.0
	if soldier.shield_node:
		soldier.shield_node.visible = soldier.weapon_stance=="shield" and soldier.shield_hp>0 and (cam_mode!="orbit" or orbit_dist>1.16)
	var spr_fov := 3.6 if (sprinting and not soldier._bow_drawing) else 0.0
	if cam_mode == "orbit":
		cam.fov = lerpf(cam.fov, 38.0 if orbit_dist < 1.1 else 46.0, minf(1.0, dt * 8.0))
		# Zooming in below 1.2m naturally elevates focus to eye/head level (1.66m) for crisp Skyrim face inspection!
		var focus_y := lerpf(1.72, 1.02, smoothstep(.94,2.70,orbit_dist))
		var focus := soldier.feet_pos + Vector3(0.0, focus_y, 0.0)
		var off := Vector3(
			sin(orbit_yaw) * cos(orbit_pitch),
			-sin(orbit_pitch),
			cos(orbit_yaw) * cos(orbit_pitch)
		) * orbit_dist
		cam.look_at_from_position(focus + off, focus, Vector3.UP)
	elif cam_mode == "tp":
		var tp_fov := lerpf(60.0 + spr_fov, 48.0, soldier._smooth_draw if soldier.weapon_stance == "bow" else 0.0) + _fov_punch
		cam.fov = lerpf(cam.fov, tp_fov, minf(1.0, dt * 11.0))
		var b := Basis.from_euler(Vector3(fp_pitch, fp_yaw, 0.0), EULER_ORDER_YXZ)
		var fwd := -b.z
		var right := Vector3(cos(fp_yaw), 0.0, -sin(fp_yaw))
		var shoulder_g := lerpf(0.56, 0.22, soldier._smooth_draw if soldier.weapon_stance == "bow" else 0.0)
		var pivot := soldier.feet_pos + Vector3(0.0, 1.66, 0.0) + right * shoulder_g
		var tp_d := lerpf(2.25, 1.75, soldier._smooth_draw if soldier.weapon_stance == "bow" else 0.0)
		cam.position = pivot - fwd * tp_d
		cam.position.y = maxf(cam.position.y, soldier.feet_pos.y + 0.5)
		cam.rotation_order = EULER_ORDER_YXZ
		var sh_tp := Vector3(sin(sim_time * 92.0) * _cam_shake, cos(sim_time * 79.0) * _cam_shake * 0.7, 0.0) if _cam_shake > 0.0005 else Vector3.ZERO
		cam.rotation = Vector3(fp_pitch, fp_yaw, 0.0) + sh_tp
	else:
		var eagle_on := (soldier.weapon_stance == "bow" and bow_action.is_drawing() and bow_action.draw_charge >= 0.35 and Input.is_key_pressed(KEY_SHIFT))
		_eagle_eye_w = lerpf(_eagle_eye_w, 1.0 if eagle_on else 0.0, 1.0 - exp(-dt * 10.5))
		var guard_fov := -3.2 if (soldier.raising_shield and soldier.can_use_shield()) else 0.0
		var bow_fov := lerpf(56.0, 41.5, _eagle_eye_w)
		var fp_fov := lerpf(66.0 + spr_fov + guard_fov, bow_fov, soldier._smooth_draw if soldier.weapon_stance == "bow" else 0.0) + _fov_punch
		cam.fov = lerpf(cam.fov, fp_fov, minf(1.0, dt * 12.0))
		fp_rig.visible = true
		fp_rig.set_stance(soldier.weapon_stance, soldier.can_use_shield())
		fp_rig.sync_external_action(combat_action.fp_clip, combat_action.get_fp_u(), combat_action.active)
		_sync_marks()
		dt = 0.0 if paused else dt*time_scale
		_walk = lerpf(_walk, 1.0 if moving and soldier.on_ground else 0.0, 1.0-exp(-dt*12))
		_fp_dip = lerpf(_fp_dip, soldier.land_dip*.46 + (.056 if soldier.takeoff>0 else 0.0),1.0-exp(-dt*22))
		cam.position = soldier.feet_pos + Vector3(0,1.72-_fp_dip+.012*_walk*sin(sim_time*14),0)
		cam.rotation_order = EULER_ORDER_YXZ
		var sh_fp := Vector3(sin(sim_time * 92.0) * _cam_shake, cos(sim_time * 79.0) * _cam_shake * 0.7, 0.0) if _cam_shake > 0.0005 else Vector3.ZERO
		var bob := _walk
		var hold_chg := clampf(_lmb_hold_t / 0.175, 0.0, 1.0) if (_lmb_held and not _lmb_hold_upgraded and combat_action.can_upgrade_to_heavy()) else 0.0
		_gym_strafe_roll = lerpf(_gym_strafe_roll, 0.0 if soldier._bow_drawing else (-_gym_strafe_in * 0.017), minf(1.0, dt * 10.0))
		if soldier.weapon_stance == "bow":
			var aim_b := Basis.from_euler(Vector3(fp_pitch, fp_yaw, 0.0), EULER_ORDER_YXZ)
			var aim_d := float(_compute_gym_aim_point_from(cam.position, -aim_b.z)["dist"])
			fp_rig.update_bow_state(soldier._smooth_draw, _release, _nock, smoothstep(3.0,8.0,_held), bob, sim_time, _lag, dt, sprinting, soldier.bow_has_arrow, _gym_strafe_in, soldier.vel_y, _gym_stride_phase, _eagle_eye_w, aim_d)
		else:
			fp_rig.update_shield_state(soldier.raising_shield, bob, sim_time, _lag, dt, sprinting, _gym_strafe_in, soldier.vel_y, _gym_stride_phase, hold_chg)
		cam.rotation = Vector3(fp_pitch, fp_yaw, _gym_strafe_roll) + sh_fp + fp_rig.get_camera_rot_offset()

func clear_show() -> void:
	_show_count = 0
	for a in arrows:
		a["node"].queue_free()
	arrows.clear()
	soldier.clear_arrows()
	dummy_hp = 200.0
	dummy_burn_timer = 0.0
	dummy_burn_tick = 0.0
	_dummy_wobble = Vector2.ZERO
	_dummy_wobble_vel = Vector2.ZERO
	_dummy_respawn_t = 0.0
	_hitstop_t = 0.0
	_cam_shake = 0.0
	_hitmarker_t = 0.0
	combat_action.cancel(true)
	_melee_pending = false
	if dummy_root and is_instance_valid(dummy_root):
		dummy_root.rotation = Vector3.ZERO
	if dummy_burn_rig and is_instance_valid(dummy_burn_rig):
		dummy_burn_rig.visible = false
	for da in dummy_arrows:
		if is_instance_valid(da):
			da.queue_free()
	dummy_arrows.clear()
	if fire_fx:
		fire_fx.clear_all()
	_sync_marks()

func show_marks() -> void:
	clear_show()
	_set_cam_mode("orbit")
	_snap_fullbody()
	soldier.set_weapon_stance("sword_only")
	_set_demo_action("idle")
	_show_count=24
	_show_elapsed=.08
	_set_log(GameSettings.t("外观演示   /   24 支箭随骨骼移动，生命值不变。切换跑跳检查跟随。", "24-arrow bone-tracking showcase (HP unchanged). Test walk/jump!"))

func _step_show(dt: float) -> void:
	if _show_count<=0:return
	_show_elapsed+=dt
	if _show_elapsed<.078:return
	_show_elapsed-=.078
	var i:=24-_show_count
	_show_count-=1
	var list:=soldier.marks.parts
	if list.size()<2:return
	var seg: Array=list[i%(list.size()-1)]
	var p:=soldier.marks.point(seg[1]).lerp(soldier.marks.point(seg[2]),.24+.48*float(i%2))
	var normal:=soldier.global_basis * Vector3(.52*sin(i*2.4),.1+.15*cos(i*1.3),1).normalized()
	soldier.place_body_mark(seg[0],p+normal*float(seg[3])*.88,-normal,arrow_ps)

func _sync_marks() -> void:
	var src:=soldier.stuck_shield_arrows
	var latest: Node3D=null if src.is_empty() else src.back()
	if latest==_copy_source and src.size()==_shield_copies.size():return
	_copy_source=latest
	for a in _shield_copies:a.queue_free()
	_shield_copies.clear()
	for a in src:
		var copy := arrow_ps.instantiate() as Node3D
		soldier.style_mark(copy)
		fp_rig.shield_node.add_child(copy)
		copy.transform = a.transform
		if bool(a.get_meta("fire", false)) and fire_fx:
			fire_fx.attach_arrow_flame(copy, Vector3(0.0, 0.0, 0.26), 0.14, false)
		_shield_copies.append(copy)

func _sync_fp_arm_style(skin_key: String) -> void:
	if fp_rig:
		fp_rig.apply_archetype_style(skin_key)

func toggle_sparring(enable: bool) -> void:
	if enable == sparring_active:
		return
	sparring_active = enable
	if enable:
		_set_demo_action("manual")
		if cam_mode == "orbit":
			_set_cam_mode("fp")
			fp_yaw = PI
			fp_pitch = -0.06
		_respawn_sparring_partner()
		_set_log(GameSettings.t("⚔ 活兵陪练已开启！左键3段连斩 · Shift+左键重劈破盾 · 右键时机精准弹反(可震开硬直) · 按 T 关闭。", "Live Sparring ON! LMB 3-hit combo · Shift+LMB Guard Break · Timed RMB Parry · Press T to stop."))
	else:
		_clear_sparring_partner()
		_set_log(GameSettings.t("已收起活兵陪练，恢复自由检视与草人靶演武。", "Live Sparring OFF. Returned to free inspection & target dummy."))
	_refresh_btn_highlights()

func _clear_sparring_partner() -> void:
	_spar_swing_pending = false
	_spar_respawn_t = 0.0
	if sparring_partner and is_instance_valid(sparring_partner):
		BenchmarkSoldier.detach_materials(sparring_partner)
		sparring_partner.queue_free()
	sparring_partner = null

func _respawn_sparring_partner() -> void:
	_clear_sparring_partner()
	var sk := _spar_archetypes[_spar_arch_idx % _spar_archetypes.size()]
	_spar_arch_idx += 1
	sparring_partner = BenchmarkSoldier.new()
	sparring_partner.name = "GymSparringPartner"
	sparring_partner.fire_fx = fire_fx
	sparring_partner.fire_arrows_enabled = false
	sparring_partner.allow_lethal = false
	sparring_partner.enemy_team = true
	add_child(sparring_partner)
	sparring_partner.setup(pbr, sk)
	sparring_partner.max_hp = 260.0
	sparring_partner.hp = 260.0
	sparring_partner.max_shield_hp = 200.0
	sparring_partner.shield_hp = 200.0
	sparring_partner.set_weapon_stance("shield")
	var fwd := Vector3(sin(soldier.facing_yaw), 0.0, cos(soldier.facing_yaw)).normalized()
	if fwd.length_squared() < 0.01:
		fwd = Vector3(0.0, 0.0, 1.0)
	var sp_p := soldier.feet_pos + fwd * 3.1
	sp_p.x = clampf(sp_p.x, -12.0, 12.0)
	sp_p.z = clampf(sp_p.z, -12.0, 12.0)
	sparring_partner.feet_pos = Vector3(sp_p.x, 0.0, sp_p.z)
	sparring_partner.ground_y = 0.0
	sparring_partner.facing_yaw = atan2(-fwd.x, -fwd.z)
	sparring_partner.rotation.y = sparring_partner.facing_yaw
	_spar_atk_cd = 1.25
	_spar_stagger_t = 0.0
	_spar_block_t = 0.6
	_spar_respawn_t = 0.0
	_spar_swing_pending = false

func _step_sparring(dt: float) -> void:
	if not sparring_active or not sparring_partner or not is_instance_valid(sparring_partner):
		return
	if _spar_respawn_t > 0.0:
		_spar_respawn_t -= dt
		sparring_partner.step(dt, "idle", sparring_partner.facing_yaw, 0.0)
		if _spar_respawn_t <= 0.0:
			_respawn_sparring_partner()
		return

	_spar_atk_cd = maxf(0.0, _spar_atk_cd - dt)
	_spar_stagger_t = maxf(0.0, _spar_stagger_t - dt)
	_spar_block_t = maxf(0.0, _spar_block_t - dt)
	_spar_strafe_t -= dt
	if _spar_strafe_t <= 0.0:
		_spar_strafe_t = randf_range(1.2, 2.3)
		_spar_strafe_sign = -_spar_strafe_sign

	var delta := soldier.feet_pos - sparring_partner.feet_pos
	var flat := Vector3(delta.x, 0.0, delta.z)
	var dist := flat.length()
	var face_y := atan2(flat.x, flat.z) if dist > 0.05 else sparring_partner.facing_yaw

	if _spar_swing_pending:
		_spar_swing_timer -= dt
		if _spar_swing_timer <= 0.0:
			_spar_swing_pending = false
			_resolve_sparring_swing(flat, dist)

	var move_mode := "idle"
	if _spar_stagger_t > 0.0:
		sparring_partner.raising_shield = false
	elif dist > 2.25:
		var dir_n := flat.normalized()
		var spd := 2.75 if dist < 4.5 else 3.35
		sparring_partner.raising_shield = (dist < 4.2 and _spar_block_t > 0.0)
		sparring_partner.feet_pos.x = clampf(sparring_partner.feet_pos.x + dir_n.x * spd * dt, -14.0, 14.0)
		sparring_partner.feet_pos.z = clampf(sparring_partner.feet_pos.z + dir_n.z * spd * dt, -14.0, 14.0)
		move_mode = "run"
	else:
		if _spar_atk_cd <= 0.0 and not _spar_swing_pending:
			_spar_swing_heavy = (randf() < 0.28)
			sparring_partner.raising_shield = false
			sparring_partner.trigger_slash(_spar_swing_heavy)
			_spar_swing_pending = true
			_spar_swing_timer = 0.34 if _spar_swing_heavy else 0.28
			_spar_atk_cd = randf_range(1.45, 2.20)
			_spar_block_t = randf_range(0.65, 1.35)
			audio.play_3d("sword_swing", sparring_partner.feet_pos + Vector3(0.0, 1.3, 0.0), -4.0, 0.88 if _spar_swing_heavy else 1.04, 0.08, 40)
		else:
			sparring_partner.raising_shield = (_spar_block_t > 0.0 and not _spar_swing_pending)
			var move_v := Vector3.ZERO
			if dist < 1.55 and dist > 0.05:
				move_v = -flat.normalized() * 1.35
			elif dist > 0.05:
				move_v = Vector3(flat.z, 0.0, -flat.x).normalized() * (_spar_strafe_sign * 1.15)
			if move_v.length_squared() > 0.01:
				sparring_partner.feet_pos.x = clampf(sparring_partner.feet_pos.x + move_v.x * dt, -14.0, 14.0)
				sparring_partner.feet_pos.z = clampf(sparring_partner.feet_pos.z + move_v.z * dt, -14.0, 14.0)
				move_mode = "walk"

	sparring_partner.step(dt, move_mode, face_y, 0.0)

func _resolve_sparring_swing(flat: Vector3, dist: float) -> void:
	if dist > 2.65:
		return
	var p_fwd := (-cam.global_transform.basis.z) if cam_mode != "orbit" else Vector3(sin(soldier.facing_yaw), 0.0, cos(soldier.facing_yaw))
	var p_fwd_xz := Vector3(p_fwd.x, 0.0, p_fwd.z).normalized()
	var incoming := -flat.normalized() if dist > 0.05 else p_fwd_xz
	var front_dot := p_fwd_xz.dot(incoming)
	var blocking := (soldier.weapon_stance == "shield" and soldier.raising_shield and soldier.shield_hp > 0.0 and front_dot > 0.25)
	var clash_pt := soldier.feet_pos + Vector3(0.0, 1.28, 0.0) + p_fwd_xz * 0.62

	if blocking:
		if _parry_window > 0.0:
			_parry_window = 0.0
			spar_parry_count += 1
			_spar_stagger_t = 1.45
			_spar_block_t = 0.0
			sparring_partner.raising_shield = false
			sparring_partner.trigger_parry_recoil()
			combat_action.start("parry")
			if cam_mode == "fp":
				fp_rig.sync_external_action(combat_action.fp_clip, 0.0, true)
			vfx.spawn_sparks(clash_pt, 22)
			vfx.spawn_wood_splinters(clash_pt, -p_fwd_xz, 7, false)
			audio.play_2d("sword_clash", -0.8, randf_range(1.14, 1.24))
			audio.play_2d("parry_ring", -1.8, randf_range(0.97, 1.05))
			_hitstop_t = 0.055
			_cam_shake = 0.020
			_fov_punch = minf(_fov_punch, -3.0)
			_hitmarker_t = 0.28
			_set_log(GameSettings.t("✨ 完美弹反陪练武士（累计弹反 %d 次）！对方胸口大开硬直 1.4 秒，立刻重劈反杀！", "PERFECT PARRY! (%d total) Opponent staggered 1.4s — counterattack!") % spar_parry_count)
		else:
			combat_action.start("block_hit")
			if cam_mode == "fp":
				fp_rig.sync_external_action(combat_action.fp_clip, 0.0, true)
			vfx.spawn_sparks(clash_pt, 12)
			vfx.spawn_wood_splinters(clash_pt, -p_fwd_xz, 5, false)
			audio.play_2d("sword_clash", -1.5, randf_range(0.90, 1.06))
			_cam_shake = 0.015
			_set_log(GameSettings.t("🛡 稳健举盾挡下攻击！（提示：在敌人挥剑落下的瞬间按右键可触发【完美弹反】！）", "Blocked attack! (Tip: press RMB right on impact for a Perfect Parry!)"))
	else:
		var dmg := 24.0 if _spar_swing_heavy else 15.0
		soldier.hp = maxf(45.0, soldier.hp - dmg)
		if combat_action.is_attack_active() and not combat_action.hit_consumed:
			combat_action.cancel(false)
			_melee_pending = false
			soldier.cancel_active_motion()
		soldier.trigger_stagger(false)
		vfx.spawn_blood(clash_pt, flat.normalized() * 3.5, false)
		audio.play_2d("flesh_hit", -1.5, randf_range(0.92, 1.04))
		_cam_shake = 0.022
		_set_log(GameSettings.t("💥 被陪练武士砍中（-%d，演武场自动保底回血）！按住右键可举盾格挡或弹反！", "Hit by sparring warrior (-%d, auto-heal floor active). Hold RMB to block/parry!") % int(dmg))

func _exit_tree() -> void:
	_set_mouse_captured(false)
	_clear_sparring_partner()
	BenchmarkSoldier.detach_materials(self)
	BenchmarkSoldier.clear_shared_caches()
