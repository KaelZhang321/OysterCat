class_name EnvironmentController
extends RefCounted

## Unified Desktop Environment Abstraction (Godot 4.8 Spec Section 11 & Code Review Architecture)
## Decouples platform-specific macOS window/Dock/sunlight queries from character AI, physics & rendering.

enum SurfaceType {
	DESKTOP,
	DOCK,
	WINDOW,
	WINDOW_FRAME,
	WALL,
	EDGE,
	SUNLIGHT
}

var world_size: Vector2 = Vector2(1440, 820)
var floor_y: float = 819.0
var surfaces: Array[Dictionary] = []
var sunlight_zone: Dictionary = {
	"valid": false,
	"x": -1.0,
	"width": 168.0,
	"height": 24.0,
	"intensity": 0.0,
	"color_temp": "neutral",
	"reachable": false
}

func update_environment(
	area_size: Vector2,
	new_floor_y: float,
	placed_furniture: Array,
	window_perch_edges: Array,
	vacuum_offset: float,
	vacuum_vx: float,
	sunspot_x: float,
	day_period: String = "afternoon"
) -> void:
	world_size = area_size
	floor_y = new_floor_y
	surfaces = CatPhysicsSolver.build_surfaces(
		placed_furniture,
		window_perch_edges,
		vacuum_offset,
		vacuum_vx,
		area_size.x
	)
	for s in surfaces:
		var k := str(s.get("kind", "floor"))
		match k:
			"floor":
				s["surface_type"] = SurfaceType.DOCK
				s["normal"] = Vector2.UP
				s["walkable"] = true
				s["climbable"] = false
			"window":
				s["surface_type"] = SurfaceType.WINDOW
				s["normal"] = Vector2.UP
				s["walkable"] = true
				s["climbable"] = bool(s.get("can_climb_left", true)) or bool(s.get("can_climb_right", true))
			_:
				s["surface_type"] = SurfaceType.DESKTOP
				s["normal"] = Vector2.UP
				s["walkable"] = true
				s["climbable"] = k in ["cat_tree", "bookshelf_perch"]

	var has_sun := sunspot_x > 60.0 and sunspot_x < area_size.x - 60.0
	sunlight_zone = {
		"valid": has_sun,
		"surface_type": SurfaceType.SUNLIGHT,
		"x": sunspot_x,
		"y": 0.0,
		"width": 168.0,
		"height": 24.0,
		"intensity": (0.85 if day_period == "afternoon" else (0.70 if day_period == "morning" else 0.60)) if has_sun else 0.0,
		"color_temp": day_period,
		"reachable": has_sun
	}

func get_surfaces() -> Array[Dictionary]:
	return surfaces

func get_sunlight_zone() -> Dictionary:
	return sunlight_zone

func is_sunlight_reachable() -> bool:
	return bool(sunlight_zone.get("valid", false)) and bool(sunlight_zone.get("reachable", false))

func get_climbable_windows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in surfaces:
		if int(s.get("surface_type", -1)) == SurfaceType.WINDOW and bool(s.get("climbable", false)):
			out.append(s)
	return out
