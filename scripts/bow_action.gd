extends RefCounted
class_name BowAction

## Single Source of Truth for Archery State Machine (Player 1P & 3P + CharacterGym).
## States:
##   EMPTY     - 0 arrows left; arrow & tip flame hidden in BOTH 1P & 3P; drawing blocked.
##   NOCKING   - Pulling fresh arrow from quiver onto bowstring (0..1); short input buffer allowed,
##               but NEVER draws or fires before arrow is nocked!
##   READY     - Arrow cleanly nocked on string; waiting for draw press.
##   DRAWING   - Pulling bowstring back; RMB cancels cleanly back to READY without spending ammo;
##               LMB release fires strictly 1 projectile and consumes strictly 1 arrow!
##   RELEASING - Elastic bow follow-through recoil; transitions to NOCKING (if ammo > 0) or EMPTY.

const NOCK_DURATION := 0.42
const RELEASE_DURATION := 0.16
const INPUT_BUFFER_WINDOW := 0.18
const MIN_DRAW_CHARGE := 0.16

var state: String = "READY"
var draw_charge: float = 0.0
var nock_progress: float = 1.0
var release_t: float = 0.0
var hold_time: float = 0.0

var _trigger_held: bool = false
var _press_buffer_t: float = 0.0
var _nock_sound_played: bool = true

func reset(arrows_left: int, start_ready := true) -> void:
	draw_charge = 0.0
	release_t = 0.0
	hold_time = 0.0
	_trigger_held = false
	_press_buffer_t = 0.0
	if arrows_left <= 0:
		state = "EMPTY"
		nock_progress = 0.0
		_nock_sound_played = false
	elif start_ready:
		state = "READY"
		nock_progress = 1.0
		_nock_sound_played = true
	else:
		state = "NOCKING"
		nock_progress = 0.35
		_nock_sound_played = false

func on_enter_bow_stance(arrows_left: int) -> void:
	draw_charge = 0.0
	release_t = 0.0
	hold_time = 0.0
	_trigger_held = false
	_press_buffer_t = 0.0
	if arrows_left <= 0:
		state = "EMPTY"
		nock_progress = 0.0
		_nock_sound_played = false
	else:
		state = "NOCKING"
		nock_progress = 0.36
		_nock_sound_played = false

func on_leave_bow_stance() -> void:
	draw_charge = 0.0
	release_t = 0.0
	hold_time = 0.0
	_trigger_held = false
	_press_buffer_t = 0.0
	if state == "DRAWING" or state == "RELEASING":
		state = "READY"
		nock_progress = 1.0

func on_refill(arrows_left: int) -> void:
	if arrows_left > 0 and state == "EMPTY":
		state = "NOCKING"
		nock_progress = 0.0
		_nock_sound_played = false

func is_drawing() -> bool:
	return state == "DRAWING"

func show_arrow(arrows_left: int) -> bool:
	if arrows_left <= 0:
		return false
	if state == "READY" or state == "DRAWING":
		return true
	if state == "NOCKING":
		return nock_progress >= 0.42
	return false

func get_release_pulse() -> float:
	if state != "RELEASING":
		return 0.0
	return clampf(release_t / RELEASE_DURATION, 0.0, 1.0)

func press_draw(arrows_left: int) -> Dictionary:
	# Returns {"started_draw": bool, "empty_click": bool}
	var res := {"started_draw": false, "empty_click": false}
	if arrows_left <= 0:
		state = "EMPTY"
		nock_progress = 0.0
		draw_charge = 0.0
		_trigger_held = false
		_press_buffer_t = 0.0
		res["empty_click"] = true
		return res
	_trigger_held = true
	if state == "READY":
		state = "DRAWING"
		draw_charge = MIN_DRAW_CHARGE
		hold_time = 0.0
		_press_buffer_t = 0.0
		res["started_draw"] = true
	elif state == "NOCKING" or state == "RELEASING":
		# Allow short responsive input buffer without ever drawing or firing before nock finishes!
		_press_buffer_t = INPUT_BUFFER_WINDOW
	return res

func release_draw(arrows_left: int) -> Dictionary:
	# Returns {"fired": bool, "charge": float}
	var res := {"fired": false, "charge": 0.0}
	_trigger_held = false
	_press_buffer_t = 0.0
	if state != "DRAWING":
		return res
	if arrows_left <= 0:
		state = "EMPTY"
		draw_charge = 0.0
		nock_progress = 0.0
		hold_time = 0.0
		return res
	var final_charge := clampf(draw_charge, MIN_DRAW_CHARGE, 1.0)
	draw_charge = 0.0
	hold_time = 0.0
	state = "RELEASING"
	release_t = RELEASE_DURATION
	nock_progress = 0.0
	_nock_sound_played = false
	res["fired"] = true
	res["charge"] = final_charge
	return res

func cancel_draw(arrows_left: int) -> bool:
	_trigger_held = false
	_press_buffer_t = 0.0
	if state != "DRAWING":
		return false
	draw_charge = 0.0
	hold_time = 0.0
	state = "READY" if arrows_left > 0 else "EMPTY"
	nock_progress = 1.0 if arrows_left > 0 else 0.0
	return true

func step(dt: float, arrows_left: int, draw_speed: float, in_bow_stance: bool) -> Dictionary:
	var ev := {"nock_click": false, "started_draw": false, "strain_peak": false}
	if not in_bow_stance:
		return ev

	if arrows_left <= 0:
		if state != "RELEASING":
			state = "EMPTY"
			nock_progress = 0.0
			draw_charge = 0.0
			hold_time = 0.0
			_press_buffer_t = 0.0
			return ev
	elif state == "EMPTY":
		state = "NOCKING"
		nock_progress = 0.0
		_nock_sound_played = false

	if _press_buffer_t > 0.0:
		_press_buffer_t = maxf(0.0, _press_buffer_t - dt)

	match state:
		"RELEASING":
			release_t = maxf(0.0, release_t - dt)
			if release_t <= 0.0:
				if arrows_left > 0:
					state = "NOCKING"
					nock_progress = 0.0
					_nock_sound_played = false
				else:
					state = "EMPTY"
					nock_progress = 0.0
		"NOCKING":
			nock_progress = minf(1.0, nock_progress + dt / NOCK_DURATION)
			if not _nock_sound_played and nock_progress >= 0.42:
				_nock_sound_played = true
				ev["nock_click"] = true
			if nock_progress >= 1.0:
				state = "READY"
				if (_trigger_held or _press_buffer_t > 0.0) and arrows_left > 0:
					state = "DRAWING"
					draw_charge = MIN_DRAW_CHARGE
					hold_time = 0.0
					_press_buffer_t = 0.0
					ev["started_draw"] = true
		"DRAWING":
			var prev_c := draw_charge
			draw_charge = minf(1.0, draw_charge + dt * draw_speed)
			hold_time = minf(8.0, hold_time + dt)
			if prev_c < 0.88 and draw_charge >= 0.88:
				ev["strain_peak"] = true
	return ev
