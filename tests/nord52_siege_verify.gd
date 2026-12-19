extends SceneTree

const OUT := "D:/AGY_Workspace/_runtime/iron_bastion_bench/nord52/siege"
var siege
var bad := 0

func _initialize():
	DirAccess.make_dir_recursive_absolute(OUT)
	call_deferred("_run")

func check(ok: bool, title: String):
	print("SIEGE_CHECK ", title, " ", ok)
	if not ok:
		bad += 1

func step_for(n: int, player_input := Vector2.ZERO):
	for i in range(n):
		siege.step_simulation(1.0 / 60.0, player_input)

func snap(tag: String):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var ok = root.get_texture().get_image().save_png(OUT + "/" + tag + ".png") == OK
	check(ok, "shot_" + tag)

func _path_max_y(nmap: RID, a: Vector3, b: Vector3) -> Dictionary:
	var p := NavigationServer3D.map_get_path(nmap, a, b, true)
	var max_y := -99.0
	for v in p:
		max_y = maxf(max_y, v.y)
	var end_dist := p[p.size() - 1].distance_to(b) if p.size() > 0 else 999.0
	return {"pts": p.size(), "end_dist": end_dist, "max_y": max_y}

func _run():
	# 0. Verify Live 3D Skyrim Main Menu (scenes/nord_menu.tscn) + GameSettings + InputMap!
	var menu = load("res://scenes/nord_menu.tscn").instantiate()
	root.add_child(menu)
	menu.set_process(false)
	for i in range(18):
		menu._process(1.0 / 60.0)
	check(InputMap.has_action("siege_forward") and InputMap.has_action("siege_pause") and InputMap.has_action("siege_interact") and InputMap.has_action("siege_cmd_courtyard"), "input_map_registered")
	await snap("00_nord_menu_3d")
	root.remove_child(menu)
	await process_frame
	menu.free()
	await process_frame

	# 1. Load Modular Castle-Wall Siege Scene (scenes/nord_siege.tscn — Route C v2.2.0 Bedrock!)
	var t0 := Time.get_ticks_usec()
	siege = load("res://scenes/nord_siege.tscn").instantiate()
	root.add_child(siege)
	var load_ms := (Time.get_ticks_usec() - t0) * 0.001
	print("SIEGE_COLD_LOAD_MS %.2f" % load_ms)
	check(load_ms < 8000.0, "cold_load_under_8s")

	siege.set_physics_process(false)
	seed(52026)

	var p: SiegePlayer = siege.player
	var d: SiegeDirector = siege.director
	var nav: WorldNavigation = siege.world_nav

	# Wait for NavigationServer3D async map build (takes ~2-4 physics frames)
	var nav_iter := await nav.wait_for_sync(0, 20)
	var nmap := nav.get_map_rid()
	var poly_cnt := nav.nav_mesh.get_polygon_count()
	print("SIEGE_NAVMESH polys=%d bake_ms=%.1f iter=%d" % [poly_cnt, nav.last_bake_ms, nav_iter])
	check(poly_cnt >= 300 and nav.last_bake_ms < 150.0, "universal_navmesh_baked_fast")
	check(p is CharacterBody3D, "player_is_character_body_3d")
	check(d.units.size() > 0 and d.units[0] is CharacterBody3D and d.units[0].nav_agent is NavigationAgent3D, "units_are_character_body_plus_nav_agent")
	check(d.count_alive("defender") >= 10, "garrison_10_defenders_spawned")
	check(d.count_alive("attacker") >= 6, "opening_attackers_spawned")
	check(p.global_position.y > 9.0, "player_on_castle_wall")
	check(p.soldier.anim_player.has_animation("climb_ladder"), "climb_ladder_clip_present")
	check(siege.wall_flames.size() == 6, "wall_teardrop_braziers_6")

	# 1B. Verify Universal 3D NavMesh Connectivity (Closed Gate!)
	var r_lad := _path_max_y(nmap, Vector3(2.0, 0.2, 22.0), Vector3(0.0, 9.6, -2.0))
	var r_st := _path_max_y(nmap, Vector3(0.0, 9.6, -2.0), Vector3(0.0, 0.2, -16.0))
	var r_tw := _path_max_y(nmap, Vector3(18.0, 9.6, -2.0), Vector3(31.5, 12.3, -1.5))
	var r_gclosed := _path_max_y(nmap, Vector3(3.5, 0.2, 12.0), Vector3(0.0, 0.2, -14.0))
	check(int(r_lad["pts"]) > 0 and float(r_lad["end_dist"]) < 0.8, "navmesh_valley_to_wall_connected")
	check(int(r_st["pts"]) > 0 and float(r_st["end_dist"]) < 0.8, "navmesh_wall_to_courtyard_stairs")
	check(int(r_tw["pts"]) > 0 and float(r_tw["max_y"]) >= 12.0, "navmesh_wall_to_watchtower_ramp")
	check(int(r_gclosed["pts"]) > 0 and float(r_gclosed["max_y"]) > 9.0, "navmesh_closed_gate_routes_over_wall")

	# 1C. Verify Genuine Jolt Physics Static World Colliders (Closed Gate + Steep Downward Archery Over Parapet!)
	var closed_gate_ray := WorldNavigation.raycast_world(siege.get_world_3d(), Vector3(0.0, 1.5, 1.5), Vector3(0.0, 1.5, -3.5))
	check(not closed_gate_ray.is_empty(), "jolt_closed_gate_blocks_arrows")

	# Opening Hero Vista + Oak Arrow Barrel + Oil Cauldron!
	step_for(12)
	await snap("13_v23_opening_vista_and_barrels")

	# Verify steep downward archery from open battlement embrasure (x=9.2) clears waist-height parapet in BOTH 1P & 3P!
	p.teleport_to(Vector3(9.2, WorldBuilder.WALL_HEIGHT + 0.04, -0.55))
	p.yaw = PI
	p.pitch = -0.68
	step_for(4)
	var d1 := p.get_aim_forward()
	var o1 := p.cam.global_position + d1 * 0.44 + p.cam.global_transform.basis * Vector3(0.05, -0.02, 0.0)
	var r1 := WorldNavigation.raycast_world(siege.get_world_3d(), o1, o1 + d1 * 4.0)
	check(r1.is_empty(), "p0_1p_steep_archery_clears_parapet")
	var o3 := p.global_position + Vector3(0.0, 1.62, 0.0) + d1 * 0.72
	var r3 := WorldNavigation.raycast_world(siege.get_world_3d(), o3, o3 + d1 * 4.0)
	check(r3.is_empty(), "p0_3p_steep_archery_clears_parapet")

	# Verify Crisp Skyrim Arrow Ballistics (flatter trajectory: gravity<=8.0 & 25m drop < 0.65m!),
	# Skyrim 1P Bow Draw/Cancel/Release-Nock Animation, AND Mouse-Wheel 1P <-> 3P Switching!
	check(SiegeArrows.GRAVITY <= 8.0, "v231_light_arrow_gravity")
	var t_25m := 25.0 / 76.0
	var net_drop_25m := 0.5 * SiegeArrows.GRAVITY * t_25m * t_25m - 0.42 * t_25m
	print("SIEGE_ARROW_DROP_25M %.3fm (gravity=%.1f)" % [net_drop_25m, SiegeArrows.GRAVITY])
	check(net_drop_25m < 0.55, "v231_flat_arrow_arc_at_25m")

	# Mouse-wheel 1P -> 3P -> zoom out -> zoom in -> 1P!
	p.set_cam_mode("fp")
	var wh_dn := InputEventMouseButton.new()
	wh_dn.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wh_dn.pressed = true
	var wh_up := InputEventMouseButton.new()
	wh_up.button_index = MOUSE_BUTTON_WHEEL_UP
	wh_up.pressed = true
	p.handle_input(wh_dn)
	check(p.cam_mode == "tp", "v231_wheel_down_switches_fp_to_tp")
	p.handle_input(wh_dn)
	check(p.tp_dist > 2.6, "v231_wheel_down_zooms_out_tp")
	p.handle_input(wh_up)
	p.handle_input(wh_up)
	check(p.cam_mode == "fp", "v231_wheel_up_switches_tp_to_fp")

	# 1P Skyrim Bow Full Draw + Right-Click Cancel + Crisp Release & Quiver Nock visual shots overlooking siege valley!
	p.set_cam_mode("fp")
	p.soldier.set_weapon_stance("bow")
	p.reset_bow_ready()
	p.teleport_to(Vector3(1.2, WorldBuilder.WALL_HEIGHT + 0.04, -0.85))
	p.yaw = PI
	p.pitch = -0.22
	p._handle_primary_press()
	step_for(45)
	await snap("17_v231_1p_skyrim_bow_draw")
	# Test Right-Click cancel bow draw without consuming an arrow!
	var arr_before_cancel := p.arrows_left
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	rmb.pressed = true
	p.handle_input(rmb)
	check(not p.soldier._bow_drawing and p.arrows_left == arr_before_cancel, "v231_rmb_cancels_bow_draw")
	# Now draw & release -> verify mid-nock arrow hidden while right hand fetches next arrow!
	p._handle_primary_press()
	step_for(32)
	p._handle_primary_release()
	step_for(14)
	check(p._nock < 0.36 and p.arrows_left == arr_before_cancel - 1, "v231_bow_release_enters_nock_arc")
	await snap("18_v231_1p_skyrim_bow_nock")
	p.soldier.set_weapon_stance("shield")

	# Verify Mount & Blade Arrow Quiver + Oak Arrow Barrel [E] Refill + Loot Drop [E] Weapon Swap!
	var l: SiegeLoot = siege.loot
	p.arrows_left = 10
	p.teleport_to(Vector3(4.5, WorldBuilder.WALL_HEIGHT + 0.04, -2.1))
	p.yaw = 0.0
	step_for(4)
	var b_prompt := l.get_prompt(p, d)
	check("城墙箭桶" in b_prompt and siege.interact_panel.visible, "mb_arrow_barrel_prompt_visible")
	var b_res := l.try_interact(p, d)
	check(bool(b_res.get("ok", false)) and p.arrows_left == p.max_arrows, "mb_arrow_barrel_refills_quiver")

	# Spawn & inspect a glowing battlefield loot sword (on clear battlement flank away from immediate melee!) + Mount & Blade Kill Feed!
	l.spawn_drop("sword_raider", Vector3(6.2, WorldBuilder.WALL_HEIGHT + 0.1, -1.6))
	p.teleport_to(Vector3(6.2, WorldBuilder.WALL_HEIGHT + 0.04, -2.65))
	p.yaw = PI
	p.pitch = -0.34
	d.push_kill_feed("⚔ 你 斩杀了 攻城铁壁百夫长", Color(1.0, 0.88, 0.42))
	step_for(8)
	check(siege.interact_panel.visible and "百夫长破甲重剑" in siege.interact_lbl.text, "mb_loot_prompt_visible")
	await snap("14_v23_loot_drop_and_prompt")
	var l_res := l.try_interact(p, d)
	check(bool(l_res.get("ok", false)) and p.sword_dmg_heavy >= 105.0, "mb_loot_swap_upgrades_sword")
	p.reset_on_wall()

	# Verify shared material cache prevented 350+ duplicate materials across all warriors!
	var stats := BenchmarkSoldier.shared_cache_stats()
	print("SIEGE_CACHE_STATS ", stats)
	check(int(stats["weapon_mats"]) <= 10 and int(stats["skin_mats"]) <= 68, "shared_material_cache_active")

	# 2. 1P Battlement Melee + Hit-Stop + Kill + Jolt Death Fall (right at battle start while opening raider crests!)
	var crest_foe: SiegeUnit = null
	for u in d.units:
		if u.team == "attacker" and not u.dead and u.global_position.y > 8.5:
			crest_foe = u
			break
	check(crest_foe != null, "cresting_attacker_on_wall")
	if crest_foe != null:
		p.teleport_to(crest_foe.global_position + Vector3(0.0, 0.04, -1.75))
		p.yaw = PI
		p.pitch = -0.10
		step_for(12)
		await snap("01_siege_1p_battlement_melee")
		var hp_before: float = maxf(crest_foe.soldier.hp, 180.0)
		crest_foe.soldier.hp = hp_before
		p.soldier.trigger_slash(true)
		p.fp_rig.trigger_sword_swing(2)
		siege._on_player_melee_strike(true, false)
		step_for(2)
		check(crest_foe.soldier.hp < hp_before, "player_heavy_chop_damaged_attacker")
		check(p._hitmarker_t > 0.0, "player_hitmarker_triggered")
		var kills0 := d.player_kills
		var safety := 0
		while not crest_foe.dead and safety < 6:
			siege._on_player_melee_strike(true, false)
			if not crest_foe.dead:
				step_for(1)
			safety += 1
		check(crest_foe.dead, "attacker_killed_on_wall")
		check(d.player_kills > kills0, "player_kill_recorded")
		step_for(15)

	# 2B. Genuine Jolt CharacterBody3D Parapet Stop + Seamless East Watchtower Climb + Inner Oak Stairs Descent!
	p.teleport_to(Vector3(8.0, WorldBuilder.WALL_HEIGHT + 0.04, -0.45))
	p.yaw = PI
	step_for(28, Vector2(0.0, 1.0))
	print("SIEGE_PARAPET_TEST pos=", p.global_position, " floor=", p.is_on_floor())
	check(p.global_position.y > 9.2 and p.global_position.z < 0.15, "jolt_player_stopped_by_stone_parapet")

	p.teleport_to(Vector3(22.5, WorldBuilder.WALL_HEIGHT + 0.04, -2.1))
	p.yaw = -PI * 0.5
	step_for(195, Vector2(0.0, 1.0))
	print("SIEGE_EAST_TOWER_POS ", p.global_position, " floor=", p.is_on_floor())
	check(p.global_position.y >= 12.0 and p.is_on_floor(), "p0_seamless_east_watchtower_climb")

	p.set_cam_mode("tp")
	p.teleport_to(Vector3(-11.5, WorldBuilder.WALL_HEIGHT + 0.04, -4.1))
	p.yaw = 0.0
	p.pitch = -0.25
	step_for(120, Vector2(0.0, 1.0))
	print("SIEGE_INNER_STAIR_WALK pos=", p.global_position, " floor=", p.is_on_floor())
	check(p.global_position.y < 6.5 and p.global_position.y > 1.0 and p.is_on_floor(), "jolt_player_walks_down_inner_stairs")
	p.cam.fov = 52.0
	p.cam.look_at_from_position(p.global_position + Vector3(3.8, 2.2, -3.4), p.global_position + Vector3(0.0, 1.1, 0.0), Vector3.UP)
	await snap("12_v22_player_descending_inner_stairs")
	p.set_cam_mode("fp")

	# 3. Dedicated climb_ladder Close-Up Shot (inspect climbers stepping rung-by-rung via NavigationAgent3D + Jolt!)
	p.set_cam_mode("tp")
	p.fp_rig.visible = false
	p.soldier.visible = true
	step_for(24)
	var climber: SiegeUnit = null
	for u in d.units:
		if u.team == "attacker" and not u.dead and u.ai_state == "climb":
			climber = u
			break
	check(climber != null, "climber_using_climb_ladder")
	if climber != null:
		var cp := climber.global_position
		p.cam.fov = 46.0
		p.cam.look_at_from_position(cp + Vector3(3.4, 1.5, 2.2), cp + Vector3(0.0, 1.0, 0.0), Vector3.UP)
		await snap("06_siege_climb_ladder_closeup")

	# 4. Dynamic Gate Breach + Async NavMesh Rebake + 5-Man Breach Vanguard + [3] Garrison Order + Oil Waterfall!
	var stair_y := WorldNavigation.sample_ground_y(siege.get_world_3d(), -11.5, -9.65, 9.5, -1.0)
	print("SIEGE_INNER_STAIR_MID_Y %.2f" % stair_y)
	check(stair_y > 3.5 and stair_y < 6.0, "inner_stairs_jolt_collider_surface")
	check(siege.find_child("InnerKeepFlag", true, false) != null, "inner_keep_banner_built")

	# Verify 4.2s cascading boiling oil fire waterfall visual & active duration!
	p.set_cam_mode("fp")
	p.teleport_to(Vector3(0.4, WorldBuilder.WALL_HEIGHT + 0.04, -0.75))
	p.yaw = PI
	p.pitch = -0.58
	check(d.trigger_boiling_oil() and d._oil_active_t > 3.5, "p0_boiling_oil_waterfall_active")
	step_for(22)
	await snap("15_v23_boiling_oil_waterfall")

	var pre_breach_iter := nav.get_map_iteration()
	d.breach_gate_now()
	check(d.gate_open == true and not siege.world.gate_node.visible, "gate_breached_open")
	await nav.wait_for_sync(pre_breach_iter, 30)
	var open_gate_ray := WorldNavigation.raycast_world(siege.get_world_3d(), Vector3(0.0, 1.5, 1.5), Vector3(0.0, 1.5, -3.5))
	check(open_gate_ray.is_empty(), "jolt_open_gate_allows_arrows_through")
	var r_gopen := _path_max_y(nmap, Vector3(3.5, 0.2, 12.0), Vector3(0.0, 0.2, -14.0))
	print("SIEGE_OPEN_GATE_NAV ", r_gopen)
	check(int(r_gopen["pts"]) > 0 and float(r_gopen["max_y"]) < 1.5, "navmesh_open_gate_routes_straight_through")
	# Issue Mount & Blade [3] Defend Keep Flag order & watch 5-man breach vanguard storm into inner courtyard!
	d.set_garrison_order("courtyard")
	check(d.garrison_order == "courtyard", "mb_garrison_order_courtyard")
	await physics_frame
	step_for(210)
	var atk_in_court := 0
	var def_moving_down := 0
	for u in d.units:
		if u.dead: continue
		if u.team == "attacker" and u.global_position.z < -1.0 and u.global_position.y < 1.8:
			atk_in_court += 1
		if u.team == "defender" and u.role == "melee" and u.global_position.y < 7.5:
			def_moving_down += 1
	print("SIEGE_BREACH_CLIMAX atk_in_court=%d def_down=%d kill_feed=%d" % [atk_in_court, def_moving_down, d.kill_feed.size()])
	check(atk_in_court >= 2, "mb_breach_vanguard_storms_through_gate")
	check(def_moving_down >= 2, "mb_defenders_descend_for_courtyard_order")
	p.cam.fov = 54.0
	p.cam.look_at_from_position(Vector3(-6.2, 8.8, -16.8), Vector3(-1.2, 2.0, -5.5), Vector3.UP)
	await snap("16_v23_breach_vanguard_and_orders")
	d.set_garrison_order("hold")

	# 4B. Verify 3P Bow Aim Pitch (archer tilts torso/bow downward cleanly when aiming down off wall!)
	p.set_cam_mode("tp")
	p.soldier.set_weapon_stance("bow")
	p.reset_bow_ready()
	p.teleport_to(Vector3(8.0, WorldBuilder.WALL_HEIGHT + 0.04, -1.25))
	p.yaw = PI
	p.pitch = -0.62
	p._handle_primary_press()
	step_for(40)
	p.cam.fov = 48.0
	p.cam.look_at_from_position(p.global_position + Vector3(2.1, 1.55, -0.85), p.global_position + Vector3(0.0, 1.25, 0.25), Vector3.UP)
	await snap("09_v21_3p_bow_aim_down")
	p.bow_action.cancel_draw(p.arrows_left)
	p.soldier.set_bow_draw(false, 0.0)
	p.soldier.set_weapon_stance("shield")

	# 4C. Verify Timed Parry + Directional Hit-Indicator Arc + Post-Battle Summary Modal!
	p.set_cam_mode("fp")
	p.teleport_to(Vector3(1.8, WorldBuilder.WALL_HEIGHT + 0.04, -1.6))
	p.yaw = PI
	p.pitch = -0.14
	var parry_foe: SiegeUnit = null
	for u in d.units:
		if u.team == "attacker" and not u.dead:
			parry_foe = u
			break
	p.trigger_timed_parry_guard()
	var par_res := p.receive_damage(24.0, Vector3(0.0, 0.0, -6.0), false, false, null, parry_foe)
	check(bool(par_res.get("parried", false)) and d.parry_count >= 1, "timed_parry_staggers_attacker")
	p.soldier.raising_shield = false
	var flank_res := p.receive_damage(12.0, Vector3(-6.0, 0.0, 0.0), true, false)
	check(not bool(flank_res["blocked"]) and not p.hit_indicators.is_empty(), "hit_direction_arc_recorded")
	step_for(4)
	await snap("10_v21_hit_arc_and_parry")

	# Verify Post-Battle Victory Summary Modal opens & resets cleanly!
	d.battle_result = "victory"
	step_for(3)
	check(siege.summary_overlay.visible == true, "victory_summary_modal_shown")
	await snap("11_v21_victory_summary_modal")
	siege._restart_battle()
	check(siege.summary_overlay.visible == false and d.battle_result == "", "summary_modal_resets_cleanly")

	# 5. Real Esc Pause & Settings Overlay Verification!
	p.set_cam_mode("fp")
	p.teleport_to(Vector3(1.8, WorldBuilder.WALL_HEIGHT + 0.04, -1.6))
	p.yaw = PI
	p.pitch = -0.18
	step_for(10)
	siege.set_paused(true)
	check(siege.paused == true and siege.pause_overlay.visible == true, "esc_pause_menu_opens")
	await snap("08_siege_esc_pause_menu")
	siege.set_paused(false)
	check(siege.paused == false and siege.pause_overlay.visible == false, "esc_pause_menu_resumes")

	# 6. Live Real-Time 32-Warrior RX 590 DX12 Stress Benchmark (CharacterBody3D + NavigationAgent3D + Shared Material Cache!)
	while d.units.size() < 32:
		d._spawn_wave_attacker()
	siege.set_physics_process(true)
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var t_start := Time.get_ticks_usec()
	var t_last := t_start
	var times: Array[float] = []
	while t_last - t_start < 3200000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - t_last) * 0.001)
		t_last = now
	times.sort()
	var n := times.size()
	var fps := 1000000.0 * float(n) / float(t_last - t_start)
	var p50 := times[floori(0.50 * n)]
	var p95 := times[floori(0.95 * n)]
	print("SIEGE_PERF_32 N=%d active_units=%d FPS=%.2f p50=%.2fms p95=%.2fms kills=%d" % [
		n, d.units.size(), fps, p50, p95, d.kills
	])
	check(fps >= 35.0, "realtime_32_warrior_siege_fps_smooth")

	siege.set_physics_process(false)
	root.remove_child(siege)
	await process_frame
	siege.free()
	await process_frame
	print("SIEGE_DONE failures=", bad)
	quit(bad)
