extends Node3D

## Live 3D Skyrim-Style Main Menu & Settings Launcher for Iron Bastion 3D (Nord52 Edition).
## Features sweeping camera over the fortress, teardrop braziers, persistent settings & 1-click entry
## into NordSiege (Modular Castle Wall Siege) or CharacterGym (Nord52 Showcase Workshop).

const FLAME_SHADER := preload("res://assets/nord52/fire_flame.gdshader")

var pbr: PBRMaterials
var world: WorldBuilder
var audio: AudioManager
var cam: Camera3D
var hero: BenchmarkSoldier
var flames: Array[ShaderMaterial] = []
var t: float = 0.0
var settings_panel: PanelContainer
var credits_panel: PanelContainer
var custom_panel: PanelContainer
var _b_mode_ref: Button
var _b_scale_ref: Button
var ui_layer: CanvasLayer

func _ready() -> void:
	GameSettings.ensure_initialized()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	pbr = PBRMaterials.new()
	world = WorldBuilder.new()
	world.build_world(self, pbr)
	GameSettings.apply_graphics(world)
	_upgrade_braziers()

	audio = AudioManager.new()
	add_child(audio)
	audio.play_bgm("menu")

	# Hero Captain standing heroically on the battlements overlooking the siege valley!
	hero = BenchmarkSoldier.new()
	add_child(hero)
	hero.setup(pbr, "captain")
	hero.feet_pos = Vector3(2.8, WorldBuilder.WALL_HEIGHT, -0.75)
	hero.ground_y = WorldBuilder.WALL_HEIGHT
	hero.facing_yaw = 0.25
	hero.rotation.y = 0.25
	hero.set_weapon_stance("shield")

	cam = Camera3D.new()
	cam.fov = 48.0
	cam.near = 0.08
	cam.far = 280.0
	cam.current = true
	add_child(cam)

	_build_menu_ui()

func _upgrade_braziers() -> void:
	for fm in world.flame_meshes:
		var m := fm["mesh"] as MeshInstance3D
		if is_instance_valid(m):
			m.visible = false
	var fx := find_child("CastleFX", true, false) as Node3D
	if not fx:
		return
	var qm := QuadMesh.new()
	qm.size = Vector2(0.88, 1.24)
	var camp_qm := QuadMesh.new()
	camp_qm.size = Vector2(1.45, 1.95)
	var spots := [
		Vector3(-7.2, WorldBuilder.WALL_HEIGHT + 1.42, -0.35),
		Vector3(7.2,  WorldBuilder.WALL_HEIGHT + 1.42, -0.35),
		Vector3(-20.0, WorldBuilder.WALL_HEIGHT + 1.42, -0.35),
		Vector3(20.0,  WorldBuilder.WALL_HEIGHT + 1.42, -0.35),
		Vector3(-29.2, WorldBuilder.TOWER_DECK_Y + 1.42, 0.8),
		Vector3(29.2,  WorldBuilder.TOWER_DECK_Y + 1.42, 0.8),
		Vector3(-16.5, 0.88, 31.0),
		Vector3(15.5,  0.88, 31.5),
		Vector3(0.0,   0.98, 39.0),
	]
	for i in range(spots.size()):
		var sm := ShaderMaterial.new()
		sm.shader = FLAME_SHADER
		sm.set_shader_parameter("offset", float(i) * 1.93)
		sm.set_shader_parameter("intensity", 1.08 if i >= 6 else 0.96)
		flames.append(sm)
		var mi := MeshInstance3D.new()
		mi.mesh = camp_qm if i >= 6 else qm
		mi.material_override = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = spots[i]
		fx.add_child(mi)

func _rebuild_menu_ui() -> void:
	if ui_layer and is_instance_valid(ui_layer):
		ui_layer.queue_free()
	settings_panel = null
	credits_panel = null
	custom_panel = null
	_b_mode_ref = null
	_b_scale_ref = null
	_build_menu_ui()

func _build_menu_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	# Left Medieval Siege Sidebar
	var side := PanelContainer.new()
	side.anchor_top = 0.0
	side.anchor_bottom = 1.0
	side.offset_left = 44
	side.offset_right = 408
	side.offset_top = 38
	side.offset_bottom = -38
	GameSettings.style_skyrim_panel(side)
	ui_layer.add_child(side)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	side.add_child(vb)

	var title := Label.new()
	title.text = GameSettings.t("铁 壁 孤 城  3 D", "IRON BASTION  3D")
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44))
	vb.add_child(title)

	var sub := Label.new()
	sub.text = GameSettings.t("中世纪城堡攻防 · 免费试玩版", "Medieval Castle Siege · Free Playable Demo")
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.80, 0.84, 0.90))
	vb.add_child(sub)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(310, 1)
	sep.color = Color(0.84, 0.70, 0.38, 0.55)
	vb.add_child(sep)

	var b_play := GameSettings.make_skyrim_button(GameSettings.t("▶  开始城墙攻防战", "▶  Play Castle Siege"), true)
	b_play.custom_minimum_size = Vector2(316, 42)
	b_play.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/nord_siege.tscn")
	)
	vb.add_child(b_play)

	var b_mode := GameSettings.make_skyrim_button(GameSettings.t("战斗模式：", "Mode: ") + GameSettings.mode_label(), GameSettings.is_arrow_storm() or GameSettings.is_dual_front())
	b_mode.custom_minimum_size = Vector2(316, 35)
	b_mode.pressed.connect(func():
		GameSettings.cycle_siege_mode()
		GameSettings.save_cfg()
		b_mode.text = GameSettings.t("战斗模式：", "Mode: ") + GameSettings.mode_label()
		if _b_scale_ref and is_instance_valid(_b_scale_ref):
			_b_scale_ref.text = GameSettings.t("战场规模：", "Scale: ") + GameSettings.scale_label()
	)
	vb.add_child(b_mode)
	_b_mode_ref = b_mode

	var b_diff := GameSettings.make_skyrim_button(GameSettings.t("守城难度：", "Difficulty: ") + GameSettings.difficulty_label())
	b_diff.custom_minimum_size = Vector2(316, 33)
	b_diff.pressed.connect(func():
		GameSettings.difficulty = "standard" if GameSettings.is_veteran() else "veteran"
		GameSettings.save_cfg()
		b_diff.text = GameSettings.t("守城难度：", "Difficulty: ") + GameSettings.difficulty_label()
	)
	vb.add_child(b_diff)

	var b_scale := GameSettings.make_skyrim_button(GameSettings.t("战场规模：", "Scale: ") + GameSettings.scale_label())
	b_scale.custom_minimum_size = Vector2(316, 33)
	b_scale.pressed.connect(func():
		GameSettings.cycle_battle_scale()
		GameSettings.save_cfg()
		b_scale.text = GameSettings.t("战场规模：", "Scale: ") + GameSettings.scale_label()
		if _b_mode_ref and is_instance_valid(_b_mode_ref):
			_b_mode_ref.text = GameSettings.t("战斗模式：", "Mode: ") + GameSettings.mode_label()
	)
	vb.add_child(b_scale)
	_b_scale_ref = b_scale

	var b_custom := GameSettings.make_skyrim_button(GameSettings.t("⚔  特殊模式、自定义与无尽观战", "⚔  Special Modes & Custom Sandbox"))
	b_custom.custom_minimum_size = Vector2(316, 33)
	b_custom.pressed.connect(func():
		if settings_panel:
			settings_panel.visible = false
		if credits_panel:
			credits_panel.visible = false
		if custom_panel:
			custom_panel.visible = not custom_panel.visible
	)
	vb.add_child(b_custom)

	var b_gym := GameSettings.make_skyrim_button(GameSettings.t("演武场 & 实战陪练", "Training Grounds & Sparring"))
	b_gym.custom_minimum_size = Vector2(316, 33)
	b_gym.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/character_gym.tscn")
	)
	vb.add_child(b_gym)

	var b_set := GameSettings.make_skyrim_button(GameSettings.t("画质、音频与显示设置", "Settings (Video / Audio / Controls)"))
	b_set.custom_minimum_size = Vector2(316, 33)
	b_set.pressed.connect(func():
		if credits_panel:
			credits_panel.visible = false
		if custom_panel:
			custom_panel.visible = false
		if settings_panel:
			settings_panel.visible = not settings_panel.visible
	)
	vb.add_child(b_set)

	var b_lang := GameSettings.make_skyrim_button(GameSettings.t("语言 / Language：简体中文", "Language / 语言: English"))
	b_lang.custom_minimum_size = Vector2(316, 33)
	b_lang.pressed.connect(func():
		GameSettings.toggle_language()
		_rebuild_menu_ui()
	)
	vb.add_child(b_lang)

	var b_cred := GameSettings.make_skyrim_button(GameSettings.t("制作人员与开源鸣谢", "Credits & Open-Source Licenses"))
	b_cred.custom_minimum_size = Vector2(316, 33)
	b_cred.pressed.connect(func():
		if settings_panel:
			settings_panel.visible = false
		if custom_panel:
			custom_panel.visible = false
		if credits_panel:
			credits_panel.visible = not credits_panel.visible
	)
	vb.add_child(b_cred)

	if GameSettings.STEAM_STORE_URL != "":
		var b_wish := GameSettings.make_skyrim_button(GameSettings.t("★  加入 Steam 愿望单", "★  Wishlist on Steam"))
		b_wish.custom_minimum_size = Vector2(316, 33)
		b_wish.pressed.connect(func():
			if DisplayServer.get_name() != "headless":
				OS.shell_open(GameSettings.STEAM_STORE_URL)
		)
		vb.add_child(b_wish)

	var b_quit := GameSettings.make_skyrim_button(GameSettings.t("✕  退出游戏", "✕  Quit to Desktop"))
	b_quit.custom_minimum_size = Vector2(316, 33)
	b_quit.pressed.connect(func(): get_tree().quit())
	vb.add_child(b_quit)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	var foot := Label.new()
	foot.text = GameSettings.t(
		"%s · Godot 4.8 DX12 · Jolt Physics\n标准48/64/80 · 箭雨死守 · 双面夹击环形城墙",
		"%s · Godot 4.8 DX12 · Jolt Physics\nStandard 48/64/80 · Arrow Storm · Dual-Front Ring Siege"
	) % GameSettings.DEMO_VERSION
	foot.add_theme_font_size_override("font_size", 11)
	foot.add_theme_color_override("font_color", Color(0.72, 0.76, 0.80, 0.85))
	vb.add_child(foot)

	# Pop-out Settings Panel next to sidebar
	settings_panel = PanelContainer.new()
	settings_panel.offset_left = 428
	settings_panel.offset_right = 790
	settings_panel.offset_top = 54
	settings_panel.offset_bottom = 635
	settings_panel.visible = false
	GameSettings.style_skyrim_panel(settings_panel)
	ui_layer.add_child(settings_panel)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 9)
	settings_panel.add_child(svb)
	var stitle := Label.new()
	stitle.text = GameSettings.t("画 质、音 频 与 显 示 设 置", "SETTINGS · VIDEO / AUDIO / CONTROLS")
	stitle.add_theme_font_size_override("font_size", 15)
	stitle.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44))
	svb.add_child(stitle)
	GameSettings.populate_settings_box(svb, func(): GameSettings.apply_graphics(world), func(): _rebuild_menu_ui())

	# Pop-out Credits & Open-Source Licenses Panel (Steam compliance!)
	credits_panel = PanelContainer.new()
	credits_panel.offset_left = 428
	credits_panel.offset_right = 960
	credits_panel.offset_top = 74
	credits_panel.offset_bottom = 590
	credits_panel.visible = false
	GameSettings.style_skyrim_panel(credits_panel)
	ui_layer.add_child(credits_panel)

	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 10)
	credits_panel.add_child(cvb)
	var ctitle := Label.new()
	ctitle.text = GameSettings.t("制 作 人 员 与 开 源 鸣 谢", "CREDITS & OPEN-SOURCE LICENSES")
	ctitle.add_theme_font_size_override("font_size", 16)
	ctitle.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44))
	cvb.add_child(ctitle)

	var cbody := Label.new()
	cbody.text = GameSettings.build_credits_text()
	cbody.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cbody.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cbody.add_theme_font_size_override("font_size", 13)
	cbody.add_theme_color_override("font_color", Color(0.90, 0.89, 0.84))
	cvb.add_child(cbody)

	var b_cclose := GameSettings.make_skyrim_button(GameSettings.t("关闭", "Close"))
	b_cclose.pressed.connect(func(): credits_panel.visible = false)
	cvb.add_child(b_cclose)

	_build_custom_army_panel()

func _build_custom_army_panel() -> void:
	custom_panel = PanelContainer.new()
	custom_panel.name = "CustomArmyPanel"
	custom_panel.offset_left = 428
	custom_panel.offset_right = 988
	custom_panel.offset_top = 26
	custom_panel.offset_bottom = 690
	custom_panel.visible = false
	GameSettings.style_skyrim_panel(custom_panel)
	ui_layer.add_child(custom_panel)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	custom_panel.add_child(cv)

	var title := Label.new()
	title.text = GameSettings.t("特 殊 模 式  ·  自 定 义 兵 力 与 无 尽 沙 盒", "SPECIAL MODES  ·  CUSTOM ARMY & ENDLESS SANDBOX")
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44))
	cv.add_child(title)

	var hint := Label.new()
	hint.text = GameSettings.t(
		"一键切换【箭雨死守】或【双面夹击环形城墙(80稳帧/104压测)】，或自由调配单面攻城兵力与无限观战！",
		"1-click launch Arrow Storm or Dual-Front Ring-Wall Siege (80 Steady / 104 Stress), or freely tune Custom Army!"
	)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.78, 0.84, 0.90))
	cv.add_child(hint)

	# 3 First-Class New Mode 1-Click Preset Buttons
	var mgrid := HBoxContainer.new()
	mgrid.add_theme_constant_override("separation", 6)
	cv.add_child(mgrid)

	# 4 Classic Custom Army Presets (2x2 Grid)
	var pgrid := GridContainer.new()
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 8)
	pgrid.add_theme_constant_override("v_separation", 6)
	cv.add_child(pgrid)

	var sync_state := {"busy": false}
	var cb_enable := CheckButton.new()
	var lbl_da := Label.new()
	var sl_da := HSlider.new()
	var lbl_dt := Label.new()
	var cb_dinf := CheckBox.new()
	var sl_dt := HSlider.new()
	var lbl_aa := Label.new()
	var sl_aa := HSlider.new()
	var lbl_at := Label.new()
	var cb_ainf := CheckBox.new()
	var sl_at := HSlider.new()
	var lbl_perf := Label.new()

	var refresh_ui := func() -> void:
		sync_state["busy"] = true
		cb_enable.button_pressed = GameSettings.custom_army_enabled
		sl_da.value = GameSettings.custom_def_active
		sl_dt.value = maxi(GameSettings.custom_def_active, GameSettings.custom_def_total)
		cb_dinf.button_pressed = GameSettings.custom_def_endless
		sl_dt.editable = not GameSettings.custom_def_endless
		sl_aa.value = GameSettings.custom_atk_active
		sl_at.value = maxi(GameSettings.custom_atk_active, GameSettings.custom_atk_total)
		cb_ainf.button_pressed = GameSettings.custom_atk_endless
		sl_at.editable = not GameSettings.custom_atk_endless

		var d_act := GameSettings.custom_def_active
		var d_m := clampi(int(round(float(d_act) * 0.30)), 2, mini(12, d_act))
		var d_a := mini(28, maxi(0, d_act - d_m))
		lbl_da.text = GameSettings.t(
			"🔵 我方同场上场人数：%d 人（盾墙近战 %d + 城墙弓手 %d）",
			"Blue Active On-Field: %d (%d Shield-Wall + %d Archers)"
		) % [d_act, d_m, d_a]
		var d_tot := maxi(d_act, GameSettings.custom_def_total)
		var d_res := maxi(0, d_tot - d_act)
		lbl_dt.text = GameSettings.t("🔵 我方总兵力：∞ 持续无限刷新", "Blue Total Army: ∞ Endless Reinforcements") if GameSettings.custom_def_endless else GameSettings.t(
			"🔵 我方总兵力：%d 人（含 +%d 后续缓慢增援）",
			"Blue Total Army: %d (+%d steady reinforcements)"
		) % [d_tot, d_res]

		var a_act := GameSettings.custom_atk_active
		var a_tot := maxi(a_act, GameSettings.custom_atk_total)
		lbl_aa.text = GameSettings.t("🔴 敌方同场上场人数：%d 人（攻城爬梯 + 谷地弓手）", "Red Active On-Field: %d (Climbers + Valley Archers)") % a_act
		lbl_at.text = GameSettings.t("🔴 敌方总兵力：∞ 源源不断无限强攻", "Red Total Army: ∞ Endless Siege Waves") if GameSettings.custom_atk_endless else GameSettings.t(
			"🔴 敌方总兵力：%d 人（分 3 波持续刷新进攻）",
			"Red Total Army: %d (Reinforcing across 3 waves)"
		) % a_tot

		var total_live := d_act + a_act + 1
		if GameSettings.is_arrow_storm():
			lbl_perf.text = GameSettings.t("🏹 已选【箭雨死守 · 骑砍绞肉机】6铁壁盾卫 + 24速射神弓 vs 48红潮，[F]三连烈焰天幕！", "Selected [Arrow Storm]: 6 Iron-Wall Guards + 24 Rapid Archers vs 48 Red Horde — [F] 3-Wave Volley!")
			lbl_perf.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
		elif GameSettings.is_dual_front():
			if GameSettings.dual_front_tier == 104:
				lbl_perf.text = GameSettings.t("🔥 已选【双面夹击 · 环形104压测】前64(20v44)+后40(14v26) · 东西石廊畅通 + 背侧省电模拟！", "Selected [Dual-Front 104 Stress]: 64 Front + 40 Rear · Ring Walkways + Off-Front Power-Saving!")
				lbl_perf.add_theme_color_override("font_color", Color(1.0, 0.64, 0.34))
			else:
				lbl_perf.text = GameSettings.t("🏰 已选【双面夹击 · 环形80稳帧】前52(16v36)+后28(10v18) · 东西石廊畅通 + 背侧省电模拟！", "Selected [Dual-Front 80 Steady]: 52 Front + 28 Rear · Ring Walkways + Off-Front Power-Saving!")
				lbl_perf.add_theme_color_override("font_color", Color(0.48, 0.94, 0.68))
		elif not GameSettings.custom_army_enabled:
			lbl_perf.text = GameSettings.t("当前使用标准档位：%s（调整任意滑块或预设即启用自定义）", "Using Standard Tier: %s (move any slider/preset to customize)") % GameSettings.scale_label()
			lbl_perf.add_theme_color_override("font_color", Color(0.76, 0.84, 0.92))
		elif total_live <= 66:
			lbl_perf.text = GameSettings.t("✔ 合计同场 %d 人（含主角）· 极度流畅（约 70–100+ FPS）", "Total Active: %d (incl. You) · Very Smooth (~70-100+ FPS)") % total_live
			lbl_perf.add_theme_color_override("font_color", Color(0.45, 0.94, 0.58))
		elif total_live <= 84:
			lbl_perf.text = GameSettings.t("★ 合计同场 %d 人（含主角）· 史诗流畅（约 60–75 FPS）", "Total Active: %d (incl. You) · Epic Smooth (~60-75 FPS)") % total_live
			lbl_perf.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44))
		else:
			lbl_perf.text = GameSettings.t("⚠ 合计同场 %d 人（含主角）· 超大军团规模（帧率可能降至 40–55 FPS）", "Total Active: %d (incl. You) · Massive Scale (FPS may dip to 40-55)") % total_live
			lbl_perf.add_theme_color_override("font_color", Color(1.0, 0.62, 0.30))

		if _b_mode_ref and is_instance_valid(_b_mode_ref):
			_b_mode_ref.text = GameSettings.t("战斗模式：", "Mode: ") + GameSettings.mode_label()
		if _b_scale_ref and is_instance_valid(_b_scale_ref):
			_b_scale_ref.text = GameSettings.t("战场规模：", "Scale: ") + GameSettings.scale_label()
		sync_state["busy"] = false

	var special_presets := [
		["arrow_storm",    GameSettings.t("🏹 箭雨死守 (30v48)", "🏹 Arrow Storm (30v48)"), true],
		["dual_front_80",  GameSettings.t("🏰 双面环形 80稳帧", "🏰 Dual-Front 80"), true],
		["dual_front_104", GameSettings.t("🔥 双面环形 104压测", "🔥 Dual-Front 104"), false],
	]
	for sp in special_presets:
		var spid: String = sp[0]
		var b_sp := GameSettings.make_skyrim_button(String(sp[1]), bool(sp[2]))
		b_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_sp.custom_minimum_size = Vector2(162, 34)
		b_sp.add_theme_font_size_override("font_size", 13)
		b_sp.pressed.connect(func():
			GameSettings.apply_custom_preset(spid)
			refresh_ui.call()
		)
		mgrid.add_child(b_sp)

	var presets := [
		["standard", GameSettings.t("🛡 标准守城 (20v43)", "🛡 Standard (20v43)"), false],
		["challenge", GameSettings.t("⚔ 硬核以少胜多 (10v48)", "⚔ Outnumbered (10v48)"), false],
		["afk_endless", GameSettings.t("🍿 挂机观战·无限 (28v50 ∞)", "🍿 AFK Endless (28v50 ∞)"), false],
		["horde", GameSettings.t("🔥 孤城无尽尸潮 (16v54 ∞)", "🔥 Endless Horde (16v54 ∞)"), false],
	]
	for pr in presets:
		var pid: String = pr[0]
		var b_pr := GameSettings.make_skyrim_button(String(pr[1]), bool(pr[2]))
		b_pr.custom_minimum_size = Vector2(252, 32)
		b_pr.add_theme_font_size_override("font_size", 13)
		b_pr.pressed.connect(func():
			GameSettings.apply_custom_preset(pid)
			refresh_ui.call()
		)
		pgrid.add_child(b_pr)

	cb_enable.text = GameSettings.t("启用自定义兵力配置", "Enable Custom Army Sandbox")
	cb_enable.add_theme_font_size_override("font_size", 13)
	cb_enable.add_theme_color_override("font_color", Color(0.98, 0.90, 0.66))
	cb_enable.toggled.connect(func(on: bool):
		if sync_state["busy"]:
			return
		if on:
			GameSettings.siege_mode = "standard"
		GameSettings.custom_army_enabled = on
		GameSettings.save_cfg()
		refresh_ui.call()
	)
	cv.add_child(cb_enable)

	var sep1 := ColorRect.new()
	sep1.custom_minimum_size = Vector2(480, 1)
	sep1.color = Color(0.84, 0.70, 0.38, 0.42)
	cv.add_child(sep1)

	# Blue Defenders Controls
	lbl_da.add_theme_font_size_override("font_size", 13)
	lbl_da.add_theme_color_override("font_color", Color(0.62, 0.84, 1.0))
	cv.add_child(lbl_da)
	sl_da.min_value = 4
	sl_da.max_value = 40
	sl_da.step = 2
	sl_da.custom_minimum_size = Vector2(480, 20)
	sl_da.value_changed.connect(func(v: float):
		if sync_state["busy"]:
			return
		GameSettings.siege_mode = "standard"
		GameSettings.custom_army_enabled = true
		GameSettings.custom_def_active = int(v)
		if GameSettings.custom_def_total < GameSettings.custom_def_active:
			GameSettings.custom_def_total = GameSettings.custom_def_active
		GameSettings.save_cfg()
		refresh_ui.call()
	)
	cv.add_child(sl_da)

	var hb_dt := HBoxContainer.new()
	hb_dt.add_theme_constant_override("separation", 10)
	cv.add_child(hb_dt)
	lbl_dt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_dt.add_theme_font_size_override("font_size", 13)
	lbl_dt.add_theme_color_override("font_color", Color(0.76, 0.90, 1.0))
	hb_dt.add_child(lbl_dt)
	cb_dinf.text = GameSettings.t("无限刷新 (∞)", "Endless (∞)")
	cb_dinf.add_theme_font_size_override("font_size", 13)
	cb_dinf.toggled.connect(func(on: bool):
		if sync_state["busy"]:
			return
		GameSettings.siege_mode = "standard"
		GameSettings.custom_army_enabled = true
		GameSettings.custom_def_endless = on
		GameSettings.save_cfg()
		refresh_ui.call()
	)
	hb_dt.add_child(cb_dinf)
	sl_dt.min_value = 10
	sl_dt.max_value = 300
	sl_dt.step = 5
	sl_dt.custom_minimum_size = Vector2(480, 20)
	sl_dt.value_changed.connect(func(v: float):
		if sync_state["busy"]:
			return
		GameSettings.siege_mode = "standard"
		GameSettings.custom_army_enabled = true
		GameSettings.custom_def_total = maxi(GameSettings.custom_def_active, int(v))
		GameSettings.save_cfg()
		refresh_ui.call()
	)
	cv.add_child(sl_dt)

	var sep2 := ColorRect.new()
	sep2.custom_minimum_size = Vector2(480, 1)
	sep2.color = Color(0.84, 0.70, 0.38, 0.30)
	cv.add_child(sep2)

	# Red Attackers Controls
	lbl_aa.add_theme_font_size_override("font_size", 13)
	lbl_aa.add_theme_color_override("font_color", Color(1.0, 0.62, 0.56))
	cv.add_child(lbl_aa)
	sl_aa.min_value = 8
	sl_aa.max_value = 64
	sl_aa.step = 2
	sl_aa.custom_minimum_size = Vector2(480, 20)
	sl_aa.value_changed.connect(func(v: float):
		if sync_state["busy"]:
			return
		GameSettings.siege_mode = "standard"
		GameSettings.custom_army_enabled = true
		GameSettings.custom_atk_active = int(v)
		if GameSettings.custom_atk_total < GameSettings.custom_atk_active:
			GameSettings.custom_atk_total = GameSettings.custom_atk_active
		GameSettings.save_cfg()
		refresh_ui.call()
	)
	cv.add_child(sl_aa)

	var hb_at := HBoxContainer.new()
	hb_at.add_theme_constant_override("separation", 10)
	cv.add_child(hb_at)
	lbl_at.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_at.add_theme_font_size_override("font_size", 13)
	lbl_at.add_theme_color_override("font_color", Color(1.0, 0.74, 0.68))
	hb_at.add_child(lbl_at)
	cb_ainf.text = GameSettings.t("无限刷新 (∞)", "Endless (∞)")
	cb_ainf.add_theme_font_size_override("font_size", 13)
	cb_ainf.toggled.connect(func(on: bool):
		if sync_state["busy"]:
			return
		GameSettings.siege_mode = "standard"
		GameSettings.custom_army_enabled = true
		GameSettings.custom_atk_endless = on
		GameSettings.save_cfg()
		refresh_ui.call()
	)
	hb_at.add_child(cb_ainf)
	sl_at.min_value = 40
	sl_at.max_value = 900
	sl_at.step = 10
	sl_at.custom_minimum_size = Vector2(480, 20)
	sl_at.value_changed.connect(func(v: float):
		if sync_state["busy"]:
			return
		GameSettings.siege_mode = "standard"
		GameSettings.custom_army_enabled = true
		GameSettings.custom_atk_total = maxi(GameSettings.custom_atk_active, int(v))
		GameSettings.save_cfg()
		refresh_ui.call()
	)
	cv.add_child(sl_at)

	lbl_perf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_perf.add_theme_font_size_override("font_size", 12)
	cv.add_child(lbl_perf)

	var spacer_c := Control.new()
	spacer_c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(spacer_c)

	var hb_act := HBoxContainer.new()
	hb_act.add_theme_constant_override("separation", 10)
	cv.add_child(hb_act)

	var b_go := GameSettings.make_skyrim_button(GameSettings.t("▶  立即以此兵力开战！", "▶  Launch Siege with This Army!"), true)
	b_go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_go.custom_minimum_size = Vector2(280, 40)
	b_go.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/nord_siege.tscn")
	)
	hb_act.add_child(b_go)

	var b_xclose := GameSettings.make_skyrim_button(GameSettings.t("关闭", "Close"))
	b_xclose.custom_minimum_size = Vector2(110, 40)
	b_xclose.pressed.connect(func(): custom_panel.visible = false)
	hb_act.add_child(b_xclose)

	refresh_ui.call()

func _process(raw_dt: float) -> void:
	var dt := minf(raw_dt, 0.05)
	t += dt
	world.update_fx(t)
	world.update_host(t, 120)
	for sm in flames:
		sm.set_shader_parameter("time_s", t)
	if hero:
		hero.step(dt, "idle", 0.25 + sin(t * 0.4) * 0.08, 0.0)
	# Sweeping cinematic camera framing our Silver-Haired Captain Hero + burning ramparts + siege valley!
	var sway := sin(t * 0.22) * 1.4
	cam.look_at_from_position(
		Vector3(5.6 + sway, WorldBuilder.WALL_HEIGHT + 2.35, 3.8 + cos(t * 0.18) * 0.6),
		Vector3(0.4, WorldBuilder.WALL_HEIGHT + 1.15, -0.5),
		Vector3.UP
	)

func _exit_tree() -> void:
	flames.clear()
	BenchmarkSoldier.detach_materials(self)
	BenchmarkSoldier.clear_shared_caches()
