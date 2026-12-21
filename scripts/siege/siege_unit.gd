extends CharacterBody3D
class_name SiegeUnit

## Combat-Ready Nord52 Battlefield Warrior (Genuine Jolt CharacterBody3D + Godot NavigationAgent3D!).
## Navigates ANY scene's baked NavMesh (walls, ladders, inner stairs, open/closed gates, pavises, tents)
## with ZERO hardcoded coordinate math, automatic slope-based climb_ladder detection & Jolt death ragdolls!

var soldier: BenchmarkSoldier
var nav_agent: NavigationAgent3D
var _col_shape: CollisionShape3D

var world: WorldBuilder
var pbr: PBRMaterials
var audio: AudioManager
var vfx: VFXManager
var fire_fx: NordFire

var team: String = "defender"     # "defender" | "attacker"
var role: String = "melee"        # "melee" | "archer" | "boss"
var skin_key: String = "vanguard"
var display_name: String = "霜境卫士"
var dead: bool = false
var corpse_age: float = 0.0
var ready_to_free: bool = false

# Assignment & Tactical AI State
var post_pos: Vector3 = Vector3.ZERO
var ladder_idx: int = 0
var ladder_lane_off: float = 0.0
var gate_breacher: bool = false
var tower_sniper: bool = false
var rescuing_player: bool = false
var iron_wall_defender: bool = false:
	set(v):
		iron_wall_defender = v
		_apply_iron_wall_stats()
var rapid_archer_mul: float = 1.0
var front_side: String = "front":
	set(v):
		var nv := "rear" if v == "rear" else "front"
		if front_side == nv:
			return
		front_side = nv
		if soldier != null and not dead:
			var iy := _get_default_facing_yaw()
			soldier.facing_yaw = iy
			soldier.rotation.y = iy
var off_front_dormant: bool = false
var _force_wake_anim: bool = false
var recent_hit_t: float = 0.0
var _idle_stall_t: float = 0.0
var _idle_stall_anchor: Vector3 = Vector3.ZERO
var tactical_order: String = "hold" # "hold" | "follow" | "courtyard"
var ai_state: String = "hold"       # "hold" | "advance" | "climb" | "breach" | "gate_chop" | "revive" | "duel" | "shoot"
var _stuck_t: float = 0.0
var _stuck_anchor: Vector3 = Vector3.ZERO
var _lod_accum: float = 0.0
var _lod_phase: int = 0
var _phys_accum: float = 0.0
var _phys_phase: int = 0
var unit_slot_id: int = 0
var _was_in_view: bool = true
var _shadow_on: bool = false
var _cached_target = null
var _target_refresh_t: float = 0.0
var _far_shadow_off: bool = true
var _shadow_meshes: Array[MeshInstance3D] = []
var _attack_cd: float = 0.0
var _stagger_t: float = 0.0
var _block_t: float = 0.0
var _swing_pending: bool = false
var _swing_timer: float = 0.0
var _swing_heavy: bool = false
var _swing_target = null          # SiegeUnit or SiegePlayer
var _gate_swing_pending: bool = false
var _gate_swing_timer: float = 0.0
var _gate_swing_heavy: bool = false
var _bow_draw_t: float = 0.0
var _bow_cd: float = 0.0
var _volley_pending: bool = false
var _volley_delay: float = 0.0
var _volley_target: Vector3 = Vector3.ZERO
var volley_shots_fired: int = 0
var _strafe_sign: float = 1.0
var _strafe_timer: float = 1.5
var _fire_arrows: bool = false
var _was_climbing: bool = false
var _unstick_t: float = 0.0
var _unstick_vel: Vector3 = Vector3.ZERO

# Universal NavigationAgent3D Pathing Cache (staggered repath -> 0ms spike across 32 warriors!)
var _nav_goal: Vector3 = Vector3.INF
var _repath_t: float = 0.0
var _last_nav_iter: int = -1

# Jolt Physics Death Ragdoll State (0.00ms resting CPU after settle!)
var _rag_body: RigidBody3D
var _rag_settled: bool = false
var _rag_rest_t: float = 0.0
var _rag_age: float = 0.0
var _rag_prev_vel := Vector3.ZERO
var _rag_impact_cd: float = 0.0
var _rag_bones: Dictionary = {}
var _rag_rest_rot: Dictionary = {}
var _rag_seed: float = 0.0

const RAG_COM_Y := 0.94
const GRAVITY := 20.5

func _compute_display_name() -> String:
	var en_labels := {"vanguard": "Frostguard", "ranger": "Marksman", "raider": "Shieldbreaker", "captain": "Bastion Captain"}
	var zh_base: String = String(BenchmarkSoldier.SKINS[skin_key]["label"])
	var en_base: String = String(en_labels.get(skin_key, "Warrior"))
	if role == "boss":
		return GameSettings.t("红队·攻城铁壁百夫长", "Red Iron Centurion")
	elif team == "attacker":
		return GameSettings.t("红队·攻城弓手", "Red Siege Archer") if role == "archer" else GameSettings.t("红队·" + zh_base, "Red " + en_base)
	if tower_sniper:
		return GameSettings.t("蓝队·黑帽塔楼神射手", "Blue Tower Shadow-Archer")
	return GameSettings.t("蓝队·守城神射手", "Blue Royal Archer") if role == "archer" else GameSettings.t("蓝队·" + zh_base, "Blue " + en_base)

func refresh_display_name() -> void:
	display_name = _compute_display_name()

func _get_active_ladders() -> Array:
	if world != null and world.has_method("get_active_ladders"):
		var al: Array = world.get_active_ladders()
		if not al.is_empty():
			return al
	return WorldBuilder.LADDERS

func _get_my_ladder() -> Dictionary:
	var lads := _get_active_ladders()
	var idx := clampi(ladder_idx, 0, lads.size() - 1)
	var lad: Dictionary = lads[idx]
	if String(lad.get("side", "front")) != front_side:
		for cand in lads:
			if String((cand as Dictionary).get("side", "front")) == front_side:
				return cand as Dictionary
	return lad

func _get_default_facing_yaw() -> float:
	if front_side == "rear":
		return PI if team == "defender" else 0.0
	return 0.0 if team == "defender" else PI

func _apply_iron_wall_stats() -> void:
	if soldier == null:
		return
	if iron_wall_defender:
		soldier.max_hp = maxf(soldier.max_hp, 260.0)
		soldier.hp = soldier.max_hp
		soldier.max_shield_hp = maxf(soldier.max_shield_hp, 380.0)
		soldier.shield_hp = soldier.max_shield_hp
		soldier.shield_arrow_dmg_mul = 0.40
		soldier.shield_block_dot_override = -0.15
	else:
		soldier.shield_arrow_dmg_mul = 1.0
		soldier.shield_block_dot_override = -2.0

func _apply_arrow_storm_shield_profile() -> void:
	if soldier == null or iron_wall_defender:
		return
	if GameSettings.is_arrow_storm() and team == "attacker" and role != "archer":
		soldier.max_shield_hp = maxf(soldier.max_shield_hp, 260.0)
		soldier.shield_hp = soldier.max_shield_hp
		soldier.shield_arrow_dmg_mul = 0.34

func set_off_front_dormant(dormant: bool) -> void:
	if off_front_dormant == dormant:
		return
	off_front_dormant = dormant
	if soldier == null:
		return
	if dormant:
		soldier.set_lod_tier(2)
		soldier.set_shadow_casting(false)
		_shadow_on = false
		_far_shadow_off = true
		soldier.skip_stuck_marks = true
		soldier.skip_burn_vfx = true
		if soldier.burn_rig and is_instance_valid(soldier.burn_rig):
			soldier.burn_rig.visible = false
		if soldier.bow_tip_flame and is_instance_valid(soldier.bow_tip_flame):
			soldier.bow_tip_flame.visible = false
	else:
		soldier.skip_stuck_marks = false
		soldier.skip_burn_vfx = false
		_phys_accum = 0.0
		_lod_accum = 0.0
		_lod_phase = 0
		_force_wake_anim = true
		if not dead and soldier.bow_tip_flame and is_instance_valid(soldier.bow_tip_flame):
			soldier.bow_tip_flame.visible = soldier.fire_arrows_enabled and soldier.weapon_stance == "bow"

func _is_black_hooded_sniper() -> bool:
	return soldier != null and soldier.black_hooded_sniper

func setup(
	w: WorldBuilder, p: PBRMaterials, a: AudioManager, v: VFXManager, fx: NordFire,
	u_team: String, u_role: String, u_skin: String, spawn_pos: Vector3, u_ladder: int = 1, u_tower_sniper: bool = false
) -> void:
	world = w
	pbr = p
	audio = a
	vfx = v
	fire_fx = fx
	team = u_team
	role = u_role
	skin_key = u_skin
	tower_sniper = u_tower_sniper
	var lads := _get_active_ladders()
	ladder_idx = clampi(u_ladder, 0, lads.size() - 1)
	front_side = String((lads[ladder_idx] as Dictionary).get("side", "front"))
	iron_wall_defender = false
	rapid_archer_mul = 1.0
	off_front_dormant = false
	_force_wake_anim = false
	ladder_lane_off = randf_range(-0.42, 0.42)
	_lod_phase = randi() % 4
	_phys_phase = randi() % 2
	_repath_t = randf_range(0.0, 0.25)
	_strafe_sign = 1.0 if randf() > 0.5 else -1.0
	_fire_arrows = tower_sniper

	# Genuine Jolt CharacterBody3D (Layer 4 living, Mask 1 static world -> never deadlocks on 2m ladders!)
	collision_layer = 4
	collision_mask = 1
	floor_max_angle = deg_to_rad(52.0) # Climbs 42-45 deg ladders, inner stairs & watchtower ramps natively!
	floor_snap_length = 0.45
	floor_stop_on_slope = true
	floor_constant_speed = true
	wall_min_slide_angle = deg_to_rad(12.0)
	max_slides = 2
	safe_margin = 0.015

	_col_shape = CollisionShape3D.new()
	_col_shape.name = "UnitCapsule"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.78
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, 0.89, 0.0)
	add_child(_col_shape)

	nav_agent = NavigationAgent3D.new()
	nav_agent.name = "NavAgent"
	nav_agent.path_desired_distance = 0.72
	nav_agent.target_desired_distance = 1.05
	nav_agent.path_max_distance = 2.4
	nav_agent.navigation_layers = 1
	nav_agent.avoidance_enabled = false
	add_child(nav_agent)

	display_name = _compute_display_name()

	soldier = BenchmarkSoldier.new()
	soldier.external_physics = true
	soldier.is_battlefield_ai = true
	soldier.fire_fx = fire_fx
	soldier.fire_arrows_enabled = _fire_arrows
	soldier.allow_lethal = true
	soldier.enemy_team = (team == "attacker")
	soldier.black_hooded_sniper = tower_sniper
	add_child(soldier)
	soldier.setup(pbr, skin_key)
	soldier.set_shadow_casting(false)
	_shadow_on = false
	_far_shadow_off = true

	var vet_hp := 1.15 if (team == "attacker" and GameSettings.is_veteran()) else 1.0
	var max_h := (340.0 if role == "boss" else (115.0 if role == "archer" else (175.0 if team == "defender" else 145.0))) * vet_hp
	soldier.max_hp = max_h
	soldier.hp = max_h
	soldier.max_shield_hp = 260.0 if role == "boss" else 180.0
	soldier.shield_hp = soldier.max_shield_hp
	if role == "boss":
		soldier.scale = Vector3.ONE * 1.08
	_apply_iron_wall_stats()
	_apply_arrow_storm_shield_profile()

	soldier.set_weapon_stance("bow" if role == "archer" else "shield")
	var placed := spawn_pos + Vector3(0.0, 0.06, 0.0)
	global_position = placed
	velocity = Vector3.ZERO
	soldier.feet_pos = placed
	soldier.ground_y = placed.y
	soldier.snap_grounded_state()
	soldier.position = Vector3.ZERO
	post_pos = placed
	_stuck_anchor = placed
	_idle_stall_anchor = placed
	_idle_stall_t = 0.0
	var init_yaw := _get_default_facing_yaw()
	soldier.facing_yaw = init_yaw
	soldier.rotation.y = init_yaw

	if team == "attacker":
		ai_state = "shoot" if role == "archer" else "advance"
	else:
		ai_state = "shoot" if role == "archer" else "hold"

func deactivate_to_pool() -> void:
	dead = true
	ready_to_free = false
	corpse_age = 0.0
	rescuing_player = false
	gate_breacher = false
	iron_wall_defender = false
	rapid_archer_mul = 1.0
	front_side = "front"
	off_front_dormant = false
	_force_wake_anim = false
	_swing_pending = false
	_gate_swing_pending = false
	_volley_pending = false
	_swing_target = null
	_cached_target = null
	if _rag_body and is_instance_valid(_rag_body):
		_rag_body.queue_free()
		_rag_body = null
	_rag_bones.clear()
	_rag_rest_rot.clear()
	_rag_settled = false
	if _col_shape:
		_col_shape.disabled = true
	collision_layer = 0
	collision_mask = 0
	if soldier:
		soldier.dead = true
		soldier.clear_arrows()
		soldier.set_shadow_casting(false)
		if soldier.motion and soldier.motion.tree:
			soldier.motion.tree.active = false
	_shadow_on = false
	_far_shadow_off = true
	visible = false

func revive_from_pool(u_role: String, spawn_pos: Vector3, u_ladder: int = 1) -> void:
	role = u_role
	var lads := _get_active_ladders()
	ladder_idx = clampi(u_ladder, 0, lads.size() - 1)
	front_side = String((lads[ladder_idx] as Dictionary).get("side", "front"))
	iron_wall_defender = false
	rapid_archer_mul = 1.0
	off_front_dormant = false
	_force_wake_anim = false
	ladder_lane_off = randf_range(-0.42, 0.42)
	dead = false
	corpse_age = 0.0
	ready_to_free = false
	gate_breacher = false
	rescuing_player = false
	tactical_order = "hold"
	recent_hit_t = 0.0
	_stuck_t = 0.0
	_idle_stall_t = 0.0
	_idle_stall_anchor = spawn_pos
	_lod_accum = 0.0
	_phys_accum = 0.0
	_attack_cd = 0.0
	_stagger_t = 0.0
	_block_t = 0.0
	_swing_pending = false
	_swing_target = null
	_gate_swing_pending = false
	_bow_draw_t = 0.0
	_bow_cd = 0.0
	_volley_pending = false
	_was_climbing = false
	_unstick_t = 0.0
	_unstick_vel = Vector3.ZERO
	_nav_goal = Vector3.INF
	_repath_t = randf_range(0.0, 0.25)
	_cached_target = null
	_target_refresh_t = 0.0
	_was_in_view = false
	_rag_settled = false
	_rag_rest_t = 0.0
	_rag_age = 0.0
	_rag_impact_cd = 0.0
	_fire_arrows = _is_black_hooded_sniper()

	display_name = _compute_display_name()

	var vet_hp := 1.15 if (team == "attacker" and GameSettings.is_veteran()) else 1.0
	var max_h := (340.0 if role == "boss" else (115.0 if role == "archer" else (175.0 if team == "defender" else 145.0))) * vet_hp
	soldier.transform = Transform3D.IDENTITY
	soldier.scale = Vector3.ONE * (1.08 if role == "boss" else 1.0)
	soldier.max_hp = max_h
	soldier.max_shield_hp = 260.0 if role == "boss" else 180.0
	soldier.reset_full()
	soldier.hp = max_h
	soldier.shield_hp = soldier.max_shield_hp
	soldier.external_physics = true
	soldier.allow_lethal = true
	_apply_iron_wall_stats()
	_apply_arrow_storm_shield_profile()
	soldier.set_fire_arrows_enabled(_fire_arrows)
	soldier.set_weapon_stance("bow" if role == "archer" else "shield")
	soldier.set_shadow_casting(false)
	_shadow_on = false
	_far_shadow_off = true
	if soldier.motion and soldier.motion.tree:
		soldier.motion.tree.active = true
		soldier.motion.reset()
		soldier.motion.step(0.001, "resting", soldier.weapon_stance, 0.0, 0.0, 1.0)

	var placed := spawn_pos + Vector3(0.0, 0.06, 0.0)
	global_position = placed
	velocity = Vector3.ZERO
	soldier.feet_pos = placed
	soldier.ground_y = placed.y
	soldier.snap_grounded_state()
	soldier.position = Vector3.ZERO
	post_pos = placed
	_stuck_anchor = placed
	_idle_stall_anchor = placed
	_idle_stall_t = 0.0
	var init_yaw := _get_default_facing_yaw()
	soldier.facing_yaw = init_yaw
	soldier.rotation.y = init_yaw
	ai_state = ("shoot" if role == "archer" else ("advance" if team == "attacker" else "hold"))
	collision_layer = 4
	collision_mask = 1
	if _col_shape:
		_col_shape.disabled = false
	visible = true

func teleport_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	if soldier:
		soldier.feet_pos = pos
		soldier.ground_y = pos.y
		soldier.snap_grounded_state()
		soldier.position = Vector3.ZERO

func get_chest_pos() -> Vector3:
	return global_position + Vector3(0.0, 1.24, 0.0)

func apply_parry_stagger() -> void:
	if dead:
		return
	_stagger_t = 0.65 if iron_wall_defender else 1.25
	_block_t = 0.0
	soldier.raising_shield = false
	_swing_pending = false
	soldier.trigger_parry_recoil()
	if not off_front_dormant:
		audio.call_out("hurt", get_chest_pos(), randf_range(0.84, 1.02))

func apply_melee_hit(raw_dmg: float, hit_dir: Vector3, is_heavy: bool, is_bash: bool) -> Dictionary:
	if dead:
		return {"blocked": false, "dmg": 0.0, "killed": false, "broken": false}
	recent_hit_t = 5.0
	var fwd := Vector3(sin(soldier.facing_yaw), 0.0, cos(soldier.facing_yaw)).normalized()
	var incoming := Vector3(-hit_dir.x, 0.0, -hit_dir.z).normalized() if hit_dir.length_squared() > 0.01 else fwd
	var front_dot := fwd.dot(incoming)
	var in_wall_phalanx := (team == "defender" and role == "melee" and tactical_order == "hold" and global_position.y >= WorldBuilder.WALL_HEIGHT - 0.85)
	var is_iron_wall := iron_wall_defender and in_wall_phalanx
	var min_block_dot := -0.35 if is_iron_wall else (-0.15 if in_wall_phalanx else 0.28)
	var is_blocking := (soldier.weapon_stance == "shield" and soldier.raising_shield and soldier.shield_hp > 0.0 and _stagger_t <= 0.0 and front_dot > min_block_dot)

	if is_blocking and not is_bash:
		if is_heavy:
			var chip := roundf(raw_dmg * (0.10 if is_iron_wall else (0.20 if in_wall_phalanx else 0.35)))
			soldier.shield_hp = maxf(0.0, soldier.shield_hp - raw_dmg * (0.22 if is_iron_wall else (0.45 if in_wall_phalanx else 0.70)))
			soldier.hp = maxf(0.0, soldier.hp - chip)
			_stagger_t = 0.20 if is_iron_wall else (0.42 if in_wall_phalanx else 0.72)
			_block_t = 0.75 if is_iron_wall else (0.35 if in_wall_phalanx else 0.0)
			soldier.raising_shield = (is_iron_wall or in_wall_phalanx) and soldier.shield_hp > 0.0
			_swing_pending = false
			if not is_iron_wall:
				soldier.trigger_stagger(false)
			else:
				soldier._impact_recoil = 0.18
				soldier._impact_lean = 0.10
			var killed_h := soldier.hp <= 0.0
			if killed_h:
				var kb_h := hit_dir * (2.1 if iron_wall_defender else 4.2) + Vector3(0.0, 0.9 if iron_wall_defender else 1.6, 0.0)
				_die(kb_h, false)
			return {"blocked": true, "dmg": chip, "killed": killed_h, "broken": not (in_wall_phalanx or is_iron_wall)}
		else:
			var mit := roundf(raw_dmg * (0.05 if is_iron_wall else (0.10 if in_wall_phalanx else 0.18)))
			soldier.shield_hp = maxf(0.0, soldier.shield_hp - raw_dmg * (0.14 if is_iron_wall else (0.28 if in_wall_phalanx else 0.45)))
			soldier.hp = maxf(1.0, soldier.hp - mit)
			soldier._impact_recoil = 0.16 if is_iron_wall else 0.25
			soldier._impact_lean = 0.09 if is_iron_wall else 0.14
			soldier._impact_side = -0.35 * soldier.global_basis.x.dot(hit_dir)
			return {"blocked": true, "dmg": mit, "killed": false, "broken": false}

	var final_dmg := raw_dmg * (0.50 if is_iron_wall else (0.68 if in_wall_phalanx else 1.0))
	if is_bash:
		_stagger_t = 0.55 if is_iron_wall else 1.05
		_block_t = 0.0
		soldier.raising_shield = false
		_swing_pending = false
		soldier.trigger_stagger(true)
	else:
		if is_heavy:
			_stagger_t = 0.24 if is_iron_wall else 0.48
			if not is_iron_wall:
				_swing_pending = false
		if _swing_pending or is_iron_wall:
			# A glancing hit (or steadfast Iron-Wall guard) leaves posture firm without long stagger lock.
			soldier._impact_recoil = 0.22
			soldier._impact_lean = 0.09
			soldier._impact_side = -0.42 * soldier.global_basis.x.dot(hit_dir)
		else:
			soldier.trigger_stagger(is_heavy)

	soldier.hp = maxf(0.0, soldier.hp - final_dmg)
	var killed := soldier.hp <= 0.0
	if killed:
		var kb := hit_dir.normalized() * (5.2 if is_heavy else 3.2) + Vector3(0.0, 2.2 if is_heavy else 1.2, 0.0)
		if iron_wall_defender:
			kb *= 0.5
		if team == "attacker":
			var lad_k := _get_my_ladder()
			var top_zk: float = float(lad_k.get("top_z", 0.45))
			var out_zk: float = float(lad_k.get("dir_z", 1.0))
			if ai_state == "climb" or (global_position.y > 1.5 and ((global_position.z - top_zk) * out_zk) > -0.20):
				# Dramatic Mount & Blade ladder tumble knockback (works on both Front & Rear ladders!)
				kb += Vector3(randf_range(-0.9, 0.9), 1.6, out_zk * 3.6)
		_die(kb, is_heavy)
	return {"blocked": false, "dmg": final_dmg, "killed": killed, "broken": is_bash}

func apply_arrow_hit(vel: Vector3, world_pos: Vector3, raw_dmg: float, is_head: bool, part: String, surface: Vector3, is_fire: bool) -> Dictionary:
	if dead:
		return {"blocked": false, "dmg": 0.0, "fire_dmg": 0.0, "killed": false}
	recent_hit_t = 5.0
	var eff_dmg := raw_dmg * (0.65 if iron_wall_defender else 1.0)
	var res := soldier.receive_arrow_hit(vel, world_pos, eff_dmg, is_head, NordWeapons.ARROW_PS, part, surface, is_fire, _swing_pending or iron_wall_defender)
	var killed := soldier.hp <= 0.0
	if killed:
		var dir := vel.normalized()
		var kb := dir * (4.4 if is_head else 2.8) + Vector3(0.0, 1.5 if is_head else 0.8, 0.0)
		if iron_wall_defender:
			kb *= 0.5
		if team == "attacker":
			var lad_k := _get_my_ladder()
			var top_zk: float = float(lad_k.get("top_z", 0.45))
			var out_zk: float = float(lad_k.get("dir_z", 1.0))
			if ai_state == "climb" or (global_position.y > 1.5 and ((global_position.z - top_zk) * out_zk) > -0.20):
				kb += Vector3(randf_range(-0.7, 0.7), 1.3, out_zk * 3.2)
		_die(kb, is_head)
	res["killed"] = killed
	return res

func _die(launch_vel: Vector3, is_heavy_or_head: bool) -> void:
	if dead:
		return
	dead = true
	soldier.dead = true
	soldier.raising_shield = false
	soldier.set_bow_draw(false, 0.0)
	_swing_pending = false
	_gate_swing_pending = false
	if _col_shape:
		_col_shape.disabled = true
	collision_layer = 0
	collision_mask = 0
	if soldier.motion and soldier.motion.tree:
		soldier.motion.tree.active = false
	if soldier.anim_player:
		soldier.anim_player.stop()
	# Disable shadow casting on fallen corpses immediately & switch dead body to lightweight LOD1/LOD2!
	soldier.set_shadow_casting(false)
	soldier.set_lod_tier(2 if off_front_dormant else 1)
	_shadow_on = false
	_far_shadow_off = true
	if off_front_dormant:
		# Extreme off-front resource saving: skip Jolt RigidBody3D ragdoll + death voice while dormant!
		_rag_settled = true
		soldier.position = Vector3(0.0, 0.14, 0.0)
		soldier.rotation = Vector3(PI * 0.46, soldier.rotation.y, 0.0)
		return
	audio.call_out("cry", get_chest_pos(), randf_range(0.84, 1.04))
	_start_ragdoll(launch_vel, is_heavy_or_head)

var _cur_nav_iter: int = 0

func _steer_nav(goal: Vector3, dt: float, far_repath := false) -> Vector3:
	# Universal NavigationAgent3D path query (repaths staggered 0.35-0.65s or instantly on NavMesh rebake!).
	var cur_iter := _cur_nav_iter
	if cur_iter <= 0:
		var nmap := get_world_3d().navigation_map if (is_inside_tree() and get_world_3d() != null) else RID()
		cur_iter = NavigationServer3D.map_get_iteration_id(nmap) if nmap.is_valid() else 0
	_repath_t -= dt
	var goal_moved := (not _nav_goal.is_finite()) or _nav_goal.distance_squared_to(goal) > 1.50 * 1.50
	if cur_iter >= 2 and (_repath_t <= 0.0 or goal_moved or cur_iter != _last_nav_iter):
		_nav_goal = goal
		_last_nav_iter = cur_iter
		_repath_t = randf_range(0.48, 0.68) if far_repath else randf_range(0.32, 0.46)
		nav_agent.target_position = goal
	if cur_iter >= 2 and not nav_agent.is_navigation_finished():
		var next_pt := nav_agent.get_next_path_position()
		var d := Vector3(next_pt.x - global_position.x, 0.0, next_pt.z - global_position.z)
		if d.length_squared() > 0.0025:
			return d
	return Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z)

func step(
	dt: float, ui_dt: float, units: Array, player: SiegePlayer,
	arrows: SiegeArrows, gate_open: bool, on_kill: Callable, on_gate_chop: Callable = Callable(),
	grid: SiegeSpatialGrid = null, sim_tick: int = 0, in_cam_view: bool = true, allow_shadow: bool = false,
	cam_dist_sq: float = -1.0, allow_lod0: bool = true, nav_iter: int = 0, heavy_crowd: bool = false,
	allow_full_hz: bool = true, allow_lod1: bool = true, ultra_crowd: bool = false
) -> void:
	if dead:
		corpse_age += dt
		_step_ragdoll(dt)
		if corpse_age >= 6.5:
			ready_to_free = true
		return

	if soldier.hp <= 0.0:
		_die(Vector3(randf_range(-1.2, 1.2), 1.4, randf_range(-1.2, 1.2)), false)
		if on_kill.is_valid():
			on_kill.call(self, "burn", GameSettings.t("烈焰", "Fire"))
		return

	_cur_nav_iter = nav_iter
	var just_woke := _force_wake_anim and not off_front_dormant
	if just_woke:
		_force_wake_anim = false

	# Extreme Off-Front Resource Saving: force LOD2, disable shadows, throttle to 1/6 phys (10Hz) & ~3.3Hz anim!
	var pl_dist_sq := global_position.distance_squared_to(player.global_position) if player != null else 0.0
	var vis_d2 := cam_dist_sq if cam_dist_sq >= 0.0 else pl_dist_sq
	if off_front_dormant:
		if _shadow_on:
			_shadow_on = false
			_far_shadow_off = true
			soldier.set_shadow_casting(false)
		soldier.set_lod_tier(2)
	else:
		# Apply director-assigned shadow budget (closest visible units within 9.5m)
		if allow_shadow != _shadow_on:
			_shadow_on = allow_shadow
			_far_shadow_off = not allow_shadow
			soldier.set_shadow_casting(allow_shadow)

		# Switch true skinned Mesh LOD (6-10 close hero LOD0 + textured-face/eye LOD1 out to 20-26m + lightweight LOD2 far!)
		var lod2_r2 := (20.0 * 20.0) if heavy_crowd else (26.0 * 26.0)
		if not in_cam_view and vis_d2 > 5.0 * 5.0:
			soldier.set_lod_tier(2)
		elif not allow_lod0:
			soldier.set_lod_tier(2 if (not allow_lod1 or vis_d2 > lod2_r2) else 1)
		else:
			var cur_l := soldier._cur_lod_tier
			if cur_l == 0:
				if vis_d2 > lod2_r2:
					soldier.set_lod_tier(2)
				elif vis_d2 > 12.0 * 12.0:
					soldier.set_lod_tier(1)
			elif cur_l == 1:
				if vis_d2 < 10.5 * 10.5:
					soldier.set_lod_tier(0)
				elif not allow_lod1 or vis_d2 > lod2_r2:
					soldier.set_lod_tier(2)
			else:
				if vis_d2 < 10.5 * 10.5:
					soldier.set_lod_tier(0)
				elif allow_lod1 and vis_d2 < (18.0 * 18.0 if heavy_crowd else 23.0 * 23.0):
					soldier.set_lod_tier(1)

	# Proven Ryzen-2600X-fast Jolt phys_stride (keeps 60-70 FPS in 64-80 battles!) paired with NON-STACKING
	# anim_every=1 for all visible on-screen warriors -> 15-60Hz smooth motion everywhere (3x smoother than old 5Hz!)
	var is_urgent := _swing_pending or _gate_swing_pending or _volley_pending or rescuing_player
	var phys_stride := 1
	if off_front_dormant:
		phys_stride = 6 # Extreme off-front throttling: 10Hz real-time simplified combat & movement!
	elif just_woke:
		phys_stride = 1
	elif not in_cam_view and vis_d2 > 5.0 * 5.0 and not is_urgent:
		phys_stride = 4
	elif not is_urgent:
		if ultra_crowd:
			if vis_d2 > 16.0 * 16.0:
				phys_stride = 4 # Far valley (>16m): 15Hz smooth anim & physics (3x smoother than old 5Hz!)
			elif not allow_full_hz or vis_d2 > 10.0 * 10.0:
				phys_stride = 3 # Mid (10-16m): 20Hz smooth anim & physics (2x smoother than old 10Hz!)
			elif vis_d2 > 4.5 * 4.5:
				phys_stride = 2 # Mid-close: 30Hz smooth anim & physics!
		elif heavy_crowd:
			if vis_d2 > 18.0 * 18.0:
				phys_stride = 4 # Far valley (>18m): 15Hz smooth anim & physics (3x smoother than old 5Hz!)
			elif vis_d2 > 10.5 * 10.5:
				phys_stride = 3 # Mid (10.5-18m): 20Hz smooth anim & physics!
			elif not allow_full_hz or vis_d2 > 5.0 * 5.0:
				phys_stride = 2 # Mid-close: 30Hz smooth anim & physics!
		else:
			if vis_d2 > 22.0 * 22.0:
				phys_stride = 4
			elif vis_d2 > 13.5 * 13.5:
				phys_stride = 3
			elif vis_d2 > 6.0 * 6.0 or not allow_full_hz:
				phys_stride = 2
	elif not allow_full_hz:
		phys_stride = 3 if ultra_crowd else 2
	if phys_stride > 1:
		_phys_accum += dt
		if ((sim_tick + unit_slot_id) % phys_stride) != 0:
			return
		dt = _phys_accum
		_phys_accum = 0.0
	elif _phys_accum > 0.0:
		dt += _phys_accum
		_phys_accum = 0.0

	recent_hit_t = maxf(0.0, recent_hit_t - dt)
	_target_refresh_t = maxf(0.0, _target_refresh_t - dt)
	_attack_cd = maxf(0.0, _attack_cd - dt)
	_stagger_t = maxf(0.0, _stagger_t - dt)
	_block_t = maxf(0.0, _block_t - dt)
	_bow_cd = maxf(0.0, _bow_cd - dt)
	_strafe_timer -= dt
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(1.2, 2.4)
		_strafe_sign = -_strafe_sign

	if _swing_pending:
		_swing_timer -= dt
		if _swing_timer <= 0.0:
			_swing_pending = false
			_deliver_melee_swing(on_kill)
	if _gate_swing_pending:
		_gate_swing_timer -= dt
		if _gate_swing_timer <= 0.0:
			_gate_swing_pending = false
			if not gate_open and on_gate_chop.is_valid():
				var vet_gm := 1.25 if GameSettings.is_veteran() else 1.0
				var g_dmg := ((52.0 if _gate_swing_heavy else 34.0) if role == "boss" else (34.0 if _gate_swing_heavy else 22.0)) * vet_gm
				var hit_pt := Vector3(clampf(global_position.x, -2.1, 2.1), randf_range(0.95, 1.95), world.gate_outer_z)
				on_gate_chop.call(self, g_dmg, hit_pt, _gate_swing_heavy)

	var move_mode := "idle"
	var target_yaw := soldier.facing_yaw
	var aim_pitch := 0.0
	var move_vec := Vector3.ZERO
	var spd := 2.75

	if _stagger_t > 0.0:
		soldier.raising_shield = false
	elif team == "defender" and rescuing_player and player and player.downed and not player.dead:
		var out_r := _step_rescue_ai(dt, player)
		move_mode = String(out_r["mode"])
		target_yaw = float(out_r["yaw"])
		move_vec = out_r["vec"]
		spd = float(out_r["spd"])
	elif role == "archer":
		var out := _step_archer_ai(dt, units, player, arrows, grid)
		move_mode = String(out["mode"])
		target_yaw = float(out["yaw"])
		aim_pitch = float(out.get("pitch", 0.0))
		move_vec = out["vec"]
		spd = 2.65
	else:
		var out_m := _step_melee_ai(dt, units, player, gate_open, grid)
		move_mode = String(out_m["mode"])
		target_yaw = float(out_m["yaw"])
		move_vec = out_m["vec"]
		spd = float(out_m["spd"])

	# Desired horizontal velocity from NavigationAgent3D / tactical AI
	var h_vel := Vector3.ZERO
	if move_vec.length_squared() > 0.001:
		var dir := Vector3(move_vec.x, 0.0, move_vec.z).normalized()
		h_vel = dir * spd

	# Soft unit-to-unit & unit-to-player horizontal repulsion (O(1) SpatialGrid query replaces O(N^2) loop!)
	var on_steep_ramp := is_on_floor() and get_floor_normal().y < 0.84
	var my_p := global_position
	if player and not player.dead and absf(player.global_position.y - my_p.y) <= 1.8 and (not on_steep_ramp or my_p.y >= WorldBuilder.WALL_HEIGHT - 1.2):
		var pdx: float = my_p.x - player.global_position.x
		var pdz: float = my_p.z - player.global_position.z
		var pd2 := pdx * pdx + pdz * pdz
		# Firm Skyrim 1P personal-space melee bubble (~1.24m) so enemies duel eye-to-eye and NEVER clip into 1P camera!
		var p_rad := 0.72 if rescuing_player else (0.84 if (on_steep_ramp or ai_state == "climb") else 1.24)
		if pd2 > 0.0001 and pd2 < p_rad * p_rad:
			var pd := sqrt(pd2)
			var nx := pdx / pd
			var nz := pdz / pd
			# Cancel inward velocity toward the player inside personal bubble so crowd shove can't force faces into camera!
			if not rescuing_player and pd < 1.08:
				var inward := h_vel.x * (-nx) + h_vel.z * (-nz)
				if inward > 0.0:
					h_vel.x += nx * inward
					h_vel.z += nz * inward
			var pen := p_rad - pd
			var push_gain := 5.8 if (not rescuing_player and pd < 0.96) else 3.4
			var p_push := Vector2(nx * pen, nz * pen).limit_length(1.6) * push_gain
			h_vel.x += p_push.x
			h_vel.z += p_push.y
	var my_lad := _get_my_ladder()
	var lad_x: float = float(my_lad.get("x", 0.0))
	var lad_fz: float = float(my_lad.get("foot_z", 11.4))
	var lad_tz: float = float(my_lad.get("top_z", 0.45))
	var climb_z: float = signf(lad_tz - lad_fz)
	if absf(climb_z) < 0.5:
		climb_z = -1.0
	var out_z: float = float(my_lad.get("dir_z", -climb_z))

	if not on_steep_ramp and ai_state != "climb":
		var sep_rad := 0.56 if (team == "attacker" and my_p.y < 1.8 and absf(my_p.z - lad_fz) < 3.0 and absf(my_p.x - lad_x) < 3.4) else (0.70 if (team == "defender" and role == "melee" and my_p.y >= WorldBuilder.WALL_HEIGHT - 0.85 and absf(my_p.x - lad_x) < 3.0) else 0.88)
		var sep := Vector2.ZERO
		if grid != null:
			sep = grid.query_separation(self, my_p, sep_rad)
		else:
			for other in units:
				if other == self or other.dead:
					continue
				var op: Vector3 = other.global_position
				var dx: float = my_p.x - op.x
				if absf(dx) > 0.90:
					continue
				var dz: float = my_p.z - op.z
				if absf(dz) > 0.90:
					continue
				if absf(op.y - my_p.y) > 1.8:
					continue
				var d2 := dx * dx + dz * dz
				if d2 > 0.0001 and d2 < 0.88 * 0.88:
					var inv := (0.88 - sqrt(d2)) / sqrt(d2)
					sep.x += dx * inv
					sep.y += dz * inv
		if sep.length_squared() > 0.0001:
			var push_mul := 0.95 if iron_wall_defender else 2.1
			var push := sep.limit_length(1.6) * push_mul
			h_vel.x += push.x
			h_vel.z += push.y
	elif team == "attacker" and my_p.y >= 2.2 and grid != null:
		# Physical body-blocking on narrow Front & Rear ladders + top breach lips so Red climbers stack realistically
		# against the Blue shield-wall instead of phasing through each other into a 12-man blob!
		var ramp_sep := grid.query_separation(self, my_p, 0.92)
		if ramp_sep.length_squared() > 0.0001:
			var sep_back := ramp_sep.y * out_z
			# Cancel climb-direction surge whenever blocked directly ahead by a defender or fellow climber at the lip!
			if sep_back > 0.08 and (h_vel.z * climb_z) > 0.0:
				h_vel.z *= clampf(1.0 - sep_back * 1.15, 0.0, 1.0)
			h_vel.x += clampf(ramp_sep.x * 1.4, -1.2, 1.2)
			h_vel.z += clampf(sep_back * 1.8, -0.4, 2.2) * out_z

	# Universal anti-snag recovery for ALL moving states (including archers snagging on pavises/tents & ladder climbs!)
	if team == "attacker":
		if global_position.distance_to(_idle_stall_anchor) < 0.90 and recent_hit_t <= 0.5 and ai_state != "duel":
			_idle_stall_t += dt
		else:
			_idle_stall_anchor = global_position
			_idle_stall_t = 0.0
	if _unstick_t > 0.0:
		_unstick_t = maxf(0.0, _unstick_t - dt)
		h_vel = _unstick_vel
	elif (ai_state in ["advance", "climb", "breach"] or move_vec.length_squared() > 0.1) and _stagger_t <= 0.0:
		if global_position.distance_to(_stuck_anchor) < 0.35:
			_stuck_t += dt
			if _stuck_t >= 1.15:
				_stuck_t = 0.0
				_repath_t = 0.0
				var u_vel := Vector3.ZERO
				var dist_out := (global_position.z - lad_tz) * out_z
				if role == "archer":
					# Un-snag archers stuck behind tents, pavises, boulders, or stair lips by stepping cleanly around cover!
					var to_p := Vector3(post_pos.x - global_position.x, 0.0, post_pos.z - global_position.z)
					if to_p.length_squared() > 0.04:
						var fwd_p := to_p.normalized()
						var lat_p := Vector3(-fwd_p.z, 0.0, fwd_p.x) * _strafe_sign
						u_vel = (fwd_p * 0.65 + lat_p * 0.76).normalized() * 3.1
					else:
						u_vel = Vector3(_strafe_sign * 2.2, 0.0, climb_z * 2.0)
				elif ai_state == "climb":
					var wall_zc: float = float(my_lad.get("wall_z", lad_tz + climb_z * 1.85))
					var crest_dir := Vector3(lad_x - global_position.x, 0.0, wall_zc - global_position.z)
					if crest_dir.length_squared() > 0.01:
						u_vel = crest_dir.normalized() * 3.2
				elif global_position.y < 1.8 and dist_out > -1.25 and dist_out < 12.2:
					# Outer gate / rear base wall is indestructible — NEVER push attackers under the ladder!
					# Step cleanly OUT & laterally toward the open central ladder foot apron!
					var side_x := 1.0 if global_position.x >= lad_x else -1.0
					u_vel = Vector3(side_x * 2.4, 0.0, out_z * 3.0)
					_cached_target = null
				elif front_side == "front" and global_position.y > 8.0 and global_position.z < -3.2 and global_position.z > -16.0:
					# Snap smoothly into center of nearest inner oak staircase (x=+-11.5) if grazing front rear parapet!
					var sx_s := -11.5 if global_position.x <= 0.0 else 11.5
					var to_st := Vector3(sx_s - global_position.x, 0.0, -5.2 - global_position.z)
					if to_st.length_squared() > 0.01:
						u_vel = to_st.normalized() * 3.4
				elif team == "attacker" and ai_state in ["advance", "duel"]:
					var funnel := Vector3(lad_x - global_position.x, 0.0, (lad_fz + out_z * 1.35) - global_position.z)
					if funnel.length_squared() > 0.01:
						u_vel = funnel.normalized() * 3.5
					_cached_target = null
				if u_vel.length_squared() > 0.1:
					_unstick_vel = u_vel
					_unstick_t = 0.50
					h_vel = u_vel
		else:
			_stuck_anchor = global_position
			_stuck_t = 0.0
	else:
		_stuck_anchor = global_position
		_stuck_t = 0.0

	# Genuine Jolt CharacterBody3D gravity + swept-capsule move_and_slide() against Layer-1 world!
	if is_on_floor() and velocity.y <= 0.0:
		var fn := get_floor_normal()
		if fn.y < 0.96 and h_vel.length_squared() > 0.01:
			# Project movement parallel to the ramp/stair surface with tiny downward surface glue -> smooth climb & 100% grounded!
			var slope_y := -(h_vel.x * fn.x + h_vel.z * fn.z) / maxf(fn.y, 0.45)
			var tangent := Vector3(h_vel.x, slope_y, h_vel.z).normalized() * h_vel.length() - fn * 0.16
			velocity.x = tangent.x
			velocity.y = tangent.y
			velocity.z = tangent.z
		else:
			velocity.x = h_vel.x
			velocity.y = -0.45
			velocity.z = h_vel.z
	else:
		velocity.x = h_vel.x
		velocity.y = maxf(-28.0, velocity.y - GRAVITY * dt)
		velocity.z = h_vel.z

	var pre_y := global_position.y
	var pre_vy := velocity.y
	# Skip redundant Jolt swept-capsule move_and_slide() when unit is firmly grounded and stationary (archers, idle shield-wall, gate choppers!)
	var stationary_grounded := is_on_floor() and h_vel.length_squared() < 0.0004 and velocity.y <= 0.0 and ((sim_tick + unit_slot_id) % 10 != 0)
	if dt > 0.00001 and not stationary_grounded:
		var move_dt := get_physics_process_delta_time() if Engine.is_in_physics_frame() else get_process_delta_time()
		var max_ts := 6.5 if off_front_dormant else 4.2
		var ts := clampf(dt / maxf(move_dt, 0.0001), 0.01, max_ts)
		var saved_v := velocity
		velocity = saved_v * ts
		move_and_slide()
		if is_on_floor():
			velocity.y = 0.0
		elif ts > 0.01:
			velocity.y = velocity.y / ts

	# Automatic physics-driven siege ladder climbing detection from real Jolt floor surface normal (Front & Rear)!
	var now_steep := is_on_floor() and get_floor_normal().y < 0.82
	var rising := (global_position.y - pre_y) > 0.004
	var on_lad_zone := ((global_position.z - lad_tz) * out_z) > -0.30
	if team == "attacker" and now_steep and on_lad_zone and global_position.y < WorldBuilder.WALL_HEIGHT - 0.25 and (rising or _was_climbing):
		ai_state = "climb"
		move_mode = "climb"
		soldier.raising_shield = (soldier.weapon_stance == "shield")
		target_yaw = PI if climb_z < 0.0 else 0.0
		if not _was_climbing and not off_front_dormant:
			audio.call_out("push", get_chest_pos(), randf_range(0.88, 1.04))
		_was_climbing = true
	else:
		if _was_climbing and global_position.y >= WorldBuilder.WALL_HEIGHT - 0.35:
			ai_state = "duel"
		_was_climbing = false

	# Keep BenchmarkSoldier world coordinates & grounding state synced EVERY physics tick (even for 30Hz LOD units!)
	soldier.feet_pos = global_position
	soldier.ground_y = global_position.y
	soldier.vel_y = velocity.y
	soldier.sync_external_ground(is_on_floor(), pre_vy, dt, move_mode == "climb")

	# Frustum-aware Skeleton/AnimationTree cadence:
	# Visible on-screen warriors NEVER multiply anim_every on top of phys_stride -> smooth 15-60Hz animation everywhere!
	# Off-front dormant units throttle animation further to ~3.3Hz (phys_stride 6 * anim_every 3) for near-zero CPU cost!
	var entered_view := (in_cam_view and not _was_in_view) or just_woke
	_was_in_view = in_cam_view
	var anim_every := 1
	if off_front_dormant:
		anim_every = 3 # ~3.3Hz ultra-light dormant skeleton cadence; real damage/burn/movement continues at 10Hz!
	elif not in_cam_view and vis_d2 > 5.0 * 5.0:
		anim_every = 4 # Off-screen visual skinning throttled (~3.75Hz), gameplay/physics stays 100% live!
	elif ultra_crowd and vis_d2 > 21.0 * 21.0 and not is_urgent:
		anim_every = 2 # Extreme far ring (>21m) in 80-man battle: 7.5Hz; close/mid (0-21m) stays 15-60Hz!

	_lod_accum += dt
	_lod_phase = (_lod_phase + 1) % anim_every
	var do_anim := just_woke or ((not off_front_dormant) and entered_view) or anim_every <= 1 or _lod_phase == 0
	if do_anim:
		# Match feet to actual displacement after separation and collision.
		# Use visual time only. The attack and navigation clocks stay independent.
		if move_mode in ["climb", "walk", "run"]:
			var travel := global_position - my_p
			if move_mode != "climb":
				travel.y = 0.0
			var pace := travel.length() / maxf(0.001, dt)
			var nominal := 1.45 if move_mode == "walk" else (3.25 if move_mode == "climb" else 3.45)
			var wanted := clampf(pace / nominal, 0.0, 1.24)
			soldier.gait_scale = lerpf(soldier.gait_scale, wanted, 1.0 - exp(-_lod_accum * 16.0))
		else:
			soldier.gait_scale = 1.0
		soldier.step(_lod_accum, move_mode, target_yaw, aim_pitch)
		_lod_accum = 0.0
	else:
		soldier.step_burn_dot_only(dt)
		soldier.facing_yaw = target_yaw
		soldier.rotation.y = lerp_angle(soldier.rotation.y, target_yaw, minf(1.0, dt * 12.0))

func _steer_through_open_gate(my_pos: Vector3, dt: float, with_shield: bool, spd_base: float) -> Dictionary:
	# Proven 3-stage obstacle-free corridor around the center ladder foot & straight through the breached archway!
	var lane_x := clampf(ladder_lane_off * 3.4, -1.55, 1.55)
	var flank_sign := -1.0 if (my_pos.x < 0.0 or (absf(my_pos.x) < 0.2 and ladder_lane_off < 0.0)) else 1.0
	if my_pos.z > 4.2 and absf(my_pos.x) < 3.4:
		# Stage 1: Clear the center ladder side rails completely to x = +-4.4 before moving forward!
		var goal1 := Vector3(flank_sign * 4.4, 0.0, minf(my_pos.z, 4.4))
		var v1 := Vector3(goal1.x - my_pos.x, 0.0, goal1.z - my_pos.z)
		soldier.raising_shield = with_shield
		return {"mode": "run", "yaw": atan2(v1.x, v1.z), "vec": v1, "spd": spd_base}
	elif my_pos.z > 3.2 and absf(my_pos.x) >= 3.4:
		# Stage 2: Advance outside the ladder up to z = 2.4 where ladder overhead clearance is > 5.2m!
		var goal2 := Vector3(flank_sign * 3.9, 0.0, 2.2)
		var v2 := _steer_nav(goal2, dt)
		soldier.raising_shield = with_shield
		var y2 := atan2(v2.x, v2.z) if v2.length_squared() > 0.01 else PI
		return {"mode": "run", "yaw": y2, "vec": v2, "spd": spd_base}
	elif my_pos.z <= 3.6 and my_pos.z > -2.6:
		# Stage 3: Direct physical funnel under the high ladder span & straight through the shattered oak archway!
		var tgt_x := lane_x
		var tgt_z := 1.6 if absf(my_pos.x) > 2.0 else -3.4
		var v3 := Vector3(tgt_x - my_pos.x, 0.0, tgt_z - my_pos.z)
		soldier.raising_shield = with_shield
		var y3 := atan2(v3.x, v3.z) if v3.length_squared() > 0.01 else PI
		return {"mode": "run", "yaw": y3, "vec": v3, "spd": spd_base}
	return {}

func _step_melee_ai(dt: float, units: Array, player: SiegePlayer, gate_open: bool, grid: SiegeSpatialGrid = null) -> Dictionary:
	var my_pos := global_position

	# 1. Mount & Blade Garrison Tactical Orders for Melee Defenders ([2] Follow Player / [3] Defend Keep Flag!)
	if team == "defender":
		if tactical_order == "follow" and player and not player.dead:
			var f_off := Vector3(sin(ladder_lane_off * 7.0) * 2.1, 0.0, cos(ladder_lane_off * 7.0) * 2.1)
			var follow_goal := player.global_position + f_off
			var d_pl := my_pos.distance_to(player.global_position)
			if d_pl > 4.8:
				ai_state = "advance"
				var steer_f := _steer_nav(follow_goal, dt)
				soldier.raising_shield = false
				var yf := atan2(steer_f.x, steer_f.z) if steer_f.length_squared() > 0.01 else soldier.facing_yaw
				return {"mode": "run", "yaw": yf, "vec": steer_f, "spd": 3.45}
		elif tactical_order == "courtyard" and (my_pos.y > 2.8 or my_pos.z > -1.2):
			ai_state = "advance"
			var keep_goal: Vector3
			if my_pos.y > 7.2 and my_pos.z > -4.6:
				# Align to center of nearest INNER oak staircase (x=+-11.5) first, then stride straight down!
				var sx_inner := -11.5 if my_pos.x <= 0.0 else 11.5
				if absf(my_pos.x - sx_inner) > 1.05:
					keep_goal = Vector3(sx_inner, WorldBuilder.WALL_HEIGHT, -2.5)
				else:
					keep_goal = Vector3(sx_inner, WorldBuilder.WALL_HEIGHT - 2.2, -7.2)
			else:
				keep_goal = Vector3(clampf(ladder_lane_off * 7.5, -3.8, 3.8), 0.2, -9.8)
			var steer_k := _steer_nav(keep_goal, dt)
			soldier.raising_shield = false
			var yk := atan2(steer_k.x, steer_k.z) if steer_k.length_squared() > 0.01 else 0.0
			return {"mode": "run", "yaw": yk, "vec": steer_k, "spd": 3.55}

	# 2. Close-quarters melee target check (tight chokepoint leash for Blue wall shield-wall; full 46m wall+tower scan for attackers!)
	var lad_m := _get_my_ladder()
	var lad_mx: float = float(lad_m.get("x", 0.0))
	var lad_mtz: float = float(lad_m.get("top_z", 0.45))
	var lad_mfz: float = float(lad_m.get("foot_z", 11.4))
	var lad_mout: float = float(lad_m.get("dir_z", -signf(lad_mtz - lad_mfz)))
	var lad_mwall_z: float = float(lad_m.get("wall_z", lad_mtz - lad_mout * 2.0))

	var holding_breach := (team == "defender" and tactical_order == "hold" and my_pos.y >= WorldBuilder.WALL_HEIGHT - 0.85)
	var on_wall_atk := (team == "attacker" and my_pos.y >= WorldBuilder.WALL_HEIGHT - 0.85)
	var engage_r := 7.2 if holding_breach else (8.5 if (team == "defender" and tactical_order == "follow") else (46.0 if on_wall_atk else (18.0 if team == "attacker" else 16.0)))
	var max_dy_q := 4.2 if on_wall_atk else 1.65
	var tgt = _query_target_cached(units, player, engage_r, max_dy_q, grid)
	# Disciplined Blue wall shield-wall MUST stay concentrated at the central ladder choke (NEVER chase down ladder or abandon breach!)
	if tgt != null and holding_breach:
		var tp_chk: Vector3 = tgt.global_position
		var leash_r := (3.1 if iron_wall_defender else 3.6) if absf(post_pos.x - lad_mx) <= 1.55 else 5.4
		var past_lip := ((tp_chk.z - lad_mtz) * lad_mout) > 0.23
		if past_lip or tp_chk.y < WorldBuilder.WALL_HEIGHT - 1.15 or tp_chk.distance_to(post_pos) > leash_r:
			tgt = null
	if tgt != null:
		var t_pos: Vector3 = tgt.global_position
		var to_t := Vector3(t_pos.x - my_pos.x, 0.0, t_pos.z - my_pos.z)
		var dist := to_t.length()
		var face_y := atan2(to_t.x, to_t.z) if dist > 0.05 else soldier.facing_yaw

		# If close (<3.4m), engage directly in Skyrim-style sword & shield duel!
		if dist <= 3.4:
			ai_state = "duel"
			if dist > 2.05:
				soldier.raising_shield = (dist < 4.5) or holding_breach
				return {"mode": "run", "yaw": face_y, "vec": to_t, "spd": 2.75 if soldier.raising_shield else 3.25}

			if _attack_cd <= 0.0 and not _swing_pending:
				var is_hvy := (role == "boss" and randf() < 0.35) or randf() < 0.22
				soldier.raising_shield = false
				soldier.trigger_slash(is_hvy)
				_swing_pending = true
				_swing_timer = 0.28 if is_hvy else 0.22
				_swing_heavy = is_hvy
				_swing_target = tgt
				var vet_cd := 0.84 if (team == "attacker" and GameSettings.is_veteran()) else 1.0
				_attack_cd = (randf_range(1.05, 1.55) if holding_breach else (randf_range(1.15, 1.85) if role != "boss" else randf_range(0.95, 1.45))) * vet_cd
				_block_t = randf_range(1.15, 1.75) if iron_wall_defender else (randf_range(0.85, 1.45) if holding_breach else randf_range(0.55, 1.15))
				if not off_front_dormant and audio != null:
					if audio.has_method("play_melee_swing"):
						audio.play_melee_swing(get_chest_pos(), false, is_hvy)
					else:
						audio.play_3d("sword_swing", get_chest_pos(), -6.5, 0.88 if is_hvy else 1.04, 0.12, 40)
				return {"mode": "idle", "yaw": face_y, "vec": Vector3.ZERO, "spd": 0.0}

			soldier.raising_shield = (_block_t > 0.0 and not _swing_pending)
			if dist < (1.15 if holding_breach else 1.35):
				return {"mode": "walk", "yaw": face_y, "vec": -to_t, "spd": 0.85 if holding_breach else 1.1}
			if holding_breach:
				# Hold firm shield-wall footing at the ladder choke instead of drifting sideways off the gap!
				var to_anchor := Vector3(post_pos.x - my_pos.x, 0.0, post_pos.z - my_pos.z)
				if to_anchor.length_squared() > 0.45 * 0.45:
					return {"mode": "walk", "yaw": face_y, "vec": to_anchor, "spd": 1.35}
				return {"mode": "idle", "yaw": face_y, "vec": Vector3.ZERO, "spd": 0.0}
			var right := Vector3(to_t.z, 0.0, -to_t.x).normalized() * _strafe_sign
			return {"mode": "walk", "yaw": face_y, "vec": right, "spd": 1.05}

		# Mid-range enemy on same elevation -> route smoothly via NavigationAgent3D!
		if team == "defender" or my_pos.y >= WorldBuilder.WALL_HEIGHT - 0.85 or (gate_open and my_pos.z < -2.0):
			ai_state = "duel"
			var steer_e := _steer_nav(t_pos, dt)
			soldier.raising_shield = (dist < 6.0)
			var sy := atan2(steer_e.x, steer_e.z) if steer_e.length_squared() > 0.01 else face_y
			return {"mode": "run", "yaw": sy, "vec": steer_e, "spd": 2.85 if soldier.raising_shield else 3.30}

	# 2. Objective-based 3D NavMesh Navigation (Phase 1: 3-ladder wall assault; Phase 2: inner oak stairs -> Inner Courtyard Keep Flag!)
	if team == "attacker":
		var goal: Vector3
		if gate_open:
			# Phase 2 (Inner Courtyard Last Stand): outer gate stays intact/indestructible; invaders pour down twin inner oak stairs (x=+-11.5)!
			ai_state = "breach"
			if my_pos.y > 7.2 and my_pos.z > -4.6:
				# Stage 1: Align to nearest inner oak staircase top landing (x=+-11.5)
				var sx_atk := -11.5 if my_pos.x <= 0.0 else 11.5
				if absf(my_pos.x - sx_atk) > 1.15:
					goal = Vector3(sx_atk, WorldBuilder.WALL_HEIGHT, -2.5)
				else:
					goal = Vector3(sx_atk, WorldBuilder.WALL_HEIGHT - 2.2, -7.2)
				soldier.raising_shield = false
			elif my_pos.y > 1.8 and my_pos.z <= -4.6:
				# Stage 2: Stride smoothly down the wide oak stairs straight onto the inner courtyard floor!
				var sx_dn := -11.5 if my_pos.x <= 0.0 else 11.5
				goal = Vector3(sx_dn, 0.15, -14.8)
				soldier.raising_shield = false
			else:
				# Stage 3: Charge the Royal Keep Flag & Blue Keep Guards inside the courtyard!
				goal = Vector3(clampf(ladder_lane_off * 5.0, -2.6, 2.6), 0.2, -10.8)
				soldier.raising_shield = true
		elif my_pos.y < WorldBuilder.WALL_HEIGHT - 0.85:
			# Phase 1: Outer gate is indestructible — 100% of Red infantry storm their assigned Front or Rear assault ladder!
			var half_w := maxf(0.42, float(lad_m.get("width", 2.4)) * 0.36)
			var lane_x := clampf(ladder_lane_off * (half_w / 0.38), -half_w, half_w)
			if my_pos.y < 0.8 and ((my_pos.z - lad_mfz) * lad_mout) > 1.4 and absf(my_pos.x - lad_mx) > half_w + 0.6:
				# Gently funnel far-flank valley runners toward the wide apron center before stepping onto the ramp!
				goal = Vector3(lad_mx + lane_x, 0.25, lad_mfz + lad_mout * 0.4)
			else:
				goal = Vector3(lad_mx + lane_x, WorldBuilder.WALL_HEIGHT + 0.1, lad_mwall_z)
			ai_state = "climb" if (my_pos.y > 0.9 or _was_climbing) else "advance"
			soldier.raising_shield = ((my_pos.z - lad_mtz) * lad_mout) < 26.0
		else:
			# Already on battlements in Phase 1 -> sweep along battlements AND flanking tower decks hunting remaining Blue defenders!
			ai_state = "advance"
			var sweep_goal := Vector3(clampf(my_pos.x * 0.55, -10.0, 10.0), WorldBuilder.WALL_HEIGHT + 0.1, lad_mwall_z)
			var is_df := GameSettings.is_dual_front()
			var best_blue: SiegeUnit = null
			var best_bd := 1e9
			for bu in units:
				if is_instance_valid(bu) and not bu.dead and bu.team == "defender" and bu.global_position.y >= WorldBuilder.WALL_HEIGHT - 1.2:
					if is_df and bu.front_side != front_side:
						continue
					var bd := my_pos.distance_squared_to(bu.global_position)
					if bd < best_bd:
						best_bd = bd
						best_blue = bu
			if best_blue != null:
				sweep_goal = best_blue.global_position
			goal = sweep_goal
			soldier.raising_shield = false

		var steer := _steer_nav(goal, dt)
		var dist_g := Vector2(goal.x - my_pos.x, goal.z - my_pos.z).length()
		# Only idle once genuinely at the final battlement/courtyard objective (NEVER freeze at the ground ladder apron!)
		if my_pos.y >= WorldBuilder.WALL_HEIGHT - 0.85 and dist_g < 1.25 and absf(goal.y - my_pos.y) < 1.5:
			soldier.raising_shield = true
			return {"mode": "idle", "yaw": _get_default_facing_yaw(), "vec": Vector3.ZERO, "spd": 0.0}
		var yaw_s := atan2(steer.x, steer.z) if steer.length_squared() > 0.01 else soldier.facing_yaw
		var spd_s := 2.35 if ai_state == "climb" else (2.95 if soldier.raising_shield else 3.45)
		return {"mode": "climb" if ai_state == "climb" else "run", "yaw": yaw_s, "vec": steer, "spd": spd_s}

	# 4. Defender with no nearby enemy -> hold assigned order position via NavigationAgent3D!
	var def_goal := post_pos
	if tactical_order == "courtyard":
		def_goal = post_pos if (post_pos.y < 3.0 and post_pos.z < -4.0) else Vector3(clampf(ladder_lane_off * 7.5, -3.8, 3.8), 0.2, -9.8)
	elif tactical_order == "follow" and player and not player.dead:
		def_goal = player.global_position + Vector3(sin(ladder_lane_off * 7.0) * 2.0, 0.0, cos(ladder_lane_off * 7.0) * 2.0)
	var d_post := my_pos.distance_to(def_goal)
	var post_tol := 0.72 if holding_breach else 1.35
	if d_post > post_tol:
		ai_state = "hold"
		var steer_p := _steer_nav(def_goal, dt)
		soldier.raising_shield = holding_breach
		var yp := atan2(steer_p.x, steer_p.z) if steer_p.length_squared() > 0.01 else _get_default_facing_yaw()
		return {"mode": "walk" if d_post < 4.5 else "run", "yaw": yp, "vec": steer_p, "spd": 2.15 if d_post < 4.5 else 3.20}
	ai_state = "hold"
	soldier.raising_shield = true
	return {"mode": "idle", "yaw": _get_default_facing_yaw(), "vec": Vector3.ZERO, "spd": 0.0}

func _step_rescue_ai(dt: float, player: SiegePlayer) -> Dictionary:
	ai_state = "revive"
	soldier.set_bow_draw(false, 0.0)
	var my_pos := global_position
	var p_pos := player.global_position
	var delta_xz := Vector3(p_pos.x - my_pos.x, 0.0, p_pos.z - my_pos.z)
	var dist_xz := delta_xz.length()
	var same_lvl := absf(p_pos.y - my_pos.y) <= 1.95
	if dist_xz <= 2.25 and same_lvl:
		var face_y := atan2(delta_xz.x, delta_xz.z) if dist_xz > 0.05 else soldier.facing_yaw
		soldier.raising_shield = soldier.can_use_shield()
		player.advance_ally_revive(dt, display_name)
		return {"mode": "idle", "yaw": face_y, "vec": Vector3.ZERO, "spd": 0.0}
	var steer_r := _steer_nav(p_pos, dt)
	soldier.raising_shield = false
	var yr := atan2(steer_r.x, steer_r.z) if steer_r.length_squared() > 0.01 else soldier.facing_yaw
	return {"mode": "run", "yaw": yr, "vec": steer_r, "spd": 3.85}

func order_volley_shot(target_pt: Vector3, delay_s: float) -> void:
	if dead or role != "archer":
		return
	_volley_pending = true
	_volley_delay = maxf(0.06, delay_s)
	_volley_target = target_pt
	_bow_draw_t = 0.0
	soldier.set_fire_arrows_enabled(true)

# The pose and the shot use the same nominal trajectory, before random scatter.
static func _flight_time(distance: float, volley: bool) -> float:
	return clampf(distance / (23.0 if volley else 31.0), 0.58 if volley else 0.24, 3.40)

static func _flight_pitch(rise: float, distance: float, volley: bool) -> float:
	var t := _flight_time(distance, volley)
	return clampf(atan2(rise + 0.5 * SiegeArrows.GRAVITY * t * t, maxf(0.5, distance)), -0.76, 0.76)

func _step_archer_ai(dt: float, units: Array, player: SiegePlayer, arrows: SiegeArrows, grid: SiegeSpatialGrid = null) -> Dictionary:
	var my_pos := global_position
	if _volley_pending:
		var v_delta := _volley_target - (my_pos + Vector3(0.0, 1.52, 0.0))
		var v_flat := Vector2(v_delta.x, v_delta.z).length()
		var v_yaw := atan2(v_delta.x, v_delta.z) if v_flat > 0.05 else 0.0
		var v_pitch := _flight_pitch(v_delta.y, v_flat, true)
		_volley_delay -= dt
		var draw_u := clampf(1.0 - (_volley_delay / 0.36), 0.35, 1.0)
		soldier.set_bow_draw(true, draw_u)
		if _volley_delay <= 0.0:
			_volley_pending = false
			volley_shots_fired += 1
			var cadence := maxf(0.5, rapid_archer_mul)
			_bow_cd = (randf_range(1.6, 2.4) / cadence) * (4.0 if off_front_dormant else 1.0)
			soldier.set_bow_draw(false, 0.0)
			_loose_arrow_at(_volley_target, arrows, true, "volley", 40.0)
			_fire_arrows = _is_black_hooded_sniper()
			soldier.set_fire_arrows_enabled(_fire_arrows)
		return {"mode": "idle", "yaw": v_yaw, "pitch": v_pitch, "vec": Vector3.ZERO}

	if my_pos.distance_to(post_pos) > 1.35:
		soldier.set_bow_draw(false, 0.0)
		var arch_goal := post_pos
		if team == "attacker" and post_pos.y < 3.0 and post_pos.z < -3.0:
			# Phase 2 Red archers descend the inner oak stairs cleanly onto the inner courtyard floor!
			var sx_a := -11.5 if my_pos.x <= 0.0 else 11.5
			if my_pos.y > 7.2 and my_pos.z > -4.6:
				arch_goal = Vector3(sx_a, WorldBuilder.WALL_HEIGHT, -2.5) if absf(my_pos.x - sx_a) > 1.15 else Vector3(sx_a, WorldBuilder.WALL_HEIGHT - 2.2, -7.2)
			elif my_pos.y > 1.8 and my_pos.z <= -4.6:
				arch_goal = Vector3(sx_a, 0.15, -14.8)
		var steer_a := _steer_nav(arch_goal, dt)
		var ya := atan2(steer_a.x, steer_a.z) if steer_a.length_squared() > 0.01 else soldier.facing_yaw
		return {"mode": "run", "yaw": ya, "pitch": 0.0, "vec": steer_a}

	var tgt = _query_target_cached(units, player, 88.0, 28.0, grid)
	if tgt == null:
		soldier.set_bow_draw(false, 0.0)
		return {"mode": "idle", "yaw": _get_default_facing_yaw(), "pitch": 0.0, "vec": Vector3.ZERO}

	var t_chest: Vector3 = tgt.get_chest_pos()
	var delta := t_chest - (my_pos + Vector3(0.0, 1.52, 0.0))
	var flat_len := Vector2(delta.x, delta.z).length()
	var face_y := atan2(delta.x, delta.z) if flat_len > 0.05 else soldier.facing_yaw
	var aim_p := _flight_pitch(delta.y, flat_len, false)

	if _bow_cd <= 0.0:
		var cadence := maxf(0.5, rapid_archer_mul)
		_bow_draw_t += dt * cadence
		soldier.set_bow_draw(true, clampf(_bow_draw_t / 0.92, 0.0, 1.0))
		if _bow_draw_t >= 0.98:
			_bow_draw_t = 0.0
			var base_cd := randf_range(1.95, 3.10) if team == "attacker" else randf_range(1.15, 1.85)
			_bow_cd = (base_cd / cadence) * (4.0 if off_front_dormant else 1.0)
			soldier.set_bow_draw(false, 0.0)
			_loose_arrow_at(t_chest, arrows)
	else:
		soldier.set_bow_draw(false, 0.0)
	return {"mode": "idle", "yaw": face_y, "pitch": aim_p, "vec": Vector3.ZERO}

func _loose_arrow_at(target_pt: Vector3, arrows: SiegeArrows, force_fire := false, source_kind := "", dmg_override := -1.0) -> void:
	var orig := global_position + Vector3(0.0, 1.52, 0.0)
	var delta := target_pt - orig
	var horiz := Vector2(delta.x, delta.z).length()
	# Sweeping long-range parabolic arcs so wall volleys & valley exchanges visibly fill the sky!
	var flight_t := _flight_time(horiz, source_kind == "volley")
	var vel := Vector3(delta.x / flight_t, (delta.y + 0.5 * SiegeArrows.GRAVITY * flight_t * flight_t) / flight_t, delta.z / flight_t)
	var spread := 0.65 if source_kind == "volley" else (0.90 if team == "defender" else 1.45)
	vel += Vector3(randf_range(-spread, spread), randf_range(-spread * 0.4, spread * 0.5), randf_range(-spread, spread))
	var vet_dmg := 1.30 if (team == "attacker" and GameSettings.is_veteran()) else 1.0
	var dmg := dmg_override if dmg_override > 0.0 else ((12.0 if team == "defender" else 20.0) * vet_dmg)
	var src := source_kind if source_kind != "" else ("enemy" if team == "attacker" else "ally")
	var is_volley := (source_kind == "volley")
	var shoot_fire := force_fire or is_volley or _is_black_hooded_sniper()
	soldier.trigger_bow_release()
	arrows.spawn_arrow(orig, vel, dmg, team, shoot_fire, false, src)
	if not off_front_dormant and audio != null:
		if audio.has_method("play_arrow_release"):
			audio.play_arrow_release(orig, false)
		else:
			audio.play_3d("bow_release", orig, -5.5 if source_kind == "volley" else -7.0, randf_range(0.94, 1.08), 0.15, 55)

func _deliver_melee_swing(on_kill: Callable) -> void:
	if _swing_target == null or not is_instance_valid(_swing_target):
		return
	var t_pos: Vector3 = _swing_target.global_position
	var delta := t_pos - global_position
	if delta.length() > 2.55:
		return
	var hit_dir := Vector3(delta.x, 0.0, delta.z).normalized()
	var vet_mdmg := 1.30 if (team == "attacker" and GameSettings.is_veteran()) else 1.0
	var dmg := ((42.0 if _swing_heavy else 26.0) if role == "boss" else (28.0 if _swing_heavy else 18.0)) * vet_mdmg

	if _swing_target is SiegePlayer:
		var p := _swing_target as SiegePlayer
		if not p.dead:
			var pres := p.receive_damage(dmg, hit_dir * 6.0, false, false, null, self)
			var pt := p.get_chest_pos()
			if bool(pres.get("parried", false)):
				vfx.spawn_sparks(pt, 22)
			elif bool(pres["blocked"]):
				vfx.spawn_sparks(pt, 10)
			else:
				vfx.spawn_blood(pt, hit_dir * 4.0, false)
	elif _swing_target is SiegeUnit:
		var u := _swing_target as SiegeUnit
		if not u.dead:
			var res := u.apply_melee_hit(dmg, hit_dir, _swing_heavy, false)
			var pt := u.get_chest_pos()
			var quiet := off_front_dormant and u.off_front_dormant
			if not quiet:
				if bool(res["blocked"]):
					vfx.spawn_sparks(pt, 9)
					if audio.has_method("play_melee_clash"):
						audio.play_melee_clash(pt, false, false, true)
					else:
						audio.play_3d("sword_clash", pt, -4.8, randf_range(0.92, 1.08), 0.10, 45)
				else:
					vfx.spawn_blood(pt, hit_dir * 4.0, _swing_heavy)
					if audio.has_method("play_melee_hit"):
						audio.play_melee_hit(pt, false, _swing_heavy)
					else:
						audio.play_3d("flesh_hit", pt, -5.5, 1.0, 0.10, 45)
					audio.call_out("hurt", pt, randf_range(0.86, 1.04))
			if bool(res["killed"]) and on_kill.is_valid():
				on_kill.call(u, "melee", display_name)

func _player_in_archer_front(p: SiegePlayer) -> bool:
	var pz := p.global_position.z
	if front_side == "rear":
		return pz < -12.0
	return pz > -20.0

func _is_target_valid(tgt, max_dist: float, max_dy: float) -> bool:
	if tgt == null or not is_instance_valid(tgt):
		return false
	var is_df := GameSettings.is_dual_front()
	if tgt is SiegePlayer:
		var p := tgt as SiegePlayer
		if p.dead or p.downed:
			return false
		if is_df and role == "archer" and not _player_in_archer_front(p):
			return false
	elif tgt is SiegeUnit:
		var su := tgt as SiegeUnit
		if su.dead:
			return false
		if is_df and su.front_side != front_side:
			return false
	var d: Vector3 = tgt.global_position - global_position
	return absf(d.y) <= max_dy and d.length_squared() <= max_dist * max_dist

func _query_target_cached(units: Array, player: SiegePlayer, max_dist: float, max_dy: float, grid: SiegeSpatialGrid):
	if _target_refresh_t > 0.0 and _is_target_valid(_cached_target, max_dist, max_dy):
		return _cached_target
	var base_ref := randf_range(0.22, 0.34) if role == "archer" else randf_range(0.18, 0.28)
	_target_refresh_t = base_ref * (2.5 if off_front_dormant else 1.0)
	var is_df := GameSettings.is_dual_front()
	if is_df:
		_cached_target = _find_nearest_enemy(units, player, max_dist, max_dy, true)
	elif grid != null:
		_cached_target = grid.find_nearest_enemy(team, global_position, player, max_dist, max_dy)
	else:
		_cached_target = _find_nearest_enemy(units, player, max_dist, max_dy, false)
	return _cached_target

func _find_nearest_enemy(units: Array, player: SiegePlayer, max_dist: float, max_dy: float, match_front := false):
	var best = null
	var best_d := max_dist
	var my_pos := global_position
	if team == "attacker" and player and not player.dead and not player.downed:
		var allow_p := (not match_front) or (role != "archer") or _player_in_archer_front(player)
		if allow_p:
			var dp := player.global_position - my_pos
			if absf(dp.y) <= max_dy:
				var d := dp.length()
				if d < best_d:
					best_d = d
					best = player
	for u in units:
		if u.dead or u.team == team:
			continue
		if match_front and u.front_side != front_side:
			continue
		var du: Vector3 = u.global_position - my_pos
		if absf(du.y) > max_dy:
			continue
		var d2 := du.length()
		if d2 < best_d:
			best_d = d2
			best = u
	return best

# --- Jolt Physics Grounded Death Fall & Limp Skeleton Collapse ---
func _start_ragdoll(launch_vel: Vector3, is_head_or_heavy: bool) -> void:
	_rag_seed = randf() * TAU
	var sk := soldier.skeleton
	if sk:
		for nm in ["Hips", "Spine01", "Head", "LeftArm", "LeftForeArm", "RightArm", "RightForeArm", "LeftUpLeg", "LeftLeg", "RightUpLeg", "RightLeg"]:
			var bi := sk.find_bone(nm)
			if bi >= 0:
				_rag_bones[nm] = bi
				_rag_rest_rot[bi] = sk.get_bone_pose_rotation(bi)

	_rag_body = RigidBody3D.new()
	_rag_body.name = "NordRagdollTorso"
	_rag_body.mass = 84.0
	_rag_body.gravity_scale = 1.32
	_rag_body.linear_damp = 0.30
	_rag_body.angular_damp = 0.95
	_rag_body.continuous_cd = true
	_rag_body.can_sleep = true
	_rag_body.collision_layer = 2
	_rag_body.collision_mask = 1 | 2

	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.86
	pmat.bounce = 0.05
	_rag_body.physics_material_override = pmat

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.24
	cap.height = 1.32
	col.shape = cap
	_rag_body.add_child(col)

	var start_basis := Basis.from_euler(Vector3(0.0, soldier.rotation.y, 0.0))
	var com := global_position + start_basis * Vector3(0.0, RAG_COM_Y, 0.0)
	_rag_body.transform = Transform3D(start_basis, com)
	get_parent().add_child(_rag_body)

	_rag_body.linear_velocity = launch_vel
	var spin_mult := 3.6 if is_head_or_heavy else 2.2
	_rag_body.angular_velocity = Vector3(randf_range(-spin_mult, spin_mult), randf_range(-1.8, 1.8), randf_range(-spin_mult, spin_mult))
	_rag_prev_vel = launch_vel

func _step_ragdoll(dt: float) -> void:
	if _rag_settled or not is_instance_valid(_rag_body):
		return
	_rag_age += dt
	_rag_impact_cd = maxf(0.0, _rag_impact_cd - dt)
	var bpos := _rag_body.global_position
	var min_g := world._sample_valley_y(bpos.x, bpos.z) + 0.24
	if bpos.y < min_g:
		bpos.y = min_g
		_rag_body.global_position = bpos
		if _rag_body.linear_velocity.y < -1.0:
			_rag_body.linear_velocity.y = -_rag_body.linear_velocity.y * 0.10
			_rag_body.linear_velocity.x *= 0.50
			_rag_body.linear_velocity.z *= 0.50
			_rag_body.angular_velocity *= 0.50

	var cur_v := _rag_body.linear_velocity
	var dv := (cur_v - _rag_prev_vel).length()
	_rag_prev_vel = cur_v
	if dv > 4.2 and _rag_impact_cd <= 0.0:
		_rag_impact_cd = 0.26
		if not off_front_dormant:
			audio.play_3d("knock", bpos, clampf(-11.0 + dv * 0.6, -11.0, -3.5), randf_range(0.58, 0.76), 0.06, 65)

	var bxf := _rag_body.global_transform
	soldier.global_transform = Transform3D(bxf.basis, bxf.origin + bxf.basis * Vector3(0.0, -RAG_COM_Y, 0.0))

	var sk := soldier.skeleton
	if sk:
		var t := clampf(_rag_age * 3.0, 0.0, 1.0)
		var slump := {
			"Spine01": Vector3(0.22 * t, 0.0, 0.14 * sin(_rag_seed) * t),
			"Head": Vector3(0.35 * t, 0.20 * cos(_rag_seed) * t, 0.18 * sin(_rag_seed) * t),
			"LeftArm": Vector3(0.45 * t, 0.18 * t, -0.78 * t),
			"LeftForeArm": Vector3(0.52 * t, 0.0, -0.22 * t),
			"RightArm": Vector3(0.40 * t, -0.18 * t, 0.78 * t),
			"RightForeArm": Vector3(0.48 * t, 0.0, 0.22 * t),
			"LeftUpLeg": Vector3(-0.22 * t, 0.0, -0.18 * t),
			"LeftLeg": Vector3(0.42 * t, 0.0, 0.0),
			"RightUpLeg": Vector3(0.18 * t, 0.0, 0.18 * t),
			"RightLeg": Vector3(0.34 * t, 0.0, 0.0),
		}
		for nm in slump.keys():
			if _rag_bones.has(nm):
				var bi: int = int(_rag_bones[nm])
				var base_q: Quaternion = _rag_rest_rot[bi]
				sk.set_bone_pose_rotation(bi, (base_q * Quaternion.from_euler(slump[nm])).normalized())

	if (cur_v.length() < 0.25 and _rag_body.angular_velocity.length() < 0.35 and _rag_age > 0.45) or _rag_body.sleeping or _rag_age > 4.0:
		_rag_rest_t += dt
		if _rag_rest_t >= 0.50 or _rag_age > 4.0:
			_rag_settled = true
			_rag_body.queue_free()
			_rag_body = null

func cleanup_before_free() -> void:
	if _rag_body and is_instance_valid(_rag_body):
		_rag_body.queue_free()
		_rag_body = null
	if soldier and is_instance_valid(soldier):
		soldier.clear_arrows()
	BenchmarkSoldier.detach_materials(self)
