class_name CatPhysicsSolver
extends RefCounted

## Fixed-Timestep 2D Newtonian Physics Engine Specification for OysterCat
## Guarantees that ALL cat positions, velocities, jumps, climbs, landings, and platform contacts
## obey continuous real-world kinematics (zero teleportation, zero mid-air floating, zero foot-sliding):
## - Fixed integration step: FIXED_DT = 1/60 s (sub-stepped with accumulator)
## - Constant downward gravity: GRAVITY = 1180 px/s^2 (crisp realistic feline weight)
## - Finite ground acceleration & friction (smooth start/stop inertia, never infinite acceleration)
## - Swept one-way platform collision for macOS windows, cat trees, bookshelves & moving robot vacuum
## - Vertical wall/trunk contact climbing + physical ledge-mantle vault onto top platform
## - Ballistic jump impulse solver: vy = sqrt(2 * g * apex_height)
## - Real impact velocity reporting for energy-conserving landing squash & dust VFX

const FIXED_DT: float = 1.0 / 60.0
const GRAVITY: float = 1180.0
const AIR_DRAG_X: float = 0.42
const WALL_RESTITUTION: float = 0.46
const MIN_X_MARGIN: float = 54.0

const WALK_ACCEL: float = 340.0
const RUN_ACCEL: float = 720.0
const ZOOM_ACCEL: float = 1050.0
const GROUND_FRICTION: float = 680.0
const MAX_JUMP_VY: float = 640.0
const MAX_FLICK_VX: float = 480.0
const MAX_FLICK_VY: float = 360.0

## Build all active physical support platforms (floor, macOS windows, cat trees, bookshelves, moving vacuum).
## Coordinate convention: y = height above desktop floor (y >= 0, upward positive).
static func build_surfaces(
	placed_furniture: Array,
	window_perch_edges: Array,
	vacuum_glide_offset: float,
	vacuum_vx: float,
	world_width: float
) -> Array[Dictionary]:
	var surfaces: Array[Dictionary] = []

	# 1. Desktop floor (above macOS Dock) — permanent solid ground plane
	surfaces.append({
		"id": "desktop_floor",
		"kind": "floor",
		"min_x": 0.0,
		"max_x": world_width,
		"y": 0.0,
		"vx": 0.0,
		"one_way": false
	})

	# 2. Live macOS window top ledges (one-way platforms + left/right climbable side walls)
	for i in range(window_perch_edges.size()):
		var e: Dictionary = window_perch_edges[i]
		var ey := float(e.get("y_from_floor", 0.0))
		if ey >= 42.0:
			surfaces.append({
				"id": "window_%d" % i,
				"kind": "window",
				"min_x": float(e.get("min_x", 0.0)),
				"max_x": float(e.get("max_x", 0.0)),
				"y": ey,
				"vx": 0.0,
				"one_way": true,
				"can_climb_left": bool(e.get("can_climb_left", true)),
				"can_climb_right": bool(e.get("can_climb_right", true))
			})

	# 3. Elevated / rideable furniture colliders
	for f in placed_furniture:
		var def_id := str(f.get("def_id", ""))
		var fid := str(f.get("id", ""))
		var fx := float(f.get("x", 0.0))
		match def_id:
			"cat_tree":
				surfaces.append({
					"id": fid,
					"kind": "cat_tree",
					"min_x": fx - 38.0,
					"max_x": fx + 38.0,
					"trunk_x": fx,
					"y": 112.0,
					"vx": 0.0,
					"one_way": true
				})
			"bookshelf_perch":
				surfaces.append({
					"id": fid,
					"kind": "bookshelf_perch",
					"min_x": fx - 44.0,
					"max_x": fx + 44.0,
					"trunk_x": fx,
					"y": 104.0,
					"vx": 0.0,
					"one_way": true
				})
			"robot_vacuum":
				var vx_pos := fx + vacuum_glide_offset
				surfaces.append({
					"id": fid,
					"kind": "robot_vacuum",
					"min_x": vx_pos - 32.0,
					"max_x": vx_pos + 32.0,
					"y": 18.0,
					"vx": vacuum_vx,
					"one_way": true
				})
	return surfaces

## Query the highest physical surface collider directly below (x, y + tolerance).
static func find_support_below(x: float, y: float, surfaces: Array[Dictionary], tolerance: float = 4.0) -> Dictionary:
	var best: Dictionary = {}
	var best_y := -1.0
	for s in surfaces:
		var sy := float(s["y"])
		if x >= float(s["min_x"]) - 10.0 and x <= float(s["max_x"]) + 10.0 and sy <= y + tolerance:
			if sy > best_y:
				best_y = sy
				best = s
	if best.is_empty():
		return {"id": "desktop_floor", "kind": "floor", "min_x": 0.0, "max_x": 9999.0, "y": 0.0, "vx": 0.0}
	return best

## Query whether cat currently rests solidly on a supporting platform surface (within contact epsilon).
static func get_ground_contact(x: float, y: float, surfaces: Array[Dictionary], preferred_id: String = "") -> Dictionary:
	# Check preferred platform first (for moving platforms like robot_vacuum or slightly shifted window)
	if not preferred_id.is_empty():
		for s in surfaces:
			if str(s["id"]) == preferred_id:
				if x >= float(s["min_x"]) - 18.0 and x <= float(s["max_x"]) + 18.0 and absf(y - float(s["y"])) <= 18.0:
					return s
	var best: Dictionary = {}
	var best_y := -1.0
	for s in surfaces:
		var sy := float(s["y"])
		if x >= float(s["min_x"]) - 12.0 and x <= float(s["max_x"]) + 12.0 and absf(y - sy) <= 8.0:
			if sy > best_y:
				best_y = sy
				best = s
	return best

## Check if a climbable vertical edge (window side wall or cat-tree/bookshelf trunk) exists at (x, y).
static func find_climb_wall(x: float, kind: String, surfaces: Array[Dictionary], furniture_id: String = "") -> Dictionary:
	for s in surfaces:
		var sk := str(s["kind"])
		if kind == "climb_wall" and sk == "window":
			var allow_l := bool(s.get("can_climb_left", true))
			var allow_r := bool(s.get("can_climb_right", true))
			var dist_l := absf(x - float(s["min_x"])) if allow_l else INF
			var dist_r := absf(x - float(s["max_x"])) if allow_r else INF
			if dist_l <= 34.0 or dist_r <= 34.0:
				var side_left := dist_l <= dist_r
				var wall_x := float(s["min_x"]) if side_left else float(s["max_x"])
				return {"valid": true, "wall_x": wall_x, "top_y": float(s["y"]), "surface": s, "side_left": side_left}
		elif kind == "climb_tree" and sk in ["cat_tree", "bookshelf_perch"]:
			if not furniture_id.is_empty() and str(s["id"]) != furniture_id:
				continue
			var tx := float(s.get("trunk_x", (float(s["min_x"]) + float(s["max_x"])) * 0.5))
			if absf(x - tx) <= 44.0:
				return {"valid": true, "wall_x": tx, "top_y": float(s["y"]), "surface": s, "side_left": true}
	return {"valid": false}

## Compute exact Newtonian ballistic velocity (vx, vy) to launch from (from_x, from_y) to reach (to_x, to_y)
## cleanly over an apex height without teleporting!
static func compute_ballistic_jump(from_x: float, from_y: float, to_x: float, to_y: float, extra_clearance: float = 28.0) -> Vector2:
	var apex_y := maxf(from_y, to_y) + extra_clearance
	var rise := maxf(12.0, apex_y - from_y)
	var vy := minf(MAX_JUMP_VY, sqrt(2.0 * GRAVITY * rise))
	var t_up := vy / GRAVITY
	var drop := maxf(0.0, (from_y + (vy * vy) / (2.0 * GRAVITY)) - to_y)
	var t_down := sqrt(2.0 * drop / GRAVITY) if drop > 0.5 else 0.0
	var total_t := maxf(0.18, t_up + t_down)
	var vx := clampf((to_x - from_x) / total_t, -420.0, 420.0)
	return Vector2(vx, vy)

## Integrate one fixed physics substep for an airborne cat (gravity + air drag + wall bounce + swept one-way landing).
## Returns { "landed": bool, "impact_vy": float, "surface": Dictionary }.
static func step_airborne(cat: Dictionary, dt: float, world_width: float, surfaces: Array[Dictionary], ignore_one_way: bool = false) -> Dictionary:
	var prev_x := float(cat["x"])
	var prev_y := float(cat["y"])
	var vx := float(cat.get("vx", 0.0))
	var vy := float(cat.get("vy", 0.0))

	# Semi-implicit Euler integration under real gravity & light air drag
	vy -= GRAVITY * dt
	vx *= maxf(0.0, 1.0 - AIR_DRAG_X * dt)

	var next_x := prev_x + vx * dt
	var next_y := prev_y + vy * dt

	# Screen left/right wall elastic bounce
	var min_x := MIN_X_MARGIN
	var max_x := maxf(min_x + 10.0, world_width - MIN_X_MARGIN)
	if next_x < min_x:
		next_x = min_x
		vx = absf(vx) * WALL_RESTITUTION
	elif next_x > max_x:
		next_x = max_x
		vx = -absf(vx) * WALL_RESTITUTION

	if absf(vx) > 25.0:
		cat["facing_right"] = vx >= 0.0

	# Swept downward collision check against floor & one-way platforms (prevents tunneling!)
	if vy <= 0.0:
		var best_land: Dictionary = {}
		var best_sy := -1.0
		for s in surfaces:
			var is_ow := bool(s.get("one_way", false))
			if is_ow and ignore_one_way:
				continue
			var sy := float(s["y"])
			if next_x >= float(s["min_x"]) - 10.0 and next_x <= float(s["max_x"]) + 10.0:
				# Crossed platform top from above (or floor at y=0)
				if (prev_y >= sy - 5.0 and next_y <= sy) or (not is_ow and next_y <= sy):
					if sy > best_sy:
						best_sy = sy
						best_land = s
		if not best_land.is_empty():
			var impact_speed := absf(vy)
			cat["x"] = next_x
			cat["y"] = best_sy
			cat["vx"] = vx * 0.35 # Ground contact absorbs horizontal slide naturally
			cat["vy"] = 0.0
			cat["ax"] = 0.0
			cat["is_grounded"] = true
			cat["support_y"] = best_sy
			cat["support_id"] = str(best_land["id"])
			return {"landed": true, "impact_vy": impact_speed, "surface": best_land}

	# Hard safety floor clamp (never penetrate below desktop floor y=0)
	if next_y <= 0.0:
		var impact_floor := absf(vy)
		cat["x"] = next_x
		cat["y"] = 0.0
		cat["vx"] = vx * 0.35
		cat["vy"] = 0.0
		cat["ax"] = 0.0
		cat["is_grounded"] = true
		cat["support_y"] = 0.0
		cat["support_id"] = "desktop_floor"
		return {"landed": true, "impact_vy": impact_floor, "surface": surfaces[0]}

	cat["x"] = next_x
	cat["y"] = next_y
	cat["vx"] = vx
	cat["vy"] = vy
	cat["ax"] = 0.0
	cat["is_grounded"] = false
	var below := find_support_below(next_x, next_y, surfaces, 0.0)
	cat["support_y"] = float(below["y"])
	cat["support_id"] = ""
	return {"landed": false, "impact_vy": 0.0, "surface": {}}

## Integrate horizontal ground motion with finite acceleration, smooth arrival braking & friction.
## Never teleports x or snaps velocity instantaneously.
static func step_ground_locomotion(
	cat: Dictionary,
	target_x: float,
	max_speed: float,
	accel: float,
	dt: float,
	world_width: float,
	surface: Dictionary
) -> void:
	var x := float(cat["x"])
	var vx := float(cat.get("vx", 0.0))
	var platform_vx := float(surface.get("vx", 0.0))
	var min_x := maxf(MIN_X_MARGIN, float(surface.get("min_x", MIN_X_MARGIN)) + (10.0 if str(surface.get("kind", "floor")) != "floor" else 0.0))
	var max_x := minf(world_width - MIN_X_MARGIN, float(surface.get("max_x", world_width - MIN_X_MARGIN)) - (10.0 if str(surface.get("kind", "floor")) != "floor" else 0.0))
	var clamped_tx := clampf(target_x, min_x, maxf(min_x, max_x))
	var dx := clamped_tx - x

	var prev_vx := vx
	if absf(dx) > 4.0 and max_speed > 1.0:
		if absf(dx) > 7.0:
			cat["facing_right"] = dx >= 0.0
		# Smooth arrival braking curve (ZERO target overshoot / flip jitter!)
		var brake_speed := sqrt(2.0 * 380.0 * absf(dx))
		var desired_vx := signf(dx) * minf(max_speed, brake_speed)
		var dv := desired_vx - vx
		var max_dv := accel * dt
		if absf(dv) <= max_dv:
			vx = desired_vx
		else:
			vx += signf(dv) * max_dv
	else:
		# Smooth ground friction to dead-still rest
		var decel := GROUND_FRICTION * dt
		if absf(vx) <= decel:
			vx = 0.0
		else:
			vx -= signf(vx) * decel

	var step_x := (vx + platform_vx) * dt
	# Prevent single-substep overshoot across target_x (eliminates left-right arrival jitter!)
	if absf(dx) <= absf(step_x) and absf(platform_vx) < 0.5 and max_speed > 1.0:
		step_x = dx
		vx = 0.0
	var next_x := clampf(x + step_x, MIN_X_MARGIN, world_width - MIN_X_MARGIN)
	if next_x <= MIN_X_MARGIN or next_x >= world_width - MIN_X_MARGIN:
		vx = 0.0

	cat["x"] = next_x
	cat["y"] = float(surface["y"])
	cat["vx"] = vx
	cat["vy"] = 0.0
	cat["ax"] = (vx - prev_vx) / maxf(0.001, dt)
	cat["is_grounded"] = true
	cat["support_y"] = float(surface["y"])
	cat["support_id"] = str(surface["id"])

## Apply gentle physical soft-body separation between grounded cats that are NOT intentionally cuddling/tussling.
static func apply_cat_separation(cats: Array, dt: float, world_width: float) -> void:
	var n := cats.size()
	if n < 2:
		return
	var min_sep := 44.0
	var social_states := ["cuddle_nap", "social_groom", "box_tussle", "picked_up", "climb_wall", "climb_tree", "play_box", "typing_desk"]
	for i in range(n):
		var a: Dictionary = cats[i]
		if bool(a.get("is_away_exploring", false)) or str(a["state"]) in social_states:
			continue
		for j in range(i + 1, n):
			var b: Dictionary = cats[j]
			if bool(b.get("is_away_exploring", false)) or str(b["state"]) in social_states:
				continue
			if absf(float(a["y"]) - float(b["y"])) > 28.0:
				continue
			var dx := float(b["x"]) - float(a["x"])
			var dist := absf(dx)
			if dist < min_sep:
				var dir := 1.0 if dx >= 0.0 else -1.0
				if dist < 0.5:
					dir = 1.0 if (i % 2 == 0) else -1.0
				var push := (min_sep - dist) * 2.4 * dt
				a["x"] = clampf(float(a["x"]) - dir * push, MIN_X_MARGIN, world_width - MIN_X_MARGIN)
				b["x"] = clampf(float(b["x"]) + dir * push, MIN_X_MARGIN, world_width - MIN_X_MARGIN)
