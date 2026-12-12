extends RefCounted

# Shared campaign ledger. A unit is charged once, at deployment, including the vanguard.
const LEVELS := ["解压", "坚守", "苦战"]
const DAMAGE := [0.72, 1.0, 1.18]
const SUPPORT := [1.20, 1.0, 0.90]
const INTERVAL := [1.14, 1.0, 0.83]
const RAM_DAMAGE := [1.2, 2.25, 3.4]
const RECOVERY := [4.4, 6.0, 7.2]
const FRONTS := ["全线", "西梯", "中门", "东梯"]
const LANES := ["", "west", "center", "east"]
const HOLD_TIME := 35.0
var garrison := 300
var army := 3000
var guard_plan := 0
var assault_plan := 0
var deployed := 0
var next_lord := 350
var gate := 100.0
var capture := 0.0
var focus := 0
var gate_breaks := 0
var entrants := 0
var boarders := 0
var peak_streak := 0
var longest_headshot := 0.0
var shots := 0
var hits := 0
var volleys := 0
var volley_hits := 0
var volley_shots := 0
var next_volley := 3.8
var relief_cd := 0.0
var pressure := [0,0,0]
var rally_left := 0.0
var finished := false

func reset() -> void:
	deployed = 0
	next_lord = 350
	gate = 100.0
	capture = 0.0
	focus = 0
	gate_breaks = 0
	entrants = 0
	boarders = 0
	shots = 0
	hits = 0
	volleys = 0
	volley_hits = 0
	volley_shots = 0
	peak_streak = 0
	longest_headshot = 0.0
	next_volley = 3.8
	relief_cd = 0.0
	pressure = [0,0,0]
	rally_left = 0.0
	finished = false

func occupy(dt: float, board: int, court: int, guards: int) -> bool:
	# Outnumbering the courtyard guard or holding a substantial foothold takes time.
	var invaders := maxf(0.0, float(court) - float(guards) * 0.6)
	var danger := minf(2.2, maxf(0, board-2) * 0.22 + invaders * 0.33)
	if danger > 0.0:
		capture = minf(HOLD_TIME, capture + dt * danger)
	else:
		capture = maxf(0.0, capture - dt * 0.65)
	return capture >= HOLD_TIME
