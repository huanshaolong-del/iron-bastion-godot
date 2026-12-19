extends SceneTree
const OUT := "D:/AGY_Workspace/_runtime/iron_bastion_bench/nord52/combat"
var gym
func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	call_deferred("_run")
func step_for(n: int):
	for i in range(n): gym._process(1.0/60.0)
func snap(tag: String, yaw: float, dist: float, pitch := -0.10):
	gym.orbit_yaw = yaw
	gym.orbit_pitch = pitch
	gym.orbit_dist = dist
	gym._update_camera(0.2, false)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + "/" + tag + ".png")
	print("SNAP ", tag)
func _run():
	gym = load("res://scenes/character_gym.tscn").instantiate()
	root.add_child(gym)
	gym.set_process(false)
	gym.ui_panel.visible = false
	var s = gym.soldier
	gym._set_demo_action("idle")
	step_for(12)

	# 1. swing_a windup (0.17s) & impact (0.28s)
	s.motion.play_once("swing_a", 1.0)
	step_for(11)
	await snap("01_swing_a_windup", -0.35, 2.75)
	step_for(7)
	await snap("02_swing_a_impact", -0.35, 2.75)
	step_for(35)

	# 2. swing_b impact (backhand cross-slash)
	s.motion.play_once("swing_b", 1.0)
	step_for(18)
	await snap("03_swing_b_impact", -0.35, 2.75)
	step_for(35)

	# 3. chop_heavy apex (0.37s -> 22 frames) & slam (0.54s -> +11 frames)
	s.motion.play_once("chop_heavy", 1.0)
	step_for(22)
	await snap("04_chop_heavy_apex", -0.52, 2.85)
	step_for(12)
	await snap("05_chop_heavy_slam", -0.52, 2.85)
	step_for(35)

	# 4. bash slam (0.21s -> 13 frames)
	gym._set_demo_action("block_idle")
	step_for(18)
	s.motion.play_once("bash", 1.0)
	step_for(13)
	await snap("06_bash_slam", -0.62, 2.75)

	root.remove_child(gym)
	await process_frame
	gym.free()
	await process_frame
	quit(0)
