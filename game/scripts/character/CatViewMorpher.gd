class_name CatViewMorpher
extends RefCounted

## Module 1: True 2.5D Five-Viewpoint Perspective Morphing & Dynamic Limb Z-Order Engine
## Continuously maps spherical turnaround / gaze yaw across 5 canonical feline viewpoints:
##   1. SideView          (front_mix = 0.00, back_mix = 0.00)
##   2. FrontThreeQuarter (front_mix = 0.45..0.78)
##   3. FrontView         (front_mix = 0.78..1.00)
##   4. BackThreeQuarter  (back_mix  = 0.45..0.78)
##   5. BackView          (back_mix  = 0.78..1.00)
## Provides:
## - Topological torso contour morphing (rounded chest volume in Front/3Q, NEVER flat 2D squish!)
## - Cylindrical coat UV yaw scroll (stripes/spots roll organically around the torso volume!)
## - Dynamic far/near limb Z-order swap & perspective depth shading during midpoint crossing!

static func evaluate(
	turn_frame: Dictionary,
	head_look_25d: Vector2,
	torso_pose: String,
	visual_pose: String
) -> Dictionary:
	var turn_front := clampf(float(turn_frame.get("front_view_mix", 0.0)), 0.0, 1.0)
	var yaw_signed := clampf(float(turn_frame.get("yaw_signed", 0.0)), -1.0, 1.0)
	var limb_z_swapped := bool(turn_frame.get("limb_z_swapped", false))

	# Upright sitting/watching poses can also gently turn toward FrontView (facing user) or BackThreeQuarter (window watching)
	var front_mix := turn_front
	var back_mix := 0.0
	if torso_pose == "sit" and not bool(turn_frame.get("is_turning", false)):
		if visual_pose in ["perch_window", "perch_high", "watch_fish"]:
			back_mix = 0.42
		elif absf(head_look_25d.x) < 0.25 and head_look_25d.y > -0.25:
			front_mix = maxf(front_mix, 0.28)
	elif torso_pose in ["typing", "picked_up"]:
		front_mix = 1.0

	var view_name := "SideView"
	if back_mix >= 0.75:
		view_name = "BackView"
	elif back_mix >= 0.35:
		view_name = "BackThreeQuarter"
	elif front_mix >= 0.78:
		view_name = "FrontView"
	elif front_mix >= 0.32:
		view_name = "FrontThreeQuarter"

	# Cylindrical UV yaw scroll makes coat markings (tabby stripes, Bengal spots, tuxedo jacket) roll around volume!
	var uv_yaw_scroll := clampf(yaw_signed * 0.14 + (back_mix * 0.09), -0.18, 0.18)

	# Perspective depth factor: in FrontView both sides have equal depth (0.0); in SideView far legs darken 16%
	var far_depth_shade := lerpf(0.16, 0.03, front_mix)
	var chest_round_boost := front_mix * 0.28
	var flank_compress := lerpf(1.0, 0.76, front_mix)

	return {
		"view_name": view_name,
		"front_mix": front_mix,
		"back_mix": back_mix,
		"yaw_signed": yaw_signed,
		"uv_yaw_scroll": uv_yaw_scroll,
		"limb_z_swapped": limb_z_swapped,
		"far_depth_shade": far_depth_shade,
		"chest_round_boost": chest_round_boost,
		"flank_compress": flank_compress,
		"ear_depth_ratio": lerpf(1.0, 0.88, back_mix)
	}

## Morphs a 2D side-profile torso polygon smoothly toward a voluminous 3/4-Front or Back perspective
## without ever flattening into a 2D cardboard cutout! Keeps vertex count & UV topology 100% intact.
static func apply_view_morph_to_polygon(
	verts: PackedVector2Array,
	view_state: Dictionary,
	torso_pose: String
) -> PackedVector2Array:
	var n := verts.size()
	if n < 6 or torso_pose in ["box", "typing"]:
		return verts
	var front_mix := float(view_state.get("front_mix", 0.0))
	var back_mix := float(view_state.get("back_mix", 0.0))
	if front_mix < 0.01 and back_mix < 0.01:
		return verts

	var cx := 0.0
	var cy := 0.0
	var min_y := INF
	var max_y := -INF
	for p in verts:
		cx += p.x
		cy += p.y
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	cx /= float(n)
	cy /= float(n)
	var span_y := maxf(1.0, max_y - min_y)

	var flank_comp := float(view_state.get("flank_compress", 1.0))
	var chest_boost := float(view_state.get("chest_round_boost", 0.0))
	var out := PackedVector2Array()
	out.resize(n)
	for i in range(n):
		var p := verts[i]
		var dx := p.x - cx
		var dy := p.y - cy
		var sy := (p.y - min_y) / span_y # 0 = dorsal top .. 1 = belly bottom
		# Front/3Q view foreshortens rear rump slightly while rounding out proud chest breadth!
		var x_scale := flank_comp
		if dx > 0.0 and front_mix > 0.01:
			# Chest side stays plump & rounded instead of narrowing flat
			x_scale = lerpf(flank_comp, 1.0 + chest_boost * 0.25, clampf(dx / 28.0, 0.0, 1.0))
		elif dx < 0.0 and back_mix > 0.01:
			# Back 3/4 view emphasizes rounded haunches
			x_scale = lerpf(1.0, 1.08, back_mix)
		var y_puff := sin(sy * PI) * (front_mix * 1.8 - back_mix * 0.8)
		out[i] = Vector2(cx + dx * x_scale, cy + dy + y_puff)
	return out
