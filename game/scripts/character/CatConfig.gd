class_name CatConfig
extends RefCounted

## Unified Parameter Center for the Desktop Cat Character Engine (Spec Section 11.1)
## Centralizes appearance, gait cycles, transition durations, facial micro-motion, and behavior toggles.

const BASE_VISUAL_SCALE := 1.35

const APPEARANCE := {
	"head_scale": 0.85,
	"head_cheek_scale": 0.84,
	"body_length": 1.0,
	"body_height": 1.0,
	"leg_length": 1.0,
	"tail_length": 1.0,
	"far_depth_offset": Vector2(-5.8, -2.2),
	"far_ground_y": -6.0,
	"near_ground_y": -1.5,
	"base_half_wheelbase": 20.5
}

const MOVEMENT := {
	"walk_speed": 58.0,
	"min_walk_speed": 28.0,
	"trot_speed": 142.0,
	"chase_speed": 185.0,
	"max_sprint_speed": 215.0,
	"trot_speed_threshold": 115.0,
	"gallop_speed_threshold": 165.0,
	"walk_cycle_px": 40.0,
	"trot_cycle_px": 46.0,
	"gallop_cycle_px": 54.0,
	"walk_duty": 0.70,
	"trot_duty": 0.56,
	"gallop_duty": 0.26, # Authentic feline sprint duty -> produces two 0-paw flight suspension phases!
	"walk_lift": 4.8,
	"trot_lift": 6.8,
	"gallop_lift": 10.2,
	"body_bounce": 0.72,
	"head_stability": 0.93
}

const TRANSITIONS := {
	"default": 0.38,
	"walk": 0.30,
	"run": 0.24,
	"sit": 0.46,
	"loaf": 0.52,
	"sun_sprawl": 0.62,
	"belly_up": 0.68,
	"bunny_kick": 0.28,
	"sleep": 0.74,
	"stretch": 0.44,
	"chase_tail_c": 0.34,
	"climb_vertical": 0.38
}

const ANIMATION := {
	"turn_duration": 0.34,
	"tail_inertia": 0.55,
	"tail_max_bend_rad": 0.56, # ~32 deg per vertebra (FABRIK constraint)
	"breathing_amp": 0.022,
	"blink_min_sec": 3.2,
	"blink_max_sec": 6.8,
	"slow_blink_sec": 0.95,
	"polygon_morph_points": 44
}

const BEHAVIOR := {
	"enable_autonomous_behavior": true,
	"enable_tail_chasing": true,
	"enable_grooming": true,
	"enable_sleeping": true,
	"enable_sunbathing": true,
	"enable_window_climbing": true
}

static func transition_duration_for(target_torso_pose: String) -> float:
	return float(TRANSITIONS.get(target_torso_pose, float(TRANSITIONS["default"])))
