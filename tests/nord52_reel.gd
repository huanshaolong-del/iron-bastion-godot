extends SceneTree
## In-engine inspection reel. Save sampled frames before the original viewport is torn down.
const OUT := "D:/AGY_Workspace/_runtime/iron_bastion_bench/nord52/reel"
var gym
var s
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	gym=load("res://scenes/character_gym.tscn").instantiate()
	root.add_child(gym)
	gym.set_process(false)
	seed(52026)
	s=gym.soldier
	gym.ui_panel.visible=false
	gym._set_demo_action("idle")
	for n in range(75):gym._process(1.0/60)
	for i in range(450):
		match i:
			0: gym._apply_lighting(2)
			75: gym._apply_lighting(0)
			86: gym._set_demo_action("slash")
			120: gym._set_demo_action("walk")
			156: gym._set_demo_action("run_open")
			194:
				gym.time_scale=.65
				gym._set_demo_action("jump")
			247:
				gym.time_scale=1.
				gym._set_demo_action("block_idle")
			269: gym.fire_frontal_arrow_test()
			296: gym._set_demo_action("bow_aim")
			340:
				gym._set_cam_mode("fp")
				gym._set_demo_action("manual")
				s.set_bow_draw(true,.25)
			364:
				s.set_bow_draw(false,0)
				gym._release=1.0
				gym._nock=0.
			386:
				gym.show_marks()
				gym._apply_lighting(0)
			435: gym._set_demo_action("walk")
		if i<75:
			gym.orbit_yaw=-.69+i*.015
			gym.orbit_dist=1.19+.002*i
			gym.orbit_pitch=.005
		elif i<120:
			gym.orbit_yaw=.35-(i-75)*.012
			gym.orbit_dist=2.97
			gym.orbit_pitch=-.11
		elif i<247:
			gym.orbit_yaw=-.73-(i-120)*.006
			gym.orbit_dist=3.14
			gym.orbit_pitch=-.14
		elif i<296:
			gym.orbit_yaw=-.15-.006*(i-247)
			gym.orbit_dist=2.89
		elif i<340:
			gym.orbit_yaw=-1.64+.017*(i-296)
			gym.orbit_dist=2.62
		elif i<386:
			gym.fp_yaw=PI+.30-.006*(i-340)
		else:
			gym.orbit_yaw=.38-(i-386)*.016
			gym.orbit_dist=3.04
		for j in range(2):gym._process(1./60)
		await process_frame
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_jpg(OUT+"/frame%04d.jpg"%i,.97)!=OK:
			quit(2)
			return
		if i%90==0:print("CAPTURE ",i)
	root.remove_child(gym)
	await process_frame
	gym.free()
	print("REEL_DONE 450")
	quit()

