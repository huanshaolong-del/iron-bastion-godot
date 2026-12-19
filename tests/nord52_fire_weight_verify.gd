extends SceneTree

const OUT := "D:/AGY_Workspace/_runtime/iron_bastion_bench/nord52/fire_weight"
var gym
var bad := 0

func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	call_deferred("_run")

func check(ok: bool, title: String):
	print("FW_CHECK ", title, " ", ok)
	if not ok:
		bad += 1

func step_for(n: int):
	for i in range(n):
		gym._process(1.0 / 60.0)

func snap(tag: String, yaw: float, dist: float, pitch := -0.10):
	gym._set_cam_mode("orbit")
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

	# --- PART A: Side-3/4 Full-Body Weight-Shift & Grounded Leg IK Checks ---
	# Let resting settle
	s.load_skin("vanguard")
	s.set_weapon_stance("shield")
	gym._set_demo_action("idle")
	step_for(20)
	var rest_hips_y: float = s.skeleton.get_bone_global_pose(s.skeleton.find_bone("Hips")).origin.y

	# 1. swing_a (0.68s): windup peak at u=0.27 (~11 frames), impact at u=0.44 (~18 frames)
	s.motion.play_once("swing_a", 1.0)
	step_for(11)
	var swing_w_hips: Vector3 = s.skeleton.get_bone_global_pose(s.skeleton.find_bone("Hips")).origin
	await snap("01_swing_a_windup_side", -1.08, 2.95, -0.10)
	step_for(7) # total 18 frames (~0.30s -> u=0.44)
	var swing_i_hips: Vector3 = s.skeleton.get_bone_global_pose(s.skeleton.find_bone("Hips")).origin
	print("WEIGHT_SWING_A rest_y=%.3f windup=(%.3f,%.3f,%.3f) impact=(%.3f,%.3f,%.3f)" % [
		rest_hips_y, swing_w_hips.x, swing_w_hips.y, swing_w_hips.z,
		swing_i_hips.x, swing_i_hips.y, swing_i_hips.z
	])
	check(swing_i_hips.z - swing_w_hips.z > 0.10, "swing_a_forward_lunge")
	check(rest_hips_y - swing_i_hips.y > 0.04, "swing_a_hips_drop")
	await snap("02_swing_a_impact_side", -1.08, 2.95, -0.10)
	step_for(35)

	# 2. chop_heavy (0.94s): apex at u=0.43 (~24 frames), slam at u=0.58 (~33 frames)
	s.motion.play_once("chop_heavy", 1.0)
	step_for(24)
	var chop_a_hips: Vector3 = s.skeleton.get_bone_global_pose(s.skeleton.find_bone("Hips")).origin
	await snap("03_chop_heavy_apex_side", -1.12, 3.00, -0.10)
	step_for(9) # total 33 frames (~0.55s -> u=0.585)
	var chop_s_hips: Vector3 = s.skeleton.get_bone_global_pose(s.skeleton.find_bone("Hips")).origin
	print("WEIGHT_CHOP rest_y=%.3f apex=(%.3f,%.3f,%.3f) slam=(%.3f,%.3f,%.3f)" % [
		rest_hips_y, chop_a_hips.x, chop_a_hips.y, chop_a_hips.z,
		chop_s_hips.x, chop_s_hips.y, chop_s_hips.z
	])
	check(chop_s_hips.z - chop_a_hips.z > 0.18, "chop_heavy_forward_lunge")
	check(rest_hips_y - chop_s_hips.y > 0.08, "chop_heavy_hips_drop")
	await snap("04_chop_heavy_slam_side", -1.12, 3.00, -0.10)
	step_for(40)

	# 3. bash (0.52s): lunge peak at u=0.42 (~13 frames)
	s.raising_shield = true
	step_for(12)
	s.motion.play_once("bash", 1.0)
	step_for(13)
	var bash_hips: Vector3 = s.skeleton.get_bone_global_pose(s.skeleton.find_bone("Hips")).origin
	print("WEIGHT_BASH rest_y=%.3f lunge=(%.3f,%.3f,%.3f)" % [rest_hips_y, bash_hips.x, bash_hips.y, bash_hips.z])
	check(bash_hips.z > 0.08, "bash_forward_lunge")
	await snap("05_bash_lunge_side", -1.12, 2.95, -0.10)
	s.raising_shield = false
	step_for(30)

	# Verify moving slash keeps legs running (filter_enabled == true)
	gym._set_demo_action("run_open")
	step_for(12)
	s.trigger_slash(false)
	step_for(6)
	check(s.motion._burst_node.filter_enabled == true, "moving_slash_uses_upper_mask")
	gym._set_demo_action("idle")
	step_for(25)

	# --- PART B: Fire Arrow Launch, Flight Wake, Dummy Burn, Soldier Body Burn & Shield Block ---
	# 4. Ranger fires a player fire arrow at the Practice Target Dummy (0, 0, 6.2)!
	s.load_skin("ranger")
	s.set_weapon_stance("bow")
	s.facing_yaw = 0.0
	s.rotation.y = 0.0
	gym._set_demo_action("bow_aim")
	step_for(20)
	var hp_dummy_before: float = gym.dummy_hp
	gym._launch_player_arrow(0.95, true)
	step_for(3) # mid-flight shot toward dummy
	# Frame side view showing archer, flying blazing fire arrow + spark wake, and bullseye dummy ahead!
	gym.cam.look_at_from_position(Vector3(4.8, 1.85, 2.7), Vector3(0.0, 1.32, 2.7), Vector3.UP)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var ok_mid = root.get_texture().get_image().save_png(OUT + "/06a_fire_arrow_flight.png") == OK
	check(ok_mid, "shot_06a_fire_arrow_flight")

	step_for(30) # arrow impacts dummy, ignites dummy, burns for ~0.5s
	print("DUMMY_FIRE hp_before=%.1f hp_after=%.1f burn_timer=%.2f stuck=%d" % [
		hp_dummy_before, gym.dummy_hp, gym.dummy_burn_timer, gym.dummy_arrows.size()
	])
	check(gym.dummy_hp < hp_dummy_before - 40.0, "dummy_took_arrow_and_fire_dmg")
	check(gym.dummy_burn_timer > 3.5, "dummy_ignited")
	# Step 1 more second to confirm burning DoT keeps ticking!
	var hp_dummy_mid: float = gym.dummy_hp
	step_for(60)
	print("DUMMY_DOT hp_mid=%.1f hp_after_1s=%.1f" % [hp_dummy_mid, gym.dummy_hp])
	check(gym.dummy_hp < hp_dummy_mid - 5.0, "dummy_burn_dot_ticks")
	# Shoot camera at burning bullseye dummy (front-3/4 view showing bullseye + stuck fire arrow + flames!)
	gym.cam.look_at_from_position(Vector3(1.55, 1.62, 4.15), Vector3(0.0, 1.28, 6.2), Vector3.UP)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var ok_dum = root.get_texture().get_image().save_png(OUT + "/06b_burning_dummy.png") == OK
	check(ok_dum, "shot_06b_burning_dummy")

	# 5. Unguarded Vanguard hit by Fire Volley -> Fireball burst + Body Flames + Burning DoT!
	gym.clear_show()
	s.reset_full()
	s.load_skin("vanguard")
	s.set_weapon_stance("sword_only")
	gym._set_demo_action("idle")
	gym._apply_lighting(2) # Dusk firelight so flames look dramatic!
	step_for(10)
	var hp_before_burn: float = s.hp
	gym.fire_incendiary_volley_test()
	step_for(22) # Arrows impact & explode in fire!
	var hp_after_impact: float = s.hp
	print("BODY_FIRE hp_before=%.1f hp_impact=%.1f burn_timer=%.2f body_arrows=%d" % [
		hp_before_burn, hp_after_impact, s.burn_timer, s.stuck_body_arrows.size()
	])
	check(hp_after_impact < hp_before_burn - 30.0, "body_fire_impact_dmg")
	check(s.burn_timer > 3.5, "soldier_ignited")
	await snap("07_fire_volley_body_burn", -0.42, 2.75, -0.08)
	# Step 1.2s to verify Burning DoT damages soldier HP!
	step_for(72)
	print("BODY_DOT hp_impact=%.1f hp_after_dot=%.1f" % [hp_after_impact, s.hp])
	check(s.hp < hp_after_impact - 8.0, "soldier_burn_dot_ticks")

	# 6. Guarding Vanguard hit by Fire Volley -> Flaming arrows stuck in shield + 1P flame sync!
	gym.clear_show()
	s.reset_full()
	gym._apply_lighting(0)
	s.set_weapon_stance("shield")
	gym._set_demo_action("block_idle")
	step_for(38)
	await process_frame
	await process_frame
	var sh_before: float = s.shield_hp
	var hp_sh_before: float = s.hp
	gym.fire_incendiary_volley_test()
	step_for(36)
	print("SHIELD_FIRE hp_delta=%.1f shield_delta=%.1f stuck_shield=%d burn_timer=%.2f" % [
		hp_sh_before - s.hp, sh_before - s.shield_hp, s.stuck_shield_arrows.size(), s.burn_timer
	])
	check(s.stuck_shield_arrows.size() >= 1, "shield_caught_fire_arrows")
	check(hp_sh_before - s.hp < 50.0, "shield_mitigated_fire_volley")
	await snap("08a_fire_volley_shield_3p", -0.45, 2.45, -0.06)

	# Check 1P view with flaming arrows synced onto FP shield!
	gym._set_cam_mode("fp")
	gym.fp_yaw = PI
	gym.fp_pitch = -0.04
	step_for(14)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var ok_fp = root.get_texture().get_image().save_png(OUT + "/08b_fire_volley_shield_1p.png") == OK
	check(ok_fp, "shot_08b_fire_volley_shield_1p")

	root.remove_child(gym)
	await process_frame
	gym.free()
	await process_frame
	print("FW_DONE failures=", bad)
	quit(bad)
