extends CanvasLayer
class_name HUDController

signal council_requested()
signal focus_requested()
signal relief_requested()
signal new_battle(mode: String, strength: int, army: int, level: int)
signal resume_requested(level: int)
const Rules := preload("res://scripts/siege_rules.gd")
const STRENGTH := [100, 200, 300, 500]
const ARMY := [1000, 3000, 5000, 10000]
var council: ColorRect
var heading: Label
var summary: Label
var continue_btn: Button
var difficulty_btn: OptionButton
var force_btn: OptionButton
var army_btn: OptionButton
var type_btn: OptionButton
var guard_plan_btn: OptionButton
var assault_plan_btn: OptionButton
var focus_btn: Button
var relief_btn: Button
var situation: Label
var settings_btn: Button
var controls_hint: Label
signal mode_selected(mode: String)
signal cam_selected(cam_id: String)
signal toggle_lock_requested()
signal speed_toggled()
signal mute_toggled()
signal graphics_toggled()
signal fire_arrows_toggled()
signal volley_requested()
signal oil_requested()
signal recruit_requested(kind: String, cost: int)
signal upgrade_arrows_requested()

var root_ctrl: Control
var hud_shell: Control
var stats_label: RichTextLabel
var log_panel: PanelContainer
var log_box: VBoxContainer
var cam_btns: Dictionary = {}
var mode_btns: Dictionary = {}
var recruit_btns: Array[Dictionary] = []
var btn_lock: Button
var btn_speed: Button
var btn_mute: Button
var btn_gfx: Button
var btn_fire: Button
var btn_volley: Button
var btn_oil: Button
var btn_upgrade: Button
var btn_cinema_exit: Button

var boss_panel: PanelContainer
var boss_name_label: Label
var boss_bar_fill: ColorRect
var boss_hp_label: Label

var player_hp_panel: PanelContainer
var player_hp_fill: ColorRect
var player_hp_label: Label
var dmg_vignette: ColorRect
var dmg_vignette_alpha: float = 0.0

var banner_label: Label
var banner_tween: Tween

var reticle_ctrl: Control
var prong_top: ColorRect
var prong_bot: ColorRect
var prong_left: ColorRect
var prong_right: ColorRect
var center_dot: ColorRect
var hit_label: Label
var dmg_popup_label: Label
var hit_timer: float = 0.0
var popup_timer: float = 0.0

var load_overlay: ColorRect
var load_title: Label
var load_status: Label
var load_bar_fill: ColorRect

func _ready() -> void:
	layer = 10
	root_ctrl = Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_ctrl)

	hud_shell = Control.new()
	hud_shell.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(hud_shell)

	_build_top_bars()
	_build_boss_and_banner()
	_build_bottom_bar()
	_build_player_hp_and_vignette()
	_build_combat_log()
	_build_reticle()
	_build_council()
	_build_loading_overlay()

func _panel_style(bg := Color(0.06, 0.065, 0.08, 0.80), border := Color(0.76, 0.61, 0.30, 0.45), radius := 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _make_btn(text: String, active := false, font_sz := 13) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_sz)
	_style_btn(b, active)
	return b

func _style_btn(b: Button, active: bool) -> void:
	var n := _panel_style(
		Color(0.46, 0.305, 0.098, 0.96) if active else Color(0.09, 0.10, 0.12, 0.84),
		Color(0.98, 0.82, 0.42, 0.95) if active else Color(0.72, 0.58, 0.30, 0.38),
		5
	)
	var h := _panel_style(
		Color(0.70, 0.48, 0.16, 0.95) if active else Color(0.16, 0.17, 0.21, 0.92),
		Color(1.0, 0.88, 0.50, 0.98),
		5
	)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_color_override("font_color", Color(1.0, 0.97, 0.86) if active else Color(0.92, 0.90, 0.84))

func _build_top_bars() -> void:
	# Compact top-left status bar (strictly stays < 765px wide so it NEVER collides with top-right cameras at 1280px!)
	var tl_panel := PanelContainer.new()
	tl_panel.position = Vector2(12, 10)
	tl_panel.add_theme_stylebox_override("panel", _panel_style())
	hud_shell.add_child(tl_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	tl_panel.add_child(hbox)

	var title := Label.new()
	title.text = "⚔ 铁壁孤城"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.96, 0.82, 0.42))
	hbox.add_child(title)

	for pair in [["endless", "无尽"], ["campaign", "战役"]]:
		var mb := _make_btn(pair[1], pair[0] == "endless", 13)
		mb.pressed.connect(func(): emit_signal("mode_selected", pair[0]))
		hbox.add_child(mb)
		mode_btns[pair[0]] = mb

	stats_label = RichTextLabel.new()
	stats_label.bbcode_enabled = true
	stats_label.fit_content = true
	stats_label.scroll_active = false
	stats_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	stats_label.custom_minimum_size = Vector2(450, 22)
	stats_label.add_theme_font_size_override("normal_font_size", 13)
	hbox.add_child(stats_label)

	# Second utility row beneath top-left
	var util_row := HBoxContainer.new()
	util_row.position = Vector2(12, 50)
	util_row.add_theme_constant_override("separation", 6)
	hud_shell.add_child(util_row)

	settings_btn = _make_btn("战局  Tab")
	settings_btn.pressed.connect(func(): council_requested.emit())
	util_row.add_child(settings_btn)
	btn_lock = _make_btn("锁定鼠标")
	btn_lock.pressed.connect(func(): emit_signal("toggle_lock_requested"))
	util_row.add_child(btn_lock)

	btn_speed = _make_btn("1x 倍速")
	btn_speed.pressed.connect(func(): emit_signal("speed_toggled"))
	util_row.add_child(btn_speed)

	btn_mute = _make_btn("🔊 音效")
	btn_mute.pressed.connect(func(): emit_signal("mute_toggled"))
	util_row.add_child(btn_mute)

	btn_gfx = _make_btn("⚡ 流畅模式")
	btn_gfx.pressed.connect(func(): emit_signal("graphics_toggled"))
	util_row.add_child(btn_gfx)

	btn_fire = _make_btn("🔥 火箭:关 (F)")
	btn_fire.pressed.connect(func(): emit_signal("fire_arrows_toggled"))
	util_row.add_child(btn_fire)

	var b_cin := _make_btn("👁 纯净看戏 (H)")
	b_cin.pressed.connect(func(): set_cinema_mode(true))
	util_row.add_child(b_cin)

	var orders := HBoxContainer.new()
	orders.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	orders.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	orders.offset_right = -12
	orders.offset_top = 50
	orders.add_theme_constant_override("separation",6)
	hud_shell.add_child(orders)
	focus_btn = _make_btn("全线  G")
	focus_btn.pressed.connect(func(): focus_requested.emit())
	orders.add_child(focus_btn)
	relief_btn = _make_btn("支援  R")
	relief_btn.pressed.connect(func(): relief_requested.emit())
	orders.add_child(relief_btn)
	var small := PanelContainer.new()
	small.add_theme_stylebox_override("panel",_panel_style())
	orders.add_child(small)
	situation = Label.new()
	situation.add_theme_font_size_override("font_size",13)
	small.add_child(situation)

	# Top-right 4 Camera Selector Bar (464px wide -> starts at x=804 on 1280px screen, zero collision!)
	var tr_panel := PanelContainer.new()
	tr_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_panel.offset_left = -505
	tr_panel.offset_right = -12
	tr_panel.offset_top = 10
	tr_panel.offset_bottom = 46
	tr_panel.add_theme_stylebox_override("panel", _panel_style())
	hud_shell.add_child(tr_panel)

	var chbox := HBoxContainer.new()
	chbox.add_theme_constant_override("separation", 5)
	tr_panel.add_child(chbox)
	for cp in [["fp","1 亲征"],["breach","2 梯口"],["tower","3 箭楼"],["field","4 城下"],["free","5 自由"],["director","6 观战"]]:
		var cb := _make_btn(cp[1], cp[0] == "fp", 13)
		cb.custom_minimum_size.x = 74
		cb.pressed.connect(func(): emit_signal("cam_selected", cp[0]))
		chbox.add_child(cb)
		cam_btns[cp[0]] = cb

	# Exit Cinema Mode floating button (hidden by default)
	btn_cinema_exit = _make_btn("退出纯净看戏 (H)", true)
	btn_cinema_exit.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn_cinema_exit.offset_left = -168
	btn_cinema_exit.offset_right = -12
	btn_cinema_exit.offset_top = 12
	btn_cinema_exit.offset_bottom = 46
	btn_cinema_exit.visible = false
	btn_cinema_exit.pressed.connect(func(): set_cinema_mode(false))
	root_ctrl.add_child(btn_cinema_exit)

func _build_boss_and_banner() -> void:
	# Warlord Boss HP Bar at upper-center
	boss_panel = PanelContainer.new()
	boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_panel.offset_left = -215
	boss_panel.offset_right = 215
	boss_panel.offset_top = 92
	boss_panel.offset_bottom = 136
	boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.11, 0.04, 0.04, 0.84), Color(0.95, 0.36, 0.24, 0.78), 6))
	boss_panel.visible = false
	hud_shell.add_child(boss_panel)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 3)
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_panel.add_child(bv)

	var top_r := HBoxContainer.new()
	top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bv.add_child(top_r)

	boss_name_label = Label.new()
	boss_name_label.text = "👑 敌军攻城督军"
	boss_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_name_label.add_theme_font_size_override("font_size", 13)
	boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	top_r.add_child(boss_name_label)

	boss_hp_label = Label.new()
	boss_hp_label.text = "540 / 540"
	boss_hp_label.add_theme_font_size_override("font_size", 12)
	boss_hp_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.68))
	top_r.add_child(boss_hp_label)

	var bg_bar := ColorRect.new()
	bg_bar.custom_minimum_size = Vector2(410, 10)
	bg_bar.color = Color(0.18, 0.07, 0.07, 0.95)
	bg_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bv.add_child(bg_bar)

	boss_bar_fill = ColorRect.new()
	boss_bar_fill.position = Vector2(1, 1)
	boss_bar_fill.size = Vector2(408, 8)
	boss_bar_fill.color = Color(0.88, 0.18, 0.14, 1.0)
	boss_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_bar.add_child(boss_bar_fill)

	# Epic Center-Top Event / Killstreak Banner
	banner_label = Label.new()
	banner_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_label.offset_left = -320
	banner_label.offset_right = 320
	banner_label.offset_top = 144
	banner_label.offset_bottom = 184
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_label.add_theme_font_size_override("font_size", 22)
	banner_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.36))
	banner_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	banner_label.add_theme_constant_override("shadow_offset_x", 2)
	banner_label.add_theme_constant_override("shadow_offset_y", 2)
	banner_label.visible = false
	hud_shell.add_child(banner_label)

func _build_bottom_bar() -> void:
	var bot := PanelContainer.new()
	bot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bot.offset_left = 12
	bot.offset_bottom = -36
	bot.offset_top = -76
	bot.offset_right = 835
	bot.add_theme_stylebox_override("panel", _panel_style())
	hud_shell.add_child(bot)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 5)
	bot.add_child(hb)

	btn_volley = _make_btn("🏹 火箭齐射 (Q)")
	btn_volley.pressed.connect(func(): emit_signal("volley_requested"))
	hb.add_child(btn_volley)

	btn_oil = _make_btn("🔥 倾倒滚油 (E)")
	btn_oil.pressed.connect(func(): emit_signal("oil_requested"))
	hb.add_child(btn_oil)

	for r in [
		["archer",   "+长弓(70)", 70],
		["crossbow", "+重弩(95)", 95],
		["shield",   "+重盾(75)", 75],
		["halberd",  "+长戟(85)", 85],
	]:
		var rb := _make_btn(r[1])
		rb.pressed.connect(func(): emit_signal("recruit_requested", r[0], r[2]))
		hb.add_child(rb)
		recruit_btns.append({"btn": rb, "cost": int(r[2])})

	btn_upgrade = _make_btn("⬆ 箭矢强化 Lv1 (180金)")
	btn_upgrade.pressed.connect(func(): emit_signal("upgrade_arrows_requested"))
	hb.add_child(btn_upgrade)

	var hint := Label.new()
	controls_hint = hint
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 14
	hint.offset_bottom = -8
	hint.offset_top = -30
	hint.offset_right = 1120
	hint.text = "左键蓄力松手放箭    右键环顾或收弓    Shift / 滚轮变焦    WASD 移动    5 自由    6 观战    空格暂停    F11 全屏"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.88, 0.85, 0.78, 0.90))
	hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.90))
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 1)
	hud_shell.add_child(hint)

func _build_player_hp_and_vignette() -> void:
	# Subtle full-screen crimson hit vignette (flashes when player is hit by enemy arrow/blade!)
	dmg_vignette = ColorRect.new()
	dmg_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	dmg_vignette.color = Color(0.75, 0.05, 0.04, 0.0)
	dmg_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(dmg_vignette)

	# Sleek compact Player HP Bar tucked cleanly above the bottom-left command bar
	player_hp_panel = PanelContainer.new()
	player_hp_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	player_hp_panel.offset_left = 12
	player_hp_panel.offset_right = 264
	player_hp_panel.offset_bottom = -82
	player_hp_panel.offset_top = -114
	player_hp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player_hp_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.05, 0.06, 0.78), Color(0.86, 0.34, 0.28, 0.55), 5))
	hud_shell.add_child(player_hp_panel)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player_hp_panel.add_child(hb)

	player_hp_label = Label.new()
	player_hp_label.text = "❤ 领主 100/100"
	player_hp_label.add_theme_font_size_override("font_size", 12)
	player_hp_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.84))
	hb.add_child(player_hp_label)

	var bg := ColorRect.new()
	bg.custom_minimum_size = Vector2(130, 10)
	bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bg.color = Color(0.18, 0.07, 0.07, 0.95)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(bg)

	player_hp_fill = ColorRect.new()
	player_hp_fill.position = Vector2(1, 1)
	player_hp_fill.size = Vector2(128, 8)
	player_hp_fill.color = Color(0.85, 0.22, 0.18, 1.0)
	player_hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(player_hp_fill)

func update_player_hp(hp: float, max_hp: float, wounded_rem: float) -> void:
	if not player_hp_panel:
		return
	var frac := clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	player_hp_fill.size.x = maxf(0.0, 128.0 * frac)
	if wounded_rem > 0.0:
		player_hp_label.text = "🩹 疗伤中 %.1fs" % wounded_rem
		player_hp_fill.color = Color(0.95, 0.56, 0.18, 1.0)
	else:
		player_hp_label.text = "❤ 领主 %d/%d" % [maxi(0, int(ceilf(hp))), int(max_hp)]
		player_hp_fill.color = Color(0.32, 0.82, 0.42, 1.0) if frac > 0.55 else (Color(0.95, 0.68, 0.18, 1.0) if frac > 0.28 else Color(0.92, 0.18, 0.14, 1.0))

func flash_player_damage(intensity := 0.34) -> void:
	dmg_vignette_alpha = maxf(dmg_vignette_alpha, clampf(intensity, 0.12, 0.52))

func _build_combat_log() -> void:
	# Sleek bottom-right combat feed that auto-sizes cleanly to active lines (no empty dark box!)
	log_panel = PanelContainer.new()
	log_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	log_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	log_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	log_panel.offset_left = -410
	log_panel.offset_right = -12
	log_panel.offset_bottom = -38
	log_panel.offset_top = -38
	log_panel.custom_minimum_size = Vector2(398, 0)
	log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.045, 0.06, 0.46), Color(0.72, 0.58, 0.30, 0.24), 6))
	log_panel.visible = false
	hud_shell.add_child(log_panel)

	log_box = VBoxContainer.new()
	log_box.alignment = BoxContainer.ALIGNMENT_END
	log_box.add_theme_constant_override("separation", 2)
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_panel.add_child(log_box)

func _build_reticle() -> void:
	reticle_ctrl = Control.new()
	reticle_ctrl.set_anchors_preset(Control.PRESET_CENTER)
	reticle_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_shell.add_child(reticle_ctrl)

	prong_top = _make_prong(Vector2(2, 12))
	prong_bot = _make_prong(Vector2(2, 12))
	prong_left = _make_prong(Vector2(12, 2))
	prong_right = _make_prong(Vector2(12, 2))
	center_dot = _make_prong(Vector2(3, 3))
	center_dot.position = Vector2(-1.5, -1.5)

	hit_label = Label.new()
	hit_label.text = "✕"
	hit_label.position = Vector2(-15, -20)
	hit_label.add_theme_font_size_override("font_size", 28)
	hit_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	hit_label.add_theme_constant_override("shadow_offset_x", 1)
	hit_label.add_theme_constant_override("shadow_offset_y", 1)
	hit_label.visible = false
	reticle_ctrl.add_child(hit_label)

	dmg_popup_label = Label.new()
	dmg_popup_label.position = Vector2(-130, 26)
	dmg_popup_label.custom_minimum_size = Vector2(260, 28)
	dmg_popup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dmg_popup_label.add_theme_font_size_override("font_size", 17)
	dmg_popup_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	dmg_popup_label.add_theme_constant_override("shadow_offset_x", 1)
	dmg_popup_label.add_theme_constant_override("shadow_offset_y", 1)
	dmg_popup_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dmg_popup_label.visible = false
	reticle_ctrl.add_child(dmg_popup_label)

func _make_prong(sz: Vector2) -> ColorRect:
	var c := ColorRect.new()
	c.size = sz
	c.color = Color(0.96, 0.94, 0.88, 0.88)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle_ctrl.add_child(c)
	return c

func set_cinema_mode(on: bool) -> void:
	hud_shell.visible = not on
	btn_cinema_exit.visible = on
	if on:
		var fade := btn_cinema_exit.create_tween()
		fade.tween_interval(2.7)
		fade.tween_callback(func(): btn_cinema_exit.visible = false)

func set_active_mode(mode: String) -> void:
	for k in mode_btns.keys():
		_style_btn(mode_btns[k], k == mode)

func set_active_cam(cam_id: String) -> void:
	for k in cam_btns.keys():
		_style_btn(cam_btns[k], k == cam_id)
	reticle_ctrl.visible = (cam_id == "fp")
	player_hp_panel.visible = cam_id == "fp"
	if cam_id == "fp":
		controls_hint.text = "左键蓄力松手放箭    右键环顾或收弓    Shift / 滚轮变焦    WASD 移动    5 自由    6 观战    空格暂停    F11 全屏"
	elif cam_id == "free":
		controls_hint.text = "右键拖动环顾    WASD 飞行    V 升高    B 降低    Shift 加速    H 纯净    T 变速    空格暂停    1 亲征"
	else:
		controls_hint.text = "1 亲征    5 自由飞行    6 自动观战    G 调度防线    R 支援    H 纯净    T 变速    空格暂停    F11 全屏"

func set_fire_arrow_state(on: bool) -> void:
	btn_fire.text = "🔥 火箭:开 (F)" if on else "🔥 火箭:关 (F)"
	_style_btn(btn_fire, on)

func set_mouse_lock_state(locked: bool) -> void:
	btn_lock.text = "解锁 Esc" if locked else "锁定鼠标"
	_style_btn(btn_lock, locked)

func update_boss_bar(active: bool, bname := "", hp := 0.0, max_hp := 1.0, shield_hp := 0.0) -> void:
	if not boss_panel:
		return
	boss_panel.visible = active
	if not active:
		return
	var sh_txt := "  🛡%d" % int(ceilf(shield_hp)) if shield_hp > 0.0 else "  [破盾]"
	boss_name_label.text = "👑 %s%s" % [bname, sh_txt]
	boss_hp_label.text = "%d / %d" % [maxi(0, int(ceilf(hp))), int(ceilf(max_hp))]
	var frac := clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	boss_bar_fill.size.x = maxf(2.0, 408.0 * frac)

func show_banner(text: String, col := Color(1.0, 0.86, 0.36), hold := 2.4) -> void:
	if not banner_label:
		return
	if banner_tween and banner_tween.is_valid():
		banner_tween.kill()
	banner_label.text = text
	banner_label.add_theme_color_override("font_color", col)
	banner_label.modulate.a = 1.0
	banner_label.visible = true
	banner_tween = banner_label.create_tween()
	banner_tween.tween_interval(hold)
	banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.65)
	banner_tween.tween_callback(func(): banner_label.visible = false)

func update_stats(def_total: int, def_wall: int, max_wall: int, wave: int, active_atk: int, kills: int, p_kills: int, p_heads: int, gold: int, volley_cd: float, oil_cd: float, fps: int, arrow_lv: int, arrow_cost: int) -> void:
	var fps_col := "#8ef28e" if fps >= 50 else ("#ffd25a" if fps >= 30 else "#ff7066")
	stats_label.text = (
		"[color=#7ec8ff]守%d(在阵%d/%d)[/color]  [color=#ff8a7a]第%d波·敌%d[/color]  " +
		"[color=#9ef09e]歼%d[/color][color=#f2d06b](亲%d/爆%d)[/color]  " +
		"[color=#ffd566]💰%d[/color]  [color=%s]%s[/color]"
	) % [def_total, def_wall, max_wall, wave, active_atk, kills, p_kills, p_heads, gold, fps_col, ("%d FPS" % fps) if fps > 0 else ""]

	btn_volley.text = "🏹 齐射 (%ds)" % int(ceilf(volley_cd)) if volley_cd > 0.1 else "🏹 火箭齐射 (Q)"
	_style_btn(btn_volley, volley_cd <= 0.1)
	btn_oil.text = "🔥 滚油 (%ds)" % int(ceilf(oil_cd)) if oil_cd > 0.1 else "🔥 倾倒滚油 (E)"
	_style_btn(btn_oil, oil_cd <= 0.1)

	for rb in recruit_btns:
		var b: Button = rb["btn"]
		b.modulate.a = 1.0 if (gold >= int(rb["cost"]) and def_wall < max_wall) else 0.58

	if arrow_lv >= 5:
		btn_upgrade.text = "⬆ 精钢箭头 MAX"
		_style_btn(btn_upgrade, true)
		btn_upgrade.modulate.a = 0.88
	else:
		btn_upgrade.text = "⬆ 精钢箭头 Lv%d (%d金)" % [arrow_lv + 1, arrow_cost]
		_style_btn(btn_upgrade, gold >= arrow_cost)
		btn_upgrade.modulate.a = 1.0 if gold >= arrow_cost else 0.62

func update_reticle(spread_rad: float, drawing: bool, charge: float, fatigue: float, dt: float) -> void:
	var gap := clampf(6.0 + spread_rad * 720.0, 5.0, 48.0)
	prong_top.position = Vector2(-1.0, -gap - 12.0)
	prong_bot.position = Vector2(-1.0, gap)
	prong_left.position = Vector2(-gap - 12.0, -1.0)
	prong_right.position = Vector2(gap, -1.0)

	var col := Color(0.95, 0.93, 0.86, 0.85)
	if drawing:
		if fatigue > 0.15:
			col = Color(1.0, 0.42, 0.25, 0.95)
		elif charge > 0.88:
			col = Color(1.0, 0.86, 0.36, 0.98)
	for p in [prong_top, prong_bot, prong_left, prong_right, center_dot]:
		p.color = col

	if hit_timer > 0.0:
		hit_timer -= dt
		if hit_timer <= 0.0:
			hit_label.visible = false

	if popup_timer > 0.0:
		popup_timer -= dt
		dmg_popup_label.position.y = lerpf(18.0, 30.0, clampf(popup_timer / 0.85, 0.0, 1.0))
		dmg_popup_label.modulate.a = clampf(popup_timer / 0.35, 0.0, 1.0)
		if popup_timer <= 0.0:
			dmg_popup_label.visible = false

	if dmg_vignette and dmg_vignette_alpha > 0.005:
		dmg_vignette_alpha = maxf(0.0, dmg_vignette_alpha - dt * 1.15)
		dmg_vignette.color.a = dmg_vignette_alpha
	elif dmg_vignette and dmg_vignette.color.a > 0.0:
		dmg_vignette.color.a = 0.0

func flash_hitmarker(is_head: bool, dmg := 0, dist_m := 0.0, blocked := false) -> void:
	hit_label.visible = true
	if blocked:
		hit_label.add_theme_color_override("font_color", Color(0.65, 0.85, 1.0))
		hit_timer = 0.18
		dmg_popup_label.text = "🛡 盾牌格挡"
		dmg_popup_label.add_theme_color_override("font_color", Color(0.65, 0.88, 1.0))
	elif is_head:
		hit_label.add_theme_color_override("font_color", Color(1.0, 0.20, 0.16))
		hit_timer = 0.36
		dmg_popup_label.text = "💀 爆头! -%d  (%.0fm)" % [dmg, dist_m]
		dmg_popup_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.26))
	else:
		hit_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68))
		hit_timer = 0.18
		dmg_popup_label.text = "命中 -%d" % dmg
		dmg_popup_label.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	dmg_popup_label.modulate.a = 1.0
	dmg_popup_label.visible = true
	popup_timer = 0.95 if is_head else 0.58

func push_log(text: String, kind := "green") -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var c := Color(0.58, 0.95, 0.58)
	match kind:
		"gold":  c = Color(1.0, 0.86, 0.36)
		"cyan":  c = Color(0.54, 0.90, 1.0)
		"red":   c = Color(1.0, 0.48, 0.44)
		"event": c = Color(1.0, 0.74, 0.34)
		"ivory": c = Color(0.95, 0.93, 0.86)
	lbl.add_theme_color_override("font_color", c)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	log_box.add_child(lbl)
	if log_panel:
		log_panel.visible = true
	while log_box.get_child_count() > 7:
		var oldest := log_box.get_child(0)
		log_box.remove_child(oldest)
		oldest.queue_free()
	var tw := lbl.create_tween()
	tw.tween_interval(6.5)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func():
		if is_instance_valid(lbl):
			lbl.queue_free()
		if is_instance_valid(log_panel) and is_instance_valid(log_box) and log_box.get_child_count() <= 1:
			log_panel.visible = false
	)

func _text(box: Control, line: String, pts: int, tint := Color("e5dcc7")) -> Label:
	var label := Label.new()
	label.text = line
	label.add_theme_font_size_override("font_size",pts)
	label.add_theme_color_override("font_color",tint)
	box.add_child(label)
	return label

func _choice(box: Control, name_text: String, options: Array) -> OptionButton:
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := _text(row,name_text,16)
	label.custom_minimum_size.x = 154
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.custom_minimum_size.y = 38
	opt.focus_mode = Control.FOCUS_NONE
	for item in options: opt.add_item(str(item))
	_style_btn(opt,false)
	row.add_child(opt)
	return opt

func _build_council() -> void:
	council = ColorRect.new()
	council.set_anchors_preset(Control.PRESET_FULL_RECT)
	council.color = Color(0.016,0.022,0.031,0.66)
	root_ctrl.add_child(council)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	council.add_child(center)
	var panel := PanelContainer.new()
	var plate := _panel_style(Color("151b21"),Color("a38245"),8)
	plate.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel",plate)
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 562
	content.add_theme_constant_override("separation",10)
	panel.add_child(content)
	_text(content,"铁 壁 孤 城     /     北 境 守 军                                    1.4",13,Color("c49b5f"))
	heading = _text(content,"城防议事厅",28,Color("ffe3a6"))
	summary = _text(content,"",15)
	summary.custom_minimum_size.y = 68
	content.add_child(HSeparator.new())
	type_btn = _choice(content,"战局",["战役   ·   守住内庭，击退全部来敌","无尽   ·   不结算，援军持续抵达"])
	force_btn = _choice(content,"守军总数",STRENGTH)
	army_btn = _choice(content,"来敌总数",ARMY)
	type_btn.item_selected.connect(func(index): army_btn.disabled = index == 1)
	guard_plan_btn = _choice(content,"守军布阵",["均衡   ·   两翼可机动补防","西梯   ·   加派四人","中门   ·   加派四人","东梯   ·   加派四人"])
	assault_plan_btn = _choice(content,"敌军主攻",["三路   ·   领主攻中门","西梯   ·   领主亲率","中门   ·   领主亲率","东梯   ·   领主亲率"])
	difficulty_btn = _choice(content,"难度",["解压   ·   补位更快，敌军攻势较缓","坚守   ·   守军占优，留意两翼与城门","苦战   ·   敌军攻势更密，补位较慢"])
	_text(content,"继续时只应用难度。布阵从预备队调人。开新战局会重置战绩和金币。",14,Color("baa987"))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation",12)
	content.add_child(actions)
	continue_btn = _make_btn("继续当前战局",false,16)
	continue_btn.pressed.connect(func(): resume_requested.emit(difficulty_btn.selected))
	var start := _make_btn("开启新战局",true,16)
	start.pressed.connect(func(): new_battle.emit("campaign" if type_btn.selected == 0 else "endless",STRENGTH[force_btn.selected],ARMY[army_btn.selected],difficulty_btn.selected))
	for b in [continue_btn,start]:
		b.custom_minimum_size = Vector2(275,44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(b)
	council.hide()

func open_council(mode: String, strength: int, army: int, level: int, finished: bool, guard: int, assault: int) -> void:
	heading.text = "城防议事厅"
	summary.text = "G 切换支援方向，R 加快补位并修缮尚未攻破的城门。\n敌军站稳城头或压制内庭守军会增加占领度。清场后可夺回阵地。\n5 自由飞行，6 自动观战，T 切换半速、常速与双倍速。"
	type_btn.select(0 if mode == "campaign" else 1)
	army_btn.disabled = mode != "campaign"
	force_btn.select(STRENGTH.find(strength))
	army_btn.select(ARMY.find(army))
	difficulty_btn.select(level)
	guard_plan_btn.select(guard)
	assault_plan_btn.select(assault)
	continue_btn.visible = not finished
	council.show()

func close_council() -> void:
	council.hide()

func reset_battle() -> void:
	for child in log_box.get_children():
		log_box.remove_child(child)
		child.queue_free()
	banner_label.hide()
	boss_panel.hide()
	set_cinema_mode(false)

func show_outcome(won: bool, state, elapsed: float, kills: int, personal: int, heads: int, losses: int) -> void:
	heading.text = "守城大捷" if won else "孤城失守"
	summary.text = "坚守 %d 分 %02d 秒     歼敌 %d / %d     守军阵亡 %d\n亲射击杀 %d     命中 %d / %d     爆头 %d     最远 %.0f 米     最高连杀 %d\n全军齐射 %d 轮     敌军登墙 %d 人     突入内庭 %d 人" % [int(elapsed/60),int(elapsed)%60,kills,state.army,losses,personal,state.hits,state.shots,heads,state.longest_headshot,state.peak_streak,state.volleys,state.boarders,state.entrants]

func update_battle(state, level: int, mode: String, paused: bool) -> void:
	settings_btn.text = ("已暂停" if paused else Rules.LEVELS[level]) + "  Tab"
	mode_btns.campaign.text = "%d守%d" % [state.garrison,state.army] if mode == "campaign" else "战役"
	focus_btn.text = "调度 · %s  G" % Rules.FRONTS[state.focus]
	relief_btn.text = "支援  R" if state.relief_cd <= 0 else "支援 %d秒" % int(ceilf(state.relief_cd))
	relief_btn.disabled = state.relief_cd > 0
	var status := "城门 %d%%" % int(ceilf(state.gate)) if state.gate > 0 else "城门已破"
	var progress := "  占领 %d%%" % int(state.capture*100/Rules.HOLD_TIME) if state.capture>0.0 else ""
	if mode == "campaign": progress += "  待战 %d" % maxi(0,state.army-state.deployed)
	situation.text = status+progress
	situation.modulate = Color("ff9775") if state.capture>0 or state.gate<20 else Color("e0cc9c")

func _build_loading_overlay() -> void:
	load_overlay = ColorRect.new()
	load_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	load_overlay.color = Color(0.05, 0.055, 0.07, 0.96)
	root_ctrl.add_child(load_overlay)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.offset_left = -260
	vbox.offset_right = 260
	vbox.offset_top = -70
	vbox.offset_bottom = 70
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	load_overlay.add_child(vbox)

	load_title = Label.new()
	load_title.text = "⚔ 铁壁孤城 3D · 骑砍守城"
	load_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	load_title.add_theme_font_size_override("font_size", 28)
	load_title.add_theme_color_override("font_color", Color(0.95, 0.80, 0.42))
	vbox.add_child(load_title)

	var bar_bg := ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(460, 14)
	bar_bg.color = Color(0.14, 0.15, 0.19, 1.0)
	vbox.add_child(bar_bg)

	load_bar_fill = ColorRect.new()
	load_bar_fill.position = Vector2(2, 2)
	load_bar_fill.size = Vector2(24, 10)
	load_bar_fill.color = Color(0.88, 0.68, 0.24, 1.0)
	bar_bg.add_child(load_bar_fill)

	load_status = Label.new()
	load_status.text = "正在初始化引擎与战场… 0%"
	load_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	load_status.add_theme_font_size_override("font_size", 15)
	load_status.add_theme_color_override("font_color", Color(0.84, 0.82, 0.76))
	vbox.add_child(load_status)

func set_loading(pct: float, msg: String) -> void:
	if not load_overlay:
		return
	load_overlay.visible = true
	load_bar_fill.size.x = clampf(pct, 0.02, 1.0) * 456.0
	load_status.text = "%s  (%d%%)" % [msg, int(roundf(pct * 100.0))]

func hide_loading() -> void:
	if load_overlay:
		load_overlay.visible = false
