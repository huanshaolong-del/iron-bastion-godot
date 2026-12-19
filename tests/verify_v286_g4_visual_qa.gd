extends SceneTree

const OUT_DIR := "D:/AGY_Workspace/03_草稿与临时产出/v286_visual_qa"

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	call_deferred("_run")

func _save_vp(fname: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var path := OUT_DIR + "/" + fname
	var err := img.save_png(path)
	print("SHOT %s err=%d size=%dx%d" % [fname, err, img.get_width(), img.get_height()])

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _run() -> void:
	var fails := 0

	# 1. Verify Main Menu + AudioManager banks (BGM + SFX + Bilingual Commander Voices)
	var menu_ps := load("res://scenes/nord_menu.tscn") as PackedScene
	var menu := menu_ps.instantiate()
	root.add_child(menu)
	await _wait_frames(18)

	var am := menu.get("audio") as AudioManager
	if am == null:
		am = menu.find_child("AudioManager", true, false) as AudioManager
	if am == null:
		for ch in menu.get_children():
			if ch is AudioManager:
				am = ch
				break
	if am != null:
		var bgm_ok: bool = am.bgm_streams.size() == 4
		var sfx_ok: bool = am.streams.has("arrow_storm_whoosh") and am.streams.has("oil_pour_roar") and (am.streams["sword_swing"] as Array).size() == 4
		var zh_cnt: int = (am.commander_streams.get("zh", {}) as Dictionary).size()
		var en_cnt: int = (am.commander_streams.get("en", {}) as Dictionary).size()
		print("AUDIO_AUDIT bgm=%d/4 sfx_new=%s cmd_zh=%d/12 cmd_en=%d/12" % [am.bgm_streams.size(), str(sfx_ok), zh_cnt, en_cnt])
		if not bgm_ok or not sfx_ok or zh_cnt != 12 or en_cnt != 12:
			fails += 1
		# Exercise both languages cleanly
		GameSettings.language = "zh"
		am.play_commander("cmd_volley", 0, true)
		await _wait_frames(4)
		GameSettings.language = "en"
		am.play_commander("cmd_oil", 0, true)
		await _wait_frames(4)
		GameSettings.language = "zh"
	else:
		print("AUDIO_AUDIT WARN: AudioManager not found on menu")

	await _save_vp("01_main_menu.png")
	menu.queue_free()
	await _wait_frames(6)

	# 2. Verify CharacterGym with new G4 Hero Straw Dummy
	var gym_ps := load("res://scenes/character_gym.tscn") as PackedScene
	var gym := gym_ps.instantiate()
	root.add_child(gym)
	await _wait_frames(18)
	var gcam := Camera3D.new()
	gcam.fov = 52.0
	gym.add_child(gcam)
	gcam.current = true
	gcam.look_at_from_position(Vector3(1.15, 1.48, 3.15), Vector3(0.0, 1.15, 6.2), Vector3.UP)
	await _wait_frames(8)
	await _save_vp("02_gym_dummy_hero.png")
	gym.queue_free()
	await _wait_frames(6)

	# 3. Verify Siege Wall Facilities (Oil Cauldron + Arrow Barrel + Upper Gatehouse Crest) & Exterior Camp
	var siege_ps := load("res://scenes/nord_siege.tscn") as PackedScene
	var siege := siege_ps.instantiate()
	root.add_child(siege)
	await _wait_frames(22)

	var scam := Camera3D.new()
	scam.fov = 56.0
	siege.add_child(scam)
	scam.current = true

	# Shot 3: Rampart walkway direct close-up showing Boiling Oil Cauldron (2.45, 9.5, -0.30) & Arrow Barrel (4.5, 9.5, -2.95)!
	scam.look_at_from_position(Vector3(4.9, 11.2, -1.6), Vector3(2.3, 10.0, -0.45), Vector3.UP)
	await _wait_frames(8)
	await _save_vp("03_wall_facilities.png")

	# Shot 4: Exterior Gatehouse Arch Direwolf Stone Crest + Upper Hall Crest
	scam.look_at_from_position(Vector3(5.2, 8.8, 12.8), Vector3(0.0, 8.6, -1.0), Vector3.UP)
	await _wait_frames(8)
	await _save_vp("04_outer_gate_crest.png")

	# Shot 5: Valley Siege Camp showing new G4 Tents, Crimson Pavises & Timber Stakes
	scam.look_at_from_position(Vector3(-3.5, 6.8, 13.5), Vector3(-13.5, 1.8, 30.0), Vector3.UP)
	await _wait_frames(8)
	await _save_vp("05_valley_siege_camp.png")

	# Shot 6: Inner Courtyard Keep Portal Direwolf Crest & Royal Banner
	scam.look_at_from_position(Vector3(6.5, 4.8, -6.5), Vector3(0.0, 6.2, -17.5), Vector3.UP)
	await _wait_frames(8)
	await _save_vp("06_inner_keep_crest.png")

	siege.queue_free()
	await _wait_frames(4)
	print("V286_G4_VISUAL_QA_DONE fails=%d" % fails)
	quit(fails)
