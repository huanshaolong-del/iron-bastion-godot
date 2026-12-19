extends SceneTree
## Sample fixed poses with a frozen scene. Use DX12 with --script and -- before/after.
const OUT := "D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/"
func _initialize():
	call_deferred("_run")

func _run():
	DirAccess.make_dir_recursive_absolute(OUT)
	var args := OS.get_cmdline_user_args()
	var tag := args[0] if not args.is_empty() else "review"
	seed(48284)
	GameSettings.ensure_initialized()
	GameSettings.custom_army_enabled = false
	GameSettings.battle_scale = 64
	GameSettings.graphics_high = false
	var scene = load("res://scenes/nord_siege.tscn").instantiate()
	root.add_child(scene)
	var p: SiegePlayer = scene.player
	p.set_cam_mode("fp")
	p.teleport_to(Vector3(2.15, WorldBuilder.WALL_HEIGHT + 0.04, -2.5))
	p.yaw = PI
	p.pitch = -0.10
	p._invuln_t = 30.0
	for i in 40:
		scene.step_simulation(1.0/60, Vector2.ZERO, false, false)
	await process_frame
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	var rig := p.fp_rig
	rig.set_stance("shield", true)
	var sw := rig.sword_node
	scene.toggle_cinema_hud(1)
	for key in ["swing_a","swing_b","swing_c","chop_heavy","reel","bow_release"]:
		if p.soldier.anim_player.has_animation(key):
			print("clip ",key, " ",p.soldier.anim_player.get_animation(key).length)
	var failures := 0
	var angles_checked := 0
	var sheet := Image.create(1600, 900, false, Image.FORMAT_RGB8)
	for j in 4:
		var clip: String = ["fp_sh_slash_r2l","fp_sh_slash_l2r","fp_sh_slash_up","fp_sh_heavy"][j]
		var center: float = [0.42,0.42,0.43,0.50][j]
		rig.sync_external_action("",0,false)
		rig.update_shield_state(false,0,0,Vector2.ZERO,1.0/60)
		var previous := 0.0
		for i in 5:
			var u: float = [0.0, center-0.13,center,center+0.13,0.77][i]
			var ticks := maxi(1, roundi((u - previous) * (38 if j==3 else 28)))
			for k in ticks:
				rig.sync_external_action(clip,lerpf(previous,u,float(k+1)/ticks),true)
				rig.update_shield_state(false,0,0,Vector2.ZERO,1.0/60)
			previous = u
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			if (j==0 and i==0) or i==2:
				im.save_png(OUT+tag+"_%d_%d.png"%[j,i])
			im.resize(320,180,Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(im, Rect2i(0,0,320,180),Vector2i(i*320,j*180))
			var rel := p.cam.global_transform.affine_inverse()*sw.global_transform
			var start := p.cam.unproject_position(sw.to_global(Vector3(0,.105,0)))
			var tip := p.cam.unproject_position(sw.to_global(Vector3(0,.988,0)))
			var center_px := root.get_visible_rect().size * 0.5
			var miss := Geometry2D.get_closest_point_to_segment(center_px,start,tip).distance_to(center_px)
			if i == 2 and miss > 36: failures += 1
			print(clip," ",u," grip ",rel.origin/rig.scale.x," miss_px ",snappedf(miss,.1)," tip ",tip)
	rig.sync_external_action("",0,false)
	rig.update_shield_state(false,0,0,Vector2.ZERO,1.0/60)
	var expected := ["slash_1", "slash_2", "slash_3", "heavy"]
	for kind in expected:
		p.stamina = 100
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		p.handle_input(ev)
		var hits := 0
		for k in 48:
			if k == (16 if kind == "heavy" else 2):
				ev.pressed = false
				p.handle_input(ev)
			var prior := p.combat_action.hit_consumed
			p.step(1.0/60,1.0/60,0.01*k,false)
			if not prior and p.combat_action.hit_consumed:
				hits += 1
				var start := p.cam.unproject_position(sw.to_global(Vector3(0,.105,0)))
				var tip := p.cam.unproject_position(sw.to_global(Vector3(0,.988,0)))
				var c := root.get_visible_rect().size * 0.5
				var err := Geometry2D.get_closest_point_to_segment(c,start,tip).distance_to(c)
				print("INPUT ",kind," actual=",p.combat_action.kind," tick=",k," miss_px=",snappedf(err,.1))
				if err > 36 or p.combat_action.kind != kind: failures += 1
		if hits != 1: failures += 1
	p.set_cam_mode("tp")
	p.teleport_to(Vector3(6, WorldBuilder.WALL_HEIGHT + 0.04, -2.5))
	for unit in scene.director.units:
		if unit.role != "archer" or unit.team != "defender": continue
		var archer: BenchmarkSoldier = unit.soldier
		for target_pitch in [0.0,-.38,.28]:
			archer.set_bow_draw(true,1.0)
			for k in 48: archer.step(1.0/60,"idle",0.0,target_pitch)
			await RenderingServer.frame_post_draw
			var ax := archer.soldier_bow.nocked_arrow.global_basis.z.normalized()
			angles_checked += 1
			if absf(asin(ax.y)-target_pitch) > .04 or absf(atan2(ax.x,ax.z)) > .04:
				failures += 1
			print("ARCHER intended=",target_pitch," yaw=",atan2(ax.x,ax.z)," pitch=",asin(ax.y)," arrow=",ax)
		archer.set_bow_draw(false,0)
		break
	if angles_checked != 3: failures += 1
	scene.director.trigger_all_wall_volley()
	scene.freecam.current = true
	for i in 5:
		for k in [31,25,99,150,160][i]:
			scene.step_simulation(1.0/60, Vector2.ZERO, false, false)
		var eye: Vector3 = [Vector3(-14,11,-3), Vector3(14,12,12), Vector3(7,5,9), Vector3(4,9,3), Vector3(-3,11,-2)][i]
		var focus: Vector3 = [Vector3(-10,10,0), Vector3(0,10,15), Vector3(0,4,8), Vector3(0,7,1), Vector3(0,8,0)][i]
		scene.freecam.global_position = eye
		scene.freecam.look_at(focus)
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		im.save_png(OUT+tag+"_npc%d.png"%i)
		im.resize(320,180,Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(im,Rect2i(0,0,320,180),Vector2i(i*320,720))
	sheet.save_png(OUT+tag+".png")
	root.remove_child(scene)
	scene.free()
	await process_frame
	print("MOTION_RESULT failures=",failures)
	quit(1 if failures else 0)
