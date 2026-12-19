extends SceneTree

const OUT := "D:/AGY_Workspace/_runtime/iron_bastion_bench/nord52/r6_verify"
var gym
var bad := 0

func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	call_deferred("_run")

func check(ok: bool, title: String):
	print("R6_CHECK ", title, " ", ok)
	if not ok:
		bad += 1

func step_for(n: int):
	for i in range(n):
		gym._process(1.0 / 60.0)

func snap(tag: String):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var ok = root.get_texture().get_image().save_png(OUT + "/" + tag + ".png") == OK
	check(ok, "shot_" + tag)

func _run():
	var t0 := Time.get_ticks_usec()
	gym = load("res://scenes/character_gym.tscn").instantiate()
	root.add_child(gym)
	var load_ms := (Time.get_ticks_usec() - t0) * 0.001
	print("R6_COLD_LOAD_MS %.2f" % load_ms)
	check(load_ms < 5000.0, "cold_load_under_5s")

	gym.set_process(false)
	seed(52026)
	gym.ui_panel.visible = false
	var s = gym.soldier

	# 1. Verify Sculpted NordWeapons loaded in BOTH 1P & 3P (no legacy 20-poly placeholder!)
	check(gym.fp_rig.sword_node.find_child("Sword_Brass", true, false) != null, "fp_sculpted_sword_brass")
	check(gym.fp_rig.sword_node.find_child("Sword_Steel", true, false) != null, "fp_sculpted_sword_steel")
	check(s.sword_node.find_child("Sword_Brass", true, false) != null, "tp_sculpted_sword_brass")
	check(gym.fp_rig.bow_node.nocked_arrow.find_child("Arrow_Head", true, false) != null, "fp_sculpted_arrow_head")
	check(s.soldier_bow.nocked_arrow.find_child("Arrow_Fletch", true, false) != null, "tp_sculpted_arrow_fletch")

	# 2. 1P Manual Combat + Skyrim Diamond Reticle + Target Dummy ahead!
	gym._set_cam_mode("fp")
	gym._set_demo_action("manual")
	s.set_weapon_stance("shield")
	s.feet_pos = Vector3(0.0, 0.0, 4.15)
	gym.fp_yaw = PI
	gym.fp_pitch = -0.08
	step_for(20)
	check(gym.reticle_ctl.visible == true, "reticle_visible_in_fp_manual")
	await snap("01_r6_fp_sword_closeup_reticle")

	# 3. Real 1P Melee Hit Detection via Unified CombatAction (Light Slash -> Heavy Chop -> Shield Bash)!
	var hp0: float = gym.dummy_hp
	var sp1: Dictionary = gym.combat_action.start("slash_1")
	s.trigger_action_clip(String(sp1["tp_clip"]), float(sp1["tp_rate"]))
	gym.fp_rig.sync_external_action(gym.combat_action.fp_clip, 0.0, true)
	step_for(12)
	print("R6_MELEE_LIGHT hp0=%.1f hp1=%.1f wobble=%.3f hitmarker=%.2f" % [hp0, gym.dummy_hp, gym._dummy_wobble.length(), gym._hitmarker_t])
	check(is_equal_approx(gym.dummy_hp, 168.0), "melee_light_dmg_32")
	check(gym._dummy_wobble.length() > 0.015 or gym._dummy_wobble_vel.length() > 0.5, "dummy_recoils_on_slash")
	check(gym._hitmarker_t > 0.05, "hitmarker_flashes_on_slash")
	check(gym.dummy_hp_panel.visible == true, "target_hp_bar_visible")

	# Heavy chop impact screenshot!
	step_for(18)
	var sp2: Dictionary = gym.combat_action.start("heavy")
	s.trigger_action_clip(String(sp2["tp_clip"]), float(sp2["tp_rate"]))
	gym.fp_rig.sync_external_action(gym.combat_action.fp_clip, 0.0, true)
	step_for(21)
	print("R6_MELEE_HEAVY hp2=%.1f hitstop=%.3f shake=%.3f" % [gym.dummy_hp, gym._hitstop_t, gym._cam_shake])
	check(is_equal_approx(gym.dummy_hp, 110.0), "melee_heavy_dmg_58")
	await snap("02_r6_fp_melee_hit_impact")

	# Shield bash!
	step_for(24)
	s.raising_shield = true
	var sp3: Dictionary = gym.combat_action.start("bash")
	s.trigger_action_clip(String(sp3["tp_clip"]), float(sp3["tp_rate"]))
	gym.fp_rig.sync_external_action(gym.combat_action.fp_clip, 0.0, true)
	step_for(10)
	print("R6_MELEE_BASH hp3=%.1f" % gym.dummy_hp)
	check(is_equal_approx(gym.dummy_hp, 92.0), "melee_bash_dmg_18")
	s.raising_shield = false

	# 4. 1P Bow + Sculpted Barbed Broadhead Feathered Fire Arrow + Converging Skyrim Crosshair!
	gym.clear_show()
	s.feet_pos = Vector3(0.0, 0.0, 1.8)
	s.set_weapon_stance("bow")
	s.set_bow_draw(true, 0.92)
	gym.fp_yaw = PI
	gym.fp_pitch = -0.06
	step_for(28)
	await snap("03_r6_fp_bow_new_arrow_reticle")

	# 5. 3P Close-up of Sculpted Nordic Steel Sword + Upgraded Teardrop-Flame Courtyard Brazier!
	gym.clear_show()
	s.feet_pos = Vector3(0.0, 0.0, 0.0)
	s.facing_yaw = 0.0
	s.rotation.y = 0.0
	s.set_weapon_stance("shield")
	gym._set_cam_mode("orbit")
	gym._set_demo_action("idle")
	gym._apply_lighting(2) # Dusk so brazier teardrop flames & steel fuller glint shine!
	step_for(25)
	gym.cam.look_at_from_position(Vector3(-0.78, 1.25, 1.35), Vector3(-0.18, 1.05, 0.15), Vector3.UP)
	await snap("04_r6_3p_sword_and_brazier")

	# 6. Courtyard Brazier Close-up (confirm teardrop fire_flame.gdshader + hammered iron basket)
	gym.cam.look_at_from_position(Vector3(3.6, 1.65, 3.6), Vector3(6.6, 1.35, 6.6), Vector3.UP)
	await snap("05_r6_brazier_flame_closeup")

	root.remove_child(gym)
	await process_frame
	gym.free()
	await process_frame
	print("R6_DONE failures=", bad)
	quit(bad)
