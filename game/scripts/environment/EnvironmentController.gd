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

const PAW_CONTACT_BOTTOM_OFFSET_PX := 0.15 # Keeps near paw-pad bottom flush (error <= 0.6px) inside Dock top edge!

var world_size: Vector2 = Vector2(1440, 820)
var floor_y: float = 819.0
var dock_contact_y: float = 819.5
var surfaces: Array[Dictionary] = []
var placed_furniture_cache: Array = []
var sunlight_zone: Dictionary = {
	"valid": false,
	"x": -1.0,
	"width": 168.0,
	"height": 24.0,
	"intensity": 0.0,
	"color_temp": "neutral",
	"reachable": false,
	"occluded": false
}

## Computes exact Dock floor Y using the cat's near-paw pad contact anchor (eliminates floating/sinking!).
static func compute_paw_floor_y(usable_height: float, lifecycle_scale: float = 1.0) -> float:
	# Near stance paws rest at local y = -2.0 with pad thickness ~2.4px * 0.72 = 1.73px -> bottom at -0.27px local.
	# Adjusting by PAW_CONTACT_BOTTOM_OFFSET_PX * scale places paw pads flush (error <= 0.5px) on the Dock edge!
	return usable_height - PAW_CONTACT_BOTTOM_OFFSET_PX * clampf(lifecycle_scale, 0.7, 1.5)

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
	dock_contact_y = compute_paw_floor_y(area_size.y, CatConfig.BASE_VISUAL_SCALE)
	placed_furniture_cache = placed_furniture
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

	var has_sun := sunspot_x > 65.0 and sunspot_x < area_size.x - 65.0
	var occluded := _is_sunspot_occluded(sunspot_x, placed_furniture) if has_sun else false
	var sun_reachable := has_sun and not occluded
	sunlight_zone = {
		"valid": has_sun,
		"surface_type": SurfaceType.SUNLIGHT,
		"x": sunspot_x,
		"y": 0.0,
		"width": 168.0,
		"height": 24.0,
		"intensity": (0.85 if day_period == "afternoon" else (0.70 if day_period == "morning" else 0.60)) if has_sun else 0.0,
		"color_temp": day_period,
		"occluded": occluded,
		"reachable": sun_reachable
	}

static func _is_sunspot_occluded(sun_x: float, placed_furniture: Array) -> bool:
	for f in placed_furniture:
		var def_id := str(f.get("def_id", ""))
		# Tall/solid obstacles directly covering the sunspot center block floor sunbathing
		if def_id in ["litter_box", "scratch_post", "fish_tank", "auto_feeder", "water_fountain"]:
			if absf(float(f.get("x", -999.0)) - sun_x) < 42.0:
				return true
	return false

## Returns reachable sunlight X for a cat (returns -1.0 if sunlight is invalid, occluded, or cat is locked off-floor).
func get_reachable_sunlight_x(cat_y: float = 0.0) -> float:
	if not is_sunlight_reachable() or cat_y > 14.0:
		return -1.0
	return float(sunlight_zone["x"])

## Computes alternating world-anchored 4-paw claw-hold targets along a vertical climb surface [LH, LF, RH, RF].
static func compute_climb_claw_holds(climb_phase: float, side_left: bool) -> Array[Vector2]:
	# Discrete rung-like vertical anchors along the window/tree edge (x ~ +14..+18 in cat facing-wall local space)
	var wall_x := 16.5 if side_left else 16.5
	var f_far := sin(climb_phase)
	var f_near := sin(climb_phase + PI)
	var h_far := sin(climb_phase + PI * 0.85)
	var h_near := sin(climb_phase + PI * 1.85)
	# Quantized hold bias: paws linger firmly planted on grip rungs during downward pull phase!
	var pull_lf := clampf(f_far * 1.15, -1.0, 1.0)
	var pull_rf := clampf(f_near * 1.15, -1.0, 1.0)
	var pull_lh := clampf(h_far * 1.15, -1.0, 1.0)
	var pull_rh := clampf(h_near * 1.15, -1.0, 1.0)
	return [
		Vector2(wall_x + 1.5, -12.0 + pull_lh * 7.2), # 0: LH (Far Hind claw hold)
		Vector2(wall_x + 3.0, -56.0 + pull_lf * 8.4), # 1: LF (Far Fore claw hold)
		Vector2(wall_x - 3.0, -9.0 + pull_rh * 7.2),  # 2: RH (Near Hind claw hold)
		Vector2(wall_x - 1.0, -54.0 + pull_rf * 8.4)  # 3: RF (Near Fore claw hold)
	]

## Evaluates how close a perched cat is to the left/right edge of its current elevated platform!
func evaluate_edge_proximity(x: float, y: float, support_id: String, facing_right: bool) -> Dictionary:
	var surf := CatPhysicsSolver.get_ground_contact(x, y, surfaces, support_id)
	if surf.is_empty() or str(surf.get("kind", "floor")) == "floor":
		return {"near_edge": false, "edge_dist": 999.0, "edge_side": "none", "surface": surf}
	var min_x := float(surf["min_x"])
	var max_x := float(surf["max_x"])
	var dist_left := x - min_x
	var dist_right := max_x - x
	var forward_dist := dist_right if facing_right else dist_left
	var side := "right" if facing_right else "left"
	return {
		"near_edge": forward_dist < 28.0,
		"edge_dist": forward_dist,
		"edge_side": side,
		"safe_center_x": (min_x + max_x) * 0.5,
		"surface": surf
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
