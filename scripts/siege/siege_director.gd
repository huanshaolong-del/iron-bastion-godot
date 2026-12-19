extends Node3D
class_name SiegeDirector

## Wave, Garrison, Reinforcement & Wall-Command Orchestrator for NordSiege.
## Maintains a crisp RX-590-proven 24-warrior peak active headcount (10 Defenders + 14 Attackers)
## with instant opening action on the battlements, 3 escalating waves & Iron Captain Boss climax!

var world: WorldBuilder
var pbr: PBRMaterials
var audio: AudioManager
var vfx: VFXManager
var fire_fx: NordFire
var arrows: SiegeArrows
var player: SiegePlayer
var world_nav: WorldNavigation

var units: Array[SiegeUnit] = []
var wave: int = 1
var max_waves: int = 3
var wave_remaining_to_spawn: int = 0
var spawn_timer: float = 0.0
var boss_spawned: bool = false
var kills: int = 0
var player_kills: int = 0
var volley_kills: int = 0
var ally_kills: int = 0
var volley_archer_orders_issued: int = 0
var headshot_kills: int = 0
var parry_count: int = 0
var battle_elapsed: float = 0.0
var volley_cd: float = 0.0
var oil_cd: float = 0.0
var gate_hp: float = 1800.0
var max_gate_hp: float = 1800.0
var gate_open: bool = false      # Outer gate is visually intact & INDESTRUCTIBLE (never opens!)
var siege_phase: String = "wall" # "wall" (Phase 1 Battlement Siege) | "courtyard" (Phase 2 Inner Courtyard Last Stand)
var wall_spectate: bool = false  # True if player died in Phase 1 while Blue wall defenders still fight!
var _gate_crit_warned: bool = false
var _gate_chop_warn_cd: float = 0.0
var gate_chop_hits: int = 0
var _pending_wing_volley: Array[Dictionary] = []
var keep_capture: float = 0.0   # 0..100% inner-courtyard royal banner capture threat after gate breach!
var battle_result: String = ""  # "" | "victory" | "defeat"
var defeat_reason: String = ""
var status_toast: String = ""
var status_toast_t: float = 0.0
var garrison_order: String = "hold" # "hold" | "follow" | "courtyard"
var kill_feed: Array[Dictionary] = []
var _oil_active_t: float = 0.0
var _oil_tick_t: float = 0.0
var _oil_front: String = "front"
var _next_ladder_cursor: int = 0
var on_ram_impact: Callable
var on_unit_died: Callable

# Arrow-Storm & Dual-Front Ring-Wall Director State (opt-in via GameSettings.siege_mode)
var arrow_storm_mode: bool = false
var dual_front_mode: bool = false
var active_front: String = "front" # "front" | "rear"
var _dormant_count: int = 0
var _front_dormant_count: int = 0
var _rear_dormant_count: int = 0
var _dual_alert_cd: float = 8.0
var _rear_def_cursor: int = 0

const MAX_GATE_HP := 1800.0
const MAX_ACTIVE_ATTACKERS := 30 # Legacy default constant; live runtime uses active_max_attackers from GameSettings.get_scale_config()
const MAX_ACTIVE_DEFENDERS := 17
const WAVE_COUNTS := [36, 48, 60]
const WAVE_COUNTS_VET := [44, 58, 74]
var scale_cfg: Dictionary = {}
var active_max_attackers: int = 43
var active_max_defenders: int = 20
var active_wave_counts: Array = [56, 72, 92]
var active_spawn_cd_mul: float = 0.70
var def_remaining_to_spawn: int = 0
var def_endless: bool = false
var atk_endless: bool = false
var def_spawn_timer: float = 5.5
var def_spawn_cd: float = 6.0
var def_reinforcements_spawned: int = 0
var atk_reinforcements_spawned: int = 0
var _def_stair_cursor: int = 0
var _auto_volley_timer: float = 15.0
var _endless_boss_kills_mark: int = 55
var active_rescuer: SiegeUnit = null
var grid: SiegeSpatialGrid = SiegeSpatialGrid.new()
var _unit_pool: Dictionary = {} # "team|skin" -> Array[SiegeUnit]
var _spawn_queue: Array[Dictionary] = [] # Staggered spawn queue (eliminates 95-130ms breach hitch!)
var _sim_tick: int = 0
var _next_slot_id: int = 0
var _stepping_units: bool = false
var _pending_courtyard_stand: bool = false
var straggler_stall_t: float = 0.0
var _last_stall_kills: int = 0
var _straggler_rescued: bool = false
const MAX_SHADOW_CASTERS := 7
const MAX_LOD0_HEROES := 8
const MAX_POOL_PER_KEY := 48

func setup(w: WorldBuilder, p: PBRMaterials, a: AudioManager, v: VFXManager, fx: NordFire, ar: SiegeArrows, pl: SiegePlayer, wn: WorldNavigation = null) -> void:
	world = w
	pbr = p
	audio = a
	vfx = v
	fire_fx = fx
	arrows = ar
	player = pl
	world_nav = wn

func clear_battle() -> void:
	for u in units:
		if is_instance_valid(u):
			u.cleanup_before_free()
			u.queue_free()
	units.clear()
	for k in _unit_pool.keys():
		var arr: Array = _unit_pool[k]
		for pu in arr:
			if is_instance_valid(pu):
				pu.cleanup_before_free()
				pu.queue_free()
	_unit_pool.clear()
	_spawn_queue.clear()
	active_rescuer = null
	_sim_tick = 0
	_next_slot_id = 0
	_stepping_units = false
	_pending_courtyard_stand = false
	straggler_stall_t = 0.0
	_last_stall_kills = 0
	_straggler_rescued = false
	_pending_wing_volley.clear()
	arrows.clear_all()
	if fire_fx:
		fire_fx.clear_all()

func _exit_tree() -> void:
	for k in _unit_pool.keys():
		var arr: Array = _unit_pool[k]
		for pu in arr:
			if is_instance_valid(pu):
				pu.cleanup_before_free()
				pu.queue_free()
	_unit_pool.clear()
	_spawn_queue.clear()

func start_battle() -> void:
	var was_open := gate_open
	clear_battle()
	wave = 1
	kills = 0
	player_kills = 0
	volley_kills = 0
	ally_kills = 0
	volley_archer_orders_issued = 0
	headshot_kills = 0
	parry_count = 0
	battle_elapsed = 0.0
	boss_spawned = false
	volley_cd = 0.0
	oil_cd = 0.0
	max_gate_hp = MAX_GATE_HP
	gate_hp = max_gate_hp
	gate_open = false
	siege_phase = "wall"
	wall_spectate = false
	_gate_crit_warned = false
	_gate_chop_warn_cd = 0.0
	gate_chop_hits = 0
	keep_capture = 0.0
	garrison_order = "hold"
	kill_feed.clear()
	_oil_active_t = 0.0
	_oil_tick_t = 0.0
	_oil_front = "front"
	_next_ladder_cursor = 0
	world.reset_gate()
	if was_open and world_nav:
		world_nav.rebake_async()
	battle_result = ""
	defeat_reason = ""
	scale_cfg = GameSettings.get_scale_config()
	arrow_storm_mode = GameSettings.is_arrow_storm()
	dual_front_mode = GameSettings.is_dual_front() and world != null and world.dual_front_active
	active_front = "front"
	_dormant_count = 0
	_front_dormant_count = 0
	_rear_dormant_count = 0
	_dual_alert_cd = 10.0
	_rear_def_cursor = 0
	active_max_defenders = int(scale_cfg.get("max_def", 20))
	active_max_attackers = int(scale_cfg.get("max_atk", 43))
	active_wave_counts = (scale_cfg.get("waves_vet", WAVE_COUNTS_VET) if GameSettings.is_veteran() else scale_cfg.get("waves_std", WAVE_COUNTS)) as Array
	active_spawn_cd_mul = float(scale_cfg.get("spawn_cd_mul", 0.70))
	def_remaining_to_spawn = int(scale_cfg.get("def_reserve", 22))
	def_endless = bool(scale_cfg.get("def_endless", false))
	atk_endless = bool(scale_cfg.get("atk_endless", false))
	def_spawn_cd = float(scale_cfg.get("def_spawn_cd", 6.0))
	def_spawn_timer = maxf(5.0, def_spawn_cd)
	def_reinforcements_spawned = 0
	atk_reinforcements_spawned = 0
	_def_stair_cursor = 0
	_auto_volley_timer = 14.0
	_endless_boss_kills_mark = 55
	straggler_stall_t = 0.0
	_last_stall_kills = 0
	_straggler_rescued = false
	player.reset_on_wall()

	_spawn_garrison()
	_start_wave(1, true)
	audio.play_bgm("wall")
	audio.play_2d("warhorn", -4.0, 0.96)
	audio.play_commander("evt_siege_start", 1200, true)
	audio.call_out("host", Vector3(0.0, 2.0, 28.0), 0.94)
	if arrow_storm_mode:
		announce(GameSettings.t(
			"🏹 【箭雨死守 · 骑砍绞肉机】开战！6名铁壁盾卫死卡主梯 + 24名速射神弓覆盖天空！按 [F] 三连烈焰天幕，[G] 滚油！",
			"ARROW STORM SIEGE! 6 Iron-Wall Guards hold the choke + 24 Rapid Archers darken the sky — [F] 3-Wave Volley, [G] Oil!"
		), 5.4)
	elif dual_front_mode:
		var df_t := int(scale_cfg.get("dual_front_tier", GameSettings.dual_front_tier))
		announce(GameSettings.t(
			"🏰 【双面夹击 · 环形城墙 %d人】南北两墙同时遇袭！经东西高架石廊 4 秒驰援另一侧，背侧自动省电后台模拟！",
			"DUAL-FRONT RING SIEGE (%d)! Both South & North walls under attack — sprint via West/East walkways; off-front runs power-saving!"
		) % df_t, 5.6)
	elif atk_endless or def_endless:
		var dt_lbl := "∞" if def_endless else str(active_max_defenders + def_remaining_to_spawn)
		var at_lbl := "∞" if atk_endless else str(int(active_wave_counts[0]) + int(active_wave_counts[1]) + int(active_wave_counts[2]))
		announce(GameSettings.t(
			"🔥 无尽攻城沙盒开战！蓝守 %d(总%s) vs 红攻 %d(总%s) 持续刷新 · [F]万箭齐发 · [G]滚油！",
			"ENDLESS SIEGE SANDBOX! Blue %d(tot %s) vs Red %d(tot %s) reinforcing continuously — [F] Volley, [G] Oil!"
		) % [active_max_defenders, dt_lbl, active_max_attackers, at_lbl], 5.0)
	else:
		var tot_enemies := 0
		for wc in active_wave_counts:
			tot_enemies += int(wc)
		announce(GameSettings.t(
			"⚔ %d人规模城墙血战打响（3波共%d红军，蓝队援军+%d，城门坚不可摧）！死守中路主梯，[F]万箭齐发，[G]滚油！",
			"%d-Unit Castle Siege Begins (%d invaders across 3 waves, +%d Blue reserves)! Hold the center ramp — [F] Volley, [G] Oil!"
		) % [int(scale_cfg.get("tier", 64)), tot_enemies, def_remaining_to_spawn])

func push_kill_feed(msg: String, color: Color) -> void:
	kill_feed.append({"text": msg, "color": color, "timer": 5.5})
	if kill_feed.size() > 5:
		kill_feed.pop_front()

func set_garrison_order(order: String) -> void:
	garrison_order = order
	for u in units:
		if not u.dead and u.team == "defender" and u.role != "archer":
			u.tactical_order = order
			u._repath_t = 0.0
	match order:
		"follow":
			audio.play_2d("warhorn", -5.0, 1.06)
			audio.play_commander("cmd_charge", 1500, true)
			audio.call_out("push", player.get_chest_pos(), 1.0)
			announce(GameSettings.t("⚔ 号令全军 [2]：跟我冲锋！守军正随你机动支援！", "Order [2]: Follow Me! Garrison rallying to your side!"), 3.2)
		"courtyard":
			audio.play_2d("warhorn", -4.0, 0.90)
			audio.play_commander("cmd_fall_back", 1500, true)
			audio.call_out("host", player.get_chest_pos(), 0.94)
			announce(GameSettings.t("🏰 号令全军 [3]：走后方橡木梯回防内城王旗！", "Order [3]: Fall back down the oak stairs to defend the Keep Banner!"), 3.6)
		_:
			audio.play_commander("cmd_hold_wall", 1500, true)
			audio.call_out("push", player.get_chest_pos(), 0.96)
			announce(GameSettings.t("🛡 号令全军 [1]：各就各位，坚守中路主梯城墙！", "Order [1]: Hold the Battlements! Defend the central breach!"), 3.0)

func announce(msg: String, dur := 4.2) -> void:
	status_toast = msg
	status_toast_t = dur

func get_gate_hp_pct() -> int:
	return 100

func apply_gate_chop(_attacker: SiegeUnit, _dmg: float, _hit_pos: Vector3, _is_heavy: bool) -> void:
	# Outer gate is visually preserved as an indestructible fortress facade — zero gate destruction!
	return

# Concentrated double/triple-rank horseshoe shield-wall corking the 2.4m central ladder lip (up to 12 custom melee!)
const WALL_MELEE_POSTS := [
	Vector3( 0.00, WorldBuilder.WALL_HEIGHT, -0.78), # Front Center Captain — corks ladder middle
	Vector3(-1.02, WorldBuilder.WALL_HEIGHT, -0.88), # Front Left Anchor Captain — seals left breach cheek
	Vector3( 1.02, WorldBuilder.WALL_HEIGHT, -0.88), # Front Right Anchor Captain — seals right breach cheek
	Vector3(-0.62, WorldBuilder.WALL_HEIGHT, -1.68), # 2nd Rank Left Shield Guard — plugs gaps
	Vector3( 0.62, WorldBuilder.WALL_HEIGHT, -1.68), # 2nd Rank Right Shield Guard — plugs gaps
	Vector3(-1.82, WorldBuilder.WALL_HEIGHT, -1.36), # Left Wing Stopper — shields archers
	Vector3( 1.82, WorldBuilder.WALL_HEIGHT, -1.36), # Right Wing Stopper — shields archers
	# Custom-army extended reserve rank (indices 7..11, never used in 48/64/80 standard presets!)
	Vector3( 0.00, WorldBuilder.WALL_HEIGHT, -2.26),
	Vector3(-1.26, WorldBuilder.WALL_HEIGHT, -2.28),
	Vector3( 1.26, WorldBuilder.WALL_HEIGHT, -2.28),
	Vector3(-2.62, WorldBuilder.WALL_HEIGHT, -1.78),
	Vector3( 2.62, WorldBuilder.WALL_HEIGHT, -1.78),
]

const WALL_ARCHER_POSTS := [
	Vector3(-6.2,  WorldBuilder.WALL_HEIGHT, -0.52),
	Vector3( 6.2,  WorldBuilder.WALL_HEIGHT, -0.52),
	Vector3(-8.8,  WorldBuilder.WALL_HEIGHT, -0.54),
	Vector3( 8.8,  WorldBuilder.WALL_HEIGHT, -0.54),
	Vector3(-11.4, WorldBuilder.WALL_HEIGHT, -0.55),
	Vector3( 11.4, WorldBuilder.WALL_HEIGHT, -0.55),
	Vector3(-14.0, WorldBuilder.WALL_HEIGHT, -0.55),
	Vector3( 14.0, WorldBuilder.WALL_HEIGHT, -0.55),
	Vector3(-16.6, WorldBuilder.WALL_HEIGHT, -0.55),
	Vector3( 16.6, WorldBuilder.WALL_HEIGHT, -0.55),
	Vector3(-19.4, WorldBuilder.WALL_HEIGHT, -0.55),
	Vector3( 19.4, WorldBuilder.WALL_HEIGHT, -0.55),
	# Extra 64-tier archers (14 total)
	Vector3(-22.4, WorldBuilder.WALL_HEIGHT, -0.58),
	Vector3( 22.4, WorldBuilder.WALL_HEIGHT, -0.58),
	# Extra 80-tier archers (17 total — ALL on WALL_HEIGHT so attackers sweeping the wall can always reach them!)
	Vector3(-25.2, WorldBuilder.WALL_HEIGHT, -0.60),
	Vector3( 25.2, WorldBuilder.WALL_HEIGHT, -0.60),
	Vector3(-7.5,  WorldBuilder.WALL_HEIGHT, -1.12),
	# Custom-army 2nd elevated battlement archer rank (indices 17..27 -> up to 28 simultaneous wall archers!)
	Vector3( 7.5,  WorldBuilder.WALL_HEIGHT, -1.12),
	Vector3(-10.1, WorldBuilder.WALL_HEIGHT, -1.22),
	Vector3( 10.1, WorldBuilder.WALL_HEIGHT, -1.22),
	Vector3(-12.7, WorldBuilder.WALL_HEIGHT, -1.24),
	Vector3( 12.7, WorldBuilder.WALL_HEIGHT, -1.24),
	Vector3(-15.3, WorldBuilder.WALL_HEIGHT, -1.24),
	Vector3( 15.3, WorldBuilder.WALL_HEIGHT, -1.24),
	Vector3(-18.0, WorldBuilder.WALL_HEIGHT, -1.26),
	Vector3( 18.0, WorldBuilder.WALL_HEIGHT, -1.26),
	Vector3(-21.0, WorldBuilder.WALL_HEIGHT, -1.28),
	Vector3( 21.0, WorldBuilder.WALL_HEIGHT, -1.28),
]

# Elite Black-Hooded Watchtower Snipers stationed atop BOTH tallest flanking corner watchtowers (X = +-32m, Y = 12.2m)!
const TOWER_ARCHER_POSTS := [
	Vector3(-31.2, WorldBuilder.TOWER_DECK_Y,  0.55), # West Watchtower Front-Center Embrasure
	Vector3( 31.2, WorldBuilder.TOWER_DECK_Y,  0.55), # East Watchtower Front-Center Embrasure
	Vector3(-33.0, WorldBuilder.TOWER_DECK_Y, -0.65), # West Watchtower Outer-Flank Overlook
	Vector3( 33.0, WorldBuilder.TOWER_DECK_Y, -0.65), # East Watchtower Outer-Flank Overlook
	Vector3(-30.9, WorldBuilder.TOWER_DECK_Y, -1.95), # West Watchtower Rear-Deck Overlook
	Vector3( 30.9, WorldBuilder.TOWER_DECK_Y, -1.95), # East Watchtower Rear-Deck Overlook
]

# Rear Battlement Wall (z = -28.0) Choke & Archer Posts for Dual-Front Ring-Wall Mode (facing -Z!)
const REAR_WALL_MELEE_POSTS := [
	Vector3( 0.00, WorldBuilder.WALL_HEIGHT, -29.50), # Rear Center Captain — corks rear ladder lip
	Vector3(-1.05, WorldBuilder.WALL_HEIGHT, -29.40), # Rear Left Cheek Anchor
	Vector3( 1.05, WorldBuilder.WALL_HEIGHT, -29.40), # Rear Right Cheek Anchor
	Vector3(-0.65, WorldBuilder.WALL_HEIGHT, -28.55), # Rear 2nd Rank Left Guard
	Vector3( 0.65, WorldBuilder.WALL_HEIGHT, -28.55), # Rear 2nd Rank Right Guard
	Vector3(-1.85, WorldBuilder.WALL_HEIGHT, -28.90), # Rear Left Wing Stopper
	Vector3( 1.85, WorldBuilder.WALL_HEIGHT, -28.90), # Rear Right Wing Stopper
]

const REAR_WALL_ARCHER_POSTS := [
	Vector3(-5.6,  WorldBuilder.WALL_HEIGHT, -29.60),
	Vector3( 5.6,  WorldBuilder.WALL_HEIGHT, -29.60),
	Vector3(-8.4,  WorldBuilder.WALL_HEIGHT, -29.60),
	Vector3( 8.4,  WorldBuilder.WALL_HEIGHT, -29.60),
	Vector3(-11.2, WorldBuilder.WALL_HEIGHT, -29.60),
	Vector3( 11.2, WorldBuilder.WALL_HEIGHT, -29.60),
	Vector3(-14.0, WorldBuilder.WALL_HEIGHT, -29.60),
	Vector3( 14.0, WorldBuilder.WALL_HEIGHT, -29.60),
	Vector3(-16.8, WorldBuilder.WALL_HEIGHT, -29.60),
	Vector3( 16.8, WorldBuilder.WALL_HEIGHT, -29.60),
	Vector3(-7.0,  WorldBuilder.WALL_HEIGHT, -28.80),
	Vector3( 7.0,  WorldBuilder.WALL_HEIGHT, -28.80),
]

func _apply_unit_mode_config(u: SiegeUnit, side: String, is_iron_wall: bool, arch_mul: float) -> void:
	if "front_side" in u:
		u.set("front_side", side)
	if "iron_wall_defender" in u:
		u.set("iron_wall_defender", is_iron_wall)
	if "rapid_archer_mul" in u:
		u.set("rapid_archer_mul", arch_mul)
	if side == "rear":
		var ry := PI if u.team == "defender" else 0.0
		u.soldier.facing_yaw = ry
		u.soldier.rotation.y = ry
	if is_iron_wall and u.team == "defender" and u.role == "melee":
		u.soldier.max_hp = maxf(u.soldier.max_hp, 460.0)
		u.soldier.hp = u.soldier.max_hp
		u.soldier.max_shield_hp = maxf(u.soldier.max_shield_hp, 480.0)
		u.soldier.shield_hp = u.soldier.max_shield_hp
	if u.role == "archer":
		# Fire-arrow policy: ONLY Black-Hooded Watchtower Snipers carry lit fire arrows during normal combat;
		# all regular Blue wall/rear archers and all Red archers use normal unlit arrows until [F] Volley!
		var is_black_hood := (u.team == "defender" and u.soldier != null and u.soldier.black_hooded_sniper)
		u._fire_arrows = is_black_hood
		if u.soldier:
			u.soldier.set_fire_arrows_enabled(is_black_hood)

func _target_tower_snipers(n_arch: int) -> int:
	if n_arch <= 2:
		return 0
	if n_arch <= 12:
		return mini(4, n_arch - 2) # 2 per tall flanking tower on 48-man / compact tiers
	return mini(6, n_arch - 4)     # 3 per tall flanking tower on 64-man / 80-man / custom tiers!

func _spawn_garrison() -> void:
	var iron_choke := bool(scale_cfg.get("iron_wall_choke", false))
	var rapid_mul := float(scale_cfg.get("rapid_archer_mul", 1.0))

	if dual_front_mode:
		# Front Wall Garrison (facing +Z)
		var f_melee := mini(int(scale_cfg.get("front_melee", 5)), WALL_MELEE_POSTS.size())
		for idx in range(f_melee):
			var is_front := idx < 3
			var dm := _spawn_unit("defender", "melee", "captain" if is_front else "vanguard", WALL_MELEE_POSTS[idx], 0)
			var hp_val := 390.0 if is_front else 335.0
			dm.soldier.max_hp = hp_val
			dm.soldier.hp = hp_val
			dm.soldier.max_shield_hp = 380.0 if is_front else 320.0
			dm.soldier.shield_hp = dm.soldier.max_shield_hp
			_apply_unit_mode_config(dm, "front", false, 1.0)
		var f_arch_tot := mini(int(scale_cfg.get("front_archers", 11)), WALL_ARCHER_POSTS.size() + TOWER_ARCHER_POSTS.size())
		var f_tower := mini(4, _target_tower_snipers(f_arch_tot))
		for ti in range(f_tower):
			var dt := _spawn_unit("defender", "archer", "ranger", TOWER_ARCHER_POSTS[ti], 0, true)
			_apply_unit_mode_config(dt, "front", false, rapid_mul)
		for ai in range(mini(f_arch_tot - f_tower, WALL_ARCHER_POSTS.size())):
			var da := _spawn_unit("defender", "archer", "ranger", WALL_ARCHER_POSTS[ai], 0, false)
			_apply_unit_mode_config(da, "front", false, rapid_mul)

		# Rear Battlement Wall Garrison (z = -28.0, facing -Z!)
		var r_melee := mini(int(scale_cfg.get("rear_melee", 4)), REAR_WALL_MELEE_POSTS.size())
		for rmi in range(r_melee):
			var is_rfront := rmi < 3
			var rdm := _spawn_unit("defender", "melee", "captain" if is_rfront else "vanguard", REAR_WALL_MELEE_POSTS[rmi], 1)
			var rhp := 390.0 if is_rfront else 335.0
			rdm.soldier.max_hp = rhp
			rdm.soldier.hp = rhp
			rdm.soldier.max_shield_hp = 380.0 if is_rfront else 320.0
			rdm.soldier.shield_hp = rdm.soldier.max_shield_hp
			_apply_unit_mode_config(rdm, "rear", false, 1.0)
		var r_arch := mini(int(scale_cfg.get("rear_archers", 6)), REAR_WALL_ARCHER_POSTS.size())
		for rai in range(r_arch):
			var rda := _spawn_unit("defender", "archer", "ranger", REAR_WALL_ARCHER_POSTS[rai], 1, false)
			_apply_unit_mode_config(rda, "rear", false, rapid_mul)
		return

	# Standard / Custom / Arrow-Storm Single-Front Garrison
	var n_melee := mini(int(scale_cfg.get("def_melee", 6)), WALL_MELEE_POSTS.size())
	for idx in range(n_melee):
		var is_front := idx < 3
		var sk := "captain" if is_front else "vanguard"
		var dm := _spawn_unit("defender", "melee", sk, WALL_MELEE_POSTS[idx], 0)
		var hp_val := (490.0 if is_front else 420.0) if iron_choke else (390.0 if is_front else 335.0)
		dm.soldier.max_hp = hp_val
		dm.soldier.hp = hp_val
		dm.soldier.max_shield_hp = (520.0 if is_front else 440.0) if iron_choke else (380.0 if is_front else 320.0)
		dm.soldier.shield_hp = dm.soldier.max_shield_hp
		_apply_unit_mode_config(dm, "front", iron_choke, 1.0)

	var n_arch_total := mini(int(scale_cfg.get("def_archers", 14)), WALL_ARCHER_POSTS.size() + TOWER_ARCHER_POSTS.size())
	var n_tower := _target_tower_snipers(n_arch_total)
	for ti in range(n_tower):
		var dt := _spawn_unit("defender", "archer", "ranger", TOWER_ARCHER_POSTS[ti], 0, true)
		_apply_unit_mode_config(dt, "front", false, rapid_mul)
	var n_wall_arch := mini(n_arch_total - n_tower, WALL_ARCHER_POSTS.size())
	for ai in range(n_wall_arch):
		var da := _spawn_unit("defender", "archer", "ranger", WALL_ARCHER_POSTS[ai], 0, false)
		_apply_unit_mode_config(da, "front", false, rapid_mul)

func _start_wave(w_num: int, instant_vanguard := false) -> void:
	wave = w_num
	boss_spawned = false
	var w_tbl: Array = active_wave_counts if not active_wave_counts.is_empty() else (WAVE_COUNTS_VET if GameSettings.is_veteran() else WAVE_COUNTS)
	wave_remaining_to_spawn = int(w_tbl[clampi(w_num - 1, 0, w_tbl.size() - 1)])
	spawn_timer = (1.05 if GameSettings.is_veteran() else 1.30) * active_spawn_cd_mul

	if instant_vanguard:
		var spawned_init := 0
		# Immediate grand siege action across all 3 ladders + flanking human gate-choppers + valley pavise archers!
		var p_crest := Vector3(-0.3, WorldBuilder.WALL_HEIGHT, -0.45)
		var u_crest := _spawn_unit("attacker", "melee", "raider", p_crest, 0)
		u_crest.ai_state = "duel"
		_apply_unit_mode_config(u_crest, "front", false, 1.0)
		spawned_init += 1
		# Climbers packed cleanly in 2 tight Mount-&-Blade columns up the 2.4m narrow central ladder (excess start at foot apron -> steady assault flow!)
		var n_climb := int(scale_cfg.get("init_climbers", 15))
		var n_lads := maxi(1, WorldBuilder.LADDERS.size())
		for ci in range(n_climb):
			var lad_i := ci % n_lads
			var lad: Dictionary = WorldBuilder.LADDERS[lad_i]
			var lane_slot := -0.5 if (ci % 2 == 0) else 0.5 # 2 crisp columns inside 2.4m ladder!
			var tier_slot := int(ci / 2)
			var on_ramp := ci < 8
			var z_mid := (clampf(3.0 + float(tier_slot) * 2.15 + randf_range(-0.15, 0.15), 2.8, 11.2)) if on_ramp else (12.0 + float(tier_slot - 4) * 1.45 + randf_range(-0.2, 0.2))
			var lx: float = float(lad["x"]) + lane_slot * (1.15 if on_ramp else 2.2) + randf_range(-0.10, 0.10)
			var y_mid := WorldNavigation.sample_ground_y(get_world_3d(), lx, z_mid, WorldBuilder.WALL_HEIGHT + 1.5, 4.5 if on_ramp else 0.0)
			var sk := "raider" if randf() < 0.55 else "vanguard"
			var climber := _spawn_unit("attacker", "melee", sk, Vector3(lx, y_mid, z_mid), lad_i)
			climber.ladder_lane_off = clampf(lane_slot * 0.62, -0.34, 0.34)
			climber.ai_state = "climb" if on_ramp else "advance"
			climber.soldier.raising_shield = true
			spawned_init += 1
		# Flanking Vanguard infantry charging straight toward the central siege ladder (outer gate is indestructible -> never gate_breacher!)
		var all_choppers := [
			Vector2(-4.1, 13.5), Vector2(4.1, 13.8),
			Vector2(-4.8, 15.8), Vector2(4.8, 16.0),
			Vector2(-3.9, 17.8), Vector2(3.9, 18.0),
		]
		var n_chop := mini(int(scale_cfg.get("init_choppers", 5)), all_choppers.size())
		for ci in range(n_chop):
			var cs: Vector2 = all_choppers[ci]
			var gy := WorldNavigation.sample_ground_y(get_world_3d(), cs.x, cs.y, 12.0, 0.0)
			var chopper := _spawn_unit("attacker", "melee", "raider" if (ci % 2 == 0) else "vanguard", Vector3(cs.x, gy, cs.y), 0)
			chopper.gate_breacher = false
			chopper.ladder_lane_off = (-0.32 if cs.x < 0.0 else 0.32) * (0.65 if ci < 2 else 1.15)
			spawned_init += 1
		# Valley Pavise Enemy Archers providing immediate long-range crossing arcs!
		var all_e_arch := [-21.0, -12.0, -4.5, 7.5, 18.5, -16.5, 13.5, 2.0, -25.0, 24.0, -8.2, 10.2]
		var n_earch := mini(int(scale_cfg.get("init_archers", 7)), all_e_arch.size())
		for ei in range(n_earch):
			var ax := float(all_e_arch[ei])
			var az := 24.5 + (2.4 if ei >= 5 else 0.0) + (2.2 if ei >= 8 else 0.0)
			var ay := WorldNavigation.sample_ground_y(get_world_3d(), ax, az, 12.0, 0.0)
			var fa := _spawn_unit("attacker", "archer", "ranger", Vector3(ax, ay, az), 0)
			_apply_unit_mode_config(fa, "front", false, 1.0)
			spawned_init += 1
		# Valley Advance Shield-Men charging across the open valley straight into the sweeping flaming arrow storm!
		var all_v_xs := [-5.6, 0.0, 5.6, -3.2, 3.2, -7.8, 7.8, -1.8, 1.8, -4.6, 4.6, 0.4, -10.4, 10.4, -6.4, 6.4, -2.5, 2.5]
		var n_val := mini(int(scale_cfg.get("init_valley", 9)), all_v_xs.size())
		for vi in range(n_val):
			var vx := float(all_v_xs[vi])
			var vz := randf_range(15.2, 23.0) + float(int(vi / 3)) * 2.4
			var vy := WorldNavigation.sample_ground_y(get_world_3d(), vx, vz, 12.0, 0.0)
			_spawn_unit("attacker", "melee", "raider" if (vi % 2 == 1) else "vanguard", Vector3(vx, vy, vz), 0)
			spawned_init += 1

		# Dual-Front Rear Siege Vanguard (simultaneous assault on Rear Battlement Wall at z = -28.0!)
		if dual_front_mode:
			var r_crest := _spawn_unit("attacker", "melee", "raider", Vector3(0.3, WorldBuilder.WALL_HEIGHT, -30.15), 1)
			r_crest.ai_state = "duel"
			_apply_unit_mode_config(r_crest, "rear", false, 1.0)
			spawned_init += 1
			var n_rclimb := int(scale_cfg.get("rear_init_climbers", 8))
			for rci in range(n_rclimb):
				var lane_s := -0.5 if (rci % 2 == 0) else 0.5
				var tier_s := int(rci / 2)
				var on_rramp := rci < 6
				var rz_mid := (clampf(-33.2 - float(tier_s) * 2.25 + randf_range(-0.15, 0.15), -41.4, -33.0)) if on_rramp else (-42.3 - float(tier_s - 3) * 1.50 + randf_range(-0.2, 0.2))
				var rlx := lane_s * (1.20 if on_rramp else 2.2) + randf_range(-0.10, 0.10)
				var ry_mid := WorldNavigation.sample_ground_y(get_world_3d(), rlx, rz_mid, WorldBuilder.WALL_HEIGHT + 1.5, 4.5 if on_rramp else 0.0)
				var r_cl := _spawn_unit("attacker", "melee", "raider" if randf() < 0.55 else "vanguard", Vector3(rlx, ry_mid, rz_mid), 1)
				r_cl.ladder_lane_off = clampf(lane_s * 0.62, -0.34, 0.34)
				r_cl.ai_state = "climb" if on_rramp else "advance"
				r_cl.soldier.raising_shield = true
				_apply_unit_mode_config(r_cl, "rear", false, 1.0)
				spawned_init += 1
			var rear_arch_xs := [-14.0, -6.5, 6.5, 14.0, -10.2, 10.2]
			var n_rarch := mini(int(scale_cfg.get("rear_init_archers", 3)), rear_arch_xs.size())
			for rei in range(n_rarch):
				var rax := float(rear_arch_xs[rei])
				var raz := -50.5 - (2.2 if rei >= 4 else 0.0)
				var ray := WorldNavigation.sample_ground_y(get_world_3d(), rax, raz, 12.0, 0.0)
				var ra := _spawn_unit("attacker", "archer", "ranger", Vector3(rax, ray, raz), 1)
				_apply_unit_mode_config(ra, "rear", false, 1.0)
				spawned_init += 1
			var rear_v_xs := [-5.4, 0.0, 5.4, -3.0, 3.0, -8.0, 8.0, -1.6, 1.6, -4.4, 4.4]
			var n_rval := mini(int(scale_cfg.get("rear_init_valley", 6)), rear_v_xs.size())
			for rvi in range(n_rval):
				var rvx := float(rear_v_xs[rvi])
				var rvz := randf_range(-51.5, -44.5) - float(int(rvi / 3)) * 2.0
				var rvy := WorldNavigation.sample_ground_y(get_world_3d(), rvx, rvz, 12.0, 0.0)
				var rv := _spawn_unit("attacker", "melee", "raider" if (rvi % 2 == 1) else "vanguard", Vector3(rvx, rvy, rvz), 1)
				_apply_unit_mode_config(rv, "rear", false, 1.0)
				spawned_init += 1
		if not atk_endless:
			wave_remaining_to_spawn = maxi(0, wave_remaining_to_spawn - spawned_init)

func _spawn_unit(team: String, role: String, skin: String, pos: Vector3, ladder_i: int, is_tower_sniper := false) -> SiegeUnit:
	var pkey := "%s|%s%s" % [team, skin, "_hood" if is_tower_sniper else ""]
	var u: SiegeUnit = null
	if _unit_pool.has(pkey):
		var arr: Array = _unit_pool[pkey]
		while not arr.is_empty() and u == null:
			var cand = arr.pop_back()
			if is_instance_valid(cand):
				u = cand as SiegeUnit
	if u != null:
		u.tower_sniper = is_tower_sniper
		u.revive_from_pool(role, pos, ladder_i)
	else:
		u = SiegeUnit.new()
		add_child(u)
		u.setup(world, pbr, audio, vfx, fire_fx, team, role, skin, pos, ladder_i, is_tower_sniper)
	u.unit_slot_id = _next_slot_id
	_next_slot_id += 1
	units.append(u)
	return u

func _recycle_unit(u: SiegeUnit) -> void:
	if u == active_rescuer:
		active_rescuer = null
	var pkey := "%s|%s%s" % [u.team, u.skin_key, "_hood" if u.tower_sniper else ""]
	var arr: Array = _unit_pool.get(pkey, [])
	if arr.size() < MAX_POOL_PER_KEY:
		u.deactivate_to_pool()
		arr.append(u)
		_unit_pool[pkey] = arr
	else:
		u.cleanup_before_free()
		u.queue_free()

func _pick_open_post(posts: Array, max_n: int, role_filter: String, front_filter := "") -> int:
	var n := mini(max_n, posts.size())
	if n <= 0:
		return 0
	var best_idx := 0
	var best_d2 := -1.0
	for pi in range(n):
		var slot_p: Vector3 = posts[pi]
		var nearest_d2 := 1e9
		for u in units:
			if is_instance_valid(u) and not u.dead and u.team == "defender" and u.role == role_filter:
				if front_filter != "" and ("front_side" in u) and String(u.get("front_side")) != front_filter:
					continue
				var d2 := u.post_pos.distance_squared_to(slot_p)
				if d2 < nearest_d2:
					nearest_d2 = d2
		if nearest_d2 > best_d2:
			best_d2 = nearest_d2
			best_idx = pi
	return best_idx

func _spawn_defender_reinforcement() -> void:
	# Continuous slower Blue garrison reinforcements climbing up from the inner keep / rear oak stairs!
	if siege_phase == "courtyard":
		var target_km := int(scale_cfg.get("keep_def_melee", 6))
		var alive_km := count_alive("defender", "melee")
		var side := -1.0 if (_def_stair_cursor % 2 == 0) else 1.0
		_def_stair_cursor += 1
		var sp := Vector3(side * randf_range(2.2, 4.2), 0.08, -17.4)
		if alive_km < target_km:
			var kg := _spawn_unit("defender", "melee", "vanguard", sp, 0)
			kg.soldier.max_hp = 285.0
			kg.soldier.hp = 285.0
			kg.tactical_order = "courtyard"
			kg.post_pos = Vector3(side * randf_range(2.2, 5.0), 0.08, randf_range(-13.2, -9.8))
		else:
			var ka := _spawn_unit("defender", "archer", "ranger", sp, 0)
			ka.tactical_order = "courtyard"
			ka.post_pos = Vector3(side * randf_range(1.6, 5.0), 0.08, randf_range(-10.2, -8.8))
		def_reinforcements_spawned += 1
		return

	var iron_choke := bool(scale_cfg.get("iron_wall_choke", false))
	var rapid_mul := float(scale_cfg.get("rapid_archer_mul", 1.0))

	if dual_front_mode:
		var f_def_cap := int(scale_cfg.get("front_def", 16))
		var r_def_cap := int(scale_cfg.get("rear_def", 10))
		var f_alive := count_alive_on_front("defender", "front")
		var r_alive := count_alive_on_front("defender", "rear")
		var spawn_rear := (r_alive < r_def_cap) and (f_alive >= f_def_cap or float(r_alive) / maxf(1.0, float(r_def_cap)) < float(f_alive) / maxf(1.0, float(f_def_cap)))
		if spawn_rear:
			var r_tm := mini(int(scale_cfg.get("rear_melee", 4)), REAR_WALL_MELEE_POSTS.size())
			var r_ta := mini(int(scale_cfg.get("rear_archers", 6)), REAR_WALL_ARCHER_POSTS.size())
			var r_am := count_alive_on_front("defender", "rear", "melee")
			var r_side := -1.0 if (_rear_def_cursor % 2 == 0) else 1.0
			_rear_def_cursor += 1
			var r_sp := Vector3(r_side * 19.6, WorldBuilder.WALL_HEIGHT, -27.2)
			if r_am < r_tm:
				var rslot := _pick_open_post(REAR_WALL_MELEE_POSTS, r_tm, "melee", "rear")
				var is_rf := rslot < 3
				var rdm := _spawn_unit("defender", "melee", "captain" if is_rf else "vanguard", r_sp, 1)
				var rhp := 390.0 if is_rf else 335.0
				rdm.soldier.max_hp = rhp
				rdm.soldier.hp = rhp
				rdm.soldier.max_shield_hp = 380.0 if is_rf else 320.0
				rdm.soldier.shield_hp = rdm.soldier.max_shield_hp
				rdm.post_pos = REAR_WALL_MELEE_POSTS[rslot]
				rdm.tactical_order = garrison_order
				_apply_unit_mode_config(rdm, "rear", false, 1.0)
			else:
				var raslot := _pick_open_post(REAR_WALL_ARCHER_POSTS, r_ta, "archer", "rear")
				var rda := _spawn_unit("defender", "archer", "ranger", r_sp, 1, false)
				rda.post_pos = REAR_WALL_ARCHER_POSTS[raslot]
				_apply_unit_mode_config(rda, "rear", false, rapid_mul)
			def_reinforcements_spawned += 1
			return

	var target_m := mini(int(scale_cfg.get("front_melee" if dual_front_mode else "def_melee", 6)), WALL_MELEE_POSTS.size())
	var target_a_tot := mini(int(scale_cfg.get("front_archers" if dual_front_mode else "def_archers", 14)), WALL_ARCHER_POSTS.size() + TOWER_ARCHER_POSTS.size())
	var target_tw := mini(4, _target_tower_snipers(target_a_tot)) if dual_front_mode else _target_tower_snipers(target_a_tot)
	var target_wall_a := mini(target_a_tot - target_tw, WALL_ARCHER_POSTS.size())
	var alive_m := count_alive_on_front("defender", "front", "melee") if dual_front_mode else count_alive("defender", "melee")
	var alive_tw := 0
	for u in units:
		if is_instance_valid(u) and not u.dead and u.team == "defender" and u.tower_sniper:
			alive_tw += 1
	var stair_x := -11.5 if (_def_stair_cursor % 2 == 0) else 11.5
	_def_stair_cursor += 1
	var spawn_pt := Vector3(stair_x + randf_range(-0.55, 0.55), WorldBuilder.WALL_HEIGHT, -3.65)
	if alive_m < target_m:
		var slot_i := _pick_open_post(WALL_MELEE_POSTS, target_m, "melee", "front" if dual_front_mode else "")
		var is_front := slot_i < 3
		var dm := _spawn_unit("defender", "melee", "captain" if is_front else "vanguard", spawn_pt, 0)
		var hp_val := (490.0 if is_front else 420.0) if iron_choke else (390.0 if is_front else 335.0)
		dm.soldier.max_hp = hp_val
		dm.soldier.hp = hp_val
		dm.soldier.max_shield_hp = (520.0 if is_front else 440.0) if iron_choke else (380.0 if is_front else 320.0)
		dm.soldier.shield_hp = dm.soldier.max_shield_hp
		dm.post_pos = WALL_MELEE_POSTS[slot_i]
		dm.tactical_order = garrison_order
		_apply_unit_mode_config(dm, "front", iron_choke, 1.0)
	elif alive_tw < target_tw:
		var slot_tw := _pick_open_post(TOWER_ARCHER_POSTS, target_tw, "archer", "front" if dual_front_mode else "")
		var tw_p: Vector3 = TOWER_ARCHER_POSTS[slot_tw]
		var tw_spawn := Vector3(-24.2 if tw_p.x < 0.0 else 24.2, WorldBuilder.WALL_HEIGHT, -2.1)
		var dt := _spawn_unit("defender", "archer", "ranger", tw_spawn, 0, true)
		dt.post_pos = tw_p
		_apply_unit_mode_config(dt, "front", false, rapid_mul)
	elif target_wall_a > 0:
		var slot_a := _pick_open_post(WALL_ARCHER_POSTS, target_wall_a, "archer", "front" if dual_front_mode else "")
		var da := _spawn_unit("defender", "archer", "ranger", spawn_pt, 0, false)
		da.post_pos = WALL_ARCHER_POSTS[slot_a]
		_apply_unit_mode_config(da, "front", false, rapid_mul)
	def_reinforcements_spawned += 1

func _spawn_wave_attacker() -> void:
	if siege_phase == "courtyard":
		_spawn_courtyard_invader()
		return
	var is_boss := false
	if atk_endless:
		if kills >= _endless_boss_kills_mark:
			_endless_boss_kills_mark = kills + 55
			is_boss = true
	else:
		is_boss = (wave == max_waves and not boss_spawned and wave_remaining_to_spawn <= 4)
	if is_boss:
		boss_spawned = true
		var bx := 0.4
		var bz := 18.5
		var bp := Vector3(bx, world._sample_valley_y(bx, bz), bz)
		var boss := _spawn_unit("attacker", "boss", "captain", bp, 0)
		_apply_unit_mode_config(boss, "front", false, 1.0)
		audio.play_2d("warhorn", -2.5, 0.84)
		audio.call_out("host", bp, 0.85)
		announce(GameSettings.t("🔥 强敌来袭！红队【攻城铁壁百夫长】率重甲精锐直扑中路云梯！", "BOSS INCOMING! Red Iron Centurion storms the central ramp!"), 5.5)
		return

	if dual_front_mode:
		var f_atk_cap := int(scale_cfg.get("front_atk", 36))
		var r_atk_cap := int(scale_cfg.get("rear_atk", 18))
		var f_alive_r := count_alive_on_front("attacker", "front")
		var r_alive_r := count_alive_on_front("attacker", "rear")
		var spawn_rear_atk := (r_alive_r < r_atk_cap) and (f_alive_r >= f_atk_cap or float(r_alive_r) / maxf(1.0, float(r_atk_cap)) < float(f_alive_r) / maxf(1.0, float(f_atk_cap)))
		if spawn_rear_atk:
			var r_arch_alive := count_alive_on_front("attacker", "rear", "archer")
			var r_arch_max := int(scale_cfg.get("rear_atk_archers", 3))
			if r_arch_alive < r_arch_max and randf() < 0.22:
				var rax := randf_range(-16.0, 16.0)
				var raz := randf_range(-54.5, -48.0)
				var rstart_z := maxf(raz - 4.0, -59.0)
				var rau := _spawn_unit("attacker", "archer", "ranger", Vector3(rax, world._sample_valley_y(rax, rstart_z), rstart_z), 1)
				rau.post_pos = Vector3(rax, world._sample_valley_y(rax, raz), raz)
				_apply_unit_mode_config(rau, "rear", false, 1.0)
				return
			var rsx := randf_range(-9.5, 9.5)
			var rsz := randf_range(-59.5, -49.5)
			var rsy := WorldNavigation.sample_ground_y(get_world_3d(), rsx, rsz, 12.0, 0.0)
			var rmu := _spawn_unit("attacker", "melee", "raider" if randf() < 0.54 else "vanguard", Vector3(rsx, rsy, rsz), 1)
			_apply_unit_mode_config(rmu, "rear", false, 1.0)
			return

	var cur_archers := count_alive_on_front("attacker", "front", "archer") if dual_front_mode else count_alive("attacker", "archer")
	var max_atk_archers := int(scale_cfg.get("front_atk_archers", 5)) if dual_front_mode else int(scale_cfg.get("atk_archers_vet", 9) if GameSettings.is_veteran() else scale_cfg.get("atk_archers_std", 8))
	if cur_archers < max_atk_archers and randf() < 0.22:
		var ax := randf_range(-20.0, 20.0)
		var az := randf_range(21.0, 28.5)
		var start_z := minf(az + 4.0, 31.0)
		var u := _spawn_unit("attacker", "archer", "ranger", Vector3(ax, world._sample_valley_y(ax, start_z), start_z), 0)
		u.post_pos = Vector3(ax, world._sample_valley_y(ax, az), az)
		_apply_unit_mode_config(u, "front", false, 1.0)
		return

	var lad_n := maxi(1, WorldBuilder.LADDERS.size())
	var lad_i := _next_ladder_cursor % lad_n
	_next_ladder_cursor += 1
	if lad_n > 1:
		var counts: Array[int] = []
		counts.resize(lad_n)
		for u in units:
			if not u.dead and u.team == "attacker" and u.role != "archer":
				counts[clampi(u.ladder_idx, 0, lad_n - 1)] += 1
		var min_c: int = counts[0]
		for c_val in counts:
			min_c = mini(min_c, c_val)
		if counts[lad_i] > min_c + 1:
			for ci in range(lad_n):
				if counts[ci] == min_c:
					lad_i = ci
					break
	var lad: Dictionary = WorldBuilder.LADDERS[lad_i]
	var sx: float = float(lad["x"]) + randf_range(-9.5, 9.5)
	var sz: float = float(lad["foot_z"]) + randf_range(8.5, 22.0)
	var sk := "raider" if randf() < 0.54 else "vanguard"
	var sy := WorldNavigation.sample_ground_y(get_world_3d(), sx, sz, 12.0, 0.0)
	var fu := _spawn_unit("attacker", "melee", sk, Vector3(sx, sy, sz), lad_i)
	_apply_unit_mode_config(fu, "front", false, 1.0)

func _spawn_courtyard_invader() -> void:
	# Phase 2 (Inner Courtyard Last Stand): Red invaders pour over the conquered battlements down BOTH inner oak stairs (x=+-11.5)!
	var side := -1.0 if (_next_ladder_cursor % 2 == 0) else 1.0
	_next_ladder_cursor += 1
	var is_boss := (not boss_spawned and wave_remaining_to_spawn <= 6)
	if is_boss:
		boss_spawned = true
		var bp := Vector3(-11.5, WorldBuilder.WALL_HEIGHT, -3.6)
		_spawn_unit("attacker", "boss", "captain", bp, 0)
		audio.play_2d("warhorn", -2.5, 0.82)
		audio.call_out("host", bp, 0.85)
		announce(GameSettings.t("🔥 死战警报！红队【攻城铁壁百夫长】率精锐顺西侧橡木梯杀入内城！", "BOSS ALERT! Red Iron Centurion charges down the West Oak Stairs!"), 5.0)
		return
	var cur_arch := count_alive("attacker", "archer")
	var max_arch := maxi(3, int(scale_cfg.get("keep_def_archers", 4)))
	if cur_arch < max_arch and randf() < 0.22:
		var ap := Vector3(side * 11.5 + randf_range(-0.6, 0.6), WorldBuilder.WALL_HEIGHT, -3.8)
		var ua := _spawn_unit("attacker", "archer", "ranger", ap, 0)
		ua.post_pos = Vector3(side * randf_range(8.5, 11.4), 0.12, randf_range(-12.5, -7.8))
		return
	var sk := "raider" if randf() < 0.55 else "vanguard"
	# Alternate top stair landing & mid-stairway entry so BOTH inner oak staircases stream smoothly without crowding!
	var use_mid := (_next_ladder_cursor % 3 == 0)
	var sp := Vector3(side * 11.5 + randf_range(-0.65, 0.65), 4.6 if use_mid else WorldBuilder.WALL_HEIGHT, -9.6 if use_mid else -3.5)
	if use_mid:
		sp.y = WorldNavigation.sample_ground_y(get_world_3d(), sp.x, sp.z, WorldBuilder.WALL_HEIGHT + 1.0, 4.5)
	_spawn_unit("attacker", "melee", sk, sp, 0)

func start_inner_courtyard_stand() -> void:
	# Triggered automatically when EVERY wall defender + Player have fallen on the battlements (or [Space] skip while spectating)!
	if siege_phase == "courtyard" or battle_result != "":
		return
	# CRITICAL ANTI-CRASH GUARD: NEVER mutate `units` re-entrantly while `step()` is iterating `units`!
	# Defer by 0 frames to right after the unit loop finishes on this exact same tick!
	if _stepping_units:
		_pending_courtyard_stand = true
		return
	_pending_courtyard_stand = false
	siege_phase = "courtyard"
	wall_spectate = false
	keep_capture = 0.0
	garrison_order = "courtyard"
	volley_cd = 0.0
	_oil_active_t = 0.0
	_pending_wing_volley.clear()
	_spawn_queue.clear()
	arrows.clear_all()
	if fire_fx:
		fire_fx.clear_all()

	# 1. Cleanly recycle dead corpses & any remaining Phase 1 wall defenders (so Blue starts fresh as Inner Keep Royal Guard!)
	#    Cap immediate Phase 2 Red vanguard to keep_init_red & fold excess valley attackers into stair reinforcements (prevents 43-man instant dump!).
	var init_red_cap := int(scale_cfg.get("keep_init_red", 18))
	var alive_red := 0
	var carried_red := 0
	var red_idx := 0
	for i in range(units.size() - 1, -1, -1):
		var u: SiegeUnit = units[i]
		if u.dead or u.team == "defender":
			units.remove_at(i)
			_recycle_unit(u)
		else:
			carried_red += 1
			if alive_red >= init_red_cap:
				units.remove_at(i)
				_recycle_unit(u)
				continue
			alive_red += 1
			var side := -1.0 if (red_idx % 2 == 0) else 1.0
			var tier_row := int(red_idx / 2)
			red_idx += 1
			# Spread starting Red invaders cleanly along conquered rampart & twin inner stair entries (x=+-11.5) for staggered realistic assault!
			var slot_x := side * (11.5 + float((tier_row % 3) - 1) * 0.85)
			var slot_z := -2.0 - float(tier_row % 4) * 0.65
			u.teleport_to(Vector3(slot_x, WorldBuilder.WALL_HEIGHT, slot_z))
			if u.role == "archer":
				u.post_pos = Vector3(side * randf_range(8.5, 11.4), 0.12, randf_range(-12.5, -7.8))
			u._repath_t = 0.0

	# 2. Compute decisive Phase 2 Red invader army pool (carry over remaining siege force, or Endless!)
	if atk_endless:
		wave = max_waves
		wave_remaining_to_spawn = 9999
	else:
		var rem_total := wave_remaining_to_spawn
		for wi in range(wave, active_wave_counts.size()):
			rem_total += int(active_wave_counts[wi])
		var k_min := int(scale_cfg.get("keep_atk_min", 30))
		var k_max := int(scale_cfg.get("keep_atk_max", 42))
		var target_phase2_total := clampi(rem_total + carried_red, k_min, k_max)
		wave = max_waves
		wave_remaining_to_spawn = maxi(4, target_phase2_total - alive_red)
	if not def_endless:
		def_remaining_to_spawn = mini(def_remaining_to_spawn, 10)
	def_spawn_timer = maxf(6.5, def_spawn_cd * 1.25)
	spawn_timer = 1.25

	# Ensure immediate thrilling stair-pour pressure if fewer than 10 Red attackers survived Phase 1!
	var init_pour := mini(wave_remaining_to_spawn, maxi(0, 12 - alive_red))
	for _pi in range(init_pour):
		_spawn_courtyard_invader()
		if not atk_endless:
			wave_remaining_to_spawn -= 1

	# 3. Spawn Inner Keep Royal Guard Reserve shielding the West/East/North stair approaches around the Royal Keep Banner (0, 0, -11.5)!
	var n_km := int(scale_cfg.get("keep_def_melee", 6))
	var n_ka := int(scale_cfg.get("keep_def_archers", 8))
	for mi in range(n_km):
		var frac := (float(mi) / maxf(1.0, float(n_km - 1))) - 0.5
		# Protective 220-degree horseshoe wrapping West, North & East flanks facing the twin inner oak staircases!
		var ang := frac * 3.55
		var rad := 4.4 + float(mi % 2) * 1.05
		var kp := Vector3(sin(ang) * rad * 1.25, 0.05, -11.5 - cos(ang) * rad * 0.85)
		var sk := "captain" if (mi == 0 or mi == n_km - 1 or mi == int(n_km / 2)) else "vanguard"
		var kg := _spawn_unit("defender", "melee", sk, kp, 0)
		kg.soldier.max_hp = 285.0
		kg.soldier.hp = 285.0
		kg.tactical_order = "courtyard"
		kg.post_pos = kp
	for ai in range(n_ka):
		var row := ai % 2
		var col_i := int(ai / 2)
		var cols_in_row := int((n_ka + (1 - row)) / 2)
		var ax := lerpf(-5.2, 5.2, float(col_i) / maxf(1.0, float(cols_in_row - 1)))
		var ap := Vector3(ax, 0.05, -8.8 - float(row) * 1.35)
		var ka := _spawn_unit("defender", "archer", "ranger", ap, 0)
		ka.tactical_order = "courtyard"
		ka.post_pos = ap

	# 4. Respawn Player Commander at full strength beside the Royal Keep Banner!
	player.respawn_in_courtyard()

	audio.play_bgm("courtyard")
	audio.play_2d("warhorn", -1.5, 0.78)
	audio.play_commander("evt_wall_lost", 800, true)
	audio.call_out("host", Vector3(0.0, 2.5, -9.0), 0.90)
	announce(GameSettings.t(
		"🔥 城墙已全线失守！残余精锐退守内城王旗，展开最终【内城守卫战】！（歼灭 %d 名红军即可翻盘）",
		"THE WALL HAS FALLEN! Final Stand at the Inner Keep Banner — slay all %d invaders to turn the tide!"
	) % (count_alive("attacker") + wave_remaining_to_spawn), 6.2)

func count_alive(team: String, role_filter := "") -> int:
	var n := 0
	for u in units:
		if is_instance_valid(u) and not u.dead and u.team == team:
			if role_filter == "" or u.role == role_filter:
				n += 1
	return n

func count_alive_on_front(team: String, side: String, role_filter := "") -> int:
	var n := 0
	for u in units:
		if is_instance_valid(u) and not u.dead and u.team == team:
			var u_side := String(u.get("front_side")) if ("front_side" in u) else "front"
			if u_side != side:
				continue
			if role_filter == "" or u.role == role_filter:
				n += 1
	return n

func get_dual_front_stats() -> Dictionary:
	var fb := 0
	var fr := 0
	var rb := 0
	var rr := 0
	for u in units:
		if not is_instance_valid(u) or u.dead:
			continue
		var u_side := String(u.get("front_side")) if ("front_side" in u) else "front"
		if u_side == "rear":
			if u.team == "defender": rb += 1
			else: rr += 1
		else:
			if u.team == "defender": fb += 1
			else: fr += 1
	return {
		"enabled": dual_front_mode,
		"tier": int(scale_cfg.get("dual_front_tier", GameSettings.dual_front_tier)),
		"front_blue": fb,
		"front_red": fr,
		"rear_blue": rb,
		"rear_red": rr,
		"active_front": active_front,
		"dormant_count": _dormant_count,
		"front_dormant_count": _front_dormant_count,
		"rear_dormant_count": _rear_dormant_count,
	}

func trigger_all_wall_volley() -> bool:
	if volley_cd > 0.0 or battle_result != "":
		return false
	var living_archers: Array[SiegeUnit] = []
	for u in units:
		if not u.dead and u.team == "defender" and u.role == "archer":
			living_archers.append(u)
	if living_archers.is_empty():
		announce(GameSettings.t("⚠ 城墙弓手已尽数阵亡，无法执行全城齐射！", "All allied archers have fallen — Volley unavailable!"), 2.8)
		return false

	volley_cd = 7.5 if arrow_storm_mode else 10.0
	var player_ignited := false
	if player != null and not player.dead and player.has_method("ignite_fire_arrows_for_volley"):
		player_ignited = bool(player.call("ignite_fire_arrows_for_volley"))
	var targets: Array[SiegeUnit] = []
	var valley_targets: Array[SiegeUnit] = []
	var rear_targets: Array[SiegeUnit] = []
	for u in units:
		if not u.dead and u.team == "attacker":
			var u_side := String(u.get("front_side")) if ("front_side" in u) else "front"
			if dual_front_mode and u_side == "rear":
				rear_targets.append(u)
			else:
				targets.append(u)
				if u.global_position.z > 6.5:
					valley_targets.append(u)
	var arc_pool: Array[SiegeUnit] = valley_targets if not valley_targets.is_empty() else targets

	# 1. Near-wall real living defender archers visibly turn, draw & loose ONE sweeping "万箭齐发" curtain!
	#    In Dual-Front mode, throttle dormant-front archer volley shots to 1/4 rate to save RX 590 CPU/GPU!
	for ai in range(living_archers.size()):
		var arch: SiegeUnit = living_archers[ai]
		var a_side := String(arch.get("front_side")) if ("front_side" in arch) else "front"
		if dual_front_mode and siege_phase == "wall" and a_side != active_front and (ai % 4 != 0):
			continue
		var tgt_pt: Vector3
		if dual_front_mode and a_side == "rear":
			tgt_pt = Vector3(randf_range(-6.5, 6.5), 1.2, randf_range(-54.0, -39.0))
			if not rear_targets.is_empty():
				var rtu: SiegeUnit = rear_targets[ai % rear_targets.size()]
				tgt_pt = rtu.get_chest_pos() + Vector3(randf_range(-0.9, 0.9), 0.0, randf_range(-0.9, 0.9))
		else:
			tgt_pt = Vector3(randf_range(-6.0, 6.0), 1.2, randf_range(14.0, 32.0))
			if not arc_pool.is_empty():
				var tu: SiegeUnit = arc_pool[ai % arc_pool.size()]
				tgt_pt = tu.get_chest_pos() + Vector3(randf_range(-0.9, 0.9), 0.0, randf_range(-0.9, 0.9))
		arch.order_volley_shot(tgt_pt, 0.06 + randf_range(0.0, 0.16))
		volley_archer_orders_issued += 1

	# 2. High-arc flanking watchtower & rampart layered flaming sky-curtain salvos!
	if siege_phase != "courtyard":
		if arrow_storm_mode:
			# ARROW-STORM MODE: 3 dense staggered waves totaling 80-100+ simultaneous arcing flaming arrows!
			var storm_xs := [-32.0, -29.0, -25.0, -21.5, -18.5, -15.5, -12.5, -9.5, -6.5, -3.5, 3.5, 6.5, 9.5, 12.5, 15.5, 18.5, 21.5, 25.0, 29.0, 32.0]
			var wave_delays := [0.06, 0.34, 0.66]
			for w_idx in range(wave_delays.size()):
				var base_d: float = float(wave_delays[w_idx])
				for wi in range(storm_xs.size()):
					if w_idx == 0 and (wi % 2 == 1):
						continue # Wave 1 pairs with all 24 real archers; Waves 2 & 3 unleash full 20+20 dense sky waves!
					var sx: float = float(storm_xs[wi]) + randf_range(-0.6, 0.6)
					var sy: float = WorldBuilder.TOWER_DECK_Y + 1.55 if absf(sx) > 25.5 else WorldBuilder.WALL_HEIGHT + 1.55
					var orig := Vector3(sx, sy, -0.5)
					var tgt_s := Vector3(randf_range(-7.5, 7.5), 1.2, randf_range(11.0, 34.0))
					if not targets.is_empty():
						var pool_use: Array[SiegeUnit] = targets if (w_idx == 1 and wi % 3 == 0) else arc_pool
						if not pool_use.is_empty():
							var tus: SiegeUnit = pool_use[(living_archers.size() + wi + w_idx * 7) % pool_use.size()]
							tgt_s = tus.get_chest_pos() + Vector3(randf_range(-1.3, 1.3), 0.0, randf_range(-1.3, 1.3))
					_pending_wing_volley.append({
						"delay": base_d + randf_range(0.0, 0.16),
						"orig": orig,
						"target": tgt_s,
						"front_side": "front",
					})
			# Extra dense central ladder-choke harvest wave (18 flaming arrows plunging into surging climbers!)
			for ci in range(18):
				var cx := lerpf(-22.0, 22.0, float(ci) / 17.0)
				var corig := Vector3(cx, WorldBuilder.WALL_HEIGHT + 1.55, -0.5)
				var ctgt := Vector3(randf_range(-4.5, 4.5), 1.2, randf_range(9.5, 25.0))
				if not targets.is_empty():
					var tuc: SiegeUnit = targets[(ci * 3 + 1) % targets.size()]
					ctgt = tuc.get_chest_pos() + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
				_pending_wing_volley.append({
					"delay": 0.18 + randf_range(0.0, 0.36),
					"orig": corig,
					"target": ctgt,
					"front_side": "front",
				})
		elif dual_front_mode and active_front == "rear":
			# Dual-Front Rear Wall Active Volley: full flaming salvo into Rear Valley (-Z)!
			var r_xs := [-19.5, -16.0, -12.5, -9.0, -5.5, 5.5, 9.0, 12.5, 16.0, 19.5]
			for ri in range(r_xs.size()):
				var rsx: float = float(r_xs[ri])
				var rorig := Vector3(rsx, WorldBuilder.WALL_HEIGHT + 1.55, -29.8)
				var rtgt := Vector3(randf_range(-7.5, 7.5), 1.2, randf_range(-56.0, -38.0))
				if not rear_targets.is_empty():
					var rtu2: SiegeUnit = rear_targets[(living_archers.size() + ri) % rear_targets.size()]
					rtgt = rtu2.get_chest_pos() + Vector3(randf_range(-1.2, 1.2), 0.0, randf_range(-1.2, 1.2))
				_pending_wing_volley.append({"delay": 0.06 + randf_range(0.0, 0.14), "orig": rorig, "target": rtgt, "front_side": "rear"})
				if absf(rsx) >= 11.0:
					_pending_wing_volley.append({"delay": 0.34 + randf_range(0.0, 0.16), "orig": rorig, "target": rtgt + Vector3(randf_range(-1.6, 1.6), 0.0, randf_range(-2.0, 2.0)), "front_side": "rear"})
		else:
			var wing_xs := [-31.0, -26.5, -22.0, -17.5, -12.5, -7.5, 7.5, 12.5, 17.5, 22.0, 26.5, 31.0]
			for wi in range(wing_xs.size()):
				var sx: float = float(wing_xs[wi])
				var sy: float = WorldBuilder.TOWER_DECK_Y + 1.55 if absf(sx) > 25.0 else WorldBuilder.WALL_HEIGHT + 1.55
				var orig := Vector3(sx, sy, -0.5)
				var tgt_pt := Vector3(randf_range(-7.5, 7.5), 1.2, randf_range(16.0, 34.0))
				if not arc_pool.is_empty():
					var tu2: SiegeUnit = arc_pool[(living_archers.size() + wi) % arc_pool.size()]
					tgt_pt = tu2.get_chest_pos() + Vector3(randf_range(-1.2, 1.2), 0.0, randf_range(-1.2, 1.2))
				_pending_wing_volley.append({
					"delay": 0.06 + randf_range(0.0, 0.14),
					"orig": orig,
					"target": tgt_pt,
					"front_side": "front",
				})
				# Second staggered watchtower flaming salvo (0.34..0.50s) for sweeping layered sky arcs!
				if absf(sx) >= 17.0:
					var tgt2 := Vector3(randf_range(-8.0, 8.0), 1.2, randf_range(18.0, 36.0))
					if not arc_pool.is_empty():
						var tu3: SiegeUnit = arc_pool[(living_archers.size() + wi + 5) % arc_pool.size()]
						tgt2 = tu3.get_chest_pos() + Vector3(randf_range(-1.4, 1.4), 0.0, randf_range(-1.4, 1.4))
					_pending_wing_volley.append({
						"delay": 0.34 + randf_range(0.0, 0.16),
						"orig": orig,
						"target": tgt2,
						"front_side": "front",
					})

	audio.play_2d("warhorn", -4.5, 1.12)
	audio.play_2d("arrow_storm_whoosh", -2.2, 1.0, 0.06, 200)
	audio.play_commander("cmd_volley", 1400, true)
	audio.call_out("push", player.get_chest_pos() if player else Vector3(0.0, WorldBuilder.WALL_HEIGHT, -1.0), 1.04)
	var loc_s := GameSettings.t("内城禁卫弓手", "Royal Keep Archers") if siege_phase == "courtyard" else (GameSettings.t("北墙神射手", "North Wall Archers") if (dual_front_mode and active_front == "rear") else GameSettings.t("城墙神射手", "Wall Archers"))
	if player_ignited:
		announce(GameSettings.t(
			"🔥 万箭齐发！%d 名%s全线点火箭齐射，你的战弓也已同步点燃烈焰箭！",
			"LOOSE VOLLEY! %d %s unleash flaming arrows — your own bow ignited too!"
		) % [living_archers.size(), loc_s], 3.4)
	else:
		announce(GameSettings.t(
			"🔥 万箭齐发！%d 名%s全线点燃烈焰箭齐射，烈焰箭雨覆盖敌阵！",
			"LOOSE VOLLEY! %d %s ignite and unleash a storm of flaming arrows!"
		) % [living_archers.size(), loc_s], 3.2)
	return true

func trigger_boiling_oil() -> bool:
	if oil_cd > 0.0 or battle_result != "":
		return false
	if siege_phase == "courtyard":
		announce(GameSettings.t("⚠ 内城守卫战中无法使用城头滚油大锅，请死守王旗！", "No boiling oil cauldron in the inner courtyard — hold the Keep Banner!"), 2.4)
		return false
	oil_cd = 14.0
	_oil_active_t = 4.2
	_oil_tick_t = 0.0
	_oil_front = "rear" if (dual_front_mode and player != null and player.global_position.z < -15.0) else "front"
	var hit_cnt := _pulse_boiling_oil_waterfall(true)
	audio.play_2d("oil_pour_roar", -1.5, 1.0, 0.05, 200)
	audio.play_commander("cmd_oil", 1400, true)
	audio.play_2d("shield_thunk", -3.0, 0.62)
	audio.play_3d("knock", Vector3(0.0, 5.0, -33.0 if _oil_front == "rear" else 2.5), -2.0, 0.55, 0.05, 80)
	if GameSettings.is_en():
		announce("BOILING OIL POURED! Scorching %d climbers on the %s siege ramp!" % [hit_cnt, "North" if _oil_front == "rear" else "central"], 3.6)
	else:
		announce("🔥 城头滚油火瀑倾泻（持续 4 秒灼烧）！重创%s云梯 %d 名敌军！" % ["北墙" if _oil_front == "rear" else "中路", hit_cnt], 3.6)
	return true

func _pulse_boiling_oil_waterfall(initial_blast: bool) -> int:
	# Cascading fiery boiling-oil waterfall down center (or rear) siege ladder!
	var is_rear_oil := (_oil_front == "rear")
	if fire_fx:
		var drop_pts := [
			Vector3(randf_range(-1.4, 1.4), 8.6, -31.4 if is_rear_oil else 1.2),
			Vector3(randf_range(-1.5, 1.5), 6.2, -33.6 if is_rear_oil else 3.4),
			Vector3(randf_range(-1.6, 1.6), 3.6, -36.0 if is_rear_oil else 5.8),
			Vector3(randf_range(-1.8, 1.8), 1.1, -38.4 if is_rear_oil else 8.2),
		]
		for drop_pt in drop_pts:
			fire_fx.spawn_fire_burst(drop_pt, initial_blast or randf() < 0.45)
			fire_fx.emit_burn_embers(drop_pt)
	var hit_cnt := 0
	for u in units:
		if u.dead or u.team != "attacker":
			continue
		var p := u.global_position
		var in_zone := (absf(p.x) < 4.5 and p.z < -29.2 and p.z > -42.5) if is_rear_oil else (absf(p.x) < 4.5 and p.z > -1.0 and p.z < 12.5)
		if in_zone:
			u.soldier.burn_timer = maxf(u.soldier.burn_timer, 6.0)
			u.soldier.body_burning = true
			u.soldier.burn_dps = 20.0
			var dmg := 68.0 if initial_blast else 14.0
			var res := u.apply_melee_hit(dmg, Vector3(0.0, -0.4, -1.0 if is_rear_oil else 1.0), initial_blast, false)
			hit_cnt += 1
			if bool(res["killed"]):
				_on_unit_killed(u, "oil", GameSettings.t("滚油火瀑", "Boiling Oil"))
	return hit_cnt

func _on_unit_killed(u: SiegeUnit, cause: String, killer_name := "") -> void:
	if u.team == "attacker":
		kills += 1
		if cause == "oil":
			volley_kills += 1
		else:
			ally_kills += 1
		var k_lbl := killer_name if killer_name != "" else (GameSettings.t("烈焰", "Fire") if cause == "burn" else GameSettings.t("守军", "Garrison"))
		var icon := "🔥" if cause in ["oil", "burn"] else "🛡"
		push_kill_feed(GameSettings.t("%s %s 击杀了 %s", "%s %s slew %s") % [icon, k_lbl, u.display_name], Color(0.56, 0.94, 0.62))
		if on_unit_died.is_valid():
			on_unit_died.call(u)
	else:
		var ek := killer_name if killer_name != "" else GameSettings.t("攻城敌军", "Red Invader")
		push_kill_feed(GameSettings.t("💀 %s 阵亡于 %s", "%s fell to %s") % [u.display_name, ek], Color(0.98, 0.42, 0.36))

func breach_gate_now(sync_nav := false) -> void:
	if gate_open:
		return
	gate_hp = 0.0
	gate_open = true
	world.open_gate()
	if world_nav:
		if sync_nav:
			world_nav.bake_sync()
		else:
			world_nav.rebake_async()
	audio.play_2d("warhorn", -1.5, 0.78)
	audio.play_3d("knock", Vector3(0.0, 2.4, -0.5), -0.8, 0.55, 0.05, 85)
	audio.call_out("host", Vector3(0.0, 2.0, 6.0), 0.90)
	audio.call_out("push", Vector3(0.0, WorldBuilder.WALL_HEIGHT, -2.0), 0.92)
	if fire_fx:
		fire_fx.spawn_fire_burst(Vector3(0.0, 2.2, -0.6), true)
	vfx.spawn_sparks(Vector3(0.0, 2.6, -0.6), 24)
	# Spawn 1 lone Royal Flag Standard-Bearer at the Keep Banner — holds just long enough for player to hit [3] & rally!
	var g1 := _spawn_unit("defender", "melee", "vanguard", Vector3(0.0, 0.0, -10.6), 0)
	g1.tactical_order = "courtyard"
	# Promote all living gate-choppers & nearby ground attackers to surge through the shattered doorway,
	# plus reinforce up to 5 total breachers (caps active headcount cleanly for silky RX 590 FPS)!
	var existing_breachers := 0
	for u in units:
		if not u.dead and u.team == "attacker" and u.role != "archer" and u.gate_breacher and u.global_position.y < 3.0:
			existing_breachers += 1
	var breach_spots := [
		Vector3(-1.8, 0.0, 1.8),
		Vector3( 1.8, 0.0, 2.0),
		Vector3(-2.1, 0.0, 4.8),
		Vector3( 2.1, 0.0, 5.0),
		Vector3( 0.0, 0.0, 7.2),
		Vector3(-1.4, 0.0, 8.6),
		Vector3( 1.4, 0.0, 8.8),
		Vector3( 0.0, 0.0, 10.4),
	]
	var breach_cap := int(scale_cfg.get("breach_cap", 6))
	var to_spawn := maxi(2, breach_cap - existing_breachers)
	var alive_atk_now := count_alive("attacker")
	var budget := maxi(0, (active_max_attackers + 2) - alive_atk_now)
	var actual_spawn := mini(to_spawn, mini(breach_spots.size(), maxi(2, budget)))
	for b_idx in range(actual_spawn):
		var bp: Vector3 = breach_spots[b_idx]
		var b_sk := "captain" if b_idx == actual_spawn - 1 else ("raider" if b_idx % 2 == 0 else "vanguard")
		var by := WorldNavigation.sample_ground_y(get_world_3d(), bp.x, bp.z, 6.0, 0.0)
		if sync_nav:
			var br := _spawn_unit("attacker", "melee", b_sk, Vector3(bp.x, by, bp.z), 0)
			br.gate_breacher = true
		else:
			# Stagger breach reinforcement spawns (1 unpooled unit/frame, or instant from pool) -> zero 95-130ms hitch!
			_spawn_queue.append({"team": "attacker", "role": "melee", "skin": b_sk, "pos": Vector3(bp.x, by, bp.z), "lad": 0, "breacher": true})
	# Also redirect existing valley attackers into the open gate
	var max_redir := int(scale_cfg.get("breach_redirect", 3))
	var sent := 0
	for u in units:
		if not u.dead and u.team == "attacker" and u.role == "melee" and not u.gate_breacher and u.global_position.y < 3.0 and sent < max_redir:
			u.gate_breacher = true
			sent += 1
	announce(GameSettings.t(
		"🔥 木门被敌军劈碎！破门突击队正涌入内城，立刻按 [3] 率全军下木梯死守王旗！",
		"🔥 The wooden gate is breached! Press [3] to rally defenders to the Inner Keep Banner!"
	), 5.5)

func step(dt: float, ui_dt: float) -> void:
	# Freeze all combat/AI/spawn/damage simulation immediately once battle_result is decided (no post-summary mutation!)
	if battle_result != "":
		return
	volley_cd = maxf(0.0, volley_cd - dt)
	oil_cd = maxf(0.0, oil_cd - dt)
	_gate_chop_warn_cd = maxf(0.0, _gate_chop_warn_cd - dt)
	if status_toast_t > 0.0:
		status_toast_t = maxf(0.0, status_toast_t - dt)
	for ki in range(kill_feed.size() - 1, -1, -1):
		kill_feed[ki]["timer"] = float(kill_feed[ki]["timer"]) - ui_dt
		if float(kill_feed[ki]["timer"]) <= 0.0:
			kill_feed.remove_at(ki)
	if _oil_active_t > 0.0:
		_oil_active_t = maxf(0.0, _oil_active_t - dt)
		_oil_tick_t += dt
		if _oil_tick_t >= 0.28:
			_oil_tick_t -= 0.28
			_pulse_boiling_oil_waterfall(false)

	# Fire staggered distant-wing wall-volley supplement arrows (source="volley", NEVER player attribution!)
	for wi in range(_pending_wing_volley.size() - 1, -1, -1):
		var wv: Dictionary = _pending_wing_volley[wi]
		wv["delay"] = float(wv["delay"]) - dt
		if float(wv["delay"]) <= 0.0:
			var orig: Vector3 = wv["orig"]
			var tgt_pt: Vector3 = wv["target"]
			var delta := tgt_pt - orig
			var horiz := Vector2(delta.x, delta.z).length()
			var ft := clampf(horiz / 23.0, 0.64, 3.40)
			var vel := Vector3(delta.x / ft, (delta.y + 0.5 * SiegeArrows.GRAVITY * ft * ft) / ft, delta.z / ft)
			arrows.spawn_arrow(orig, vel, 40.0, "defender", true, false, "volley")
			if audio.has_method("play_arrow_release"):
				audio.play_arrow_release(orig, false)
			else:
				audio.play_3d("bow_release", orig, -5.0, randf_range(0.90, 1.04), 0.12, 65)
			_pending_wing_volley.remove_at(wi)

	# Assign closest living Blue defender to sprint over & rescue player whenever player is downed!
	_update_player_rescuer()

	# Drain staggered spawn queue (at most 1 fresh unpooled GLTF instantiate per tick; pooled spawns are instant!)
	var fresh_spawns := 0
	while not _spawn_queue.is_empty():
		var sq: Dictionary = _spawn_queue[0]
		var sq_key := "%s|%s" % [String(sq["team"]), String(sq["skin"])]
		var has_pooled := _unit_pool.has(sq_key) and not (_unit_pool[sq_key] as Array).is_empty()
		if not has_pooled and fresh_spawns >= 1:
			break
		_spawn_queue.pop_front()
		if not has_pooled:
			fresh_spawns += 1
		var nu := _spawn_unit(String(sq["team"]), String(sq["role"]), String(sq["skin"]), sq["pos"] as Vector3, int(sq["lad"]))
		if bool(sq.get("breacher", false)):
			nu.gate_breacher = true

	# Rebuild O(N) 4m Spatial Hash Grid ONCE per tick (<0.04ms) + cache nav_iter + top-6 LOD0/shadow budget!
	_sim_tick += 1
	grid.rebuild(units)
	var nav_iter := 0
	if is_inside_tree() and get_world_3d() != null:
		var nmap := get_world_3d().navigation_map
		if nmap.is_valid():
			nav_iter = NavigationServer3D.map_get_iteration_id(nmap)
	var active_cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if active_cam == null and player:
		active_cam = player.cam
	var cam_pos := active_cam.global_position if active_cam != null else (player.global_position if player else Vector3.ZERO)

	# EXTREME OFF-FRONT RESOURCE SAVING (Dual-Front Ring-Wall Mode):
	# Hysteresis + Walkway Look-Ahead Wake so the opposite wall uses minimal RX 590 CPU/GPU while off-front
	# and snaps seamlessly to 100% full fidelity BEFORE the player finishes sprinting across the side walkway!
	_dormant_count = 0
	_front_dormant_count = 0
	_rear_dormant_count = 0
	if dual_front_mode and siege_phase == "wall":
		var cam_fwd := -active_cam.global_transform.basis.z if active_cam != null else Vector3(0.0, 0.0, 1.0)
		if cam_pos.z > -13.0:
			if cam_pos.z > -8.5 or cam_fwd.z > -0.90:
				active_front = "front"
			else:
				active_front = "rear"
		elif cam_pos.z < -19.0:
			active_front = "rear"
		else:
			# Middle walkway transition zone (-19.0 <= z <= -13.0): look-ahead wake!
			if cam_fwd.z < -0.15:
				active_front = "rear"
			elif cam_fwd.z > 0.15:
				active_front = "front"
		for u in units:
			if not is_instance_valid(u) or u.dead:
				continue
			var u_side := String(u.get("front_side")) if ("front_side" in u) else "front"
			var want_dorm := (u_side != active_front)
			if u.has_method("set_off_front_dormant"):
				if (not ("off_front_dormant" in u)) or bool(u.get("off_front_dormant")) != want_dorm:
					u.call("set_off_front_dormant", want_dorm)
			elif "off_front_dormant" in u:
				u.set("off_front_dormant", want_dorm)
			if want_dorm:
				_dormant_count += 1
				if u_side == "rear":
					_rear_dormant_count += 1
				else:
					_front_dormant_count += 1
		# Periodic tactical alert if the dormant opposite wall needs commander help!
		_dual_alert_cd = maxf(0.0, _dual_alert_cd - dt)
		if _dual_alert_cd <= 0.0 and status_toast_t <= 0.1:
			var opp_side := "rear" if active_front == "front" else "front"
			var opp_cap := int(scale_cfg.get("rear_def" if opp_side == "rear" else "front_def", 10))
			var opp_blue := count_alive_on_front("defender", opp_side)
			var opp_red := count_alive_on_front("attacker", opp_side)
			if opp_red >= 6 and opp_blue <= maxi(2, int(float(opp_cap) * 0.45)):
				_dual_alert_cd = 16.0
				if GameSettings.is_en():
					var wall_en := "NORTH WALL" if opp_side == "rear" else "SOUTH WALL"
					announce("⚠ %s UNDER HEAVY PRESSURE (%d Blue vs %d Red) — sprint via West/East walkways!" % [wall_en, opp_blue, opp_red], 4.4)
				else:
					var wall_zh := "北墙" if opp_side == "rear" else "南墙"
					announce("⚠ %s守军告急（剩 %d 守 vs %d 敌）！快经东西高架石廊驰援%s！" % [wall_zh, opp_blue, opp_red, wall_zh], 4.4)
	else:
		active_front = "front"
		for u in units:
			if is_instance_valid(u) and not u.dead and ("off_front_dormant" in u) and bool(u.get("off_front_dormant")):
				if u.has_method("set_off_front_dormant"):
					u.call("set_off_front_dormant", false)
				else:
					u.set("off_front_dormant", false)

	var shadow_set := {}
	var lod0_set := {}
	var lod1_set := {}
	var full_hz_set := {}
	var alive_count := grid.all_defenders.size() + grid.all_attackers.size()
	var active_alive_count := maxi(1, alive_count - _dormant_count)
	var max_sh := 4 if active_alive_count >= 66 else (5 if active_alive_count >= 46 else MAX_SHADOW_CASTERS)
	var max_l0 := 4 if active_alive_count >= 66 else (5 if active_alive_count >= 46 else MAX_LOD0_HEROES)
	var max_l1 := 14 if active_alive_count >= 66 else (20 if active_alive_count >= 46 else 28)
	var max_full_hz := 6 if active_alive_count >= 66 else (10 if active_alive_count >= 46 else 14)
	if active_cam != null:
		var cand_near: Array[Dictionary] = []
		for u in units:
			if not is_instance_valid(u) or u.dead:
				continue
			if ("off_front_dormant" in u) and bool(u.get("off_front_dormant")):
				continue
			var up := u.global_position + Vector3(0.0, 1.15, 0.0)
			var d2 := cam_pos.distance_squared_to(up)
			if is_finite(d2) and d2 <= 22.0 * 22.0:
				var vis_in_f := (not active_cam.is_position_behind(up)) and active_cam.is_position_in_frustum(up)
				cand_near.append({"id": u.get_instance_id(), "d2": d2, "front": vis_in_f})
		if cand_near.size() > 1:
			cand_near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d2"]) < float(b["d2"]))
		var sh_n := 0
		var l0_n := 0
		var l1_n := 0
		var hz_n := 0
		for cn in cand_near:
			var cid := int(cn["id"])
			var is_f := bool(cn["front"])
			var cd2_c := float(cn["d2"])
			if is_f and hz_n < max_full_hz and cd2_c <= 11.0 * 11.0:
				full_hz_set[cid] = true
				hz_n += 1
			if is_f:
				if l1_n < max_l1:
					lod1_set[cid] = true
					l1_n += 1
				if cd2_c <= 10.5 * 10.5:
					if sh_n < max_sh:
						shadow_set[cid] = true
						sh_n += 1
					if l0_n < max_l0:
						lod0_set[cid] = true
						l0_n += 1

	var end_of_wave_push := (not atk_endless and wave_remaining_to_spawn <= 0 and grid.all_attackers.size() <= 10)
	var in_courtyard := (siege_phase == "courtyard")

	# Step all units & recycle settled corpses into pool (cap simultaneous corpses at 5 to preserve RX 590 triangle budget!)
	var dead_list: Array[SiegeUnit] = []
	_stepping_units = true
	_pending_courtyard_stand = false
	for i in range(units.size() - 1, -1, -1):
		if i >= units.size():
			continue
		var u: SiegeUnit = units[i]
		if not is_instance_valid(u):
			units.remove_at(i)
			continue
		# Prevent Wave straggler stalemates:
		if not u.dead and u.team == "attacker":
			if in_courtyard:
				if u.role == "archer" and u.post_pos.z > -3.0:
					var sgn := -1.0 if (u.unit_slot_id % 2 == 0) else 1.0
					u.post_pos = Vector3(sgn * randf_range(8.5, 11.4), 0.12, randf_range(-12.5, -7.8))
					u._repath_t = 0.0
			elif end_of_wave_push and u.role == "archer":
				var is_last_few := grid.all_attackers.size() <= 3
				var max_x := 5.5 if is_last_few else 9.0
				var u_is_rear := dual_front_mode and ("front_side" in u) and String(u.get("front_side")) == "rear"
				if u_is_rear:
					var r_min_z := -46.5 if is_last_few else -49.5
					var r_max_z := -43.5 if is_last_few else -45.5
					if u.post_pos.z < r_min_z or u.post_pos.z > r_max_z or absf(u.post_pos.x) > max_x:
						var rax_open := clampf(u.post_pos.x, -max_x, max_x)
						var raz_open := randf_range(r_min_z, r_max_z)
						u.post_pos = Vector3(rax_open, world._sample_valley_y(rax_open, raz_open), raz_open)
						u._repath_t = 0.0
				else:
					var min_z := 13.0 if is_last_few else 15.5
					var max_z := 15.2 if is_last_few else 18.2
					if u.post_pos.z > max_z or u.post_pos.z < min_z or absf(u.post_pos.x) > max_x:
						# Pull remaining Red valley archers into wide-open central firing lane (NEVER hidden behind tents/pavises!)
						var ax_open := clampf(u.post_pos.x, -max_x, max_x)
						var az_open := randf_range(min_z, max_z)
						u.post_pos = Vector3(ax_open, world._sample_valley_y(ax_open, az_open), az_open)
						u._repath_t = 0.0
		var in_view := true
		var cd2 := -1.0
		if not u.dead and active_cam != null:
			var pt := u.global_position + Vector3(0.0, 1.2, 0.0)
			cd2 = cam_pos.distance_squared_to(pt)
			in_view = (not active_cam.is_position_behind(pt)) and active_cam.is_position_in_frustum(pt)
		var uid := u.get_instance_id()
		var allow_sh := (not u.dead) and shadow_set.has(uid)
		var allow_l0 := (not u.dead) and lod0_set.has(uid)
		var allow_l1 := (not u.dead) and lod1_set.has(uid)
		var allow_hz := (not u.dead) and full_hz_set.has(uid)
		u.step(dt, ui_dt, units, player, arrows, in_courtyard, _on_unit_killed, apply_gate_chop, grid, _sim_tick, in_view, allow_sh, cd2, allow_l0, nav_iter, active_alive_count >= 55, allow_hz, allow_l1, active_alive_count >= 68)
		if _pending_courtyard_stand:
			break
		if not is_instance_valid(u):
			if i < units.size() and units[i] == u:
				units.remove_at(i)
			continue
		if u.ready_to_free:
			if i < units.size() and units[i] == u:
				units.remove_at(i)
			else:
				units.erase(u)
			_recycle_unit(u)
		elif u.dead:
			dead_list.append(u)
	_stepping_units = false
	if _pending_courtyard_stand:
		_pending_courtyard_stand = false
		start_inner_courtyard_stand()
		return
	if dead_list.size() > 5:
		dead_list.sort_custom(func(a: SiegeUnit, b: SiegeUnit) -> bool: return a.corpse_age > b.corpse_age)
		var excess := dead_list.size() - 5
		for ei in range(excess):
			var du: SiegeUnit = dead_list[ei]
			if is_instance_valid(du) and du.corpse_age > 1.8:
				du.ready_to_free = true

	if battle_result != "":
		return

	battle_elapsed += dt

	if siege_phase == "wall":
		var wall_def_living := count_alive("defender")
		if wall_def_living == 0 and (player.dead or player.downed):
			# ALL wall defenders have fallen AND Player is downed or dead -> IMMEDIATELY enter Phase 2 Inner Courtyard Last Stand!
			# (Prevents infinite solo downed self-revive / bleedout stalling on an already-lost battlement!)
			start_inner_courtyard_stand()
			return
		elif player.dead and not wall_spectate:
			wall_spectate = true
			player.spectate_wall_cam = true
			announce(GameSettings.t(
				"💀 你已在城头阵亡！尚有 %d 名蓝队将士死战 — 全灭自动转入内城守卫战，或按 [Space] 立即转入内城！",
				"You fell on the battlements! %d Blue defenders still fight — auto-transitions on defeat, or press [Space] for Keep Last Stand!"
			) % wall_def_living, 6.0)
	else:
		# Phase 2 (Inner Courtyard Last Stand) Defeat Conditions: Player falls again OR Royal Keep Flag captured to 100%!
		if player.dead:
			battle_result = "defeat"
			defeat_reason = GameSettings.t("内城守卫战中指挥官力战阵亡", "Commander fell during the Inner Keep Last Stand")
			audio.play_commander("evt_defeat", 500, true)
			announce(GameSettings.t("💀 指挥官在内城决战中力战阵亡！", "Commander slain during the Inner Keep Last Stand!"), 5.0)
			return
		var inner_atk := 0
		var inner_def := 0
		for u in units:
			if u.dead:
				continue
			var fp := u.soldier.feet_pos
			# True Royal Keep Flag defense ring centered on (0, 0, -11.5) — excludes units still on the stairs!
			if absf(fp.x) <= 7.8 and fp.z <= -5.5 and fp.z >= -17.5 and fp.y < 2.8:
				if u.team == "attacker":
					inner_atk += 1
				else:
					inner_def += 1
		var player_defending_courtyard := false
		if not player.dead and not player.downed:
			var pfp := player.soldier.feet_pos
			if pfp.z <= -4.4 and pfp.y < 3.0:
				player_defending_courtyard = true
				inner_def += 4 # Standing commander fighting anywhere in the inner courtyard anchors the Royal Banner (downed = 0!)
		if inner_atk > 0 and inner_def == 0:
			# Completely uncontested Royal Keep Flag (guards wiped & player dead/downed/away) -> rapid fall (~10s to 100%)
			keep_capture = minf(100.0, keep_capture + dt * (5.0 + 0.9 * float(mini(inner_atk, 6))))
		elif inner_atk > inner_def * 2:
			# Red overwhelms Blue more than 2-to-1 inside the Keep Flag ring -> tense warning & capture pressure!
			var excess := mini(inner_atk - inner_def * 2, 10)
			var cap_rate := (0.95 + 0.20 * float(excess)) if player_defending_courtyard else (1.5 + 0.48 * float(excess))
			keep_capture = minf(100.0, keep_capture + dt * cap_rate)
		elif keep_capture > 0.0:
			var rec_rate := 8.5 if inner_def >= inner_atk else 2.8
			keep_capture = maxf(0.0, keep_capture - dt * rec_rate)
		if keep_capture >= 100.0:
			battle_result = "defeat"
			defeat_reason = GameSettings.t("内城王室战旗陷落", "Inner Keep Royal Banner Captured")
			audio.play_2d("warhorn", -2.0, 0.72)
			audio.play_commander("evt_defeat", 500, true)
			announce(GameSettings.t("💀 内城王旗陷落，铁壁孤城失守！", "The Royal Keep Banner has fallen! Iron Bastion is lost!"), 6.0)
			return

	# Live slower Blue Defender Reinforcements (emerges from inner keep oak stairs to replenish fallen wall shield-wall & archers!)
	var alive_def := count_alive("defender")
	var def_cap := (int(scale_cfg.get("keep_def_melee", 6)) + int(scale_cfg.get("keep_def_archers", 8))) if siege_phase == "courtyard" else active_max_defenders
	var has_def_reserve := def_endless or (def_remaining_to_spawn > 0)
	var allow_def_reinf := (siege_phase == "wall") or (keep_capture < 15.0 and (alive_def > 0 or (not player.dead and not player.downed)))
	if has_def_reserve and allow_def_reinf and alive_def < def_cap:
		def_spawn_timer -= dt
		if def_spawn_timer <= 0.0:
			_spawn_defender_reinforcement()
			if not def_endless:
				def_remaining_to_spawn = maxi(0, def_remaining_to_spawn - 1)
			def_spawn_timer = def_spawn_cd * (1.25 if siege_phase == "courtyard" else 1.0)
	elif alive_def >= def_cap:
		def_spawn_timer = maxf(def_spawn_timer, minf(2.5, def_spawn_cd * 0.5))

	# AFK / Endless Sandbox autonomous sky-darkening flaming arrow volley every ~18s!
	if atk_endless and siege_phase == "wall":
		_auto_volley_timer -= dt
		if _auto_volley_timer <= 0.0 and volley_cd <= 0.0 and count_alive("defender", "archer") >= 6 and count_alive("attacker") >= 6:
			_auto_volley_timer = 18.0
			trigger_all_wall_volley()

	# Smart Automatic Anti-Stall Safeguard for the last 1..3 attackers (zero soft-lock guarantee!)
	_step_straggler_safeguard(dt)

	# Reinforce attackers smoothly within active scale budget (supports finite 3-wave siege & ∞ Endless Sandbox!)
	var alive_atk := count_alive("attacker")
	var atk_cap := int(scale_cfg.get("keep_max_atk", 26)) if siege_phase == "courtyard" else active_max_attackers
	var has_more_atk := atk_endless or (wave_remaining_to_spawn > 0)
	if has_more_atk and alive_atk < atk_cap:
		spawn_timer -= dt
		if spawn_timer <= 0.0:
			var burst := 2 if (atk_cap - alive_atk >= 8 and (atk_endless or wave_remaining_to_spawn >= 2)) else 1
			for _bi in range(burst):
				_spawn_wave_attacker()
				atk_reinforcements_spawned += 1
				if not atk_endless:
					wave_remaining_to_spawn = maxi(0, wave_remaining_to_spawn - 1)
			var base_sp := 1.05 if wave == 1 else (0.85 if wave == 2 else 0.72)
			spawn_timer = base_sp * active_spawn_cd_mul * (0.82 if GameSettings.is_veteran() else 1.0)
	elif not atk_endless and wave_remaining_to_spawn <= 0 and alive_atk == 0:
		if siege_phase == "courtyard":
			battle_result = "victory"
			audio.play_bgm("victory")
			audio.play_commander("evt_victory", 500, true)
			announce(GameSettings.t(
				"🏆 内城绝地翻盘！全歼攻入内城的红军（累计斩杀 %d 敌军），按 R 再战！",
				"INNER KEEP VICTORY! All invaders defeated (%d total kills) — Press R to play again!"
			) % kills, 99.0)
		elif wave < max_waves:
			# Between-wave breather: bandage survivors (+50 HP) & rally garrison replacements from Blue reserve!
			if player and not player.dead:
				if player.downed:
					player.revive_from_downed(GameSettings.t("战间重整", "Between-Wave Rally"), 0.75)
				else:
					player.hp = minf(player.max_hp, player.hp + 50.0)
					player.soldier.hp = player.hp
			for du in units:
				if not du.dead and du.team == "defender":
					du.soldier.hp = minf(du.soldier.max_hp, du.soldier.hp + 50.0)
			var def_alive := count_alive("defender")
			var refill_cap := int(scale_cfg.get("wave_refill_def", 5))
			var add_n := mini(refill_cap, maxi(0, active_max_defenders - def_alive))
			if not def_endless:
				add_n = mini(add_n, def_remaining_to_spawn)
			for _ri in range(add_n):
				_spawn_defender_reinforcement()
				if not def_endless:
					def_remaining_to_spawn = maxi(0, def_remaining_to_spawn - 1)
			_start_wave(wave + 1, false)
			audio.play_2d("warhorn", -3.0, 0.92)
			audio.play_commander("evt_next_wave", 1500, true)
			audio.call_out("host", Vector3(0.0, 2.0, 26.0), 0.92)
			announce(GameSettings.t(
				"📯 第 %d/%d 波红队攻城大军重整旗鼓！蓝队包扎休整，新一轮强攻开始！",
				"WAVE %d/%d INCOMING! Blue garrison patched up — brace for the next assault!"
			) % [wave, max_waves], 4.8)
		else:
			battle_result = "victory"
			audio.play_bgm("victory")
			audio.play_commander("evt_victory", 500, true)
			announce(GameSettings.t(
				"🏆 城墙完胜大捷！击退全部 3 波攻势（累计斩杀 %d 敌军），按 R 再战！",
				"FLAWLESS WALL VICTORY! All 3 siege waves repelled (%d total kills) — Press R to play again!"
			) % kills, 99.0)

func _update_player_rescuer() -> void:
	if player == null or not player.downed or player.dead:
		if active_rescuer and is_instance_valid(active_rescuer):
			active_rescuer.rescuing_player = false
		active_rescuer = null
		return
	if active_rescuer != null and is_instance_valid(active_rescuer) and not active_rescuer.dead:
		active_rescuer.rescuing_player = true
		return
	active_rescuer = null
	var ppos := player.global_position
	var best: SiegeUnit = null
	var best_score := 1e9
	for u in units:
		if u.dead or u.team != "defender":
			continue
		u.rescuing_player = false
		var dy := absf(u.global_position.y - ppos.y)
		var d := u.global_position.distance_to(ppos) + dy * 4.5 + (6.0 if u.role == "archer" else 0.0)
		if d < best_score:
			best_score = d
			best = u
	if best != null:
		active_rescuer = best
		active_rescuer.rescuing_player = true
		active_rescuer._repath_t = 0.0

func get_last_stragglers() -> Array[SiegeUnit]:
	var out: Array[SiegeUnit] = []
	if atk_endless or wave_remaining_to_spawn > 0 or battle_result != "":
		return out
	for sq in _spawn_queue:
		if String(sq.get("team", "")) == "attacker":
			return out
	for u in units:
		if is_instance_valid(u) and not u.dead and u.team == "attacker":
			out.append(u)
			if out.size() > 3:
				return []
	return out

func _step_straggler_safeguard(dt: float) -> void:
	var strags := get_last_stragglers()
	if strags.is_empty():
		straggler_stall_t = 0.0
		_straggler_rescued = false
		_last_stall_kills = kills
		return
	if kills != _last_stall_kills:
		straggler_stall_t = 0.0
		_straggler_rescued = false
		_last_stall_kills = kills
		return
	var active_combat := false
	for su in strags:
		if su.recent_hit_t > 2.2 or su.ai_state == "duel":
			active_combat = true
			break
	if active_combat:
		straggler_stall_t = maxf(0.0, straggler_stall_t - dt * 1.5)
		return
	straggler_stall_t += dt
	# Stage 1 (7s stalled): Auto-rescue any stuck/hidden straggler directly onto the open assault path!
	if not _straggler_rescued and straggler_stall_t >= 7.0:
		_straggler_rescued = true
		for si in range(strags.size()):
			var su: SiegeUnit = strags[si]
			var off_x := (float(si) - 0.5 * float(strags.size() - 1)) * 1.6
			var rescue_p: Vector3
			if siege_phase == "courtyard":
				rescue_p = Vector3(off_x, 0.12, -5.8)
				su.post_pos = Vector3(off_x, 0.12, -10.5)
			elif dual_front_mode and ("front_side" in su) and String(su.get("front_side")) == "rear":
				var rrz := -44.2 if su.role == "archer" else -42.6
				rescue_p = Vector3(off_x, world._sample_valley_y(off_x, rrz) + 0.08, rrz)
				if su.role == "archer":
					su.post_pos = rescue_p
			else:
				var rz := 13.6 if su.role == "archer" else 12.2
				rescue_p = Vector3(off_x, world._sample_valley_y(off_x, rz) + 0.08, rz)
				if su.role == "archer":
					su.post_pos = rescue_p
			su.teleport_to(rescue_p)
			su._cached_target = null
			su._repath_t = 0.0
			su._stuck_t = 0.0
			su._idle_stall_t = 0.0
		announce(GameSettings.t(
			"⚠ 检测到最后 %d 名红军卡位滞留，已自动集结至正前方（按 [K] 可立即肃清，11秒无交战将自动溃逃）",
			"Detected %d stalled straggler(s) — rallied into open view ([K] to clear now, auto-routs in 11s)"
		) % strags.size(), 4.5)
	# Stage 2 (18s stalled): Auto-rout remaining stalled stragglers so a wave NEVER soft-locks!
	elif straggler_stall_t >= 18.0:
		force_clear_stragglers(true)

func force_clear_stragglers(auto_routed := false) -> bool:
	var strags := get_last_stragglers()
	if strags.is_empty():
		return false
	var cleared := 0
	for su in strags:
		if is_instance_valid(su) and not su.dead:
			su.soldier.raising_shield = false
			su.soldier.shield_hp = 0.0
			su.soldier.hp = 0.0
			su.apply_melee_hit(9999.0, Vector3(0.0, 0.2, 1.0), true, false)
			_on_unit_killed(su, "rout", GameSettings.t("溃逃肃清", "Routed"))
			cleared += 1
	straggler_stall_t = 0.0
	_straggler_rescued = false
	if cleared > 0:
		audio.play_2d("warhorn", -4.0, 1.08)
		if auto_routed:
			announce(GameSettings.t(
				"🏳 残余 %d 名敌军久滞溃逃，本波防线已彻底肃清！",
				"Remaining %d stalled invader(s) routed — wave cleared!"
			) % cleared, 4.2)
		else:
			announce(GameSettings.t(
				"⚡ 已按 [K] 强制肃清最后 %d 名滞留残敌！",
				"Cleared final %d straggler(s) via [K]!"
			) % cleared, 3.6)
		return true
	return false
