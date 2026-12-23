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
		"revision": 1,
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

static var last_cloud_write_ok: bool = true
static var last_error: String = ""

static func _backup_path_for(path: String, custom_path: String) -> String:
	return BACKUP_PATH if custom_path.is_empty() else (path + ".bak")

static func _canonicalize(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var fv: float = v
			if is_finite(fv) and absf(fv - roundf(fv)) < 0.000001 and absf(fv) < 9007199254740991.0:
				return int(round(fv))
			return snappedf(fv, 0.0001)
		TYPE_DICTIONARY:
			var out_d := {}
			var keys: Array = (v as Dictionary).keys()
			keys.sort()
			for k in keys:
				out_d[k] = _canonicalize(v[k])
			return out_d
		TYPE_ARRAY:
			var out_a := []
			for item in v:
				out_a.append(_canonicalize(item))
			return out_a
	return v

static func _compute_checksum(payload: Dictionary) -> String:
	var copy := payload.duplicate(true)
	copy.erase("checksum")
	var canonical := JSON.stringify(_canonicalize(copy), "", true)
	return canonical.sha256_text()

static func _parse_valid_save(raw: String) -> Dictionary:
	if raw.strip_edges().is_empty():
		return {}
	var j := JSON.new()
	if j.parse(raw) != OK:
		return {}
	var parsed = j.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = parsed
	if not d.has("cats") or typeof(d["cats"]) != TYPE_ARRAY or (d["cats"] as Array).is_empty():
		return {}
	if d.has("checksum") and not str(d["checksum"]).is_empty():
		var expected := _compute_checksum(d)
		if str(d["checksum"]) != expected:
			return {}
	return d

static func _read_file_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var txt := f.get_as_text()
	f.close()
	return txt

static func _is_newer_save(a: Dictionary, b: Dictionary) -> bool:
	var rev_a := int(a.get("revision", 0))
	var rev_b := int(b.get("revision", 0))
	if rev_a != rev_b:
		return rev_a > rev_b
	return int(a.get("last_saved_unix", 0)) > int(b.get("last_saved_unix", 0))

static func load_save(world_width: float = 1440.0, custom_path: String = "") -> Dictionary:
	var path := custom_path if not custom_path.is_empty() else SAVE_PATH
	var bak_path := _backup_path_for(path, custom_path)

	# Arbitrate across local main, local backup, and Steam Cloud: pick the NEWEST valid & checksum-verified save!
	var candidates: Array[Dictionary] = []
	var local_main := _parse_valid_save(_read_file_text(path))
	if not local_main.is_empty():
		candidates.append(local_main)
	var local_bak := _parse_valid_save(_read_file_text(bak_path))
	if not local_bak.is_empty():
		candidates.append(local_bak)
	if custom_path.is_empty() and SteamAdapter != null and SteamAdapter.steam_available:
		var cloud_d := _parse_valid_save(SteamAdapter.cloud_read_text(CLOUD_FILE))
		if not cloud_d.is_empty():
			candidates.append(cloud_d)

	if not candidates.is_empty():
		var best: Dictionary = candidates[0]
		for i in range(1, candidates.size()):
			if _is_newer_save(candidates[i], best):
				best = candidates[i]
		return _migrate_and_fill_defaults(best, world_width)

	return make_starter_save(world_width)

## True Atomic Save Pipeline:
## 1) Write full payload + monotonic revision + SHA-256 checksum to same-dir .tmp
## 2) Flush, close, re-read & verify byte length > 0 + JSON + checksum
## 3) Rotate existing valid main save to .bak
## 4) Atomically replace main file via DirAccess.rename_absolute(.tmp -> main)
## 5) Mirror to Steam Cloud ONLY after local atomic replacement succeeds!
static func write_save(data: Dictionary, custom_path: String = "", now_unix_override: int = -1) -> bool:
	last_error = ""
	var path := custom_path if not custom_path.is_empty() else SAVE_PATH
	var tmp_path := path + ".tmp"
	var bak_path := _backup_path_for(path, custom_path)

	var payload := data.duplicate(true)
	var next_rev := int(data.get("revision", 0)) + 1
	payload["revision"] = next_rev
	payload["last_saved_unix"] = now_unix_override if now_unix_override > 0 else int(Time.get_unix_time_from_system())
	payload["checksum"] = _compute_checksum(payload)
	var text := JSON.stringify(payload, "\t")

	# Step 1: Write temporary file
	var f_tmp := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f_tmp == null:
		last_error = "Failed to open tmp save file: %s" % tmp_path
		return false
	f_tmp.store_string(text)
	f_tmp.flush()
	f_tmp.close()

	# Step 2: Read-back & checksum verification BEFORE touching main save!
	var verify_raw := _read_file_text(tmp_path)
	if verify_raw.length() <= 0 or _parse_valid_save(verify_raw).is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
		last_error = "Temp save verification failed (corrupt or empty)"
		return false

	# Step 3: Rotate existing valid main save to .bak before atomic swap
	var abs_path := ProjectSettings.globalize_path(path)
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_bak := ProjectSettings.globalize_path(bak_path)
	if FileAccess.file_exists(path):
		var existing_raw := _read_file_text(path)
		if not _parse_valid_save(existing_raw).is_empty():
			var copy_err := DirAccess.copy_absolute(abs_path, abs_bak)
			if copy_err != OK:
				var fb := FileAccess.open(bak_path, FileAccess.WRITE)
				if fb != null:
					fb.store_string(existing_raw)
					fb.flush()
					fb.close()

	# Step 4: Same-directory atomic replace (.tmp -> main)
	var rename_err := DirAccess.rename_absolute(abs_tmp, abs_path)
	if rename_err != OK:
		DirAccess.remove_absolute(abs_tmp)
		last_error = "Atomic rename failed with error %d" % rename_err
		return false

	# Commit incremented revision back onto live in-memory save_data!
	data["revision"] = next_rev
	data["last_saved_unix"] = payload["last_saved_unix"]
	data["checksum"] = payload["checksum"]

	# Step 5: Steam Cloud mirror ONLY after local atomic swap succeeded
	if custom_path.is_empty() and SteamAdapter != null and SteamAdapter.steam_available:
		last_cloud_write_ok = SteamAdapter.cloud_write_text(CLOUD_FILE, text)

	return true

## Recursively normalizes a single cat dictionary so nested needs/growth/personality/scalar keys are NEVER missing.
static func normalize_cat(cat: Dictionary, world_width: float = 1440.0) -> Dictionary:
	var template: Dictionary = make_starter_save(world_width)["cats"][0]
	for k in template.keys():
		if not cat.has(k) or typeof(cat[k]) != typeof(template[k]):
			if typeof(template[k]) == TYPE_DICTIONARY or typeof(template[k]) == TYPE_ARRAY:
				cat[k] = template[k].duplicate(true)
			else:
				cat[k] = template[k]
	for nested_key in ["needs", "growth", "personality"]:
		var def_sub: Dictionary = template[nested_key]
		var cur_sub: Dictionary = cat[nested_key]
		for sk in def_sub.keys():
			if not cur_sub.has(sk):
				cur_sub[sk] = def_sub[sk]
	cat["x"] = clampf(float(cat["x"]), 55.0, maxf(120.0, world_width - 55.0))
	cat["y"] = maxf(0.0, float(cat["y"]))
	if not cat.has("vx"):
		cat["vx"] = 0.0
	if not cat.has("vy"):
		cat["vy"] = 0.0
	if not cat.has("prev_x"):
		cat["prev_x"] = float(cat["x"])
	if not cat.has("prev_y"):
		cat["prev_y"] = float(cat["y"])
	return cat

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
	for i in range(loaded.get("cats", []).size()):
		if typeof(loaded["cats"][i]) == TYPE_DICTIONARY:
			loaded["cats"][i] = normalize_cat(loaded["cats"][i], world_width)
	return loaded
