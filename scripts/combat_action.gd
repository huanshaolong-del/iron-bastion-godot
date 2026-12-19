extends RefCounted
class_name CombatAction

## Single Source of Truth for Melee Combat Action State, Timing, Contact Sync & Cancellation.
## Shared by SiegePlayer and CharacterGym so 1P (NordFPRig) and 3P (NordMotion) read the SAME
## action ID, normalized progress u in [0, 1], contact window, and cancellation rules!
## Guarantees:
##   - Visible blade/shield contact == damage resolution within <= 1 tick at 60Hz
##   - Strictly 1 hit resolution per action_id (zero duplicate hits)
##   - Zero stale 1P replay after 3P->1P view switch (clock always lives in gameplay layer!)
##   - Instant clean cancellation on weapon swap, death, parry-stagger, or shield break (zero ghost hits!)
##   - Automatic combo reset to slash_1 after brief idle pause

const COMBO_RESET_TIME := 0.95

const SPECS := {
	"slash_1": {
		"dur": 0.45, "hit_u": 0.42, "swoosh_u": 0.24, "cancel_u": 0.72, "combo_u": 0.66,
		"has_hit": true, "heavy": false, "bash": false, "fp_kind": 0,
		"fp_clip": "fp_sh_slash_r2l", "tp_clip": "swing_a", "tp_rate": 1.32,
	},
	"slash_2": {
		"dur": 0.46, "hit_u": 0.42, "swoosh_u": 0.24, "cancel_u": 0.72, "combo_u": 0.66,
		"has_hit": true, "heavy": false, "bash": false, "fp_kind": 1,
		"fp_clip": "fp_sh_slash_l2r", "tp_clip": "swing_b", "tp_rate": 1.32,
	},
	"slash_3": {
		"dur": 0.48, "hit_u": 0.43, "swoosh_u": 0.25, "cancel_u": 0.74, "combo_u": 0.70,
		"has_hit": true, "heavy": false, "bash": false, "fp_kind": 3,
		"fp_clip": "fp_sh_slash_up", "tp_clip": "swing_c", "tp_rate": 1.28,
	},
	"sprint_slash": {
		"dur": 0.44, "hit_u": 0.38, "swoosh_u": 0.20, "cancel_u": 0.72, "combo_u": 0.70,
		"has_hit": true, "heavy": false, "bash": false, "fp_kind": 0,
		"fp_clip": "fp_sh_slash_r2l", "tp_clip": "sprint_slash", "tp_rate": 1.28,
	},
	"heavy": {
		"dur": 0.64, "hit_u": 0.50, "swoosh_u": 0.38, "cancel_u": 0.78, "combo_u": 0.78,
		"has_hit": true, "heavy": true, "bash": false, "fp_kind": 2,
		"fp_clip": "fp_sh_heavy", "tp_clip": "chop_heavy", "tp_rate": 1.22,
	},
	"bash": {
		"dur": 0.36, "hit_u": 0.36, "swoosh_u": 0.16, "cancel_u": 0.72, "combo_u": 0.72,
		"has_hit": true, "heavy": false, "bash": true, "fp_kind": -1,
		"fp_clip": "fp_sh_bash", "tp_clip": "bash", "tp_rate": 1.18,
	},
	"parry": {
		"dur": 0.42, "hit_u": 1.1, "swoosh_u": 1.1, "cancel_u": 0.45, "combo_u": 0.35,
		"has_hit": false, "heavy": false, "bash": false, "fp_kind": -1,
		"fp_clip": "fp_sh_parry", "tp_clip": "", "tp_rate": 1.0,
	},
	"block_hit": {
		"dur": 0.30, "hit_u": 1.1, "swoosh_u": 1.1, "cancel_u": 0.30, "combo_u": 0.25,
		"has_hit": false, "heavy": false, "bash": false, "fp_kind": -1,
		"fp_clip": "fp_sh_block_hit", "tp_clip": "", "tp_rate": 1.0,
	},
	"equip_shield": {
		"dur": 0.36, "hit_u": 1.1, "swoosh_u": 1.1, "cancel_u": 0.35, "combo_u": 0.35,
		"has_hit": false, "heavy": false, "bash": false, "fp_kind": -1,
		"fp_clip": "fp_sh_equip", "tp_clip": "", "tp_rate": 1.0,
	},
	"equip_bow": {
		"dur": 0.38, "hit_u": 1.1, "swoosh_u": 1.1, "cancel_u": 0.35, "combo_u": 0.35,
		"has_hit": false, "heavy": false, "bash": false, "fp_kind": -1,
		"fp_clip": "fp_bow_equip", "tp_clip": "", "tp_rate": 1.0,
	},
}

var id: int = 0
var active: bool = false
var kind: String = ""
var elapsed: float = 0.0
var duration: float = 0.0
var hit_u: float = 1.1
var swoosh_u: float = 1.1
var cancel_u: float = 1.0
var combo_u: float = 1.0
var has_hit: bool = false
var hit_consumed: bool = false
var swoosh_emitted: bool = false
var is_heavy: bool = false
var is_bash: bool = false
var fp_kind: int = 0
var fp_clip: String = ""
var tp_clip: String = ""
var tp_rate: float = 1.0

var combo_step: int = 0
var _combo_idle_t: float = 0.0

func get_u() -> float:
	if not active or duration <= 0.0001:
		return 0.0
	return clampf(elapsed / duration, 0.0, 1.0)

# The sprint uses the first slash with an earlier contact. Preserve the combat
# clock and land the rendered pose on the exact frame the simulation resolves.
var _sampled_hit_u := 0.0

func get_fp_u() -> float:
	var u := get_u()
	if not active or not has_hit or is_bash:
		return u
	var contact := 0.42 if kind == "sprint_slash" else hit_u
	if not hit_consumed:
		return u * contact / hit_u
	return lerpf(contact, 1.0, clampf((u - _sampled_hit_u) / maxf(0.001, 1.0 - _sampled_hit_u), 0.0, 1.0))

func can_start_attack() -> bool:
	if not active:
		return true
	if not has_hit:
		return get_u() >= cancel_u
	return hit_consumed and get_u() >= combo_u

func can_block_cancel() -> bool:
	# Authentic Skyrim recovery cancel: the instant strike contact resolves, RMB snaps shield up immediately!
	if not active:
		return true
	if not has_hit:
		return true
	return hit_consumed

func can_upgrade_to_heavy() -> bool:
	return active and has_hit and not hit_consumed and not is_heavy and not is_bash

func upgrade_to_heavy() -> Dictionary:
	# Seamless Skyrim Hold-LMB windup upgrade: morphs pre-contact light slash into Power Attack (same action id -> strictly 1 hit!)
	if not can_upgrade_to_heavy():
		return {}
	var sp: Dictionary = SPECS["heavy"]
	kind = "heavy"
	duration = float(sp["dur"])
	elapsed = clampf(elapsed, 0.14, duration * 0.32)
	hit_u = float(sp["hit_u"])
	swoosh_u = float(sp["swoosh_u"])
	cancel_u = float(sp["cancel_u"])
	combo_u = float(sp["combo_u"])
	is_heavy = true
	is_bash = false
	swoosh_emitted = false
	fp_kind = int(sp["fp_kind"])
	fp_clip = String(sp["fp_clip"])
	tp_clip = String(sp["tp_clip"])
	tp_rate = float(sp["tp_rate"])
	_combo_idle_t = 0.0
	return sp

func is_attack_active() -> bool:
	return active and has_hit

func start(action_kind: String) -> Dictionary:
	if not SPECS.has(action_kind):
		return {}
	var sp: Dictionary = SPECS[action_kind]
	id += 1
	active = true
	kind = action_kind
	elapsed = 0.0
	duration = float(sp["dur"])
	hit_u = float(sp["hit_u"])
	swoosh_u = float(sp["swoosh_u"])
	cancel_u = float(sp["cancel_u"])
	combo_u = float(sp["combo_u"])
	has_hit = bool(sp["has_hit"])
	hit_consumed = false
	swoosh_emitted = false
	is_heavy = bool(sp["heavy"])
	is_bash = bool(sp["bash"])
	fp_kind = int(sp["fp_kind"])
	fp_clip = String(sp["fp_clip"])
	tp_clip = String(sp["tp_clip"])
	tp_rate = float(sp["tp_rate"])
	if has_hit:
		_combo_idle_t = 0.0
	return sp

func next_light_combo_kind() -> String:
	var k := "slash_1" if combo_step == 0 else ("slash_2" if combo_step == 1 else "slash_3")
	combo_step = (combo_step + 1) % 3
	return k

func cancel(reset_combo := true) -> void:
	active = false
	kind = ""
	elapsed = 0.0
	duration = 0.0
	has_hit = false
	hit_consumed = true
	swoosh_emitted = true
	is_heavy = false
	is_bash = false
	fp_clip = ""
	tp_clip = ""
	if reset_combo:
		combo_step = 0
		_combo_idle_t = 0.0

func step(dt: float) -> Dictionary:
	var ev := {"swoosh": false, "hit": false, "finished": false, "id": id, "kind": kind, "heavy": is_heavy, "bash": is_bash, "fp_kind": fp_kind}
	if not active:
		_combo_idle_t += dt
		if _combo_idle_t >= COMBO_RESET_TIME:
			combo_step = 0
		return ev

	elapsed += dt
	var u := get_u()
	if not swoosh_emitted and u >= swoosh_u:
		swoosh_emitted = true
		ev["swoosh"] = true
	if has_hit and not hit_consumed and u >= hit_u:
		hit_consumed = true
		_sampled_hit_u = u
		ev["hit"] = true
	if elapsed >= duration:
		ev["finished"] = true
		active = false
		fp_clip = ""
		tp_clip = ""
		_combo_idle_t = 0.0
	return ev
