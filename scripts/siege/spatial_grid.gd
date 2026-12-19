extends RefCounted
class_name SiegeSpatialGrid

## Lightweight 2D Uniform Spatial Hash Grid (4.0m cells) for 48-120+ Warrior Sieges.
## Rebuilt O(N) once per physics tick (<0.04ms for 100 units) to eliminate O(N^2)
## unit separation, O(N^2) nearest-enemy scans, and O(A*N) arrow-unit tests!

const CELL_SIZE := 4.0
const INV_CELL := 0.25 # 1.0 / 4.0

# Maps packed int cell key -> Array[SiegeUnit] (arrays cleared & recycled in-place!)
var _cells: Dictionary = {}
var _active_keys: Array[int] = []
var all_defenders: Array[SiegeUnit] = []
var all_attackers: Array[SiegeUnit] = []

static func _pack_key(cx: int, cz: int) -> int:
	return ((cx + 512) << 12) | (cz + 512)

func rebuild(units: Array) -> void:
	for k in _active_keys:
		(_cells[k] as Array).clear()
	_active_keys.clear()
	all_defenders.clear()
	all_attackers.clear()

	for u in units:
		if not is_instance_valid(u) or u.dead:
			continue
		if u.team == "defender":
			all_defenders.append(u)
		else:
			all_attackers.append(u)
		var p: Vector3 = u.global_position
		var cx := int(floor(p.x * INV_CELL))
		var cz := int(floor(p.z * INV_CELL))
		var key := _pack_key(cx, cz)
		var bucket: Array
		if _cells.has(key):
			bucket = _cells[key]
			if bucket.is_empty():
				_active_keys.append(key)
		else:
			bucket = []
			_cells[key] = bucket
			_active_keys.append(key)
		bucket.append(u)

func query_separation(self_u: SiegeUnit, my_p: Vector3, radius := 0.88) -> Vector2:
	var cx0 := int(floor((my_p.x - radius) * INV_CELL))
	var cx1 := int(floor((my_p.x + radius) * INV_CELL))
	var cz0 := int(floor((my_p.z - radius) * INV_CELL))
	var cz1 := int(floor((my_p.z + radius) * INV_CELL))
	var r2 := radius * radius
	var sep := Vector2.ZERO
	var checked := 0
	for cx in range(cx0, cx1 + 1):
		for cz in range(cz0, cz1 + 1):
			var key := _pack_key(cx, cz)
			if not _cells.has(key):
				continue
			var bucket: Array = _cells[key]
			for other in bucket:
				if other == self_u or not is_instance_valid(other) or other.dead:
					continue
				var op: Vector3 = other.global_position
				var dx: float = my_p.x - op.x
				if absf(dx) > radius:
					continue
				var dz: float = my_p.z - op.z
				if absf(dz) > radius:
					continue
				if absf(op.y - my_p.y) > 1.8:
					continue
				var d2 := dx * dx + dz * dz
				if d2 > 0.0001 and d2 < r2:
					var dist := sqrt(d2)
					var inv := (radius - dist) / dist
					sep.x += dx * inv
					sep.y += dz * inv
					checked += 1
					if checked >= 10:
						return sep
	return sep

func find_nearest_enemy(my_team: String, my_p: Vector3, player: SiegePlayer, max_dist: float, max_dy: float):
	var best = null
	var best_d2 := max_dist * max_dist
	if my_team == "attacker" and player and not player.dead and not player.downed:
		var dp := player.global_position - my_p
		if absf(dp.y) <= max_dy:
			var d2 := dp.length_squared()
			if d2 < best_d2:
				best_d2 = d2
				best = player

	# For close/mid melee queries (<= 16m), scan spatial hash cells instead of entire army!
	if max_dist <= 16.5:
		var r_cells := int(ceil(max_dist * INV_CELL))
		var cx0 := int(floor(my_p.x * INV_CELL))
		var cz0 := int(floor(my_p.z * INV_CELL))
		for cx in range(cx0 - r_cells, cx0 + r_cells + 1):
			for cz in range(cz0 - r_cells, cz0 + r_cells + 1):
				var key := _pack_key(cx, cz)
				if not _cells.has(key):
					continue
				var bucket: Array = _cells[key]
				for u in bucket:
					if not is_instance_valid(u) or u.dead or u.team == my_team:
						continue
					var du: Vector3 = u.global_position - my_p
					if absf(du.y) > max_dy:
						continue
					var d2 := du.length_squared()
					if d2 < best_d2:
						best_d2 = d2
						best = u
		return best

	# For long-range archers (> 16.5m), scan ONLY the pre-filtered opposite-team living array!
	var foe_list: Array[SiegeUnit] = all_attackers if my_team == "defender" else all_defenders
	for u in foe_list:
		var du: Vector3 = u.global_position - my_p
		if absf(du.y) > max_dy:
			continue
		var d2 := du.length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best = u
	return best

func query_segment_candidates(a: Vector3, b: Vector3, pad := 1.25, out: Array = []) -> Array:
	out.clear()
	var min_x := minf(a.x, b.x) - pad
	var max_x := maxf(a.x, b.x) + pad
	var min_z := minf(a.z, b.z) - pad
	var max_z := maxf(a.z, b.z) + pad
	var cx0 := int(floor(min_x * INV_CELL))
	var cx1 := int(floor(max_x * INV_CELL))
	var cz0 := int(floor(min_z * INV_CELL))
	var cz1 := int(floor(max_z * INV_CELL))
	for cx in range(cx0, cx1 + 1):
		for cz in range(cz0, cz1 + 1):
			var key := _pack_key(cx, cz)
			if not _cells.has(key):
				continue
			var bucket: Array = _cells[key]
			for u in bucket:
				out.append(u)
	return out
