extends RefCounted
class_name GameSettings

## Persistent Indie Game Settings + Bilingual ZH/EN Localization + Display/Audio Controls + Steam Demo UI.
## Saved cleanly to user://settings.cfg (zero cloud-drive pollution, zero frozen-file edits).

const CFG_PATH := "user://settings.cfg"
const DEMO_VERSION := "v3.0.0 Demo"
# Leave empty for Free Demo (itch.io / GitHub / Direct Share) so placeholder Wishlist buttons stay hidden.
# Paste your official Steam AppID page once live (e.g. "https://store.steampowered.com/app/3456780") to auto-enable Wishlist buttons!
const STEAM_STORE_URL := ""

static var loaded: bool = false
static var language: String = "zh" # "zh" | "en" (auto-detected from OS locale on first run)
static var mouse_sensitivity: float = 1.0
static var master_volume: float = 0.85
static var music_volume: float = 0.72
static var display_mode: String = "windowed" # "windowed" | "borderless" | "fullscreen"
static var graphics_high: bool = false
static var default_cam: String = "fp" # "fp" | "tp"
static var difficulty: String = "standard" # "standard" | "veteran"
static var battle_scale: int = 64 # Verified passing tiers only: 48 | 64 (default) | 80
static var siege_mode: String = "standard" # "standard" | "arrow_storm" | "dual_front"
static var dual_front_tier: int = 80 # 80 (Steady: 52 Front + 28 Rear) | 104 (Stress: 64 Front + 40 Rear)

# Custom Army & Endless Sandbox Config (Mount & Blade style free battle sizing + AFK Endless Watch!)
static var custom_army_enabled: bool = false
static var custom_def_active: int = 20     # 4..40 Blue defenders simultaneously on field
static var custom_atk_active: int = 43     # 8..64 Red attackers simultaneously on field
static var custom_def_total: int = 42      # 10..300 Total Blue garrison (initial + live reinforcements)
static var custom_atk_total: int = 220     # 40..900 Total Red siege host (initial + live reinforcements)
static var custom_def_endless: bool = false # Infinite Blue reinforcements (∞)
static var custom_atk_endless: bool = false # Infinite Red reinforcements (∞)

const VALID_SCALES := [48, 64, 80]
const VALID_SIEGE_MODES := ["standard", "arrow_storm", "dual_front"]
const VALID_DUAL_FRONT_TIERS := [80, 104]
const VALID_DISPLAY_MODES := ["windowed", "borderless", "fullscreen"]

static func is_en() -> bool:
	return language == "en"

static func t(zh: String, en: String) -> String:
	return en if language == "en" else zh

static func toggle_language() -> void:
	language = "zh" if language == "en" else "en"
	save_cfg()

static func is_veteran() -> bool:
	return difficulty == "veteran"

static func is_arrow_storm() -> bool:
	return (not custom_army_enabled) and siege_mode == "arrow_storm"

static func is_dual_front() -> bool:
	return (not custom_army_enabled) and siege_mode == "dual_front"

static func set_siege_mode(mode: String, df_tier: int = -1) -> void:
	siege_mode = mode if VALID_SIEGE_MODES.has(mode) else "standard"
	if VALID_DUAL_FRONT_TIERS.has(df_tier):
		dual_front_tier = df_tier
	custom_army_enabled = false

static func cycle_siege_mode() -> void:
	custom_army_enabled = false
	if siege_mode == "standard":
		siege_mode = "arrow_storm"
	elif siege_mode == "arrow_storm":
		siege_mode = "dual_front"
		dual_front_tier = 80
	elif siege_mode == "dual_front" and dual_front_tier == 80:
		dual_front_tier = 104
	else:
		siege_mode = "standard"

static func mode_label() -> String:
	if custom_army_enabled:
		return t("自定义沙盒 · 单面城墙", "Custom Sandbox (Single-Front)")
	if siege_mode == "arrow_storm":
		return t("🏹 箭雨死守 · 骑砍绞肉机", "🏹 Arrow Storm (M&B Siege)")
	if siege_mode == "dual_front":
		if dual_front_tier == 104:
			return t("🔥 双面夹击 · 环形104压测", "🔥 Dual-Front (104 Stress)")
		return t("🏰 双面夹击 · 环形80稳帧", "🏰 Dual-Front (80 Steady)")
	return t("标准守城 · 单面城墙", "Standard Siege (Single-Front)")

static func difficulty_label() -> String:
	if is_veteran():
		return t("老兵硬核", "Veteran Hardcore")
	return t("标准守城", "Standard Siege")

static func cycle_battle_scale() -> void:
	custom_army_enabled = false
	if siege_mode == "dual_front":
		dual_front_tier = 104 if dual_front_tier == 80 else 80
		return
	if siege_mode == "arrow_storm":
		siege_mode = "standard"
	var idx := VALID_SCALES.find(battle_scale)
	battle_scale = int(VALID_SCALES[(idx + 1) % VALID_SCALES.size()]) if idx >= 0 else 64

static func apply_custom_preset(preset_id: String) -> void:
	match preset_id:
		"arrow_storm":
			siege_mode = "arrow_storm"
			custom_army_enabled = false
		"dual_front_80":
			siege_mode = "dual_front"
			dual_front_tier = 80
			custom_army_enabled = false
		"dual_front_104":
			siege_mode = "dual_front"
			dual_front_tier = 104
			custom_army_enabled = false
		"challenge":
			siege_mode = "standard"
			custom_army_enabled = true
			custom_def_active = 10
			custom_atk_active = 48
			custom_def_total = 20
			custom_atk_total = 300
			custom_def_endless = false
			custom_atk_endless = false
		"afk_endless":
			siege_mode = "standard"
			custom_army_enabled = true
			custom_def_active = 28
			custom_atk_active = 50
			custom_def_total = 120
			custom_atk_total = 500
			custom_def_endless = true
			custom_atk_endless = true
		"horde":
			siege_mode = "standard"
			custom_army_enabled = true
			custom_def_active = 16
			custom_atk_active = 54
			custom_def_total = 36
			custom_atk_total = 500
			custom_def_endless = false
			custom_atk_endless = true
		_:
			siege_mode = "standard"
			custom_army_enabled = false
			battle_scale = 64
			custom_def_active = 20
			custom_atk_active = 43
			custom_def_total = 42
			custom_atk_total = 220
			custom_def_endless = false
			custom_atk_endless = false
	save_cfg()

static func scale_label() -> String:
	if custom_army_enabled:
		var dt_s := "∞" if custom_def_endless else str(maxi(custom_def_active, custom_def_total))
		var at_s := "∞" if custom_atk_endless else str(maxi(custom_atk_active, custom_atk_total))
		return t("自定义 (%d守/%s vs %d攻/%s)", "Custom (%d/%s vs %d/%s)") % [custom_def_active, dt_s, custom_atk_active, at_s]
	if siege_mode == "arrow_storm":
		return t("箭雨死守 (6铁盾+24速弓 vs 48狂潮)", "Arrow Storm (6 Iron+24 Arch vs 48)")
	if siege_mode == "dual_front":
		if dual_front_tier == 104:
			return t("环形104压测 (前64[20v44]+后40[14v26])", "Ring 104 Stress (F 20v44 + R 14v26)")
		return t("环形80稳帧 (前52[16v36]+后28[10v18])", "Ring 80 Steady (F 16v36 + R 10v18)")
	match battle_scale:
		48: return t("48人 经典流畅 (17守+30攻)", "48 Units Classic (17v30)")
		80: return t("80人 史诗百战 (24守+55攻)", "80 Units Epic (24v55)")
		_:  return t("64人 大军压境 (20守+43攻·推荐)", "64 Units Siege (20v43 · Rec)")

static func display_mode_label() -> String:
	match display_mode:
		"fullscreen": return t("独占全屏", "Fullscreen")
		"borderless": return t("无边框全屏", "Borderless")
		_:            return t("窗口模式 (1600×900)", "Windowed (1600x900)")

static func cycle_display_mode() -> void:
	var idx := VALID_DISPLAY_MODES.find(display_mode)
	display_mode = String(VALID_DISPLAY_MODES[(idx + 1) % VALID_DISPLAY_MODES.size()]) if idx >= 0 else "windowed"
	apply_display()
	save_cfg()

static func get_scale_config() -> Dictionary:
	if custom_army_enabled:
		var def_act := clampi(custom_def_active, 4, 40)
		var atk_act := clampi(custom_atk_active, 8, 64)
		var def_melee := clampi(int(round(float(def_act) * 0.30)), 2, mini(12, def_act))
		var def_archers := mini(28, maxi(0, def_act - def_melee))
		if def_melee + def_archers < def_act:
			def_melee = mini(12, def_act - def_archers)
		var def_tot_eff := maxi(def_act, custom_def_total)
		var def_reserve := 0 if custom_def_endless else maxi(0, def_tot_eff - def_act)
		var def_spawn_cd := clampf(7.0 - float(def_act) * 0.09, 3.0, 6.8)

		var atk_tot_eff := maxi(atk_act, custom_atk_total)
		var w1 := maxi(1, int(round(float(atk_tot_eff) * 0.26)))
		var w2 := maxi(1, int(round(float(atk_tot_eff) * 0.33)))
		var w3 := maxi(1, atk_tot_eff - w1 - w2)
		if w1 + w2 >= atk_tot_eff:
			w1 = maxi(1, int(atk_tot_eff / 3))
			w2 = maxi(1, int(atk_tot_eff / 3))
			w3 = maxi(1, atk_tot_eff - w1 - w2)
		var w_arr := [9999, 9999, 9999] if custom_atk_endless else [w1, w2, w3]
		var init_budget := atk_act if custom_atk_endless else mini(atk_act, maxi(4, w1))
		var init_climb := clampi(int(round(float(init_budget) * 0.42)), 2, mini(22, maxi(2, init_budget - 2)))
		var init_arch := clampi(int(round(float(init_budget) * 0.20)), 1, mini(12, maxi(1, init_budget - init_climb - 1)))
		var init_val := clampi(init_budget - init_climb - init_arch - 1, 0, 18)
		return {
			"tier": def_act + atk_act + 1,
			"is_custom": true,
			"max_def": def_act, "def_melee": def_melee, "def_archers": def_archers,
			"def_reserve": def_reserve, "def_spawn_cd": def_spawn_cd,
			"def_endless": custom_def_endless, "atk_endless": custom_atk_endless,
			"max_atk": atk_act,
			"atk_archers_std": clampi(int(round(float(atk_act) * 0.19)), 2, 14),
			"atk_archers_vet": clampi(int(round(float(atk_act) * 0.22)), 2, 16),
			"choppers_std": 0, "choppers_vet": 0, "breach_cap": 0, "breach_redirect": 0,
			"init_climbers": init_climb, "init_choppers": 0, "init_archers": init_arch, "init_valley": init_val,
			"waves_std": w_arr, "waves_vet": w_arr,
			"spawn_cd_mul": clampf(28.0 / maxf(16.0, float(atk_act)), 0.42, 1.15),
			"wave_refill_def": clampi(int(round(float(def_act) * 0.25)), 2, 8),
			"keep_def_melee": clampi(def_melee, 2, 10),
			"keep_def_archers": clampi(int(round(float(def_archers) * 0.65)), 2, 14),
			"keep_init_red": clampi(int(round(float(atk_act) * 0.40)), 6, 22),
			"keep_max_atk": clampi(int(round(float(atk_act) * 0.55)), 8, 30),
			"keep_atk_min": clampi(int(round(float(atk_act) * 0.70)), 18, 40),
			"keep_atk_max": clampi(int(round(float(atk_act) * 1.10)), 28, 64),
		}
	if siege_mode == "arrow_storm":
		return {
			"tier": 79, "is_custom": false, "siege_mode": "arrow_storm",
			"max_def": 30, "def_melee": 6, "def_archers": 24,
			"def_reserve": 30, "def_spawn_cd": 5.5,
			"def_endless": false, "atk_endless": false,
			"iron_wall_choke": true, "rapid_archer_mul": 1.45,
			"max_atk": 48, "atk_archers_std": 5, "atk_archers_vet": 6,
			"choppers_std": 0, "choppers_vet": 0, "breach_cap": 0, "breach_redirect": 0,
			"init_climbers": 20, "init_choppers": 0, "init_archers": 5, "init_valley": 18,
			"waves_std": [96, 128, 160], "waves_vet": [116, 150, 190],
			"spawn_cd_mul": 0.44, "wave_refill_def": 6,
			"keep_def_melee": 6, "keep_def_archers": 12, "keep_init_red": 18, "keep_max_atk": 26, "keep_atk_min": 36, "keep_atk_max": 48,
		}
	if siege_mode == "dual_front":
		if dual_front_tier == 104:
			return {
				"tier": 105, "is_custom": false, "siege_mode": "dual_front", "dual_front_tier": 104,
				"max_def": 34, "def_melee": 11, "def_archers": 23,
				"front_def": 20, "front_melee": 6, "front_archers": 14, "front_atk": 44, "front_atk_archers": 6,
				"rear_def": 14, "rear_melee": 5, "rear_archers": 9, "rear_atk": 26, "rear_atk_archers": 4,
				"def_reserve": 40, "def_spawn_cd": 5.2,
				"def_endless": false, "atk_endless": false,
				"max_atk": 70, "atk_archers_std": 10, "atk_archers_vet": 12,
				"choppers_std": 0, "choppers_vet": 0, "breach_cap": 0, "breach_redirect": 0,
				"init_climbers": 16, "init_choppers": 0, "init_archers": 6, "init_valley": 12,
				"rear_init_climbers": 10, "rear_init_archers": 4, "rear_init_valley": 8,
				"waves_std": [110, 140, 175], "waves_vet": [130, 168, 210],
				"spawn_cd_mul": 0.42, "wave_refill_def": 8,
				"keep_def_melee": 8, "keep_def_archers": 10, "keep_init_red": 20, "keep_max_atk": 28, "keep_atk_min": 36, "keep_atk_max": 52,
			}
		return {
			"tier": 81, "is_custom": false, "siege_mode": "dual_front", "dual_front_tier": 80,
			"max_def": 26, "def_melee": 9, "def_archers": 17,
			"front_def": 16, "front_melee": 5, "front_archers": 11, "front_atk": 36, "front_atk_archers": 5,
			"rear_def": 10, "rear_melee": 4, "rear_archers": 6, "rear_atk": 18, "rear_atk_archers": 3,
			"def_reserve": 32, "def_spawn_cd": 5.8,
			"def_endless": false, "atk_endless": false,
			"max_atk": 54, "atk_archers_std": 8, "atk_archers_vet": 10,
			"choppers_std": 0, "choppers_vet": 0, "breach_cap": 0, "breach_redirect": 0,
			"init_climbers": 14, "init_choppers": 0, "init_archers": 5, "init_valley": 10,
			"rear_init_climbers": 8, "rear_init_archers": 3, "rear_init_valley": 6,
			"waves_std": [86, 112, 140], "waves_vet": [104, 134, 168],
			"spawn_cd_mul": 0.50, "wave_refill_def": 6,
			"keep_def_melee": 7, "keep_def_archers": 9, "keep_init_red": 18, "keep_max_atk": 24, "keep_atk_min": 32, "keep_atk_max": 44,
		}
	match battle_scale:
		48:
			return {
				"tier": 48, "is_custom": false,
				"max_def": 17, "def_melee": 5, "def_archers": 12,
				"def_reserve": 16, "def_spawn_cd": 6.8,
				"def_endless": false, "atk_endless": false,
				"max_atk": 30, "atk_archers_std": 6, "atk_archers_vet": 7,
				"choppers_std": 0, "choppers_vet": 0, "breach_cap": 0, "breach_redirect": 0,
				"init_climbers": 12, "init_choppers": 0, "init_archers": 5, "init_valley": 5,
				"waves_std": [36, 48, 60], "waves_vet": [44, 58, 74],
				"spawn_cd_mul": 1.0, "wave_refill_def": 4,
				"keep_def_melee": 5, "keep_def_archers": 6, "keep_init_red": 12, "keep_max_atk": 18, "keep_atk_min": 24, "keep_atk_max": 32,
			}
		80:
			return {
				"tier": 80, "is_custom": false,
				"max_def": 24, "def_melee": 7, "def_archers": 17,
				"def_reserve": 28, "def_spawn_cd": 5.2,
				"def_endless": false, "atk_endless": false,
				"max_atk": 55, "atk_archers_std": 10, "atk_archers_vet": 12,
				"choppers_std": 0, "choppers_vet": 0, "breach_cap": 0, "breach_redirect": 0,
				"init_climbers": 20, "init_choppers": 0, "init_archers": 8, "init_valley": 12,
				"waves_std": [72, 96, 120], "waves_vet": [86, 114, 144],
				"spawn_cd_mul": 0.52, "wave_refill_def": 6,
				"keep_def_melee": 7, "keep_def_archers": 10, "keep_init_red": 18, "keep_max_atk": 26, "keep_atk_min": 36, "keep_atk_max": 48,
			}
		_:
			return {
				"tier": 64, "is_custom": false,
				"max_def": 20, "def_melee": 6, "def_archers": 14,
				"def_reserve": 22, "def_spawn_cd": 6.0,
				"def_endless": false, "atk_endless": false,
				"max_atk": 43, "atk_archers_std": 8, "atk_archers_vet": 9,
				"choppers_std": 0, "choppers_vet": 0, "breach_cap": 0, "breach_redirect": 0,
				"init_climbers": 15, "init_choppers": 0, "init_archers": 7, "init_valley": 9,
				"waves_std": [56, 72, 92], "waves_vet": [68, 86, 108],
				"spawn_cd_mul": 0.70, "wave_refill_def": 5,
				"keep_def_melee": 6, "keep_def_archers": 8, "keep_init_red": 15, "keep_max_atk": 22, "keep_atk_min": 28, "keep_atk_max": 38,
			}

static func ensure_initialized() -> void:
	ensure_input_map()
	ensure_audio_buses()
	if not loaded:
		load_cfg()
		loaded = true
	apply_audio()
	apply_display()

static func ensure_audio_buses() -> void:
	if AudioServer.get_bus_index("Music") < 0:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")

static func ensure_input_map() -> void:
	var bindings := {
		"siege_forward": [KEY_W, KEY_UP],
		"siege_back":    [KEY_S, KEY_DOWN],
		"siege_left":    [KEY_A, KEY_LEFT],
		"siege_right":   [KEY_D, KEY_RIGHT],
		"siege_sprint":  [KEY_SHIFT],
		"siege_jump":    [KEY_SPACE],
		"siege_cam":     [KEY_V],
		"siege_weapon":  [KEY_X, KEY_Q],
		"siege_fire":    [KEY_B],
		"siege_volley":        [KEY_F],
		"siege_oil":           [KEY_G],
		"siege_interact":      [KEY_E],
		"siege_cmd_hold":      [KEY_1],
		"siege_cmd_follow":    [KEY_2],
		"siege_cmd_courtyard": [KEY_3],
		"siege_restart":       [KEY_R],
		"siege_pause":         [KEY_ESCAPE],
		"siege_tips":          [KEY_H],
		"siege_freecam":         [KEY_C],
		"siege_hide_hud":        [KEY_F1],
		"siege_clear_straggler": [KEY_K],
	}
	for act in bindings.keys():
		if not InputMap.has_action(act):
			InputMap.add_action(act)
		if InputMap.action_get_events(act).is_empty():
			for kc in bindings[act]:
				var ev := InputEventKey.new()
				ev.keycode = int(kc)
				InputMap.action_add_event(act, ev)

static func load_cfg() -> void:
	var cfg := ConfigFile.new()
	var os_lang := OS.get_locale_language().to_lower()
	var def_lang := "zh" if os_lang.begins_with("zh") else "en"
	if cfg.load(CFG_PATH) == OK:
		var lg := String(cfg.get_value("general", "language", def_lang))
		language = "en" if lg == "en" else "zh"
		mouse_sensitivity = clampf(float(cfg.get_value("controls", "mouse_sensitivity", 1.0)), 0.3, 2.5)
		master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.85)), 0.0, 1.0)
		music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.72)), 0.0, 1.0)
		var dm := String(cfg.get_value("video", "display_mode", "windowed"))
		display_mode = dm if VALID_DISPLAY_MODES.has(dm) else "windowed"
		graphics_high = bool(cfg.get_value("video", "graphics_high", false))
		var dc := String(cfg.get_value("controls", "default_cam", "fp"))
		default_cam = "tp" if dc == "tp" else "fp"
		var df := String(cfg.get_value("gameplay", "difficulty", "standard"))
		difficulty = "veteran" if df == "veteran" else "standard"
		var bs := int(cfg.get_value("gameplay", "battle_scale", 64))
		battle_scale = bs if VALID_SCALES.has(bs) else 64
		var sm := String(cfg.get_value("gameplay", "siege_mode", "standard"))
		siege_mode = sm if VALID_SIEGE_MODES.has(sm) else "standard"
		var dft := int(cfg.get_value("gameplay", "dual_front_tier", 80))
		dual_front_tier = dft if VALID_DUAL_FRONT_TIERS.has(dft) else 80
		custom_army_enabled = bool(cfg.get_value("custom_battle", "enabled", false))
		custom_def_active = clampi(int(cfg.get_value("custom_battle", "def_active", 20)), 4, 40)
		custom_atk_active = clampi(int(cfg.get_value("custom_battle", "atk_active", 43)), 8, 64)
		custom_def_total = clampi(int(cfg.get_value("custom_battle", "def_total", 42)), 4, 300)
		custom_atk_total = clampi(int(cfg.get_value("custom_battle", "atk_total", 220)), 20, 900)
		custom_def_endless = bool(cfg.get_value("custom_battle", "def_endless", false))
		custom_atk_endless = bool(cfg.get_value("custom_battle", "atk_endless", false))
	else:
		language = def_lang

static func save_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("general", "language", language)
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("controls", "default_cam", default_cam)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("video", "display_mode", display_mode)
	cfg.set_value("video", "graphics_high", graphics_high)
	cfg.set_value("gameplay", "difficulty", difficulty)
	cfg.set_value("gameplay", "battle_scale", battle_scale)
	cfg.set_value("gameplay", "siege_mode", siege_mode)
	cfg.set_value("gameplay", "dual_front_tier", dual_front_tier)
	cfg.set_value("custom_battle", "enabled", custom_army_enabled)
	cfg.set_value("custom_battle", "def_active", custom_def_active)
	cfg.set_value("custom_battle", "atk_active", custom_atk_active)
	cfg.set_value("custom_battle", "def_total", custom_def_total)
	cfg.set_value("custom_battle", "atk_total", custom_atk_total)
	cfg.set_value("custom_battle", "def_endless", custom_def_endless)
	cfg.set_value("custom_battle", "atk_endless", custom_atk_endless)
	cfg.save(CFG_PATH)

static func apply_audio() -> void:
	ensure_audio_buses()
	var db := -60.0 if master_volume <= 0.01 else linear_to_db(master_volume) - 2.0
	AudioServer.set_bus_volume_db(0, db)
	AudioServer.set_bus_mute(0, master_volume <= 0.01)
	var m_idx := AudioServer.get_bus_index("Music")
	if m_idx >= 0:
		var m_db := -60.0 if music_volume <= 0.01 else linear_to_db(music_volume) - 5.0
		AudioServer.set_bus_volume_db(m_idx, m_db)
		AudioServer.set_bus_mute(m_idx, music_volume <= 0.01)

static func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Preserve explicit CLI --resolution runs during automated testing
	for arg in OS.get_cmdline_args():
		if arg == "--resolution" or arg.begins_with("--script"):
			return
	match display_mode:
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(Vector2i(1600, 900))

static func apply_graphics(world: WorldBuilder) -> void:
	if world:
		world.set_graphics_preset(graphics_high)

static func style_skyrim_panel(p: PanelContainer) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.055, 0.075, 0.90)
	sb.border_color = Color(0.84, 0.70, 0.38, 0.78)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	p.add_theme_stylebox_override("panel", sb)

static func make_skyrim_button(txt: String, accent := false) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(220, 36)
	b.add_theme_font_size_override("font_size", 14)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.20, 0.17, 0.11, 0.95) if accent else Color(0.10, 0.12, 0.15, 0.90)
	sb.border_color = Color(0.96, 0.80, 0.42, 0.95) if accent else Color(0.68, 0.58, 0.36, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	var hov := sb.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.28, 0.23, 0.14, 0.98)
	hov.border_color = Color(1.0, 0.88, 0.52, 1.0)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	return b

static func populate_settings_box(parent: VBoxContainer, on_changed: Callable, on_lang_changed: Callable = Callable()) -> void:
	# 1. Mouse Sensitivity Slider
	var lbl_s := Label.new()
	lbl_s.add_theme_font_size_override("font_size", 13)
	lbl_s.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	lbl_s.text = t("鼠标灵敏度：%.2f×", "Mouse Sensitivity: %.2fx") % mouse_sensitivity
	parent.add_child(lbl_s)

	var sl_s := HSlider.new()
	sl_s.min_value = 0.3
	sl_s.max_value = 2.4
	sl_s.step = 0.05
	sl_s.value = mouse_sensitivity
	sl_s.custom_minimum_size = Vector2(240, 20)
	sl_s.value_changed.connect(func(v: float):
		mouse_sensitivity = v
		lbl_s.text = t("鼠标灵敏度：%.2f×", "Mouse Sensitivity: %.2fx") % v
		save_cfg()
		if on_changed.is_valid():
			on_changed.call()
	)
	parent.add_child(sl_s)

	# 2. Master Volume Slider
	var lbl_v := Label.new()
	lbl_v.add_theme_font_size_override("font_size", 13)
	lbl_v.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	lbl_v.text = t("主音量：%d%%", "Master Volume: %d%%") % int(roundf(master_volume * 100.0))
	parent.add_child(lbl_v)

	var sl_v := HSlider.new()
	sl_v.min_value = 0.0
	sl_v.max_value = 1.0
	sl_v.step = 0.05
	sl_v.value = master_volume
	sl_v.custom_minimum_size = Vector2(240, 20)
	sl_v.value_changed.connect(func(v: float):
		master_volume = v
		lbl_v.text = t("主音量：%d%%", "Master Volume: %d%%") % int(roundf(v * 100.0))
		apply_audio()
		save_cfg()
		if on_changed.is_valid():
			on_changed.call()
	)
	parent.add_child(sl_v)

	# 2B. Music Volume Slider
	var lbl_m := Label.new()
	lbl_m.add_theme_font_size_override("font_size", 13)
	lbl_m.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	lbl_m.text = t("音乐音量：%d%%", "Music Volume: %d%%") % int(roundf(music_volume * 100.0))
	parent.add_child(lbl_m)

	var sl_m := HSlider.new()
	sl_m.min_value = 0.0
	sl_m.max_value = 1.0
	sl_m.step = 0.05
	sl_m.value = music_volume
	sl_m.custom_minimum_size = Vector2(240, 20)
	sl_m.value_changed.connect(func(v: float):
		music_volume = v
		lbl_m.text = t("音乐音量：%d%%", "Music Volume: %d%%") % int(roundf(v * 100.0))
		apply_audio()
		save_cfg()
		if on_changed.is_valid():
			on_changed.call()
	)
	parent.add_child(sl_m)

	# 3. Display Mode Toggle (Windowed / Borderless / Exclusive Fullscreen)
	var b_disp := make_skyrim_button(t("显示模式：", "Display: ") + display_mode_label())
	b_disp.pressed.connect(func():
		cycle_display_mode()
		b_disp.text = t("显示模式：", "Display: ") + display_mode_label()
		if on_changed.is_valid():
			on_changed.call()
	)
	parent.add_child(b_disp)

	# 4. Graphics Preset Toggle (Balanced 60FPS vs High SSAO + Volumetric Fog + Glow + 4-Split Shadows)
	var b_gfx := make_skyrim_button(t("画质档位：高画质 (SSAO/体积雾)", "Graphics: High (SSAO/VolFog)") if graphics_high else t("画质档位：均衡流畅 (推荐)", "Graphics: Balanced (Rec)"))
	b_gfx.pressed.connect(func():
		graphics_high = not graphics_high
		b_gfx.text = t("画质档位：高画质 (SSAO/体积雾)", "Graphics: High (SSAO/VolFog)") if graphics_high else t("画质档位：均衡流畅 (推荐)", "Graphics: Balanced (Rec)")
		save_cfg()
		if on_changed.is_valid():
			on_changed.call()
	)
	parent.add_child(b_gfx)

	# 5. Default Camera Perspective Toggle
	var b_cam := make_skyrim_button(t("默认视角：第一人称 (真手)", "Default View: First-Person") if default_cam == "fp" else t("默认视角：第三人称 (右肩)", "Default View: Third-Person"))
	b_cam.pressed.connect(func():
		default_cam = "tp" if default_cam == "fp" else "fp"
		b_cam.text = t("默认视角：第一人称 (真手)", "Default View: First-Person") if default_cam == "fp" else t("默认视角：第三人称 (右肩)", "Default View: Third-Person")
		save_cfg()
		if on_changed.is_valid():
			on_changed.call()
	)
	parent.add_child(b_cam)

	# 6. Siege Difficulty Selector (Standard vs Veteran Hardcore)
	var b_diff := make_skyrim_button(t("守城难度：老兵硬核 (高伤快攻)", "Difficulty: Veteran Hardcore") if is_veteran() else t("守城难度：标准守城 (推荐)", "Difficulty: Standard Siege"))
	b_diff.pressed.connect(func():
		difficulty = "standard" if is_veteran() else "veteran"
		b_diff.text = t("守城难度：老兵硬核 (高伤快攻)", "Difficulty: Veteran Hardcore") if is_veteran() else t("守城难度：标准守城 (推荐)", "Difficulty: Standard Siege")
		save_cfg()
		if on_changed.is_valid():
			on_changed.call()
	)
	parent.add_child(b_diff)

	# 7. Battlefield Scale Selector (Verified 48 / 64 / 80 tiers; applies on next battle / [R] restart)
	var b_scale := make_skyrim_button(t("战场规模：", "Battle Scale: ") + scale_label())
	b_scale.pressed.connect(func():
		cycle_battle_scale()
		b_scale.text = t("战场规模：", "Battle Scale: ") + scale_label()
		save_cfg()
		if on_changed.is_valid():
			on_changed.call()
	)
	parent.add_child(b_scale)

	# 8. Language Switcher (Chinese <-> English)
	if on_lang_changed.is_valid():
		var b_lang := make_skyrim_button(t("界面语言：简体中文 -> English", "Language: English -> 简体中文"))
		b_lang.pressed.connect(func():
			toggle_language()
			on_lang_changed.call()
		)
		parent.add_child(b_lang)

static func build_credits_text() -> String:
	return t(
		"《铁壁孤城 3D》(Iron Bastion 3D)  %s\n"
		+ "开发：Iron Bastion Studio\n\n"
		+ "【引擎与开源组件鸣谢】\n"
		+ "• Godot Engine 4.8 (MIT License)\n"
		+ "• Jolt Physics 3D (MIT License)\n"
		+ "• Blender 5.2 LTS & MPFB (CC0 / GPL 工具链导出资产)\n"
		+ "• 地形岩石与天空光照：Poly Haven (CC0 Public Domain)\n"
		+ "• 战场人声素材：HaelDB - Male Grunt/Yelling Sounds (CC0, OpenGameArt)\n"
		+ "• 界面字体：Noto Sans SC / 思源黑体 (SIL Open Font License 1.1)\n"
		+ "• 交响配乐、战斗拟音与双语战场口令：基于 MIT / Apache-2.0 开源模型离线制作并经母带混音处理\n\n"
		+ "【开发工具与 AI 资产披露】\n"
		+ "• 部分场景道具模型、纹章贴图、离线交响配乐、战斗音效与双语战场口令在开发阶段使用开源商用合规模型（MIT / Apache-2.0）离线预生成，并经 Blender / FFmpeg 人工筛选、清洗与精修；游戏运行期间不包含任何在线实时 AI 生成内容。",
		"IRON BASTION 3D  (%s)\n"
		+ "Developed by Iron Bastion Studio\n\n"
		+ "[Engine & Open-Source Attributions]\n"
		+ "• Godot Engine 4.8 (MIT License)\n"
		+ "• Jolt Physics 3D (MIT License)\n"
		+ "• Blender 5.2 LTS & MPFB (CC0 character base exports)\n"
		+ "• Rock Cliffs & HDRI Sky: Poly Haven (CC0 Public Domain)\n"
		+ "• Battle Vocalizations: HaelDB - Male Grunt/Yelling Sounds (CC0, OpenGameArt)\n"
		+ "• UI Font: Noto Sans SC (SIL Open Font License 1.1)\n"
		+ "• Soundtrack, Combat SFX & Bilingual Shouts: Pre-generated offline with MIT/Apache-2.0 open models & studio-mastered\n\n"
		+ "[Pre-Generated Asset Disclosure]\n"
		+ "• Select 3D battlefield props, heraldic textures, offline orchestral soundtrack, combat SFX, and bilingual commander voice lines were pre-generated during offline development using MIT/Apache-2.0 open-source tools and curated/refined manually in Blender & FFmpeg. No live/runtime AI generation is used."
	) % DEMO_VERSION
