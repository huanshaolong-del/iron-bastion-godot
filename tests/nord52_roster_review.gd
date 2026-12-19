extends SceneTree

const OUT := "D:/AGY_Workspace/_runtime/iron_bastion_bench/nord52/roster_shots"
var gym
var bad := 0

func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	call_deferred("_run")

func check(ok: bool, title: String):
	print("ROSTER_CHECK ", title, " ", ok)
	if not ok:
		bad += 1

func step_for(n: int):
	for i in range(n):
		gym._process(1.0 / 60.0)

func snap(tag: String, yaw: float, dist: float, pitch := -0.08):
	gym.orbit_yaw = yaw
	gym.orbit_pitch = pitch
	gym.orbit_dist = dist
	gym._update_camera(0.2, false)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var ok = root.get_texture().get_image().save_png(OUT + "/" + tag + ".png") == OK
	check(ok, "shot_" + tag)

func _run():
	gym = load("res://scenes/character_gym.tscn").instantiate()
	root.add_child(gym)
	gym.set_process(false)
	seed(52026)
	gym.ui_panel.visible = false
	var s = gym.soldier

	# 1. Verify Option A polished Vanguard impact & overhead chop slam
	gym._set_demo_action("idle")
	step_for(12)
	s.motion.play_once("swing_a", 1.0)
	step_for(18)
	await snap("00_vanguard_swing_a_impact", -0.35, 2.75)
	step_for(35)
	s.motion.play_once("chop_heavy", 1.0)
	step_for(34)
	await snap("00_vanguard_chop_slam", -0.52, 2.85)
	step_for(35)

	# 2. Ranger (苍林游侠) — Face macro + Bow Full Draw + Fullbody
	s.load_skin("ranger")
	s.set_weapon_stance("bow")
	check(s.motion != null and s.motion.tree.active and s._blink >= 0, "ranger_ready")
	gym._set_demo_action("idle")
	step_for(25)
	await snap("01_ranger_face", 0.36, 0.88, 0.03)
	gym._set_demo_action("bow_aim")
	step_for(35)
	await snap("02_ranger_bow_full", 0.72, 2.55, -0.08)

	# 3. Raider (破盾狂战) — Face macro (indigo warpaint + blonde beard!) + Fullbody Sword/Shield + Heavy Chop Apex!
	s.load_skin("raider")
	s.set_weapon_stance("shield")
	check(s.motion != null and s.motion.tree.active and s._blink >= 0, "raider_ready")
	gym._set_demo_action("idle")
	step_for(25)
	await snap("03_raider_face", 0.36, 0.90, 0.03)
	await snap("04_raider_full", -0.44, 2.75, -0.10)
	s.motion.play_once("chop_heavy", 1.0)
	step_for(22)
	await snap("05_raider_chop_apex", -0.50, 2.80, -0.10)
	step_for(35)

	# 4. Captain (铁壁百夫长) — Face macro (silver hair + steel gorget!) + Fullbody Royal Dusk + Slash!
	s.load_skin("captain")
	s.set_weapon_stance("shield")
	check(s.motion != null and s.motion.tree.active and s._blink >= 0, "captain_ready")
	gym._set_demo_action("idle")
	step_for(25)
	await snap("06_captain_face", 0.36, 0.90, 0.03)
	await snap("07_captain_full", -0.42, 2.75, -0.10)
	gym._apply_lighting(2)
	await snap("08_captain_dusk", -0.44, 2.45, -0.08)

	# 5. Restore UI visible on Vanguard so we verify the updated 4-archetype UI panel cleanly
	gym._apply_lighting(0)
	s.load_skin("vanguard")
	s.set_weapon_stance("shield")
	gym._set_demo_action("idle")
	step_for(18)
	gym.ui_panel.visible = true
	await snap("09_gym_ui_roster", -0.45, 3.10, -0.10)

	root.remove_child(gym)
	await process_frame
	gym.free()
	await process_frame
	print("ROSTER_DONE failures=", bad)
	quit(bad)
