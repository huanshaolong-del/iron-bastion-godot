extends CanvasLayer
class_name HUDController

signal mode_selected(mode: String)
signal cam_selected(cam_id: String)
signal toggle_lock_requested()
signal speed_toggled()
signal mute_toggled()
signal graphics_toggled()
signal volley_requested()
signal oil_requested()
signal recruit_requested(kind: String, cost: int)

var root_ctrl: Control
var hud_shell: Control
var stats_label: RichTextLabel
var log_box: VBoxContainer
var cam_btns: Dictionary = {}
var mode_btns: Dictionary = {}
var btn_speed: Button
var btn_mute: Button
var btn_gfx: Button
var btn_volley: Button
var btn_oil: Button
var btn_cinema_exit: Button

var reticle_ctrl: Control
var prong_top: ColorRect
var prong_bot: ColorRect
var prong_left: ColorRect
var prong_right: ColorRect
var center_dot: ColorRect
var hit_label: Label
var hit_timer: float = 0.0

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
	_build_bottom_bar()
	_build_combat_log()
	_build_reticle()
	_build_loading_overlay()

func _panel_style(bg := Color(0.06, 0.065, 0.08, 0.78), border := Color(0.76, 0.61, 0.30, 0.45), radius := 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb

func _make_btn(text: String, active := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	_style_btn(b, active)
	return b

func _style_btn(b: Button, active: bool) -> void:
	var n := _panel_style(
		Color(0.58, 0.43, 0.14, 0.88) if active else Color(0.09, 0.10, 0.12, 0.82),
		Color(0.95, 0.80, 0.42, 0.90) if active else Color(0.72, 0.58, 0.30, 0.38),
		5
	)
	var h := _panel_style(
		Color(0.68, 0.50, 0.18, 0.94) if active else Color(0.16, 0.17, 0.21, 0.90),
		Color(0.98, 0.85, 0.48, 0.95),
		5
	)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84) if active else Color(0.92, 0.90, 0.84))

func _build_top_bars() -> void:
	# Top-left status bar
	var tl_panel := PanelContainer.new()
	tl_panel.position = Vector2(14, 12)
	tl_panel.add_theme_stylebox_override("panel", _panel_style())
	hud_shell.add_child(tl_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	tl_panel.add_child(hbox)

	var title := Label.new()
	title.text = "⚔ 铁壁孤城 3D"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.95, 0.80, 0.42))
	hbox.add_child(title)

	for pair in [["endless", "无尽守城"], ["campaign", "300守3000"]]:
		var mb := _make_btn(pair[1], pair[0] == "endless")
		mb.pressed.connect(func(): emit_signal("mode_selected", pair[0]))
		hbox.add_child(mb)
		mode_btns[pair[0]] = mb

	stats_label = RichTextLabel.new()
	stats_label.bbcode_enabled = true
	stats_label.fit_content = true
	stats_label.scroll_active = false
	stats_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	stats_label.custom_minimum_size = Vector2(540, 24)
	stats_label.add_theme_font_size_override("normal_font_size", 14)
	hbox.add_child(stats_label)

	# Second utility row beneath top-left
	var util_row := HBoxContainer.new()
	util_row.position = Vector2(14, 56)
	util_row.add_theme_constant_override("separation", 6)
	hud_shell.add_child(util_row)

	var b_lock := _make_btn("🔒 锁鼠FPS")
	b_lock.pressed.connect(func(): emit_signal("toggle_lock_requested"))
	util_row.add_child(b_lock)

	btn_speed = _make_btn("1x 倍速")
	btn_speed.pressed.connect(func(): emit_signal("speed_toggled"))
	util_row.add_child(btn_speed)

	btn_mute = _make_btn("🔊 真实音效")
	btn_mute.pressed.connect(func(): emit_signal("mute_toggled"))
	util_row.add_child(btn_mute)

	btn_gfx = _make_btn("⚡ 960流畅模式")
	btn_gfx.pressed.connect(func(): emit_signal("graphics_toggled"))
	util_row.add_child(btn_gfx)

	var b_cin := _make_btn("👁 纯净看戏 (H)")
	b_cin.pressed.connect(func(): set_cinema_mode(true))
	util_row.add_child(b_cin)

	# Top-right 4 Camera Selector Bar
	var tr_panel := PanelContainer.new()
	tr_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_panel.offset_left = -520
	tr_panel.offset_right = -14
	tr_panel.offset_top = 12
	tr_panel.offset_bottom = 50
	tr_panel.add_theme_stylebox_override("panel", _panel_style())
	hud_shell.add_child(tr_panel)

	var chbox := HBoxContainer.new()
	chbox.add_theme_constant_override("separation", 6)
	tr_panel.add_child(chbox)
	for cp in [["fp", "1 第一人称拉弓"], ["breach", "2 梯口绞肉机"], ["tower", "3 箭楼侧射"], ["field", "4 城下仰拍"]]:
		var cb := _make_btn(cp[1], cp[0] == "fp")
		cb.pressed.connect(func(): emit_signal("cam_selected", cp[0]))
		chbox.add_child(cb)
		cam_btns[cp[0]] = cb

	# Exit Cinema Mode floating button (hidden by default)
	btn_cinema_exit = _make_btn("退出纯净看戏 (H)", true)
	btn_cinema_exit.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn_cinema_exit.offset_left = -168
	btn_cinema_exit.offset_right = -14
	btn_cinema_exit.offset_top = 14
	btn_cinema_exit.offset_bottom = 48
	btn_cinema_exit.visible = false
	btn_cinema_exit.pressed.connect(func(): set_cinema_mode(false))
	root_ctrl.add_child(btn_cinema_exit)

func _build_bottom_bar() -> void:
	var bot := PanelContainer.new()
	bot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bot.offset_left = 14
	bot.offset_bottom = -38
	bot.offset_top = -80
	bot.offset_right = 760
	bot.add_theme_stylebox_override("panel", _panel_style())
	hud_shell.add_child(bot)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	bot.add_child(hb)

	btn_volley = _make_btn("🏹 全军齐射 (Q)")
	btn_volley.pressed.connect(func(): emit_signal("volley_requested"))
	hb.add_child(btn_volley)

	btn_oil = _make_btn("🔥 倾倒滚油 (E)")
	btn_oil.pressed.connect(func(): emit_signal("oil_requested"))
	hb.add_child(btn_oil)

	for r in [
		["archer",   "+长弓神射 (70金)", 70],
		["crossbow", "+破甲重弩 (95金)", 95],
		["shield",   "+诺德重盾 (75金)", 75],
		["halberd",  "+斩马长戟 (85金)", 85],
	]:
		var rb := _make_btn(r[1])
		rb.pressed.connect(func(): emit_signal("recruit_requested", r[0], r[2]))
		hb.add_child(rb)

	var hint := Label.new()
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 16
	hint.offset_bottom = -10
	hint.offset_top = -32
	hint.offset_right = 920
	hint.text = "按住左键拉弓(金色准星最准/松手放箭) · 右键狙击/收箭 · WASD城墙走动 · 1/2/3/4切机位 · Space暂停 · F11全屏"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.86, 0.84, 0.78, 0.88))
	hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 1)
	hud_shell.add_child(hint)

func _build_combat_log() -> void:
	log_box = VBoxContainer.new()
	log_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	log_box.offset_left = 16
	log_box.offset_bottom = -88
	log_box.offset_top = -310
	log_box.offset_right = 560
	log_box.alignment = BoxContainer.ALIGNMENT_END
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_shell.add_child(log_box)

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
	hit_label.position = Vector2(-14, -18)
	hit_label.add_theme_font_size_override("font_size", 26)
	hit_label.visible = false
	reticle_ctrl.add_child(hit_label)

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

func set_active_mode(mode: String) -> void:
	for k in mode_btns.keys():
		_style_btn(mode_btns[k], k == mode)

func set_active_cam(cam_id: String) -> void:
	for k in cam_btns.keys():
		_style_btn(cam_btns[k], k == cam_id)
	reticle_ctrl.visible = (cam_id == "fp")

func update_stats(def_total: int, def_wall: int, wave: int, active_atk: int, kills: int, p_kills: int, p_heads: int, gold: int, volley_cd: float, oil_cd: float, fps: int) -> void:
	stats_label.text = (
		"[color=#7ec8ff]守军 %d(墙%d)[/color]  [color=#ff8a7a]第%d波·攻城 %d[/color]  " +
		"[color=#9ef09e]歼敌 %d[/color] [color=#f2d06b](亲射%d/爆头%d)[/color]  " +
		"[color=#ffd566]💰 %d[/color]  [color=#a8b4c4]%d FPS[/color]"
	) % [def_total, def_wall, wave, active_atk, kills, p_kills, p_heads, gold, fps]
	btn_volley.text = "🏹 全军齐射 (%ds)" % int(ceilf(volley_cd)) if volley_cd > 0.1 else "🏹 全军齐射 (Q)"
	btn_oil.text = "🔥 倾倒滚油 (%ds)" % int(ceilf(oil_cd)) if oil_cd > 0.1 else "🔥 倾倒滚油 (E)"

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

func flash_hitmarker(is_head: bool) -> void:
	hit_label.visible = true
	hit_label.add_theme_color_override("font_color", Color(1.0, 0.22, 0.18) if is_head else Color(1.0, 0.92, 0.62))
	hit_timer = 0.28 if is_head else 0.14

func push_log(text: String, kind := "green") -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 14)
	var c := Color(0.55, 0.94, 0.56)
	match kind:
		"gold":  c = Color(1.0, 0.84, 0.36)
		"cyan":  c = Color(0.52, 0.88, 1.0)
		"red":   c = Color(1.0, 0.46, 0.42)
		"event": c = Color(1.0, 0.72, 0.34)
		"ivory": c = Color(0.95, 0.93, 0.86)
	lbl.add_theme_color_override("font_color", c)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	log_box.add_child(lbl)
	while log_box.get_child_count() > 9:
		log_box.get_child(0).queue_free()
	var tw := create_tween()
	tw.tween_interval(6.5)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.6)
	tw.tween_callback(lbl.queue_free)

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

