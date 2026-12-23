class_name CatPhysicsWorld
extends Node2D

## Single-Authority Environment Surface Collider View (Code Review P0-3 Fix!)
## Authoritative cat motion is solved exclusively by deterministic CatPhysicsSolver (single source of truth!).
## This node maintains read-only StaticBody2D colliders (desktop floor above Dock, screen left/right walls,
## and dynamic one-way window/furniture platforms) for zero-alloc IK raycasts & debug collision visualization,
## with ZERO redundant/fake CharacterBody2D cat proxies writing duplicate positions.

var world_size: Vector2 = Vector2(1440, 820)
var floor_y: float = 798.0

var _bounds_body: StaticBody2D
var _floor_shape: CollisionShape2D
var _left_wall_shape: CollisionShape2D
var _right_wall_shape: CollisionShape2D
var _platform_bodies: Array[StaticBody2D] = []

func _ready() -> void:
	_build_world_bounds()

func _build_world_bounds() -> void:
	_bounds_body = StaticBody2D.new()
	_bounds_body.name = "DesktopBoundsStaticBody"
	_bounds_body.collision_layer = 1
	_bounds_body.collision_mask = 0
	add_child(_bounds_body)

	_floor_shape = CollisionShape2D.new()
	_floor_shape.shape = RectangleShape2D.new()
	_bounds_body.add_child(_floor_shape)

	_left_wall_shape = CollisionShape2D.new()
	_left_wall_shape.shape = RectangleShape2D.new()
	_bounds_body.add_child(_left_wall_shape)

	_right_wall_shape = CollisionShape2D.new()
	_right_wall_shape.shape = RectangleShape2D.new()
	_bounds_body.add_child(_right_wall_shape)

	sync_bounds(world_size, floor_y)

func sync_bounds(area: Vector2, new_floor_y: float) -> void:
	world_size = area
	floor_y = new_floor_y
	if _floor_shape == null:
		return
	var f_rect := _floor_shape.shape as RectangleShape2D
	f_rect.size = Vector2(area.x + 200.0, 64.0)
	_floor_shape.position = Vector2(area.x * 0.5, floor_y + 32.0)

	var lw_rect := _left_wall_shape.shape as RectangleShape2D
	lw_rect.size = Vector2(48.0, area.y + 400.0)
	_left_wall_shape.position = Vector2(6.0, area.y * 0.5)

	var rw_rect := _right_wall_shape.shape as RectangleShape2D
	rw_rect.size = Vector2(48.0, area.y + 400.0)
	_right_wall_shape.position = Vector2(area.x - 6.0, area.y * 0.5)

func _physics_process(_delta: float) -> void:
	if WindowController.is_shutting_down or GameManager.save_data.is_empty():
		return
	_sync_one_way_platforms()

func _sync_one_way_platforms() -> void:
	var surfaces: Array[Dictionary] = GameManager.active_physics_surfaces
	var elevated: Array[Dictionary] = []
	for s in surfaces:
		if str(s.get("kind", "floor")) != "floor":
			elevated.append(s)

	while _platform_bodies.size() < elevated.size():
		var sb := StaticBody2D.new()
		sb.collision_layer = 2
		sb.collision_mask = 0
		var cs := CollisionShape2D.new()
		var r := RectangleShape2D.new()
		r.size = Vector2(80.0, 12.0)
		cs.shape = r
		cs.one_way_collision = true
		cs.one_way_collision_margin = 6.0
		sb.add_child(cs)
		add_child(sb)
		_platform_bodies.append(sb)

	for i in range(_platform_bodies.size()):
		var sb: StaticBody2D = _platform_bodies[i]
		var cs := sb.get_child(0) as CollisionShape2D
		if i < elevated.size():
			var s: Dictionary = elevated[i]
			var w := maxf(24.0, float(s["max_x"]) - float(s["min_x"]))
			var cx := (float(s["min_x"]) + float(s["max_x"])) * 0.5
			var py := floor_y - float(s["y"]) + 6.0
			sb.position = Vector2(cx, py)
			(cs.shape as RectangleShape2D).size = Vector2(w, 12.0)
			cs.disabled = false
		else:
			cs.disabled = true

func is_single_authority_view() -> bool:
	return true

func get_active_platform_count() -> int:
	var cnt := 0
	for sb in _platform_bodies:
		var cs := sb.get_child(0) as CollisionShape2D
		if not cs.disabled:
			cnt += 1
	return cnt
