extends Node

## Central Game Simulation Orchestrator (Phase 0 + Phase 1 + Phase 2).
## Decoupled from Rendering & UI via signals; supports headless deterministic testing.

signal state_changed()
signal toast_pushed(title: String, subtitle: String, accent: String)
signal cat_vfx_requested(cat_id: String, vfx_type: String)
signal floating_text_requested(x: float, y_from_floor: float, text: String, color_hex: String)
signal cat_landed_impact(cat_id: String, impact_vy: float)
signal snapshot_requested(caption: String)
signal event_started(event_data: Dictionary)
signal event_ended(event_type: String)
signal achievement_unlocked(ach_data: Dictionary)

const MAX_CATS := 5
const ADOPT_COST := 180

var save_data: Dictionary = {}
var active_event: Dictionary = {}
var selected_cat_id: String = ""
var laser_active: bool = false
var laser_pos: Vector2 = Vector2.ZERO
var active_tool: String = "none" # "none", "feather_wand", "throw_treat", "throw_ball", "brush", "laser"
var feather_tip_local: Vector2 = Vector2.ZERO
var thrown_treats: Array[Dictionary] = []
var bouncy_balls: Array[Dictionary] = []
var vacuum_glide_offset: float = 0.0
var vacuum_vx: float = 0.0
var _prev_vacuum_offset: float = 0.0
var window_perch_edges: Array = []
var active_physics_surfaces: Array[Dictionary] = []
var sunspot_x: float = -1.0
var motion_debug_enabled: bool = false
var debug_paused: bool = false
var sim_clock: SimulationClock = SimulationClock.new()
var environment_ctrl: EnvironmentController = EnvironmentController.new()
var _feather_bat_cd: float = 0.0
var _brush_stroke_acc: Dictionary = {}
var _interact_vfx_acc: Dictionary = {}
var _prev_global_cursor: Vector2 = Vector2.ZERO
var _work_rhythm_acc: float = 0.0

# Typing companion pulse state
var typing_pulse: float = 0.0
var typing_left_paw: bool = true

# Pomodoro state
var pomo_running: bool = false
var pomo_total_sec: float = 25.0 * 60.0
var pomo_remaining_sec: float = 25.0 * 60.0

var world_width: float = 1440.0
var world_height: float = 820.0

var _rng := RandomNumberGenerator.new()
var _passive_fish_acc: float = 0.0
var _autosave_acc: float = 0.0
var _social_acc: float = 0.0
var _next_event_countdown: float = 180.0
var _custom_save_path: String = ""
var _initialized: bool = false

func _ready() -> void:
	_rng.randomize()
	if DisplayServer.get_name() == "headless":
		return
	initialize(Vector2(WindowController.usable_rect.size))
	WindowController.usable_area_changed.connect(_on_usable_area_changed)

func initialize(area_size: Vector2, custom_save_path: String = "", seed_val: int = -1) -> void:
	_custom_save_path = custom_save_path
	if seed_val >= 0:
		_rng.seed = seed_val
	world_width = maxf(480.0, area_size.x)
	world_height = maxf(300.0, area_size.y)
	save_data = SaveManager.load_save(world_width, _custom_save_path)
	if not (save_data["cats"] as Array).is_empty():
		selected_cat_id = str(save_data["cats"][0]["id"])
	_apply_settings_to_services()
	ensure_daily_quests_fresh()
	apply_gentle_offline_settlement(sim_clock.now_unix())
	_schedule_next_event()
	_initialized = true
	state_changed.emit()

func ensure_daily_quests_fresh() -> void:
	var today := sim_clock.date_key()
	var dq: Dictionary = save_data.get("daily_quests", {})
	if str(dq.get("date", "")) != today or (dq.get("quests", []) as Array).is_empty():
		save_data["daily_quests"] = DailyQuests.generate_daily_set(today)

func get_home_rating() -> Dictionary:
	return DailyQuests.compute_home_rating(save_data)

func claim_daily_quest(quest_id: String) -> bool:
	var dq: Dictionary = save_data.get("daily_quests", {})
	for q in dq.get("quests", []):
		if str(q["id"]) == quest_id and not bool(q["claimed"]) and int(q["progress"]) >= int(q["target"]):
			q["claimed"] = true
			var rf := int(q.get("reward_fish", 30))
			var rb := int(q.get("reward_furball", 0))
			earn_fish(rf)
			save_data["magic_furballs"] = int(save_data["magic_furballs"]) + rb
			if AudioManager != null:
				AudioManager.play_sfx("catch")
			push_toast("🎁 每日任务领奖！", "完成「%s」，获得 +%d 小鱼干%s" % [q["title"], rf, (" + %d 毛球" % rb) if rb > 0 else ""], "#22C55E")
			save_now()
			state_changed.emit()
			return true
	return false

func _record_daily(metric: String, delta: int = 1) -> void:
	ensure_daily_quests_fresh()
	if DailyQuests.record_progress(save_data["daily_quests"], metric, delta):
		for q in save_data["daily_quests"]["quests"]:
			if str(q["metric"]) == metric and int(q["progress"]) == int(q["target"]) and not bool(q["claimed"]):
				push_toast("✅ 每日任务可领奖！", "「%s」已达成，打开面板领取 +%d 小鱼干！" % [q["title"], int(q["reward_fish"])], "#FACC15")

func _check_home_level_up() -> void:
	var rating := get_home_rating()
	var lvl := int(rating["level"])
	var prev := int(save_data.get("home_level_claimed", 1))
	if lvl > prev:
		save_data["home_level_claimed"] = lvl
		var bonus := lvl * 35
		earn_fish(bonus)
		if AudioManager != null:
			AudioManager.play_sfx("achievement")
		push_toast("🏡 猫窝升级至 Lv.%d！" % lvl, "温馨度 %d，被动小鱼干收益提升至 %.0f%%（奖励 +%d 🐟）" % [int(rating["score"]), float(rating["passive_multiplier"]) * 100.0, bonus], "#38BDF8")

func _on_usable_area_changed(area: Rect2) -> void:
	world_width = maxf(480.0, area.size.x)
	world_height = maxf(300.0, area.size.y)
	for cat in save_data.get("cats", []):
		cat["x"] = clampf(float(cat["x"]), 60.0, world_width - 60.0)
		cat["target_x"] = clampf(float(cat["target_x"]), 60.0, world_width - 60.0)
	for f in save_data.get("placed_furniture", []):
		f["x"] = clampf(float(f["x"]), 60.0, world_width - 60.0)

func _physics_process(delta: float) -> void:
	if not _initialized or debug_paused or DisplayServer.get_name() == "headless":
		return
	var cursor := WindowController.get_local_mouse_position()
	step(delta, cursor, Time.get_datetime_dict_from_system()["hour"])

func _apply_settings_to_services() -> void:
	var s: Dictionary = save_data.get("settings", {})
	if Loc != null:
		Loc.set_language(str(s.get("language", "zh")))
	if AudioManager != null:
		AudioManager.sfx_enabled = bool(s.get("sfx_enabled", true))
		AudioManager.sfx_volume = float(s.get("sfx_volume", 0.7))
		AudioManager.set_ambient_volumes(
			float(s.get("purr_vol", 0.0)),
			float(s.get("rain_vol", 0.0)),
			float(s.get("fire_vol", 0.0))
		)
	if WindowController != null and DisplayServer.get_name() != "headless":
		WindowController.set_overlay_level(str(s.get("overlay_level", "above_dock")))
		WindowController.set_battery_saver(bool(s.get("battery_saver_fps", false)))

func apply_gentle_offline_settlement(now_unix: int) -> void:
	var last_saved := int(save_data.get("last_saved_unix", now_unix))
	var elapsed := maxf(0.0, float(now_unix - last_saved))
	if elapsed < 120.0:
		return
	var capped_hours := minf(12.0, elapsed / 3600.0)
	var has_auto_feed := has_placed_flag("auto_feed")
	var has_auto_clean := has_placed_flag("auto_clean")
	for cat in save_data["cats"]:
		var n: Dictionary = cat["needs"]
		if not has_auto_feed:
			n["hunger"] = maxf(24.0, float(n["hunger"]) - capped_hours * 4.5)
		if not has_auto_clean:
			n["hygiene"] = maxf(26.0, float(n["hygiene"]) - capped_hours * 2.5)
		n["mood"] = maxf(26.0, float(n["mood"]) - capped_hours * 3.0)
		n["energy"] = minf(100.0, float(n["energy"]) + capped_hours * 12.0)

	var bonus := mini(50, int(capped_hours * 6.0))
	if bonus > 0:
		earn_fish(bonus)
		push_toast("欢迎回来！", "你离开期间小猫乖乖看家，攒了 %d 小鱼干！" % bonus, "#F59E0B")

# --- Core Simulation Step (callable in real-time or headless tests) ---

func step(dt: float, cursor_local: Vector2 = Vector2.ZERO, hour_of_day: int = 14) -> void:
	var cdt := clampf(dt, 0.001, 0.25)
	save_data["stats"]["play_seconds"] = float(save_data["stats"]["play_seconds"]) + cdt
	typing_pulse = maxf(0.0, typing_pulse - cdt * 3.2)
	_feather_bat_cd = maxf(0.0, _feather_bat_cd - cdt)

	if laser_active or active_tool == "laser":
		laser_active = true
		laser_pos = cursor_local

	# Zero-permission global work-rhythm reactivity for Typing Desk Mode!
	# Detects real mouse movement bursts across Chrome/VS Code/Xcode so the typing cat types dynamically while you work.
	if cursor_local != Vector2.ZERO:
		if _prev_global_cursor != Vector2.ZERO:
			var move_dist := cursor_local.distance_to(_prev_global_cursor)
			if move_dist > 16.0:
				_work_rhythm_acc += minf(move_dist * 0.015, 1.0)
				if _work_rhythm_acc >= 1.0:
					_work_rhythm_acc = 0.0
					on_typing_beat(false) # silent gentle global rhythm pulse!
		_prev_global_cursor = cursor_local

	_step_pomodoro(cdt)

	# Passive companionship fish generation scaled by Pomodoro, Gaming Desk & Home Level!
	var home_mult := float(get_home_rating().get("passive_multiplier", 1.0))
	var mult := (1.5 if pomo_running else 1.0) * (1.2 if has_placed_def("gaming_desk") else 1.0) * home_mult
	_passive_fish_acc += cdt * mult
	if _passive_fish_acc >= 20.0:
		var gain := int(_passive_fish_acc / 20.0)
		_passive_fish_acc = fmod(_passive_fish_acc, 20.0)
		earn_fish(gain)

	_step_events(cdt, cursor_local)

	var has_auto_feed := has_placed_flag("auto_feed")
	var has_auto_clean := has_placed_flag("auto_clean")
	var fountain_scale := 0.75 if has_placed_def("water_fountain") else 1.0

	# Compute real moving platform velocity & rebuild authoritative physical collider table via EnvironmentController
	vacuum_vx = (vacuum_glide_offset - _prev_vacuum_offset) / maxf(0.001, cdt)
	_prev_vacuum_offset = vacuum_glide_offset
	environment_ctrl.update_environment(
		Vector2(world_width, world_height),
		world_height - 1.0,
		save_data["placed_furniture"],
		window_perch_edges,
		vacuum_glide_offset,
		vacuum_vx,
		sunspot_x,
		"afternoon" if (hour_of_day >= 11 and hour_of_day < 18) else ("morning" if hour_of_day >= 6 and hour_of_day < 11 else "night")
	)
	active_physics_surfaces = environment_ctrl.get_surfaces()

	# Snapshot pre-tick positions for smooth 60Hz -> 120Hz ProMotion physics interpolation!
	for cat_snap in save_data["cats"]:
		cat_snap["prev_x"] = float(cat_snap["x"])
		cat_snap["prev_y"] = float(cat_snap["y"])

	# Fixed-timestep physics sub-stepping (60 Hz) so all kinematics are deterministic & tunnel-free!
	var sub_rem := cdt
	var max_subs := 16
	var sub_idx := 0
	while sub_rem > 0.00001 and sub_idx < max_subs:
		var sdt := minf(sub_rem, CatPhysicsSolver.FIXED_DT)
		sub_rem -= sdt
		sub_idx += 1
		for i in range(save_data["cats"].size()):
			_step_cat(i, sdt, hour_of_day, has_auto_feed, has_auto_clean, fountain_scale)
		CatPhysicsSolver.apply_cat_separation(save_data["cats"], sdt, world_width)

	_social_acc += cdt
	if _social_acc >= 16.0:
		_social_acc = 0.0
		_check_multi_cat_social()

	_autosave_acc += cdt
	if _autosave_acc >= 30.0:
		_autosave_acc = 0.0
		save_now()
		_update_steam_rich_presence()

## Continuous long-horizon simulation step for genuine 72-hour & 30-day virtual-clock benchmarks!
## Advances sim_clock, needs decay, neglect accumulation, passive fish, events & AI continuously by dt_sec
## without manually faking neglect_seconds or calling earn_fish() shortcuts.
func step_simulated_seconds(dt_sec: float, cursor_local: Vector2 = Vector2.ZERO, hour_override: int = -1) -> void:
	var dt_full := maxf(0.01, dt_sec)
	var h := hour_override if hour_override >= 0 else sim_clock.current_hour()
	sim_clock.advance(dt_full)
	if dt_full <= 0.25:
		step(dt_full, cursor_local, h)
		return

	# Run 1 real physics/AI tick (0.25s) + apply exact remaining continuous time delta (dt_full - 0.25) to needs/economy/events
	step(0.25, cursor_local, h)
	var rem := dt_full - 0.25
	save_data["stats"]["play_seconds"] = float(save_data["stats"]["play_seconds"]) + rem

	var home_mult := float(get_home_rating().get("passive_multiplier", 1.0))
	var mult := (1.5 if pomo_running else 1.0) * (1.2 if has_placed_def("gaming_desk") else 1.0) * home_mult
	_passive_fish_acc += rem * mult
	if _passive_fish_acc >= 20.0:
		var gain := int(_passive_fish_acc / 20.0)
		_passive_fish_acc = fmod(_passive_fish_acc, 20.0)
		earn_fish(gain)

	var has_auto_feed := has_placed_flag("auto_feed")
	var has_auto_clean := has_placed_flag("auto_clean")
	var fountain_scale := 0.75 if has_placed_def("water_fountain") else 1.0
	for cat in save_data["cats"]:
		var needs: Dictionary = cat["needs"]
		var st := str(cat["state"])
		needs["hunger"] = maxf(0.0, float(needs["hunger"]) - rem * 0.0085 * fountain_scale)
		if has_auto_feed and float(needs["hunger"]) < 42.0:
			needs["hunger"] = minf(100.0, float(needs["hunger"]) + 38.0)
		needs["hygiene"] = maxf(0.0, float(needs["hygiene"]) - rem * (0.0012 if has_auto_clean else 0.0032))
		if st in ["sleep", "loaf", "cuddle_nap", "sun_sprawl"]:
			needs["energy"] = minf(100.0, float(needs["energy"]) + rem * 0.032)
		else:
			needs["energy"] = maxf(0.0, float(needs["energy"]) - rem * 0.0065)
		if float(needs["hunger"]) < 20.0 or float(needs["hygiene"]) < 20.0:
			needs["mood"] = maxf(0.0, float(needs["mood"]) - rem * 0.014)
		elif st in ["sleep", "play_box", "sun_sprawl", "belly_bask"]:
			needs["mood"] = minf(100.0, float(needs["mood"]) + rem * 0.010)
		if float(needs["hunger"]) < 12.0:
			cat["neglect_seconds"] = float(cat.get("neglect_seconds", 0.0)) + rem
		else:
			cat["neglect_seconds"] = maxf(0.0, float(cat.get("neglect_seconds", 0.0)) - rem * 2.0)
		if float(cat.get("neglect_seconds", 0.0)) >= 24.0 * 3600.0 and not bool(cat.get("is_away_exploring", false)):
			cat["is_away_exploring"] = true
			cat["state"] = "away_exploring"
			save_data["postcards"].append({
				"unix": sim_clock.now_unix(),
				"cat_name": cat["name"],
				"title": "%s 寄来了一张小区明信片 📮" % cat["name"],
				"body": "铲屎官太忙啦，我去楼下便利店蹭了一口猫粮！随时放小鱼干我就回家~"
			})
		cat["state_timer"] = maxf(0.0, float(cat["state_timer"]) - rem)
		CatBehaviorController.enforce_watchdog(cat)

func _step_pomodoro(dt: float) -> void:
	if not pomo_running:
		return
	pomo_remaining_sec -= dt
	if pomo_remaining_sec <= 0.0:
		pomo_running = false
		pomo_remaining_sec = pomo_total_sec
		save_data["stats"]["pomodoros_completed"] = int(save_data["stats"]["pomodoros_completed"]) + 1
		earn_fish(65)
		save_data["magic_furballs"] = int(save_data["magic_furballs"]) + 1
		grant_keepsake("clover_leaf")
		if not (save_data["cats"] as Array).is_empty():
			var c: Dictionary = save_data["cats"][0]
			c["growth"]["bond_points"] = float(c["growth"]["bond_points"]) + 18.0
			_set_bubble(c, "番茄钟完成! 送你幸运草🍀", 5.0)
			append_journal(str(c["name"]), "🍅", "陪你完成一整轮番茄钟专注，奖励 65 小鱼干、1 奇迹毛球与幸运四叶草！")
		if AudioManager != null:
			AudioManager.play_sfx("achievement")
		push_toast("🍅 专注达成！", "收获 65 小鱼干 + 奇迹毛球 + 桌面惊喜礼物！", "#22C55E")
		trigger_event("focus_gift")
		check_achievements()
		save_now()
		state_changed.emit()

func _step_cat(idx: int, dt: float, hour: int, has_auto_feed: bool, has_auto_clean: bool, fountain_scale: float) -> void:
	var cat: Dictionary = save_data["cats"][idx]

	# Tick bubble & action cooldowns
	if float(cat.get("bubble_timer", 0.0)) > 0.0:
		cat["bubble_timer"] = maxf(0.0, float(cat["bubble_timer"]) - dt)
		if float(cat["bubble_timer"]) <= 0.0:
			cat["bubble"] = ""

	var cds: Dictionary = cat.get("cooldowns", {})
	for k in cds.keys():
		cds[k] = float(cds[k]) - dt
		if float(cds[k]) <= 0.0:
			cds.erase(k)

	if bool(cat.get("is_away_exploring", false)):
		return

	# Needs decay
	var needs: Dictionary = cat["needs"]
	var p: Dictionary = cat["personality"]
	var lazy_scale := 0.8 if Personality.is_lazy(p) else 1.0
	needs["hunger"] = float(needs["hunger"]) - (6.0 / 3600.0) * dt * lazy_scale
	needs["mood"] = float(needs["mood"]) - (4.0 / 3600.0) * dt
	needs["hygiene"] = float(needs["hygiene"]) - (3.0 / 3600.0) * dt

	var st := str(cat["state"])
	var bcs := float(cat.get("body_condition", 5.0))
	if st in ["sleep", "loaf", "sun_sprawl"]:
		var bed_bonus := _comfort_bonus_for(cat)
		needs["energy"] = float(needs["energy"]) + ((28.0 + bed_bonus * 0.45) / 3600.0) * dt
		if float(needs["hunger"]) > 78.0:
			bcs += 0.0012 * dt
	elif st in ["zoomies", "chase_mouse", "run", "climb_wall", "climb_tree"]:
		needs["energy"] = float(needs["energy"]) - (20.0 / 3600.0) * dt * fountain_scale
		bcs -= 0.0055 * dt
	elif st == "eat" and float(needs["hunger"]) > 75.0:
		needs["energy"] = float(needs["energy"]) - (4.2 / 3600.0) * dt * fountain_scale
		bcs += 0.012 * dt
	else:
		needs["energy"] = float(needs["energy"]) - (4.2 / 3600.0) * dt * fountain_scale
		# Gentle homeostasis drift toward healthy 5.0
		bcs = lerpf(bcs, 5.0, clampf(dt * 0.00025, 0.0, 0.05))
	cat["body_condition"] = clampf(bcs, 3.6, 7.2)
	cat["pet_arousal"] = maxf(0.0, float(cat.get("pet_arousal", 0.0)) - 0.08 * dt)

	# Automated care facilities
	if has_auto_feed and float(needs["hunger"]) < 42.0:
		needs["hunger"] = minf(100.0, float(needs["hunger"]) + 36.0)
		_set_bubble(cat, "定时喂食器咔哒出粮~", 3.2)
	if has_auto_clean and float(needs["hygiene"]) < 45.0:
		needs["hygiene"] = minf(100.0, float(needs["hygiene"]) + 42.0)

	# Gentle neglect handling (never permanent death)
	if float(needs["hunger"]) < 12.0 or float(needs["hygiene"]) < 12.0:
		cat["neglect_seconds"] = float(cat.get("neglect_seconds", 0.0)) + dt * fountain_scale
		if float(cat["neglect_seconds"]) >= 6.0 * 3600.0 and not bool(cat["is_sick"]):
			cat["is_sick"] = true
			cat["care_mistakes"] = int(cat.get("care_mistakes", 0)) + 1
			_set_bubble(cat, "阿嚏...有点小感冒", 5.0)
			append_journal(str(cat["name"]), "🤒", "%s 饿太久着凉感冒了，快喂一颗猫猫药丸吧。" % cat["name"])
		if float(cat["neglect_seconds"]) >= 24.0 * 3600.0:
			cat["is_away_exploring"] = true
			cat["state"] = "away_exploring"
			cat["neglect_seconds"] = 0.0
			var card := "【街区明信片】%s 去便利店门口蹭了关东煮，记得添满猫粮喊我回家！" % cat["name"]
			(save_data["postcards"] as Array).append(card)
			append_journal(str(cat["name"]), "✉️", card)
			push_toast("✉️ 收到猫咪明信片", card, "#38BDF8")
	else:
		cat["neglect_seconds"] = maxf(0.0, float(cat.get("neglect_seconds", 0.0)) - dt * 2.0)

	for nk in ["hunger", "mood", "energy", "hygiene"]:
		needs[nk] = clampf(float(needs[nk]), 0.0, 100.0)

	if st == "picked_up":
		cat["vx"] = 0.0
		cat["vy"] = 0.0
		cat["ax"] = 0.0
		cat["is_grounded"] = false
		var below_pick := CatPhysicsSolver.find_support_below(float(cat["x"]), float(cat["y"]), active_physics_surfaces, 0.0)
		cat["support_y"] = float(below_pick["y"])
		return

	# True Newtonian gravity + swept one-way platform landing + wall elastic bounce!
	if st in ["falling", "vault_onto_perch"]:
		var ignore_ow := bool(cat.get("drop_through_platforms", false)) and st != "vault_onto_perch"
		var res := CatPhysicsSolver.step_airborne(cat, dt, world_width, active_physics_surfaces, ignore_ow)
		if bool(res["landed"]):
			var surf: Dictionary = res["surface"]
			var impact_vy := float(res["impact_vy"])
			cat["drop_through_platforms"] = false
			cat["target_x"] = float(cat["x"])
			cat["target_y"] = float(cat["y"])
			var skind := str(surf.get("kind", "floor"))
			if st == "vault_onto_perch":
				var vtarget := str(cat.get("vault_target_state", "perch_window"))
				if vtarget == "ride_vacuum" and skind == "robot_vacuum":
					cat["state"] = "ride_vacuum"
					cat["state_timer"] = _rng.randf_range(9.0, 14.0)
					_set_bubble(cat, "稳稳跳上扫地机巡航!", 2.8)
				elif skind == "window":
					cat["state"] = "perch_window"
					cat["target_x"] = clampf(float(cat.get("perch_x", cat["x"])), float(surf["min_x"]) + 16.0, float(surf["max_x"]) - 16.0)
					cat["state_timer"] = _rng.randf_range(12.0, 20.0)
					_set_bubble(cat, "成功爬上窗口顶边啦!", 3.2)
				elif skind in ["cat_tree", "bookshelf_perch"]:
					cat["state"] = "perch_high"
					cat["state_timer"] = _rng.randf_range(10.0, 16.0)
					_set_bubble(cat, "登顶猫爬架看风景~", 3.2)
				else:
					cat["state"] = "idle"
					cat["state_timer"] = 2.0
			else:
				if bool(cat.get("is_typing_mode", false)) and skind == "floor":
					cat["state"] = "typing_desk"
				elif skind == "window" and bool(save_data["settings"].get("allow_window_perching", true)):
					cat["state"] = "perch_window"
					cat["state_timer"] = _rng.randf_range(10.0, 16.0)
					_set_bubble(cat, "稳稳落到窗口边上啦!", 2.6)
				elif skind in ["cat_tree", "bookshelf_perch"]:
					cat["state"] = "perch_high"
					cat["state_timer"] = _rng.randf_range(10.0, 16.0)
				elif skind == "robot_vacuum":
					cat["state"] = "ride_vacuum"
					cat["active_furniture_id"] = str(surf["id"])
					cat["state_timer"] = _rng.randf_range(8.0, 13.0)
				else:
					cat["state"] = "idle"
					cat["state_timer"] = 2.0
			if impact_vy > 110.0:
				cat_vfx_requested.emit(str(cat["id"]), "dust")
			cat_landed_impact.emit(str(cat["id"]), impact_vy)
		return

	# ZERO-FLYING CLIMBING STATE MACHINE (Shimeji-style vertical edge & cat-tree climbing!)
	if st in ["approach_window_climb", "approach_tree_climb"]:
		if float(cat["y"]) > 4.0:
			cat["state"] = "falling"
			cat["drop_through_platforms"] = true
			cat["vy"] = 40.0
			return
		var floor_surf: Dictionary = active_physics_surfaces[0]
		CatPhysicsSolver.step_ground_locomotion(cat, float(cat["target_x"]), 125.0, CatPhysicsSolver.WALK_ACCEL, dt, world_width, floor_surf)
		var dx_c := float(cat["target_x"]) - float(cat["x"])
		if absf(dx_c) <= 8.0:
			var climb_kind := "climb_wall" if st == "approach_window_climb" else "climb_tree"
			var wall_info := CatPhysicsSolver.find_climb_wall(float(cat["x"]), climb_kind, active_physics_surfaces, str(cat.get("active_furniture_id", "")))
			if bool(wall_info.get("valid", false)):
				cat["x"] = float(wall_info["wall_x"])
				cat["vx"] = 0.0
				cat["climb_target_y"] = float(wall_info["top_y"])
				cat["climb_side_left"] = bool(wall_info["side_left"])
				cat["climb_phase"] = 0.0
				cat["state"] = climb_kind
				cat["state_timer"] = 12.0
				_set_bubble(cat, "嘿咻嘿咻爬上去!" if climb_kind == "climb_wall" else "爬猫爬架咯!", 2.5)
			else:
				cat["state"] = "idle"
				cat["state_timer"] = 2.0
		return

	if st in ["climb_wall", "climb_tree"]:
		var wall_info := CatPhysicsSolver.find_climb_wall(float(cat["x"]), st, active_physics_surfaces, str(cat.get("active_furniture_id", "")))
		if not bool(wall_info.get("valid", false)):
			cat["state"] = "falling"
			cat["drop_through_platforms"] = true
			cat["vy"] = 20.0
			cat["vx"] = 0.0
			_set_bubble(cat, "呀! 支撑物不见啦!", 2.5)
			return
		var wall_x := float(wall_info["wall_x"])
		var goal_y := float(wall_info["top_y"])
		var side_left := bool(wall_info.get("side_left", true))
		cat["climb_target_y"] = goal_y
		cat["climb_side_left"] = side_left
		# Face INTO the window edge so belly & claws press authentically against the frame!
		cat["facing_right"] = side_left
		var cling_offset := (-10.0 if side_left else 10.0) if st == "climb_wall" else 0.0
		cat["x"] = lerpf(float(cat["x"]), wall_x + cling_offset, clampf(dt * 14.0, 0.0, 1.0))
		# Realistic rhythmic paw-over-paw climbing velocity
		var cphase := float(cat.get("climb_phase", 0.0)) + dt * 11.0
		cat["climb_phase"] = cphase
		var base_climb := 116.0 if st == "climb_wall" else 130.0
		var climb_vy := base_climb * (0.74 + 0.52 * absf(sin(cphase)))
		cat["y"] = minf(goal_y, float(cat["y"]) + climb_vy * dt)
		cat["vx"] = 0.0
		cat["vy"] = climb_vy
		cat["is_grounded"] = false
		var below_cl := CatPhysicsSolver.find_support_below(float(cat["x"]), float(cat["y"]), active_physics_surfaces, 0.0)
		cat["support_y"] = float(below_cl["y"])
		var cid_c := str(cat["id"])
		var c_acc := float(_interact_vfx_acc.get(cid_c, 0.0)) + dt
		if c_acc >= 0.35:
			c_acc = 0.0
			cat_vfx_requested.emit(cid_c, "dust")
		_interact_vfx_acc[cid_c] = c_acc
		if float(cat["y"]) >= goal_y - 2.0:
			# Physical ledge-mantle vault over the top rim onto the one-way platform collider!
			var surf: Dictionary = wall_info["surface"]
			var surf_center := (float(surf["min_x"]) + float(surf["max_x"])) * 0.5
			var inward_dir := 1.0 if surf_center >= float(cat["x"]) else -1.0
			cat["y"] = goal_y + 2.0
			cat["vy"] = 148.0
			cat["vx"] = inward_dir * (108.0 if st == "climb_wall" else 52.0)
			cat["facing_right"] = inward_dir >= 0.0
			cat["vault_target_state"] = "perch_window" if st == "climb_wall" else "perch_high"
			cat["drop_through_platforms"] = false
			cat["state"] = "vault_onto_perch"
			cat["state_timer"] = 4.0
		return

	# Support-surface physics verification for all perched/elevated states!
	var active_surface: Dictionary = active_physics_surfaces[0]
	if st in ["perch_window", "perch_high"]:
		var contact := CatPhysicsSolver.get_ground_contact(float(cat["x"]), float(cat["y"]), active_physics_surfaces, str(cat.get("support_id", "")))
		var valid_kind := (str(contact.get("kind", "")) == "window") if st == "perch_window" else (str(contact.get("kind", "")) in ["cat_tree", "bookshelf_perch"])
		if contact.is_empty() or not valid_kind:
			cat["state"] = "falling"
			cat["drop_through_platforms"] = true
			cat["vy"] = 35.0
			cat["vx"] = 0.0
			_set_bubble(cat, "哎呀脚下支撑移走啦!!", 2.8)
			return
		active_surface = contact
	elif st == "ride_vacuum":
		var vac_surf: Dictionary = {}
		for s in active_physics_surfaces:
			if str(s["kind"]) == "robot_vacuum" and (str(cat.get("active_furniture_id", "")).is_empty() or str(s["id"]) == str(cat.get("active_furniture_id", ""))):
				vac_surf = s
				break
		if vac_surf.is_empty():
			if float(cat["y"]) > 4.0:
				cat["state"] = "falling"
				cat["drop_through_platforms"] = true
				cat["vy"] = 30.0
			else:
				cat["state"] = "idle"
			return
		var vac_cx := (float(vac_surf["min_x"]) + float(vac_surf["max_x"])) * 0.5
		if float(cat["y"]) >= 12.0 and absf(float(cat["x"]) - vac_cx) <= 36.0:
			active_surface = vac_surf
			cat["target_x"] = vac_cx
		else:
			# Walk along desktop floor first, then physically hop up onto the moving vacuum!
			CatPhysicsSolver.step_ground_locomotion(cat, vac_cx, 175.0, CatPhysicsSolver.RUN_ACCEL, dt, world_width, active_physics_surfaces[0])
			if absf(vac_cx - float(cat["x"])) <= 34.0:
				var hop := CatPhysicsSolver.compute_ballistic_jump(float(cat["x"]), 0.0, vac_cx, 18.0, 22.0)
				cat["vx"] = hop.x
				cat["vy"] = hop.y
				cat["vault_target_state"] = "ride_vacuum"
				cat["state"] = "vault_onto_perch"
				cat["drop_through_platforms"] = false
			return
	elif float(cat["y"]) > 4.0 or float(cat.get("vy", 0.0)) > 1.0:
		# Any non-perch state currently above the floor MUST obey real gravity (ZERO floating descent!)
		var air_res := CatPhysicsSolver.step_airborne(cat, dt, world_width, active_physics_surfaces, true)
		if bool(air_res["landed"]):
			cat_landed_impact.emit(str(cat["id"]), float(air_res["impact_vy"]))
			if float(air_res["impact_vy"]) > 110.0:
				cat_vfx_requested.emit(str(cat["id"]), "dust")
		return

	if bool(cat.get("is_typing_mode", false)):
		cat["state"] = "typing_desk"
		CatPhysicsSolver.step_ground_locomotion(cat, float(cat["x"]), 0.0, CatPhysicsSolver.WALK_ACCEL, dt, world_width, active_physics_surfaces[0])
		return

	# Feather Teaser Wand interactive chase & true ballistic jump bat!
	if active_tool == "feather_wand" and bool(save_data["settings"]["allow_free_roam"]):
		var f_x := feather_tip_local.x
		var f_y_floor := maxf(0.0, world_height - feather_tip_local.y)
		var dx := f_x - float(cat["x"])
		if absf(dx) > 48.0:
			CatPhysicsSolver.step_ground_locomotion(cat, f_x, float(CatConfig.MOVEMENT["chase_speed"]), CatPhysicsSolver.RUN_ACCEL, dt, world_width, active_physics_surfaces[0])
			cat["state"] = "run"
		elif f_y_floor < 155.0:
			CatPhysicsSolver.step_ground_locomotion(cat, float(cat["x"]), 0.0, CatPhysicsSolver.WALK_ACCEL, dt, world_width, active_physics_surfaces[0])
			cat["facing_right"] = dx >= 0.0
			cat["state"] = "stalk_mouse"
			if _feather_bat_cd <= 0.0 and absf(dx) < 56.0:
				_feather_bat_cd = 1.2
				# Genuine Newtonian upward jump impulse (NEVER teleports cat["y"]!)
				var jump_v := CatPhysicsSolver.compute_ballistic_jump(float(cat["x"]), float(cat["y"]), f_x, clampf(f_y_floor * 0.72, 24.0, 105.0), 16.0)
				cat["vx"] = jump_v.x * 0.65
				cat["vy"] = jump_v.y
				cat["is_grounded"] = false
				needs["mood"] = minf(100.0, float(needs["mood"]) + 8.0)
				cat["growth"]["agility"] = minf(100.0, float(cat["growth"]["agility"]) + 1.2)
				cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + 2.5
				_set_bubble(cat, "跳起拍到羽毛啦! ✨", 2.2)
				cat_vfx_requested.emit(str(cat["id"]), "sparkle")
				floating_text_requested.emit(float(cat["x"]), float(cat["y"]) + 75.0, "+8心情 +1.2敏捷", "#38BDF8")
				_record_daily("plays")
				if AudioManager != null:
					AudioManager.play_sfx("meow", 1.16)
		else:
			CatPhysicsSolver.step_ground_locomotion(cat, float(cat["x"]), 0.0, CatPhysicsSolver.WALK_ACCEL, dt, world_width, active_physics_surfaces[0])
			cat["state"] = "sit"
		return

	# Thrown crunchy fish treat race!
	if not thrown_treats.is_empty():
		var best_idx := -1
		var best_dist := INF
		for ti in range(thrown_treats.size()):
			var td := absf(float(thrown_treats[ti]["x"]) - float(cat["x"]))
			if td < best_dist:
				best_dist = td
				best_idx = ti
		if best_idx >= 0:
			var tr: Dictionary = thrown_treats[best_idx]
			var dx := float(tr["x"]) - float(cat["x"])
			var foodie_mult := 1.15 if float(p["appetite"]) >= 15.0 else 1.0
			if absf(dx) > 22.0:
				CatPhysicsSolver.step_ground_locomotion(cat, float(tr["x"]), minf(float(CatConfig.MOVEMENT["max_sprint_speed"]), float(CatConfig.MOVEMENT["trot_speed"]) * foodie_mult), CatPhysicsSolver.RUN_ACCEL, dt, world_width, active_physics_surfaces[0])
				cat["state"] = "run"
			elif float(tr["y"]) <= 12.0:
				CatPhysicsSolver.step_ground_locomotion(cat, float(cat["x"]), 0.0, CatPhysicsSolver.WALK_ACCEL, dt, world_width, active_physics_surfaces[0])
				thrown_treats.remove_at(best_idx)
				needs["hunger"] = minf(100.0, float(needs["hunger"]) + 18.0)
				needs["mood"] = minf(100.0, float(needs["mood"]) + 10.0)
				cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + 3.0
				cat["state"] = "eat"
				cat["state_timer"] = 3.2
				_set_bubble(cat, "咔嚓咔嚓真香! ♥", 3.0)
				cat_vfx_requested.emit(str(cat["id"]), "heart")
				if AudioManager != null:
					AudioManager.play_sfx("meow", 1.05)
				state_changed.emit()
			return

	# Bouncy rubber ball chase & swat! (vscode-pets tribute)
	if not bouncy_balls.is_empty() and float(cat["y"]) <= 20.0:
		var b: Dictionary = bouncy_balls[0]
		var dx_b := float(b["x"]) - float(cat["x"])
		if absf(dx_b) > 36.0:
			CatPhysicsSolver.step_ground_locomotion(cat, float(b["x"]), float(CatConfig.MOVEMENT["chase_speed"]), CatPhysicsSolver.RUN_ACCEL, dt, world_width, active_physics_surfaces[0])
			cat["state"] = "run"
		elif float(b["y"]) < 72.0:
			CatPhysicsSolver.step_ground_locomotion(cat, float(cat["x"]), 0.0, CatPhysicsSolver.WALK_ACCEL, dt, world_width, active_physics_surfaces[0])
			cat["facing_right"] = dx_b >= 0.0
			var swat_dir := 1.0 if bool(cat["facing_right"]) else -1.0
			b["vx"] = swat_dir * _rng.randf_range(260.0, 390.0)
			b["vy"] = _rng.randf_range(280.0, 420.0)
			cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 6.0)
			cat["growth"]["agility"] = minf(100.0, float(cat["growth"]["agility"]) + 0.8)
			_set_bubble(cat, "拍飞弹力球! 🎾", 2.2)
			cat_vfx_requested.emit(str(cat["id"]), "sparkle")
			floating_text_requested.emit(float(cat["x"]), 68.0, "+6心情 +0.8敏捷", "#A3E635")
			_record_daily("plays")
			if AudioManager != null:
				AudioManager.play_sfx("click", 1.45)
		return

	# Laser pointer interactive chasing
	if laser_active and bool(save_data["settings"]["allow_free_roam"]):
		var dx := laser_pos.x - float(cat["x"])
		if absf(dx) > 14.0:
			CatPhysicsSolver.step_ground_locomotion(cat, laser_pos.x, float(CatConfig.MOVEMENT["chase_speed"]), CatPhysicsSolver.RUN_ACCEL, dt, world_width, active_physics_surfaces[0])
			cat["state"] = "run"
		else:
			CatPhysicsSolver.step_ground_locomotion(cat, float(cat["x"]), 0.0, CatPhysicsSolver.WALK_ACCEL, dt, world_width, active_physics_surfaces[0])
			cat["state"] = "stalk_mouse"
		needs["mood"] = minf(100.0, float(needs["mood"]) + dt * 4.5)
		cat["growth"]["agility"] = minf(100.0, float(cat["growth"]["agility"]) + dt * 0.28)
		return

	# Active Mouse Raid hunting pursuit (pounce_prep butt-wiggle -> Newtonian leaping chase!)
	if not active_event.is_empty() and str(active_event.get("type", "")) == "mouse_raid" and not bool(active_event.get("resolved", false)):
		if st == "pounce_prep":
			CatPhysicsSolver.step_ground_locomotion(cat, float(cat["x"]), 0.0, CatPhysicsSolver.WALK_ACCEL, dt, world_width, active_physics_surfaces[0])
			cat["facing_right"] = float(active_event["x"]) >= float(cat["x"])
			cat["state_timer"] = float(cat["state_timer"]) - dt
			if float(cat["state_timer"]) <= 0.0:
				cat["state"] = "chase_mouse"
				cat["state_timer"] = 18.0
				cat["vy"] = 285.0 # Real vertical pounce impulse!
				cat["vx"] = (1.0 if bool(cat["facing_right"]) else -1.0) * 235.0
				cat["is_grounded"] = false
				cat_vfx_requested.emit(str(cat["id"]), "dust")
			return
		if st == "chase_mouse":
			var chase_speed := 175.0 + float(cat["growth"]["agility"]) * 0.75
			if float(cat["y"]) > 0.5 or float(cat.get("vy", 0.0)) > 0.5:
				CatPhysicsSolver.step_airborne(cat, dt, world_width, active_physics_surfaces, true)
			else:
				CatPhysicsSolver.step_ground_locomotion(cat, float(active_event["x"]), chase_speed, CatPhysicsSolver.RUN_ACCEL, dt, world_width, active_physics_surfaces[0])
			if absf(float(active_event["x"]) - float(cat["x"])) < 44.0:
				_resolve_mouse_encounter(idx)
			return

	# Proud victory strut carrying mouse trophy back and forth!
	if st == "celebrate_catch":
		if absf(float(cat["target_x"]) - float(cat["x"])) <= 8.0:
			var next_tx := float(cat["x"]) + (110.0 if bool(cat["facing_right"]) else -110.0)
			if next_tx < 90.0 or next_tx > world_width - 90.0:
				next_tx = float(cat["x"]) + (-110.0 if bool(cat["facing_right"]) else 110.0)
			cat["target_x"] = clampf(next_tx, 90.0, world_width - 90.0)

	# Standard finite-acceleration & ground-friction locomotion on current support surface!
	var move_speed := float(CatConfig.MOVEMENT["walk_speed"]) # Calm leisurely 58 px/s house-cat stroll!
	var move_accel := CatPhysicsSolver.WALK_ACCEL
	if st == "zoomies":
		move_speed = float(CatConfig.MOVEMENT["max_sprint_speed"])
		move_accel = CatPhysicsSolver.ZOOM_ACCEL
	elif st == "run":
		move_speed = float(CatConfig.MOVEMENT["trot_speed"])
		move_accel = CatPhysicsSolver.RUN_ACCEL
	elif st in ["head_pat", "belly_roll", "belly_bask", "bunny_kick", "face_wash", "knead", "chin_scratch", "yawn", "sneeze", "blep", "scratch_ear", "chase_tail"]:
		move_speed = 0.0

	CatPhysicsSolver.step_ground_locomotion(cat, float(cat["target_x"]), move_speed, move_accel, dt, world_width, active_surface)

	# Ongoing state rewards & dedicated furniture interaction particles when arrived!
	var cid_str := str(cat["id"])
	if st in ["run", "zoomies", "chase_mouse"]:
		var run_acc := float(_interact_vfx_acc.get(cid_str, 0.0)) + dt
		if run_acc >= 0.28:
			run_acc = 0.0
			cat_vfx_requested.emit(cid_str, "dust")
		_interact_vfx_acc[cid_str] = run_acc

	if absf(float(cat["target_x"]) - float(cat["x"])) <= 7.0:
		var v_acc := float(_interact_vfx_acc.get(cid_str, 0.0)) + dt
		match st:
			"eat":
				cat["facing_right"] = true
				needs["hunger"] = minf(100.0, float(needs["hunger"]) + dt * 11.0)
				if v_acc >= 0.55:
					v_acc = 0.0
					cat_vfx_requested.emit(cid_str, "crumb")
			"drink_water":
				cat["facing_right"] = true
				needs["energy"] = minf(100.0, float(needs["energy"]) + dt * 6.0)
				if v_acc >= 0.58:
					v_acc = 0.0
					cat_vfx_requested.emit(cid_str, "water_drop")
			"groom":
				needs["hygiene"] = minf(100.0, float(needs["hygiene"]) + dt * 5.5)
			"use_litter":
				needs["hygiene"] = minf(100.0, float(needs["hygiene"]) + dt * 7.5)
				if v_acc >= 0.52:
					v_acc = 0.0
					cat_vfx_requested.emit(cid_str, "dust")
			"scratch_post":
				cat["facing_right"] = true
				needs["mood"] = minf(100.0, float(needs["mood"]) + dt * 4.5)
				cat["growth"]["agility"] = minf(100.0, float(cat["growth"]["agility"]) + dt * 0.18)
				if v_acc >= 0.42:
					v_acc = 0.0
					cat_vfx_requested.emit(cid_str, "scratch_spark")
			"watch_fish", "play_yarn":
				cat["facing_right"] = true
				needs["mood"] = minf(100.0, float(needs["mood"]) + dt * 4.2)
				cat["growth"]["curiosity"] = minf(100.0, float(cat["growth"]["curiosity"]) + dt * 0.2)
			"play_box", "watch_decor":
				needs["mood"] = minf(100.0, float(needs["mood"]) + dt * 3.8)
				cat["growth"]["curiosity"] = minf(100.0, float(cat["growth"]["curiosity"]) + dt * 0.16)
			"zoomies":
				cat["growth"]["agility"] = minf(100.0, float(cat["growth"]["agility"]) + dt * 0.35)
				if float(cat["x"]) <= 95.0:
					cat["target_x"] = world_width - 90.0
				elif float(cat["x"]) >= world_width - 95.0:
					cat["target_x"] = 90.0
		_interact_vfx_acc[cid_str] = v_acc

	# Transition via standalone CatBehaviorController (P0-P5 arbitration, Markov chains, UtilityAI & watchdog!)
	CatBehaviorController.enforce_watchdog(cat)
	cat["state_timer"] = float(cat["state_timer"]) - dt
	if float(cat["state_timer"]) <= 0.0:
		cds[st] = 42.0
		cat["cooldowns"] = cds
		var dec := CatBehaviorController.choose_next_behavior(
			cat,
			save_data["placed_furniture"],
			world_width,
			bool(save_data["settings"]["allow_free_roam"]),
			hour,
			_rng,
			window_perch_edges,
			bool(save_data["settings"].get("allow_window_perching", true)),
			sunspot_x
		)
		if str(dec.get("kind", "")) == "hop_off":
			cat["state"] = "falling"
			cat["drop_through_platforms"] = true
			cat["vy"] = float(dec["vy"])
			cat["vx"] = float(dec["vx"])
			_set_bubble(cat, str(dec["bubble"]), 2.2)
			return
		cat["state"] = dec["state"]
		cat["state_timer"] = dec["duration"]
		cat["target_x"] = clampf(float(dec["target_x"]), 65.0, world_width - 65.0)
		cat["target_y"] = 0.0 if str(dec["state"]) in ["approach_window_climb", "approach_tree_climb"] else maxf(0.0, float(dec["target_y"]))
		if str(dec["state"]) in ["approach_window_climb", "approach_tree_climb"]:
			cat["climb_target_y"] = maxf(60.0, float(dec["target_y"]))
			cat["climb_side_left"] = bool(dec.get("climb_side_left", true))
			cat["perch_x"] = float(dec.get("perch_x", dec["target_x"]))
		cat["active_furniture_id"] = dec.get("furniture_id", "")
		if not str(dec.get("bubble", "")).is_empty():
			_set_bubble(cat, str(dec["bubble"]), 3.4)

	cat["x"] = clampf(float(cat["x"]), 55.0, world_width - 55.0)

# --- Dynamic Desktop Events (All 7 Types) ---

func _schedule_next_event() -> void:
	match str(save_data["settings"].get("event_frequency", "standard")):
		"paused":
			_next_event_countdown = 999999.0
		"low":
			_next_event_countdown = _rng.randf_range(900.0, 1500.0)
		"lively":
			_next_event_countdown = _rng.randf_range(95.0, 180.0)
		_:
			_next_event_countdown = _rng.randf_range(360.0, 620.0)

func _step_events(dt: float, cursor_local: Vector2) -> void:
	if not active_event.is_empty():
		active_event["time_remaining"] = float(active_event["time_remaining"]) - dt
		var etype := str(active_event["type"])

		match etype:
			"mouse_raid":
				var stun := maxf(0.0, float(active_event.get("stun_timer", 0.0)) - dt)
				active_event["stun_timer"] = stun
				var speed_scale := 0.25 if stun > 0.0 else 1.0
				active_event["x"] = float(active_event["x"]) + float(active_event["vx"]) * speed_scale * dt
				if float(active_event["x"]) < 36.0:
					active_event["x"] = 36.0
					active_event["vx"] = absf(float(active_event["vx"]))
				elif float(active_event["x"]) > world_width - 36.0:
					active_event["x"] = world_width - 36.0
					active_event["vx"] = -absf(float(active_event["vx"]))
				# Cursor blocking assist near bottom strip (visibly stuns & slows the mouse for 0.85s!)
				var floor_dist := absf((world_height - cursor_local.y) - float(active_event["y"]))
				if floor_dist < 120.0 and absf(cursor_local.x - float(active_event["x"])) < 66.0:
					if not bool(active_event["player_assisted"]):
						active_event["player_assisted"] = true
						active_event["stun_timer"] = 0.85
						active_event["vx"] = -float(active_event["vx"]) * 0.82
						floating_text_requested.emit(float(active_event["x"]), 45.0, "⚡ 拦截成功! +18%", "#FACC15")
						if AudioManager != null:
							AudioManager.play_sfx("squeak")
						push_toast("⚡ 神助攻！", "你用鼠标拦住了老鼠并震晕了它，捕鼠率 +18%！", "#FACC15")

			"mystery_box":
				if float(active_event["y"]) > 0.0:
					active_event["y"] = maxf(0.0, float(active_event["y"]) + float(active_event["vy"]) * dt)

			"moth_flutter":
				active_event["x"] = float(active_event["x"]) + float(active_event["vx"]) * dt
				active_event["y"] = clampf(float(active_event["y"]) + sin(float(active_event["time_remaining"]) * 5.2) * 52.0 * dt, 90.0, 290.0)
				if float(active_event["x"]) < 80.0 or float(active_event["x"]) > world_width - 80.0:
					active_event["vx"] = -float(active_event["vx"])

			"thunderstorm":
				active_event["flash_alpha"] = maxf(0.0, float(active_event.get("flash_alpha", 0.0)) - dt * 2.2)
				active_event["next_flash"] = float(active_event.get("next_flash", 4.0)) - dt
				if float(active_event["next_flash"]) <= 0.0:
					active_event["next_flash"] = _rng.randf_range(5.5, 9.0)
					active_event["flash_alpha"] = 0.35
					if AudioManager != null:
						AudioManager.play_sfx("thunder")
					_react_cats_to_thunder()

			"stray_visitor":
				var dx := float(active_event["target_x"]) - float(active_event["x"])
				if absf(dx) > 6.0:
					active_event["x"] = float(active_event["x"]) + signf(dx) * minf(absf(dx), 78.0 * dt)

		if float(active_event["time_remaining"]) <= 0.0:
			if etype == "mouse_raid" and not bool(active_event.get("resolved", false)):
				push_toast("🐭 老鼠逃进墙角了", "小老鼠溜太快了，下次继续配合截停它！", "#94A3B8")
				for cat in save_data["cats"]:
					if str(cat["state"]) == "chase_mouse":
						cat["state"] = "miss_embarrassed"
						cat["state_timer"] = 4.0
						_set_bubble(cat, "溜太快啦...舔舔爪子", 3.5)
			var ended_type := etype
			active_event = {}
			_schedule_next_event()
			event_ended.emit(ended_type)
			state_changed.emit()
		return

	if str(save_data["settings"].get("event_frequency", "standard")) == "paused":
		return
	_next_event_countdown -= dt
	if _next_event_countdown <= 0.0:
		var picked := EventDirector.pick_weighted_event(has_placed_flag("strays"), _rng)
		trigger_event(picked)

func trigger_event(event_type: String) -> void:
	var unrecruited_strays: Array = []
	for s in Catalogs.stray_visitor_roster():
		if not (save_data["stray_recruited"] as Array).has(s["id"]):
			unrecruited_strays.append(s)

	active_event = EventDirector.spawn_event(event_type, world_width, world_height, _rng, unrecruited_strays)
	if active_event.is_empty():
		return

	match event_type:
		"mouse_raid":
			if AudioManager != null:
				AudioManager.play_sfx("squeak")
			push_toast("🐭 突发事件：桌面老鼠突袭！", "移动鼠标挡在老鼠前面可大幅提升捕鼠率！", "#FB923C")
			_dispatch_cats_to_mouse_raid()
		"mystery_box":
			push_toast("📦 突发事件：神秘快递盒空降！", "点击桌面降落伞纸箱拆开惊喜礼物！", "#D97706")
			for cat in save_data["cats"]:
				if not bool(cat["is_typing_mode"]) and not bool(cat["is_away_exploring"]):
					if float(cat["personality"]["curiosity"]) >= -5.0:
						cat["state"] = "walk"
						cat["target_x"] = float(active_event["x"])
						cat["target_y"] = 0.0
						cat["state_timer"] = 9.0
						_set_bubble(cat, "有神秘快递盒?!", 3.5)
		"moth_flutter":
			push_toast("🦋 突发事件：窗外飞蛾飞进来了！", "点击飞蛾让小猫凌空扑击锻炼敏捷！", "#FDE047")
		"happy_zoomies":
			save_data["stats"]["zoomies_seen"] = int(save_data["stats"]["zoomies_seen"]) + 1
			push_toast("⚡ 突发事件：全员疯狂跑酷！", "猫咪们精力爆棚，正在横扫桌面！", "#C084FC")
			for cat in save_data["cats"]:
				if not bool(cat["is_typing_mode"]) and not bool(cat["is_away_exploring"]):
					cat["state"] = "zoomies"
					cat["state_timer"] = 8.0
					cat["target_x"] = (world_width - 80.0) if float(cat["x"]) < world_width * 0.5 else 80.0
					_set_bubble(cat, "起飞咯!!!", 3.5)
			check_achievements()
		"thunderstorm":
			if AudioManager != null:
				AudioManager.play_sfx("thunder")
			push_toast("⛈️ 突发事件：窗外雷雨交加", "胆小猫可能会吓得躲起来，快去摸摸安抚它们！", "#38BDF8")
			_react_cats_to_thunder()
		"stray_visitor":
			save_data["stats"]["strays_met"] = int(save_data["stats"]["strays_met"]) + 1
			var sname := str(active_event["stray_name"])
			push_toast("🐾 流浪猫访客：「%s」来串门啦！" % sname, "点击它投喂猫条（15 鱼干）培养好感，满 100% 可正式收编！", "#F472B6")
			append_journal(sname, "🐾", "流浪猫「%s」路过你的猫窝，好奇地打量着桌上的小食盆。" % sname)
			check_achievements()
		"focus_gift":
			push_toast("🎁 专注小惊喜！", "小猫为你叼来一份闪亮小礼物，点击桌面礼盒领取！", "#34D399")

	event_started.emit(active_event)
	state_changed.emit()

func _dispatch_cats_to_mouse_raid() -> void:
	var has_brave := false
	for c in save_data["cats"]:
		if Personality.is_brave(c["personality"]) and not bool(c["is_away_exploring"]) and not bool(c["is_typing_mode"]):
			has_brave = true
			break

	for c in save_data["cats"]:
		if bool(c["is_away_exploring"]) or bool(c["is_typing_mode"]):
			continue
		var ally_help := has_brave and not Personality.is_brave(c["personality"])
		var p_chase := EventDirector.compute_mouse_chase_prob(c, ally_help)
		if _rng.randf() <= p_chase:
			c["state"] = "pounce_prep"
			c["state_timer"] = 0.65
			c["y"] = 0.0
			_set_bubble(c, "瞄准老鼠...扭屁股蓄力!", 2.5)
		else:
			var hide_furn := _find_furniture_x("cardboard_box", 95.0)
			c["state"] = "scared_hide"
			c["target_x"] = hide_furn
			c["target_y"] = 0.0
			c["state_timer"] = 10.0
			c["needs"]["mood"] = maxf(0.0, float(c["needs"]["mood"]) - 6.0)
			if ally_help:
				c["growth"]["courage"] = minf(100.0, float(c["growth"]["courage"]) + 1.5)
				save_data["stats"]["brave_ally_saves"] = int(save_data["stats"]["brave_ally_saves"]) + 1
				_set_bubble(c, "救命! 勇敢伙伴帮我!", 4.2)
				append_journal(str(c["name"]), "🛡️", "%s 看见老鼠缩进纸箱，家里的勇敢伙伴冲上去护住了它（胆量+1.5）！" % c["name"])
			else:
				_set_bubble(c, "呜哇好可怕!", 4.2)

func _react_cats_to_thunder() -> void:
	for c in save_data["cats"]:
		if bool(c["is_away_exploring"]) or bool(c["is_typing_mode"]):
			continue
		if Personality.is_timid(c["personality"]) or float(c["growth"]["courage"]) < 25.0:
			c["state"] = "scared_hide"
			c["target_x"] = _find_furniture_x("cardboard_box", 110.0)
			c["state_timer"] = 11.0
			c["needs"]["mood"] = maxf(0.0, float(c["needs"]["mood"]) - 5.0)
			_set_bubble(c, "打雷好怕! 求摸摸...", 5.0)
		else:
			_set_bubble(c, "看窗外下雨发呆~", 3.5)

func _resolve_mouse_encounter(cat_idx: int) -> void:
	if active_event.is_empty() or bool(active_event.get("resolved", false)):
		return
	active_event["resolved"] = true
	var cat: Dictionary = save_data["cats"][cat_idx]
	var assisted := bool(active_event.get("player_assisted", false))
	var has_agility_furn := has_placed_def("cat_tree") or has_placed_def("scratch_post")
	var p_catch := EventDirector.compute_mouse_catch_prob(cat, assisted, has_agility_furn)
	var caught := _rng.randf() <= p_catch

	if caught:
		var fish := _rng.randi_range(38, 64)
		earn_fish(fish)
		save_data["magic_furballs"] = int(save_data["magic_furballs"]) + 1
		save_data["stats"]["mice_caught"] = int(save_data["stats"]["mice_caught"]) + 1
		if assisted:
			save_data["stats"]["mouse_assists"] = int(save_data["stats"]["mouse_assists"]) + 1
		cat["mice_caught"] = int(cat.get("mice_caught", 0)) + 1
		cat["state"] = "celebrate_catch"
		cat["state_timer"] = 6.0
		cat["target_x"] = clampf(float(cat["x"]) + (100.0 if bool(cat["facing_right"]) else -100.0), 90.0, world_width - 90.0)
		cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 18.0)
		cat["needs"]["energy"] = maxf(0.0, float(cat["needs"]["energy"]) - 12.0)
		cat["growth"]["agility"] = minf(100.0, float(cat["growth"]["agility"]) + 3.0)
		cat["growth"]["courage"] = minf(100.0, float(cat["growth"]["courage"]) + 2.0)
		cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + (8.0 if assisted else 3.0)
		Personality.nudge(cat["personality"], 1.2)
		grant_keepsake("mouse_plush")
		_set_bubble(cat, "抓到老鼠啦! +%d鱼干" % fish, 4.5)
		cat_vfx_requested.emit(str(cat["id"]), "sparkle")
		floating_text_requested.emit(float(cat["x"]), 82.0, "+%d🐟  +3敏捷  +2胆量" % fish, "#4ADE80")
		_record_daily("mice")
		if AudioManager != null:
			AudioManager.play_sfx("catch")
		var msg := "在你的鼠标拦截助攻下，%s 成功捕获桌面老鼠！敏捷+3、胆量+2，收获 %d 小鱼干！" % [cat["name"], fish] if assisted else "%s 施展敏捷扑击捕获桌面老鼠！敏捷+3、胆量+2，收获 %d 小鱼干！" % [cat["name"], fish]
		append_journal(str(cat["name"]), "🐭", msg)
		push_toast("🎉 捕鼠成功！", "%s 抓住了老鼠！获得 %d 小鱼干 + 战利品徽章！" % [cat["name"], fish], "#22C55E")
		snapshot_requested.emit("捕鼠名场面：%s 抓住了大老鼠！" % cat["name"])
	else:
		earn_fish(10)
		save_data["stats"]["mice_missed"] = int(save_data["stats"]["mice_missed"]) + 1
		cat["mice_missed"] = int(cat.get("mice_missed", 0)) + 1
		cat["state"] = "miss_embarrassed"
		cat["state_timer"] = 4.5
		cat["needs"]["mood"] = maxf(0.0, float(cat["needs"]["mood"]) - 5.0)
		cat["needs"]["energy"] = maxf(0.0, float(cat["needs"]["energy"]) - 10.0)
		cat["growth"]["agility"] = minf(100.0, float(cat["growth"]["agility"]) + 1.2)
		cat["growth"]["courage"] = minf(100.0, float(cat["growth"]["courage"]) + 0.5)
		_set_bubble(cat, "脚滑了...舔爪子掩饰", 4.0)
		cat_vfx_requested.emit(str(cat["id"]), "sweat")
		append_journal(str(cat["name"]), "💦", "%s 扑空后假装淡定舔爪子（敏捷+1.2，获得安慰奖 10 小鱼干）。" % cat["name"])
		push_toast("💦 差一点点！", "%s 扑空了，但积累了实战敏捷经验！" % cat["name"], "#38BDF8")

	active_event = {}
	_schedule_next_event()
	check_achievements()
	save_now()
	event_ended.emit("mouse_raid")
	state_changed.emit()

func interact_with_active_event() -> void:
	if active_event.is_empty() or bool(active_event.get("resolved", false)):
		return
	var etype := str(active_event["type"])
	match etype:
		"mystery_box":
			var fish := _rng.randi_range(28, 58)
			earn_fish(fish)
			save_data["stats"]["boxes_opened"] = int(save_data["stats"]["boxes_opened"]) + 1
			grant_keepsake("golden_yarn" if _rng.randf() < 0.5 else "shiny_bottlecap")
			if not (save_data["cats"] as Array).is_empty():
				var c: Dictionary = save_data["cats"][0]
				c["growth"]["curiosity"] = minf(100.0, float(c["growth"]["curiosity"]) + 2.8)
				c["needs"]["mood"] = minf(100.0, float(c["needs"]["mood"]) + 12.0)
				_set_bubble(c, "拆出 %d 小鱼干!!" % fish, 4.0)
				cat_vfx_requested.emit(str(c["id"]), "sparkle")
				append_journal(str(c["name"]), "📦", "一起拆开空降神秘纸箱，收获 %d 小鱼干与隐藏纪念品！" % fish)
			if AudioManager != null:
				AudioManager.play_sfx("box")
			push_toast("📦 开箱大吉！", "获得 %d 小鱼干 + 纪念藏品！" % fish, "#F59E0B")
			active_event = {}
			_schedule_next_event()
			check_achievements()
			save_now()
			event_ended.emit(etype)

		"moth_flutter":
			var fish := _rng.randi_range(22, 38)
			earn_fish(fish)
			save_data["stats"]["moths_caught"] = int(save_data["stats"]["moths_caught"]) + 1
			grant_keepsake("moth_feather")
			if not (save_data["cats"] as Array).is_empty():
				var c: Dictionary = save_data["cats"][0]
				# Real Newtonian ballistic pounce arc toward the moth (ZERO teleportation!)
				var moth_x := clampf(float(active_event["x"]), 65.0, world_width - 65.0)
				var moth_y := clampf(float(active_event["y"]) * 0.72, 48.0, 165.0)
				var leap_v := CatPhysicsSolver.compute_ballistic_jump(float(c["x"]), float(c["y"]), moth_x, moth_y, 24.0)
				c["vx"] = leap_v.x
				c["vy"] = leap_v.y
				c["facing_right"] = leap_v.x >= 0.0
				c["drop_through_platforms"] = true
				c["state"] = "falling"
				c["growth"]["agility"] = minf(100.0, float(c["growth"]["agility"]) + 2.6)
				c["needs"]["mood"] = minf(100.0, float(c["needs"]["mood"]) + 10.0)
				_set_bubble(c, "凌空拍中飞蛾! ✨", 3.5)
				cat_vfx_requested.emit(str(c["id"]), "sparkle")
				floating_text_requested.emit(float(c["x"]), float(c["y"]) + 50.0, "+%d🐟  +2.6敏捷" % fish, "#FDE047")
				append_journal(str(c["name"]), "🦋", "%s 高高跃起拍落窗外飞蛾，敏捷 +2.6，收获 %d 小鱼干！" % [c["name"], fish])
			if AudioManager != null:
				AudioManager.play_sfx("catch")
			push_toast("🦋 凌空捕蛾！", "敏捷 +2.6，获得 %d 小鱼干！" % fish, "#FACC15")
			active_event = {}
			_schedule_next_event()
			check_achievements()
			save_now()
			event_ended.emit(etype)

		"mouse_raid":
			active_event["player_assisted"] = true
			active_event["vx"] = -float(active_event["vx"]) * 0.72
			if AudioManager != null:
				AudioManager.play_sfx("squeak")
			push_toast("⚡ 成功截停老鼠！", "小猫捕鼠成功率大幅提升！", "#FACC15")

		"stray_visitor":
			var sid := str(active_event["stray_id"])
			var sname := str(active_event["stray_name"])
			if int(save_data["fish_coins"]) < 15:
				push_toast("🐟 小鱼干不足", "投喂流浪猫猫条需要 15 小鱼干。", "#94A3B8")
				return
			save_data["fish_coins"] = int(save_data["fish_coins"]) - 15
			var cur_bond := int(save_data["stray_bonds"].get(sid, 0)) + 35
			save_data["stray_bonds"][sid] = mini(100, cur_bond)
			if AudioManager != null:
				AudioManager.play_sfx("meow", 1.12)
			if cur_bond >= 100:
				var recruited := recruit_stray(active_event["stray_data"])
				if recruited:
					active_event = {}
					_schedule_next_event()
					event_ended.emit(etype)
			else:
				push_toast("🐾 「%s」开心吃下猫条！" % sname, "访客好感度提升至 %d%%（满 100%% 即可收编入户）" % mini(100, cur_bond), "#F472B6")
			save_now()

		"focus_gift":
			var fish := _rng.randi_range(30, 50)
			earn_fish(fish)
			grant_keepsake("shiny_bottlecap")
			if AudioManager != null:
				AudioManager.play_sfx("box")
			push_toast("🎁 领取专注赠礼！", "获得 %d 小鱼干与闪亮瓶盖藏品！" % fish, "#34D399")
			active_event = {}
			_schedule_next_event()
			check_achievements()
			save_now()
			event_ended.emit(etype)

	state_changed.emit()

func recruit_stray(stray_data: Dictionary) -> bool:
	var sid := str(stray_data["id"])
	if (save_data["stray_recruited"] as Array).has(sid):
		return false
	if (save_data["cats"] as Array).size() >= MAX_CATS:
		push_toast("🏠 猫窝已满员（5只）", "「%s」留下一枚友谊铃铛作为纪念，以后还会常来看你！" % stray_data["name"], "#F472B6")
		grant_keepsake("stray_bell")
		return false
	var new_cat := _create_cat_dict(
		str(stray_data["name"]),
		str(stray_data["skin_id"]),
		Personality.create(
			float(stray_data["courage"]),
			float(stray_data["sociability"]),
			float(stray_data["activity"]),
			float(stray_data["curiosity"]),
			float(stray_data["appetite"])
		)
	)
	(save_data["cats"] as Array).append(new_cat)
	(save_data["stray_recruited"] as Array).append(sid)
	if not (save_data["owned_skins"] as Array).has(stray_data["skin_id"]):
		(save_data["owned_skins"] as Array).append(stray_data["skin_id"])
	grant_keepsake("stray_bell")
	selected_cat_id = str(new_cat["id"])
	append_journal(str(stray_data["name"]), "🏡", "流浪猫「%s」被你的温柔打动，正式成为桌面猫窝的新成员！" % stray_data["name"])
	push_toast("🏡 成功收编流浪猫！", "「%s」正式加入你的桌面大家庭！" % stray_data["name"], "#22C55E")
	if AudioManager != null:
		AudioManager.play_sfx("achievement")
	check_achievements()
	save_now()
	state_changed.emit()
	return true

# --- Player Interactions & Care ---

func get_cat_index(cat_id: String) -> int:
	for i in range(save_data.get("cats", []).size()):
		if str(save_data["cats"][i]["id"]) == cat_id:
			return i
	return -1

func get_selected_cat() -> Dictionary:
	var idx := get_cat_index(selected_cat_id)
	if idx >= 0:
		return save_data["cats"][idx]
	if not (save_data.get("cats", []) as Array).is_empty():
		selected_cat_id = str(save_data["cats"][0]["id"])
		return save_data["cats"][0]
	return {}

func pet_cat(cat_id: String, zone: String = "head") -> void:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	selected_cat_id = cat_id
	var cat: Dictionary = save_data["cats"][idx]
	save_data["stats"]["pets"] = int(save_data["stats"]["pets"]) + 1
	if AudioManager != null:
		AudioManager.play_sfx("purr_short" if zone != "tail" else "meow", 1.18 if zone == "tail" else 1.0)

	# PetMD Petting-Induced Overstimulation Curve (0.62..0.85 warning tell -> >=0.85 playful hop-away!)
	var next_arousal := clampf(float(cat.get("pet_arousal", 0.0)) + 0.16, 0.0, 1.0)
	cat["pet_arousal"] = next_arousal
	if str(cat["state"]) != "scared_hide" and zone != "tail" and next_arousal >= 0.85:
		cat["pet_arousal"] = 0.28
		if not bool(cat["is_typing_mode"]):
			var away_dir := -1.0 if float(cat["x"]) > world_width * 0.5 else 1.0
			cat["facing_right"] = away_dir > 0.0
			cat["state"] = "walk"
			cat["target_x"] = clampf(float(cat["x"]) + away_dir * 135.0, 90.0, world_width - 90.0)
			cat["state_timer"] = 3.2
		_set_bubble(cat, "摸够啦本喵要冷静一下~", 3.2)
		cat_vfx_requested.emit(cat_id, "sparkle")
		state_changed.emit()
		return

	if str(cat["state"]) == "scared_hide":
		cat["state"] = "loaf"
		cat["state_timer"] = 4.0
		cat["growth"]["courage"] = minf(100.0, float(cat["growth"]["courage"]) + 2.5)
		cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + 8.0
		cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 16.0)
		_set_bubble(cat, "不害怕啦，呼噜噜♥", 3.6)
		if not active_event.is_empty() and str(active_event.get("type", "")) == "thunderstorm":
			save_data["stats"]["thunder_comforts"] = int(save_data["stats"]["thunder_comforts"]) + 1
			grant_keepsake("rain_crystal")
			append_journal(str(cat["name"]), "⛈️", "在雷雨夜被你温柔安抚，胆量 +2.5、亲密度大幅提升！")
	elif zone == "tail":
		# Startled playful tail hop launched purely via vertical velocity impulse (ZERO y teleport!)
		cat["facing_right"] = not bool(cat["facing_right"])
		cat["vx"] = (105.0 if bool(cat["facing_right"]) else -105.0)
		cat["vy"] = 310.0
		cat["drop_through_platforms"] = true
		cat["state"] = "falling"
		cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 5.0)
		_set_bubble(cat, "呀! 别抓本喵尾巴!", 2.8)
	elif zone == "belly":
		# University of Edinburgh / PetMD Belly Trust Rule:
		# High bond/trusting -> ecstatic belly_roll; low bond+aloof or overstimulated -> playful bunny_kick!
		var bond_lv := 1 + int(float(cat["growth"]["bond_points"]) / 100.0)
		if (bond_lv >= 2 or not Personality.is_aloof(cat["personality"])) and next_arousal < 0.62:
			if not bool(cat["is_typing_mode"]):
				cat["state"] = "belly_roll"
				cat["state_timer"] = 4.6
			cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 14.0)
			cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + 6.0
			earn_fish(3)
			_set_bubble(cat, "翻肚皮给撸~ 呼噜噜♥", 3.4)
		else:
			if not bool(cat["is_typing_mode"]):
				cat["state"] = "bunny_kick"
				cat["state_timer"] = 3.2
			cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 5.0)
			_set_bubble(cat, "肚皮只是展示信任，不准乱摸喵!", 3.2)
	elif zone == "chin":
		if not bool(cat["is_typing_mode"]):
			cat["state"] = "chin_scratch"
			cat["state_timer"] = 3.8
		cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 13.0)
		cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + 5.5
		earn_fish(2)
		_set_bubble(cat, "（耳朵微微压平，尾巴轻甩…）" if next_arousal >= 0.62 else "挠下巴最舒服啦~ 呼噜♥", 3.2)
	elif Personality.is_aloof(cat["personality"]) and float(cat["needs"]["mood"]) > 90.0:
		_set_bubble(cat, "摸够啦，朕要高冷一会儿", 2.8)
		cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + 1.5
	else:
		if not bool(cat["is_typing_mode"]):
			cat["state"] = "head_pat"
			cat["state_timer"] = 2.8
		cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 11.0)
		cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + 4.5
		earn_fish(2)
		if next_arousal >= 0.62:
			_set_bubble(cat, "（耳朵微微压平，尾巴轻甩…）", 3.0)
		else:
			_set_bubble(cat, "摸头贴贴呼噜噜♥" if Personality.is_clingy(cat["personality"]) else "摸头好舒服~♥", 2.8)

	if int(save_data.get("onboarding_step", 4)) == 0:
		save_data["onboarding_step"] = 1

	cat_vfx_requested.emit(cat_id, "heart" if zone != "tail" else "sparkle")
	floating_text_requested.emit(float(cat["x"]), float(cat["y"]) + 76.0, "+2🐟 +心情", "#FB7185")
	_record_daily("pets")
	check_achievements()
	state_changed.emit()

func trigger_cute_trick(cat_id: String) -> void:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	var cat: Dictionary = save_data["cats"][idx]
	if bool(cat["is_typing_mode"]) or bool(cat["is_away_exploring"]):
		return
	var tricks := [
		["belly_bask", 6.2, "四脚朝天躺炕露肚皮~ ♥"],
		["sun_sprawl", 6.5, "侧躺摊大饼晒太阳~"],
		["face_wash", 5.0, "抱脸洗脸干干净净~"],
		["stretch", 4.4, "伸个大大的猫式懒腰~"],
		["knead", 5.2, "踩奶呼噜噜~ ♥"],
		["blep", 4.5, "吐个小舌头 :p"],
		["yawn", 3.4, "哈啊——好困~"],
		["chase_tail", 4.2, "扑住自己的尾巴啦!"],
		["scratch_ear", 3.8, "后脚挠挠痒~"]
	]
	var picked: Array = tricks[_rng.randi() % tricks.size()]
	cat["state"] = str(picked[0])
	cat["state_timer"] = float(picked[1])
	_set_bubble(cat, str(picked[2]), 3.2)
	cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 8.0)
	cat_vfx_requested.emit(cat_id, "sparkle")
	if AudioManager != null:
		AudioManager.play_sfx("meow", _rng.randf_range(0.95, 1.22))
	state_changed.emit()

func feed_cat(cat_id: String, premium_can: bool = false) -> void:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	var cost := 25 if premium_can else 8
	if int(save_data["fish_coins"]) < cost:
		push_toast("🐟 小鱼干不足", "需要 %d 小鱼干，再摸摸猫或抓只老鼠吧~" % cost, "#94A3B8")
		return
	save_data["fish_coins"] = int(save_data["fish_coins"]) - cost
	save_data["stats"]["feedings"] = int(save_data["stats"]["feedings"]) + 1
	var cat: Dictionary = save_data["cats"][idx]
	if AudioManager != null:
		AudioManager.play_sfx("meow", 1.05 if premium_can else 0.96)

	if bool(cat.get("is_away_exploring", false)):
		cat["is_away_exploring"] = false
		cat["state"] = "eat"
		cat["state_timer"] = 5.0
		cat["needs"]["hunger"] = 82.0
		cat["needs"]["mood"] = 78.0
		_set_bubble(cat, "闻到香喷喷小鱼干回家啦!", 4.5)
		append_journal(str(cat["name"]), "🏠", "%s 闻到你摆好的猫粮，傲娇地跑回猫窝啦！" % cat["name"])
		save_now()
		state_changed.emit()
		return

	var picky := Personality.is_picky(cat["personality"])
	var h_gain := 44.0 if premium_can else (19.0 if picky else 30.0)
	var m_gain := (28.0 if picky else 20.0) if premium_can else (5.0 if picky else 9.0)
	var prev_bcs := float(cat.get("body_condition", 5.0))
	var prev_lbl := SkinSpec.bcs_condition_label(prev_bcs)
	var bcs_gain := 0.22 if premium_can else 0.10
	var next_bcs := clampf(prev_bcs + bcs_gain, 3.6, 7.2)
	cat["body_condition"] = next_bcs
	var next_lbl := SkinSpec.bcs_condition_label(next_bcs)
	cat["needs"]["hunger"] = minf(100.0, float(cat["needs"]["hunger"]) + h_gain)
	cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + m_gain)
	cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + (9.0 if premium_can else 3.5)
	cat["neglect_seconds"] = 0.0
	if not bool(cat["is_typing_mode"]):
		cat["state"] = "eat"
		cat["state_timer"] = 5.2
		cat["eat_duration"] = 5.2
		cat["eat_style"] = "tuna_can" if premium_can else "kibble"
		cat["active_furniture_id"] = ""
		cat["target_x"] = float(cat["x"])
		cat["vx"] = 0.0
	if next_lbl != prev_lbl:
		_set_bubble(cat, "吃得圆润啦~ (%s)" % next_lbl, 4.0)
		append_journal(str(cat["name"]), "🐾", "%s 最近干饭超香，体态进入「%s」(BCS %.1f)！" % [cat["name"], next_lbl, next_bcs])
	else:
		_set_bubble(cat, "金枪鱼罐头最棒!! ♥" if premium_can else "香喷喷~", 3.5)
	cat_vfx_requested.emit(cat_id, "heart")
	floating_text_requested.emit(float(cat["x"]), float(cat["y"]) + 74.0, "+%d饱食" % int(h_gain), "#FB923C")
	_record_daily("feeds")
	check_achievements()
	save_now()
	state_changed.emit()

func groom_cat(cat_id: String) -> void:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	var cat: Dictionary = save_data["cats"][idx]
	save_data["stats"]["groomings"] = int(save_data["stats"]["groomings"]) + 1
	cat["needs"]["hygiene"] = minf(100.0, float(cat["needs"]["hygiene"]) + 34.0)
	cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 8.0)
	cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + 4.0
	if not bool(cat["is_typing_mode"]):
		cat["state"] = "groom"
		cat["state_timer"] = 4.0
	_set_bubble(cat, "毛毛梳得好蓬松✨", 3.2)
	cat_vfx_requested.emit(cat_id, "sparkle")
	if AudioManager != null:
		AudioManager.play_sfx("purr_short", 1.08)
	_record_daily("grooms")
	check_achievements()
	state_changed.emit()

func give_medicine(cat_id: String) -> void:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	var cat: Dictionary = save_data["cats"][idx]
	if not bool(cat["is_sick"]):
		return
	if int(save_data["fish_coins"]) < 20:
		push_toast("🐟 小鱼干不足", "购买猫猫药丸需要 20 小鱼干。", "#94A3B8")
		return
	save_data["fish_coins"] = int(save_data["fish_coins"]) - 20
	cat["is_sick"] = false
	cat["neglect_seconds"] = 0.0
	cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 16.0)
	_set_bubble(cat, "满血复活喵! ✨", 3.5)
	append_journal(str(cat["name"]), "💊", "吃下药丸后，%s 很快恢复了活蹦乱跳！" % cat["name"])
	save_now()
	state_changed.emit()

func toggle_typing_mode(cat_id: String) -> void:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	var cat: Dictionary = save_data["cats"][idx]
	cat["is_typing_mode"] = not bool(cat["is_typing_mode"])
	if bool(cat["is_typing_mode"]):
		if float(cat["y"]) > 4.0:
			cat["state"] = "falling"
			cat["drop_through_platforms"] = true
			cat["vy"] = 50.0
		else:
			cat["state"] = "typing_desk"
		cat["target_x"] = clampf(float(cat["x"]), 140.0, world_width - 140.0)
		_set_bubble(cat, "趴桌陪你敲代码! ⌨️", 3.5)
	else:
		cat["state"] = "idle"
		cat["state_timer"] = 2.0
		_set_bubble(cat, "下班去巡逻啦~", 2.8)
	if AudioManager != null:
		AudioManager.play_sfx("click")
	save_now()
	state_changed.emit()

func on_typing_beat(play_sound: bool = true) -> void:
	typing_pulse = 1.0
	typing_left_paw = not typing_left_paw
	var has_typist := false
	for cat in save_data.get("cats", []):
		if bool(cat.get("is_typing_mode", false)) and not bool(cat.get("is_away_exploring", false)):
			has_typist = true
			break
	if not has_typist:
		return
	if play_sound and AudioManager != null:
		AudioManager.play_sfx("key_tap", _rng.randf_range(0.92, 1.12))
	save_data["stats"]["keystrokes_mirrored"] = int(save_data["stats"]["keystrokes_mirrored"]) + 1
	_record_daily("typing")
	var step_req := 22 if has_placed_def("gaming_desk") else 32
	if int(save_data["stats"]["keystrokes_mirrored"]) % step_req == 0:
		earn_fish(2)
		for cat in save_data["cats"]:
			if bool(cat["is_typing_mode"]):
				cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + 0.6
				floating_text_requested.emit(float(cat["x"]), 95.0, "+2🐟", "#FACC15")
		check_achievements()

func begin_drag_cat(cat_id: String) -> void:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	selected_cat_id = cat_id
	save_data["cats"][idx]["state"] = "picked_up"
	_set_bubble(save_data["cats"][idx], "呀! 提溜起来啦~", 2.0)

func update_drag_cat(cat_id: String, new_x: float, new_y_from_floor: float) -> void:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	save_data["cats"][idx]["x"] = clampf(new_x, 55.0, world_width - 55.0)
	save_data["cats"][idx]["y"] = clampf(new_y_from_floor, 0.0, world_height - 100.0)
	save_data["cats"][idx]["target_x"] = save_data["cats"][idx]["x"]
	save_data["cats"][idx]["target_y"] = 0.0

func end_drag_cat(cat_id: String, release_vx: float = 0.0, release_vy: float = 0.0) -> void:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	var cat: Dictionary = save_data["cats"][idx]
	if float(cat["y"]) > 6.0 or absf(release_vx) > 75.0 or release_vy > 40.0:
		cat["state"] = "falling"
		cat["drop_through_platforms"] = false # Allow landing on windows, cat trees & vacuum when gently tossed!
		cat["vx"] = clampf(release_vx, -CatPhysicsSolver.MAX_FLICK_VX, CatPhysicsSolver.MAX_FLICK_VX)
		cat["vy"] = clampf(release_vy, -140.0, CatPhysicsSolver.MAX_FLICK_VY)
	else:
		cat["y"] = 0.0
		cat["vx"] = 0.0
		cat["vy"] = 0.0
		cat["is_grounded"] = true
		cat["support_y"] = 0.0
		cat["state"] = "typing_desk" if bool(cat["is_typing_mode"]) else "idle"
		cat["state_timer"] = 2.0
		cat_vfx_requested.emit(cat_id, "dust")
		cat_landed_impact.emit(cat_id, 180.0)
	cat["target_y"] = 0.0

func brush_cat_stroke(cat_id: String) -> void:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	var cat: Dictionary = save_data["cats"][idx]
	cat["needs"]["hygiene"] = minf(100.0, float(cat["needs"]["hygiene"]) + 6.5)
	cat["needs"]["mood"] = minf(100.0, float(cat["needs"]["mood"]) + 4.0)
	cat["growth"]["bond_points"] = float(cat["growth"]["bond_points"]) + 1.8
	save_data["stats"]["groomings"] = int(save_data["stats"]["groomings"]) + 1
	var cnt := int(_brush_stroke_acc.get(cat_id, 0)) + 1
	_brush_stroke_acc[cat_id] = cnt
	if cnt % 8 == 0:
		save_data["magic_furballs"] = int(save_data["magic_furballs"]) + 1
		_set_bubble(cat, "梳出一团完美毛球✨ +1毛球", 3.2)
		cat_vfx_requested.emit(cat_id, "sparkle")
	else:
		_set_bubble(cat, "舒服得眯眼睛啦~ 呼噜♥", 2.0)
		cat_vfx_requested.emit(cat_id, "heart")
	if AudioManager != null:
		AudioManager.play_sfx("purr_short", _rng.randf_range(0.95, 1.12))
	_record_daily("grooms")
	check_achievements()
	state_changed.emit()

func click_furniture(furn_id: String) -> bool:
	for f in save_data.get("placed_furniture", []):
		if str(f["id"]) != furn_id:
			continue
		var def_id := str(f["def_id"])
		var fx := float(f["x"])
		var fstates: Dictionary = save_data.get("furniture_states", {"lamp_on": true, "vacuum_turbo": false})
		match def_id:
			"cardboard_box":
				if poke_cardboard_box(furn_id):
					_record_daily("plays")
					return true
			"food_bowl", "outdoor_dish", "auto_feeder":
				var sel := get_selected_cat()
				if not sel.is_empty():
					feed_cat(str(sel["id"]), false)
					return true
			"cozy_lamp":
				fstates["lamp_on"] = not bool(fstates.get("lamp_on", true))
				save_data["furniture_states"] = fstates
				floating_text_requested.emit(fx, 86.0, "💡 暖光开启" if bool(fstates["lamp_on"]) else "🌙 暖光关闭", "#FEF08A")
				if AudioManager != null:
					AudioManager.play_sfx("click")
				state_changed.emit()
				return true
			"robot_vacuum":
				fstates["vacuum_turbo"] = not bool(fstates.get("vacuum_turbo", false))
				save_data["furniture_states"] = fstates
				floating_text_requested.emit(fx, 44.0, "⚡ 扫地机涡轮模式!" if bool(fstates["vacuum_turbo"]) else "扫地机标准巡航", "#38BDF8")
				if AudioManager != null:
					AudioManager.play_sfx("click", 1.25)
				state_changed.emit()
				return true
			"fish_tank":
				floating_text_requested.emit(fx, 68.0, "🐠 咕噜冒泡~", "#38BDF8")
				if AudioManager != null:
					AudioManager.play_sfx("click", 1.4)
				return true
	return false

func poke_cardboard_box(furn_id: String) -> bool:
	for i in range(save_data["cats"].size()):
		var c: Dictionary = save_data["cats"][i]
		if str(c["state"]) == "play_box" and str(c.get("active_furniture_id", "")) == furn_id:
			# Launch cleanly out of cardboard box via real ballistic velocity (ZERO y teleport!)
			c["vx"] = (115.0 if bool(c["facing_right"]) else -115.0)
			c["vy"] = 410.0
			c["drop_through_platforms"] = true
			c["state"] = "falling"
			c["needs"]["mood"] = minf(100.0, float(c["needs"]["mood"]) + 9.0)
			c["growth"]["curiosity"] = minf(100.0, float(c["growth"]["curiosity"]) + 1.0)
			_set_bubble(c, "喵?! 谁戳本喵纸箱!", 3.2)
			cat_vfx_requested.emit(str(c["id"]), "sparkle")
			if AudioManager != null:
				AudioManager.play_sfx("meow", 1.2)
			state_changed.emit()
			return true
	return false

func recall_all_cats() -> void:
	for cat in save_data.get("cats", []):
		if float(cat["y"]) > 4.0:
			# Drop smoothly under real gravity instead of teleporting!
			cat["state"] = "falling"
			cat["drop_through_platforms"] = true
			cat["vy"] = 80.0
			cat["vx"] = 0.0
		elif str(cat["state"]) in ["perch_high", "perch_window", "zoomies", "ride_vacuum"]:
			cat["state"] = "loaf"
			cat["state_timer"] = 4.0
		cat["target_y"] = 0.0
	state_changed.emit()

func set_active_tool(tool_name: String) -> void:
	active_tool = tool_name
	laser_active = (tool_name == "laser")
	if tool_name == "feather_wand":
		push_toast("🪶 羽毛逗猫棒已拿出", "挥动鼠标逗猫扑跳！按 ESC 或再点一次收起。", "#38BDF8")
	elif tool_name == "throw_treat":
		push_toast("🐟 抛小鱼干模式", "点击桌面任意位置抛出小鱼干（5 鱼干/次），按 ESC 退出！", "#FB923C")
	elif tool_name == "throw_ball":
		push_toast("🎾 弹力球玩具", "点击桌面抛出弹力球，全屏猫咪狂奔追拍！（免费无限玩，ESC 退出）", "#A3E635")
	elif tool_name == "brush":
		push_toast("🪮 随手顺毛梳", "按住鼠标在猫咪身上来回轻刷，满 8 次掉奇迹毛球！按 ESC 退出。", "#C084FC")
	elif tool_name == "laser":
		push_toast("🔴 激光笔已开启", "移动鼠标吸引猫咪追击，左键点击或按 ESC 关闭。", "#EF4444")
	state_changed.emit()

func throw_bouncy_ball(start_x: float, start_y_from_floor: float = 160.0) -> void:
	if bouncy_balls.size() >= 2:
		bouncy_balls.remove_at(0)
	bouncy_balls.append({
		"x": clampf(start_x, 45.0, world_width - 45.0),
		"y": clampf(start_y_from_floor, 45.0, 360.0),
		"vx": _rng.randf_range(160.0, 320.0) * (1.0 if _rng.randf() < 0.5 else -1.0),
		"vy": 220.0,
		"rot": 0.0,
		"life": 18.0
	})
	if AudioManager != null:
		AudioManager.play_sfx("click", 1.35)
	_record_daily("plays")

func throw_fish_treat(target_x: float, start_y_from_floor: float = 120.0) -> bool:
	if int(save_data["fish_coins"]) < 5:
		push_toast("🐟 小鱼干不足", "抛出一次小鱼干零食需要 5 小鱼干。", "#94A3B8")
		return false
	save_data["fish_coins"] = int(save_data["fish_coins"]) - 5
	thrown_treats.append({
		"x": clampf(target_x, 55.0, world_width - 55.0),
		"y": clampf(start_y_from_floor, 40.0, 260.0),
		"vx": _rng.randf_range(-55.0, 55.0),
		"vy": 170.0,
		"life": 18.0
	})
	if AudioManager != null:
		AudioManager.play_sfx("click", 1.2)
	_record_daily("feeds")
	_record_daily("plays")
	state_changed.emit()
	return true

# --- Shop, Furniture, Skins, Studio, Multi-Cat ---

func buy_or_toggle_furniture(def_id: String) -> void:
	var def := Catalogs.find_furniture(def_id)
	if def.is_empty():
		return
	var owned: Array = save_data["owned_furniture"]
	if not owned.has(def_id):
		var price := int(def["price"])
		if int(save_data["fish_coins"]) < price:
			push_toast("🐟 小鱼干不足", "购买「%s」需要 %d 小鱼干。" % [def["name"], price], "#94A3B8")
			return
		save_data["fish_coins"] = int(save_data["fish_coins"]) - price
		owned.append(def_id)
		if AudioManager != null:
			AudioManager.play_sfx("box")
		push_toast("🛋️ 购买成功！", "已解锁家具「%s」并摆放到猫窝！" % def["name"], "#22C55E")

	var placed: Array = save_data["placed_furniture"]
	for i in range(placed.size()):
		if str(placed[i]["def_id"]) == def_id:
			placed.remove_at(i)
			save_now()
			state_changed.emit()
			return

	var slot_x := clampf(110.0 + fmod(float(placed.size() * 145), maxf(300.0, world_width - 220.0)), 80.0, world_width - 80.0)
	placed.append({"id": "f_%s_%d" % [def_id, Time.get_ticks_msec()], "def_id": def_id, "x": slot_x})
	_check_home_level_up()
	check_achievements()
	save_now()
	state_changed.emit()

func move_furniture(furn_id: String, new_x: float) -> void:
	for f in save_data["placed_furniture"]:
		if str(f["id"]) == furn_id:
			f["x"] = clampf(new_x, 60.0, world_width - 60.0)
			return

func buy_or_equip_skin(skin_id: String, cat_id: String = "") -> void:
	buy_or_apply_skin(skin_id, cat_id if not cat_id.is_empty() else selected_cat_id)

func buy_or_apply_skin(skin_id: String, cat_id: String = "") -> void:
	var skin := SkinSpec.find_skin(skin_id, save_data["custom_skins"])
	var owned: Array = save_data["owned_skins"]
	var newly_unlocked := false
	if not owned.has(skin_id):
		var price := int(skin["meta"]["unlock_price"])
		if int(save_data["fish_coins"]) < price:
			push_toast("🐟 小鱼干不足", "解锁皮肤「%s」需要 %d 小鱼干。" % [skin["meta"]["display_name"], price], "#94A3B8")
			return
		save_data["fish_coins"] = int(save_data["fish_coins"]) - price
		owned.append(skin_id)
		newly_unlocked = true
		if AudioManager != null:
			AudioManager.play_sfx("catch")
		push_toast("🎨 新花色解锁！", "已获得原创皮肤「%s」！" % skin["meta"]["display_name"], "#C084FC")

	var target_cid := cat_id if not cat_id.is_empty() else selected_cat_id
	var idx := get_cat_index(target_cid)
	if idx < 0 and not (save_data["cats"] as Array).is_empty():
		idx = 0
	if idx >= 0:
		var cat: Dictionary = save_data["cats"][idx]
		cat["skin_id"] = skin_id
		_set_bubble(cat, "换新皮肤啦✨", 3.0)
		cat_vfx_requested.emit(str(cat["id"]), "sparkle")
		if not newly_unlocked:
			if AudioManager != null:
				AudioManager.play_sfx("click", 1.2)
			push_toast("✨ 皮肤已更换！", "%s 已换上「%s」" % [str(cat["name"]), str(skin["meta"]["display_name"])], "#38BDF8")
	check_achievements()
	save_now()
	state_changed.emit()

func buy_or_toggle_accessory(acc_id: String, cat_id: String) -> void:
	var target_acc: Dictionary = {}
	for a in Catalogs.accessory_list():
		if a["id"] == acc_id:
			target_acc = a
			break
	if target_acc.is_empty():
		return
	var owned: Array = save_data["owned_accessories"]
	if not owned.has(acc_id):
		var price := int(target_acc["price"])
		if int(save_data["fish_coins"]) < price:
			push_toast("🐟 小鱼干不足", "购买配饰「%s」需要 %d 小鱼干。" % [target_acc["name"], price], "#94A3B8")
			return
		save_data["fish_coins"] = int(save_data["fish_coins"]) - price
		owned.append(acc_id)

	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	var equipped: Array = save_data["cats"][idx]["accessories"]
	if equipped.has(acc_id):
		equipped.erase(acc_id)
	else:
		# Replace same slot
		var slot := str(target_acc["slot"])
		for other_id in equipped.duplicate():
			for a in Catalogs.accessory_list():
				if a["id"] == other_id and str(a["slot"]) == slot:
					equipped.erase(other_id)
		equipped.append(acc_id)
	if AudioManager != null:
		AudioManager.play_sfx("click")
	check_achievements()
	save_now()
	state_changed.emit()

func register_custom_skin(skin_dict: Dictionary, apply_to_selected: bool = true) -> Dictionary:
	var res := SkinSpec.validate_dict(skin_dict)
	if not res["ok"]:
		return res
	var sid := str(skin_dict["meta"]["id"])
	var customs: Array = save_data["custom_skins"]
	for i in range(customs.size() - 1, -1, -1):
		if str(customs[i]["meta"]["id"]) == sid:
			customs.remove_at(i)
	customs.append(skin_dict.duplicate(true))
	if not (save_data["owned_skins"] as Array).has(sid):
		(save_data["owned_skins"] as Array).append(sid)
	if apply_to_selected and not selected_cat_id.is_empty():
		var idx := get_cat_index(selected_cat_id)
		if idx >= 0:
			save_data["cats"][idx]["skin_id"] = sid
	push_toast("🎨 原创皮肤已保存！", "已注册 .ocskin 皮肤「%s」！" % skin_dict["meta"]["display_name"], "#C084FC")
	check_achievements()
	save_now()
	state_changed.emit()
	return {"ok": true, "error": ""}

func adopt_new_cat(cat_name: String, skin_id: String) -> bool:
	if (save_data["cats"] as Array).size() >= MAX_CATS:
		push_toast("🏠 猫窝已满员", "最多可同时养育 %d 只猫咪！" % MAX_CATS, "#94A3B8")
		return false
	if int(save_data["fish_coins"]) < ADOPT_COST:
		push_toast("🐟 小鱼干不足", "领养新猫咪需要 %d 小鱼干。" % ADOPT_COST, "#94A3B8")
		return false
	save_data["fish_coins"] = int(save_data["fish_coins"]) - ADOPT_COST
	var trimmed := cat_name.strip_edges()
	var final_name := trimmed if not trimmed.is_empty() else "小咪%d" % ((save_data["cats"] as Array).size() + 1)
	var new_cat := _create_cat_dict(final_name, skin_id, Personality.create_random(_rng))
	(save_data["cats"] as Array).append(new_cat)
	selected_cat_id = str(new_cat["id"])
	var tags := " / ".join(Personality.trait_tags(new_cat["personality"]))
	append_journal(final_name, "🎉", "新成员「%s」加入桌面大家庭！性格标签：%s。" % [final_name, tags])
	push_toast("🎉 领养成功！", "欢迎「%s」（%s）入住猫窝！" % [final_name, tags], "#22C55E")
	if AudioManager != null:
		AudioManager.play_sfx("achievement")
	check_achievements()
	save_now()
	state_changed.emit()
	return true

func start_pomodoro(minutes: int) -> void:
	pomo_total_sec = float(minutes * 60)
	pomo_remaining_sec = pomo_total_sec
	pomo_running = true
	if not (save_data["cats"] as Array).is_empty():
		var c: Dictionary = save_data["cats"][0]
		if not bool(c["is_away_exploring"]):
			c["is_typing_mode"] = true
			c["state"] = "typing_desk"
			_set_bubble(c, "专注 %d 分钟开始! ⌨️" % minutes, 4.0)
	state_changed.emit()

func stop_pomodoro() -> void:
	pomo_running = false
	pomo_remaining_sec = pomo_total_sec
	state_changed.emit()

func advance_onboarding() -> void:
	save_data["onboarding_step"] = mini(4, int(save_data.get("onboarding_step", 0)) + 1)
	save_now()
	state_changed.emit()

func skip_onboarding() -> void:
	save_data["onboarding_step"] = 4
	save_now()
	state_changed.emit()

# --- Helpers, Achievements & Persistence ---

func toggle_motion_debug() -> void:
	motion_debug_enabled = not motion_debug_enabled
	push_toast("🦴 运动与骨骼调试视图", "已开启四足 IK 骨骼/着地状态/重心实时可视化！" if motion_debug_enabled else "已关闭运动调试视图。", "#38BDF8")
	state_changed.emit()

func set_cat_body_type(cat_id: String, body_type: String) -> bool:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return false
	if body_type != "auto" and not SkinSpec.BODY_TYPES.has(body_type):
		return false
	var cat: Dictionary = save_data["cats"][idx]
	cat["body_type_override"] = body_type
	var skin := SkinSpec.find_skin(str(cat["skin_id"]), save_data["custom_skins"])
	var prof := SkinSpec.resolve_body_profile(skin, float(cat.get("body_condition", 5.0)), body_type)
	var tag := "品种默认 (%s)" % prof["type_label"] if body_type == "auto" else str(prof["type_label"])
	_set_bubble(cat, "新体型: %s ✨" % tag, 3.0)
	if AudioManager != null:
		AudioManager.play_sfx("click", 1.12)
	save_now()
	state_changed.emit()
	return true

func set_cat_bcs(cat_id: String, new_bcs: float) -> bool:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return false
	var cat: Dictionary = save_data["cats"][idx]
	cat["body_condition"] = clampf(new_bcs, 3.6, 7.2)
	save_now()
	state_changed.emit()
	return true

func trigger_demo_action(cat_id: String, action_id: String) -> void:
	var idx := get_cat_index(cat_id)
	if idx < 0:
		return
	var cat: Dictionary = save_data["cats"][idx]
	if bool(cat.get("is_away_exploring", false)):
		return
	cat["is_typing_mode"] = false
	var cur_x := float(cat["x"])
	var far_x := (world_width - 140.0) if cur_x < world_width * 0.5 else 140.0
	match action_id:
		"walk":
			cat["state"] = "walk"
			cat["target_x"] = far_x
			cat["state_timer"] = 6.5
			_set_bubble(cat, "优雅猫步巡逻中~ 🐾", 3.0)
		"run":
			cat["state"] = "zoomies"
			cat["target_x"] = far_x
			cat["state_timer"] = 6.0
			_set_bubble(cat, "四脚全开冲刺跑酷!! ⚡", 3.0)
		"sun_sprawl":
			cat["state"] = "sun_sprawl"
			cat["target_x"] = cur_x
			cat["state_timer"] = 7.5
			_set_bubble(cat, "侧躺摊大饼晒太阳~ ☀️", 3.0)
		"belly_bask":
			cat["state"] = "belly_bask"
			cat["target_x"] = cur_x
			cat["state_timer"] = 7.0
			_set_bubble(cat, "四脚朝天露肚皮~ ♥", 3.0)
		_:
			cat["state"] = "sit"
			cat["target_x"] = cur_x
			cat["state_timer"] = 5.0
	state_changed.emit()

func get_cat_body_summary(cat: Dictionary) -> Dictionary:
	var skin := SkinSpec.find_skin(str(cat.get("skin_id", "cyber_egyptian")), save_data.get("custom_skins", []))
	var bcs := float(cat.get("body_condition", 5.0))
	var ovr := str(cat.get("body_type_override", "auto"))
	var prof := SkinSpec.resolve_body_profile(skin, bcs, ovr)
	var age_days := float(int(Time.get_unix_time_from_system()) - int(cat.get("adopted_unix", 0))) / 86400.0
	prof["stage_label"] = "幼猫期" if age_days < 3.0 else ("青年期" if age_days < 10.0 else "成年期")
	prof["override"] = ovr
	return prof

func _create_cat_dict(cat_name: String, skin_id: String, personality: Dictionary) -> Dictionary:
	return {
		"id": "cat_%d_%d" % [Time.get_ticks_usec(), _rng.randi_range(100, 999)],
		"name": cat_name,
		"skin_id": skin_id,
		"body_condition": 5.0,
		"body_type_override": "auto",
		"pet_arousal": 0.0,
		"accessories": [],
		"personality": personality,
		"needs": {"hunger": 88.0, "mood": 88.0, "energy": 92.0, "hygiene": 92.0},
		"growth": {"agility": 20.0, "courage": 20.0, "curiosity": 20.0, "bond_points": 15.0},
		"adopted_unix": int(Time.get_unix_time_from_system()),
		"care_mistakes": 0,
		"neglect_seconds": 0.0,
		"is_sick": false,
		"is_away_exploring": false,
		"is_typing_mode": false,
		"state": "idle",
		"state_timer": 2.5,
		"x": _rng.randf_range(140.0, maxf(240.0, world_width - 140.0)),
		"y": 0.0,
		"target_x": _rng.randf_range(140.0, maxf(240.0, world_width - 140.0)),
		"target_y": 0.0,
		"facing_right": true,
		"active_furniture_id": "",
		"bubble": "喵~ 请多指教!",
		"bubble_timer": 4.0,
		"cooldowns": {},
		"mice_caught": 0,
		"mice_missed": 0
	}

func earn_fish(amount: int) -> void:
	save_data["fish_coins"] = int(save_data["fish_coins"]) + amount
	save_data["total_fish_earned"] = int(save_data.get("total_fish_earned", 0)) + amount

func grant_keepsake(ks_id: String) -> void:
	var ks: Dictionary = save_data["keepsakes"]
	ks[ks_id] = int(ks.get(ks_id, 0)) + 1

func has_placed_def(def_id: String) -> bool:
	for f in save_data.get("placed_furniture", []):
		if str(f["def_id"]) == def_id:
			return true
	return false

func has_placed_flag(flag_key: String) -> bool:
	for f in save_data.get("placed_furniture", []):
		var def := Catalogs.find_furniture(str(f["def_id"]))
		if bool(def.get(flag_key, false)):
			return true
	return false

func _find_furniture_x(def_id: String, fallback_x: float) -> float:
	for f in save_data.get("placed_furniture", []):
		if str(f["def_id"]) == def_id:
			return float(f["x"])
	return fallback_x

func _comfort_bonus_for(cat: Dictionary) -> float:
	var fid := str(cat.get("active_furniture_id", ""))
	if fid.is_empty():
		return 0.0
	for f in save_data.get("placed_furniture", []):
		if str(f["id"]) == fid:
			return float(Catalogs.find_furniture(str(f["def_id"])).get("comfort", 0.0))
	return 0.0

func _check_multi_cat_social() -> void:
	var cats: Array = save_data.get("cats", [])
	if cats.size() < 2:
		return
	for i in range(cats.size()):
		for j in range(i + 1, cats.size()):
			var a: Dictionary = cats[i]
			var b: Dictionary = cats[j]
			if bool(a["is_away_exploring"]) or bool(b["is_away_exploring"]) or bool(a["is_typing_mode"]) or bool(b["is_typing_mode"]):
				continue
			if str(a["state"]) in ["picked_up", "falling", "chase_mouse", "pounce_prep"] or str(b["state"]) in ["picked_up", "falling", "chase_mouse", "pounce_prep"]:
				continue
			if absf(float(a["x"]) - float(b["x"])) < 105.0 and absf(float(a["y"]) - float(b["y"])) < 24.0:
				var a_left := float(a["x"]) <= float(b["x"])
				var mid_x := (float(a["x"]) + float(b["x"])) * 0.5
				var box_x := _find_furniture_x("cardboard_box", -999.0)
				if box_x > 0.0 and absf(mid_x - box_x) < 95.0 and _rng.randf() < 0.45:
					# Playful cardboard box paw-bap tussle!
					a["state"] = "box_tussle"; b["state"] = "box_tussle"
					a["state_timer"] = 4.5; b["state_timer"] = 4.5
					a["target_x"] = mid_x - 24.0; b["target_x"] = mid_x + 24.0
					a["facing_right"] = true; b["facing_right"] = false
					_set_bubble(a, "这个纸箱我先看到的!", 3.5)
					_set_bubble(b, "挤一挤嘛别小气!", 3.5)
					cat_vfx_requested.emit(str(a["id"]), "dust")
				elif float(a["needs"]["energy"]) < 58.0 and float(b["needs"]["energy"]) < 58.0:
					# Cozy side-by-side cuddle nap pile!
					a["state"] = "cuddle_nap"; b["state"] = "cuddle_nap"
					a["state_timer"] = 14.0; b["state_timer"] = 14.0
					a["target_x"] = mid_x - 18.0; b["target_x"] = mid_x + 18.0
					a["facing_right"] = true; b["facing_right"] = false
					a["needs"]["mood"] = minf(100.0, float(a["needs"]["mood"]) + 10.0)
					b["needs"]["mood"] = minf(100.0, float(b["needs"]["mood"]) + 10.0)
					_set_bubble(a, "贴在一起叠叠乐午睡~", 3.5)
					_set_bubble(b, "暖呼呼 Zzz...", 3.5)
					cat_vfx_requested.emit(str(a["id"]), "heart")
				else:
					# Nose-to-nose mutual social grooming!
					a["state"] = "social_groom"; b["state"] = "social_groom"
					a["state_timer"] = 5.5; b["state_timer"] = 5.5
					a["target_x"] = mid_x - (24.0 if a_left else -24.0)
					b["target_x"] = mid_x + (24.0 if a_left else -24.0)
					a["facing_right"] = a_left; b["facing_right"] = not a_left
					a["needs"]["mood"] = minf(100.0, float(a["needs"]["mood"]) + 10.0)
					b["needs"]["mood"] = minf(100.0, float(b["needs"]["mood"]) + 10.0)
					a["needs"]["hygiene"] = minf(100.0, float(a["needs"]["hygiene"]) + 8.0)
					b["needs"]["hygiene"] = minf(100.0, float(b["needs"]["hygiene"]) + 8.0)
					_set_bubble(a, "给 %s 舔舔耳朵♥" % b["name"], 3.5)
					_set_bubble(b, "蹭蹭 %s 好舒服~" % a["name"], 3.5)
					cat_vfx_requested.emit(str(a["id"]), "heart")
				return

func _set_bubble(cat: Dictionary, text: String, dur: float) -> void:
	cat["bubble"] = text
	cat["bubble_timer"] = dur

func append_journal(cat_name: String, icon: String, message: String) -> void:
	var list: Array = save_data["journal"]
	list.push_front({"unix": int(Time.get_unix_time_from_system()), "cat_name": cat_name, "icon": icon, "message": message})
	if list.size() > 100:
		list.resize(100)

func push_toast(title: String, subtitle: String, accent: String = "#F59E0B") -> void:
	toast_pushed.emit(title, subtitle, accent)

func check_achievements() -> void:
	var st: Dictionary = save_data["stats"]
	var cats: Array = save_data["cats"]
	var max_bond := 1
	var max_agility := 0.0
	var max_courage := 0.0
	for c in cats:
		max_bond = maxi(max_bond, 1 + int(float(c["growth"]["bond_points"]) / 100.0))
		max_agility = maxf(max_agility, float(c["growth"]["agility"]))
		max_courage = maxf(max_courage, float(c["growth"]["courage"]))

	var conds := {
		"pet_1": int(st["pets"]) >= 1,
		"pet_25": int(st["pets"]) >= 25,
		"pet_100": int(st["pets"]) >= 100,
		"feed_1": int(st["feedings"]) >= 1,
		"feed_30": int(st["feedings"]) >= 30,
		"groom_10": int(st["groomings"]) >= 10,
		"mouse_1": int(st["mice_caught"]) >= 1,
		"mouse_5": int(st["mice_caught"]) >= 5,
		"mouse_15": int(st["mice_caught"]) >= 15,
		"mouse_assist": int(st["mouse_assists"]) >= 1,
		"mouse_miss": int(st["mice_missed"]) >= 1,
		"box_1": int(st["boxes_opened"]) >= 1,
		"box_5": int(st["boxes_opened"]) >= 5,
		"moth_3": int(st["moths_caught"]) >= 3,
		"thunder_comfort": int(st["thunder_comforts"]) >= 1,
		"zoomies_1": int(st["zoomies_seen"]) >= 1,
		"stray_meet": int(st["strays_met"]) >= 1,
		"stray_recruit": (save_data["stray_recruited"] as Array).size() >= 1,
		"cats_2": cats.size() >= 2,
		"cats_3": cats.size() >= 3,
		"cats_5": cats.size() >= 5,
		"brave_ally": int(st["brave_ally_saves"]) >= 1,
		"furn_5": (save_data["placed_furniture"] as Array).size() >= 5,
		"furn_10": (save_data["owned_furniture"] as Array).size() >= 10,
		"furn_all": (save_data["owned_furniture"] as Array).size() >= Catalogs.furniture_list().size(),
		"auto_feed": (save_data["owned_furniture"] as Array).has("auto_feeder"),
		"auto_litter": (save_data["owned_furniture"] as Array).has("auto_litter"),
		"skin_4": (save_data["owned_skins"] as Array).size() >= 4,
		"skin_8": (save_data["owned_skins"] as Array).size() >= 8,
		"custom_skin": (save_data["custom_skins"] as Array).size() >= 1,
		"acc_4": (save_data["owned_accessories"] as Array).size() >= 4,
		"typing_100": int(st["keystrokes_mirrored"]) >= 100,
		"typing_1000": int(st["keystrokes_mirrored"]) >= 1000,
		"pomo_1": int(st["pomodoros_completed"]) >= 1,
		"pomo_5": int(st["pomodoros_completed"]) >= 5,
		"bond_5": max_bond >= 5,
		"agility_60": max_agility >= 60.0,
		"courage_60": max_courage >= 60.0,
		"keepsake_4": (save_data["keepsakes"] as Dictionary).size() >= 4,
		"fish_1000": int(save_data.get("total_fish_earned", 0)) >= 1000
	}

	var unlocked: Array = save_data["unlocked_achievements"]
	for ach in Catalogs.achievement_list():
		var aid := str(ach["id"])
		if bool(conds.get(aid, false)) and not unlocked.has(aid):
			unlocked.append(aid)
			earn_fish(int(ach["reward"]))
			if SteamAdapter != null:
				SteamAdapter.unlock_achievement(aid)
			if AudioManager != null:
				AudioManager.play_sfx("achievement")
			achievement_unlocked.emit(ach)
			push_toast("🏆 成就解锁：%s" % ach["title"], "%s（+%d 小鱼干）" % [ach["desc"], int(ach["reward"])], "#FACC15")

func _update_steam_rich_presence() -> void:
	if SteamAdapter == null:
		return
	var cats_count := (save_data.get("cats", []) as Array).size()
	var mice := int(save_data["stats"].get("mice_caught", 0))
	SteamAdapter.set_rich_presence("桌面上养了 %d 只猫 · 已捕获 %d 只老鼠" % [cats_count, mice])

func save_now() -> void:
	SaveManager.write_save(save_data, _custom_save_path, sim_clock.now_unix())

func reset_save() -> void:
	save_data = SaveManager.make_starter_save(world_width)
	selected_cat_id = str(save_data["cats"][0]["id"])
	active_event = {}
	save_now()
	_apply_settings_to_services()
	push_toast("存档已重置", "重新开启与「煤球」的桌面新生活！", "#38BDF8")
	state_changed.emit()
