extends SceneTree
const OUT := "D:/AGY_Workspace/_runtime/iron_bastion_bench/nord52"
var gym
var s
var bad := 0
func _initialize():
	call_deferred("_run")
func check(ok: bool, title: String):
	print("CHECK ", title, " ",ok)
	if not ok: bad+=1
func step_for(n: int):
	for i in range(n): gym._process(1.0/60.0)
func shot(tag: String, yaw: float, dist: float, pitch := -.08):
	gym.orbit_yaw=yaw
	gym.orbit_pitch=pitch
	gym.orbit_dist=dist
	gym._update_camera(.2,false)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img = root.get_texture().get_image()
	check(img.save_png(OUT+"/"+tag+".png")==OK,tag)
func _run():
	gym=load("res://scenes/character_gym.tscn").instantiate()
	root.add_child(gym)
	gym.set_process(false)
	seed(52026)
	gym.ui_panel.visible=false
	s=gym.soldier
	print("ANIMATIONS ",s.anim_player.get_animation_list())
	check(s.motion != null and s.motion.tree.active,"tree")
	check(s.skeleton.get_bone_count()==52,"rig")
	check(s._face!=null and s._blink>=0,"eyelids")
	check(s.anim_player.get_animation_list().size()>=20,"clips")
	check(s.right_sock != null and s.left_sock != null,"grip")
	gym._set_demo_action("idle")
	step_for(45)
	await shot("body",-.41,2.88)
	await shot("face",.4,.92,.04)
	gym._set_demo_action("block_idle")
	step_for(26)
	await shot("guard",.11,2.95)
	gym._set_demo_action("run_open")
	step_for(25)
	await shot("jog",-.71,2.87)
	gym._set_demo_action("jump")
	step_for(25)
	print("JUMP ",s.jump_phase," h=",s.feet_pos.y)
	check(not s.on_ground and s.feet_pos.y>.4,"air")
	var flex:=0.
	for part in ["Left","Right"]:
		var hip: Vector3=s.marks.point(s.skeleton.find_bone(part+"UpLeg"))
		var knee: Vector3=s.marks.point(s.skeleton.find_bone(part+"Leg"))
		var foot: Vector3=s.marks.point(s.skeleton.find_bone(part+"Foot"))
		flex=maxf(flex,rad_to_deg((knee-hip).angle_to(foot-knee)))
	print("KNEE flexion ",flex)
	check(flex>44.0,"bend")
	await shot("jump",-1.17,3.05)
	step_for(21)
	check(s.on_ground and s.jump_phase=="jump_land","landing")
	step_for(31)
	check(s.on_ground and s.jump_phase=="ground","recovered")
	gym._set_demo_action("bow_aim")
	step_for(37)
	await shot("bow",.82,2.56)
	await shot("reverse",-.88,2.56)
	gym.show_marks()
	step_for(140)
	check(s.stuck_body_arrows.size()==24,"body24")
	var parts: Dictionary={}
	for a in s.stuck_body_arrows: parts[a.get_meta("part")]=1
	check(parts.size()>=10,"limbs")
	await shot("marks",-.74,3.12)
	gym.clear_show()
	gym._set_demo_action("block_idle")
	step_for(38)
	await process_frame
	await process_frame
	gym.fire_frontal_arrow_test()
	step_for(50)
	print("FRONT count ",s.stuck_shield_arrows.size())
	check(s.stuck_shield_arrows.size()>=3,"guard front")
	for i in range(31):
		s.place_shield_mark(Vector3(.28*cos(i*2.4),.28*sin(i*2.4),0),gym.arrow_ps)
	check(s.stuck_shield_arrows.size()==30,"shield30")
	gym._set_cam_mode("fp")
	step_for(2)
	check(gym._shield_copies.size()==30,"view sync")
	gym.clear_show()
	check(gym._shield_copies.is_empty() and s.stuck_body_arrows.is_empty(),"clear")
	gym.fire_flank_arrow_test()
	step_for(40)
	check(s.stuck_body_arrows.size()==2,"side")
	await shot("fp",0,3.)
	gym._set_cam_mode("orbit")
	gym.clear_show()
	s.reset_full()
	gym._set_demo_action("idle")
	step_for(35)
	gym.ui_panel.visible=true
	await shot("ui",-.45,3.12)
	gym.ui_panel.visible=false
	gym._apply_lighting(2)
	await shot("dusk",-.46,2.36)
	for action in ["slash","chop","bash"]:
		gym._set_demo_action(action)
		if action=="bash": s.trigger_shield_bash()
		step_for(7)
		check(s.motion.tree.get("parameters/burst/active"),action)
		step_for(48)
	gym._set_demo_action("idle")
	for key in ["ranger","raider","captain","vanguard"]:
		s.load_skin(key)
		step_for(9)
		await process_frame
		await process_frame
		check(s.skeleton!=null and s.skin_key==key and s.motion!=null,"swap "+key)
	root.remove_child(gym)
	await process_frame
	gym.free()
	await process_frame
	print("DONE failures=",bad)
	quit(bad)
