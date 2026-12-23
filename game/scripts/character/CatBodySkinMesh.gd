class_name CatBodySkinMesh
extends RefCounted

## Module 2: Native Polygon2D Bone-Weight Skinning, Anatomical Scapula Slide & Landing Compression
## Upgrades the torso mesh from formulaic vertex warping to true normalized 4-bone Linear Blend Skinning
## bound to CatSkeletonRig (Pelvis, Spine, Chest, Neck), layered with:
##   1. Normalized Gaussian bone weights per vertex (sum == 1.0) + Godot 4.8 Polygon2D bone weight binding
##   2. Alternating feline Scapula (shoulder blade) dorsal slide driven by live LF/RF foreleg weight bearing
##   3. Critically-damped Landing Compression spring (chest drop & paw-pad absorb on touchdown)
##   4. Fur shake-body secondary phase lag along spine (head -> shoulders -> rump wave!)

# Per-vertex normalized bone weights [Pelvis, Spine, Chest, Neck]
var vertex_weights: Array = []
var bone_rest_anchors: Array[Vector2] = [
	Vector2(-24.0, -34.0), # Pelvis
	Vector2(0.0, -36.0),   # Spine
	Vector2(18.0, -36.0),  # Chest
	Vector2(28.0, -46.0)   # Neck
]
var bound_bone_count: int = 0

# Live Muscle & Secondary Impact Dynamics
var landing_compression: float = 0.0
var _landing_vel: float = 0.0
var last_scapula_lift_px: float = 0.0
var last_max_weight_err: float = 0.0

## Computes normalized 4-bone skinning weights for every torso vertex and registers bone weights
## on the native Polygon2D node (while leaving Polygon2D.skeleton uncoupled when custom pivot scaling is used).
func bind_weights(base_verts: PackedVector2Array, torso_poly: Polygon2D = null, skeleton_rig: CatSkeletonRig = null) -> void:
	var n := base_verts.size()
	vertex_weights.clear()
	bound_bone_count = 0
	last_max_weight_err = 0.0
	if n < 3:
		return

	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for p in base_verts:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	var span_x := maxf(1.0, max_x - min_x)
	var mid_y := (min_y + max_y) * 0.5
	var top_y := lerpf(min_y, max_y, 0.25)

	# Auto-fit the 4 anatomical spine bone rest anchors to current torso silhouette bounds
	bone_rest_anchors = [
		Vector2(lerpf(min_x, max_x, 0.14), mid_y),  # 0: Pelvis
		Vector2(lerpf(min_x, max_x, 0.48), mid_y),  # 1: Spine
		Vector2(lerpf(min_x, max_x, 0.78), mid_y),  # 2: Chest
		Vector2(lerpf(min_x, max_x, 0.96), top_y)   # 3: Neck
	]
	var sigma := maxf(12.0, span_x * 0.27)
	var inv_2s2 := 1.0 / (2.0 * sigma * sigma)

	var per_bone_arrays: Array[PackedFloat32Array] = []
	for _bi in range(4):
		var arr := PackedFloat32Array()
		arr.resize(n)
		per_bone_arrays.append(arr)

	for i in range(n):
		var p := base_verts[i]
		var w := [0.0, 0.0, 0.0, 0.0]
		var w_sum := 0.0
		for bi in range(4):
			var d2 := p.distance_squared_to(bone_rest_anchors[bi])
			var val := exp(-d2 * inv_2s2) + 0.001
			w[bi] = val
			w_sum += val
		var norm_sum := 0.0
		for bi in range(4):
			w[bi] = float(w[bi]) / w_sum
			per_bone_arrays[bi][i] = float(w[bi])
			norm_sum += float(w[bi])
		last_max_weight_err = maxf(last_max_weight_err, absf(norm_sum - 1.0))
		vertex_weights.append(w)

	# Populate Godot 4.8 native Polygon2D bone weight metadata matching CatSkeletonRig spine hierarchy!
	if torso_poly != null:
		torso_poly.clear_bones()
		var bone_paths := [
			NodePath("Pelvis"),
			NodePath("Pelvis/Spine"),
			NodePath("Pelvis/Spine/Chest"),
			NodePath("Pelvis/Spine/Chest/Neck")
		]
		if skeleton_rig != null and skeleton_rig.skeleton != null:
			for bi in range(4):
				torso_poly.add_bone(bone_paths[bi], per_bone_arrays[bi])
			bound_bone_count = torso_poly.get_bone_count()
		else:
			for bi in range(4):
				torso_poly.add_bone(bone_paths[bi], per_bone_arrays[bi])
			bound_bone_count = torso_poly.get_bone_count()

## Triggers a critically-damped landing impact compression wave (chest drop + soft rebound!)
func trigger_landing_impact(impact_speed: float) -> void:
	var mag := clampf(absf(impact_speed) / 340.0, 0.25, 1.0)
	landing_compression = maxf(landing_compression, mag * 0.55)
	_landing_vel = maxf(_landing_vel, mag * 9.5)

## Advances critically-damped landing compression spring cleanly (ZERO high-freq bounce!)
func step_dynamics(dt: float) -> void:
	var cdt := minf(dt, 0.05)
	var acc := -landing_compression * 115.0 - _landing_vel * 20.5
	_landing_vel += acc * cdt
	landing_compression = clampf(landing_compression + _landing_vel * cdt, -0.18, 1.0)
	if absf(landing_compression) < 0.002 and absf(_landing_vel) < 0.01:
		landing_compression = 0.0
		_landing_vel = 0.0

## Computes alternating dorsal Scapula (shoulder blade) lift from live LF/RF stance phases!
static func compute_scapula_lift(gait_phase_01: float, walk_blend: float, is_gallop: bool) -> float:
	if walk_blend <= 0.02:
		return 0.0
	# Two alternating forelimb weight-bearing peaks per stride cycle (LF ~0.25, RF ~0.75)
	var lf_peak := pow(maxf(0.0, sin((gait_phase_01 + 0.12) * TAU)), 2.0)
	var rf_peak := pow(maxf(0.0, sin((gait_phase_01 + 0.62) * TAU)), 2.0)
	var amp := 2.35 if is_gallop else 1.75
	return maxf(lf_peak, rf_peak) * amp * walk_blend

## Evaluates full bone-weighted Linear Blend Skinning + Scapula Slide + Landing Compression + Shake Fur Lag!
## Keeps vertex topology & UV count identical so coat patterns stay 100% locked with ZERO swimming.
func deform_skinned_torso(
	base_verts: PackedVector2Array,
	breath: float,
	gait_phase_01: float,
	walk_blend: float,
	is_gallop: bool,
	head_pos: Vector2,
	torso_pose: String,
	visual_pose: String,
	time_sec: float,
	crouch_depth: float = 0.0,
	brake_lean: float = 0.0
) -> PackedVector2Array:
	var n := base_verts.size()
	if n < 6:
		return base_verts
	if vertex_weights.size() != n:
		bind_weights(base_verts)

	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for p in base_verts:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	var span_x := maxf(1.0, max_x - min_x)
	var span_y := maxf(1.0, max_y - min_y)

	var g_ang := gait_phase_01 * TAU
	var gal_m := 1.0 if is_gallop else 0.0
	var wb := walk_blend

	# Compute 4 spine bone live local displacements [Pelvis, Spine, Chest, Neck]
	var wave_amp := lerpf(1.25, 3.6, gal_m) * wb
	var flex_amp := lerpf(0.55, 5.2, gal_m) * wb
	var drop_land := landing_compression * 5.8 + crouch_depth * 6.5
	# Authentic rotary gallop spinal flexion-extension:
	# Extended phase (sin(g_ang - 0.35) > 0): pelvis pushes back, chest reaches forward, back flattens sleek!
	# Gathered phase (sin(g_ang - 0.35) < 0): pelvis & chest draw together, mid-spine arches upward!
	var gal_ext := sin(g_ang - 0.35) * gal_m * wb
	var gal_gather_arch := maxf(0.0, -gal_ext) * 4.4

	var d_pelvis := Vector2(
		-gal_ext * flex_amp * 0.72 - sin(g_ang) * 0.55 * wb * (1.0 - gal_m) - brake_lean * 2.2,
		sin(g_ang - 0.3) * wave_amp * 0.65 + drop_land * 0.45
	)
	var d_spine := Vector2(
		0.0,
		sin(g_ang - 1.1) * wave_amp - gal_gather_arch + drop_land * 0.78
	)
	var d_chest := Vector2(
		gal_ext * flex_amp * 0.72 + sin(g_ang) * 0.55 * wb * (1.0 - gal_m) + brake_lean * 1.8,
		sin(g_ang - 2.0) * wave_amp * 0.75 + drop_land * 1.05
	)
	# Subtle continuous neck traction toward live head position (eliminates rigid head-on-stick look!)
	var neck_pull := Vector2(
		clampf((head_pos.x - bone_rest_anchors[3].x) * 0.08, -2.8, 2.8),
		clampf((head_pos.y - bone_rest_anchors[3].y) * 0.07, -2.5, 2.5)
	)
	var d_neck := d_chest * 0.75 + neck_pull

	var bone_deltas: Array[Vector2] = [d_pelvis, d_spine, d_chest, d_neck]

	# Anatomical alternating Scapula (shoulder blade) dorsal lift
	last_scapula_lift_px = compute_scapula_lift(gait_phase_01, wb, is_gallop) if torso_pose == "walk" else 0.0
	var is_shake := (visual_pose == "shake_body")

	var out := PackedVector2Array()
	out.resize(n)
	for i in range(n):
		var p := base_verts[i]
		var sx := (p.x - min_x) / span_x # 0 = rump .. 1 = chest/neck
		var sy := (p.y - min_y) / span_y # 0 = dorsal spine .. 1 = belly underside
		var w: Array = vertex_weights[i]

		# 1. Linear Blend Skinning displacement from 4 spine bones
		var disp := (
			bone_deltas[0] * float(w[0])
			+ bone_deltas[1] * float(w[1])
			+ bone_deltas[2] * float(w[2])
			+ bone_deltas[3] * float(w[3])
		)

		# 2. Soft organic ribcage/belly breathing swell
		var mid_bell := sin(sx * PI)
		disp.y += breath * 22.0 * mid_bell * (sy - 0.35)

		# 3. Alternating feline Scapula (shoulder blade) dorsal glide on withers (sx 0.54..0.86, sy < 0.38)
		if last_scapula_lift_px > 0.01 and sy < 0.42:
			var scap_x := exp(-pow((sx - 0.70) / 0.13, 2.0))
			var scap_y := clampf(1.0 - sy / 0.42, 0.0, 1.0)
			disp.y -= last_scapula_lift_px * scap_x * scap_y

		# 4. Soft belly/chest landing cushion flatten on impact
		if landing_compression > 0.02 and sy > 0.55:
			disp.x += (sx - 0.5) * landing_compression * 3.8

		# 5. Travelling head-to-rump fur wave during shake_body (authentic canine/feline dry-off phase lag!)
		if is_shake:
			var wave_lag := sin(time_sec * 34.0 - (1.0 - sx) * 2.8)
			disp.y += wave_lag * 2.2 * (0.4 + 0.6 * mid_bell)
			disp.x += cos(time_sec * 34.0 - (1.0 - sx) * 2.8) * 1.4

		out[i] = p + disp
	return out
