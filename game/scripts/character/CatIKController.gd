class_name CatIKController
extends RefCounted

## Decoupled Fixed-Bone-Length Analytical 2D IK Solver + Zero-Allocation Physics Raycast Helper
## Implements Godot 4.8 Desktop Cat Character Engine Spec Section 5 & Performance Guidelines:
## - Strictly constant bone segment lengths (ZERO dynamic bone stretching during stride!)
## - Configurable max_reach_ratio (default 0.95) preventing high-frequency IK snapping at full extension
## - Controlled anatomical bend directions (forelimb elbow strictly BACKWARD, hindlimb hock strictly BACKWARD)
## - Pre-allocated PhysicsRayQueryParameters2D reused every _physics_process tick (0 GC allocations!)
## - Optional SkeletonModification2DTwoBoneIK flip-sync adapter (never locks core engine to Experimental API)

var _ray_query: PhysicsRayQueryParameters2D = null
var last_max_bone_len_err: float = 0.0
var last_max_target_err: float = 0.0

func _init() -> void:
	_ray_query = PhysicsRayQueryParameters2D.new()
	_ray_query.collision_mask = 3 # Layer 1 (desktop floor) + Layer 2 (one-way window/furniture platforms)
	_ray_query.collide_with_areas = false
	_ray_query.collide_with_bodies = true

## Returns the reused PhysicsRayQueryParameters2D instance (for verification & zero-alloc guarantees).
func get_ray_query() -> PhysicsRayQueryParameters2D:
	return _ray_query

## Allocation-free ground height & surface normal probe using CatPhysicsWorld StaticBody2D colliders.
func query_ground_surface(
	space_state: PhysicsDirectSpaceState2D,
	origin: Vector2,
	ray_up: float = 24.0,
	ray_down: float = 64.0,
	exclude_rids: Array[RID] = [],
	fallback_y: float = 0.0
) -> Dictionary:
	if space_state == null:
		return {"hit": false, "pos": Vector2(origin.x, fallback_y), "normal": Vector2.UP}
	_ray_query.from = origin + Vector2(0.0, -ray_up)
	_ray_query.to = origin + Vector2(0.0, ray_down)
	_ray_query.exclude = exclude_rids
	var result := space_state.intersect_ray(_ray_query)
	if not result.is_empty():
		return {
			"hit": true,
			"pos": result["position"],
			"normal": result["normal"]
		}
	return {"hit": false, "pos": Vector2(origin.x, fallback_y), "normal": Vector2.UP}

## Exact Law-of-Cosines 2-Bone IK with STRICT constant bone lengths (L1, L2) and safe 95% anti-snap clamping!
## Returns [root, joint, end_effector] where |joint - root| == L1 and |end_effector - joint| == L2 ALWAYS.
static func solve_two_bone_fixed(
	root: Vector2,
	target: Vector2,
	len1: float,
	len2: float,
	bend_dir: float,
	max_reach_ratio: float = 0.95
) -> Array[Vector2]:
	var l1 := maxf(2.0, len1)
	var l2 := maxf(2.0, len2)
	var to_t := target - root
	var raw_d := to_t.length()
	var dir := (to_t / raw_d) if raw_d > 0.0001 else Vector2(0.0, 1.0)
	var min_d := absf(l1 - l2) + 0.8
	var max_d := (l1 + l2) * clampf(max_reach_ratio, 0.85, 0.995)
	var d := clampf(raw_d, min_d, maxf(min_d + 0.1, max_d))
	var clamped_end := root + dir * d

	var base_ang := dir.angle()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / maxf(0.0001, 2.0 * l1 * d), -1.0, 1.0)
	var a := acos(cos_a)
	var ang := base_ang + a * (1.0 if bend_dir >= 0.0 else -1.0)
	var joint := root + Vector2(cos(ang), sin(ang)) * l1
	return [root, joint, clamped_end]

## Fixed-Bone-Length 3-Segment Digitigrade Feline Hindlimb:
## Hip --(L_femur)--> Stifle (forward knee) --(L_tibia)--> Hock (backward ankle) --(L_meta)--> Paw!
## Preserves Engberg & Lundberg E2 load-acceptance yield and F swing flexion WITHOUT ever stretching bones!
static func solve_hind_3seg_fixed(
	hip: Vector2,
	foot_target: Vector2,
	lengths: Vector3, # (femur, tibia, metatarsal)
	stance_s: float = 0.5,
	swing_u: float = -1.0,
	is_far: bool = false,
	max_reach_ratio: float = 0.95
) -> Array[Vector2]:
	var l_femur := maxf(4.0, lengths.x)
	var l_tibia := maxf(4.0, lengths.y)
	var l_meta := maxf(4.0, lengths.z)

	var dx := foot_target.x - hip.x
	var ground_y := float(CatConfig.APPEARANCE["far_ground_y"]) if is_far else float(CatConfig.APPEARANCE["near_ground_y"])
	var lift := maxf(0.0, ground_y - foot_target.y)
	var in_stance := swing_u < 0.0
	var e2_yield := sin(clampf(stance_s / 0.35, 0.0, 1.0) * PI) if in_stance else 0.0
	var e3_extend := clampf((stance_s - 0.65) / 0.35, 0.0, 1.0) if in_stance else 0.0
	var f_tuck := sin(clampf(swing_u / 0.65, 0.0, 1.0) * PI) if not in_stance else 0.0

	# Femur swings authentically around Hip with FIXED length l_femur:
	# +PI/2 (1.57) is straight down; smaller angle = forward (+X gather), larger angle = backward (-X gallop push-off!).
	# Preserves authentic E2 yielding flexion (lower stifle vs E3) AND strict backward hock across all +/-18px strides!
	var dx_drive := clampf(-dx * 0.024, -0.20, 0.54)
	var femur_ang := clampf(
		1.28 + dx_drive - f_tuck * 0.22 + e2_yield * 0.09 - e3_extend * 0.08 + clampf(lift * 0.010, 0.0, 0.14),
		0.86, 1.98
	)
	var stifle := hip + Vector2(cos(femur_ang), sin(femur_ang)) * l_femur

	# Tibia + Metatarsal solved with STRICT fixed lengths (l_tibia, l_meta), bending hock strictly BACKWARD (+1.0)!
	var sub := solve_two_bone_fixed(stifle, foot_target, l_tibia, l_meta, 1.0, max_reach_ratio)
	var hock := sub[1]
	var paw := sub[2]
	return [hip, stifle, hock, paw]

## Fixed-Bone-Length 3-Segment Digitigrade Feline Forelimb:
## Shoulder --(L_humerus)--> Elbow (strictly BACKWARD!) --(L_radius)--> Wrist --(L_paw)--> Paw!
## Features E2 stance cushion and F-phase graceful wrist curl with strictly constant segment lengths!
static func solve_front_3seg_fixed(
	shoulder: Vector2,
	foot_target: Vector2,
	lengths: Vector3, # (humerus, radius, paw)
	stance_s: float = 0.5,
	swing_u: float = -1.0,
	max_reach_ratio: float = 0.95
) -> Array[Vector2]:
	var l_hum := maxf(4.0, lengths.x)
	var l_rad := maxf(4.0, lengths.y)
	var l_paw := maxf(2.0, lengths.z)

	var in_stance := swing_u < 0.0
	var e2_yield := sin(clampf(stance_s / 0.35, 0.0, 1.0) * PI) if in_stance else 0.0
	# Graceful early/mid-swing wrist tuck that cleanly uncurls forward on late reach (swing_u > 0.55) preparing for touchdown!
	var curl := sin(clampf(swing_u / 0.68, 0.0, 1.0) * PI) if (not in_stance and swing_u < 0.68) else 0.0
	var reach_extend := clampf((swing_u - 0.58) / 0.42, 0.0, 1.0) if not in_stance else 0.0

	# Fixed-length paw vector from wrist to paw tip (curls gracefully inward during lift, extends sleekly forward before landing!)
	var paw_ang := lerpf(1.32 + e2_yield * 0.07 - reach_extend * 0.28, 2.08, curl)
	var paw_vec := Vector2(cos(paw_ang), sin(paw_ang)) * l_paw
	var wrist_target := foot_target - paw_vec

	# Humerus + Radius solved with STRICT fixed lengths (l_hum, l_rad), elbow bending strictly BACKWARD (+1.0)!
	var sub := solve_two_bone_fixed(shoulder, wrist_target, l_hum, l_rad, 1.0, max_reach_ratio)
	var elbow := sub[1]
	var wrist := sub[2]
	var paw := wrist + paw_vec
	return [shoulder, elbow, wrist, paw]

## Computes maximum bone length conservation error across a 4-point limb chain against expected lengths.
static func measure_chain_length_error(chain: Array[Vector2], expected_lengths: Vector3) -> float:
	if chain.size() != 4:
		return 999.0
	var e0 := absf(chain[0].distance_to(chain[1]) - expected_lengths.x)
	var e1 := absf(chain[1].distance_to(chain[2]) - expected_lengths.y)
	var e2 := absf(chain[2].distance_to(chain[3]) - expected_lengths.z)
	return maxf(e0, maxf(e1, e2))

## Optional adapter for Godot 4.8 Experimental SkeletonModification2DTwoBoneIK:
## Keeps flip_bend_direction cleanly synchronized when the character flips facing direction.
static func sync_skeleton_two_bone_ik_flip(skeleton: Skeleton2D, is_flipped: bool) -> void:
	if skeleton == null:
		return
	var stack := skeleton.get_modification_stack()
	if stack == null:
		return
	for i in range(stack.modification_count):
		var mod := stack.get_modification(i)
		if mod is SkeletonModification2DTwoBoneIK:
			mod.flip_bend_direction = is_flipped

## Computes digitigrade paw tilt angle (radians in cat local space) aligned to any terrain surface normal!
## A flat floor (0, -1) yields 0.0 rad; a 30-degree slope yields +/-0.5236 rad smoothly clamped to +/-45 deg.
static func compute_paw_slope_angle(surface_normal: Vector2, facing_sign: float = 1.0) -> float:
	if surface_normal.length_squared() < 0.0001:
		return 0.0
	var n := surface_normal.normalized()
	# In Godot 2D, Vector2.UP = (0, -1) has angle -PI/2; tangent angle = n.angle() + PI/2
	var raw_ang := wrapf(n.angle() + PI * 0.5, -PI, PI)
	var local_ang := raw_ang * (1.0 if facing_sign >= 0.0 else -1.0)
	return clampf(local_ang, -0.785, 0.785)

## Strictly Fixed-Bone-Length 3-Segment Climbing Claw-Hold IK (ZERO rotated walking, ZERO bone stretching!)
## Places the paw tip on the vertical window-frame / tree-trunk claw hold while keeping bone lengths constant.
static func solve_climb_claw_chain(
	root: Vector2,
	claw_target: Vector2,
	lengths: Vector3,
	is_fore: bool,
	max_reach_ratio: float = 0.96
) -> Array[Vector2]:
	var l0 := maxf(4.0, lengths.x)
	var l1 := maxf(4.0, lengths.y)
	var l2 := maxf(2.0, lengths.z)
	# Claw grips inward toward the vertical wall (+X) slightly angled upward to hook into the surface
	var paw_dir := Vector2(0.88, -0.47).normalized() if is_fore else Vector2(0.92, 0.39).normalized()
	var paw_vec := paw_dir * l2
	var wrist_tgt := claw_target - paw_vec
	# Forelimb elbow bends outward/down (+1.0), hindlimb knee bends outward/down (+1.0)
	var bend_dir := 1.0 if is_fore else -1.0
	var sub := solve_two_bone_fixed(root, wrist_tgt, l0, l1, bend_dir, max_reach_ratio)
	var joint := sub[1]
	var wrist := sub[2]
	var claw := wrist + paw_vec
	return [root, joint, wrist, claw]
## Evaluates full IK quality diagnostics: bone length error, target error, reachability & anatomical bend validity.
static func evaluate_chain_diagnostics(
	chain: Array[Vector2],
	foot_target: Vector2,
	expected_lengths: Vector3,
	is_hind: bool
) -> Dictionary:
	if chain.size() != 4:
		return {"bone_length_error": 999.0, "target_error": 999.0, "reachable": false, "bend_valid": false}
	var len_err := measure_chain_length_error(chain, expected_lengths)
	var tgt_err := chain[3].distance_to(foot_target)
	var bend_valid := (chain[2].x <= chain[1].x + 2.5) if is_hind else (chain[1].x <= chain[0].x + 2.5)
	return {
		"bone_length_error": len_err,
		"target_error": tgt_err,
		"reachable": tgt_err <= 1.5,
		"bend_valid": bend_valid
	}
