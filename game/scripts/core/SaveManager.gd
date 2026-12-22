class_name SaveManager
extends RefCounted

## Atomic versioned save/load with backup rotation + Steam Cloud mirror.

const SAVE_PATH := "user://oystercat_save_v2.json"
const BACKUP_PATH := "user://oystercat_save_v2.bak.json"
const CLOUD_FILE := "oystercat_save_v2.json"

static func make_starter_save(world_width: float = 1440.0) -> Dictionary:
	var cat_id := "cat_starter_01"
	var now_unix := int(Time.get_unix_time_from_system())
	var starter_cat := {
		"id": cat_id,
		"name": "赛博阿努比斯",
		"skin_id": "cyber_egyptian",
		"body_condition": 5.0,
		"body_type_override": "auto",
		"pet_arousal": 0.0,
		"accessories": [],
		"personality": Personality.create(-16.0, 28.0, 18.0, 24.0, 18.0),
		"needs": {"hunger": 86.0, "mood": 88.0, "energy": 92.0, "hygiene": 92.0},
		"growth": {"agility": 22.0, "courage": 20.0, "curiosity": 24.0, "bond_points": 20.0},
		"adopted_unix": now_unix,
		"care_mistakes": 0,
		"neglect_seconds": 0.0,
		"is_sick": false,
		"is_away_exploring": false,
		"is_typing_mode": false,
		"state": "idle",
		"state_timer": 2.5,
		"x": clampf(world_width * 0.36, 160.0, world_width - 160.0),
		"y": 0.0,
		"target_x": clampf(world_width * 0.36, 160.0, world_width - 160.0),
		"target_y": 0.0,
		"facing_right": true,
		"active_furniture_id": "",
		"bubble": "喵~ 新桌面真宽敞!",
		"bubble_timer": 4.5,
		"cooldowns": {},
		"mice_caught": 0,
		"mice_missed": 0
	}

	return {
		"schema_version": 2,
		"fish_coins": 200,
		"total_fish_earned": 200,
		"magic_furballs": 3,
		"cats": [starter_cat],
		"owned_furniture": ["cardboard_box", "food_bowl"],
		"placed_furniture": [
			{"id": "f_box_1", "def_id": "cardboard_box", "x": clampf(world_width * 0.16, 100.0, world_width - 120.0)},
			{"id": "f_bowl_1", "def_id": "food_bowl", "x": clampf(world_width * 0.56, 220.0, world_width - 120.0)}
		],
		"owned_skins": ["cyber_egyptian", "obsidian_night", "ginger_sun"],
		"custom_skins": [],
		"owned_accessories": ["red_bell"],
		"unlocked_achievements": [],
		"keepsakes": {}, # id -> count
		"postcards": [],
		"stray_bonds": {}, # stray_id -> 0..100
		"stray_recruited": [],
		"journal": [
			{
				"unix": now_unix,
				"cat_name": "煤球",
				"icon": "🐾",
				"message": "煤球正式入住你的桌面猫窝（贴心位于 Dock 上方），期待和你一起摸鱼与抓老鼠！"
			}
		],
		"onboarding_step": 0, # 0..3 active, 4 = completed
		"daily_quests": DailyQuests.generate_daily_set(DailyQuests.today_key()),
		"home_level_claimed": 1,
		"furniture_states": {"lamp_on": true, "vacuum_turbo": false},
		"settings": {
			"language": "zh",
			"overlay_level": "above_dock",
			"allow_free_roam": true,
			"allow_window_perching": true,
			"time_of_day_override": "auto",
			"ghost_opacity": 0.55,
			"event_frequency": "standard", # paused, low, standard, lively
			"sfx_enabled": true,
			"sfx_volume": 0.7,
			"purr_vol": 0.0,
			"rain_vol": 0.0,
			"fire_vol": 0.0,
			"battery_saver_fps": false,
			"show_perf_hud": false,
			"screen_index": 0,
			"hotkey_ghost": "G",
			"hotkey_boss": "H",
			"hotkey_snapshot": "S",
			"hotkey_recall": "R"
		},
		"stats": {
			"pets": 0,
			"feedings": 0,
			"groomings": 0,
			"mice_caught": 0,
			"mice_missed": 0,
			"mouse_assists": 0,
			"boxes_opened": 0,
			"moths_caught": 0,
			"thunder_comforts": 0,
			"zoomies_seen": 0,
			"strays_met": 0,
			"brave_ally_saves": 0,
			"keystrokes_mirrored": 0,
			"pomodoros_completed": 0,
			"play_seconds": 0.0
		},
		"last_saved_unix": now_unix
	}

static func load_save(world_width: float = 1440.0, custom_path: String = "") -> Dictionary:
	var path := custom_path if not custom_path.is_empty() else SAVE_PATH
	var raw := ""

	if custom_path.is_empty() and SteamAdapter != null and SteamAdapter.steam_available:
		raw = SteamAdapter.cloud_read_text(CLOUD_FILE)

	if raw.is_empty() and FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			raw = f.get_as_text()
			f.close()

	if raw.is_empty() and custom_path.is_empty() and FileAccess.file_exists(BACKUP_PATH):
		var fb := FileAccess.open(BACKUP_PATH, FileAccess.READ)
		if fb != null:
			raw = fb.get_as_text()
			fb.close()

	if not raw.is_empty():
		var parsed = JSON.parse_string(raw)
		if typeof(parsed) == TYPE_DICTIONARY and parsed.has("cats") and not (parsed["cats"] as Array).is_empty():
			return _migrate_and_fill_defaults(parsed, world_width)

	return make_starter_save(world_width)

static func write_save(data: Dictionary, custom_path: String = "") -> bool:
	var path := custom_path if not custom_path.is_empty() else SAVE_PATH
	var payload := data.duplicate(true)
	payload["last_saved_unix"] = int(Time.get_unix_time_from_system())
	var text := JSON.stringify(payload, "\t")

	# Rotate previous save to backup before writing
	if custom_path.is_empty() and FileAccess.file_exists(path):
		var prev := FileAccess.open(path, FileAccess.READ)
		if prev != null:
			var prev_text := prev.get_as_text()
			prev.close()
			var bak := FileAccess.open(BACKUP_PATH, FileAccess.WRITE)
			if bak != null:
				bak.store_string(prev_text)
				bak.close()

	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()

	if custom_path.is_empty() and SteamAdapter != null and SteamAdapter.steam_available:
		SteamAdapter.cloud_write_text(CLOUD_FILE, text)

	return true

static func _migrate_and_fill_defaults(loaded: Dictionary, world_width: float) -> Dictionary:
	var defaults := make_starter_save(world_width)
	for k in defaults.keys():
		if not loaded.has(k):
			loaded[k] = defaults[k]
	var def_settings: Dictionary = defaults["settings"]
	for sk in def_settings.keys():
		if not loaded["settings"].has(sk):
			loaded["settings"][sk] = def_settings[sk]
	var def_stats: Dictionary = defaults["stats"]
	for stk in def_stats.keys():
		if not loaded["stats"].has(stk):
			loaded["stats"][stk] = def_stats[stk]
	if loaded.has("owned_skins") and not (loaded["owned_skins"] as Array).has("cyber_egyptian"):
		(loaded["owned_skins"] as Array).append("cyber_egyptian")
	for c in loaded.get("cats", []):
		if typeof(c) == TYPE_DICTIONARY:
			if not c.has("body_condition"):
				c["body_condition"] = 5.0
			if not c.has("body_type_override"):
				c["body_type_override"] = "auto"
			if not c.has("pet_arousal"):
				c["pet_arousal"] = 0.0
	return loaded
