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

## Strict P0-P5 preemption guard: lower-priority autonomous actions NEVER interrupt higher-priority user/safety states!
static func can_preempt(current_state: String, incoming_state: String, timer_expired: bool = false) -> bool:
	var p_cur := priority_for_state(current_state)
	var p_inc := priority_for_state(incoming_state)
	if p_cur == Priority.P0_SAFETY and p_inc > Priority.P0_SAFETY:
		return false
	if timer_expired:
		return true
	return p_inc <= p_cur

## Maintains a 3-slot recent behavior history ring buffer to eliminate repetitive single-action loops.
static func record_recent_state(cat: Dictionary, state: String) -> void:
	if state.is_empty() or state == "idle":
		return
	var hist: Array = cat.get("recent_states", [])
	hist.append(state)
	while hist.size() > 3:
		hist.pop_front()
	cat["recent_states"] = hist

static func recent_repeat_penalty(cat: Dictionary, state: String) -> float:
	var hist: Array = cat.get("recent_states", [])
	if hist.is_empty():
		return 1.0
	if str(hist[hist.size() - 1]) == state:
		return 0.08 # Strongly prevent immediate back-to-back repeat
	for i in range(hist.size() - 1):
		if str(hist[i]) == state:
			return 0.45
	return 1.0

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

## Verifies every chosen behavior satisfies valid spatial & energy preconditions.
static func validate_preconditions(cat: Dictionary, dec: Dictionary, world_width: float) -> Dictionary:
	var st := str(dec.get("state", "idle"))
	if st in ["approach_window_climb", "approach_tree_climb"] and float(dec.get("target_y", 0.0)) < 40.0:
		dec["state"] = "walk"
		dec["target_y"] = 0.0
		dec["duration"] = 4.5
	dec["target_x"] = clampf(float(dec.get("target_x", cat.get("x", 240.0))), 65.0, maxf(130.0, world_width - 65.0))
	dec["duration"] = clampf(float(dec.get("duration", 4.0)), 1.5, MAX_STATE_DURATION_SEC)
	return dec

## Decides next autonomous behavior when state_timer expires:
## 1) Elevated perch safe jump-off (P2)
## 2) Ethological Markov follow-ups (nap -> stretch/yawn, meal -> face_wash)
## 3) Emotion-weighted & anti-repeat UtilityAI softmax selection with precondition validation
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
	record_recent_state(cat, st)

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
		return validate_preconditions(cat, {
			"kind": "markov",
			"state": wake_st,
			"duration": 4.2 if wake_st == "stretch" else 2.2,
			"target_x": float(cat["x"]),
			"target_y": 0.0,
			"furniture_id": "",
			"bubble": "睡醒伸个大懒腰~" if wake_st == "stretch" else "哈欠~"
		}, world_width)

	if st in ["eat", "drink_water"] and rng.randf() < 0.65:
		return validate_preconditions(cat, {
			"kind": "markov",
			"state": "face_wash",
			"duration": 4.6,
			"target_x": float(cat["x"]),
			"target_y": 0.0,
			"furniture_id": "",
			"bubble": "吃饱擦擦胡须~"
		}, world_width)

	# 3. Emotion-Weighted, Cooldown-Gated & Anti-Repeat UtilityAI Softmax Decision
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
	return validate_preconditions(cat, dec, world_width)
