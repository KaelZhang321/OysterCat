class_name CatTailController
extends RefCounted

## Standalone 6-Segment FABRIK Feline Tail Controller (Godot 4.8 Spec Section 9 & Sprint 3)
## Features:
## - Critically-damped exponential easing (ZERO spring-vs-FABRIK oscillation jitter!)
## - True tail-chase catch constraint (front paw pins tail tip during "catch" phase!)
## - Floor/surface collision constraint (tail vertebrae never clip below Dock floor on ground poses!)

var points: PackedVector2Array = PackedVector2Array()
var _turn_whip_offset: float = 0.0
var _turn_whip_vel: float = 0.0

## Triggers critically-damped physical whip-follow inertia across the 6-segment tail when pivoting facing!
func apply_turn_impulse(strength: float = 1.0) -> void:
	_turn_whip_vel = clampf(_turn_whip_vel + 92.0 * strength, -140.0, 140.0)

func trigger_turn_impulse(new_facing_sign: float) -> void:
	apply_turn_impulse(1.0 if new_facing_sign == 0.0 else signf(-new_facing_sign))

func _init() -> void:
	points.resize(7)
	for i in range(7):
		points[i] = Vector2(-24.0 - i * 5.2, -24.0 - i * 3.8)

func step(
	dt: float,
	time_sec: float,
	visual_pose: String,
	torso_pose: String,
	skin_dict: Dictionary,
	body_profile: Dictionary,
	affect_state: Dictionary,
	vel_x: float,
	facing_scale: float,
	tail_chase_state: Dictionary
) -> Dictionary:
	var sil: Dictionary = skin_dict.get("silhouette", {})
	var fluff := clampf(float(sil.get("tail_fluffiness", 1.0)), 0.6, 1.5)
	var t_thick := clampf(float(sil.get("tail_thickness", 1.0)), 0.75, 1.35)
	var t_len := clampf(float(sil.get("tail_length", 1.0)), 0.82, 1.35)
	var tail_mode := str(affect_state.get("tail_mode", "neutral"))
	var pilo := float(affect_state.get("piloerection", 0.0))
	var scared := (visual_pose == "scared_hide") or (tail_mode == "bottlebrush")
	var base_w := (7.2 + pilo * 5.6) * fluff * t_thick

	var tlen_t: float = float(body_profile.get("torso_len", 1.0))
	var llen_t: float = float(body_profile.get("leg_len", 1.0))
	var anchor := Vector2(-19.5, -9.0)
	match torso_pose:
		"walk": anchor = Vector2(-33.0 * tlen_t, -45.5 - (llen_t - 1.0) * 14.0)
		"sun_sprawl": anchor = Vector2(-31.0, -10.0)
		"chase_tail_c": anchor = Vector2(-24.0, -29.0)
		"climb_vertical": anchor = Vector2(-11.0, -14.0)
		"belly_up": anchor = Vector2(-29.0, -10.0)
		"eat_lean": anchor = Vector2(-26.0, -22.0)
		"litter_crouch": anchor = Vector2(-22.0, -26.0)
		"upright_scratch": anchor = Vector2(-18.0, -18.0)
		"stretch": anchor = Vector2(-24.0, -45.0)
		"stalk": anchor = Vector2(-27.0, -29.0)
		"scared": anchor = Vector2(-24.0, -36.0)
		"picked_up": anchor = Vector2(-6.0, -4.0)
		"sleep", "loaf": anchor = Vector2(-24.0, -11.0)

	var is_hunting := (tail_mode == "hunting_low") or (visual_pose in ["stalk_mouse", "pounce_prep"])
	var is_lashing := (tail_mode == "lashing")
	var is_tucked := (tail_mode == "tucked")
	var wag_freq := 7.2 if scared else (5.8 if is_lashing else (4.2 if visual_pose == "chase_tail" else (5.0 if is_hunting else 1.55)))
	var wag_amp := 7.5 if scared else (7.8 if is_lashing else (9.0 if visual_pose == "chase_tail" else (2.4 if visual_pose == "sun_sprawl" else 3.4)))
	var whip_force := -_turn_whip_offset * 48.0 - _turn_whip_vel * 11.0
	_turn_whip_vel += whip_force * minf(dt, 0.05)
	_turn_whip_offset = clampf(_turn_whip_offset + _turn_whip_vel * minf(dt, 0.05), -14.0, 14.0)
	var inertia_x := clampf(-vel_x * 0.032 * signf(facing_scale) + _turn_whip_offset, -14.0, 14.0)

	var target_chain := PackedVector2Array()
	target_chain.resize(7)
	target_chain[0] = anchor
	for i in range(1, 7):
		var frac := float(i) / 6.0
		var seg := Vector2(-5.2, -4.8)
		if visual_pose in ["perch_window", "perch_high"]:
			seg = Vector2(-2.0 + sin(time_sec * 1.9 - frac * 2.0) * 3.0, 7.2)
		elif torso_pose == "climb_vertical":
			seg = Vector2(-2.2 + sin(time_sec * 3.2 - frac * 2.0) * 3.0, 6.8)
		elif torso_pose == "sun_sprawl":
			seg = Vector2(-5.8, -0.8 + sin(time_sec * 1.3 - frac * 2.2) * 1.8 * frac)
		elif torso_pose == "chase_tail_c":
			# Playful high visible S-arc arching cleanly out behind & above the rump (never buried behind torso!)
			var wag_c := sin(time_sec * 4.2 - frac * 1.9) * 3.2
			if frac < 0.45:
				seg = Vector2(-4.2, -5.6 + wag_c * 0.25)
			else:
				seg = Vector2(3.6 + wag_c * 0.45, -2.4 + frac * 4.2)
		elif torso_pose == "belly_up":
			seg = Vector2(-5.5, -2.0 + sin(time_sec * (5.6 if is_lashing else 2.0) - frac * 1.8) * (4.0 if is_lashing else 2.2))
		elif is_tucked:
			seg = Vector2(-2.5 + frac * 4.5, 4.6 - frac * 2.2)
		elif is_lashing:
			seg = Vector2(-5.8, -2.2 + sin(time_sec * 6.0 - frac * 1.7) * 4.4 * frac)
		elif torso_pose == "sit":
			# Serene low-sweeping S-curve hugging the floor with a graceful upturned curling tip (goodbye stiff diagonal stick!)
			if frac < 0.45:
				seg = Vector2(-5.8, 1.4)
			elif frac < 0.78:
				seg = Vector2(-4.8, -2.2)
			else:
				seg = Vector2(-1.6, -5.6)
		elif torso_pose == "upright_scratch":
			seg = Vector2(-5.5 * (1.0 - frac * 0.55), -5.0 + frac * 1.0)
		elif torso_pose == "sleep":
			seg = Vector2(7.0 * (1.0 - frac * 0.45), 1.2 - frac * 3.5)
		elif torso_pose == "loaf":
			seg = Vector2(5.2, 0.8)
		elif torso_pose == "picked_up":
			seg = Vector2(sin(time_sec * 3.8 + frac * 2.0) * 3.0, 6.2)
		elif is_hunting:
			var tip_flick := sin(time_sec * 7.8) * 4.2 if i >= 5 else 0.0
			seg = Vector2(-6.5, -0.5 + tip_flick * 0.4)
		elif visual_pose in ["run", "zoomies", "chase_mouse"]:
			# Aerodynamic horizontal streaming balance rudder during high-speed gallop (NEVER an upright flagpole!)
			var ripple := sin(time_sec * 9.0 - frac * 3.2) * 1.15 * frac
			seg = Vector2(-6.8, -0.35 + ripple)
		elif torso_pose == "walk" and tail_mode == "question_mark":
			var q_x := (-2.2 if frac < 0.65 else 3.8)
			var q_y := (-6.6 if frac < 0.72 else -2.2)
			seg = Vector2(q_x, q_y)
		elif torso_pose in ["walk", "eat_lean", "litter_crouch"]:
			var arch := -4.6 + sin(frac * PI * 1.15) * 4.2
			var lift := -2.4 - sin(frac * PI * 0.78) * 5.8
			seg = Vector2(arch, lift)
		elif torso_pose == "stretch":
			seg = Vector2(-2.6, -7.8)
		elif scared:
			seg = Vector2(-2.2, -8.6)

		var wag_mult := (0.05 if (is_hunting and i < 5) else 0.22)
		target_chain[i] = target_chain[i - 1] + seg * t_len + Vector2(
			inertia_x * frac * 0.25 + sin(time_sec * wag_freq - frac * 2.1) * wag_amp * frac * wag_mult,
			cos(time_sec * wag_freq * 0.7 - frac * 1.7) * 1.4 * frac
		)

	# True Tail-Chase Catch Constraint: during "catch" phase, front paw pins tail tip cleanly!
	if visual_pose == "chase_tail" and str(tail_chase_state.get("phase", "")) == "catch":
		var paw_pin: Vector2 = tail_chase_state.get("paw_target", target_chain[6])
		target_chain[6] = target_chain[6].lerp(paw_pin, 0.85)
		target_chain[5] = target_chain[5].lerp(paw_pin + Vector2(-4.0, 3.0), 0.55)

	var max_bend: float = float(CatConfig.ANIMATION["tail_max_bend_rad"])
	var seg_len := 6.8 * t_len
	target_chain = CatGaitController.constrain_tail_chain_fabrik(target_chain, anchor, seg_len, max_bend)
	var smooth_k := 1.0 - exp(-dt * 8.5)
	points[0] = anchor
	for i in range(1, 7):
		points[i] = points[i].lerp(target_chain[i], smooth_k)
	points = CatGaitController.constrain_tail_chain_fabrik(points, anchor, seg_len, max_bend)

	# Floor Collision Constraint: on grounded poses, tail vertebrae NEVER penetrate below Dock floor!
	var allow_hang_below := visual_pose in ["perch_window", "perch_high", "climb_wall", "climb_tree", "picked_up", "falling"]
	if not allow_hang_below:
		var floor_limit_y := -2.5
		for i in range(1, 7):
			if points[i].y > floor_limit_y:
				points[i].y = floor_limit_y
		points = CatGaitController.constrain_tail_chain_fabrik(points, anchor, seg_len, max_bend)
		for i in range(1, 7):
			if points[i].y > floor_limit_y:
				points[i].y = floor_limit_y

	return {
		"points": points,
		"width": base_w,
		"is_cyber": str(skin_dict.get("art_overlay", "")) == "cyber_egyptian"
	}
