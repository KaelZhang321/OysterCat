class_name CatTurnController
extends RefCounted

## Multi-Phase Spatial Footwork Turnaround Controller (Godot 4.8 Spec Section 10 & Sprint 3)
## Replaces abrupt 2D scale.x mirror flips with a continuous 5-phase spatial pivot sequence:
##   1. look_target   (0.00..0.24): Head & eyes anticipate the new direction
##   2. front_step    (0.24..0.46): Front paws lift & pivot while chest shifts into 3/4 front perspective
##   3. midpoint      (0.46)      : Swaps facing sign & emits IK flip callback + tail inertia impulse
##   4. hind_step     (0.46..0.78): Chest opens back to side view while hind paws step into alignment
##   5. tail_follow   (0.78..1.00): Tail sweeps smoothly behind new rump & head settles
## Strictly preserves visual thickness >= 0.78 (NEVER squishes cat into a flat 2D cardboard cutout!)

var desired_right: bool = true
var visual_facing_sign: float = 1.0
var turn_timer: float = 0.0
var turn_duration: float = 0.42
var switched: bool = true
var current_stage: String = "idle"

var head_lead_25d: float = 0.0
var visual_width: float = 1.0
var front_step_lift: float = 0.0
var hind_step_lift: float = 0.0
var chest_yaw_offset: float = 0.0
var front_view_mix: float = 0.0
var yaw_signed: float = 0.0
var limb_z_swapped: bool = false

func reset(facing_right: bool) -> void:
	desired_right = facing_right
	visual_facing_sign = 1.0 if facing_right else -1.0
	turn_timer = 0.0
	switched = true
	current_stage = "idle"
	head_lead_25d = 0.0
	visual_width = 1.0
	front_step_lift = 0.0
	hind_step_lift = 0.0
	chest_yaw_offset = 0.0
	front_view_mix = 0.0
	yaw_signed = 0.0
	limb_z_swapped = false

## Steps turnaround state machine; returns Dictionary with facing_scale, stage, lifts & midpoint_flipped flag.
func step(dt: float, target_facing_right: bool, custom_duration: float = 0.42) -> Dictionary:
	var started_turn := false
	var midpoint_flipped := false
	turn_duration = maxf(0.18, custom_duration)

	if target_facing_right != desired_right:
		var target_sign := 1.0 if target_facing_right else -1.0
		desired_right = target_facing_right
		if not switched and is_equal_approx(target_sign, visual_facing_sign):
			# Direction reversed back to current visual facing before midpoint: unwind smoothly instead of restarting a redundant flip
			switched = true
			turn_timer = minf(turn_timer, turn_duration * 0.22)
		else:
			turn_timer = turn_duration
			switched = false
			started_turn = true

	head_lead_25d = 0.0
	front_step_lift = 0.0
	hind_step_lift = 0.0
	chest_yaw_offset = 0.0
	front_view_mix = 0.0
	yaw_signed = 0.0
	limb_z_swapped = false

	if turn_timer > 0.0:
		turn_timer = maxf(0.0, turn_timer - dt)
		var u := 1.0 - clampf(turn_timer / turn_duration, 0.0, 1.0)
		if u < 0.24:
			var lu := u / 0.24
			current_stage = "look_target"
			head_lead_25d = -sin(lu * PI * 0.5) * 0.72
			front_view_mix = sin(lu * PI * 0.5) * 0.36
			yaw_signed = -front_view_mix
			visual_width = lerpf(1.0, 0.96, lu)
		elif u < 0.46:
			var fu := (u - 0.24) / 0.22
			current_stage = "front_step"
			head_lead_25d = lerpf(-0.72, -0.96, fu)
			front_step_lift = sin(fu * PI) * 5.2
			chest_yaw_offset = -sin(fu * PI * 0.5) * 4.5
			front_view_mix = lerpf(0.36, 0.96, fu)
			yaw_signed = -front_view_mix
			limb_z_swapped = fu > 0.72
			# Smoothly enter 3/4 Front -> FrontView perspective without ever flattening below 0.90!
			visual_width = lerpf(0.96, 0.90, fu)
		elif not switched:
			switched = true
			midpoint_flipped = true
			visual_facing_sign = 1.0 if desired_right else -1.0
			current_stage = "hind_step"
			head_lead_25d = 0.65
			front_view_mix = 1.0
			yaw_signed = 1.0
			limb_z_swapped = true
			visual_width = 0.90
		elif u < 0.78:
			var hu := (u - 0.46) / 0.32
			current_stage = "hind_step"
			head_lead_25d = lerpf(0.65, 0.22, hu)
			hind_step_lift = sin(hu * PI) * 4.6
			chest_yaw_offset = cos(hu * PI * 0.5) * 3.8
			front_view_mix = lerpf(0.96, 0.26, hu)
			yaw_signed = front_view_mix
			limb_z_swapped = hu < 0.28
			visual_width = lerpf(0.90, 0.97, hu)
		else:
			var tu := (u - 0.78) / 0.22
			current_stage = "tail_follow"
			head_lead_25d = lerpf(0.22, 0.0, tu)
			front_view_mix = lerpf(0.26, 0.0, tu)
			yaw_signed = front_view_mix
			visual_width = lerpf(0.97, 1.0, tu)
	else:
		visual_facing_sign = 1.0 if desired_right else -1.0
		visual_width = 1.0
		current_stage = "idle"

	return {
		"stage": current_stage,
		"facing_sign": visual_facing_sign,
		"facing_scale": visual_facing_sign * visual_width,
		"visual_width": visual_width,
		"head_lead_25d": head_lead_25d,
		"front_step_lift": front_step_lift,
		"hind_step_lift": hind_step_lift,
		"chest_yaw_offset": chest_yaw_offset,
		"front_view_mix": front_view_mix,
		"yaw_signed": yaw_signed,
		"limb_z_swapped": limb_z_swapped,
		"started_turn": started_turn,
		"midpoint_flipped": midpoint_flipped,
		"is_turning": turn_timer > 0.0
	}
