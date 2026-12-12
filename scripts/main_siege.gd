extends Node3D

const GRAVITY := 18.5
const MAX_ACTIVE_ENEMIES := 86
const Rules := preload("res://scripts/siege_rules.gd")
var battle := Rules.new()
var difficulty := 1
var volley_queue: Array[Dictionary] = []
var director_time := 0.0
var director_shot := 0
var free_yaw := PI
var free_pitch := -0.28
var free_pos := Vector3(-9,14,2)
var aim_lag := Vector2.ZERO
var hud_refresh := 0.0
var last_footstep := 0
const MAX_ENEMY_RANGED := 10
const MAX_WALL_DEFENDERS := 68
const MAX_CORPSES := 36
const MAX_WORLD_ARROWS := 180

const ENEMY_SPECS := {
	"levy":      {"name": "帝国征召兵",   "hp": 60.0,  "armor": 4.0,  "dmg": 16.0, "speed": 4.1, "climb_speed": 1.9, "has_shield": false, "shield_hp": 0.0,   "bounty": 8,   "is_ranged": false},
	"shieldman": {"name": "帝国盾步兵",   "hp": 115.0, "armor": 15.0, "dmg": 24.0, "speed": 3.4, "climb_speed": 1.6, "has_shield": true,  "shield_hp": 95.0,  "bounty": 13,  "is_ranged": false},
	"archer":    {"name": "帝国神射手",   "hp": 72.0,  "armor": 6.0,  "dmg": 26.0, "speed": 3.8, "climb_speed": 1.6, "has_shield": false, "shield_hp": 0.0,   "bounty": 22,  "is_ranged": true, "cooldown": 1.85},
	"crossbow":  {"name": "帝国重弩手",   "hp": 115.0, "armor": 18.0, "dmg": 40.0, "speed": 3.2, "climb_speed": 1.4, "has_shield": false, "shield_hp": 0.0,   "bounty": 28,  "is_ranged": true, "cooldown": 2.35},
	"berserker": {"name": "攀城狂战士",   "hp": 145.0, "armor": 10.0, "dmg": 38.0, "speed": 4.6, "climb_speed": 2.3, "has_shield": false, "shield_hp": 0.0,   "bounty": 18,  "is_ranged": false},
	"knight":    {"name": "铁甲重装骑士", "hp": 245.0, "armor": 32.0, "dmg": 46.0, "speed": 3.0, "climb_speed": 1.4, "has_shield": true,  "shield_hp": 190.0, "bounty": 32,  "is_ranged": false},
	"warlord":   {"name": "敌军攻城督军", "hp": 605.0, "armor": 44.0, "dmg": 66.0, "speed": 3.1, "climb_speed": 1.5, "has_shield": true,  "shield_hp": 305.0, "bounty": 120, "is_boss": true, "is_ranged": false},
}

const ENEMY_SHOOT_SPOTS := [
	Vector3(-21.0, 0.0, 21.0), Vector3(-11.0, 0.0, 24.5), Vector3(-4.5, 0.0, 28.0),
	Vector3(6.5, 0.0, 24.8),   Vector3(14.5, 0.0, 27.2),  Vector3(21.5, 0.0, 19.8),
	Vector3(-17.0, 0.0, 30.8), Vector3(18.0, 0.0, 31.2),  Vector3(0.0, 0.0, 25.5),
	Vector3(-25.5, 0.0, 23.5), Vector3(25.5, 0.0, 23.5),
]

const WARLORD_NAMES := ["瓦莱里奥男爵", "卢孔统领", "加里奥斯督军", "卡拉多格悍将", "德瑟特伯爵"]

var pbr: PBRMaterials
var world: WorldBuilder
var audio: AudioManager
var vfx: VFXManager
var hud: HUDController
var cam: Camera3D
var fp_bow: FirstPersonBow
var arrow_ps: PackedScene

var units_root: Node3D
var arrows_root: Node3D

var defenders: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var corpses: Array[Dictionary] = []
var arrows: Array[Dictionary] = []
var world_arrows: Array[Node3D] = []

var boot_ready: bool = false
var boot_t0: int = 0
var mode: String = "endless"
var cam_mode: String = "fp"
var paused: bool = false
var speed_mult: float = 1.0
var high_gfx: bool = false
var battle_time: float = 0.0
var gold: int = 380
var total_kills: int = 0
var player_kills: int = 0
var player_headshots: int = 0
var wave: int = 1
var wave_timer: float = 0.0
var spawn_timer: float = 0.0
var reinforce_timer: float = 0.0
var enemies_left_campaign: int = 0
var reserve_defenders: int = 260
var volley_cd: float = 0.0
var volley_waves_left: int = 0
var volley_wave_timer: float = 0.0
var oil_cd: float = 0.0
var oil_timer: float = 0.0
var oil_dot_timer: float = 0.0
var unit_serial: int = 0
var fire_arrows: bool = false
var arrow_tier: int = 1
var headshot_streak: int = 0
var kill_streak: int = 0
var streak_timer: float = 0.0
var cam_shake: float = 0.0

var trail_mesh_normal: CylinderMesh
var trail_mat_normal: StandardMaterial3D
var trail_mat_enemy: StandardMaterial3D
var trail_mesh_fire: CylinderMesh
var trail_mat_fire: StandardMaterial3D
var player_fletch_mat: StandardMaterial3D

var player_hp: float = 100.0
var player_max_hp: float = 100.0
var player_regen_delay: float = 0.0
var player_wounded_timer: float = 0.0
var defender_casualties: int = 0

# First-Person Warband Archery & Rampart Controller (commanding open left shoulder of Central Breach overlooking all 3 ladders!)
const START_POS := Vector3(-1.93,WorldBuilder.WALL_HEIGHT+1.97,-0.32)
var player_pos := START_POS
var yaw: float = -2.86
var pitch: float = -0.54
var dragging_look: bool = false
var drawing: bool = false
var queued_draw: bool = false
var draw_charge: float = 0.0
var draw_hold: float = 0.0
var draw_fatigue: float = 0.0
var nock_prog: float = 1.0
var nock_sfx_played: bool = true
var strain_sfx_cd: float = 0.0
var bow_recoil: float = 0.0
var recoil_pitch: float = 0.0
var walk_bob: float = 0.0
var spread_angle: float = 0.045
var zooming: bool = false
var scroll_zoom_fov: float = 66.0

# Automated QA Screenshot Harness (`-- --qa-shots /dir`)
var qa_dir: String = ""
var qa_stage: int = 0
var qa_frames: int = 0

func _boot_log(msg: String) -> void:
	var elapsed := Time.get_ticks_msec() - boot_t0
	var mem_mb := int(OS.get_static_memory_usage() / (1024 * 1024))
	var line := "[%5d ms | %3d MB] %s" % [elapsed, mem_mb, msg]
	print(line)
	# Only the explicit QA --log-file destination receives the engine output.

func _ready() -> void:
	randomize()
	boot_t0 = Time.get_ticks_msec()
	_parse_cli_args()
	_boot_log("BOOT START | GPU=%s | Vendor=%s | Driver=%s" % [
		RenderingServer.get_video_adapter_name(),
		RenderingServer.get_video_adapter_vendor(),
		RenderingServer.get_current_rendering_driver_name(),
	])

	# Show instant responsive loading overlay BEFORE heavy asset loading so Windows NEVER marks app Not Responding!
	hud = HUDController.new()
	add_child(hud)
	_connect_hud()
	hud.set_loading(0.05, "正在初始化战场引擎与渲染管线…")

	cam = Camera3D.new()
	cam.fov = 66.0
	cam.near = 0.08
	cam.far = 360.0
	cam.current = true
	add_child(cam)

	units_root = Node3D.new()
	units_root.name = "Units"
	add_child(units_root)

	arrows_root = Node3D.new()
	arrows_root.name = "Arrows"
	add_child(arrows_root)

	_boot_async.call_deferred()

func _boot_async() -> void:
	await get_tree().process_frame
	hud.set_loading(0.12, "正在加载 Poly Haven 全 PBR 材质与实录音效…")
	await get_tree().process_frame
	pbr = PBRMaterials.new()
	arrow_ps = load("res://assets/models/weapons/war_arrow.glb") as PackedScene
	_init_arrow_trails()
	audio = AudioManager.new()
	add_child(audio)
	vfx = VFXManager.new()
	add_child(vfx)
	_boot_log("Loaded PBR + Audio + VFX")

	# Load 9 character GLBs incrementally (2 per frame) so UI stays 100% alive!
	var keys := WarriorUnit.MODEL_PATHS.keys()
	for i in range(keys.size()):
		WarriorUnit.preload_model_key(keys[i])
		if i % 2 == 1:
			hud.set_loading(0.18 + 0.28 * (float(i + 1) / float(keys.size())), "正在集结中世纪重甲战士 (%d/%d)…" % [i + 1, keys.size()])
			await get_tree().process_frame
	WarriorUnit.preload_weapons()
	_boot_log("Preloaded 9 warriors + weapons")

	hud.set_loading(0.50, "正在构建北境山谷与哥特石砌城塞…")
	await get_tree().process_frame
	world = WorldBuilder.new()
	world._setup_atmosphere(self)
	world._build_terrain(self, pbr)
	world._build_fortress(self, pbr)
	_boot_log("Built atmosphere + terrain + fortress")

	hud.set_loading(0.65, "正在部署攻城塔、冲车与 320 棵冷杉林…")
	await get_tree().process_frame
	world._build_siege_works(self, pbr)
	world._build_nature_and_props(self, pbr)
	world._build_braziers_and_banners(self, pbr)
	_boot_log("Built siege works + nature + braziers")

	fp_bow = FirstPersonBow.new()
	fp_bow.build(pbr)
	cam.add_child(fp_bow)

	hud.set_loading(0.78, "正在列阵城墙诺德盾墙与箭楼神射手…")
	await get_tree().process_frame
	_init_garrison()
	_boot_log("Spawned %d defenders" % defenders.size())

	hud.set_loading(0.92, "帝国攻城先头部队正在推进云梯…")
	await get_tree().process_frame
	start_mode("campaign",true)
	set_cam_mode("fp")
	hud.set_loading(1.0, "战鼓已响，死守孤城！")
	await get_tree().process_frame
	hud.hide_loading()
	boot_ready = true
	_boot_log("BOOT COMPLETE! defs=%d enemies=%d" % [defenders.size(), enemies.size()])

func _parse_cli_args() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--qa-shots" and i + 1 < args.size():
			qa_dir = args[i + 1]
			seed(405)

func _connect_hud() -> void:
	hud.mode_selected.connect(func(m):
		if boot_ready: _open_council(m)
	)
	hud.cam_selected.connect(func(c):
		if boot_ready: set_cam_mode(c)
	)
	hud.toggle_lock_requested.connect(_toggle_mouse_lock)
	hud.speed_toggled.connect(func():
		_cycle_speed()
	)
	hud.mute_toggled.connect(func():
		if not audio: return
		audio.set_muted(not audio.muted)
		hud.btn_mute.text = "🔇 静音" if audio.muted else "🔊 音效"
	)
	hud.graphics_toggled.connect(func():
		if not world: return
		high_gfx = not high_gfx
		world.set_graphics_preset(high_gfx)
		hud.btn_gfx.text = "✨ 电影画质(高)" if high_gfx else "⚡ 流畅模式"
	)
	hud.fire_arrows_toggled.connect(_toggle_fire_arrows)
	hud.volley_requested.connect(trigger_volley)
	hud.oil_requested.connect(trigger_boiling_oil)
	hud.recruit_requested.connect(func(k, c):
		if boot_ready: recruit_unit(k, c)
	)
	hud.upgrade_arrows_requested.connect(upgrade_arrows)
	hud.council_requested.connect(_open_council)
	hud.focus_requested.connect(_cycle_focus)
	hud.relief_requested.connect(_send_relief)
	hud.new_battle.connect(func(new_mode: String, strength: int, army: int, level: int):
		battle.garrison = strength
		battle.army = army
		battle.guard_plan = hud.guard_plan_btn.selected
		battle.assault_plan = hud.assault_plan_btn.selected
		difficulty = level
		start_mode(new_mode)
	)
	hud.resume_requested.connect(func(level: int):
		difficulty = level
		hud.close_council()
	)

func _cycle_speed() -> void:
	speed_mult = 2.0 if speed_mult == 1.0 else (0.5 if speed_mult == 2.0 else 1.0)
	hud.btn_speed.text = str(speed_mult).trim_suffix(".0") + "× 变速"

func _open_council(request := "") -> void:
	if not boot_ready: return
	_cancel_draw()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_mouse_lock_state(false)
	hud.open_council(mode if request == "" else request,battle.garrison,battle.army,difficulty,battle.finished,battle.guard_plan,battle.assault_plan)

func _cycle_focus() -> void:
	if not boot_ready or battle.finished: return
	battle.focus = (battle.focus+1) % 4
	hud.push_log("军令 · 优先支援" + Rules.FRONTS[battle.focus],"event")
	hud_refresh = 0.0

func _send_relief() -> void:
	if not boot_ready or battle.finished or battle.relief_cd > 0.0: return
	battle.relief_cd = 35.0
	battle.rally_left = 14.0
	if battle.gate > 0: battle.gate = minf(100.0,battle.gate+10.0)
	hud.push_log("增援到位 · 14 秒内加快补位，未破城门恢复 10%","cyan")
	audio.play_2d("warhorn",-5.0,0.94)

func _cancel_draw() -> void:
	dragging_look = false
	queued_draw = false
	drawing = false
	draw_charge = 0.0
	draw_hold = 0.0
	draw_fatigue = 0.0

func _init_arrow_trails() -> void:
	trail_mesh_normal = CylinderMesh.new()
	trail_mesh_normal.top_radius = 0.004
	trail_mesh_normal.bottom_radius = 0.022
	trail_mesh_normal.height = 1.86
	trail_mesh_normal.radial_segments = 4
	trail_mat_normal = StandardMaterial3D.new()
	trail_mat_normal.albedo_color = Color(1.0, 0.94, 0.79, 0.52)
	trail_mat_normal.emission_enabled = true
	trail_mat_normal.emission = Color(1.0, 0.94, 0.78)
	trail_mat_normal.emission_energy_multiplier = 1.4
	trail_mat_normal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat_normal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat_normal.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	trail_mat_enemy = StandardMaterial3D.new()
	trail_mat_enemy.albedo_color = Color(1.0, 0.24, 0.16, 0.72)
	trail_mat_enemy.emission_enabled = true
	trail_mat_enemy.emission = Color(1.0, 0.18, 0.12)
	trail_mat_enemy.emission_energy_multiplier = 1.45
	trail_mat_enemy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat_enemy.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_mat_enemy.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat_enemy.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	trail_mesh_fire = CylinderMesh.new()
	trail_mesh_fire.top_radius = 0.008
	trail_mesh_fire.bottom_radius = 0.022
	trail_mesh_fire.height = 2.34
	trail_mesh_fire.radial_segments = 5
	trail_mat_fire = StandardMaterial3D.new()
	trail_mat_fire.albedo_color = Color(1.0, 0.62, 0.14, 0.88)
	trail_mat_fire.emission_enabled = true
	trail_mat_fire.emission = Color(1.0, 0.48, 0.08)
	trail_mat_fire.emission_energy_multiplier = 2.15
	trail_mat_fire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat_fire.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_mat_fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat_fire.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	for trail in [trail_mat_normal,trail_mat_fire,trail_mat_enemy]:
		trail.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		trail.distance_fade_min_distance = 0.75
		trail.distance_fade_max_distance = 4.8
	player_fletch_mat = StandardMaterial3D.new()
	player_fletch_mat.albedo_color = Color(0.86, 0.18, 0.14)
	player_fletch_mat.emission_enabled = true
	player_fletch_mat.emission = Color(0.75, 0.18, 0.12)
	player_fletch_mat.emission_energy_multiplier = 0.75

func _toggle_fire_arrows() -> void:
	fire_arrows = not fire_arrows
	if fp_bow:
		fp_bow.set_fire_arrows(fire_arrows)
	hud.set_fire_arrow_state(fire_arrows)
	hud.push_log("🔥 已点燃火箭！箭矢附加灼烧与破盾伤害！" if fire_arrows else "🏹 已切回标准精钢穿甲箭。", "gold" if fire_arrows else "ivory")

func _arrow_upgrade_cost() -> int:
	return 180 + (arrow_tier - 1) * 140

func upgrade_arrows() -> void:
	if not boot_ready or arrow_tier >= 5:
		return
	var cost := _arrow_upgrade_cost()
	if gold < cost:
		hud.push_log("第纳尔不足（需要 %d 金强化精钢箭头）！" % cost, "red")
		return
	gold -= cost
	arrow_tier += 1
	audio.play_2d("warhorn", -5.0, 1.18, 0.03)
	hud.show_banner("精钢箭 Lv.%d · 领主箭伤 +%d%%" % [arrow_tier, (arrow_tier - 1) * 18], Color(1.0, 0.88, 0.36), 2.2)
	hud.push_log("精钢箭 Lv.%d · 领主与守军伤害提升，领主上箭更快。" % arrow_tier, "gold")

func _toggle_mouse_lock() -> void:
	if not boot_ready:
		return
	set_cam_mode("fp")
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.set_mouse_lock_state(false)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hud.set_mouse_lock_state(true)

func set_cam_mode(cm: String) -> void:
	_cancel_draw()
	aim_lag = Vector2.ZERO
	if cm == "free" and cam_mode != "free":
		free_pos = cam.position
		var view := -cam.global_basis.z
		free_yaw = atan2(-view.x,-view.z)
		free_pitch = asin(clampf(view.y,-1.0,1.0))
	if cm == "director": director_time = 0.0
	cam_mode = cm
	hud.set_active_cam(cm)
	if fp_bow:
		fp_bow.visible = (cm == "fp")
	if cm != "fp" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.set_mouse_lock_state(false)

func _init_garrison() -> void:
	for d in defenders:
		d["target"] = null
		d["unit"].queue_free()
	defenders.clear()

	# 1. Central Breach Nord Shield Wall + Companion Rolf + 2H Halberdiers!
	_spawn_defender("hero_melee", 0.0, WorldBuilder.WALL_HEIGHT, -1.68, "breach", "老兵·罗尔夫")
	for i in range(6):
		var x := -2.20 + float(i) * 0.88
		_spawn_defender("shield", x, WorldBuilder.WALL_HEIGHT, -0.95 - float(i % 2) * 0.55, "breach", "诺德皇家侍卫")
	for i in range(5):
		var x := -2.0 + (float(i) / 4.0) * 4.0
		_spawn_defender("halberd", x, WorldBuilder.WALL_HEIGHT, -2.47, "breach", "帝国双手斩马卫")

	# 2. West & East Side Ladder Blockers
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var lx: float = side * 15.5
		for i in range(2):
			_spawn_defender("shield", lx + (-0.65 if i == 0 else 0.65), WorldBuilder.WALL_HEIGHT, -1.05, "west" if side < 0.0 else "east", "诺德皇家侍卫")
		_spawn_defender("halberd", lx, WorldBuilder.WALL_HEIGHT, -1.95, "west" if side < 0.0 else "east", "重甲长戟卫")

	# 3. Wall Battlement Longbowmen (Infinite Arrows!)
	for ax_v in [-25.0, -21.5, -18.5, -13.3, -11.8, -10.0, -8.2, -5.65, 5.65, 8.2, 10.0, 11.8, 13.3, 18.5, 21.5, 25.0]:
		_spawn_defender("archer", float(ax_v), WorldBuilder.WALL_HEIGHT, -1.25, "wall", "巴旦尼亚菲奥娜神射")

	# 4. Twin Watchtower Elevated Crossfire + Companion Ymira!
	_spawn_defender("hero_ranged", -WorldBuilder.TOWER_X + 2.4, WorldBuilder.TOWER_DECK_Y, 0.8, "west_tower", "女爵神射·雅米拉")
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var tx: float = side * WorldBuilder.TOWER_X
		for i in range(6):
			var row := i / 3
			var col := i % 3
			var x: float = tx - side * (2.6 - float(row) * 1.35)
			var z: float = -3.4 + float(col) * 1.55
			var k := "crossbow" if i % 2 == 0 else "archer"
			_spawn_defender(k, x, WorldBuilder.TOWER_DECK_Y, z, "west_tower" if side < 0.0 else "east_tower", "瓦兰迪亚神弩手" if k == "crossbow" else "巴旦尼亚菲奥娜神射")

	# These six guards come out of the same pool as the wall garrison.
	for i in range(6):
		_spawn_defender("shield" if i < 4 else "halberd", (i-1.5)*1.15 if i < 4 else (i-4.5)*2.0, 0.0, -7.1 if i < 4 else -8.2, "court", "内庭卫士")

	if battle.guard_plan > 0:
		var center: float = WorldBuilder.LADDERS[battle.guard_plan-1].x
		var zone: String = Rules.LANES[battle.guard_plan]
		for i in range(4):
			var wing := -1.0 if i%2==0 else 1.0
			var x := center+wing*((2.9 if i<2 else 2.55) if center==0 else (1.44 if i<2 else 1.12))
			_spawn_defender("shield" if i<2 else "halberd",x,WorldBuilder.WALL_HEIGHT,-1.48 if i<2 else -2.59,zone,"领主亲卫")

func _spawn_defender(kind: String, x: float, y: float, z: float, zone: String, uname: String) -> void:
	unit_serial += 1
	var is_ranged := (kind == "archer" or kind == "crossbow" or kind == "hero_ranged")
	var is_hero := kind.begins_with("hero_")
	var role := "ranged" if is_ranged else ("halberd" if kind == "halberd" else "melee")
	var u := WarriorUnit.new()
	u.setup({
		"side": "def", "kind": kind, "role": role, "name": uname,
		"is_hero": is_hero, "has_shield": (kind == "shield"),
		"hp": 360.0 if is_hero else (150.0 if kind == "shield" else 105.0),
		"dmg": 68.0 if is_hero else (46.0 if kind == "crossbow" else (36.0 if is_ranged else (40.0 if kind == "halberd" else 28.0))),
	}, pbr, unit_serial)
	u.position = Vector3(x, y, z)
	u.rotation.y = 0.0 # Faces +Z toward besieging army!
	units_root.add_child(u)

	defenders.append({
		"unit": u, "kind": kind, "zone": zone, "name": uname,
		"is_ranged": is_ranged, "is_hero": is_hero,
		"x": x, "y": y, "z": z, "desired_yaw": 0.0,
		"hp": u.max_hp, "max_hp": u.max_hp, "dmg": u.dmg,
		"cooldown": 1.35 if kind == "crossbow" else (1.05 if is_ranged else (0.95 if kind == "halberd" else 0.85)),
		"atk_cd": randf_range(0.15, 0.9),
		"home_x": x, "home_z": z, "down_timer": 0.0,
		"hit_cd": 0.0,
		"target": null,
	})

func recruit_unit(kind: String, cost: int) -> void:
	if reserve_defenders <= 0:
		hud.push_log("预备队已耗尽。","red")
		return
	if defenders.size() >= MAX_WALL_DEFENDERS:
		hud.push_log("城墙防线已满员（%d/%d），请使用「精钢箭头强化」提升全军战力！" % [defenders.size(), MAX_WALL_DEFENDERS], "event")
		return
	if gold < cost:
		hud.push_log("第纳尔不足，先多杀敌赚取赏金！", "red")
		return
	gold -= cost
	reserve_defenders -= 1
	if kind == "archer" or kind == "crossbow":
		var side := -1.0 if randf() < 0.5 else 1.0
		var on_tower := randf() < 0.65
		var x := side * (WorldBuilder.TOWER_X - randf_range(0.8, 2.8)) if on_tower else side * randf_range(7.0, 26.0)
		var y := WorldBuilder.TOWER_DECK_Y if on_tower else WorldBuilder.WALL_HEIGHT
		var z := randf_range(-3.6, 1.4) if on_tower else randf_range(-2.6, -1.1)
		var nm := "瓦兰迪亚神弩手" if kind == "crossbow" else "巴旦尼亚菲奥娜神射"
		_spawn_defender(kind, x, y, z, "tower" if on_tower else "wall", nm)
		hud.push_log("🛡 增援登城：1 名 %s 加入交叉火力！" % nm, "cyan")
	else:
		var x := randf_range(-2.6, 2.6)
		var z := randf_range(-1.3, -0.85) if kind == "shield" else randf_range(-2.2, -1.55)
		var nm := "诺德皇家侍卫" if kind == "shield" else "帝国双手斩马卫"
		_spawn_defender(kind, x, WorldBuilder.WALL_HEIGHT, z, "breach", nm)
		hud.push_log("🛡 增援登城：1 名 %s 顶上中门缺口！" % nm, "cyan")
	audio.play_2d("warhorn", -6.0, 1.05, 0.04)

func start_mode(new_mode: String, initial := false) -> void:
	mode = new_mode
	battle.reset()
	world.reset_gate()
	audio.silence_voices()
	hud.close_council()
	hud.reset_battle()
	_cancel_draw()
	volley_queue.clear()
	if not initial: _init_garrison()
	paused = false
	total_kills = 0
	player_kills = 0
	player_headshots = 0
	gold = 380
	arrow_tier = 1
	fire_arrows = false
	fp_bow.set_fire_arrows(false)
	hud.set_fire_arrow_state(false)
	reinforce_timer = 0.0
	hud_refresh = 0.0
	player_pos = START_POS
	yaw = -2.86
	pitch = -0.54
	nock_prog = 1.0
	scroll_zoom_fov = 66.0
	bow_recoil = 0.0
	recoil_pitch = 0.0
	cam_shake = 0.0
	walk_bob = 0.0
	aim_lag = Vector2.ZERO
	hud.set_active_mode(mode)
	battle_time = 0.0
	wave = 1
	wave_timer = 0.0
	spawn_timer = 0.0
	volley_cd = 0.0
	volley_waves_left = 0
	volley_wave_timer = 0.0
	oil_cd = 0.0
	oil_timer = 0.0
	oil_dot_timer = 0.0
	headshot_streak = 0
	kill_streak = 0
	streak_timer = 0.0
	player_hp = player_max_hp
	player_regen_delay = 0.0
	player_wounded_timer = 0.0
	defender_casualties = 0

	for e in enemies:
		e["unit"].queue_free()
	enemies.clear()
	for c in corpses:
		c["unit"].queue_free()
	corpses.clear()
	for a in arrows:
		a["node"].queue_free()
	arrows.clear()
	for wa in world_arrows:
		wa.queue_free()
	world_arrows.clear()
	vfx.clear_all()

	reserve_defenders = battle.garrison - defenders.size()
	enemies_left_campaign = battle.army if mode == "campaign" else 0
	var matchup := "%d 守 %d" % [battle.garrison,battle.army] if mode == "campaign" else "无尽守城"
	hud.push_log("战鼓响起 · %s    Tab 调整战局，Q 全军齐射" % matchup, "event")
	audio.call_out("host", Vector3(1,2,19))
	for i in range(54):
		var forced := ""
		if i == 0:
			forced = "warlord"
		elif i >= 1 and i <= 5:
			forced = "archer"
		elif i >= 6 and i <= 8:
			forced = "crossbow"
		_spawn_enemy(true, forced)
	audio.play_2d("warhorn", -4.0, 0.96, 0.03)

func _count_enemy_ranged() -> int:
	var c := 0
	for e in enemies:
		if bool(e.get("is_ranged", false)) and is_instance_valid(e["unit"]) and not (e["unit"] as WarriorUnit).dead:
			c += 1
	return c

func _spawn_enemy(initial := false, forced_type := "") -> void:
	if enemies.size() >= MAX_ACTIVE_ENEMIES: return
	if mode == "campaign":
		if enemies_left_campaign <= 0: return
		enemies_left_campaign -= 1
	battle.deployed += 1
	unit_serial += 1
	var t := forced_type
	if t == "":
		var want_ranged := (_count_enemy_ranged() < MAX_ENEMY_RANGED) and (randf() < 0.25)
		if want_ranged:
			t = "crossbow" if randf() < (0.35 + minf(0.25, float(wave - 1) * 0.06)) else "archer"
		else:
			var r := randf()
			if r < 0.26: t = "levy"
			elif r < 0.58: t = "shieldman"
			elif r < 0.80: t = "berserker"
			else: t = "knight"
	var spec: Dictionary = ENEMY_SPECS[t]
	var is_ranged: bool = bool(spec.get("is_ranged", false))
	var uname: String = spec["name"]
	if t == "warlord":
		uname = "%s (%s)" % [WARLORD_NAMES[randi() % WARLORD_NAMES.size()], spec["name"]]

	var lad: Dictionary = WorldBuilder.LADDERS[1] if (t == "warlord" or randf() < 0.56) else WorldBuilder.LADDERS[0 if randf() < 0.5 else 2]
	if battle.assault_plan > 0 and (t == "warlord" or randf()<0.57):
		lad = WorldBuilder.LADDERS[battle.assault_plan-1]
	var lane_off: float = [-0.99,0.0,0.99][randi()%3] if int(lad["lanes"]) == 2 else (-0.43 if randf() < 0.5 else 0.43)
	lane_off += randf_range(-0.065,0.065)

	var wave_dmg_mult := minf(1.55, 1.0 + float(wave - 1) * 0.038) if mode == "endless" else 1.0
	var u := WarriorUnit.new()
	u.setup({
		"side": "atk", "type": t, "kind": t if is_ranged else "", "role": "ranged" if is_ranged else "melee", "name": uname,
		"is_boss": spec.get("is_boss", false),
		"has_shield": spec["has_shield"], "shield_hp": spec["shield_hp"],
		"hp": spec["hp"], "armor": spec["armor"], "dmg": roundf(float(spec["dmg"]) * wave_dmg_mult),
		"speed": spec["speed"], "climb_speed": spec["climb_speed"], "bounty": spec["bounty"],
	}, pbr, unit_serial)
	units_root.add_child(u)

	var state := "marching"
	var climb_t := 0.0
	var x := float(lad["x"]) + randf_range(-16.0, 16.0)
	var y := 0.0
	var z := randf_range(34.0, 51.0)
	var shoot_spot := Vector3.ZERO

	if is_ranged:
		var base_sp: Vector3 = ENEMY_SHOOT_SPOTS[unit_serial % ENEMY_SHOOT_SPOTS.size()]
		shoot_spot = Vector3(base_sp.x + randf_range(-2.2, 2.2), 0.0, base_sp.z + randf_range(-1.2, 2.8))
		shoot_spot.y = world._sample_valley_y(shoot_spot.x, shoot_spot.z)
		if initial:
			state = "shooting"
			x = shoot_spot.x
			z = shoot_spot.z
			y = shoot_spot.y
		else:
			x = shoot_spot.x + randf_range(-6.0, 6.0)
			z = randf_range(44.0, 60.0)
			y = world._sample_valley_y(x, z)
	elif initial:
		if t == "warlord":
			state = "climbing"
			climb_t = 0.70
			x = float(lad["x"]) + lane_off
			y = float(lad["top_y"]) * climb_t
			z = lerpf(float(lad["foot_z"]), float(lad["top_z"]), climb_t)
		elif randf() < 0.65:
			climb_t = randf_range(0.08, 0.88)
			for previous in enemies:
				if previous.state == "climbing" and previous.ladder.id == lad.id and absf(previous.lane_off-lane_off) < 0.60 and absf(previous.climb_t-climb_t) < 0.113:
					climb_t = 0.0
					break
			state = "climbing" if climb_t > 0.0 else "marching"
			x = float(lad["x"]) + lane_off
			y = float(lad["top_y"]) * climb_t
			z = lerpf(float(lad["foot_z"]), float(lad["top_z"]), climb_t)
		else:
			z = randf_range(12.5, 42.0)

	if state == "marching" and initial and z <= 11.1:
		z = randf_range(12.0,20.0)
		x += randf_range(-3.0,3.0)
	if initial and state == "climbing": u.play_base("climb_loop",1.0,0.0)
	if battle.gate <= 0 and not is_ranged and (battle.assault_plan == 0 or t != "warlord") and randf() < 0.18:
		state = "gate"
	u.position = Vector3(x, y, z)
	u.rotation.y = PI
	enemies.append({
		"unit": u, "type": t, "name": uname, "ladder": lad, "lane_off": lane_off,
		"is_ranged": is_ranged, "shoot_spot": shoot_spot, "cooldown": float(spec.get("cooldown", 1.9)),
		"state": state, "climb_t": climb_t, "pin": 0.0, "press": 0.0, "aim": Vector3.ZERO, "retarget": 0.0, "gate_side": -1.0 if x < 0 else 1.0, "lane": randf_range(-1.65,1.65), "x": x, "y": y, "z": z,
		"atk_cd": randf_range(0.4, 1.4),
	})

func trigger_volley() -> void:
	if not boot_ready or paused or volley_cd > 0.0:
		return
	volley_cd = [15.0,20.0,24.0][difficulty]
	volley_waves_left = 3
	volley_wave_timer = 0.45
	battle.next_volley = battle_time + 10.5
	cam_shake = maxf(cam_shake, 0.22)
	audio.play_2d("warhorn", -2.5, 1.15, 0.02)
	hud.show_banner("🏹 军令：三轮火箭齐射！遮天蔽日！", Color(1.0, 0.78, 0.30), 2.2)
	hud.push_log("🏹 军令：全军三轮火箭齐射！万箭齐发倾泻城下！", "event")

func _execute_volley_salvo(fire := true) -> void:
	# Distribute actual living archers across the ranks. Delay releases across the wall.
	var targets: Array[Dictionary] = []
	for e in enemies:
		if e.unit.dead or e.state == "court" or (e.state == "gate" and e.z < 1.0): continue
		targets.append(e)
		if e.state == "climbing" or e.ladder.id == Rules.LANES[battle.focus]:
			targets.append(e)
	if targets.is_empty(): return
	targets.shuffle()
	var index := 0
	for d in defenders:
		if not d.is_ranged or d.down_timer > 0.0: continue
		var tgt := targets[index % targets.size()]
		var delay := 0.14 * (float(d.x)+34.0)/68.0 + randf_range(0.0,0.065)
		volley_queue.append({"d":d, "target":tgt, "time":battle_time+delay, "fire":fire})
		d.target = tgt
		d.atk_cd = delay + float(d.cooldown)*0.90
		index += 1
	# A supporting rank fires from the rear galleries. Never exceed the actual reserve.
	var backup := mini(reserve_defenders,52 if fire else 38)
	for i in range(backup):
		var x := lerpf(-27.0,27.0,(i+randf())/float(backup))
		var rank := {"x":x,"y":WorldBuilder.WALL_HEIGHT+0.25,"z":-3.12,"down_timer":0.0,
			"kind":"reserve","zone":"gallery","is_hero":false,"dmg":23.0,"name":"后列弓手"}
		volley_queue.append({"d":rank,"target":targets[index%targets.size()],
			"time":battle_time+randf_range(.12,.34),"fire":fire})
		index += 1
	if index == 0: return
	battle.volleys += 1
	audio.play_2d("bow_release",-5.5,0.91,0.06,15)
	audio.play_3d("bow_release",Vector3(-8,11,0),-3.5,1.06,0.04,0)
	audio.play_3d("bow_release",Vector3(8,11,0),-3.5,0.92,0.04,0)

func _step_volleys() -> void:
	if battle_time >= battle.next_volley and volley_waves_left <= 0:
		battle.next_volley = battle_time + 9.4
		_execute_volley_salvo(false)
	for i in range(volley_queue.size()-1,-1,-1):
		var call := volley_queue[i]
		if call.time > battle_time: continue
		volley_queue.remove_at(i)
		var d: Dictionary = call.d
		if d.down_timer > 0: continue
		var target: Dictionary = call.target
		if not is_instance_valid(target.get("unit")) or target.unit.dead: target = _pick_target(d)
		if target.is_empty(): continue
		_fire_defender_arrow(d,target,1.23 if call.fire else 1.0,call.fire,true)
		battle.volley_shots += 1

func trigger_boiling_oil() -> void:
	if not boot_ready or paused or oil_cd > 0.0:
		return
	oil_cd = [22.0,29.0,34.0][difficulty]
	oil_timer = [4.6,3.2,2.7][difficulty]
	oil_dot_timer = 0.0
	cam_shake = maxf(cam_shake, 0.36)
	audio.play_2d("warhorn", -3.5, 0.84, 0.02)
	hud.show_banner("🔥 军令：倾倒滚油！烈火吞噬三座云梯！", Color(1.0, 0.50, 0.18), 2.5)
	hud.push_log("🔥 军令：倾倒滚油！滚烫烈火沿三座云梯轰然倾泻！", "event")
	for lad in WorldBuilder.LADDERS:
		for k in range(5):
			var t := float(k) / 4.0
			var fp := Vector3(
				float(lad["x"]) + randf_range(-float(lad["width"]) * 0.45, float(lad["width"]) * 0.45),
				float(lad["top_y"]) * t + 0.45,
				lerpf(float(lad["foot_z"]), float(lad["top_z"]), t)
			)
			vfx.spawn_oil_flame(fp)
	_apply_boiling_oil_tick(86.0, true)

func _apply_boiling_oil_tick(dmg: float, announce := false) -> void:
	var toasted := 0
	for e in enemies:
		var u: WarriorUnit = e["unit"]
		if not u.dead and (e.state == "climbing" or (announce and e.z > 0.0 and e.z < 11.8)):
			_damage_enemy(e, dmg, {"zone": "torso", "source_name": "滚油火海", "vel": Vector3(0, -4, 4.5), "is_fire": true})
			if e["state"] == "climbing" and not u.dead:
				e["climb_t"] = maxf(0.05, float(e["climb_t"]) - 0.08)
			toasted += 1
	if announce and toasted > 0:
		hud.push_log("🔥 滚油烈焰重创了 %d 名攀城敌军！" % toasted, "gold")

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: _cancel_draw()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if hud:
			hud.set_mouse_lock_state(false)

# ==================== INPUT & FIRST-PERSON ARCHERY ====================
func _unhandled_input(event: InputEvent) -> void:
	if not boot_ready:
		return
	var key_press: bool = event is InputEventKey and event.pressed and not event.echo
	if hud.council.visible:
		if key_press and event.keycode in [KEY_ESCAPE,KEY_TAB] and not battle.finished:
			hud.close_council()
		return
	if key_press:
		match event.keycode:
			KEY_TAB: _open_council()
			KEY_5: set_cam_mode("free")
			KEY_6: set_cam_mode("director")
			KEY_G: _cycle_focus()
			KEY_R: _send_relief()
			KEY_T: _cycle_speed()
			KEY_1: set_cam_mode("fp")
			KEY_2: set_cam_mode("breach")
			KEY_3: set_cam_mode("tower")
			KEY_4: set_cam_mode("field")
			KEY_Q: trigger_volley()
			KEY_E: trigger_boiling_oil()
			KEY_F: _toggle_fire_arrows()
			KEY_SPACE:
				paused = not paused
				_cancel_draw()
				hud_refresh = 0.0
			KEY_H: hud.set_cinema_mode(hud.hud_shell.visible)
			KEY_F11:
				var m := DisplayServer.window_get_mode()
				if m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				else:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			KEY_ESCAPE:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
					hud.set_mouse_lock_state(false)

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and cam_mode == "fp":
			scroll_zoom_fov = maxf(30.0, scroll_zoom_fov - 8.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and cam_mode == "fp":
			scroll_zoom_fov = minf(66.0, scroll_zoom_fov + 8.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if cam_mode == "fp" and not paused:
					_begin_bow_draw()
			else:
				if cam_mode == "fp":
					_release_bow_draw()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if drawing:
					drawing = false
					queued_draw = false
					draw_charge = 0.0
					draw_hold = 0.0
				else:
					dragging_look = true
			else:
				dragging_look = false

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if cam_mode == "free" and dragging_look:
			free_yaw -= mm.relative.x * 0.0025
			free_pitch = clampf(free_pitch-mm.relative.y*0.0025,-1.47,1.47)
		if cam_mode == "fp" and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or dragging_look or drawing):
			var is_zoomed := zooming or scroll_zoom_fov < 50.0
			var vp_h := maxf(720.0, float(get_viewport().get_visible_rect().size.y))
			var dpi_norm := 720.0 / vp_h
			var sens := (0.0014 if is_zoomed else 0.0024) * dpi_norm
			aim_lag = (aim_lag+mm.relative*sens).limit_length(0.16)
			yaw -= mm.relative.x * sens
			pitch = clampf(pitch - mm.relative.y * sens, -1.25, 0.85)

func _begin_bow_draw() -> void:
	if player_wounded_timer > 0.0:
		return
	if nock_prog < 0.98:
		queued_draw = true
		return
	if drawing:
		return
	drawing = true
	queued_draw = false
	draw_charge = 0.06
	draw_hold = 0.0
	draw_fatigue = 0.0
	audio.play_2d("bow_draw", -4.0, 1.0, 0.06)

func _release_bow_draw() -> void:
	queued_draw = false
	if not drawing:
		return
	drawing = false
	var ch := clampf(draw_charge, 0.18, 1.0)
	var sp := spread_angle
	draw_charge = 0.0
	draw_hold = 0.0
	draw_fatigue = 0.0
	bow_recoil = 1.0
	recoil_pitch = 0.022 + ch * 0.032
	nock_prog = 0.0
	nock_sfx_played = false

	# Fire real ballistic player arrow straight down center reticle!
	var fwd := -cam.global_transform.basis.z
	var right := cam.global_transform.basis.x
	var up := cam.global_transform.basis.y
	if sp > 0.001:
		var a := randf() * TAU
		var r := sqrt(randf()) * sp
		fwd = (fwd + right * (cos(a) * r) + up * (sin(a) * r)).normalized()
	fwd.y += 0.016 + (1.0 - ch) * 0.016
	fwd = fwd.normalized()

	var tier_mult := 1.0 + float(arrow_tier - 1) * 0.18
	var spd := 30.0 + ch * 44.0
	var p_dmg := roundf((64.0 + ch * ch * 148.0) * tier_mult * (1.25 if fire_arrows else 1.0))
	battle.shots += 1
	var origin := cam.global_position + fwd * 0.40 - Vector3(0, 0.05, 0)
	_spawn_arrow(origin, fwd * spd, true, p_dmg, "领主", fire_arrows)
	audio.play_2d("bow_release", -1.5, 0.90 + ch * 0.18, 0.05)

# ==================== MAIN GAME LOOP ====================
func _process(raw_dt: float) -> void:
	if not boot_ready:
		return
	if hud.council.visible or battle.finished:
		if qa_dir != "" and qa_stage == 6: _step_qa_capture()
		return
	var ui_dt := minf(raw_dt, 0.05)
	_step_camera_and_bow(ui_dt)

	if not paused:
		var dt := ui_dt * speed_mult
		battle.relief_cd = maxf(0,battle.relief_cd-dt)
		battle.rally_left = maxf(0,battle.rally_left-dt)
		battle_time += dt
		volley_cd = maxf(0.0, volley_cd - dt)
		oil_cd = maxf(0.0, oil_cd - dt)
		cam_shake = maxf(0.0, cam_shake - dt * 2.4)
		if streak_timer > 0.0:
			streak_timer -= dt
			if streak_timer <= 0.0:
				headshot_streak = 0
				kill_streak = 0

		world.update_fx(battle_time)
		if world.ram_struck_this_frame and battle.gate > 0.0 and _ram_crewed():
			battle.gate = maxf(0.0, battle.gate-float(Rules.RAM_DAMAGE[difficulty]))
			var ram_hit := Vector3(0,1.25,-0.78)
			if battle.gate <= 0:
				_breach_gate()
			vfx.spawn_ram_impact(ram_hit)
			audio.play_3d("shield_thunk", ram_hit, -4.5, 0.56, 0.04, 150)
			cam_shake = maxf(cam_shake, 0.10)

		if volley_waves_left > 0:
			volley_wave_timer -= dt
			if volley_wave_timer <= 0.0:
				_execute_volley_salvo()
				volley_waves_left -= 1
				volley_wave_timer = 0.62

		if oil_timer > 0.0:
			oil_timer -= dt
			oil_dot_timer -= dt
			if oil_dot_timer <= 0.0:
				oil_dot_timer = 0.50
				_apply_boiling_oil_tick(32.0, false)
			for lad in WorldBuilder.LADDERS:
				if randf() < 0.92:
					var t := randf()
					var fp := Vector3(
						float(lad["x"]) + randf_range(-float(lad["width"]) * 0.48, float(lad["width"]) * 0.48),
						float(lad["top_y"]) * t + 0.35,
						lerpf(float(lad["foot_z"]), float(lad["top_z"]), t)
					)
					vfx.spawn_oil_flame(fp)

		_step_spawning(dt)
		_step_volleys()
		_step_player_health(dt)
		_step_defenders(dt)
		_step_enemies(dt)
		_step_arrows(dt)
		_step_corpses(dt)
		vfx.step(dt)
		_step_objectives(dt)

	hud.update_reticle(spread_angle, drawing, draw_charge, draw_fatigue, ui_dt)
	hud.update_player_hp(player_hp, player_max_hp, player_wounded_timer)
	hud_refresh -= ui_dt
	if hud_refresh > 0 and qa_dir == "": return
	hud_refresh = 0.12
	hud.update_battle(battle,difficulty,mode,paused)
	var wall_alive := 0
	for d in defenders:
		if d["down_timer"] <= 0.0:
			wall_alive += 1
	hud.update_stats(
		wall_alive + reserve_defenders, wall_alive, MAX_WALL_DEFENDERS, wave, enemies.size(),
		total_kills, player_kills, player_headshots, gold,
		volley_cd, oil_cd, int(Engine.get_frames_per_second()) if battle_time>2.0 else 0,
		arrow_tier, _arrow_upgrade_cost()
	)
	_update_boss_hud()

	if qa_dir != "":
		_step_qa_capture()

func _step_qa_capture() -> void:
	qa_frames += 1
	if qa_stage == 0:
		if qa_frames == 3 and not drawing:
			_begin_bow_draw()
			draw_charge = 0.85
			spread_angle = 0.004
		if qa_frames >= 12:
			_save_qa_shot("shot1_fp.png")
			drawing = false; draw_charge = 0.0
			set_cam_mode("breach")
			qa_stage = 1; qa_frames = 0
	elif qa_stage == 1 and qa_frames >= 6:
		_save_qa_shot("shot2_breach.png")
		set_cam_mode("free")
		var lead: Vector3 = enemies[0].unit.position + Vector3.UP*1.49
		free_pos = lead + Vector3(2.40,1.22,-1.20)
		free_yaw = PI - 1.107
		free_pitch = -.426
		qa_stage = 8
		qa_frames = 0
	elif qa_stage == 8 and qa_frames >= 5:
		_save_qa_shot("shot8_lord.png")
		set_cam_mode("tower")
		qa_stage = 2; qa_frames = 0
	elif qa_stage == 2 and qa_frames >= 4:
		_save_qa_shot("shot3_tower.png")
		set_cam_mode("field")
		qa_stage = 3; qa_frames = 0
	elif qa_stage == 3 and qa_frames >= 4:
		_save_qa_shot("shot4_field.png")
		set_cam_mode("free")
		free_pos = Vector3(-10.8,11.9,9.8)
		free_yaw = -0.95
		free_pitch = -0.27
		hud.set_cinema_mode(true)
		hud.btn_cinema_exit.hide()
		trigger_volley()
		qa_stage = 4
		qa_frames = 0
	elif qa_stage == 4 and volley_waves_left == 1 and volley_wave_timer < 0.22:
		_save_qa_shot("shot5_rain.png")
		set_cam_mode("free")
		free_pos = Vector3(0,3.0,-13.0)
		free_yaw = PI
		free_pitch = -.145
		battle.gate = 0.0
		_breach_gate()
		qa_stage = 5
		qa_frames = 0
	elif qa_stage == 5 and qa_frames > 14:
		_save_qa_shot("shot6_court.png")
		hud.set_cinema_mode(false)
		_open_council()
		qa_stage = 6
		qa_frames = 0
	elif qa_stage == 6 and qa_frames > 5:
		_save_qa_shot("shot7_settings.png")
		print("QA_COMPLETE defs=%d enemies=%d corpses=%d arrows=%d" % [defenders.size(), enemies.size(), corpses.size(), arrows.size()])
		get_tree().quit()

func _save_qa_shot(filename: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var full := qa_dir.path_join(filename)
	DirAccess.make_dir_recursive_absolute(qa_dir)
	if img.save_png(full) != OK:
		push_error("Screenshot failed: "+full)
		get_tree().quit(1)
		return
	print("SAVED_QA_SHOT: ", full, " (", img.get_width(), "x", img.get_height(), ")")

func _step_camera_and_bow(dt: float) -> void:
	bow_recoil = maxf(0.0, bow_recoil - dt * 4.2)
	recoil_pitch = maxf(0.0, recoil_pitch - dt * 0.11)
	strain_sfx_cd = maxf(0.0, strain_sfx_cd - dt)

	var speed_bonus := 1.0 + float(arrow_tier - 1) * 0.10
	if nock_prog < 1.0:
		nock_prog = minf(1.0, nock_prog + dt * 2.5 * speed_bonus)
		if not nock_sfx_played and nock_prog >= 0.42:
			nock_sfx_played = true
			audio.play_2d("arrow_nock", -5.0, 1.0, 0.06)
		if nock_prog >= 0.99 and queued_draw:
			_begin_bow_draw()

	if drawing:
		draw_charge = minf(1.0, draw_charge + dt * 1.48 * speed_bonus)
		if draw_charge >= 0.95:
			draw_hold += dt
			if draw_hold > 2.2:
				draw_fatigue = clampf((draw_hold - 2.2) / 2.4, 0.0, 1.0)
				if strain_sfx_cd <= 0.0 and draw_fatigue > 0.12:
					strain_sfx_cd = 0.85
					audio.play_2d("bow_strain", -6.0, 0.95, 0.04)
	else:
		draw_hold = 0.0
		draw_fatigue = maxf(0.0, draw_fatigue - dt * 4.5)

	zooming = (cam_mode == "fp" and Input.is_key_pressed(KEY_SHIFT))
	var target_fov := 66.0
	if cam_mode == "fp":
		var base_fp_fov := 32.0 if zooming else scroll_zoom_fov
		target_fov = base_fp_fov - (draw_charge * 6.5 if drawing else 0.0)
	elif cam_mode == "field":
		target_fov = 58.0
	cam.fov = lerpf(cam.fov, clampf(target_fov, 26.0, 68.0), minf(1.0, dt * 11.0))

	var sh_x := sin(battle_time * 57.0) * cam_shake * 0.08
	var sh_y := cos(battle_time * 49.0) * cam_shake * 0.08

	if cam_mode == "fp":
		var move_spd := 2.1 if drawing else 5.2
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var stride := _move_axes()
		var moving := stride.length_squared() > 0.0
		player_pos += (fwd*stride.y + right*stride.x)*move_spd*dt
		if moving and not paused:
			var step := int(battle_time * (1.7 if drawing else 2.7))
			if step != last_footstep:
				audio.play_2d("knock",-16.5,0.62,0.04)
				last_footstep = step
		walk_bob = lerpf(walk_bob, 1.0 if moving else 0.0, minf(1.0, dt * 9.0))

		var base_sp := (0.0022 + pow(1.0 - draw_charge, 1.7) * 0.042 + draw_fatigue * 0.032) if drawing else 0.042
		spread_angle = lerpf(spread_angle, base_sp + walk_bob * 0.014, minf(1.0, dt * 14.0))

		player_pos.x = clampf(player_pos.x, -33.5, 33.5)
		var on_tower := absf(player_pos.x) > 28.0
		player_pos.z = clampf(player_pos.z, -4.6, 1.8 if on_tower else -0.22)
		if absf(player_pos.x)<6.5: player_pos.z = maxf(-3.50,player_pos.z)
		var floor_y := (WorldBuilder.TOWER_DECK_Y if on_tower else WorldBuilder.WALL_HEIGHT) + (1.20 if player_wounded_timer > 0.0 else 1.97)
		player_pos.y = lerpf(player_pos.y, floor_y, minf(1.0, dt * 8.0))

		var bob_y := absf(sin(battle_time * 7.5)) * 0.032 * walk_bob
		var fx := draw_fatigue * sin(battle_time * 23.0) * 0.004
		var fy := draw_fatigue * cos(battle_time * 19.0) * 0.004
		aim_lag = aim_lag.lerp(Vector2.ZERO,1.0-exp(-11.0*dt))
		var breathing := sin(battle_time*1.72) * 0.009 * (1.0-draw_charge)
		cam.position = player_pos + Vector3(sh_x, bob_y + sh_y + breathing, 0.0)
		cam.rotation_order = EULER_ORDER_YXZ
		cam.rotation = Vector3(clampf(pitch + recoil_pitch + fy, -1.25, 0.85), yaw + fx, 0.0)
		fp_bow.update_state(draw_charge, bow_recoil, nock_prog, draw_fatigue, walk_bob, battle_time,aim_lag,cam.fov)
	elif cam_mode == "free":
		cam.rotation_order = EULER_ORDER_YXZ
		cam.rotation = Vector3(free_pitch,free_yaw,0.0)
		var axis := _move_axes()
		var altitude := float(Input.is_key_pressed(KEY_V))-float(Input.is_key_pressed(KEY_B))
		var fly := cam.basis.x*axis.x-cam.basis.z*axis.y+Vector3.UP*altitude
		free_pos += fly.limit_length(1.0)*dt*(22.0 if Input.is_key_pressed(KEY_SHIFT) else 8.0)
		free_pos = free_pos.clamp(Vector3(-55,.50,-32),Vector3(55,42,82))
		cam.position = free_pos
	elif cam_mode == "director":
		_direct_camera(dt)
	elif cam_mode == "breach":
		var sway := sin(battle_time * 0.42) * 0.55
		cam.look_at_from_position(Vector3(-6.2 + sway + sh_x, WorldBuilder.WALL_HEIGHT + 3.0 + sh_y, 4.4), Vector3(0.0, WorldBuilder.WALL_HEIGHT - 0.6, 0.6), Vector3.UP)
	elif cam_mode == "tower":
		var sway := sin(battle_time * 0.35) * 0.45
		cam.look_at_from_position(Vector3(-34.0 + sh_x, WorldBuilder.TOWER_DECK_Y + 2.65 + sh_y, -4.2 + sway), Vector3(-3.0, WorldBuilder.WALL_HEIGHT - 0.6, 5.2), Vector3.UP)
	elif cam_mode == "field":
		var sway := sin(battle_time * 0.28) * 2.2
		cam.look_at_from_position(Vector3(12.5 + sway + sh_x, 4.4 + sh_y, 28.5), Vector3(0.0, WorldBuilder.WALL_HEIGHT + 0.8, -1.0), Vector3.UP)

func _move_axes() -> Vector2:
	return Vector2(float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A)),float(Input.is_key_pressed(KEY_W))-float(Input.is_key_pressed(KEY_S))).limit_length(1.0)

func _direct_camera(dt: float) -> void:
	if not paused: director_time -= dt
	if director_time <= 0.0:
		director_time = 6.8
		director_shot = (director_shot + 1) % 4
		if director_shot == 1:
			var lane := battle.pressure.find(battle.pressure.max())
			free_pos.x = WorldBuilder.LADDERS[lane].x
	var slide := 1.0 - director_time/6.8
	match director_shot:
		1:
			cam.look_at_from_position(Vector3(free_pos.x-5.4,11.8+slide,5.8-slide*2.0),Vector3(free_pos.x,8.7,1.6),Vector3.UP)
		2:
			cam.look_at_from_position(Vector3(18-5*slide,12.3,-3.2),Vector3(2,6,12),Vector3.UP)
		3:
			cam.look_at_from_position(Vector3(-9+slide*6,3.2,18),Vector3(0,8,0),Vector3.UP)
		_:
			if battle.gate <= 0.0:
				cam.look_at_from_position(Vector3(6,5,-13+slide*2),Vector3(0,1.8,-6),Vector3.UP)
			else:
				cam.look_at_from_position(Vector3(25,15,21-slide*7),Vector3(0,7,2),Vector3.UP)

func _update_boss_hud() -> void:
	for e in enemies:
		var u: WarriorUnit = e["unit"]
		if is_instance_valid(u) and not u.dead and u.is_boss:
			hud.update_boss_bar(true, e["name"], u.hp, u.max_hp, u.shield_hp)
			return
	hud.update_boss_bar(false)

# ==================== COMBAT SIMULATION ====================
func _ram_crewed() -> bool:
	for e in enemies:
		if not e.unit.dead and not e.is_ranged and absf(e.x)<9 and e.z < 17.0: return true
	return false

func _breach_gate() -> void:
	battle.gate_breaks += 1
	world.open_gate()
	audio.call_out("host",Vector3(0,2,3))
	hud.show_banner("城门已破  ·  守住内庭！",Color(1.0,0.57,0.26))
	var rush := 0
	for e in enemies:
		if e.state == "marching" and not e.is_ranged and absf(e.x)<14 and rush<6:
			e.state = "gate"
			rush += 1

func _step_objectives(dt: float) -> void:
	var board := 0
	var court := 0
	var guards := 0
	var living := 0
	battle.pressure.fill(0)
	for e in enemies:
		if e.unit.dead: continue
		living += 1
		if e.state == "fighting": board += 1
		if e.state == "court": court += 1
		if e.state == "climbing" or e.state == "fighting":
			var id := Rules.LANES.find(e.ladder.id)-1
			battle.pressure[id] += 4 if e.state == "fighting" else 1
	for d in defenders:
		if d.down_timer <= 0 and d.zone == "court": guards += 1
	world.update_host(battle_time, enemies_left_campaign if mode == "campaign" else 600)
	if mode != "campaign": return
	if enemies_left_campaign == 0 and living == 0:
		_finish_battle(true)
	elif battle.occupy(dt,board,court,guards):
		_finish_battle(false)

func _finish_battle(victory: bool) -> void:
	battle.finished = true
	_open_council()
	hud.show_outcome(victory,battle,battle_time,total_kills,player_kills,player_headshots,defender_casualties)
	audio.play_2d("warhorn",-4.0,1.13 if victory else 0.79)

func _step_spawning(dt: float) -> void:
	if mode == "campaign":
		wave = 1 + int(battle.deployed/350.0)
		if enemies_left_campaign <= 0: return
	else:
		wave_timer += dt
		if wave_timer >= 48.0:
			wave_timer -= 48.0
			wave += 1
			battle.next_lord = battle.deployed
			hud.show_banner("第 %d 波  ·  援军压境" % wave)
	if mode == "endless" and reserve_defenders < 40:
		reserve_defenders += 150
		hud.push_log("无尽守城 · 150 名援兵抵达内堡。","cyan")
	if enemies.size() >= MAX_ACTIVE_ENEMIES: return
	spawn_timer -= dt
	if spawn_timer > 0: return
	for i in range(randi_range(3,5)):
		if enemies.size() >= MAX_ACTIVE_ENEMIES or (mode=="campaign" and enemies_left_campaign<=0): break
		if battle.deployed >= battle.next_lord:
			battle.next_lord += 350 if mode == "campaign" else 100000
			_spawn_enemy(false,"warlord")
			audio.call_out("host",Vector3(0,2,23))
			hud.push_log("红披风的敌军领主率援军抵达！","event")
		else:
			_spawn_enemy()
	spawn_timer = randf_range(0.47,0.77)*float(Rules.INTERVAL[difficulty])

func _pick_target(d: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_score := -1e9
	var is_tower: bool = String(d["zone"]).contains("tower")
	for e in enemies:
		var u: WarriorUnit = e["unit"]
		if u.dead:
			continue
		var dist := Vector2(e["x"] - d["x"], e["z"] - d["z"]).length()
		if e.state == "court" or (e.state == "gate" and e.z < 1.0): continue
		if dist > 68.0:
			continue
		var score := 0.0
		if e["state"] == "climbing": score += 90.0 + float(e["climb_t"]) * 65.0
		elif e["state"] == "fighting": score += 135.0
		elif e["state"] == "shooting": score += 74.0
		else: score += maxf(0.0, 62.0 - float(e["z"]) * 0.9)
		if e.state == "gate": score += 75.0
		if battle.focus > 0 and e.ladder.id == Rules.LANES[battle.focus]: score += 72.0
		if is_tower and u.has_shield: score += 26.0
		if u.is_boss: score += 12.0
		score -= dist * 0.8
		score += randf() * 34.0
		if score > best_score:
			best_score = score
			best = e
	return best

func _step_player_health(dt: float) -> void:
	if player_wounded_timer > 0.0:
		player_wounded_timer -= dt
		if player_wounded_timer <= 0.0:
			player_hp = player_max_hp
			hud.push_log("❤ 领主包扎完毕，重返城垛继续指挥守城！", "cyan")
		return
	if player_regen_delay > 0.0:
		player_regen_delay -= dt
	elif player_hp < player_max_hp:
		var in_cover := (player_pos.z < -1.1) or (cam_mode != "fp")
		player_hp = minf(player_max_hp, player_hp + (15.0 if in_cover else 8.0) * dt)

func _damage_player(raw_dmg: float, src_name: String, hit_vel: Vector3) -> void:
	if player_wounded_timer > 0.0:
		return
	var dmg := maxf(5.0, roundf(raw_dmg * 0.58 * float(Rules.DAMAGE[difficulty])))
	player_hp -= dmg
	player_regen_delay = 4.5
	cam_shake = maxf(cam_shake, 0.28)
	hud.flash_player_damage(0.42 if player_hp < 35.0 else 0.28)
	audio.play_2d("flesh_hit", -1.0, 0.88, 0.06)
	if player_hp <= 0.0:
		player_hp = 0.0
		player_wounded_timer = 5.5
		drawing = false
		queued_draw = false
		draw_charge = 0.0
		hud.show_banner("🩹 领主负伤倒地！卫兵掩护疗伤中 (5.5s)…", Color(1.0, 0.42, 0.34), 3.0)
		hud.push_log("⚠ 你被 %s 重创倒地！退后掩护 5.5 秒后重返城墙！" % src_name, "red")
	else:
		hud.push_log("⚠ 你被 %s 击中！（-%d 生命，剩余 %d）" % [src_name, int(dmg), int(ceilf(player_hp))], "red")

func _step_defenders(dt: float) -> void:
	reinforce_timer += dt
	if reinforce_timer >= 4.0:
		reinforce_timer = 0.0
		for d in defenders:
			if d["down_timer"] <= 0.0 and float(d.get("hit_cd", 0.0)) <= 0.0 and d["hp"] < d["max_hp"]:
				d["hp"] = minf(d["max_hp"], d["hp"] + (8.0 if d.zone == "court" else 6.0))

	for d in defenders:
		var u: WarriorUnit = d["unit"]
		if float(d.get("hit_cd", 0.0)) > 0.0:
			d["hit_cd"] = float(d["hit_cd"]) - dt
		if d["down_timer"] > 0.0:
			u.tick_anim(dt)
			d["down_timer"] -= dt * (2.0 if battle.rally_left > 0 else 1.0)
			if d["down_timer"] <= 0.0:
				if d["is_hero"]:
					d["hp"] = d["max_hp"]
					u.revive_for_reinforcement()
					hud.push_log("★ 随从 %s 重返城墙防线！" % d["name"], "cyan")
				elif reserve_defenders > 0:
					reserve_defenders -= 1
					d["hp"] = d["max_hp"]
					u.revive_for_reinforcement()
				else:
					d["down_timer"] = 2.0
			continue

		u.tick_anim(dt)
		d["atk_cd"] -= dt

		if not d.is_ranged and d.zone != "court":
			var home: float = d.home_x
			var support: float = home
			if d.zone == "breach" and absf(home) >= 1.72:
				var lane := 0 if home < 0 else 2
				if battle.pressure[lane] >= 5 or battle.focus == lane+1:
					support = float(WorldBuilder.LADDERS[lane].x)-signf(home)*(0.72 if d.kind == "shield" else 1.55)
			if absf(support-d.x) > 0.07:
				d.x = move_toward(d.x,support,dt*3.95)
				u.position.x = d.x
				u.rotation.y = signf(support-d.x)*PI/2.0
				u.play_base("jog")
				continue
			d.desired_yaw = lerp_angle(d.desired_yaw,0.0,dt)
		if d["is_ranged"]:
			var tgt: Dictionary = d["target"] if d["target"] is Dictionary else {}
			var tgt_unit: WarriorUnit = tgt.get("unit") if is_instance_valid(tgt.get("unit")) else null
			if tgt.is_empty() or tgt_unit == null or tgt_unit.dead:
				tgt = _pick_target(d)
				d["target"] = tgt
				tgt_unit = tgt.get("unit") if is_instance_valid(tgt.get("unit")) else null
			if not tgt.is_empty():
				d["desired_yaw"] = atan2(float(tgt["x"]) - float(d["x"]), float(tgt["z"]) - float(d["z"]))
			u.rotation.y = lerp_angle(u.rotation.y, d["desired_yaw"], minf(1.0, dt * 7.5))
			u.play_base("crossbow_aim" if d["kind"] == "crossbow" else "bow_draw", 1.0, 0.16)
			if d["atk_cd"] <= 0.0:
				if not tgt.is_empty() and tgt_unit != null and not tgt_unit.dead:
					_fire_defender_arrow(d, tgt, 1.0)
					d["atk_cd"] = float(d["cooldown"]) * randf_range(0.84, 1.16)
					d["target"] = _pick_target(d)
				else:
					d["atk_cd"] = 0.25
		else:
			u.rotation.y = lerp_angle(u.rotation.y, d["desired_yaw"], minf(1.0, dt * 9.0))
			u.play_base("idle_shield" if d["kind"] == "shield" else "idle_combat", 0.96, 0.18)
			if d["atk_cd"] <= 0.0:
				var reach := 3.3 if (d["kind"] == "halberd" or d["is_hero"]) else 2.4
				var hits: Array[Dictionary] = []
				for e in enemies:
					var eu: WarriorUnit = e["unit"]
					if eu.dead or absf(float(e.y)-float(d.y)) > 1.52 or (d.zone == "court" and e.state != "court"):
						continue
					var dist := Vector2(float(e["x"]) - float(d["x"]), float(e["z"]) - float(d["z"])).length()
					if dist <= reach:
						hits.append({"e": e, "dist": dist})
				if not hits.is_empty():
					hits.sort_custom(func(a, b): return a["dist"] < b["dist"])
					var primary: Dictionary = hits[0]["e"]
					d["desired_yaw"] = atan2(float(primary["x"]) - float(d["x"]), float(primary["z"]) - float(d["z"]))
					u.trigger_melee_attack()
					if randf() < 0.33: audio.call_out("push",u.position+Vector3.UP,u.voice_pitch)
					d["atk_cd"] = float(d["cooldown"]) * randf_range(0.85, 1.15)
					var is_heavy: bool = (String(d["kind"]) == "halberd" or bool(d["is_hero"]))
					vfx.spawn_slash(Vector3(d["x"], d["y"], d["z"]), d["desired_yaw"], is_heavy)
					audio.play_3d("sword_swing", Vector3(d["x"], d["y"] + 1.2, d["z"]), -8.0)
					audio.play_3d("sword_clash", Vector3(d["x"], d["y"] + 1.2, d["z"]), -4.5)
					var max_c := 3 if d["is_hero"] else (2 if d["kind"] == "halberd" else 1)
					for h in hits.slice(0, max_c):
						var te: Dictionary = h["e"]
						_damage_enemy(te, roundf(float(d["dmg"]) * randf_range(0.85, 1.15)), {
							"zone": "head" if randf() < 0.25 else "torso",
							"source_name": d["name"],
							"vel": Vector3(float(te["x"]) - float(d["x"]), 1.2, 3.2),
							"is_melee": true,
						})
				else:
					d["atk_cd"] = 0.22

func _step_enemies(dt: float) -> void:
	var climbers := {"west": [], "center": [], "east": []}
	for e in enemies:
		if not (e["unit"] as WarriorUnit).dead and e["state"] == "climbing":
			climbers[e["ladder"]["id"]].append(e)
	for k in climbers.keys():
		climbers[k].sort_custom(func(a, b): return a["climb_t"] > b["climb_t"])

	for i in range(enemies.size() - 1, -1, -1):
		var e := enemies[i]
		var u: WarriorUnit = e["unit"]
		if u.dead:
			enemies.remove_at(i)
			continue

		u.tick_anim(dt)
		e["atk_cd"] -= dt
		var lad: Dictionary = e["ladder"]

		e.pin = maxf(0,float(e.pin)-dt)
		if e.state == "gate" or e.state == "court":
			_fight_in_court(e,u,dt)
			continue
		if e["state"] == "marching":
			if bool(e.get("is_ranged", false)):
				var sp: Vector3 = e["shoot_spot"]
				var dx := sp.x - float(e["x"])
				var dz := sp.z - float(e["z"])
				var dist := sqrt(dx * dx + dz * dz)
				if dist < 1.2:
					e["state"] = "shooting"
				else:
					e["x"] += (dx / dist) * u.move_speed * dt
					e["z"] += (dz / dist) * u.move_speed * dt
					u.rotation.y = atan2(dx, dz)
				e["y"] = world._sample_valley_y(e["x"], e["z"])
				u.position = Vector3(e["x"], e["y"], e["z"])
				u.rotation.x = 0.0
				u.play_base("sprint", 1.05, 0.16)
			else:
				var gx := float(lad["x"]) + float(e["lane_off"])
				var gz := float(lad["foot_z"]) + 0.5
				var dx := gx - float(e["x"])
				var dz := gz - float(e["z"])
				var dist := sqrt(dx * dx + dz * dz)
				if dist < 1.2:
					var clear := true
					for other in climbers[lad.id]:
						if absf(other.lane_off-e.lane_off)<0.62 and other.climb_t < 0.13:
							clear = false
							break
					if clear:
						e.state = "climbing"
						e.climb_t = 0.02
						climbers[lad.id].append(e)
						if randf()<0.18: audio.call_out("cry",u.position+Vector3.UP,u.voice_pitch)
					else:
						u.play_base("idle_shield" if u.has_shield else "idle_combat")
						continue
				else:
					e["x"] += (dx / dist) * u.move_speed * dt
					e["z"] += (dz / dist) * u.move_speed * dt
					u.rotation.y = atan2(dx, dz)
				e["y"] = world._sample_valley_y(e["x"], e["z"])
				u.position = Vector3(e["x"], e["y"], e["z"])
				u.rotation.x = 0.0
				u.play_base("sprint", 1.08, 0.16)
		elif e["state"] == "shooting":
			e.retarget -= dt
			if e.retarget <= 0.0:
				e.aim = _pick_enemy_ranged_target(e)
				e.retarget = 2.8
			var target_pt: Vector3 = e.aim
			var dx := target_pt.x - float(e["x"])
			var dz := target_pt.z - float(e["z"])
			u.rotation.y = lerp_angle(u.rotation.y, atan2(dx, dz), minf(1.0, dt * 6.5))
			u.position = Vector3(e["x"], e["y"], e["z"])
			u.rotation.x = 0.0
			u.play_base("crossbow_aim" if e["type"] == "crossbow" else "bow_draw", 1.0, 0.16)
			if float(e["atk_cd"]) <= 0.0:
				_fire_enemy_arrow(e, target_pt)
				e.retarget = 0.0
				e["atk_cd"] = float(e.get("cooldown", 1.9)) * randf_range(0.84, 1.22)
		elif e["state"] == "climbing":
			var lad_len := sqrt(pow(float(lad["top_y"]), 2.0) + pow(float(lad["foot_z"]) - float(lad["top_z"]), 2.0))
			var limit := 1.0
			for other in climbers[lad.id]:
				if other.climb_t > e.climb_t and absf(other.lane_off-e.lane_off)<0.62:
					limit = minf(limit,other.climb_t-0.111)
			var blocked: bool = limit <= e.climb_t+0.0001 or e.pin > 0.0
			# The front rank can contest the lip. A guard nearby no longer locks the entire lane.
			if e.climb_t >= 0.905 and not blocked:
				var blocker := _find_defender_near(e.x,e.z,3.0)
				if not blocker.is_empty():
					e.press += dt
					var delay := 0.55 if u.is_boss else (1.18 if u.has_shield else 1.62)
					blocked = e.press < delay * float(Rules.INTERVAL[difficulty])
					if e.atk_cd <= 0.0:
						_enemy_strike(e,blocker)
			if not blocked:
				e.climb_t = minf(limit,e.climb_t+u.climb_speed*dt/lad_len)
			e["x"] = float(lad["x"]) + float(e["lane_off"])
			e["y"] = float(lad["top_y"]) * float(e["climb_t"])
			e["z"] = lerpf(float(lad["foot_z"]), float(lad["top_z"]), float(e["climb_t"]))
			u.position = Vector3(e["x"], e["y"], e["z"])
			u.rotation = Vector3(-0.34, PI, 0.0)
			u.play_base("climb_loop", 0.05 if blocked else 1.15, 0.14)
			if float(e["climb_t"]) >= 0.99:
				battle.boarders += 1
				audio.call_out("cry",u.position+Vector3.UP,u.voice_pitch)
				e["state"] = "fighting"
				e["y"] = WorldBuilder.WALL_HEIGHT
				e["z"] = -0.33
				u.rotation.x = 0.0
		elif e["state"] == "fighting":
			var def := _find_defender_near(e["x"], e["z"], 26.0)
			var p_dist := Vector2(player_pos.x - float(e["x"]), player_pos.z - float(e["z"])).length()
			var moving := false
			if cam_mode == "fp" and player_wounded_timer <= 0.0 and p_dist < 2.2:
				u.rotation.y = atan2(player_pos.x - float(e["x"]), player_pos.z - float(e["z"]))
				if float(e["atk_cd"]) <= 0.0:
					e["atk_cd"] = randf_range(1.05, 1.45)
					u.trigger_melee_attack()
					vfx.spawn_slash(Vector3(e["x"], e["y"], e["z"]), u.rotation.y, u.is_boss)
					_damage_player(u.dmg, e["name"], Vector3(player_pos.x - float(e["x"]), 0.4, player_pos.z - float(e["z"])))
			elif not def.is_empty():
				var dx := float(def["x"]) - float(e["x"])
				var dz := float(def["z"]) - float(e["z"])
				var dist := sqrt(dx * dx + dz * dz)
				if dist > 1.65:
					e["x"] += (dx / dist) * u.move_speed * 0.78 * dt
					e["z"] = clampf(float(e["z"]) + (dz / dist) * u.move_speed * 0.78 * dt, -4.6, -0.5)
					u.rotation.y = atan2(dx, dz)
					moving = true
				elif float(e["atk_cd"]) <= 0.0:
					_enemy_strike(e,def)
			u.position = Vector3(e["x"], e["y"], e["z"])
			u.play_base("sprint" if moving else ("idle_shield" if (u.has_shield and u.shield_hp > 0.0) else "idle_combat"), 1.0, 0.16)

func _enemy_strike(e: Dictionary, target: Dictionary) -> void:
	var u: WarriorUnit = e.unit
	var delta := Vector3(target.x-e.x,0.6,target.z-e.z)
	e.atk_cd = randf_range(0.89,1.19)
	u.rotation.y = atan2(delta.x,delta.z)
	u.trigger_melee_attack()
	audio.call_out("push",u.position+Vector3.UP,u.voice_pitch)
	audio.play_3d("sword_clash",u.position+Vector3.UP,-7.5)
	vfx.spawn_slash(u.position,u.rotation.y,u.is_boss)
	_damage_defender(target,u.dmg,e.name,delta,u.is_boss or e.type in ["knight","berserker"])

func _fight_in_court(e: Dictionary, u: WarriorUnit, dt: float) -> void:
	if e.state == "gate" and e.z < -5.7:
		e.state = "court"
		battle.entrants += 1
		audio.call_out("cry",u.position+Vector3.UP,u.voice_pitch)
	var target: Dictionary = _find_defender_near(e.x,e.z,16.0,true) if e.state == "court" else {}
	var gx: float = e.lane
	var gz := -13.0
	if e.z > 7.4:
		gx = 2.85*e.gate_side
		gz = 6.5
	elif e.z > 0.5:
		gx = 2.12*e.gate_side
		gz = 0.0
	elif not target.is_empty():
		gx = target.x
		gz = target.z
	var line := Vector2(gx-e.x,gz-e.z)
	if line.length() > (0.24 if target.is_empty() else 1.6):
		var shift := line.normalized()*u.move_speed*dt
		e.x += shift.x
		e.z += shift.y
		u.rotation.y = atan2(line.x,line.y)
		u.play_base("sprint")
	elif not target.is_empty() and e.atk_cd <= 0:
		_enemy_strike(e,target)
	else:
		u.play_base("idle_combat")
	e.y = world._sample_valley_y(e.x,e.z)
	u.position = Vector3(e.x,e.y,e.z)

func _pick_enemy_ranged_target(e: Dictionary) -> Vector3:
	if cam_mode == "fp" and player_wounded_timer <= 0 and player_pos.z > -1.1 and randf() < 0.059:
		return player_pos-Vector3(0,0.30,0)
	var alive_defs: Array[Dictionary] = []
	for d in defenders:
		if d.down_timer <= 0.0 and d.zone != "court" and absf(d.x-e.x)<31.0:
			alive_defs.append(d)
	if alive_defs.is_empty():
		return Vector3(0.0, WorldBuilder.WALL_HEIGHT + 1.2, -1.0)
	var pick: Dictionary = alive_defs[randi() % alive_defs.size()]
	return Vector3(float(pick["x"]), float(pick["y"]) + 1.52, float(pick["z"]))

func _fire_enemy_arrow(e: Dictionary, target_pt: Vector3) -> void:
	var origin := Vector3(float(e["x"]), float(e["y"]) + 1.55, float(e["z"]) - 0.35)
	var is_xbow: bool = (e["type"] == "crossbow")
	# Specify the apex through time of flight. Normalizing the result used to make most hits fall short.
	var flight_t := clampf(origin.distance_to(target_pt)/(33.0 if is_xbow else 28.0),0.74,1.72)
	var spread: float = (1.04 if is_xbow else 1.36) * float(Rules.INTERVAL[difficulty])
	var aim := target_pt + Vector3(randf_range(-spread,spread),randf_range(-0.52,0.52),randf_range(-0.62,0.62))
	var vel := (aim-origin)/flight_t + Vector3.UP*0.5*GRAVITY*flight_t
	var u: WarriorUnit = e["unit"]
	_spawn_arrow(origin, vel, false, u.dmg, e["name"], false, true)
	audio.play_3d("bow_release", origin, -10.5, 0.92 if is_xbow else 1.02, 0.10, 90)

func _find_defender_near(x: float, z: float, radius: float, court := false) -> Dictionary:
	var best: Dictionary = {}
	var best_d := radius
	for d in defenders:
		if (d.zone == "court") != court: continue
		if float(d["down_timer"]) > 0.0:
			continue
		var dist := Vector2(float(d["x"]) - x, float(d["z"]) - z).length()
		if dist < best_d:
			best_d = dist
			best = d
	return best

func _damage_defender(d: Dictionary, raw_dmg: float, src_name := "敌军", hit_vel := Vector3(0, 0.5, -2.5), is_heavy := false, is_head := false) -> void:
	if float(d["down_timer"]) > 0.0:
		return
	var u: WarriorUnit = d["unit"]
	var blk_chance := (0.28 if is_heavy else 0.44) if d["kind"] == "shield" else 0.0
	if randf() < blk_chance:
		u.trigger_shield_block()
		vfx.spawn_sparks(Vector3(d["x"], d["y"] + 1.15, d["z"] + 0.45), 11)
		audio.play_3d("shield_thunk", Vector3(d["x"], d["y"] + 1.1, d["z"]), -5.0)
		return
	d["hit_cd"] = 6.0
	u.trigger_stagger(is_head)
	var hit_pos := Vector3(float(d["x"]), float(d["y"]) + (1.52 if is_head else 1.12), float(d["z"]))
	vfx.spawn_blood(hit_pos, hit_vel, is_head)
	audio.play_3d("headshot" if is_head else "flesh_hit", hit_pos, -5.5 if is_head else -8.0)
	var dmg_mult: float = (1.38 if is_head else 1.0) * float(Rules.DAMAGE[difficulty])
	if src_name.contains("神射") or src_name.contains("弩"):
		dmg_mult *= 0.52
	else:
		dmg_mult *= 0.65
	u.react_to_hit(hit_vel,is_heavy)
	audio.call_out("hurt",hit_pos,u.voice_pitch)
	d["hp"] -= maxf(8.0, roundf(raw_dmg * dmg_mult))
	if float(d["hp"]) <= 0.0:
		d["hp"] = 0.0
		if not d.is_hero: defender_casualties += 1
		u.start_studio_death()
		vfx.spawn_blood_decal(Vector3(float(d["x"]), float(d["y"]), float(d["z"])), 1.05)
		if d["is_hero"]:
			d["down_timer"] = 14.0
			hud.push_log("⚠ 随从 %s 被 %s 击晕（14秒后重返防线）" % [d["name"], src_name], "red")
		elif reserve_defenders > 0:
			d["down_timer"] = float(Rules.RECOVERY[difficulty])
			if randf() < 0.55 or is_head:
				hud.push_log("💀 %s 战死于 %s！（预备队补位中）" % [d["name"], src_name], "red")
		else:
			d["down_timer"] = 18.0
			hud.push_log("💀 %s 阵亡！后备兵力耗尽，请速招募增援！" % d["name"], "red")

func _fire_defender_arrow(d: Dictionary, target: Dictionary, dmg_mult := 1.0, is_fire := false, salvo := false) -> void:
	if not is_instance_valid(target.get("unit")):
		return
	var origin := Vector3(float(d["x"]), float(d["y"]) + 1.52, float(d["z"]) + 0.35)
	var tu: WarriorUnit = target["unit"]
	var aim_pos := Vector3(float(target["x"]), float(target["y"]) + 1.35 * tu.scale_mult, float(target["z"]))
	var spd := 44.0 if d["kind"] == "crossbow" else 36.0
	var dist := origin.distance_to(aim_pos)
	var flight_t := maxf(0.08,dist/spd)
	if salvo: flight_t = clampf(flight_t*1.16,0.54,1.58)
	if d.kind == "reserve":
		flight_t = randf_range(1.23,1.57) + minf(0.32,dist*0.005)
		aim_pos.x += randf_range(-0.82,0.82)
		aim_pos.z += randf_range(-1.2,1.2)
	if target.state == "climbing":
		var future := minf(0.92,float(target.climb_t)+tu.climb_speed*flight_t/14.0)
		var step := maxf(0.0,future-float(target.climb_t))
		aim_pos += Vector3(0,9.48,-10.4)*step
	elif target.state == "marching" and not target.is_ranged:
		var goal := Vector3(target.ladder.x+target.lane_off,0,target.ladder.foot_z)
		aim_pos = aim_pos.move_toward(goal+Vector3.UP*1.35,tu.move_speed*flight_t*0.69)
	var spread := 0.32 if d.is_hero else (0.76 if salvo else 0.91)
	aim_pos += Vector3(randf_range(-spread,spread),randf_range(-spread*0.66,spread*0.66),randf_range(-spread,spread))
	var vel := (aim_pos-origin)/flight_t + Vector3.UP*0.5*GRAVITY*flight_t
	var tier_mult: float = (1.0 + float(arrow_tier-1)*0.085)*float(Rules.SUPPORT[difficulty])
	_spawn_arrow(origin,vel,false,roundf(d.dmg*dmg_mult*tier_mult),d.name,is_fire)
	arrows.back()["salvo"] = salvo
	if salvo: return
	audio.play_3d("bow_release", origin, -11.0, 1.0, 0.12, 65)

func _spawn_arrow(origin: Vector3, vel: Vector3, is_player: bool, a_dmg: float, src_name: String, is_fire := false, is_enemy := false) -> void:
	var node := arrow_ps.instantiate() as Node3D
	pbr.apply_to_tree(node, false)
	if is_player or is_enemy:
		var fl := node.find_child("Arrow_Fletch", true, false) as MeshInstance3D
		if fl and player_fletch_mat:
			fl.set_surface_override_material(0, player_fletch_mat)

	# Visible flight streak trail (pale-gold friendly, blazing fire, or crimson hostile enemy arrow!)
	var trail := MeshInstance3D.new()
	trail.name = "FlightTrail"
	trail.mesh = trail_mesh_fire if is_fire else trail_mesh_normal
	trail.material_override = trail_mat_fire if is_fire else (trail_mat_enemy if is_enemy else trail_mat_normal)
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	trail.position = Vector3(0.0, 0.0, -1.36 if is_fire else -1.06)
	node.add_child(trail)

	arrows_root.add_child(node)
	node.position = origin
	arrows.append({
		"node": node, "trail": trail, "pos": origin, "start_pos": origin, "vel": vel,
		"is_player": is_player, "is_fire": is_fire, "is_enemy": is_enemy, "dmg": a_dmg, "source_name": src_name, "age": 0.0,
	})

func _step_arrows(dt: float) -> void:
	for i in range(arrows.size() - 1, -1, -1):
		var a := arrows[i]
		a["age"] += dt
		var prev: Vector3 = a["pos"]
		var vel: Vector3 = a["vel"]
		var pos: Vector3 = prev + vel * dt - Vector3.UP * (0.5*GRAVITY*dt*dt)
		vel.y -= GRAVITY * dt
		a["pos"] = pos
		a["vel"] = vel

		var node: Node3D = a["node"]
		node.position = pos
		if vel.length_squared() > 0.05:
			var d := vel.normalized()
			var up := Vector3.UP if absf(d.y) < 0.96 else Vector3.RIGHT
			node.look_at(pos + d, up)
			node.rotate_object_local(Vector3.UP, PI)

		var hit := false
		var ext := (pos-prev).abs()+Vector3.ONE*0.82
		if not a.is_player and not a.get("zipped",false) and _seg_sphere_dist_sq(prev,pos,cam.position)<9.0 and a.age>0.025:
			a["zipped"] = true
			audio.play_3d("pass",pos,-10.5,1.0,0.13,170)
		if bool(a.get("is_enemy", false)):
			# Enemy incoming arrow: can hit Player on battlements or Defenders on walls/towers!
			if cam_mode == "fp" and player_wounded_timer <= 0.0:
				var p_center := Vector3(player_pos.x, player_pos.y - 0.35, player_pos.z)
				var pd2 := _seg_sphere_dist_sq(prev, pos, p_center)
				if pd2 <= 0.24:
					_damage_player(float(a["dmg"]), String(a["source_name"]), vel)
					hit = true
				elif pd2 <= 2.4 and not bool(a.get("zipped", false)):
					a["zipped"] = true
					audio.play_2d("bow_release", -9.5, 1.38, 0.08, 120)

			if not hit:
				for d in defenders:
					if float(d["down_timer"]) > 0.0:
						continue
					if absf(pos.x - float(d["x"])) > ext.x or absf(pos.z - float(d["z"])) > ext.z or d.zone == "court":
						continue
					if pos.y < float(d["y"]) - ext.y or pos.y > float(d["y"]) + 1.8 + ext.y:
						continue
					var head_c := Vector3(float(d["x"]), float(d["y"]) + 1.54, float(d["z"]))
					if _seg_sphere_dist_sq(prev, pos, head_c) <= 0.11:
						_damage_defender(d, float(a["dmg"]), String(a["source_name"]), vel, String(a["source_name"]).contains("弩"), true)
						hit = true
						break
					var torso_c := Vector3(float(d["x"]), float(d["y"]) + 1.05, float(d["z"]))
					if _seg_sphere_dist_sq(prev, pos, torso_c) <= 0.34:
						_damage_defender(d, float(a["dmg"]), String(a["source_name"]), vel, String(a["source_name"]).contains("弩"), false)
						hit = true
						break

			# Parapet stone wall block (only low waist-high masonry blocks arrows; overhead lobbed arrows rain onto rampart defenders!)
			if not hit and absf(pos.x) < 35.0 and pos.z <= 0.45 and pos.z >= -0.35 and pos.y <= WorldBuilder.WALL_HEIGHT + 0.68 and pos.y >= 1.0:
				var tr_e: Node = a.get("trail")
				if is_instance_valid(tr_e):
					tr_e.queue_free()
				world_arrows.append(node)
				if world_arrows.size() > MAX_WORLD_ARROWS:
					var old_e: Node3D = world_arrows.pop_front()
					old_e.queue_free()
				arrows.remove_at(i)
				continue
		else:
			for e in enemies:
				var u: WarriorUnit = e["unit"]
				if u.dead:
					continue
				if absf(pos.x - float(e["x"])) > ext.x or absf(pos.z - float(e["z"])) > ext.z or e.state == "court":
					continue
				if pos.y < float(e["y"]) - ext.y or pos.y > float(e["y"]) + 1.9 + ext.y:
					continue

				var sc := u.scale_mult
				var head_c := Vector3(e["x"], float(e["y"]) + 1.56 * sc, e["z"])
				var head_r := (0.35 if a["is_player"] else 0.26) * sc
				if _seg_sphere_dist_sq(prev, pos, head_c) <= head_r * head_r:
					var is_f: bool = a.get("is_fire", false)
					if is_f:
						vfx.spawn_fire_impact(head_c)
					_damage_enemy(e, a["dmg"], {
						"zone": "head", "hit_pos": head_c, "vel": vel,
						"is_player": a["is_player"], "source_name": a["source_name"],
						"is_fire": is_f,
						"embed_arrow": true, "shot_dist": (a["start_pos"] as Vector3).distance_to(head_c),
					})
					hit = true
					break

				var torso_c := Vector3(e["x"], float(e["y"]) + 1.05 * sc, e["z"])
				var torso_r := (0.48 if a["is_player"] else 0.42) * sc
				if _seg_sphere_dist_sq(prev, pos, torso_c) <= torso_r * torso_r:
					var is_f: bool = a.get("is_fire", false)
					var is_flank := absf(vel.x) > absf(vel.z) * 0.65
					var base_blk := 0.56 if a["is_player"] else 0.72
					var blk := (0.20 if is_flank else base_blk) if (u.has_shield and u.shield_hp > 0.0) else 0.0
					if randf() < blk:
						u.shield_hp -= float(a["dmg"]) * (1.5 if is_f else 1.0)
						u.trigger_shield_block()
						if is_f:
							vfx.spawn_fire_impact(pos)
						else:
							vfx.spawn_sparks(pos, 6)
						if a["is_player"]:
							audio.play_2d("shield_thunk", -2.5)
							hud.flash_hitmarker(false, 0, 0.0, true)
						else:
							audio.play_3d("shield_thunk", pos, -6.0)
						var stuck := arrow_ps.instantiate() as Node3D
						pbr.apply_to_tree(stuck, false)
						u.stick_arrow(stuck, pos, vel, "shield")
						if u.shield_hp <= 0.0 and u.shield_node:
							u.shield_node.visible = false
							if a["is_player"]: hud.push_log("💥 敌军盾牌被一箭射碎！", "cyan")
					else:
						if is_f:
							vfx.spawn_fire_impact(pos)
						_damage_enemy(e, a["dmg"], {
							"zone": "torso", "hit_pos": pos, "vel": vel,
							"is_player": a["is_player"], "source_name": a["source_name"],
							"is_fire": is_f,
							"embed_arrow": true, "shot_dist": (a["start_pos"] as Vector3).distance_to(torso_c),
						})
					hit = true
					break

		if hit and a.get("salvo",false): battle.volley_hits += 1
		if not hit and (pos.y <= world._sample_valley_y(pos.x, pos.z) + 0.08 or (pos.z <= 0.25 and pos.z >= -5.6 and pos.y <= WorldBuilder.WALL_HEIGHT)):
			# Embed missed arrows permanently into mud & castle masonry (strip flight trail first!)
			var tr: Node = a.get("trail")
			if is_instance_valid(tr):
				tr.queue_free()
			world_arrows.append(node)
			if world_arrows.size() > MAX_WORLD_ARROWS:
				var old: Node3D = world_arrows.pop_front()
				old.queue_free()
			arrows.remove_at(i)
			continue

		if hit or float(a["age"]) > 4.2:
			node.queue_free()
			arrows.remove_at(i)

func _seg_sphere_dist_sq(a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-6:
		return a.distance_squared_to(c)
	var t := clampf((c - a).dot(ab) / l2, 0.0, 1.0)
	return (a + ab * t).distance_squared_to(c)

func _damage_enemy(e: Dictionary, raw_dmg: float, meta: Dictionary) -> void:
	var u: WarriorUnit = e["unit"]
	if u.dead:
		return
	var is_head: bool = (meta.get("zone", "torso") == "head")
	var mult := 2.35 if is_head else 1.0
	var mit := 0.0 if meta.get("is_fire", false) else u.armor * (0.12 if is_head else 0.42)
	var final_dmg := maxf(12.0, roundf(raw_dmg * mult - mit))
	u.hp -= final_dmg

	var hit_pos: Vector3 = meta.get("hit_pos", Vector3(e["x"], float(e["y"]) + (1.55 if is_head else 1.05) * u.scale_mult, e["z"]))
	var hit_vel: Vector3 = meta.get("vel", Vector3(0, 0, 5))
	var is_player: bool = meta.get("is_player", false)

	vfx.spawn_blood(hit_pos, hit_vel, is_head)
	if meta.get("is_melee", false) or (is_head and u.armor >= 14.0):
		vfx.spawn_sparks(hit_pos, 9 if meta.get("is_melee", false) else 6)
	u.trigger_stagger(is_head)
	u.react_to_hit(hit_vel,is_head or is_player)
	if e.state == "climbing":
		e.pin = 0.23 if is_player else 0.10
		if is_player and u.hp > 0.0:
			e.climb_t = maxf(0.01,e.climb_t-0.024)
	if u.hp <= 0 or randf()<0.25: audio.call_out("hurt",hit_pos,u.voice_pitch)
	if meta.get("embed_arrow",false):
		audio.play_3d("knock",hit_pos,-9.0,0.98,0.12,95)

	if meta.get("embed_arrow", false):
		var stuck := arrow_ps.instantiate() as Node3D
		pbr.apply_to_tree(stuck, false)
		u.stick_arrow(stuck, hit_pos, hit_vel, "head" if is_head else "torso")

	if is_head:
		if is_player: audio.play_2d("headshot", 0.0, 1.0, 0.05)
		else: audio.play_3d("headshot", hit_pos, -4.0)
	elif not meta.get("is_melee", false) and not meta.get("is_fire", false):
		if is_player: audio.play_2d("flesh_hit", -2.5)
		else: audio.play_3d("flesh_hit", hit_pos, -8.0)

	if is_player:
		var s_dist: float = float(meta.get("shot_dist", 20.0))
		battle.hits += 1
		if is_head: battle.longest_headshot = maxf(battle.longest_headshot,s_dist)
		hud.flash_hitmarker(is_head, int(final_dmg), s_dist, false)
		if is_head:
			player_headshots += 1
			headshot_streak += 1
			streak_timer = 12.0
			cam_shake = maxf(cam_shake, 0.16)
			if headshot_streak >= 3:
				hud.show_banner("🎯 连续爆头 x%d · 百步穿杨！" % headshot_streak, Color(1.0, 0.84, 0.22), 1.8)
			hud.push_log("💀 头部命中！造成 %d 伤害（射程 %.0fm）" % [int(final_dmg), s_dist], "gold")
		else:
			headshot_streak = 0
			hud.push_log("命中造成 %d 点伤害。" % int(final_dmg), "ivory")

	if u.hp <= 0.0:
		total_kills += 1
		gold += u.bounty
		if is_player:
			player_kills += 1
			kill_streak += 1
			battle.peak_streak = maxi(battle.peak_streak,kill_streak)
			streak_timer = 12.0
			if kill_streak == 5 or (kill_streak >= 10 and kill_streak % 5 == 0):
				hud.show_banner("🔥 领主连杀 x%d · 箭无虚发！" % kill_streak, Color(1.0, 0.65, 0.24), 2.0)

		var is_flat: bool = (String(e["state"]) != "climbing")
		if is_flat:
			var fy := WorldBuilder.WALL_HEIGHT if float(e["y"]) >= WorldBuilder.WALL_HEIGHT - 0.4 else world._sample_valley_y(e["x"], e["z"])
			u.position = Vector3(e["x"], fy, e["z"])
			u.rotation = Vector3(0.0, u.rotation.y + randf_range(-0.35, 0.35), 0.0)
			u.start_studio_death()
			vfx.spawn_blood_decal(Vector3(e["x"], fy, e["z"]), 1.25 if is_head else 0.95)
			corpses.append({"unit": u, "settled": true, "vel": Vector3.ZERO, "ang": Vector3.ZERO})
		else:
			u.start_studio_death()
			var kn := hit_vel.normalized()
			var fv := Vector3(kn.x * 1.2 + randf_range(-0.85, 0.85), randf_range(0.3, 1.32), maxf(1.6, kn.z * 1.3 + 2.7))
			corpses.append({
				"unit": u, "settled": false, "vel": fv,
				"ang": Vector3(randf_range(0.6,1.25),randf_range(-1.0,1.0),randf_range(-0.75,0.75)),
			})

		if corpses.size() > MAX_CORPSES:
			var old: Dictionary = corpses.pop_front()
			old["unit"].queue_free()

		var sname: String = meta.get("source_name", "守军")
		if is_player:
			hud.push_log("★ 领主%s击杀了 %s" % ["（爆头）" if is_head else "", e["name"]], "gold")
		elif u.is_boss:
			hud.push_log("🏆 %s 斩杀了 %s！（+%d 第纳尔）" % [sname, e["name"], u.bounty], "gold")
		elif sname.contains("·"):
			hud.push_log("%s 击杀了 %s%s" % [sname, e["name"], "（爆头）" if is_head else ""], "cyan")
		elif randf() < 0.45 or is_head:
			hud.push_log("%s 击杀了 %s%s" % [sname, e["name"], "（爆头）" if is_head else ""], "green")

func _step_corpses(dt: float) -> void:
	for c in corpses:
		var u: WarriorUnit = c["unit"]
		u.tick_anim(dt)
		if c["settled"]:
			continue
		var v: Vector3 = c["vel"]
		u.position += v * dt
		v.y -= GRAVITY * dt
		c["vel"] = v
		u.rotation += (c["ang"] as Vector3) * dt
		var floor_y := world._sample_valley_y(u.position.x, u.position.z) + 0.22
		if u.position.y <= floor_y:
			u.position.y = floor_y
			if absf(v.y) > 4.2:
				v.y = -v.y * 0.22
				v.x *= 0.45
				v.z *= 0.45
				c["vel"] = v
				c["ang"] *= 0.4
			else:
				c["settled"] = true
				u.rotation.x = 0.0
				u.rotation.z = 0.0
				u.position.y = floor_y - 0.2
				vfx.spawn_blood_decal(Vector3(u.position.x, floor_y - 0.18, u.position.z), 1.05)
