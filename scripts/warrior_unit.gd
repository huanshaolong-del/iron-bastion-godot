extends Node3D
class_name WarriorUnit

const MODEL_PATHS := {
	"viking":        "res://assets/models/characters/viking.glb",
	"knight":        "res://assets/models/characters/armored-knight.glb",
	"knight_red":    "res://assets/models/characters/armored-knight-red.glb",
	"female_knight": "res://assets/models/characters/female-knight.glb",
	"king":          "res://assets/models/characters/king.glb",
	"barbarian":     "res://assets/models/characters/barbarian.glb",
	"villager":      "res://assets/models/characters/medieval-villager.glb",
	"archer":        "res://assets/models/characters/hooded-rogue.glb",
	"warrior":       "res://assets/models/characters/leather-armor-warrior.glb",
}

const WEAPON_PATHS := {
	"sword":    "res://assets/models/weapons/arming_sword.glb",
	"axe":      "res://assets/models/weapons/dane_axe.glb",
	"halberd":  "res://assets/models/weapons/halberd.glb",
	"bow":      "res://assets/models/weapons/warbow.glb",
	"crossbow": "res://assets/models/weapons/siege_crossbow.glb",
	"shield":   "res://assets/models/weapons/war_shield.glb",
}

const LOOP_CLIPS := ["idle_shield", "idle_combat", "sprint", "jog", "climb_loop", "bow_draw", "crossbow_aim"]

static var _scene_cache: Dictionary = {}
static var _wep_cache: Dictionary = {}
static var _metrics_cache: Dictionary = {}

var side: String = "atk"
var role: String = "melee"
var kind: String = ""
var unit_type: String = ""
var unit_name: String = ""
var is_hero: bool = false
var is_boss: bool = false
var has_shield: bool = false
var shield_hp: float = 0.0
var hp: float = 100.0
var max_hp: float = 100.0
var armor: float = 10.0
var dmg: float = 16.0
var move_speed: float = 3.5
var climb_speed: float = 1.6
var bounty: int = 10
var scale_mult: float = 1.0

var anim_player: AnimationPlayer
var skeleton: Skeleton3D
var head_attach: BoneAttachment3D
var torso_attach: BoneAttachment3D
var shield_node: Node3D
var model_root: Node3D

var current_base: String = ""
var one_shot_rem: float = 0.0
var swing_serial: int = 0
var dead: bool = false
var studio_death_active: bool = false
var studio_death_rem: float = 0.0

static func preload_model_key(k: String) -> void:
	if not _scene_cache.has(k) and MODEL_PATHS.has(k):
		_scene_cache[k] = load(MODEL_PATHS[k]) as PackedScene

static func preload_weapons() -> void:
	for k in WEAPON_PATHS.keys():
		if not _wep_cache.has(k):
			_wep_cache[k] = load(WEAPON_PATHS[k]) as PackedScene

static func preload_all() -> void:
	for k in MODEL_PATHS.keys():
		preload_model_key(k)
	preload_weapons()

func setup(cfg: Dictionary, pbr: PBRMaterials, uid: int) -> void:
	side = cfg.get("side", "atk")
	role = cfg.get("role", "melee")
	kind = cfg.get("kind", "")
	unit_type = cfg.get("type", "")
	unit_name = cfg.get("name", "战士")
	is_hero = cfg.get("is_hero", false)
	is_boss = cfg.get("is_boss", false)
	has_shield = cfg.get("has_shield", false)
	shield_hp = cfg.get("shield_hp", 0.0)
	max_hp = cfg.get("hp", 100.0)
	hp = max_hp
	armor = cfg.get("armor", 10.0)
	dmg = cfg.get("dmg", 16.0)
	move_speed = cfg.get("speed", 3.5)
	climb_speed = cfg.get("climb_speed", 1.6)
	bounty = cfg.get("bounty", 10)
	swing_serial = uid

	# Select authentic high-poly Full-PBR character model (NO cartoon helmets pasted on top!)
	var mkey := "warrior"
	if side == "def":
		if is_hero and role != "ranged":
			mkey = "knight"
		elif is_hero and role == "ranged":
			mkey = "female_knight"
		elif role == "ranged":
			mkey = "archer"
		elif role == "halberd":
			var v := uid % 3
			mkey = "female_knight" if v == 0 else ("knight" if v == 1 else "viking")
		else:
			mkey = "viking" if uid % 3 != 2 else "knight"
	else:
		if is_boss:
			mkey = "king"
		elif unit_type == "knight":
			mkey = "knight_red"
		elif unit_type == "berserker":
			mkey = "barbarian"
		elif unit_type == "levy":
			mkey = "villager"
		else:
			mkey = "warrior"

	var ps: PackedScene = _scene_cache.get(mkey, load(MODEL_PATHS[mkey]))
	model_root = ps.instantiate() as Node3D
	add_child(model_root)

	# Normalize exact character height to 1.80m (+ stature variance, Boss 1.15x, Hero 1.07x)
	var metrics: Vector2 = _get_model_metrics(mkey, model_root)
	var stature := 1.0 if (is_boss or is_hero) else (0.95 + float((uid * 37) % 10) * 0.01)
	scale_mult = (1.15 if is_boss else (1.07 if is_hero else 1.0)) * stature
	model_root.scale = Vector3.ONE * (metrics.x * scale_mult)
	model_root.position.y = metrics.y * scale_mult

	# Enable full desktop shadows & crisp PBR material settings on character mesh
	_configure_character_meshes(model_root)

	# Locate Skeleton3D & native AnimationPlayer (16 retargeted studio animations!)
	skeleton = _find_node_of_type(model_root, Skeleton3D) as Skeleton3D
	anim_player = _find_node_of_type(model_root, AnimationPlayer) as AnimationPlayer
	if anim_player:
		_configure_animation_loops(anim_player)

	# Create Head & Torso BoneAttachment3D nodes for embedded arrows!
	if skeleton:
		if skeleton.find_bone("Head") != -1:
			head_attach = BoneAttachment3D.new()
			head_attach.bone_name = "Head"
			skeleton.add_child(head_attach)
		if skeleton.find_bone("Spine01") != -1:
			torso_attach = BoneAttachment3D.new()
			torso_attach.bone_name = "Spine01"
			skeleton.add_child(torso_attach)

	# Mount Sculpted Historical 3D Weapons & Heraldic Shields into baked anatomical GripSockets!
	var right_sock := model_root.find_child("RightGripSocket", true, false) as Node3D
	var left_sock := model_root.find_child("LeftGripSocket", true, false) as Node3D

	if has_shield and left_sock:
		shield_node = _spawn_weapon("shield", pbr)
		# Orient domed war-shield cleanly outward along left forearm during Idle_Shield_Loop!
		shield_node.position = Vector3(0.0, 0.02, 0.08)
		shield_node.rotation = Vector3(0.0, PI * 0.45, 0.0)
		_apply_shield_heraldry(shield_node, pbr, side == "def")
		left_sock.add_child(shield_node)

	if role == "ranged":
		if kind == "crossbow" and right_sock:
			var xb := _spawn_weapon("crossbow", pbr)
			xb.position = Vector3(-0.02, 0.0, -0.04)
			xb.rotation = Vector3(0.0, 0.0, PI * 0.5)
			right_sock.add_child(xb)
		elif left_sock:
			var bw := _spawn_weapon("bow", pbr)
			bw.rotation = Vector3(0.0, 0.0, -PI * 0.5 + 0.14)
			left_sock.add_child(bw)
	elif right_sock:
		var wep_key := "sword"
		if role == "halberd" or (is_hero and side == "def"):
			wep_key = "halberd"
		elif unit_type == "berserker" or (unit_type == "levy" and uid % 2 == 1):
			wep_key = "axe"
		var wep := _spawn_weapon(wep_key, pbr)
		right_sock.add_child(wep)

	# Start in staggered animation phase so troops look organically alive!
	var init_anim := "idle_shield" if has_shield else "idle_combat"
	if role == "ranged":
		init_anim = "crossbow_aim" if kind == "crossbow" else "bow_draw"
	elif side == "atk":
		init_anim = "sprint"
	play_base(init_anim, 0.94 + float(uid % 5) * 0.03, 0.0)
	if anim_player and anim_player.is_playing():
		anim_player.advance(randf() * 1.4)

func _get_model_metrics(mkey: String, root: Node3D) -> Vector2:
	if _metrics_cache.has(mkey):
		return _metrics_cache[mkey]
	var min_y := 1e6
	var max_y := -1e6
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var aabb: AABB = (n as MeshInstance3D).get_aabb()
			min_y = minf(min_y, aabb.position.y)
			max_y = maxf(max_y, aabb.position.y + aabb.size.y)
		for c in n.get_children():
			stack.append(c)
	var h := maxf(0.5, max_y - min_y)
	# Account for Grab3D Armature 0.01 cm->m scale if mesh AABB is in cm (> 20)
	if h > 20.0:
		h *= 0.01
		min_y *= 0.01
	var norm_scale := 1.80 / h
	var y_off := -min_y * norm_scale
	var res := Vector2(norm_scale, y_off)
	_metrics_cache[mkey] = res
	return res

func _configure_character_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.extra_cull_margin = 1.8
	for c in node.get_children():
		_configure_character_meshes(c)

func _find_node_of_type(node: Node, t) -> Node:
	if is_instance_of(node, t):
		return node
	for c in node.get_children():
		var r := _find_node_of_type(c, t)
		if r:
			return r
	return null

func _configure_animation_loops(ap: AnimationPlayer) -> void:
	for anim_name in LOOP_CLIPS:
		if ap.has_animation(anim_name):
			ap.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR

func _spawn_weapon(key: String, pbr: PBRMaterials) -> Node3D:
	var ps: PackedScene = _wep_cache.get(key, load(WEAPON_PATHS[key]))
	var inst := ps.instantiate() as Node3D
	pbr.apply_to_tree(inst, false)
	return inst

func _apply_shield_heraldry(sh: Node3D, pbr: PBRMaterials, is_def: bool) -> void:
	var face := sh.find_child("Shield_Face", true, false) as MeshInstance3D
	if face:
		face.set_surface_override_material(0, pbr.shield_blue_mat if is_def else pbr.shield_enemy_mat)

func play_base(anim_name: String, speed := 1.0, blend := 0.16) -> void:
	if dead or not anim_player:
		return
	if one_shot_rem > 0.0:
		current_base = anim_name
		return
	if current_base == anim_name and anim_player.is_playing():
		anim_player.speed_scale = speed
		return
	if anim_player.has_animation(anim_name):
		current_base = anim_name
		anim_player.speed_scale = speed
		anim_player.play(anim_name, blend)

func play_one_shot(anim_name: String, speed := 1.2, blend := 0.08) -> void:
	if dead or not anim_player or not anim_player.has_animation(anim_name):
		return
	var clip := anim_player.get_animation(anim_name)
	clip.loop_mode = Animation.LOOP_NONE
	anim_player.speed_scale = speed
	anim_player.play(anim_name, blend)
	one_shot_rem = maxf(0.18, clip.length / maxf(0.2, speed))

func trigger_melee_attack() -> void:
	swing_serial += 1
	if role == "halberd" or (is_hero and side == "def"):
		var k := "slash_heavy" if swing_serial % 3 == 0 else "chop_heavy"
		play_one_shot(k, 1.38 if k == "chop_heavy" else 1.50, 0.08)
	elif unit_type == "berserker":
		play_one_shot("chop_heavy" if swing_serial % 2 == 0 else "slash_heavy", 1.42, 0.08)
	else:
		var pool := ["slash_a", "slash_b", "slash_heavy"]
		var k: String = pool[swing_serial % pool.size()]
		play_one_shot(k, 1.55 if k == "slash_heavy" else 1.15, 0.08)

func trigger_stagger(is_head := false) -> void:
	if one_shot_rem <= 0.05:
		play_one_shot("hit_head" if is_head else "hit_chest", 1.25, 0.06)

func trigger_shield_block() -> void:
	play_one_shot("shield_block", 1.55, 0.06)

func start_studio_death() -> void:
	dead = true
	studio_death_active = true
	if anim_player and anim_player.has_animation("death_fall"):
		var clip := anim_player.get_animation("death_fall")
		clip.loop_mode = Animation.LOOP_NONE
		anim_player.speed_scale = 1.18
		anim_player.play("death_fall", 0.08)
		studio_death_rem = clip.length / 1.18 + 0.05
	else:
		studio_death_rem = 0.0

func tick_anim(dt: float) -> void:
	if dead:
		if studio_death_active:
			studio_death_rem -= dt
			if studio_death_rem <= 0.0:
				studio_death_active = false
				if anim_player:
					anim_player.pause()
		return
	if one_shot_rem > 0.0:
		one_shot_rem -= dt
		if one_shot_rem <= 0.0 and current_base != "" and anim_player and anim_player.has_animation(current_base):
			anim_player.speed_scale = 1.0
			anim_player.play(current_base, 0.16)

func stick_arrow(arrow_node: Node3D, world_pos: Vector3, dir: Vector3, zone: String) -> void:
	var target_parent: Node3D = self
	if zone == "head" and head_attach:
		target_parent = head_attach
	elif zone == "shield" and shield_node and shield_node.visible:
		target_parent = shield_node
	elif torso_attach:
		target_parent = torso_attach
	target_parent.add_child(arrow_node)
	var d := dir.normalized()
	arrow_node.global_position = world_pos - d * 0.22
	var up := Vector3.UP if absf(d.y) < 0.96 else Vector3.RIGHT
	arrow_node.look_at(arrow_node.global_position + d, up)
	# Godot look_at points -Z forward; our war_arrow.glb points +Z forward -> rotate 180 around local Y!
	arrow_node.rotate_object_local(Vector3.UP, PI)
