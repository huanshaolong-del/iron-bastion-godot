extends SceneTree

# Headless fixed-step test. Run from the project with --headless -s res://tools/siege_test.gd -- 90
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	seed(405)
	var args := OS.get_cmdline_user_args()
	var seconds := int(args[0]) if args.size() else 90
	if args.size() > 1:
		game.difficulty = int(args[1])
	if args.size()>3: game.battle.army = int(args[3])
	while not game.boot_ready:
		await process_frame
	var play := args.size()>2 and args[2] == "support"
	if args.size()>2 and args[2] == "watch": game.set_cam_mode("director")
	var b = game.battle
	var on_wall := 0
	var hits := 0
	var last_hp: float = game.player_hp
	var lowest_hp: float = last_hp
	var max_climbing := 0
	for s in range(seconds):
		if play:
			if s%26 == 3: game.trigger_volley()
			if s%40 == 8: game.trigger_boiling_oil()
			if s%52 == 23: game._send_relief()
			if s%45 == 10: game.upgrade_arrows()
		for frame in range(20):
			game._process(0.05)
			if last_hp > game.player_hp: hits += 1
			last_hp = game.player_hp
			lowest_hp = minf(lowest_hp, last_hp)
			if frame % 10 == 0: await process_frame
		var climbed := 0
		var top := 0
		for e in game.enemies:
			if e.state == "climbing": climbed += 1
			if e.state == "fighting": top += 1
		max_climbing = maxi(max_climbing,climbed)
		on_wall = maxi(on_wall,top)
		if game.total_kills+game.enemies_left_campaign+game.enemies.filter(func(e): return not e.unit.dead).size() != b.army or game.enemies.size() > game.MAX_ACTIVE_ENEMIES:
			push_error("Deployment invariant")
			quit(1)
			return
		if s % 30 == 29 or s == seconds - 1 or b.finished:
			print("T%d  kills=%d  casualties=%d  reserve=%d  peak_wall=%d  peak_ladder=%d  player_hits=%d  lowestHP=%d  atk=%d  remaining=%d" % [s+1,game.total_kills,game.defender_casualties,game.reserve_defenders,on_wall,max_climbing,hits,lowest_hp,game.enemies.size(),game.enemies_left_campaign])
			print("gate=%.0f boarders=%d entered=%d capture=%.1f hits=%d/%d volleys=%d finished=%s" % [b.gate,b.boarders,b.entrants,b.capture,b.volley_hits,b.volley_shots,b.volleys,b.finished])
		if b.finished: break
	game.audio.set_muted(true)
	game.audio.stop_streams()
	for i in range(6):
		OS.delay_msec(18)
		await process_frame
	game.queue_free()
	await process_frame
	await process_frame
	quit()
