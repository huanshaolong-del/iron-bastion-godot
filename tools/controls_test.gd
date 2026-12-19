extends SceneTree

# Exercises the same HUD signals, arrow simulation and campaign resets as the game.
var game
var failures := 0

func _initialize() -> void:
	_exercise.call_deferred()

func expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _key(k: Key) -> void:
	var input := InputEventKey.new()
	input.keycode = k
	input.pressed = true
	game._unhandled_input(input)

func _exercise() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	seed(405)
	while not game.boot_ready: await process_frame
	var hud = game.hud
	expect(game.defenders.size()+game.reserve_defenders == 300,"Initial garrison")
	_key(KEY_5)
	expect(game.cam_mode == "free" and not game.fp_bow.visible,"Free camera")
	_key(KEY_6)
	_key(KEY_H)
	expect(game.cam_mode == "director" and not hud.hud_shell.visible,"Director")
	_key(KEY_H)
	_key(KEY_1)
	_key(KEY_F)
	game._begin_bow_draw()
	for i in range(43): await process_frame
	game._release_bow_draw()
	expect(game.battle.shots == 1 and game.fire_arrows,"Fire and release")
	_key(KEY_G)
	_key(KEY_R)
	_key(KEY_Q)
	expect(game.battle.focus==1 and game.battle.rally_left>0.0,"Orders")
	_key(KEY_T)
	for i in range(78): await process_frame
	expect(game.battle.volley_shots > 150 and game.battle.volley_hits>0,"Three ranks of arrows")
	_key(KEY_SPACE)
	expect(not game.player_on_ground and game.player_vel_y > 0.0,"Space jump")
	for i in range(60): await process_frame
	expect(game.player_on_ground,"Landed after jump")
	_key(KEY_X)
	expect(game.weapon_mode == "shield" and game.fp_sword_shield.visible,"Sword Shield toggle")
	_key(KEY_X)
	expect(game.weapon_mode == "bow" and game.fp_bow.visible,"Bow restore")
	_key(KEY_O)
	expect(game.sally_out,"Sally forth order")
	_key(KEY_O)
	expect(not game.sally_out,"Recall defenders")
	_key(KEY_P)
	var paused_time: float = game.battle_time
	for i in range(6): await process_frame
	expect(is_equal_approx(paused_time,game.battle_time),"Pause")
	_key(KEY_P)
	_key(KEY_E)
	_key(KEY_TAB)
	expect(hud.council.visible,"Council")
	hud.difficulty_btn.select(2)
	hud.continue_btn.pressed.emit()
	expect(not hud.council.visible and game.difficulty==2,"Difficulty")
	for i in range(50): hud.push_log("event %d"%i)
	expect(hud.log_box.get_child_count()==7,"Log cap")
	game.recruit_unit("archer",70)
	game.upgrade_arrows()
	game.battle.gate = 0
	game._breach_gate()
	expect(not game.world.gate_node.visible,"Gate opening")
	game._finish_battle(false)
	expect(hud.council.visible and hud.heading.text == "孤城失守","Defeat")
	hud.guard_plan_btn.select(1)
	hud.assault_plan_btn.select(3)
	hud.new_battle.emit("endless",100,1000,0)
	for i in range(6): await process_frame
	expect(game.defenders.size()==57 and game.enemies[0].ladder.id=="east","West guard vs east assault")
	expect(game.world.gate_node.visible and game.mode=="endless" and game.difficulty==0,"Restart")
	expect(game.defenders.size()+game.reserve_defenders==100 and game.arrow_tier==1,"Reset")
	expect(not game.fire_arrows and game.battle.shots==0,"Reset shot ledger")
	hud.new_battle.emit("campaign",300,3000,1)
	for i in range(3): await process_frame
	game._finish_battle(true)
	expect(hud.council.visible and hud.heading.text=="守城大捷","Victory")
	print("CONTROLS_COMPLETE failures=",failures)
	game.audio.stop_streams()
	for i in range(10): await process_frame
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)
