extends SceneTree

const OUT := "D:/AGY_Workspace/_runtime/iron_bastion_bench/nord52/hand_audit"
var gym

func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	call_deferred("_run")

func step_for(n: int):
	for i in range(n):
		gym._process(1.0 / 60.0)

func save_shot(tag: String):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + "/" + tag + ".png")

func _run():
	gym = load("res://scenes/character_gym.tscn").instantiate()
	root.add_child(gym)
	gym.set_process(false)
	seed(52026)
	gym.ui_panel.visible = false
	var s = gym.soldier

	# 1. 1P Shield + Sword (raised block & idle)
	gym._set_cam_mode("fp")
	gym.fp_yaw = PI
	gym.fp_pitch = -0.05
	s.set_weapon_stance("shield")
	gym._set_demo_action("idle")
	step_for(20)
	await save_shot("01_fp_shield_idle")

	s.raising_shield = true
	step_for(25)
	await save_shot("02_fp_shield_block")
	s.raising_shield = false

	# 2. 1P Bow + Fire Arrow (idle & full draw!)
	s.set_weapon_stance("bow")
	gym._set_demo_action("idle")
	step_for(20)
	await save_shot("03_fp_bow_idle")

	s.set_bow_draw(true, 1.0)
	step_for(28)
	await save_shot("04_fp_bow_fulldraw")

	# 3. 3P Close-up of Hands holding Bow & Arrow!
	gym._set_cam_mode("orbit")
	s.set_weapon_stance("bow")
	s.set_bow_draw(true, 1.0)
	step_for(25)
	# Frame tight on left bow-hand & right string-hand!
	gym.cam.look_at_from_position(Vector3(0.68, 1.56, 0.95), Vector3(-0.02, 1.46, 0.34), Vector3.UP)
	await save_shot("05_3p_bow_hands_macro")

	# 4. 3P Close-up of Hands holding Sword & Shield!
	s.set_weapon_stance("shield")
	gym._set_demo_action("idle")
	step_for(25)
	gym.cam.look_at_from_position(Vector3(-0.62, 1.24, 0.95), Vector3(-0.18, 1.08, 0.25), Vector3.UP)
	await save_shot("06_3p_sword_hand_macro")

	gym.cam.look_at_from_position(Vector3(0.76, 1.28, -0.58), Vector3(0.28, 1.15, 0.25), Vector3.UP)
	await save_shot("07_3p_shield_hand_macro")

	root.remove_child(gym)
	await process_frame
	gym.free()
	await process_frame
	print("HAND_AUDIT_DONE")
	quit(0)
