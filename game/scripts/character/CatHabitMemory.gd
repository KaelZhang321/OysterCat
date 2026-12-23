class_name CatHabitMemory
extends RefCounted

## Module 5: Feline Life Ritual Micro-Cycles, Unilateral Acoustic Radar Ears & Spatial Habit Memory
## Upgrades the cat from isolated animations into a living desktop companion with memory & personal habits:
##   1. Spatial Comfort Habit Memory: remembers favorite napping corners / sunspots / window perches in cat["habit_memory"]
##   2. Multi-Step Life Ritual Queues: e.g. Sunspot Approach -> Knead/Nestle (3s) -> Curl-Up Sleep
##   3. Unilateral Acoustic Radar Ears: sudden cursor/desktop motion bursts swivel ONLY the stimulus-side ear 25..38 deg!

const MAX_SPOTS := 6
const MERGE_RADIUS_NORM := 0.09 # Spots within 9% screen width merge into the same favorite throne

## Records a comfortable rest/bask moment into cat["habit_memory"]["spots"] (persisted cleanly in save_data!).
static func record_comfort_spot(cat: Dictionary, x_px: float, world_width: float, spot_kind: String, comfort_gain: float = 1.0) -> void:
	var ww := maxf(200.0, world_width)
	var x_norm := clampf(x_px / ww, 0.06, 0.94)
	var mem: Dictionary = cat.get("habit_memory", {})
	if not mem.has("spots") or typeof(mem["spots"]) != TYPE_ARRAY:
		mem["spots"] = []
	var spots: Array = mem["spots"]

	# Merge into an existing nearby spot if within MERGE_RADIUS_NORM
	var merged := false
	for sp in spots:
		if typeof(sp) != TYPE_DICTIONARY:
			continue
		if absf(float(sp.get("x_norm", 0.5)) - x_norm) <= MERGE_RADIUS_NORM:
			var visits := int(sp.get("visits", 1)) + 1
			sp["x_norm"] = lerpf(float(sp["x_norm"]), x_norm, 1.0 / float(visits))
			sp["comfort"] = minf(100.0, float(sp.get("comfort", 1.0)) + comfort_gain)
			sp["visits"] = visits
			sp["kind"] = spot_kind
			merged = true
			break

	if not merged:
		spots.append({
			"x_norm": x_norm,
			"comfort": clampf(comfort_gain, 0.5, 100.0),
			"visits": 1,
			"kind": spot_kind
		})
		if spots.size() > MAX_SPOTS:
			# Evict least comfortable spot
			var worst_idx := 0
			for i in range(1, spots.size()):
				if float(spots[i].get("comfort", 0.0)) < float(spots[worst_idx].get("comfort", 0.0)):
					worst_idx = i
			spots.remove_at(worst_idx)

	mem["spots"] = spots
	cat["habit_memory"] = mem

## Returns the cat's favorite remembered comfort throne (or empty Dictionary if not yet established).
static func get_favorite_spot(cat: Dictionary, world_width: float) -> Dictionary:
	var mem: Dictionary = cat.get("habit_memory", {})
	var spots: Array = mem.get("spots", [])
	if spots.is_empty():
		return {}
	var best: Dictionary = {}
	var best_score := -1.0
	for sp in spots:
		if typeof(sp) != TYPE_DICTIONARY:
			continue
		var score := float(sp.get("comfort", 0.0)) * (1.0 + minf(2.0, float(sp.get("visits", 1)) * 0.15))
		if score > best_score:
			best_score = score
			best = sp
	if best.is_empty() or int(best.get("visits", 0)) < 2:
		return {}
	var ww := maxf(200.0, world_width)
	return {
		"x": clampf(float(best["x_norm"]) * ww, 75.0, maxf(140.0, ww - 75.0)),
		"x_norm": float(best["x_norm"]),
		"comfort": float(best["comfort"]),
		"visits": int(best["visits"]),
		"kind": str(best.get("kind", "sleep"))
	}

## Enqueues a multi-step feline ritual chain onto cat["ritual_queue"] (e.g. Sunspot -> Knead -> Sleep!).
static func enqueue_sunlight_nap_ritual(cat: Dictionary, sunspot_x: float) -> void:
	cat["ritual_queue"] = [
		{"state": "knead", "duration": 3.2, "target_x": sunspot_x, "bubble": "先踩踩找个最暖和的姿势~"},
		{"state": "sun_sprawl", "duration": 9.5, "target_x": sunspot_x, "bubble": "暖洋洋摊平晒太阳~"},
		{"state": "sleep", "duration": 14.0, "target_x": sunspot_x, "bubble": "zzZ..."}
	]

## Pops the next pending ritual step if one exists; returns empty Dictionary when queue is empty.
static func pop_next_ritual_step(cat: Dictionary) -> Dictionary:
	var q: Array = cat.get("ritual_queue", [])
	if q.is_empty():
		return {}
	var nxt: Variant = q.pop_front()
	cat["ritual_queue"] = q
	return nxt if typeof(nxt) == TYPE_DICTIONARY else {}

## Evaluates Unilateral Acoustic Radar Ear Angles (Left/Right deg) from sudden cursor/motion bursts!
## When a sudden sound/motion occurs on one side of the cat, ONLY the stimulus-side ear rotates 24..36 deg
## toward the source while the opposite ear remains calm and undisturbed!
static func evaluate_unilateral_radar_ears(
	cursor_local: Vector2,
	prev_cursor_local: Vector2,
	dt: float,
	cat_pos: Vector2,
	facing_sign: float,
	prev_l_deg: float,
	prev_r_deg: float
) -> Vector2:
	var cdt := maxf(0.004, dt)
	var cursor_speed := cursor_local.distance_to(prev_cursor_local) / cdt
	var rel := cursor_local - cat_pos
	var dist := rel.length()
	var local_dx := rel.x * (1.0 if facing_sign >= 0.0 else -1.0)

	var decay := exp(-cdt * 4.5)
	var out_l := prev_l_deg * decay
	var out_r := prev_r_deg * decay

	# Sudden nearby desktop acoustic/motion burst -> unilateral stimulus-side radar ear swivel!
	if cursor_speed > 420.0 and dist < 440.0 and dist > 22.0:
		var intensity := clampf((cursor_speed - 420.0) / 900.0, 0.35, 1.0) * clampf(1.0 - dist / 480.0, 0.35, 1.0)
		var swivel := 26.0 + intensity * 12.0 # 26..38 degrees authentic feline pinna rotation!
		if local_dx < -12.0:
			# Stimulus on cat's left/rear side -> swivel ONLY left ear outward/back!
			out_l = -swivel
			out_r *= 0.35
		elif local_dx > 12.0:
			# Stimulus on cat's right/front side -> swivel ONLY right ear toward source!
			out_r = swivel
			out_l *= 0.35
	return Vector2(out_l, out_r)
