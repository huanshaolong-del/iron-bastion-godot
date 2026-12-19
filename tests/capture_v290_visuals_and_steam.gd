extends SceneTree

const QA_DIR := "D:/AGY_Workspace/03_草稿与临时产出/v290_visual_qa"
const STEAM_DIR := "D:/Games/IronBastion3D/Steam_Store_Kit/screenshots"

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(QA_DIR)
	DirAccess.make_dir_recursive_absolute(STEAM_DIR)
	call_deferred("_run")

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _save_vp(full_path: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var err := img.save_png(full_path)
	print("CAPTURED %s err=%d %dx%d" % [full_path.get_file(), err, img.get_width(), img.get_height()])

func _run() -> void:
	GameSettings.ensure_initialized()
	var prev_lang := GameSettings.language

	# 1. Official English Main Menu (1920x1080)
	GameSettings.language = "en"
	var menu_ps := load("res://scenes/nord_menu.tscn") as PackedScene
	var menu := menu_ps.instantiate()
	root.add_child(menu)
	await _wait_frames(8)
	if menu.has_method("_rebuild_menu_ui"):
		GameSettings.language = "en"
		menu._rebuild_menu_ui()
	await _wait_frames(18)
	await _save_vp(STEAM_DIR + "/05_steam_english_main_menu.png")
	menu.queue_free()
	await _wait_frames(6)

	# 2. CharacterGym Courtyard Remaster QA (new Stone Braziers, Weapon Racks, PBR Dummy, Wool/Steel Soldier)
	GameSettings.language = "zh"
	var gym_ps := load("res://scenes/character_gym.tscn") as PackedScene
	var gym := gym_ps.instantiate()
	root.add_child(gym)
	await _wait_frames(20)
	var gcam := Camera3D.new()
	gcam.fov = 56.0
	gym.add_child(gcam)
	gcam.current = true
	gcam.look_at_from_position(Vector3(3.8, 2.5, 4.4), Vector3(-2.4, 1.35, -3.5), Vector3.UP)
	await _wait_frames(10)
	await _save_vp(QA_DIR + "/qa_03_gym_courtyard_remaster.png")
	gym.queue_free()
	await _wait_frames(6)

	# 3. Live 64-Unit Siege Remaster QA + Steam Store 1080p Shots 01..04
	GameSettings.language = "en"
	GameSettings.battle_scale = 64
	GameSettings.custom_army_enabled = false
	var siege_ps := load("res://scenes/nord_siege.tscn") as PackedScene
	var siege := siege_ps.instantiate()
	root.add_child(siege)
	await _wait_frames(35)

	var dir = siege.get("director")
	var player = siege.get("player")

	# Trigger massive flaming arrow volley so the sky erupts with fire arcs!
	if dir != null:
		dir.trigger_all_wall_volley()
	await _wait_frames(45)

	var scam := Camera3D.new()
	scam.fov = 56.0
	siege.add_child(scam)
	scam.current = true

	# Pure Cinema No-HUD Steam Shot 01 & Valley Panorama QA!
	siege.toggle_cinema_hud(1)

	# Steam 01: Epic Breach + Flaming Arrow Volley + New Pine Forest & Campfires (pure cinema no-UI!)
	scam.look_at_from_position(Vector3(16.5, 14.5, 16.5), Vector3(-1.0, 9.2, -1.5), Vector3.UP)
	await _wait_frames(8)
	await _save_vp(STEAM_DIR + "/01_steam_epic_breach_volley.png")

	# QA 01: Valley Pine Forest, Dark Ironclad 320-Man Host, Roaring Campfires, Supply Carts, Tents & Pavises
	scam.look_at_from_position(Vector3(-3.0, 7.6, 12.5), Vector3(-12.0, 2.2, 34.0), Vector3.UP)
	await _wait_frames(8)
	await _save_vp(QA_DIR + "/qa_01_valley_forest_and_camp.png")

	# QA 02: Close-up of Battlement Defenders (refined Navy Wool Cloaks + Nordic Steel) + Medkit Chest (-7.0, 9.5, -2.75)
	scam.look_at_from_position(Vector3(-4.2, 11.4, -0.5), Vector3(-7.0, 10.1, -2.75), Vector3.UP)
	await _wait_frames(8)
	await _save_vp(QA_DIR + "/qa_02_wall_soldiers_and_medkit.png")

	# Steam 02: Visceral Battlement Melee Clash under Direwolf Stone Crest (with clean HUD!)
	siege.toggle_cinema_hud(0)
	scam.look_at_from_position(Vector3(-5.8, 11.7, 2.4), Vector3(0.4, 10.7, -1.6), Vector3.UP)
	await _wait_frames(8)
	await _save_vp(STEAM_DIR + "/02_steam_battlement_melee.png")

	# Steam 03: First-Person True-Hands Flaming Warbow Full-Draw overlooking Valley (clear rampart gap between shieldwall & archers!)
	scam.current = false
	if player != null:
		player.set_cam_mode("fp")
		if player.soldier.weapon_stance != "bow":
			player.toggle_weapon()
		player.fire_arrows_on = true
		player.global_position = Vector3(5.6, WorldBuilder.WALL_HEIGHT + 0.80, 0.16)
		player.yaw = PI - 0.12
		player.pitch = -0.18
		await _wait_frames(22)
		player.bow_action.press_draw(player.arrows_left)
		if dir != null:
			dir.volley_cd = 0.0
			dir.trigger_all_wall_volley()
		await _wait_frames(42)
	await _save_vp(STEAM_DIR + "/03_steam_first_person_bow.png")

	# Steam 04 & QA 04: Inner Courtyard Keep Last Stand (inside open courtyard — Stone Braziers, Weapon Racks, Direwolf Crest, Royal Banner!)
	if dir != null:
		dir.start_inner_courtyard_stand()
	await _wait_frames(42)
	scam.current = true
	siege.toggle_cinema_hud(1)
	scam.look_at_from_position(Vector3(5.6, 3.6, -6.6), Vector3(-0.3, 2.5, -13.0), Vector3.UP)
	await _wait_frames(8)
	await _save_vp(QA_DIR + "/qa_04_inner_keep_remaster.png")
	siege.toggle_cinema_hud(0)
	await _wait_frames(6)
	await _save_vp(STEAM_DIR + "/04_steam_inner_keep_last_stand.png")

	GameSettings.language = prev_lang
	siege.queue_free()
	await _wait_frames(4)
	print("V290_VISUAL_CAPTURE_DONE")
	quit(0)
