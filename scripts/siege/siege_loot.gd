extends Node3D
class_name SiegeLoot

## Mount & Blade Simple Battlefield Loot Drops, Wall Arrow Barrels & Oil Cauldron Interaction.
## Zero bloated RPG inventory grids: kill enemies -> pick up / swap swords, shields, warbows,
## rations & quivers or refill at oak wall arrow barrels with a single [E] press!

var pbr: PBRMaterials
var fire_fx: NordFire

var drops: Array[Dictionary] = []
var facilities: Array[Dictionary] = []
var _ring_mesh: TorusMesh
var _ring_mat: StandardMaterial3D
var _medkit_ring_mat: StandardMaterial3D
var _oil_surface_mat: StandardMaterial3D
var _sim_t: float = 0.0

const MAX_DROPS := 14
const INTERACT_RANGE := 3.35

func setup(p: PBRMaterials, fx: NordFire) -> void:
	pbr = p
	fire_fx = fx

	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.30
	_ring_mesh.outer_radius = 0.38
	_ring_mesh.rings = 16
	_ring_mesh.ring_segments = 8

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = Color(1.0, 0.84, 0.36, 0.72)
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(1.0, 0.78, 0.24)
	_ring_mat.emission_energy_multiplier = 1.65
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_medkit_ring_mat = StandardMaterial3D.new()
	_medkit_ring_mat.albedo_color = Color(0.24, 0.96, 0.46, 0.78)
	_medkit_ring_mat.emission_enabled = true
	_medkit_ring_mat.emission = Color(0.18, 0.92, 0.42)
	_medkit_ring_mat.emission_energy_multiplier = 1.95
	_medkit_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_medkit_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_build_wall_facilities()

func _build_wall_facilities() -> void:
	# 1. 4 Classic Mount & Blade Oak Arrow Barrels (3 on battlements + 1 beside Inner Keep Banner!)
	var barrel_spots := [
		Vector3(-12.5, WorldBuilder.WALL_HEIGHT, -2.75),
		Vector3(  4.5, WorldBuilder.WALL_HEIGHT, -2.95),
		Vector3( 12.5, WorldBuilder.WALL_HEIGHT, -2.75),
		Vector3( -3.4, 0.0, -11.2),
	]
	for bpos: Vector3 in barrel_spots:
		var bn := _make_arrow_barrel()
		bn.position = bpos
		add_child(bn)
		facilities.append({
			"kind": "barrel",
			"pos": bpos + Vector3(0.0, 0.85, 0.0),
			"node": bn,
		})

	# 2. Physical Iron Boiling-Oil Cauldron mounted right beside the center ladder stone parapet (clear of ladder traffic!)
	var oil_pos := Vector3(2.45, WorldBuilder.WALL_HEIGHT, -0.30)
	var cauldron := _make_oil_cauldron()
	cauldron.position = oil_pos
	add_child(cauldron)
	facilities.append({
		"kind": "oil_cauldron",
		"pos": oil_pos + Vector3(0.0, 0.85, 0.0),
		"node": cauldron,
	})

	# 2B. 3 Respawning Field Medkit / First-Aid Packs (2 on battlements + 1 at Inner Keep Flag — crawl over when downed to auto-revive!)
	var medkit_spots := [
		Vector3(-7.0, WorldBuilder.WALL_HEIGHT, -2.75),
		Vector3( 7.6, WorldBuilder.WALL_HEIGHT, -2.75),
		Vector3( 3.2, 0.0, -11.2),
	]
	for mpos: Vector3 in medkit_spots:
		var mn := _make_medkit_station()
		mn.position = mpos
		add_child(mn)
		facilities.append({
			"kind": "medkit",
			"pos": mpos + Vector3(0.0, 0.45, 0.0),
			"node": mn,
			"cooldown": 0.0,
		})

	# 3. Visible Weathered-Oak Watchtower Ramp Treads matching WorldBuilder's Jolt tower ramps!
	var oak_m: Material = pbr.mats["Mat_OakPlank"]
	for side in [-1.0, 1.0]:
		var tread_m := BoxMesh.new()
		tread_m.size = Vector3(0.46, 0.12, 3.3)
		for k in range(9):
			var u := (float(k) + 0.5) / 9.0
			var tr := MeshInstance3D.new()
			tr.mesh = tread_m
			tr.material_override = oak_m
			tr.position = Vector3(side * lerpf(23.9, 27.7, u), lerpf(WorldBuilder.WALL_HEIGHT, WorldBuilder.TOWER_DECK_Y, u) - 0.05, -2.1)
			add_child(tr)

func _make_arrow_barrel() -> Node3D:
	var root_n := Node3D.new()
	root_n.name = "OakArrowBarrel"
	var barrel_ps := load("res://assets/models/props/arrow_barrel_hero.glb") as PackedScene
	if barrel_ps:
		var b_inst := barrel_ps.instantiate() as Node3D
		b_inst.name = "HeroArrowBarrel"
		root_n.add_child(b_inst)
		pbr.apply_to_tree(b_inst, true)
		return root_n

	var oak_m: Material = pbr.mats["Mat_OakPlank"]
	var iron_m: Material = pbr.mats["Mat_DarkIron"]
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.30
	cyl.bottom_radius = 0.26
	cyl.height = 0.92
	cyl.radial_segments = 14
	body.mesh = cyl
	body.position = Vector3(0.0, 0.46, 0.0)
	body.material_override = oak_m
	root_n.add_child(body)
	return root_n

func _make_oil_cauldron() -> Node3D:
	var root_n := Node3D.new()
	root_n.name = "BoilingOilCauldron"
	var oil_ps := load("res://assets/models/props/oil_cauldron_hero.glb") as PackedScene
	if oil_ps:
		var c_inst := oil_ps.instantiate() as Node3D
		c_inst.name = "HeroOilCauldron"
		root_n.add_child(c_inst)
		pbr.apply_to_tree(c_inst, true)
	else:
		var iron_m: Material = pbr.mats["Mat_DarkIron"]
		var pot := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.36
		pc.bottom_radius = 0.28
		pc.height = 0.58
		pc.radial_segments = 16
		pot.mesh = pc
		pot.position = Vector3(0.0, 0.34, 0.0)
		pot.material_override = iron_m
		root_n.add_child(pot)

	# Glowing bubbling boiling-oil surface nested cleanly inside the suspended cauldron rim!
	var oil := MeshInstance3D.new()
	var om := CylinderMesh.new()
	om.top_radius = 0.195
	om.bottom_radius = 0.195
	om.height = 0.032
	om.radial_segments = 14
	oil.mesh = om
	oil.position = Vector3(0.0, 0.69, 0.0)
	_oil_surface_mat = StandardMaterial3D.new()
	_oil_surface_mat.albedo_color = Color(0.14, 0.04, 0.01)
	_oil_surface_mat.emission_enabled = true
	_oil_surface_mat.emission = Color(0.95, 0.30, 0.02)
	_oil_surface_mat.emission_energy_multiplier = 0.85
	_oil_surface_mat.roughness = 0.22
	oil.material_override = _oil_surface_mat
	root_n.add_child(oil)
	return root_n

func _make_medkit_station() -> Node3D:
	var root_n := Node3D.new()
	root_n.name = "FieldMedkitStation"
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.scale = Vector3(1.42, 1.0, 1.42)
	ring.position = Vector3(0.0, 0.05, 0.0)
	ring.material_override = _medkit_ring_mat
	root_n.add_child(ring)

	var chest_ps := load("res://assets/models/props/medkit_chest_hero.glb") as PackedScene
	if chest_ps:
		var chest := chest_ps.instantiate() as Node3D
		chest.name = "HeroMedkitChest"
		root_n.add_child(chest)
		pbr.apply_to_tree(chest, true)
		return root_n

	var crate := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.54, 0.28, 0.38)
	crate.mesh = bm
	crate.position = Vector3(0.0, 0.16, 0.0)
	crate.material_override = pbr.mats["Mat_Linen"]
	root_n.add_child(crate)
	return root_n

func clear_drops() -> void:
	for d in drops:
		var nd := d["node"] as Node3D
		if is_instance_valid(nd):
			BenchmarkSoldier.detach_materials(nd)
			nd.queue_free()
	drops.clear()
	for f in facilities:
		if String(f["kind"]) == "medkit":
			f["cooldown"] = 0.0
			var mn := f["node"] as Node3D
			if is_instance_valid(mn):
				mn.visible = true

func spawn_drop_from_unit(unit: SiegeUnit, guaranteed := false) -> Dictionary:
	if unit == null:
		return {}
	var is_elite := (unit.role == "boss" or unit.skin_key == "captain" or unit.gate_breacher)
	if not guaranteed and not is_elite and randf() > 0.44:
		return {}

	var kind := "rations"
	var roll := randf()
	if unit.role == "boss":
		kind = "sword_raider"
	elif unit.role == "archer":
		kind = "bow_war" if roll < 0.48 else "quiver"
	elif is_elite:
		kind = "sword_heavy" if roll < 0.45 else ("shield_iron" if roll < 0.78 else "rations")
	else:
		if roll < 0.24:
			kind = "sword_heavy"
		elif roll < 0.48:
			kind = "shield_iron"
		elif roll < 0.76:
			kind = "rations"
		else:
			kind = "quiver"

	return spawn_drop(kind, unit.global_position)

func spawn_drop(kind: String, raw_pos: Vector3) -> Dictionary:
	if drops.size() >= MAX_DROPS:
		var old: Dictionary = drops.pop_front()
		var ond := old["node"] as Node3D
		if is_instance_valid(ond):
			BenchmarkSoldier.detach_materials(ond)
			ond.queue_free()

	var gx := clampf(raw_pos.x, -34.0, 34.0)
	var gz := clampf(raw_pos.z, -21.0, 38.0)
	var gy := WorldNavigation.sample_ground_y(get_world_3d(), gx, gz, raw_pos.y + 1.6, raw_pos.y)
	var ground_pos := Vector3(gx, gy, gz)

	var nd := Node3D.new()
	nd.position = ground_pos
	add_child(nd)

	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = _ring_mat
	ring.position = Vector3(0.0, 0.05, 0.0)
	nd.add_child(ring)

	var prop := Node3D.new()
	prop.position = Vector3(0.0, 0.34, 0.0)
	nd.add_child(prop)

	var title := ""
	var desc := ""
	match kind:
		"sword_raider":
			title = GameSettings.t("百夫长破甲重剑", "Centurion Warblade")
			desc = GameSettings.t("轻斩64 / 重劈108", "Light 64 / Heavy 108")
			var sw := NordWeapons.build_nord_sword(false)
			sw.scale = Vector3.ONE * 1.12
			sw.rotation = Vector3(0.45, 0.0, 0.65)
			prop.add_child(sw)
		"sword_heavy":
			title = GameSettings.t("精钢长战剑", "Tempered Longsword")
			desc = GameSettings.t("轻斩56 / 重劈94", "Light 56 / Heavy 94")
			var sw2 := NordWeapons.build_nord_sword(false)
			sw2.rotation = Vector3(0.45, 0.0, 0.65)
			prop.add_child(sw2)
		"shield_iron":
			title = GameSettings.t("铁边重圆盾", "Iron-Rim Round Shield")
			desc = GameSettings.t("满耐久 320 护盾", "320 Full Durability")
			var sh := NordWeapons.build_nord_shield(pbr, false)
			sh.scale = Vector3.ONE * 0.72
			sh.rotation = Vector3(0.55, 0.0, 0.0)
			prop.add_child(sh)
		"bow_war":
			title = GameSettings.t("猎手复合长弓", "Hunter's Warbow")
			desc = GameSettings.t("拉弓+28% / 箭伤+18 / +12箭", "+28% Draw / +18 Dmg / +12 Arrows")
			var b := SoldierBow.new()
			b.build(pbr, false)
			b.scale = Vector3.ONE * 0.75
			b.rotation = Vector3(0.0, 0.0, 0.65)
			prop.add_child(b)
		"quiver":
			title = GameSettings.t("敌军箭袋", "Enemy Quiver")
			desc = GameSettings.t("补充 +12 支战箭", "Refill +12 Arrows")
			for k in range(4):
				var a := NordWeapons.ARROW_PS.instantiate() as Node3D
				NordWeapons.style_nord_arrow(a, pbr, false, false)
				a.position = Vector3((float(k) - 1.5) * 0.04, 0.0, 0.0)
				a.rotation = Vector3(0.35, float(k) * 0.4, 0.2)
				prop.add_child(a)
		_:
			kind = "rations"
			title = GameSettings.t("战地干粮与绷带", "Field Rations & Bandage")
			desc = GameSettings.t("恢复 +75 生命 / +45 体力", "+75 HP / +45 Stamina")
			var pack := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.34, 0.20, 0.24)
			pack.mesh = bm
			pack.material_override = pbr.mats["Mat_Leather"]
			prop.add_child(pack)
			var cross_m := StandardMaterial3D.new()
			cross_m.albedo_color = Color(0.88, 0.20, 0.16)
			cross_m.emission_enabled = true
			cross_m.emission = Color(0.75, 0.14, 0.10)
			cross_m.emission_energy_multiplier = 0.8
			for sz in [Vector3(0.18, 0.02, 0.05), Vector3(0.05, 0.02, 0.18)]:
				var c := MeshInstance3D.new()
				var cm := BoxMesh.new()
				cm.size = sz
				c.mesh = cm
				c.position = Vector3(0.0, 0.11, 0.0)
				c.material_override = cross_m
				prop.add_child(c)

	var item := {
		"kind": kind,
		"title": title,
		"desc": desc,
		"pos": ground_pos + Vector3(0.0, 0.45, 0.0),
		"node": nd,
		"prop": prop,
		"age": 0.0,
	}
	drops.append(item)
	return item

func step(dt: float, oil_cd: float) -> void:
	_sim_t += dt
	if _oil_surface_mat:
		_oil_surface_mat.emission_energy_multiplier = (0.95 + 0.35 * sin(_sim_t * 7.0)) if oil_cd <= 0.05 else 0.18
	if _medkit_ring_mat:
		_medkit_ring_mat.emission_energy_multiplier = 1.65 + 0.55 * sin(_sim_t * 4.2)
	for f in facilities:
		if String(f["kind"]) == "medkit":
			var cd: float = float(f.get("cooldown", 0.0))
			if cd > 0.0:
				cd = maxf(0.0, cd - dt)
				f["cooldown"] = cd
				var mn := f["node"] as Node3D
				if is_instance_valid(mn):
					mn.visible = (cd <= 0.0)
	for i in range(drops.size() - 1, -1, -1):
		var d: Dictionary = drops[i]
		d["age"] = float(d["age"]) + dt
		var prop := d["prop"] as Node3D
		if is_instance_valid(prop):
			prop.rotation.y += dt * 1.65
			prop.position.y = 0.34 + 0.06 * sin(_sim_t * 3.2 + float(i))
		if float(d["age"]) > 55.0:
			var nd := d["node"] as Node3D
			if is_instance_valid(nd):
				BenchmarkSoldier.detach_materials(nd)
				nd.queue_free()
			drops.remove_at(i)

func check_downed_auto_revive(player: SiegePlayer, director: SiegeDirector) -> bool:
	if player == null or not player.downed or player.dead:
		return false
	var ppos := player.global_position
	# 1. Dropped enemy rations/medkit packs -> crawl within 1.85m for instant auto-revive!
	for idx in range(drops.size() - 1, -1, -1):
		var d: Dictionary = drops[idx]
		if String(d["kind"]) != "rations":
			continue
		var dp: Vector3 = d["pos"]
		if absf(dp.y - ppos.y) > 2.0:
			continue
		if Vector2(dp.x - ppos.x, dp.z - ppos.z).length() <= 1.85:
			var nd := d["node"] as Node3D
			if is_instance_valid(nd):
				BenchmarkSoldier.detach_materials(nd)
				nd.queue_free()
			drops.remove_at(idx)
			player.revive_from_downed(GameSettings.t("战地急救干粮包", "Field Medkit"), 0.72)
			if director:
				director.announce(GameSettings.t("🩹 爬抵战地血包！伤势稳定，立即自动复活重返战斗！", "Reached Field Medkit! Revived and back in action!"), 3.4)
			return true
	# 2. Permanent respawning battlement / courtyard Medkit Stations!
	for f in facilities:
		if String(f["kind"]) != "medkit" or float(f.get("cooldown", 0.0)) > 0.05:
			continue
		var fp: Vector3 = f["pos"]
		if absf(fp.y - ppos.y) > 2.0:
			continue
		if Vector2(fp.x - ppos.x, fp.z - ppos.z).length() <= 1.85:
			f["cooldown"] = 22.0
			var mn := f["node"] as Node3D
			if is_instance_valid(mn):
				mn.visible = false
			player.revive_from_downed(GameSettings.t("城墙急救血包", "Wall Medkit Station"), 0.75)
			if director:
				director.announce(GameSettings.t("🩹 爬抵急救血包！伤势稳定，立即自动复活重返战斗！", "Reached Medkit Station! Revived and back in the fight!"), 3.4)
			return true
	return false

func _find_best_target(player: SiegePlayer) -> Dictionary:
	if player == null or player.dead or player.downed:
		return {}
	var ppos := player.global_position + Vector3(0.0, 0.9, 0.0)
	var best_score := 999.0
	var best: Dictionary = {}

	for idx in range(drops.size()):
		var d: Dictionary = drops[idx]
		var dp: Vector3 = d["pos"]
		if absf(dp.y - ppos.y) > 2.2:
			continue
		var dist := Vector2(dp.x - ppos.x, dp.z - ppos.z).length()
		if dist <= INTERACT_RANGE and dist < best_score:
			best_score = dist
			best = {"type": "drop", "idx": idx, "data": d}

	for f in facilities:
		if String(f["kind"]) == "medkit" and float(f.get("cooldown", 0.0)) > 0.05:
			continue
		var fp: Vector3 = f["pos"]
		if absf(fp.y - ppos.y) > 2.2:
			continue
		var dist := Vector2(fp.x - ppos.x, fp.z - ppos.z).length()
		if dist <= INTERACT_RANGE and (dist + 0.25) < best_score:
			best_score = dist + 0.25
			best = {"type": "facility", "data": f}

	return best

func get_prompt(player: SiegePlayer, director: SiegeDirector) -> String:
	if player == null or player.dead:
		return ""
	# Yield screen center cleanly during active sword swings, shield blocking, or bow aiming!
	if player.combat_action.is_attack_active() or player.soldier.raising_shield or player.bow_action.is_drawing():
		return ""
	var t := _find_best_target(player)
	if t.is_empty():
		return ""
	# Also suppress non-urgent loot/facility banners when an enemy is right in melee reach!
	var enemy_close := false
	if director:
		var ppos := player.global_position
		for u in director.units:
			if not u.dead and u.team == "attacker" and absf(u.global_position.y - ppos.y) < 2.2:
				if Vector2(u.global_position.x - ppos.x, u.global_position.z - ppos.z).length() < 2.35:
					enemy_close = true
					break
	if String(t["type"]) == "drop":
		if enemy_close:
			return ""
		var d: Dictionary = t["data"]
		var verb := GameSettings.t("拾取", "Pick up") if String(d["kind"]) in ["rations", "quiver"] else GameSettings.t("更换", "Equip")
		return GameSettings.t("[E] %s %s（%s）", "[E] %s %s (%s)") % [verb, String(d["title"]), String(d["desc"])]
	var f: Dictionary = t["data"]
	if String(f["kind"]) == "barrel":
		if player.arrows_left >= player.max_arrows:
			return ""
		if enemy_close and player.arrows_left > 2:
			return ""
		var b_name := GameSettings.t("内城箭桶", "Keep Arrow Barrel") if (f["pos"] as Vector3).y < 3.0 else GameSettings.t("城墙箭桶", "Wall Arrow Barrel")
		return GameSettings.t("[E] %s · 补满箭袋 (%d/%d)", "[E] %s · Refill Quiver (%d/%d)") % [b_name, player.arrows_left, player.max_arrows]
	if String(f["kind"]) == "oil_cauldron":
		if enemy_close:
			return ""
		if director.oil_cd > 0.05:
			return ""
		return GameSettings.t("[E] 倾倒滚油大锅 · 火瀑焚烧中路云梯", "[E] Pour Boiling Oil · Burn Center Siege Ramp")
	if String(f["kind"]) == "medkit":
		if float(f.get("cooldown", 0.0)) > 0.05 or player.hp >= player.max_hp - 1.0:
			return ""
		if enemy_close and player.hp > player.max_hp * 0.45:
			return ""
		return GameSettings.t("[E] 使用城墙急救血包（恢复 +95 生命 / 重伤时爬近自动复活）", "[E] Use Medkit Station (+95 HP / Auto-Revive when downed)")
	return ""

func try_interact(player: SiegePlayer, director: SiegeDirector) -> Dictionary:
	var t := _find_best_target(player)
	if t.is_empty():
		return {"ok": false}
	if String(t["type"]) == "drop":
		var idx: int = int(t["idx"])
		var d: Dictionary = drops[idx]
		var kind := String(d["kind"])
		var msg := ""
		match kind:
			"sword_raider":
				player.equip_sword(GameSettings.t("百夫长破甲重剑", "Centurion Warblade"), 64.0, 108.0)
				msg = GameSettings.t("⚔ 换装【百夫长破甲重剑】！（轻斩64 / 重劈108）", "Equipped Centurion Warblade! (Light 64 / Heavy 108)")
			"sword_heavy":
				player.equip_sword(GameSettings.t("精钢长战剑", "Tempered Longsword"), 56.0, 94.0)
				msg = GameSettings.t("⚔ 换装【精钢长战剑】！（轻斩56 / 重劈94）", "Equipped Tempered Longsword! (Light 56 / Heavy 94)")
			"shield_iron":
				player.equip_shield(GameSettings.t("铁边重圆盾", "Iron-Rim Round Shield"), 320.0)
				msg = GameSettings.t("🛡 换装完好【铁边重圆盾】！（耐久 320/320）", "Equipped Iron-Rim Round Shield! (320/320 Durability)")
			"bow_war":
				player.equip_bow(GameSettings.t("猎手复合长弓", "Hunter's Warbow"), 18.0, 1.85, 12)
				msg = GameSettings.t("🏹 换装【猎手复合长弓】！（拉弓+28% / 伤害+18 / 箭袋%d）", "Equipped Hunter's Warbow! (+28%% Draw / +18 Dmg / Quiver %d)") % player.arrows_left
			"quiver":
				var got := player.refill_arrows(12)
				msg = GameSettings.t("🏹 拾取敌军箭袋 +%d 支箭（当前 %d/%d）", "Looted Enemy Quiver +%d arrows (%d/%d)") % [got, player.arrows_left, player.max_arrows]
			_:
				player.heal_rations(75.0, 45.0)
				msg = GameSettings.t("🍞 使用战地干粮与绷带：生命 %d/%d，体力充沛！", "Used Field Rations: HP %d/%d, Stamina restored!") % [int(player.hp), int(player.max_hp)]
		var nd := d["node"] as Node3D
		if is_instance_valid(nd):
			BenchmarkSoldier.detach_materials(nd)
			nd.queue_free()
		drops.remove_at(idx)
		director.announce(msg, 3.0)
		return {"ok": true, "kind": kind, "msg": msg}

	var f: Dictionary = t["data"]
	if String(f["kind"]) == "barrel":
		var added := player.refill_arrows(player.max_arrows)
		var bmsg := (GameSettings.t("🏹 已从箭桶补满箭袋（%d/%d）！", "Refilled quiver from barrel (%d/%d)!") if added > 0 else GameSettings.t("🏹 箭袋已满（%d/%d）！", "Quiver already full (%d/%d)!")) % [player.arrows_left, player.max_arrows]
		director.announce(bmsg, 2.4)
		return {"ok": true, "kind": "barrel", "msg": bmsg}
	if String(f["kind"]) == "oil_cauldron":
		var poured := director.trigger_boiling_oil()
		return {"ok": poured, "kind": "oil_cauldron"}
	if String(f["kind"]) == "medkit":
		if float(f.get("cooldown", 0.0)) > 0.05:
			return {"ok": false}
		f["cooldown"] = 22.0
		var mn := f["node"] as Node3D
		if is_instance_valid(mn):
			mn.visible = false
		player.heal_rations(95.0, 55.0)
		var mmsg := GameSettings.t("🩹 使用急救血包：生命 %d/%d，体力恢复！", "Used Medkit Station: HP %d/%d, Stamina restored!") % [int(player.hp), int(player.max_hp)]
		director.announce(mmsg, 2.8)
		return {"ok": true, "kind": "medkit", "msg": mmsg}
	return {"ok": false}

func _exit_tree() -> void:
	clear_drops()
	BenchmarkSoldier.detach_materials(self)
