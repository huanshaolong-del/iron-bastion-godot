extends SceneTree
## Wall-clock sampling. Run without --fixed-fps and without other capture tools.
const OUT := "D:/AGY_Workspace/_runtime/iron_bastion_bench/nord52"
var gym
var actors: Array[BenchmarkSoldier]=[]
var clock:=0.0
func _initialize() -> void:
	call_deferred("_run")

func _rank(size: int) -> void:
	var width:=4 if size==8 else 6
	while actors.size()<size:
		var unit:=BenchmarkSoldier.new()
		gym.add_child(unit)
		unit.setup(gym.pbr,"vanguard")
		actors.append(unit)
		for i in range(randi_range(1,48)):
			unit.step(1./60.,"run",0.,0.)
	for i in range(size):
		var row:=floori(float(i)/width)
		actors[i].feet_pos=Vector3((float(i%width)-(width-1)*.5)*1.37+.46*(row%2),0.,-row*1.72)
		actors[i].raising_shield=i%3==1
	gym.cam.fov=50.
	gym.cam.look_at_from_position(Vector3(1.68,3.42,6.0),Vector3(0.,1.,-1.65),Vector3.UP)

func _step_rank() -> void:
	var dt: float=minf(gym.get_process_delta_time(),.1)
	clock+=dt
	gym.court.step(clock)
	for actor in actors:
		actor.step(dt,"run",.1,0.)

func _sample(mode: String) -> void:
	await create_timer(2.8).timeout
	await RenderingServer.frame_post_draw
	print("VIEW ",root.get_texture().get_size())
	var ticks:=Time.get_ticks_usec()
	var last:=ticks
	var times:Array[float]=[]
	while last-ticks<4600000:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		times.append((now-last)*.001)
		last=now
	times.sort()
	var n:=times.size()
	print("SAMPLE ",mode," N=",n," FPS=%.2f p50=%.2fms p95=%.2fms" % [1000000.*n/(last-ticks),times[floori(.50*n)],times[floori(.95*n)]]," marks=",gym.soldier.stuck_body_arrows.size())
	if not actors.is_empty():
		print("SAVED ",root.get_texture().get_image().save_png(OUT+"/"+mode+".png"))
	await process_frame

func _run() -> void:
	gym=load("res://scenes/character_gym.tscn").instantiate()
	root.add_child(gym)
	seed(52026)
	print("WINDOW ",DisplayServer.window_get_size()," VSYNC ",DisplayServer.window_get_vsync_mode())
	if "--formation" in OS.get_cmdline_user_args():
		gym.set_process(false)
		gym.ui_panel.visible=false
		actors.append(gym.soldier)
		process_frame.connect(_step_rank)
		for count in [8,24]:
			_rank(count)
			await _sample("rank"+str(count))
		process_frame.disconnect(_step_rank)
		actors.clear()
	else:
		gym._set_demo_action("run_open")
		await _sample("run_open")
		gym.show_marks()
		await _sample("marks")
	root.remove_child(gym)
	await process_frame
	gym.free()
	await process_frame
	quit()
