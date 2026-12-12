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

const VOICES := {"push": 6, "hurt": 7, "cry": 4, "host": 2, "pass": 3, "knock": 3}
var last_sample: Dictionary = {}
var voice_pool: Array[AudioStreamPlayer3D] = []
var streams: Dictionary = {}
var pool_3d: Array[AudioStreamPlayer3D] = []
var pool_2d: Array[AudioStreamPlayer] = []
var ambience_player: AudioStreamPlayer
var last_played_ms: Dictionary = {}
var muted := false
var next_3d := 0
var next_2d := 0

func _ready() -> void:
	# Protect the mix when many spatial voices and impacts overlap.
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.5
	AudioServer.add_bus_effect(0,limiter)
	AudioServer.set_bus_volume_db(0,-2.0)
	for key in MANIFEST.keys():
		var arr: Array[AudioStream] = []
		for fn in MANIFEST[key]:
			var s := load("res://assets/audio/" + fn) as AudioStream
			if s:
				arr.append(s)
		streams[key] = arr

	for key in VOICES:
		var takes: Array[AudioStream] = []
		for i in range(VOICES[key]):
			takes.append(load("res://assets/audio/voices/%s%d.wav" % [key,i]))
		streams[key] = takes

	# Reserve channels so a flurry of impacts cannot cut a shout in half.
	for i in range(8):
		var voice := AudioStreamPlayer3D.new()
		voice.max_distance = 70.0
		voice.unit_size = 8.0
		voice.max_db = -5.0
		voice.attenuation_filter_cutoff_hz = 6200
		add_child(voice)
		voice_pool.append(voice)
	for i in range(28):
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
		ambience_player.volume_db = -19.0
		add_child(ambience_player)
		ambience_player.play()

func _take(key: String) -> AudioStream:
	var samples: Array = streams[key]
	var n := randi() % samples.size()
	if samples.size() > 1 and n == last_sample.get(key,-1):
		n = (n + 1) % samples.size()
	last_sample[key] = n
	return samples[n]

func call_out(key: String, pos: Vector3, pitch := 1.0) -> void:
	if muted: return
	var now := Time.get_ticks_msec()
	var gap: int = {"push": 380, "hurt": 265, "cry": 1300, "host": 4800}[key]
	if now - int(last_played_ms.get(key,-10000)) < gap: return
	for v in voice_pool:
		if v.playing: continue
		last_played_ms[key] = now
		v.global_position = pos
		v.stream = _take(key)
		v.pitch_scale = clampf(pitch + randf_range(-0.04,0.04),0.77,1.08)
		v.unit_size = 24.0 if key == "host" else 8.0
		v.volume_db = {"push": -10.5, "hurt": -11.0, "cry": -8.0, "host": -6.0}[key]
		v.play()
		break

func silence_voices() -> void:
	for v in voice_pool: v.stop()
	last_played_ms.clear()

func _exit_tree() -> void:
	stop_streams()

func stop_streams() -> void:
	for voice in voice_pool: voice.stop()
	for p in pool_2d: p.stop()
	for p in pool_3d: p.stop()
	if ambience_player: ambience_player.stop()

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
	if key == "warhorn": volume_db -= 3.0
	next_2d = (next_2d + 1) % pool_2d.size()
	p.stream = _take(key)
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
	p.stream = _take(key)
	p.volume_db = volume_db
	p.pitch_scale = maxf(0.55, pitch + randf_range(-jitter, jitter))
	p.play()
