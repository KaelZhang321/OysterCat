class_name EventDirector
extends RefCounted

## Implements ALL 7 Dynamic Desktop Events from PRD Section 2.3 M5 & Section 3.2:
## 1. mouse_raid      2. moth_flutter     3. mystery_box     4. happy_zoomies
## 5. thunderstorm    6. stray_visitor    7. focus_gift

const ALL_EVENT_TYPES := [
	"mouse_raid",
	"moth_flutter",
	"mystery_box",
	"happy_zoomies",
	"thunderstorm",
	"stray_visitor",
	"focus_gift"
]

static func compute_mouse_chase_prob(cat: Dictionary, has_brave_ally_chasing: bool) -> float:
	var ally_bonus := 0.20 if has_brave_ally_chasing else 0.0
	var p_courage := float(cat["personality"]["courage"])
	var g_courage := float(cat["growth"]["courage"])
	return clampf(0.55 + 0.008 * p_courage + 0.004 * g_courage + ally_bonus, 0.10, 0.98)

static func compute_mouse_catch_prob(cat: Dictionary, player_assisted: bool, has_agility_furniture: bool) -> float:
	var player_bonus := 0.18 if player_assisted else 0.0
	var toy_bonus := 0.10 if has_agility_furniture else 0.0
	var agility := float(cat["growth"]["agility"])
	var energy := float(cat["needs"]["energy"])
	return clampf(0.35 + 0.0045 * agility + 0.002 * energy + player_bonus + toy_bonus, 0.15, 0.95)

static func spawn_event(event_type: String, world_width: float, world_height: float, rng: RandomNumberGenerator, stray_pool: Array = []) -> Dictionary:
	match event_type:
		"mouse_raid":
			var from_left := rng.randf() < 0.5
			var start_x := 28.0 if from_left else (world_width - 28.0)
			var vx := rng.randf_range(165.0, 225.0) * (1.0 if from_left else -1.0)
			return {
				"type": "mouse_raid",
				"x": start_x,
				"y": 0.0,
				"vx": vx,
				"vy": 0.0,
				"time_remaining": 19.0,
				"max_duration": 19.0,
				"player_assisted": false,
				"resolved": false
			}
		"mystery_box":
			return {
				"type": "mystery_box",
				"x": rng.randf_range(140.0, maxf(240.0, world_width - 140.0)),
				"y": minf(world_height * 0.58, 420.0),
				"vx": 0.0,
				"vy": -125.0,
				"time_remaining": 32.0,
				"max_duration": 32.0,
				"resolved": false
			}
		"moth_flutter":
			return {
				"type": "moth_flutter",
				"x": rng.randf_range(140.0, maxf(240.0, world_width - 140.0)),
				"y": rng.randf_range(120.0, minf(260.0, world_height * 0.45)),
				"vx": rng.randf_range(-95.0, 95.0),
				"vy": rng.randf_range(-35.0, 35.0),
				"time_remaining": 18.0,
				"max_duration": 18.0,
				"resolved": false
			}
		"happy_zoomies":
			return {
				"type": "happy_zoomies",
				"x": world_width * 0.5,
				"y": 0.0,
				"vx": 0.0,
				"vy": 0.0,
				"time_remaining": 9.0,
				"max_duration": 9.0,
				"resolved": false
			}
		"thunderstorm":
			return {
				"type": "thunderstorm",
				"x": world_width * 0.5,
				"y": 0.0,
				"vx": 0.0,
				"vy": 0.0,
				"time_remaining": 24.0,
				"max_duration": 24.0,
				"next_flash": 2.5,
				"flash_alpha": 0.0,
				"resolved": false
			}
		"stray_visitor":
			var roster := stray_pool if not stray_pool.is_empty() else Catalogs.stray_visitor_roster()
			var picked: Dictionary = roster[rng.randi() % roster.size()]
			var from_left := rng.randf() < 0.5
			var target_x := rng.randf_range(180.0, maxf(300.0, world_width - 180.0))
			return {
				"type": "stray_visitor",
				"stray_id": str(picked["id"]),
				"stray_name": str(picked["name"]),
				"skin_id": str(picked["skin_id"]),
				"stray_data": picked,
				"x": 30.0 if from_left else (world_width - 30.0),
				"y": 0.0,
				"target_x": target_x,
				"vx": 75.0 * (1.0 if from_left else -1.0),
				"vy": 0.0,
				"time_remaining": 40.0,
				"max_duration": 40.0,
				"fed_this_visit": false,
				"resolved": false
			}
		"focus_gift":
			return {
				"type": "focus_gift",
				"x": rng.randf_range(180.0, maxf(300.0, world_width - 180.0)),
				"y": 0.0,
				"vx": 0.0,
				"vy": 0.0,
				"time_remaining": 35.0,
				"max_duration": 35.0,
				"resolved": false
			}
		_:
			return {}

static func pick_weighted_event(has_stray_attractor: bool, rng: RandomNumberGenerator) -> String:
	var table := [
		["mouse_raid", 34],
		["mystery_box", 20],
		["moth_flutter", 16],
		["happy_zoomies", 10],
		["thunderstorm", 10],
		["stray_visitor", 22 if has_stray_attractor else 10]
	]
	var total := 0
	for item in table:
		total += int(item[1])
	var roll := rng.randi_range(0, total - 1)
	for item in table:
		roll -= int(item[1])
		if roll < 0:
			return str(item[0])
	return "mouse_raid"
