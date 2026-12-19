extends Node3D
class_name WorldNavigation

## Universal Map-Agnostic NavigationMesh Baker + Jolt Ground Raycaster (Route C Bedrock).
## Parses ANY scene's `"nav_world"` static Layer-1 physics colliders into a real Godot NavigationRegion3D
## so CharacterBody3D + NavigationAgent3D units navigate walls, stairs, ladders, doors, villages
## and dungeons with ZERO hardcoded coordinate tables!

const NAV_GROUP: StringName = &"nav_world"

var nav_region: NavigationRegion3D
var nav_mesh: NavigationMesh
var _pending_mesh: NavigationMesh
var _baking_aabb: AABB = AABB(Vector3(-42.0, -2.0, -25.0), Vector3(84.0, 24.0, 74.0))
var is_baking: bool = false
var _rebake_queued: bool = false
var last_bake_ms: float = 0.0
var map_ready: bool = false

func _make_nav_mesh() -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_EXPLICIT
	nm.geometry_source_group_name = NAV_GROUP
	# Exact multiples of Godot default map cell_size/cell_height (0.25m) -> 0 warnings & crisp ladder/stair nav!
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_height = 1.75
	nm.agent_radius = 0.50
	nm.agent_max_climb = 0.50
	nm.agent_max_slope = 50.0 # Supports 42-45 deg medieval siege ladders, stairs & watchtower ramps!
	nm.filter_baking_aabb = _baking_aabb
	return nm

func setup_and_bake(bounds := AABB()) -> void:
	if bounds.size == Vector3.ZERO:
		if GameSettings.is_dual_front():
			_baking_aabb = AABB(Vector3(-42.0, -2.0, -72.0), Vector3(84.0, 24.0, 121.0))
		else:
			_baking_aabb = AABB(Vector3(-42.0, -2.0, -25.0), Vector3(84.0, 24.0, 74.0))
	else:
		_baking_aabb = bounds
	if nav_region == null:
		nav_region = NavigationRegion3D.new()
		nav_region.name = "WorldNavRegion"
		nav_region.navigation_layers = 1
		add_child(nav_region)
	bake_sync()

func bake_sync() -> void:
	if not nav_region or not is_inside_tree():
		return
	var t0 := Time.get_ticks_usec()
	var nm := _make_nav_mesh()
	var src_data := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src_data, nav_region)
	NavigationServer3D.bake_from_source_geometry_data(nm, src_data)
	nav_mesh = nm
	nav_region.navigation_mesh = nm
	last_bake_ms = (Time.get_ticks_usec() - t0) * 0.001
	map_ready = true

func rebake_async() -> void:
	# Non-blocking background NavMesh rebuild into a fresh NavigationMesh (zero read/write race!).
	if not nav_region or not is_inside_tree():
		return
	if is_baking:
		_rebake_queued = true
		return
	is_baking = true
	_rebake_queued = false
	_pending_mesh = _make_nav_mesh()
	var src_data := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(_pending_mesh, src_data, nav_region)
	NavigationServer3D.bake_from_source_geometry_data_async(_pending_mesh, src_data, _on_async_bake_done)

func _on_async_bake_done() -> void:
	is_baking = false
	if is_instance_valid(nav_region) and _pending_mesh:
		nav_mesh = _pending_mesh
		_pending_mesh = null
		nav_region.navigation_mesh = nav_mesh
		map_ready = true
	if _rebake_queued:
		rebake_async()

func get_map_rid() -> RID:
	if not is_inside_tree() or get_world_3d() == null:
		return RID()
	return get_world_3d().navigation_map

func get_map_iteration() -> int:
	var nmap := get_map_rid()
	if not nmap.is_valid():
		return 0
	return NavigationServer3D.map_get_iteration_id(nmap)

func wait_for_sync(prev_iter: int = -1, max_frames: int = 20) -> int:
	var target := prev_iter if prev_iter >= 0 else get_map_iteration()
	var tree := get_tree()
	if tree == null:
		return get_map_iteration()
	for _i in range(max_frames):
		await tree.physics_frame
		var cur := get_map_iteration()
		if cur > target and cur >= 2:
			return cur
	return get_map_iteration()

static func sample_ground_y(world_3d: World3D, x: float, z: float, from_y := 22.0, fallback_y := 0.0) -> float:
	if world_3d == null:
		return fallback_y
	var space := world_3d.direct_space_state
	if space == null:
		return fallback_y
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -12.0, z), 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return (hit["position"] as Vector3).y
	return fallback_y

static func raycast_world(world_3d: World3D, from_pt: Vector3, to_pt: Vector3) -> Dictionary:
	if world_3d == null:
		return {}
	var space := world_3d.direct_space_state
	if space == null:
		return {}
	var q := PhysicsRayQueryParameters3D.create(from_pt, to_pt, 1)
	return space.intersect_ray(q)
