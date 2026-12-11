extends Node3D

const GRAVITY := 18.5
const MAX_ACTIVE_ENEMIES := 64
const MAX_CORPSES := 36
const MAX_WORLD_ARROWS := 180

const ENEMY_SPECS := {
	"levy":      {"name": "帝国征召兵",   "hp": 60.0,  "armor": 4.0,  "dmg": 11.0, "speed": 4.1, "climb_speed": 1.9, "has_shield": false, "shield_hp": 0.0,   "bounty": 8},
	"shieldman": {"name": "帝国盾步兵",   "hp": 110.0, "armor": 15.0, "dmg": 17.0, "speed": 3.4, "climb_speed": 1.6, "has_shield": true,  "shield_hp": 95.0,  "bounty": 13},
	"berserker": {"name": "攀城狂战士",   "hp": 140.0, "armor": 10.0, "dmg": 29.0, "speed": 4.6, "climb_speed": 2.3, "has_shield": false, "shield_hp": 0.0,   "bounty": 18},
	"knight":    {"name": "铁甲重装骑士", "hp": 235.0, "armor": 32.0, "dmg": 35.0, "speed": 3.0, "climb_speed": 1.4, "has_shield": true,  "shield_hp": 190.0, "bounty": 32},
	"warlord":   {"name": "敌军攻城督军", "hp": 540.0, "armor": 42.0, "dmg": 48.0, "speed": 3.1, "climb_speed": 1.5, "has_shield": true,  "shield_hp": 280.0, "bounty": 120, "is_boss": true},
}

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
var oil_cd: float = 0.0
var oil_timer: float = 0.0
var unit_serial: int = 0

# First-Person Warband Archery & Rampart Controller (dead-center in open battlement crenel embrasure at X=-10.60!)
var player_pos := Vector3(-10.60, WorldBuilder.WALL_HEIGHT + 2.02, -0.62)
var yaw: float = 3.34
var pitch: float = -0.20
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

# Automated QA Screenshot Harness (`-- --qa-shots /dir`)
var qa_dir: String = ""
var qa_stage: int = 0
var qa_frames: int = 0

func _boot_log(msg: String) -> void:
	var elapsed := Time.get_ticks_msec() - boot_t0
	var mem_mb := int(OS.get_static_memory_usage() / (1024 * 1024))
	var line := "[%5d ms | %3d MB] %s" % [elapsed, mem_mb, msg]
	print(line)
	if not OS.has_feature("editor"):
		var log_path := OS.get_executable_path().get_base_dir().path_join("iron_bastion_boot.log")
		var f := FileAccess.open(log_path, FileAccess.READ_WRITE)
		if not f:
			f = FileAccess.open(log_path, FileAccess.WRITE)
		if f:
			f.seek_end()
			f.store_line(line)
			f.close()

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
	start_mode("endless")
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

func _connect_hud() -> void:
	hud.mode_selected.connect(func(m):
		if boot_ready: start_mode(m)
	)
	hud.cam_selected.connect(func(c):
		if boot_ready: set_cam_mode(c)
	)
	hud.toggle_lock_requested.connect(_toggle_mouse_lock)
	hud.speed_toggled.connect(func():
		speed_mult = 2.0 if speed_mult < 1.5 else 1.0
		hud.btn_speed.text = "%dx 倍速" % int(speed_mult)
	)
	hud.mute_toggled.connect(func():
		if not audio: return
		audio.set_muted(not audio.muted)
		hud.btn_mute.text = "🔇 已静音" if audio.muted else "🔊 真实音效"
	)
	hud.graphics_toggled.connect(func():
		if not world: return
		high_gfx = not high_gfx
		world.set_graphics_preset(high_gfx)
		hud.btn_gfx.text = "✨ 电影画质(高)" if high_gfx else "⚡ 960流畅模式"
	)
	hud.volley_requested.connect(trigger_volley)
	hud.oil_requested.connect(trigger_boiling_oil)
	hud.recruit_requested.connect(func(k, c):
		if boot_ready: recruit_unit(k, c)
	)

func _toggle_mouse_lock() -> void:
	if not boot_ready:
		return
	set_cam_mode("fp")
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func set_cam_mode(cm: String) -> void:
	cam_mode = cm
	hud.set_active_cam(cm)
	if fp_bow:
		fp_bow.visible = (cm == "fp")
	if cm != "fp" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _init_garrison() -> void:
	for d in defenders:
		d["unit"].queue_free()
	defenders.clear()

	# 1. Central Breach Nord Shield Wall + Companion Rolf + 2H Halberdiers!
	_spawn_defender("hero_melee", -1.1, WorldBuilder.WALL_HEIGHT, -1.05, "breach", "老兵·罗尔夫")
	for i in range(7):
		var x := -2.5 + (float(i) / 6.0) * 5.0
		_spawn_defender("shield", x, WorldBuilder.WALL_HEIGHT, -0.95 - float(i % 2) * 0.55, "breach", "诺德皇家侍卫")
	for i in range(5):
		var x := -2.0 + (float(i) / 4.0) * 4.0
		_spawn_defender("halberd", x, WorldBuilder.WALL_HEIGHT, -2.0, "breach", "帝国双手斩马卫")

	# 2. West & East Side Ladder Blockers
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var lx: float = side * 15.5
		for i in range(2):
			_spawn_defender("shield", lx + (-0.65 if i == 0 else 0.65), WorldBuilder.WALL_HEIGHT, -1.05, "west" if side < 0.0 else "east", "诺德皇家侍卫")
		_spawn_defender("halberd", lx, WorldBuilder.WALL_HEIGHT, -1.95, "west" if side < 0.0 else "east", "重甲长戟卫")

	# 3. Wall Battlement Longbowmen (Infinite Arrows!)
	for ax_v in [-25.0, -21.5, -18.5, -11.8, -8.2, 8.2, 11.8, 18.5, 21.5, 25.0]:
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

func _spawn_defender(kind: String, x: float, y: float, z: float, zone: String, uname: String) -> void:
	unit_serial += 1
	var is_ranged := (kind == "archer" or kind == "crossbow" or kind == "hero_ranged")
	var is_hero := kind.begins_with("hero_")
	var role := "ranged" if is_ranged else ("halberd" if kind == "halberd" else "melee")
	var u := WarriorUnit.new()
	u.setup({
		"side": "def", "kind": kind, "role": role, "name": uname,
		"is_hero": is_hero, "has_shield": (kind == "shield"),
		"hp": 420.0 if is_hero else (200.0 if kind == "shield" else 135.0),
		"dmg": 78.0 if is_hero else (58.0 if kind == "crossbow" else (46.0 if is_ranged else (44.0 if kind == "halberd" else 30.0))),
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
		"down_timer": 0.0,
		"target": null,
	})

func recruit_unit(kind: String, cost: int) -> void:
	if gold < cost:
		hud.push_log("第纳尔不足，先多杀敌赚取赏金！", "red")
		return
	gold -= cost
	reserve_defenders += 4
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

func start_mode(new_mode: String) -> void:
	mode = new_mode
	hud.set_active_mode(mode)
	battle_time = 0.0
	wave = 1
	wave_timer = 0.0
	spawn_timer = 0.0
	volley_cd = 0.0
	oil_cd = 0.0
	oil_timer = 0.0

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

	if mode == "campaign":
		enemies_left_campaign = 3000
		reserve_defenders = 260
		hud.push_log("⚔ 史诗守城打响：300 守军 vs 3,000 帝国大军！", "event")
	else:
		enemies_left_campaign = 0
		reserve_defenders = 260
		hud.push_log("⚔ 无尽守城开始：弓箭无限！按住左键拉弓爆头，或切 2 号机位挂机看戏！", "event")

	# Immediate epic siege vanguard (38 attackers on ladders & approach, ramping smoothly up to 64!)
	for i in range(38):
		_spawn_enemy(true, "warlord" if i == 0 else "")
	audio.play_2d("warhorn", -4.0, 0.96, 0.03)

func _spawn_enemy(initial := false, forced_type := "") -> void:
	unit_serial += 1
	var t := forced_type
	if t == "":
		var r := randf()
		if r < 0.30: t = "levy"
		elif r < 0.62: t = "shieldman"
		elif r < 0.82: t = "berserker"
		else: t = "knight"
	var spec: Dictionary = ENEMY_SPECS[t]
	var uname: String = spec["name"]
	if t == "warlord":
		uname = "%s (%s)" % [WARLORD_NAMES[randi() % WARLORD_NAMES.size()], spec["name"]]

	var lad: Dictionary = WorldBuilder.LADDERS[1] if (t == "warlord" or randf() < 0.56) else WorldBuilder.LADDERS[0 if randf() < 0.5 else 2]
	var lane_off := randf_range(-0.95, 0.95) if int(lad["lanes"]) == 2 else randf_range(-0.35, 0.35)

	var u := WarriorUnit.new()
	u.setup({
		"side": "atk", "type": t, "role": "melee", "name": uname,
		"is_boss": spec.get("is_boss", false),
		"has_shield": spec["has_shield"], "shield_hp": spec["shield_hp"],
		"hp": spec["hp"], "armor": spec["armor"], "dmg": spec["dmg"],
		"speed": spec["speed"], "climb_speed": spec["climb_speed"], "bounty": spec["bounty"],
	}, pbr, unit_serial)
	units_root.add_child(u)

	var state := "marching"
	var climb_t := 0.0
	var x := float(lad["x"]) + randf_range(-16.0, 16.0)
	var y := 0.0
	var z := randf_range(34.0, 62.0)

	if initial:
		if t == "warlord":
			state = "climbing"
			climb_t = 0.78
			x = float(lad["x"]) + lane_off * 0.4
			y = float(lad["top_y"]) * climb_t
			z = lerpf(float(lad["foot_z"]), float(lad["top_z"]), climb_t)
		elif randf() < 0.52:
			state = "climbing"
			climb_t = randf_range(0.08, 0.90)
			x = float(lad["x"]) + lane_off
			y = float(lad["top_y"]) * climb_t
			z = lerpf(float(lad["foot_z"]), float(lad["top_z"]), climb_t)
		else:
			z = randf_range(12.5, 42.0)

	u.position = Vector3(x, y, z)
	u.rotation.y = PI
	enemies.append({
		"unit": u, "type": t, "name": uname, "ladder": lad, "lane_off": lane_off,
		"state": state, "climb_t": climb_t, "x": x, "y": y, "z": z,
		"atk_cd": randf_range(0.3, 1.1),
	})

func trigger_volley() -> void:
	if not boot_ready or volley_cd > 0.0:
		return
	volley_cd = 16.0
	audio.play_2d("warhorn", -3.0, 1.15, 0.02)
	hud.push_log("🏹 军令：全军齐射！遮天蔽日的箭雨倾泻而下！", "event")
	for d in defenders:
		if d["is_ranged"] and d["down_timer"] <= 0.0:
			var target := _pick_target(d)
			if not target.is_empty():
				_fire_defender_arrow(d, target, 1.25)

func trigger_boiling_oil() -> void:
	if not boot_ready or oil_cd > 0.0:
		return
	oil_cd = 22.0
	oil_timer = 3.2
	audio.play_2d("warhorn", -4.0, 0.84, 0.02)
	hud.push_log("🔥 军令：倾倒滚油！烈火沿着三座云梯轰然倾泻！", "event")
	var toasted := 0
	for e in enemies:
		var u: WarriorUnit = e["unit"]
		if not u.dead and (e["state"] == "climbing" or e["z"] < 14.0):
			_damage_enemy(e, 145.0, {"zone": "torso", "source_name": "滚油火海", "vel": Vector3(0, -4, 4), "is_fire": true})
			toasted += 1
	hud.push_log("🔥 滚油烈焰重创了 %d 名攀城敌军！" % toasted, "gold")

# ==================== INPUT & FIRST-PERSON ARCHERY ====================
func _unhandled_input(event: InputEvent) -> void:
	if not boot_ready:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: set_cam_mode("fp")
			KEY_2: set_cam_mode("breach")
			KEY_3: set_cam_mode("tower")
			KEY_4: set_cam_mode("field")
			KEY_Q: trigger_volley()
			KEY_E: trigger_boiling_oil()
			KEY_SPACE: paused = not paused
			KEY_H: hud.set_cinema_mode(hud.hud_shell.visible)
			KEY_F11:
				var m := DisplayServer.window_get_mode()
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
			KEY_ESCAPE:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if cam_mode == "fp":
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
					zooming = true
					dragging_look = true
			else:
				zooming = false
				dragging_look = false

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if cam_mode == "fp" and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or dragging_look):
			var sens := 0.0014 if zooming else 0.0024
			yaw -= mm.relative.x * sens
			pitch = clampf(pitch - mm.relative.y * sens, -1.25, 0.85)

func _begin_bow_draw() -> void:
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

	var spd := 28.0 + ch * 42.0
	var p_dmg := roundf(58.0 + ch * ch * 142.0)
	var origin := cam.global_position + fwd * 0.75 - Vector3(0, 0.05, 0)
	_spawn_arrow(origin, fwd * spd, true, p_dmg, "领主")
	audio.play_2d("bow_release", -1.5, 0.90 + ch * 0.18, 0.05)

# ==================== MAIN GAME LOOP ====================
func _process(raw_dt: float) -> void:
	if not boot_ready:
		return
	var ui_dt := minf(raw_dt, 0.05)
	_step_camera_and_bow(ui_dt)

	if not paused:
		var dt := ui_dt * speed_mult
		battle_time += dt
		volley_cd = maxf(0.0, volley_cd - dt)
		oil_cd = maxf(0.0, oil_cd - dt)

		world.update_fx(battle_time)

		if oil_timer > 0.0:
			oil_timer -= dt
			for lad in WorldBuilder.LADDERS:
				if randf() < 0.7:
					var t := randf()
					var fp := Vector3(
						float(lad["x"]) + randf_range(-float(lad["width"]) * 0.45, float(lad["width"]) * 0.45),
						float(lad["top_y"]) * t + 0.35,
						lerpf(float(lad["foot_z"]), float(lad["top_z"]), t)
					)
					vfx.spawn_oil_flame(fp)

		_step_spawning(dt)
		_step_defenders(dt)
		_step_enemies(dt)
		_step_arrows(dt)
		_step_corpses(dt)
		vfx.step(dt)

	hud.update_reticle(spread_angle, drawing, draw_charge, draw_fatigue, ui_dt)
	var wall_alive := 0
	for d in defenders:
		if d["down_timer"] <= 0.0:
			wall_alive += 1
	hud.update_stats(
		wall_alive + reserve_defenders, wall_alive, wave, enemies.size(),
		total_kills, player_kills, player_headshots, gold,
		volley_cd, oil_cd, int(Engine.get_frames_per_second())
	)

	if qa_dir != "":
		_step_qa_capture()

func _step_qa_capture() -> void:
	qa_frames += 1
	if qa_stage == 0:
		if qa_frames == 3 and not drawing:
			_begin_bow_draw()
			draw_charge = 0.78
		if qa_frames >= 8:
			_save_qa_shot("shot1_fp.png")
			drawing = false; draw_charge = 0.0
			set_cam_mode("breach")
			qa_stage = 1; qa_frames = 0
	elif qa_stage == 1 and qa_frames >= 6:
		_save_qa_shot("shot2_breach.png")
		set_cam_mode("tower")
		qa_stage = 2; qa_frames = 0
	elif qa_stage == 2 and qa_frames >= 4:
		_save_qa_shot("shot3_tower.png")
		set_cam_mode("field")
		qa_stage = 3; qa_frames = 0
	elif qa_stage == 3 and qa_frames >= 4:
		_save_qa_shot("shot4_field.png")
		print("QA_COMPLETE defs=%d enemies=%d corpses=%d arrows=%d" % [defenders.size(), enemies.size(), corpses.size(), arrows.size()])
		get_tree().quit()

func _save_qa_shot(filename: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var full := qa_dir.path_join(filename)
	img.save_png(full)
	print("SAVED_QA_SHOT: ", full, " (", img.get_width(), "x", img.get_height(), ")")

func _step_camera_and_bow(dt: float) -> void:
	bow_recoil = maxf(0.0, bow_recoil - dt * 4.2)
	recoil_pitch = maxf(0.0, recoil_pitch - dt * 0.11)
	strain_sfx_cd = maxf(0.0, strain_sfx_cd - dt)

	if nock_prog < 1.0:
		nock_prog = minf(1.0, nock_prog + dt * 2.5)
		if not nock_sfx_played and nock_prog >= 0.42:
			nock_sfx_played = true
			audio.play_2d("arrow_nock", -5.0, 1.0, 0.06)
		if nock_prog >= 0.99 and queued_draw:
			_begin_bow_draw()

	if drawing:
		draw_charge = minf(1.0, draw_charge + dt * 1.42)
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

	var target_fov := 66.0
	if cam_mode == "fp":
		target_fov = 34.0 if zooming else (66.0 - draw_charge * 8.0 if drawing else 66.0)
	elif cam_mode == "field":
		target_fov = 58.0
	cam.fov = lerpf(cam.fov, target_fov, minf(1.0, dt * 10.0))

	if cam_mode == "fp":
		var move_spd := 3.4 if drawing else 6.4
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var moving := false
		if Input.is_key_pressed(KEY_W): player_pos += fwd * move_spd * dt; moving = true
		if Input.is_key_pressed(KEY_S): player_pos -= fwd * move_spd * dt; moving = true
		if Input.is_key_pressed(KEY_D): player_pos += right * move_spd * dt; moving = true
		if Input.is_key_pressed(KEY_A): player_pos -= right * move_spd * dt; moving = true
		walk_bob = lerpf(walk_bob, 1.0 if moving else 0.0, minf(1.0, dt * 9.0))

		var base_sp := (0.0025 + pow(1.0 - draw_charge, 1.7) * 0.045 + draw_fatigue * 0.036) if drawing else 0.046
		spread_angle = lerpf(spread_angle, base_sp + walk_bob * 0.015, minf(1.0, dt * 14.0))

		player_pos.x = clampf(player_pos.x, -33.5, 33.5)
		var on_tower := absf(player_pos.x) > 28.0
		player_pos.z = clampf(player_pos.z, -4.6, 1.8 if on_tower else -0.75)
		var floor_y := (WorldBuilder.TOWER_DECK_Y if on_tower else WorldBuilder.WALL_HEIGHT) + 1.95
		player_pos.y = lerpf(player_pos.y, floor_y, minf(1.0, dt * 8.0))

		var bob_y := absf(sin(battle_time * 7.5)) * 0.032 * walk_bob
		var fx := draw_fatigue * sin(battle_time * 23.0) * 0.004
		var fy := draw_fatigue * cos(battle_time * 19.0) * 0.004
		cam.position = Vector3(player_pos.x, player_pos.y + bob_y, player_pos.z)
		cam.rotation_order = EULER_ORDER_YXZ
		cam.rotation = Vector3(clampf(pitch + recoil_pitch + fy, -1.25, 0.85), yaw + fx, 0.0)
		fp_bow.update_state(draw_charge, bow_recoil, nock_prog, draw_fatigue, walk_bob, battle_time)
	elif cam_mode == "breach":
		var sway := sin(battle_time * 0.42) * 0.55
		cam.look_at_from_position(Vector3(-6.2 + sway, WorldBuilder.WALL_HEIGHT + 3.0, 4.4), Vector3(0.0, WorldBuilder.WALL_HEIGHT - 0.6, 0.6), Vector3.UP)
	elif cam_mode == "tower":
		var sway := sin(battle_time * 0.35) * 0.45
		cam.look_at_from_position(Vector3(-34.0, WorldBuilder.TOWER_DECK_Y + 2.65, -4.2 + sway), Vector3(-3.0, WorldBuilder.WALL_HEIGHT - 0.6, 5.2), Vector3.UP)
	elif cam_mode == "field":
		var sway := sin(battle_time * 0.28) * 2.2
		cam.look_at_from_position(Vector3(12.5 + sway, 4.4, 28.5), Vector3(0.0, WorldBuilder.WALL_HEIGHT + 0.8, -1.0), Vector3.UP)

# ==================== COMBAT SIMULATION ====================
func _step_spawning(dt: float) -> void:
	if mode == "campaign":
		if enemies_left_campaign > 0 and enemies.size() < MAX_ACTIVE_ENEMIES:
			spawn_timer -= dt
			if spawn_timer <= 0.0:
				var burst := mini(enemies_left_campaign, randi_range(2, 4))
				for i in range(burst):
					_spawn_enemy(false)
					enemies_left_campaign -= 1
				if enemies_left_campaign % 350 == 0 and enemies_left_campaign > 0:
					_spawn_enemy(false, "warlord")
					audio.play_2d("warhorn", -3.0, 0.94)
					hud.push_log("📯 警报：敌军攻城督军亲率精锐压上中门云梯！", "event")
				spawn_timer = randf_range(0.35, 0.68)
	else:
		wave_timer += dt
		if wave_timer >= 48.0:
			wave_timer = 0.0
			wave += 1
			_spawn_enemy(false, "warlord")
			audio.play_2d("warhorn", -3.0, 0.95)
			hud.push_log("📯 第 %d 波敌军主力压境！敌军督军现身云梯！" % wave, "event")
		if enemies.size() < MAX_ACTIVE_ENEMIES:
			spawn_timer -= dt
			if spawn_timer <= 0.0:
				for i in range(randi_range(2, 4)):
					_spawn_enemy(false)
				spawn_timer = randf_range(0.42, 0.82)

func _pick_target(d: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_score := -1e9
	var is_tower: bool = String(d["zone"]).contains("tower")
	for e in enemies:
		var u: WarriorUnit = e["unit"]
		if u.dead:
			continue
		var dist := Vector2(e["x"] - d["x"], e["z"] - d["z"]).length()
		if dist > 68.0:
			continue
		var score := 0.0
		if e["state"] == "climbing": score += 90.0 + float(e["climb_t"]) * 65.0
		elif e["state"] == "fighting": score += 120.0
		else: score += maxf(0.0, 62.0 - float(e["z"]) * 0.9)
		if is_tower and u.has_shield: score += 26.0
		if u.is_boss: score += 48.0
		score -= dist * 0.8
		score += randf() * 34.0
		if score > best_score:
			best_score = score
			best = e
	return best

func _step_defenders(dt: float) -> void:
	reinforce_timer += dt
	if reinforce_timer >= 2.5:
		reinforce_timer = 0.0
		for d in defenders:
			if d["down_timer"] <= 0.0 and d["hp"] < d["max_hp"]:
				d["hp"] = minf(d["max_hp"], d["hp"] + 12.0)

	for d in defenders:
		var u: WarriorUnit = d["unit"]
		if d["down_timer"] > 0.0:
			d["down_timer"] -= dt
			if d["down_timer"] <= 0.0:
				d["hp"] = d["max_hp"]
				u.visible = true
				hud.push_log("★ %s 重返城墙防线！" % d["name"], "cyan")
			continue

		u.tick_anim(dt)
		d["atk_cd"] -= dt

		if d["is_ranged"]:
			var tgt: Dictionary = d["target"] if d["target"] is Dictionary else {}
			if tgt.is_empty() or (tgt["unit"] as WarriorUnit).dead:
				tgt = _pick_target(d)
				d["target"] = tgt
			if not tgt.is_empty():
				d["desired_yaw"] = atan2(float(tgt["x"]) - float(d["x"]), float(tgt["z"]) - float(d["z"]))
			u.rotation.y = lerp_angle(u.rotation.y, d["desired_yaw"], minf(1.0, dt * 7.5))
			u.play_base("crossbow_aim" if d["kind"] == "crossbow" else "bow_draw", 1.0, 0.16)
			if d["atk_cd"] <= 0.0:
				if not tgt.is_empty() and not (tgt["unit"] as WarriorUnit).dead:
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
					if eu.dead or float(e["y"]) < WorldBuilder.WALL_HEIGHT - 2.0:
						continue
					var dist := Vector2(float(e["x"]) - float(d["x"]), float(e["z"]) - float(d["z"])).length()
					if dist <= reach:
						hits.append({"e": e, "dist": dist})
				if not hits.is_empty():
					hits.sort_custom(func(a, b): return a["dist"] < b["dist"])
					var primary: Dictionary = hits[0]["e"]
					d["desired_yaw"] = atan2(float(primary["x"]) - float(d["x"]), float(primary["z"]) - float(d["z"]))
					u.trigger_melee_attack()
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

		if e["state"] == "marching":
			var gx := float(lad["x"]) + float(e["lane_off"])
			var gz := float(lad["foot_z"]) + 0.5
			var dx := gx - float(e["x"])
			var dz := gz - float(e["z"])
			var dist := sqrt(dx * dx + dz * dz)
			if dist < 1.2:
				var cap := 22 if int(lad["lanes"]) == 2 else 12
				if climbers[lad["id"]].size() < cap:
					e["state"] = "climbing"
					e["climb_t"] = 0.02
				else:
					e["x"] += sin(battle_time * 2.0 + float(i)) * 0.8 * dt
			else:
				e["x"] += (dx / dist) * u.move_speed * dt
				e["z"] += (dz / dist) * u.move_speed * dt
				u.rotation.y = atan2(dx, dz)
			e["y"] = world._sample_valley_y(e["x"], e["z"])
			u.position = Vector3(e["x"], e["y"], e["z"])
			u.rotation.x = 0.0
			u.play_base("sprint", 1.08, 0.16)
		elif e["state"] == "climbing":
			var lad_len := sqrt(pow(float(lad["top_y"]), 2.0) + pow(float(lad["foot_z"]) - float(lad["top_z"]), 2.0))
			var blocked := false
			for other in climbers[lad["id"]]:
				if other != e and float(other["climb_t"]) > float(e["climb_t"]) and float(other["climb_t"]) - float(e["climb_t"]) < 0.088 and absf(float(other["lane_off"]) - float(e["lane_off"])) < 0.65:
					blocked = true
					break
			if float(e["climb_t"]) >= 0.88:
				var blocker := _find_defender_near(e["x"], e["z"], 2.4)
				if not blocker.is_empty():
					blocked = true
					if float(e["atk_cd"]) <= 0.0:
						e["atk_cd"] = randf_range(1.1, 1.5)
						vfx.spawn_slash(Vector3(e["x"], e["y"], e["z"]), PI, u.is_boss)
						_damage_defender(blocker, u.dmg)
			if not blocked:
				e["climb_t"] = minf(1.0, float(e["climb_t"]) + (u.climb_speed * dt) / lad_len)
			e["x"] = float(lad["x"]) + float(e["lane_off"])
			e["y"] = float(lad["top_y"]) * float(e["climb_t"])
			e["z"] = lerpf(float(lad["foot_z"]), float(lad["top_z"]), float(e["climb_t"]))
			u.position = Vector3(e["x"], e["y"], e["z"])
			u.rotation = Vector3(-0.34, PI, 0.0)
			u.play_base("climb_loop", 0.05 if blocked else 1.15, 0.14)
			if float(e["climb_t"]) >= 0.99 and _find_defender_near(e["x"], e["z"], 2.0).is_empty():
				e["state"] = "fighting"
				e["y"] = WorldBuilder.WALL_HEIGHT
				e["z"] = -0.85
				u.rotation.x = 0.0
		elif e["state"] == "fighting":
			var def := _find_defender_near(e["x"], e["z"], 26.0)
			var moving := false
			if not def.is_empty():
				var dx := float(def["x"]) - float(e["x"])
				var dz := float(def["z"]) - float(e["z"])
				var dist := sqrt(dx * dx + dz * dz)
				if dist > 1.55:
					e["x"] += (dx / dist) * u.move_speed * 0.72 * dt
					e["z"] = clampf(float(e["z"]) + (dz / dist) * u.move_speed * 0.72 * dt, -4.6, -0.5)
					u.rotation.y = atan2(dx, dz)
					moving = true
				elif float(e["atk_cd"]) <= 0.0:
					e["atk_cd"] = randf_range(1.0, 1.4)
					u.trigger_melee_attack()
					vfx.spawn_slash(Vector3(e["x"], e["y"], e["z"]), u.rotation.y, u.is_boss)
					_damage_defender(def, u.dmg)
			u.position = Vector3(e["x"], e["y"], e["z"])
			u.play_base("sprint" if moving else ("idle_shield" if (u.has_shield and u.shield_hp > 0.0) else "idle_combat"), 1.0, 0.16)

func _find_defender_near(x: float, z: float, radius: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := radius
	for d in defenders:
		if float(d["down_timer"]) > 0.0:
			continue
		var dist := Vector2(float(d["x"]) - x, float(d["z"]) - z).length()
		if dist < best_d:
			best_d = dist
			best = d
	return best

func _damage_defender(d: Dictionary, raw_dmg: float) -> void:
	var u: WarriorUnit = d["unit"]
	if d["kind"] == "shield" and randf() < 0.78:
		u.trigger_shield_block()
		vfx.spawn_sparks(Vector3(d["x"], d["y"] + 1.15, d["z"] + 0.45), 11)
		audio.play_3d("shield_thunk", Vector3(d["x"], d["y"] + 1.1, d["z"]), -5.0)
		return
	u.trigger_stagger(false)
	d["hp"] -= maxf(4.0, roundf(raw_dmg * 0.55))
	if float(d["hp"]) <= 0.0:
		if d["is_hero"]:
			d["down_timer"] = 16.0
			u.visible = false
			hud.push_log("⚠ 随从 %s 被击晕（16秒后重返防线）" % d["name"], "red")
		elif reserve_defenders > 0:
			reserve_defenders -= 1
			d["hp"] = d["max_hp"]
		else:
			d["down_timer"] = 14.0
			u.visible = false

func _fire_defender_arrow(d: Dictionary, target: Dictionary, dmg_mult := 1.0) -> void:
	var origin := Vector3(float(d["x"]), float(d["y"]) + 1.52, float(d["z"]) + 0.35)
	var tu: WarriorUnit = target["unit"]
	var aim_pos := Vector3(float(target["x"]), float(target["y"]) + 1.35 * tu.scale_mult, float(target["z"]))
	var spd := 44.0 if d["kind"] == "crossbow" else 36.0
	var dist := origin.distance_to(aim_pos)
	var flight_t := dist / spd
	aim_pos.y += 0.5 * GRAVITY * flight_t * flight_t
	var spread := 0.25 if d["is_hero"] else 0.72
	aim_pos += Vector3(randf_range(-spread, spread), randf_range(-spread * 0.6, spread * 0.6), randf_range(-spread, spread))
	var vel := (aim_pos - origin).normalized() * spd
	_spawn_arrow(origin, vel, false, roundf(float(d["dmg"]) * dmg_mult), d["name"])
	audio.play_3d("bow_release", origin, -11.0, 1.0, 0.12, 65)

func _spawn_arrow(origin: Vector3, vel: Vector3, is_player: bool, a_dmg: float, src_name: String) -> void:
	var node := arrow_ps.instantiate() as Node3D
	pbr.apply_to_tree(node, false)
	if is_player:
		var fl := node.find_child("Arrow_Fletch", true, false) as MeshInstance3D
		if fl:
			var rmat := StandardMaterial3D.new()
			rmat.albedo_color = Color(0.82, 0.16, 0.12)
			rmat.emission_enabled = true
			rmat.emission = Color(0.7, 0.15, 0.10)
			rmat.emission_energy_multiplier = 0.6
			fl.set_surface_override_material(0, rmat)
	arrows_root.add_child(node)
	node.position = origin
	arrows.append({
		"node": node, "pos": origin, "start_pos": origin, "vel": vel,
		"is_player": is_player, "dmg": a_dmg, "source_name": src_name, "age": 0.0,
	})

func _step_arrows(dt: float) -> void:
	for i in range(arrows.size() - 1, -1, -1):
		var a := arrows[i]
		a["age"] += dt
		var prev: Vector3 = a["pos"]
		var vel: Vector3 = a["vel"]
		var pos: Vector3 = prev + vel * dt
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
		for e in enemies:
			var u: WarriorUnit = e["unit"]
			if u.dead:
				continue
			if absf(pos.x - float(e["x"])) > 1.25 or absf(pos.z - float(e["z"])) > 1.25:
				continue
			if pos.y < float(e["y"]) - 0.3 or pos.y > float(e["y"]) + 2.35:
				continue

			var sc := u.scale_mult
			var head_c := Vector3(e["x"], float(e["y"]) + 1.56 * sc, e["z"])
			var head_r := (0.35 if a["is_player"] else 0.26) * sc
			if _seg_sphere_dist_sq(prev, pos, head_c) <= head_r * head_r:
				_damage_enemy(e, a["dmg"], {
					"zone": "head", "hit_pos": head_c, "vel": vel,
					"is_player": a["is_player"], "source_name": a["source_name"],
					"embed_arrow": true, "shot_dist": (a["start_pos"] as Vector3).distance_to(head_c),
				})
				hit = true
				break

			var torso_c := Vector3(e["x"], float(e["y"]) + 1.05 * sc, e["z"])
			var torso_r := (0.48 if a["is_player"] else 0.42) * sc
			if _seg_sphere_dist_sq(prev, pos, torso_c) <= torso_r * torso_r:
				var is_flank := absf(vel.x) > absf(vel.z) * 0.65
				var blk := (0.18 if is_flank else 0.60) if (u.has_shield and u.shield_hp > 0.0) else 0.0
				if randf() < blk:
					u.shield_hp -= float(a["dmg"])
					u.trigger_shield_block()
					vfx.spawn_sparks(pos, 6)
					if a["is_player"]: audio.play_2d("shield_thunk", -2.5)
					else: audio.play_3d("shield_thunk", pos, -6.0)
					var stuck := arrow_ps.instantiate() as Node3D
					pbr.apply_to_tree(stuck, false)
					u.stick_arrow(stuck, pos, vel, "shield")
					if u.shield_hp <= 0.0 and u.shield_node:
						u.shield_node.visible = false
						if a["is_player"]: hud.push_log("敌军盾牌被一箭射碎！", "cyan")
				else:
					_damage_enemy(e, a["dmg"], {
						"zone": "torso", "hit_pos": pos, "vel": vel,
						"is_player": a["is_player"], "source_name": a["source_name"],
						"embed_arrow": true, "shot_dist": (a["start_pos"] as Vector3).distance_to(torso_c),
					})
				hit = true
				break

		if not hit and (pos.y <= world._sample_valley_y(pos.x, pos.z) + 0.08 or (pos.z <= 0.25 and pos.z >= -5.6 and pos.y <= WorldBuilder.WALL_HEIGHT)):
			# Embed missed arrows permanently into mud & castle masonry!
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
		hud.flash_hitmarker(is_head)
		if is_head:
			player_headshots += 1
			hud.push_log("头部命中！造成 %d 点伤害（射程难度 %.1f）" % [int(final_dmg), float(meta.get("shot_dist", 20.0)) * 0.19], "gold")
		else:
			hud.push_log("造成 %d 点伤害。" % int(final_dmg), "ivory")

	if u.hp <= 0.0:
		total_kills += 1
		gold += u.bounty
		if is_player:
			player_kills += 1

		var is_flat: bool = (String(e["state"]) != "climbing")
		if is_flat:
			var fy := WorldBuilder.WALL_HEIGHT if float(e["y"]) >= WorldBuilder.WALL_HEIGHT - 0.4 else world._sample_valley_y(e["x"], e["z"])
			u.position = Vector3(e["x"], fy, e["z"])
			u.rotation = Vector3(0.0, u.rotation.y + randf_range(-0.35, 0.35), 0.0)
			u.start_studio_death()
			vfx.spawn_blood_decal(Vector3(e["x"], fy, e["z"]), 1.25 if is_head else 0.95)
			corpses.append({"unit": u, "settled": true, "vel": Vector3.ZERO, "ang": Vector3.ZERO})
		else:
			u.dead = true
			var kn := hit_vel.normalized()
			var fv := Vector3(kn.x * 2.4 + randf_range(-1.3, 1.3), randf_range(1.4, 3.2), maxf(2.2, kn.z * 2.6 + 3.0))
			corpses.append({
				"unit": u, "settled": false, "vel": fv,
				"ang": Vector3(randf_range(2.8, 5.8), randf_range(-3.0, 3.0), randf_range(-3.6, 3.6)),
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
				u.rotation.x = PI * 0.5
				vfx.spawn_blood_decal(Vector3(u.position.x, floor_y - 0.18, u.position.z), 1.05)
