class_name CatFootPlacement
extends RefCounted

## Godot 4.8 Sprint 2 World-Space Foot Placement & Anti-Slip Locking System (Spec Section 4.4 & 5.3)
## Locks grounded paws to their exact world-space X/Y contact anchor during Stance phase so acceleration,
## braking, and speed changes produce ZERO foot sliding, while smoothly planning velocity-compensated
## touchdown targets during Swing phase!

var locked_world_x: Array[float] = [0.0, 0.0, 0.0, 0.0]
var swing_start_world_x: Array[float] = [0.0, 0.0, 0.0, 0.0]
var was_stance: Array[bool] = [true, true, true, true]
var _leg_initialized: Array[bool] = [false, false, false, false]

# Live quantitative anti-slip telemetry (world-space displacement during stance frames)
var last_max_stance_slip_px: float = 0.0
var last_world_foot_x: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _prev_stance_world_x: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _prev_was_grounded: Array[bool] = [false, false, false, false]

func reset() -> void:
	last_max_stance_slip_px = 0.0
	for i in range(4):
		was_stance[i] = true
		_leg_initialized[i] = false
		_prev_was_grounded[i] = false

func begin_frame() -> void:
	last_max_stance_slip_px = 0.0

## Evaluates world-locked local foot position for leg `idx` ([0:LH, 1:LF, 2:RH, 3:RF]).
## Returns updated eval Dictionary with world-pinned "pos" (local) and "world_x".
func evaluate_locked_foot(
	idx: int,
	raw_eval: Dictionary,
	hip_local: Vector2,
	cat_world_x: float,
	facing_sign: float,
	lifecycle_scale: float,
	phys_vx: float,
	walk_blend: float,
	max_reach_dx: float = 21.0
) -> Dictionary:
	var scale_x := (1.0 if facing_sign >= 0.0 else -1.0) * maxf(0.1, lifecycle_scale)
	var raw_local: Vector2 = raw_eval["pos"]
	var raw_world_x := cat_world_x + raw_local.x * scale_x
	var is_stance := bool(raw_eval["is_stance"])
	var swing_u := float(raw_eval["swing_u"])

	if not _leg_initialized[idx]:
		locked_world_x[idx] = raw_world_x
		swing_start_world_x[idx] = raw_world_x
		last_world_foot_x[idx] = raw_world_x
		_prev_stance_world_x[idx] = raw_world_x
		was_stance[idx] = is_stance
		_prev_was_grounded[idx] = is_stance
		_leg_initialized[idx] = true

	var final_world_x := raw_world_x
	var final_local_x := raw_local.x

	if walk_blend <= 0.15:
		# Smoothly release lock back to idle/rest stance when fully stopped
		locked_world_x[idx] = raw_world_x
		swing_start_world_x[idx] = raw_world_x
		was_stance[idx] = true
		_prev_was_grounded[idx] = false
	elif is_stance:
		# Touchdown transition (Swing -> Stance): anchor to actual landed swing paw (eliminates vel_lead backward snap!)
		if not was_stance[idx]:
			var landed_lx := clampf((last_world_foot_x[idx] - cat_world_x) / scale_x, hip_local.x - max_reach_dx, hip_local.x + max_reach_dx)
			locked_world_x[idx] = cat_world_x + landed_lx * scale_x
			_prev_stance_world_x[idx] = locked_world_x[idx]
			_prev_was_grounded[idx] = true

		# Transform locked world anchor back into cat-local coordinates (ZERO slip!)
		var candidate_local_x := (locked_world_x[idx] - cat_world_x) / scale_x
		# Safety physical reach envelope (prevents tearing if cat is dragged/teleported)
		var min_lx := hip_local.x - max_reach_dx
		var max_lx := hip_local.x + max_reach_dx
		if candidate_local_x < min_lx or candidate_local_x > max_lx:
			candidate_local_x = clampf(candidate_local_x, min_lx, max_lx)
			locked_world_x[idx] = cat_world_x + candidate_local_x * scale_x
		final_local_x = candidate_local_x
		final_world_x = locked_world_x[idx]

		# Measure true world-space slip between consecutive grounded stance frames
		if _prev_was_grounded[idx]:
			last_max_stance_slip_px = maxf(last_max_stance_slip_px, absf(final_world_x - _prev_stance_world_x[idx]))
		_prev_stance_world_x[idx] = final_world_x
		_prev_was_grounded[idx] = true
		was_stance[idx] = true
	else:
		# Liftoff transition (Stance -> Swing): capture exact world takeoff anchor
		if was_stance[idx]:
			swing_start_world_x[idx] = locked_world_x[idx]
		was_stance[idx] = false
		_prev_was_grounded[idx] = false

		# Predict smooth touchdown target ahead in world space (compensated for current velocity!)
		var carry := swing_u * swing_u * (3.0 - 2.0 * swing_u)
		var vel_lead := clampf(phys_vx * 0.018, -3.5, 3.5)
		var pred_world_x := raw_world_x + vel_lead
		final_world_x = lerpf(swing_start_world_x[idx], pred_world_x, carry)
		final_local_x = clampf((final_world_x - cat_world_x) / scale_x, hip_local.x - max_reach_dx, hip_local.x + max_reach_dx)
		locked_world_x[idx] = cat_world_x + final_local_x * scale_x

	last_world_foot_x[idx] = final_world_x
	var out := raw_eval.duplicate()
	out["pos"] = Vector2(final_local_x, raw_local.y)
	out["world_x"] = final_world_x
	return out
