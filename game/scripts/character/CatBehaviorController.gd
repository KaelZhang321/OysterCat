class_name CatBehaviorController
extends RefCounted

## Standalone Autonomous Behavior Arbitration & Anti-Deadlock Controller (Code Review P1-5 & Spec Section 7)
## Separates P0-P5 behavior priority, Ethological Markov transitions, UtilityAI dispatch,
## and state-duration watchdog out of GameManager._step_cat().

enum Priority {
	P0_SAFETY = 0,      # Falling, out-of-bounds, collision recovery
	P1_USER = 1,        # Drag, pet, feed, active toys
	P2_GOAL = 2,        # Mouse raid, window climb, elevated perch hop-off
	P3_EXPLORE = 3,     # Patrol, walk to sunlight, seek furniture
	P4_DAILY = 4,       # Sit, loaf, sleep, groom, stretch, belly_bask, chase_tail
	P5_MICRO = 5        # Idle micro-behaviors
}

const MAX_STATE_DURATION_SEC := 45.0 # Anti-deadlock watchdog ceiling

static func priority_for_state(state: String) -> int:
	if state in ["falling", "away_exploring"]:
		return Priority.P0_SAFETY
	if state in ["picked_up", "head_pat", "belly_roll", "chin_scratch", "bunny_kick", "eat", "drink_water", "typing_desk"]:
		return Priority.P1_USER
	if state in ["pounce_prep", "chase_mouse", "approach_window_climb", "approach_tree_climb", "climb_wall", "climb_tree", "vault_onto_perch", "scared_hide"]:
		return Priority.P2_GOAL
	if state in ["walk", "run", "zoomies", "perch_window", "perch_high", "ride_vacuum"]:
		return Priority.P3_EXPLORE
	if state in ["idle"]:
		return Priority.P5_MICRO
	return Priority.P4_DAILY

## Guards against state-timer NaN, negative runaway, or infinite stuck states.
static func enforce_watchdog(cat: Dictionary) -> bool:
	var st := str(cat.get("state", "idle"))
	var t := float(cat.get("state_timer", 0.0))
	if is_nan(t) or is_inf(t) or t > MAX_STATE_DURATION_SEC:
		cat["state_timer"] = clampf(6.0, 1.0, MAX_STATE_DURATION_SEC)
		return true
	if st.is_empty():
		cat["state"] = "idle"
		cat["state_timer"] = 3.0
		return true
	return false

## Decides next autonomous behavior when state_timer expires:
## 1) Elevated perch safe jump-off (P2)
## 2) Ethological Markov follow-ups (nap -> stretch/yawn, meal -> face_wash)
## 3) UtilityAI weighted softmax selection with EnvironmentController surfaces & sunlight
static func choose_next_behavior(
	cat: Dictionary,
	placed_furniture: Array,
	world_width: float,
	allow_free_roam: bool,
	hour_of_day: int,
	rng: RandomNumberGenerator,
	window_perch_edges: Array,
	allow_window_perching: bool,
	sunspot_x: float
) -> Dictionary:
	var st := str(cat.get("state", "idle"))

	# 1. Finishing elevated perch -> safe ballistic hop-off
	if st in ["perch_window", "perch_high", "ride_vacuum"] and float(cat.get("y", 0.0)) > 12.0:
		return {
			"kind": "hop_off",
			"state": "falling",
			"vy": 175.0,
			"vx": 115.0 if bool(cat.get("facing_right", true)) else -115.0,
			"bubble": "纵身一跃~"
		}

	# 2. Ethological Markov Chains (Stanton 2015)
	if st in ["sleep", "sun_sprawl", "loaf"] and rng.randf() < 0.60:
		var wake_st := "stretch" if rng.randf() < 0.72 else "yawn"
		return {
			"kind": "markov",
			"state": wake_st,
			"duration": 4.2 if wake_st == "stretch" else 2.2,
			"target_x": float(cat["x"]),
			"target_y": 0.0,
			"furniture_id": "",
			"bubble": "睡醒伸个大懒腰~" if wake_st == "stretch" else "哈欠~"
		}

	if st in ["eat", "drink_water"] and rng.randf() < 0.65:
		return {
			"kind": "markov",
			"state": "face_wash",
			"duration": 4.6,
			"target_x": float(cat["x"]),
			"target_y": 0.0,
			"furniture_id": "",
			"bubble": "吃饱擦擦胡须~"
		}

	# 3. UtilityAI Softmax Decision
	var dec := UtilityAI.decide_next_action(
		cat,
		placed_furniture,
		world_width,
		allow_free_roam,
		hour_of_day,
		rng,
		window_perch_edges,
		allow_window_perching,
		sunspot_x
	)
	dec["kind"] = "utility"
	return dec
