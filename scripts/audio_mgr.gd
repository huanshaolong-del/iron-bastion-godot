extends Node
class_name AudioManager

const MANIFEST := {
	"bow_draw":     ["bow_draw_0.mp3", "bow_draw_1.mp3"],
	"bow_strain":   ["bow_strain_0.mp3"],
	"arrow_nock":   ["arrow_nock_0.mp3", "arrow_nock_1.mp3"],
	"bow_release":  ["bow_release_0.mp3", "bow_release_1.mp3", "bow_release_2.mp3"],
	"headshot":     ["headshot_0.mp3", "headshot_1.mp3", "headshot_2.mp3"],
	"flesh_hit":    ["flesh_hit_0.mp3", "flesh_hit_1.mp3", "flesh_hit_2.mp3"],
	"shield_thunk": ["shield_thunk_0.mp3", "shield_thunk_1.mp3", "shield_thunk_2.mp3"],
	"sword_clash":  ["sword_clash_0.mp3", "sword_clash_1.mp3", "sword_clash_2.mp3", "sword_clash_3.mp3"],
	"sword_swing":  ["sword_swing_0.mp3", "sword_swing_1.mp3", "sword_swing_2.mp3"],
	"warhorn":      ["warhorn_0.mp3"],
}

var streams: Dictionary = {}
var pool_3d: Array[AudioStreamPlayer3D] = []
var pool_2d: Array[AudioStreamPlayer] = []
var ambience_player: AudioStreamPlayer
var last_played_ms: Dictionary = {}
var muted := false
var next_3d := 0
var next_2d := 0

func _ready() -> void:
	for key in MANIFEST.keys():
		var arr: Array[AudioStream] = []
		for fn in MANIFEST[key]:
			var s := load("res://assets/audio/" + fn) as AudioStream
			if s:
				arr.append(s)
		streams[key] = arr

	for i in range(24):
		var p3 := AudioStreamPlayer3D.new()
		p3.max_distance = 75.0
		p3.unit_size = 7.5
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		pool_3d.append(p3)

	for i in range(8):
		var p2 := AudioStreamPlayer.new()
		add_child(p2)
		pool_2d.append(p2)

	var amb := load("res://assets/audio/battle_ambience.ogg") as AudioStream
	if amb:
		if amb is AudioStreamOggVorbis:
			(amb as AudioStreamOggVorbis).loop = true
		ambience_player = AudioStreamPlayer.new()
		ambience_player.stream = amb
		ambience_player.volume_db = -14.0
		add_child(ambience_player)
		ambience_player.play()

func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, muted)

func play_2d(key: String, volume_db := -2.0, pitch := 1.0, jitter := 0.08, min_gap_ms := 40) -> void:
	if muted or not streams.has(key):
		return
	var now := Time.get_ticks_msec()
	if min_gap_ms > 0 and now - int(last_played_ms.get(key + "_2d", 0)) < min_gap_ms:
		return
	last_played_ms[key + "_2d"] = now
	var list: Array = streams[key]
	if list.is_empty():
		return
	var p := pool_2d[next_2d]
	next_2d = (next_2d + 1) % pool_2d.size()
	p.stream = list[randi() % list.size()]
	p.volume_db = volume_db
	p.pitch_scale = maxf(0.55, pitch + randf_range(-jitter, jitter))
	p.play()

func play_3d(key: String, pos: Vector3, volume_db := -2.0, pitch := 1.0, jitter := 0.10, min_gap_ms := 65) -> void:
	if muted or not streams.has(key):
		return
	var now := Time.get_ticks_msec()
	if min_gap_ms > 0 and now - int(last_played_ms.get(key, 0)) < min_gap_ms:
		return
	last_played_ms[key] = now
	var list: Array = streams[key]
	if list.is_empty():
		return
	var p := pool_3d[next_3d]
	next_3d = (next_3d + 1) % pool_3d.size()
	p.global_position = pos
	p.stream = list[randi() % list.size()]
	p.volume_db = volume_db
	p.pitch_scale = maxf(0.55, pitch + randf_range(-jitter, jitter))
	p.play()
