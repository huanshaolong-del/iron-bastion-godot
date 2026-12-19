extends SceneTree
## Standalone DX12 regression. Run against a pack with --main-pack and --script.
const OUT := "D:/AGY_Workspace/_runtime/iron_bastion_bench/motion284/"
var failures := 0
var checks := 0

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ",label)

func _initialize():
	call_deferred("_run")

func _run():
	DirAccess.make_dir_recursive_absolute(OUT)
	GameSettings.ensure_initialized()
	GameSettings.custom_army_enabled = false
	GameSettings.battle_scale = 64
	GameSettings.default_cam = "fp"
	var scene = load("res://scenes/nord_siege.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	scene.set_physics_process(false)
	await physics_frame
	await process_frame
	var p: SiegePlayer = scene.player
	var arrows: SiegeArrows = scene.arrows
	p.set_cam_mode("fp")
	var origin := Vector3(0, 35, 0)
	var v := Vector3(2, 3, 24)
	arrows.clear_all()
	for fire in [false,true]:
		arrows.spawn_arrow(origin,v,10,"defender",fire,true)
		var entry: Dictionary = arrows.arrows.back()
		var tr: MeshInstance3D = entry["trail"]
		var arr: Node3D = entry["node"]
		check(not tr.visible, "no pre-launch tail")
		var aligned := true
		var previous := 0.0
		for i in 48:
			arrows.step(1.0/60, [], p, Callable())
			var t := (i+1)/60.0
			var actual: Vector3 = entry["vel"]
			var target := origin + v*t - Vector3.UP*SiegeArrows.GRAVITY*0.5*t*t
			var length := tr.global_basis.y.length()
			aligned = aligned and arr.global_basis.z.normalized().dot(actual.normalized()) > 0.9999
			aligned = aligned and tr.global_basis.y.normalized().dot(actual.normalized()) > 0.999
			aligned = aligned and (tr.global_position-arr.global_position).dot(actual) < 0
			aligned = aligned and arr.global_position.distance_to(target) < 0.001
			if i < 4: aligned = aligned and length > previous
			previous = length
		check(aligned and previous <= 2.551, "ascending, apex and descending trail, fire="+str(fire))
		arrows.clear_all()
	var target: SiegeUnit
	for u in scene.director.units:
		if u.team == "attacker" and u.role == "melee":
			target = u
			break
	if not target:
		push_error("Missing melee target")
		quit(1)
		return
	var point := Vector3(0,WorldBuilder.WALL_HEIGHT+0.04,-2.7)
	p.teleport_to(point)
	p.yaw = PI
	p.pitch = -0.20
	p._invuln_t = 20.0
	target.teleport_to(point+Vector3(0,0,2))
	var enemy := target.soldier
	enemy.facing_yaw = PI
	enemy.rotation.y = PI
	enemy.shield_hp = 200
	enemy.max_hp = 500
	enemy.hp = 500
	enemy.set_weapon_stance("shield")
	p.mouse_captured = true
	for case in ["miss", "shield", "flesh"]:
		target.teleport_to(point+Vector3(0,0,6 if case=="miss" else 2))
		enemy.raising_shield = case == "shield"
		for i in 18:
			p.step(1.0/60,1.0/60,i/60.0,false)
			enemy.step(1.0/60,"idle",PI)
		var hp := enemy.hp
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		p.handle_input(ev)
		var contact := false
		var peak := 0.0
		for i in 41:
			if i == 2:
				ev.pressed = false
				p.handle_input(ev)
			var dt := p.compute_time_scale(1.0/60)/60.0
			p.step(dt,1.0/60,i/60.0,false)
			enemy.step(dt,"idle",PI)
			scene.vfx.step(dt)
			peak = maxf(peak,p.fp_rig._bounce)
			if p.combat_action.hit_consumed and not contact:
				contact = true
				check((p._hitmarker_t>0)==(case!="miss") and p._hitmarker_blocked==(case=="shield"), case+" feedback")
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(OUT+"strike_"+case+".png")
		check(contact and (enemy.hp<hp)==(case!="miss"),case+" health")
		check(is_equal_approx(peak,0.044 if case=="shield" else (0.015 if case=="flesh" else 0.0)),case+" recoil")
		check(p.fp_rig._arc.get_surface_count()==0 and p.fp_rig._bounce==0.0,case+" clears streak")
	enemy.raising_shield = false
	target._swing_pending = true
	enemy.trigger_slash()
	var clip: String = enemy.motion._burst
	target.apply_melee_hit(5,Vector3.BACK,false,false)
	check(enemy.motion._burst==clip and target._swing_pending,"light contact preserves committed counter")
	target.apply_melee_hit(5,Vector3.BACK,true,false)
	check(enemy.motion._burst=="reel" and not target._swing_pending,"heavy interrupt cancels swing")
	for src in ["volley","player"]:
		p._hitmarker_t = 0.0
		var before := enemy.hp
		var center := target.get_chest_pos()
		arrows.spawn_arrow(center-Vector3.BACK*1.0,Vector3.BACK*70,7,"defender",false,src=="player",src)
		arrows.step(1.0/60,[target],p,Callable())
		check(enemy.hp<before and arrows.arrows.is_empty() and (p._hitmarker_t>0)==(src=="player"), "arrow feedback " + src)
	print("IMPACT_RESULT checks=",checks," failures=",failures)
	root.remove_child(scene)
	scene.free()
	await process_frame
	quit(1 if failures else 0)
