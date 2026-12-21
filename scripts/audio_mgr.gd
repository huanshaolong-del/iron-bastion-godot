extends Node
class_name AudioManager

const MANIFEST := {
	"bow_draw":           ["bow_draw_0.mp3", "bow_draw_1.mp3"],
	"bow_strain":         ["bow_strain_0.mp3", "bow_strain_1.mp3"],
	"arrow_nock":         ["arrow_nock_0.mp3", "arrow_nock_1.mp3"],
	"bow_release":        ["bow_release_0.mp3", "bow_release_1.mp3", "bow_release_2.mp3", "bow_release_3.mp3"],
	"headshot":           ["headshot_0.mp3", "headshot_1.mp3", "headshot_2.mp3", "headshot_3.mp3"],
	"flesh_hit":          ["flesh_hit_0.mp3", "flesh_hit_1.mp3", "flesh_hit_2.mp3", "flesh_hit_3.mp3"],
	"shield_thunk":       ["shield_thunk_0.mp3", "shield_thunk_1.mp3", "shield_thunk_2.mp3", "shield_thunk_3.mp3"],
	"arrow_flyby":        ["arrow_flyby_0.mp3", "arrow_flyby_1.mp3", "arrow_flyby_2.mp3", "arrow_flyby_3.mp3"],
	"arrow_stone":        ["arrow_stone_0.mp3", "arrow_stone_1.mp3", "arrow_stone_2.mp3"],
	"arrow_dirt":         ["arrow_dirt_0.mp3", "arrow_dirt_1.mp3", "arrow_dirt_2.mp3"],
	"sword_clash":        ["sword_clash_0.mp3", "sword_clash_1.mp3", "sword_clash_2.mp3", "sword_clash_3.mp3"],
	"sword_swing":        ["sword_swing_0.mp3", "sword_swing_1.mp3", "sword_swing_2.mp3", "sword_swing_3.mp3"],
	"warhorn":            ["warhorn_0.mp3", "warhorn_1.mp3"],
	"arrow_storm_whoosh": ["arrow_storm_whoosh_0.mp3", "arrow_storm_whoosh_1.mp3", "arrow_storm_whoosh_2.mp3"],
	"oil_pour_roar":      ["oil_pour_roar_0.mp3", "oil_pour_roar_1.mp3"],
	"step_stone":         ["foley/step_stone_0.wav", "foley/step_stone_1.wav", "foley/step_stone_2.wav", "foley/step_stone_3.wav"],
	"step_land":          ["foley/step_land.wav"],
	"unsheathe_steel":    ["foley/unsheathe_steel.wav"],
	"bow_equip":          ["foley/bow_equip.wav"],
	"parry_ring":         ["foley/parry_ring.wav"],
	"eagle_breath":       ["foley/eagle_breath.wav"],
	"stamina_low":        ["foley/stamina_low.wav"],
}

const COMMANDER_LINES := [
	"cmd_volley", "cmd_oil", "cmd_hold_wall", "cmd_charge", "cmd_fall_back",
	"evt_siege_start", "evt_next_wave", "evt_wall_lost", "evt_parry",
	"evt_downed", "evt_victory", "evt_defeat",
]

const MAX_CONCURRENT_AI_MELEE := 3
const MAX_CONCURRENT_VOICES := 2
const VOICES := {"push": 6, "hurt": 7, "cry": 4, "host": 2, "pass": 3, "knock": 3}
var last_sample: Dictionary = {}
var voice_pool: Array[AudioStreamPlayer3D] = []
var streams: Dictionary = {}
var pool_3d: Array[AudioStreamPlayer3D] = []
var arrow_pool_3d: Array[AudioStreamPlayer3D] = []
var melee_pool_3d: Array[AudioStreamPlayer3D] = []
var pool_2d: Array[AudioStreamPlayer] = []
var ambience_player: AudioStreamPlayer
var bgm_player: AudioStreamPlayer
var commander_player: AudioStreamPlayer
var commander_streams: Dictionary = {}
var bgm_streams: Dictionary = {}
var current_bgm_key: String = ""
var last_played_ms: Dictionary = {}
var muted := false
var next_3d := 0
var next_arrow_3d := 0
var next_melee_3d := 0
var next_2d := 0
var melee_stats: Dictionary = {
	"played_ai_clash": 0,
	"culled_ai_clash": 0,
	"capped_ai_poly": 0,
	"played_ai_hit": 0,
	"culled_ai_hit": 0,
	"played_ai_swing": 0,
	"culled_ai_swing": 0,
	"played_player_melee": 0,
	"max_concurrent_ai_melee": 0,
}
var spatial_stats: Dictionary = {
	"played_close": 0,
	"played_mid": 0,
	"played_far_faint": 0,
	"culled_far": 0,
	"played_release_ai": 0,
	"culled_release_ai": 0,
	"played_release_player": 0,
	"played_surface": 0,
	"culled_surface": 0,
	"played_flyby": 0,
	"culled_flyby": 0,
	"played_player_confirm": 0,
	"played_player_struck": 0,
	"played_rain_bed": 0,
}

func _ready() -> void:
	# Protect the mix when many spatial voices and impacts overlap (guard against duplicate bus effects across scene switches!).
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.5
		AudioServer.add_bus_effect(0, limiter)
	AudioServer.set_bus_volume_db(0, -3.0)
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

	# Reserve tight, air-absorbed voice channels (hard capped <=2 concurrent so grunts never spam!)
	for i in range(4):
		var voice := AudioStreamPlayer3D.new()
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		voice.unit_size = 4.2
		voice.max_distance = 26.0
		voice.max_db = -7.5
		voice.attenuation_filter_cutoff_hz = 3200.0
		voice.attenuation_filter_db = -24.0
		add_child(voice)
		voice_pool.append(voice)
	for i in range(28):
		var p3 := AudioStreamPlayer3D.new()
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		p3.unit_size = 4.0
		p3.max_distance = 36.0
		p3.max_db = -4.5
		p3.attenuation_filter_cutoff_hz = 2800.0
		p3.attenuation_filter_db = -26.0
		add_child(p3)
		pool_3d.append(p3)

	for i in range(28):
		var ap := AudioStreamPlayer3D.new()
		ap.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		ap.unit_size = 5.5
		ap.max_distance = 36.0
		ap.max_db = 0.0
		ap.attenuation_filter_cutoff_hz = 3200.0
		ap.attenuation_filter_db = -24.0
		ap.panning_strength = 1.40
		add_child(ap)
		arrow_pool_3d.append(ap)

	# Dedicated "Focus Mix" AI melee pool (hard cap MAX_CONCURRENT_AI_MELEE = 3!)
	for i in range(8):
		var mp := AudioStreamPlayer3D.new()
		mp.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		mp.unit_size = 2.6
		mp.max_distance = 20.0
		mp.max_db = -4.5
		mp.attenuation_filter_cutoff_hz = 2200.0
		mp.attenuation_filter_db = -28.0
		mp.panning_strength = 1.35
		add_child(mp)
		melee_pool_3d.append(mp)

	for i in range(14):
		var p2 := AudioStreamPlayer.new()
		add_child(p2)
		pool_2d.append(p2)

	var amb := load("res://assets/audio/battle_ambience.ogg") as AudioStream
	if amb:
		if amb is AudioStreamOggVorbis:
			(amb as AudioStreamOggVorbis).loop = true
		ambience_player = AudioStreamPlayer.new()
		ambience_player.stream = amb
		ambience_player.volume_db = -27.5
		add_child(ambience_player)
		ambience_player.play()

	# Original orchestral dynamic medieval soundtrack on dedicated "Music" AudioBus!
	GameSettings.ensure_audio_buses()
	bgm_player = AudioStreamPlayer.new()
	bgm_player.bus = "Music"
	bgm_player.volume_db = -6.0
	add_child(bgm_player)
	for bk in ["menu", "wall", "courtyard", "victory"]:
		var bpath := "res://assets/audio/bgm_%s.ogg" % bk
		if not ResourceLoader.exists(bpath):
			bpath = "res://assets/audio/bgm_%s.wav" % bk
		if ResourceLoader.exists(bpath):
			var bs := load(bpath) as AudioStream
			if bs:
				if bs is AudioStreamOggVorbis:
					(bs as AudioStreamOggVorbis).loop = (bk != "victory")
				bgm_streams[bk] = bs

	# Bilingual (ZH / EN) Battlefield Commander Shout Channel (dedicated non-overlapping channel!)
	commander_player = AudioStreamPlayer.new()
	commander_player.volume_db = -2.2
	add_child(commander_player)
	for lang in ["zh", "en"]:
		var bank: Dictionary = {}
		for lid in COMMANDER_LINES:
			var takes: Array[AudioStream] = []
			for ti in range(2):
				var vp := "res://assets/audio/voices/cmd_%s/%s_%d.ogg" % [lang, lid, ti]
				if ResourceLoader.exists(vp):
					var vs := load(vp) as AudioStream
					if vs:
						if vs is AudioStreamOggVorbis:
							(vs as AudioStreamOggVorbis).loop = false
						takes.append(vs)
			if not takes.is_empty():
				bank[lid] = takes
		commander_streams[lang] = bank

func _take(key: String) -> AudioStream:
	var samples: Array = streams[key]
	var n := randi() % samples.size()
	if samples.size() > 1 and n == last_sample.get(key,-1):
		n = (n + 1) % samples.size()
	last_sample[key] = n
	return samples[n]

func call_out(key: String, pos: Vector3, pitch := 1.0) -> void:
	if muted: return
	if key != "host" and _get_listener_dist(pos) > 26.0:
		return
	var now := Time.get_ticks_msec()
	var gap: int = {"push": 950, "hurt": 520, "cry": 2200, "host": 6500}[key]
	if now - int(last_played_ms.get(key, -10000)) < gap: return
	var playing_cnt := 0
	for v in voice_pool:
		if v.playing:
			playing_cnt += 1
	if playing_cnt >= MAX_CONCURRENT_VOICES:
		return
	for v in voice_pool:
		if v.playing: continue
		last_played_ms[key] = now
		v.global_position = pos
		v.stream = _take(key)
		v.pitch_scale = clampf(pitch + randf_range(-0.04, 0.04), 0.77, 1.08)
		v.unit_size = 18.0 if key == "host" else 4.2
		v.max_distance = 80.0 if key == "host" else 26.0
		v.volume_db = {"push": -13.0, "hurt": -13.5, "cry": -10.5, "host": -8.5}[key]
		v.play()
		break

func play_commander(line_id: String, min_gap_ms := 2200, interrupt := true, volume_db := -2.2) -> void:
	if muted or not commander_player:
		return
	var lang := "en" if GameSettings.is_en() else "zh"
	var bank: Dictionary = commander_streams.get(lang, {})
	if not bank.has(line_id):
		bank = commander_streams.get("zh", {})
	if not bank.has(line_id):
		return
	var now := Time.get_ticks_msec()
	var ck := "cmd_" + line_id
	if min_gap_ms > 0 and now - int(last_played_ms.get(ck, -10000)) < min_gap_ms:
		return
	if not interrupt and commander_player.playing:
		return
	var takes: Array = bank[line_id]
	if takes.is_empty():
		return
	var n := randi() % takes.size()
	if takes.size() > 1 and n == int(last_sample.get(ck, -1)):
		n = (n + 1) % takes.size()
	last_sample[ck] = n
	last_played_ms[ck] = now
	commander_player.stream = takes[n]
	commander_player.volume_db = volume_db
	commander_player.pitch_scale = randf_range(0.98, 1.02)
	commander_player.play()

func silence_voices() -> void:
	for v in voice_pool: v.stop()
	if commander_player: commander_player.stop()
	last_played_ms.clear()

func _exit_tree() -> void:
	stop_streams()

func stop_streams() -> void:
	for voice in voice_pool: voice.stop()
	for p in pool_2d: p.stop()
	for p in pool_3d: p.stop()
	for ap in arrow_pool_3d: ap.stop()
	for mp in melee_pool_3d: mp.stop()
	if ambience_player: ambience_player.stop()
	if bgm_player: bgm_player.stop()
	if commander_player: commander_player.stop()

func play_bgm(key: String) -> void:
	if muted or not bgm_player or not bgm_streams.has(key):
		return
	if current_bgm_key == key and bgm_player.playing:
		return
	current_bgm_key = key
	bgm_player.stream = bgm_streams[key]
	bgm_player.volume_db = -7.0 if key == "courtyard" else (-8.5 if key == "wall" else (-6.5 if key == "victory" else -8.5))
	bgm_player.play()

func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, muted)

func set_battle_intensity(level: float) -> void:
	if ambience_player and is_instance_valid(ambience_player):
		ambience_player.volume_db = lerpf(-27.5, -23.5, clampf(level, 0.0, 1.0))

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
	if key == "knock":
		if _get_listener_dist(pos) > 15.0:
			return
		min_gap_ms = maxi(min_gap_ms, 180)
		volume_db = minf(volume_db, -9.5)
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

func _count_active_ai_melee() -> int:
	var c := 0
	for mp in melee_pool_3d:
		if mp.playing:
			c += 1
	return c

func _play_ai_melee_3d(key: String, pos: Vector3, volume_db: float, pitch: float = 1.0, jitter: float = 0.08) -> bool:
	if melee_pool_3d.is_empty() or not streams.has(key):
		return false
	var active := _count_active_ai_melee()
	if active >= MAX_CONCURRENT_AI_MELEE:
		melee_stats["capped_ai_poly"] = int(melee_stats["capped_ai_poly"]) + 1
		return false
	var list: Array = streams[key]
	if list.is_empty():
		return false
	var mp := melee_pool_3d[next_melee_3d]
	next_melee_3d = (next_melee_3d + 1) % melee_pool_3d.size()
	mp.global_position = pos
	mp.stream = _take(key)
	mp.volume_db = volume_db
	mp.pitch_scale = maxf(0.75, pitch + randf_range(-jitter, jitter))
	mp.play()
	var after := _count_active_ai_melee()
	if after > int(melee_stats["max_concurrent_ai_melee"]):
		melee_stats["max_concurrent_ai_melee"] = after
	return true

func play_melee_clash(pos: Vector3, is_player: bool = false, is_parry: bool = false, is_shield: bool = false) -> void:
	if muted:
		return
	if is_player:
		if is_parry:
			play_2d("sword_clash", -1.8, 1.04, 0.05, 0)
			if streams.has("parry_ring"):
				play_2d("parry_ring", -1.8, 1.0, 0.04, 0)
		elif is_shield:
			var sk := "shield_thunk" if streams.has("shield_thunk") else "sword_clash"
			play_2d(sk, -3.8, 0.96, 0.06, 25)
		else:
			play_2d("sword_clash", -2.8, 1.0, 0.06, 20)
		melee_stats["played_player_melee"] = int(melee_stats["played_player_melee"]) + 1
		return
	var dist := _get_listener_dist(pos)
	if dist > 18.0:
		melee_stats["culled_ai_clash"] = int(melee_stats["culled_ai_clash"]) + 1
		return
	var now := Time.get_ticks_msec()
	var gap_ms := 220 if dist > 9.0 else 145
	if now - int(last_played_ms.get("ml_ai_clash", -10000)) < gap_ms:
		melee_stats["culled_ai_clash"] = int(melee_stats["culled_ai_clash"]) + 1
		return
	var t := clampf((dist - 7.0) / 11.0, 0.0, 1.0)
	var vol := -8.5 - 6.0 * t + randf_range(-1.0, 0.6)
	var key := "shield_thunk" if (is_shield and streams.has("shield_thunk") and randf() < 0.55) else "sword_clash"
	if _play_ai_melee_3d(key, pos, vol, 0.98, 0.08):
		last_played_ms["ml_ai_clash"] = now
		melee_stats["played_ai_clash"] = int(melee_stats["played_ai_clash"]) + 1

func play_melee_hit(pos: Vector3, is_player: bool = false, is_heavy: bool = false) -> void:
	if muted:
		return
	if is_player:
		play_2d("flesh_hit", -2.6 if is_heavy else -3.4, 0.94 if is_heavy else 1.02, 0.06, 20)
		melee_stats["played_player_melee"] = int(melee_stats["played_player_melee"]) + 1
		return
	var dist := _get_listener_dist(pos)
	if dist > 16.0:
		melee_stats["culled_ai_hit"] = int(melee_stats["culled_ai_hit"]) + 1
		return
	var now := Time.get_ticks_msec()
	if now - int(last_played_ms.get("ml_ai_hit", -10000)) < 155:
		melee_stats["culled_ai_hit"] = int(melee_stats["culled_ai_hit"]) + 1
		return
	var t := clampf(dist / 16.0, 0.0, 1.0)
	var vol := lerpf(-9.5, -15.5, t) + randf_range(-1.0, 0.6)
	if _play_ai_melee_3d("flesh_hit", pos, vol, 0.94 if is_heavy else 1.0, 0.08):
		last_played_ms["ml_ai_hit"] = now
		melee_stats["played_ai_hit"] = int(melee_stats["played_ai_hit"]) + 1

func play_melee_swing(pos: Vector3, is_player: bool = false, is_heavy: bool = false) -> void:
	if muted:
		return
	if is_player:
		play_2d("sword_swing", -4.2, 0.90 if is_heavy else 1.02, 0.06, 30)
		melee_stats["played_player_melee"] = int(melee_stats["played_player_melee"]) + 1
		return
	var dist := _get_listener_dist(pos)
	if dist > 7.5:
		melee_stats["culled_ai_swing"] = int(melee_stats["culled_ai_swing"]) + 1
		return
	var now := Time.get_ticks_msec()
	if now - int(last_played_ms.get("ml_ai_swing", -10000)) < 240:
		melee_stats["culled_ai_swing"] = int(melee_stats["culled_ai_swing"]) + 1
		return
	var vol := -12.5 - clampf(dist / 7.5, 0.0, 1.0) * 4.0 + randf_range(-0.8, 0.6)
	if _play_ai_melee_3d("sword_swing", pos, vol, 0.92 if is_heavy else 1.0, 0.08):
		last_played_ms["ml_ai_swing"] = now
		melee_stats["played_ai_swing"] = int(melee_stats["played_ai_swing"]) + 1

func _get_listener_dist(pos: Vector3) -> float:
	var vp := get_viewport()
	if vp:
		var cam := vp.get_camera_3d()
		if cam and is_instance_valid(cam):
			return cam.global_position.distance_to(pos)
	return 0.0

func _play_arrow_3d(key: String, pos: Vector3, volume_db: float, pitch: float = 1.0, jitter: float = 0.08) -> void:
	if arrow_pool_3d.is_empty() or not streams.has(key):
		return
	var list: Array = streams[key]
	if list.is_empty():
		return
	var ap := arrow_pool_3d[next_arrow_3d]
	next_arrow_3d = (next_arrow_3d + 1) % arrow_pool_3d.size()
	ap.global_position = pos
	ap.stream = _take(key)
	ap.volume_db = volume_db
	ap.pitch_scale = maxf(0.68, pitch + randf_range(-jitter, jitter))
	ap.play()

func debug_eval_arrow_zone(dist: float, is_player_shot: bool = false) -> Dictionary:
	if dist <= 12.0:
		return {"audible": true, "zone": "close", "extra_db": 0.0, "gap_ms": 40}
	if dist <= 25.0:
		var t := clampf((dist - 12.0) / 13.0, 0.0, 1.0)
		return {"audible": true, "zone": "mid", "extra_db": lerpf(-2.0, -7.0, t), "gap_ms": 75}
	if is_player_shot:
		var tp := clampf((dist - 10.0) / 60.0, 0.0, 1.0)
		return {"audible": true, "zone": "player_far", "extra_db": lerpf(-2.2, -4.8, tp), "gap_ms": 0}
	if dist <= 30.0:
		return {"audible": true, "zone": "far_faint", "extra_db": -12.0, "gap_ms": 160}
	return {"audible": false, "zone": "culled", "extra_db": -80.0, "gap_ms": 9999}

func play_arrow_impact(kind: String, pos: Vector3, is_player_shot: bool = false, _is_volley_storm: bool = false) -> void:
	if muted:
		return
	var stream_key := "flesh_hit"
	var base_db := -0.5
	var cf_near := -2.2
	var cf_far := -4.8
	match kind:
		"headshot":
			stream_key = "headshot"
			base_db = 0.5
			cf_near = -0.8
			cf_far = -2.5
		"shield":
			stream_key = "shield_thunk"
			base_db = -1.0
			cf_near = -3.0
			cf_far = -5.8
		_:
			stream_key = "flesh_hit"
			base_db = -0.5
			cf_near = -2.2
			cf_far = -4.8
	if not streams.has(stream_key):
		return
	var dist := _get_listener_dist(pos)
	var zinfo := debug_eval_arrow_zone(dist, is_player_shot)
	if not bool(zinfo.get("audible", false)):
		spatial_stats["culled_far"] = int(spatial_stats["culled_far"]) + 1
		return
	var now := Time.get_ticks_msec()
	var gap_ms := int(zinfo.get("gap_ms", 40))
	var zone := String(zinfo.get("zone", "close"))
	var extra_db := float(zinfo.get("extra_db", 0.0))
	var tkey := "arr_imp_" + stream_key + "_" + zone
	if is_player_shot or (now - int(last_played_ms.get(tkey, -10000)) >= gap_ms):
		if dist <= 34.0:
			last_played_ms[tkey] = now
			_play_arrow_3d(stream_key, pos, base_db + extra_db + randf_range(-0.9, 0.7), 1.0, 0.08)
			if zone == "close":
				spatial_stats["played_close"] = int(spatial_stats["played_close"]) + 1
			elif zone == "mid":
				spatial_stats["played_mid"] = int(spatial_stats["played_mid"]) + 1
			elif zone == "far_faint":
				spatial_stats["played_far_faint"] = int(spatial_stats["played_far_faint"]) + 1
	# Bannerlord-grade foreground hit confirm for ALL player arrow hits (0-100m)!
	if is_player_shot:
		var t_cf := clampf(dist / 70.0, 0.0, 1.0)
		var confirm_db := lerpf(cf_near, cf_far, t_cf)
		play_2d(stream_key, confirm_db, 1.0, 0.04, 0)
		spatial_stats["played_player_confirm"] = int(spatial_stats["played_player_confirm"]) + 1

func play_player_arrow_struck(blocked: bool = false) -> void:
	if muted:
		return
	if blocked:
		if streams.has("shield_thunk"):
			play_2d("shield_thunk", -0.8, 0.96, 0.06, 20)
	else:
		if streams.has("flesh_hit"):
			play_2d("flesh_hit", -0.6, 0.92, 0.05, 20)
	spatial_stats["played_player_struck"] = int(spatial_stats["played_player_struck"]) + 1

func play_arrow_release(pos: Vector3, is_player: bool = false) -> void:
	if muted or not streams.has("bow_release"):
		return
	if is_player:
		play_2d("bow_release", -3.0, 1.0, 0.05, 35)
		spatial_stats["played_release_player"] = int(spatial_stats["played_release_player"]) + 1
		return
	var dist := _get_listener_dist(pos)
	if dist > 24.0:
		spatial_stats["culled_release_ai"] = int(spatial_stats["culled_release_ai"]) + 1
		return
	var now := Time.get_ticks_msec()
	var gap_ms := 55 if dist <= 11.0 else 110
	if now - int(last_played_ms.get("arr_rel_ai", -10000)) < gap_ms:
		return
	last_played_ms["arr_rel_ai"] = now
	var t := clampf(dist / 24.0, 0.0, 1.0)
	var vol := lerpf(-2.5, -10.5, t) + randf_range(-0.9, 0.6)
	_play_arrow_3d("bow_release", pos, vol, 1.0, 0.07)
	spatial_stats["played_release_ai"] = int(spatial_stats["played_release_ai"]) + 1

func play_arrow_surface(surface: String, pos: Vector3) -> void:
	if muted:
		return
	var dist := _get_listener_dist(pos)
	if dist > 16.0:
		spatial_stats["culled_surface"] = int(spatial_stats["culled_surface"]) + 1
		return
	var skey := "arrow_stone" if surface == "stone" else "arrow_dirt"
	if not streams.has(skey):
		return
	var now := Time.get_ticks_msec()
	if now - int(last_played_ms.get("arr_surf_" + skey, -10000)) < 55:
		return
	last_played_ms["arr_surf_" + skey] = now
	var t := clampf(dist / 16.0, 0.0, 1.0)
	var vol := lerpf(-3.5, -11.5, t) + randf_range(-1.0, 0.8)
	_play_arrow_3d(skey, pos, vol, 1.0, 0.09)
	spatial_stats["played_surface"] = int(spatial_stats["played_surface"]) + 1

func play_arrow_flyby(pos: Vector3, speed: float = 30.0) -> void:
	if muted or not streams.has("arrow_flyby"):
		return
	var dist := _get_listener_dist(pos)
	if dist > 5.5:
		spatial_stats["culled_flyby"] = int(spatial_stats["culled_flyby"]) + 1
		return
	var now := Time.get_ticks_msec()
	if now - int(last_played_ms.get("arr_flyby", -10000)) < 240:
		return
	last_played_ms["arr_flyby"] = now
	var t := clampf(dist / 5.5, 0.0, 1.0)
	var vol := lerpf(-6.8, -12.5, t) + randf_range(-0.8, 0.8)
	var pitch := clampf(0.88 + (speed - 25.0) * 0.008, 0.85, 1.25)
	_play_arrow_3d("arrow_flyby", pos, vol, pitch, 0.07)
	spatial_stats["played_flyby"] = int(spatial_stats["played_flyby"]) + 1
