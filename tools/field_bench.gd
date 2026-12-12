extends SceneTree

# Real-time renderer/audio soak. The absolute output folder is caller-supplied.
var game
var capture := AudioEffectCapture.new()
var samples := PackedVector2Array()
var metrics: Array[float] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := args[0]
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	seed(405)
	capture.buffer_length = 2.0
	while not game.boot_ready: await process_frame
	AudioServer.add_bus_effect(0,capture)
	var f11 := InputEventKey.new()
	f11.pressed = true
	f11.keycode = KEY_F11
	game._unhandled_input(f11)
	for i in range(50): await process_frame
	var pixels := root.get_texture().get_image()
	print("OUTPUT ",pixels.get_size()," window=",DisplayServer.window_get_size()," screen=",DisplayServer.screen_get_size()," viewport=",root.get_visible_rect().size," Audio=",AudioServer.get_driver_name()," rate=",AudioServer.get_mix_rate())
	for mode in ["fast","cinema"]:
		if mode=="cinema":
			game.hud.btn_gfx.pressed.emit()
			game.set_cam_mode("director")
		game.volley_cd=0.0
		game.oil_cd=0.0
		game.trigger_volley()
		game.trigger_boiling_oil()
		var start := Time.get_ticks_usec()
		var last := start
		var peak := 0
		metrics.clear()
		while Time.get_ticks_usec()-start<8500000:
			await process_frame
			var now := Time.get_ticks_usec()
			if now-start>350000: metrics.append((now-last)/1000.0)
			last = now
			peak = maxi(peak,game.arrows.size())
			var available := capture.get_frames_available()
			if available>0:
				var block := capture.get_buffer(available)
				if mode=="fast": samples.append_array(block)
		metrics.sort()
		if metrics.size() > 0:
			print("PERF ",mode," mean_fps=%.1f median_ms=%.1f p95_ms=%.1f max_arrows=%d video_mb=%d" % [1000.0*metrics.size()/metrics.reduce(func(x,y):return x+y),metrics[metrics.size()/2],metrics[int(metrics.size()*.95)],peak,Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576])
	var stream := AudioStreamWAV.new()
	stream.mix_rate = int(AudioServer.get_mix_rate())
	stream.stereo = true
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray()
	data.resize(samples.size()*4)
	var peak_amp := 0.0
	var squares := 0.0
	for i in range(samples.size()):
		var pair := samples[i]
		peak_amp = maxf(peak_amp,maxf(absf(pair.x),absf(pair.y)))
		squares += pair.length_squared()
		data.encode_s16(4*i,int(clampf(pair.x,-1,1)*32767))
		data.encode_s16(4*i+2,int(clampf(pair.y,-1,1)*32767))
	print("MIX frames=",samples.size()," peak=",peak_amp," rms=",sqrt(squares/maxf(samples.size()*2.0,1.0)))
	stream.data = data
	if not data.is_empty(): stream.save_to_wav(folder.path_join("battle_mix.wav"))
	game.audio.stop_streams()
	for i in range(6): await process_frame
	quit()
