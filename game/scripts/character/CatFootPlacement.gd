class_name CatFootPlacement
extends RefCounted

## Godot 4.8 Sprint 2 World-Space 2D Vector2 Foot Placement, Anti-Slip Locking & Observable Micro-Replant System
## Locks grounded paws to their exact 2D world-space (X, Y) contact anchor during Stance phase so
## acceleration, braking, body bob, and speed changes produce <= 0.1px/frame slip, while smoothly planning
## velocity-compensated touchdown targets during Swing phase and observable 3-frame micro-replants on reach exceed!

var locked_world_pos: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var swing_start_world_pos: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var last_world_foot_pos: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var was_stance: Array[bool] = [true, true, true, true]
var _leg_initialized: Array[bool] = [false, false, false, false]

# Live quantitative 2D anti-slip & replant telemetry
var last_max_stance_slip_px: float = 0.0
var last_replant_count: int = 0
var _prev_stance_world_pos: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _prev_was_grounded: Array[bool] = [false, false, false, false]
var _replant_frames: Array[int] = [0, 0, 0, 0]

func reset() -> void:
	last_max_stance_slip_px = 0.0
	last_replant_count = 0
	for i in range(4):
		was_stance[i] = true
		_leg_initialized[i] = false
		_prev_was_grounded[i] = false
		_replant_frames[i] = 0
		locked_world_pos[i] = Vector2.ZERO
		swing_start_world_pos[i] = Vector2.ZERO
		last_world_foot_pos[i] = Vector2.ZERO
		_prev_stance_world_pos[i] = Vector2.ZERO

func begin_frame() -> void:
	last_max_stance_slip_px = 0.0
	last_replant_count = 0

## Evaluates 2D world-locked local foot position for leg `idx` ([0:LH, 1:LF, 2:RH, 3:RF]).
## Preserves existing call signature with optional `cat_world_y` final argument.
func evaluate_locked_foot(
	idx: int,
	raw_eval: Dictionary,
	hip_local: Vector2,
	cat_world_x: float,
	facing_sign: float,
	lifecycle_scale: float,
	phys_vx: float,
	walk_blend: float,
	max_reach_dx: float = 21.0,
	cat_world_y: float = 0.0
) -> Dictionary:
	assert(idx >= 0 and idx < 4)
	var sy := maxf(0.1, lifecycle_scale)
	var sx := (1.0 if facing_sign >= 0.0 else -1.0) * sy
	var raw_local: Vector2 = raw_eval["pos"]
	var raw_world := Vector2(cat_world_x + raw_local.x * sx, cat_world_y + raw_local.y * sy)
	var is_stance := bool(raw_eval.get("is_stance", false))
	var swing_u := float(raw_eval.get("swing_u", -1.0))

	if not _leg_initialized[idx]:
		locked_world_pos[idx] = raw_world
		swing_start_world_pos[idx] = raw_world
		last_world_foot_pos[idx] = raw_world
		_prev_stance_world_pos[idx] = raw_world
		was_stance[idx] = is_stance
		_prev_was_grounded[idx] = is_stance
		_leg_initialized[idx] = true

	var final_world := raw_world
	var reachable := true
	var target_error := 0.0
	var needs_replant := false
	var replant_reason := ""
	var frame_slip_px := 0.0
	var min_lx := hip_local.x - max_reach_dx
	var max_lx := hip_local.x + max_reach_dx

	if walk_blend <= 0.15:
		locked_world_pos[idx] = raw_world
		swing_start_world_pos[idx] = raw_world
		was_stance[idx] = true
		_prev_was_grounded[idx] = false
		_replant_frames[idx] = 0
	elif _replant_frames[idx] > 0:
		# Observable 3-frame micro-replant step instead of silently dragging a clamped paw
		_replant_frames[idx] -= 1
		var rp_u := 1.0 - float(_replant_frames[idx]) / 3.0
		var smooth_rp := rp_u * rp_u * (3.0 - 2.0 * rp_u)
		var rp_world := swing_start_world_pos[idx].lerp(raw_world, smooth_rp)
		var rp_lx := clampf((rp_world.x - cat_world_x) / sx, min_lx, max_lx)
		final_world = Vector2(cat_world_x + rp_lx * sx, raw_world.y - sin(rp_u * PI) * 3.2 * sy)
		locked_world_pos[idx] = final_world
		needs_replant = true
		replant_reason = "replanting"
		was_stance[idx] = (_replant_frames[idx] == 0)
		_prev_was_grounded[idx] = false
		if _replant_frames[idx] == 0:
			_prev_stance_world_pos[idx] = locked_world_pos[idx]
	elif is_stance:
		# Touchdown transition (Swing -> Stance): anchor strictly to landed 2D world paw (zero backward snap!)
		if not was_stance[idx]:
			var landed_lx := clampf((last_world_foot_pos[idx].x - cat_world_x) / sx, min_lx, max_lx)
			locked_world_pos[idx] = Vector2(cat_world_x + landed_lx * sx, raw_world.y)
			_prev_stance_world_pos[idx] = locked_world_pos[idx]
			_prev_was_grounded[idx] = true

		# Transform locked 2D world anchor back into cat-local coordinates (ZERO X & Y slip!)
		var candidate_local_x := (locked_world_pos[idx].x - cat_world_x) / sx
		if candidate_local_x < min_lx or candidate_local_x > max_lx:
			reachable = false
			var clamped_lx := clampf(candidate_local_x, min_lx, max_lx)
			target_error = absf(candidate_local_x - clamped_lx)
			needs_replant = true
			replant_reason = "reach_exceeded"
			last_replant_count += 1
			swing_start_world_pos[idx] = locked_world_pos[idx]
			_replant_frames[idx] = 3
			locked_world_pos[idx] = Vector2(cat_world_x + clamped_lx * sx, raw_world.y)
		final_world = locked_world_pos[idx]

		# Measure true 2D Euclidean world-space slip between consecutive grounded stance frames
		if _prev_was_grounded[idx]:
			frame_slip_px = final_world.distance_to(_prev_stance_world_pos[idx])
			last_max_stance_slip_px = maxf(last_max_stance_slip_px, frame_slip_px)
		_prev_stance_world_pos[idx] = final_world
		_prev_was_grounded[idx] = true
		was_stance[idx] = true
	else:
		# Liftoff transition (Stance -> Swing): capture exact 2D world takeoff anchor
		if was_stance[idx]:
			swing_start_world_pos[idx] = locked_world_pos[idx]
		was_stance[idx] = false
		_prev_was_grounded[idx] = false

		# Predict smooth touchdown target ahead in world space (compensated for current velocity!)
		var u := clampf(swing_u, 0.0, 1.0)
		var carry := u * u * (3.0 - 2.0 * u)
		var vel_lead := clampf(phys_vx * 0.018, -3.5, 3.5)
		var pred_world := raw_world + Vector2(vel_lead, 0.0)
		var lerped := swing_start_world_pos[idx].lerp(pred_world, carry)
		var final_lx := clampf((lerped.x - cat_world_x) / sx, min_lx, max_lx)
		final_world = Vector2(cat_world_x + final_lx * sx, raw_world.y)
		locked_world_pos[idx] = final_world

	last_world_foot_pos[idx] = final_world
	var local_final := Vector2((final_world.x - cat_world_x) / sx, (final_world.y - cat_world_y) / sy)
	var out := raw_eval.duplicate()
	out["pos"] = local_final
	out["world_x"] = final_world.x
	out["world_pos"] = final_world
	out["reachable"] = reachable
	out["target_error"] = target_error
	out["needs_replant"] = needs_replant
	out["replant_reason"] = replant_reason
	out["slip_px"] = frame_slip_px
	return out
