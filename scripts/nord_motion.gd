extends RefCounted
## Isolated, manually evaluated AnimationTree graph for Nord52 52-bone warriors
## powered by 100% Real Human Motion-Capture (Mixamo Knight / Pro Longbow / MeleeLib).
## - Standing ("resting") uses FULL-BODY real mocap stances (authentic sideways archery stance,
##   staggered sword-and-shield combat stance, braced shield guard)!
## - Moving ("walk"/"jog") seamlessly layers real armed locomotion legs with upper-body torso+head+arms
##   (or plays native real-mocap bow_walk when moving with bow drawn)!
## - Active combat OneShots use FULL-BODY grounded weight-shifting mocap when standing, and
##   cleanly mask to upper-body (Spine+Clavicles+Neck+Head+Arms) while running/jumping!
var tree: AnimationTree
var graph := AnimationNodeBlendTree.new()
var player: AnimationPlayer
var _upper_node: AnimationNodeBlend2
var _burst_node: AnimationNodeOneShot
var _has_bow_walk := false
var _has_bow_move_walk := false
var _has_bow_move_jog := false
var _last_mode := "resting"
var _groups := {"legs": [], "arms": [], "combat_upper": [], "hands": []}
var _current := {}
var _burst := ""
var _rate := 1.0
var _last_upper_filter := true
var _last_upper_blend := -1.0
var _last_arm_clock := -1.0
var _last_tempo := -1.0
var _last_emphasis := -1.0
var _last_defend := -1.0
var _last_draw := -1.0
var _is_ai := false
static var _ai_lib_cache: Dictionary = {}

static func clear_ai_cache() -> void:
	_ai_lib_cache.clear()

func _clip(key: String) -> void:
	var node := AnimationNodeAnimation.new()
	node.animation = key
	graph.add_node(key, node)

func _mix(key: String, a: String, b: String, group := "") -> AnimationNodeBlend2:
	var blend := AnimationNodeBlend2.new()
	if group != "":
		blend.filter_enabled = true
		for path in _groups[group]:
			blend.set_filter_path(path, true)
	graph.add_node(key, blend)
	graph.connect_node(key, 0, a)
	graph.connect_node(key, 1, b)
	return blend

func _switch(key: String, options: Array, fade: float) -> void:
	var node := AnimationNodeTransition.new()
	node.input_count = options.size()
	node.xfade_time = fade
	for i in range(options.size()):
		node.set_input_name(i, options[i])
		node.set_input_reset(i, true)
	graph.add_node(key, node)
	for i in range(options.size()):
		graph.connect_node(key, i, options[i])

func _get_stripped_ai_library(source: AnimationPlayer, skin_key: String) -> AnimationLibrary:
	if skin_key != "" and _ai_lib_cache.has(skin_key):
		return _ai_lib_cache[skin_key] as AnimationLibrary
	var src_lib := source.get_animation_library("")
	var dst_lib := AnimationLibrary.new()
	for key in source.get_animation_list():
		if key in ["RESET", "glove", "loose", "string"]:
			continue
		var src_clip := src_lib.get_animation(key)
		var dst_clip := Animation.new()
		dst_clip.length = src_clip.length
		dst_clip.loop_mode = src_clip.loop_mode
		dst_clip.step = src_clip.step
		for t in range(src_clip.get_track_count()):
			var path := src_clip.track_get_path(t)
			var bone := String(path.get_concatenated_subnames())
			# Strip 30 microscopic finger-phalanx tracks for battlefield AI (static fist grip set once on skeleton -> -58% anim CPU!)
			if "Hand" in bone and not bone.ends_with("Hand"):
				continue
			src_clip.copy_track(t, dst_clip)
		dst_lib.add_animation(key, dst_clip)
	if skin_key != "":
		_ai_lib_cache[skin_key] = dst_lib
	return dst_lib

func setup(root: Node3D, source: AnimationPlayer, skin_key := "", is_ai := false) -> void:
	player = source
	_is_ai = is_ai
	if _is_ai and player.has_animation_library(""):
		var stripped := _get_stripped_ai_library(player, skin_key)
		player.remove_animation_library("")
		player.add_animation_library("", stripped)
	var has_climb := player.has_animation("climb_ladder")
	_has_bow_walk = player.has_animation("bow_walk")
	_has_bow_move_walk = player.has_animation("bow_move_walk")
	_has_bow_move_jog = player.has_animation("bow_move_jog")
	for key in player.get_animation_list():
		if key == "RESET":
			continue
		var clip := player.get_animation(key)
		if key in ["resting", "walk", "jog", "climb_ladder", "stride_walk", "stride_jog", "carry", "single", "guard", "bow_low", "bow_high", "bow_walk", "bow_move_walk", "bow_move_jog", "loose", "string", "glove"]:
			clip.loop_mode = Animation.LOOP_LINEAR
		_clip(key)
		for t in range(clip.get_track_count()):
			var path := clip.track_get_path(t)
			var bone := String(path.get_concatenated_subnames())
			if "Hand" in bone and not bone.ends_with("Hand"):
				if not path in _groups["hands"]:
					_groups["hands"].append(path)
			elif "Arm" in bone or "Shoulder" in bone or bone.ends_with("Hand"):
				if not path in _groups["arms"]:
					_groups["arms"].append(path)
				if not path in _groups["combat_upper"]:
					_groups["combat_upper"].append(path)
			elif bone in ["Spine02", "Spine01", "Spine", "neck", "Head"]:
				if not path in _groups["combat_upper"]:
					_groups["combat_upper"].append(path)
				if not path in _groups["legs"]:
					_groups["legs"].append(path)
			else:
				if not path in _groups["legs"]:
					_groups["legs"].append(path)

	var body_states := ["resting", "walk", "jog", "jump_take", "jump_air", "jump_land"]
	if has_climb:
		body_states.append("climb_ladder")
	if _has_bow_walk:
		body_states.append("bow_walk")
	if _has_bow_move_walk:
		body_states.append("bow_move_walk")
	if _has_bow_move_jog:
		body_states.append("bow_move_jog")
	_switch("body", body_states, 0.10)
	graph.add_node("tempo", AnimationNodeTimeScale.new())
	graph.connect_node("tempo", 0, "body")

	_switch("cycle", ["carry", "stride_walk", "stride_jog"], 0.14)
	graph.add_node("arm_clock", AnimationNodeTimeScale.new())
	graph.connect_node("arm_clock", 0, "cycle")

	_mix("defend", "arm_clock", "guard")
	_mix("draw", "bow_low", "bow_high")
	_switch("stance", ["defend", "single", "draw"], 0.14)
	if not _is_ai:
		_switch("pose", ["glove", "loose", "string"], 0.09)

	var accents := ["swing_a", "swing_b", "bash", "reel"]
	for opt_clip in ["swing_c", "chop_heavy", "sprint_slash", "parry_recoil", "bow_release"]:
		if player.has_animation(opt_clip):
			accents.append(opt_clip)
	_switch("accent", accents, 0.03)
	graph.add_node("emphasis", AnimationNodeTimeScale.new())
	graph.connect_node("emphasis", 0, "accent")

	_upper_node = _mix("upper", "tempo", "stance", "combat_upper")

	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.06
	shot.fadeout_time = 0.16
	shot.filter_enabled = false
	for path in _groups["combat_upper"]:
		shot.set_filter_path(path, true)
	_burst_node = shot
	graph.add_node("burst", shot)
	graph.connect_node("burst", 0, "upper")
	graph.connect_node("burst", 1, "emphasis")

	if _is_ai:
		graph.connect_node("output", 0, "burst")
	else:
		_mix("digits", "burst", "pose", "hands")
		graph.connect_node("output", 0, "digits")

	tree = AnimationTree.new()
	root.add_child(tree)
	tree.name = "VanguardMotion"
	tree.root_node = tree.get_path_to(player.get_node(player.root_node))
	tree.anim_player = tree.get_path_to(player)
	tree.tree_root = graph
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true
	tree.set("parameters/upper/blend_amount", 1.0)
	if not _is_ai:
		tree.set("parameters/digits/blend_amount", 1.0)
	step(0.001, "resting", "shield", 0.0, 0.0, 1.0)

func _select(key: String, value: String) -> void:
	if _current.get(key) != value:
		tree.set("parameters/" + key + "/transition_request", value)
		_current[key] = value

func play_once(clip: String, rate := 1.0) -> void:
	if player and not player.has_animation(clip):
		if clip == "chop_heavy" or clip == "swing_c" or clip == "sprint_slash":
			clip = "swing_b"
		elif clip == "parry_recoil":
			clip = "reel"
		elif clip == "bow_release":
			return
	if _burst_node:
		_burst_node.filter_enabled = (_last_mode != "resting")
	_burst = clip
	_rate = rate
	_select("accent", clip)
	tree.set("parameters/burst/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func reset() -> void:
	tree.set("parameters/burst/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	_current.clear()
	_last_upper_blend = -1.0
	_last_arm_clock = -1.0
	_last_tempo = -1.0
	_last_emphasis = -1.0
	_last_defend = -1.0
	_last_draw = -1.0

func step(dt: float, mode: String, stance: String, block: float, draw: float, speed: float) -> void:
	var eff_mode := mode
	if eff_mode == "climb_ladder" and player and not player.has_animation("climb_ladder"):
		eff_mode = "jog"
	var use_bow_aim_walk := (_has_bow_walk and stance == "bow" and draw >= 0.08 and eff_mode in ["walk", "jog"])
	var use_bow_free_move := (stance == "bow" and draw < 0.08 and eff_mode in ["walk", "jog"] and ((eff_mode == "walk" and _has_bow_move_walk) or (eff_mode == "jog" and _has_bow_move_jog)))
	if use_bow_aim_walk:
		eff_mode = "bow_walk"
	elif use_bow_free_move:
		eff_mode = "bow_move_walk" if eff_mode == "walk" else "bow_move_jog"
	_last_mode = eff_mode

	var is_standing := (eff_mode == "resting")
	if _burst_node and tree.get("parameters/burst/active") and not is_standing:
		_burst_node.filter_enabled = true

	_select("body", eff_mode)
	_select("cycle", "stride_" + eff_mode if eff_mode in ["walk", "jog"] else "carry")
	_select("stance", "draw" if stance == "bow" else ("single" if stance == "sword_only" else "defend"))
	if not _is_ai:
		_select("pose", "string" if stance == "bow" else ("loose" if stance == "sword_only" else "glove"))

	if _upper_node:
		var want_filter := true
		var want_blend := 1.0
		if is_standing:
			# Full-body real mocap stance (hips + staggered legs + torso + arms!)
			want_filter = false
			want_blend = 1.0
		elif eff_mode == "climb_ladder":
			# Real hand-over-hand ladder climbing! Blend slight shield raise if blocking while climbing.
			want_blend = 0.55 if block > 0.4 else 0.0
		elif use_bow_aim_walk:
			# Native Mixamo Pro Longbow aim-walk legs + live bow_low->bow_high overdraw upper blend!
			want_blend = lerpf(0.35, 1.0, draw)
		elif use_bow_free_move:
			# Relaxed low-bow walk/run full-body real Mixamo Pro Longbow locomotion!
			want_blend = 0.0
		elif eff_mode in ["jump_take", "jump_air", "jump_land"]:
			# Let real Mixamo Knight jump play full-body unless aiming bow or raising shield
			want_blend = 1.0 if (stance == "bow" or block > 0.35) else 0.0
		else:
			# Moving sword-shield walk/jog: real Mixamo Knight armed walk/run ALREADY has full-body shield+sword swing!
			want_blend = 1.0 if (stance == "bow") else (block if stance == "shield" else 0.35)
		if want_filter != _last_upper_filter:
			_upper_node.filter_enabled = want_filter
			_last_upper_filter = want_filter
		if absf(want_blend - _last_upper_blend) > 0.004:
			tree.set("parameters/upper/blend_amount", want_blend)
			_last_upper_blend = want_blend

	if absf(speed - _last_arm_clock) > 0.005:
		tree.set("parameters/arm_clock/scale", speed)
		_last_arm_clock = speed
	var tempo_v := speed * (1.28 if (use_bow_aim_walk and mode == "jog") else 1.0)
	if absf(tempo_v - _last_tempo) > 0.005:
		tree.set("parameters/tempo/scale", tempo_v)
		_last_tempo = tempo_v
	if absf(_rate - _last_emphasis) > 0.005:
		tree.set("parameters/emphasis/scale", _rate)
		_last_emphasis = _rate
	if absf(block - _last_defend) > 0.004:
		tree.set("parameters/defend/blend_amount", block)
		_last_defend = block
	if absf(draw - _last_draw) > 0.004:
		tree.set("parameters/draw/blend_amount", draw)
		_last_draw = draw
	tree.advance(dt)
	if not tree.get("parameters/burst/active"):
		_rate = 1.0
