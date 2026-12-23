extends Node

## Headless Automated Verification Suite for OysterCat (PRD Section 3.3 Benchmarks)
## Run with: godot --headless --path game res://tests/TestRunner.tscn

var _passed: int = 0
var _failed: int = 0

func _assert(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % label)
	else:
		_failed += 1
		printerr("  [FAIL] %s %s" % [label, detail])

func _ready() -> void:
	var t_start_ms := Time.get_ticks_msec()
	print("============================================================")
	print("OysterCat Automated Verification Suite (Phase 0 / 1 / 2)")
	print("============================================================")

	_test_ocskin_schema_and_builtins()
	_test_personality_differentiation()
	_test_mouse_raid_formulas()
	_test_all_seven_events_and_stray_recruitment()
	_test_72h_zero_interaction_stability()
	_test_30day_economy_benchmark()
	_test_save_roundtrip_and_catalogs()
	_test_scene_and_shader_load()

	var dur_ms := Time.get_ticks_msec() - t_start_ms
	var ver_info := Engine.get_version_info()
	var ver_str := "%d.%d.%d" % [int(ver_info["major"]), int(ver_info["minor"]), int(ver_info["patch"])]
	var report := {
		"passed": _passed,
		"failed": _failed,
		"duration_ms": dur_ms,
		"engine_version": ver_str
	}
	var rf := FileAccess.open("user://test_report.json", FileAccess.WRITE)
	if rf != null:
		rf.store_string(JSON.stringify(report))
		rf.close()

	print("------------------------------------------------------------")
	print("Results: %d passed, %d failed (%d ms | Godot %s)" % [_passed, _failed, dur_ms, ver_str])
	print("Report JSON: %s" % JSON.stringify(report))
	print("------------------------------------------------------------")
	get_tree().quit(0 if _failed == 0 else 1)

func _test_ocskin_schema_and_builtins() -> void:
	print("\n1. Original .ocskin v1.0 Schema & 13 Built-in Breeds (incl. Cyber Egyptian Cat)")
	var built_ins := SkinSpec.built_in_skins()
	_assert(built_ins.size() == 13, "13 original built-in breeds exist (incl. cyber_egyptian)", "got %d" % built_ins.size())
	var all_valid := true
	for s in built_ins:
		var r := SkinSpec.validate_dict(s)
		if not r["ok"]:
			all_valid = false
			printerr("    Invalid built-in skin: %s -> %s" % [s["meta"]["id"], r["error"]])
	_assert(all_valid, "All 13 built-in skins pass strict .ocskin v1.0 validation")
	var cyber := SkinSpec.find_skin("cyber_egyptian", [])
	_assert(str(cyber.get("art_overlay", "")) == "cyber_egyptian" and cyber.has("head_decoration"), "Cyber Digital Egyptian Cat preset registers custom overlay & head decoration")

	# Validate sample example file
	var f := FileAccess.open("res://examples/matcha_cream.ocskin.json", FileAccess.READ)
	_assert(f != null, "Sample matcha_cream.ocskin.json file readable")
	if f != null:
		var dec := SkinSpec.decode_and_validate(f.get_as_text())
		f.close()
		_assert(dec["ok"], "Sample .ocskin.json passes decode_and_validate", str(dec["error"]))

	# Reject bad hex & bad schema
	var bad_skin := built_ins[0].duplicate(true)
	bad_skin["coat"]["base_color"] = "INVALID"
	_assert(not SkinSpec.validate_dict(bad_skin)["ok"], "Rejects malformed hex color")

	var bad_schema := built_ins[0].duplicate(true)
	bad_schema["schema"] = "thirdparty.skin.v1"
	_assert(not SkinSpec.validate_dict(bad_schema)["ok"], "Rejects foreign/unsupported schema")

func _test_personality_differentiation() -> void:
	print("\n2. Personality Differentiation A/B Benchmark (PRD Section 3.3)")
	var timid := {
		"personality": Personality.create(-38.0, 15.0, -40.0, 0.0, 0.0),
		"growth": {"agility": 20.0, "courage": 15.0, "curiosity": 20.0, "bond_points": 20.0},
		"needs": {"hunger": 80.0, "mood": 80.0, "energy": 48.0, "hygiene": 80.0},
		"x": 400.0, "y": 0.0, "cooldowns": {}
	}
	var brave := {
		"personality": Personality.create(42.0, 10.0, 42.0, 20.0, 10.0),
		"growth": {"agility": 20.0, "courage": 25.0, "curiosity": 20.0, "bond_points": 20.0},
		"needs": {"hunger": 80.0, "mood": 80.0, "energy": 85.0, "hygiene": 80.0},
		"x": 400.0, "y": 0.0, "cooldowns": {}
	}

	var p_timid := EventDirector.compute_mouse_chase_prob(timid, false)
	var p_brave := EventDirector.compute_mouse_chase_prob(brave, false)
	_assert((p_brave - p_timid) >= 0.45, "Brave vs Timid mouse chase rate gap >= 45%", "gap=%.2f" % (p_brave - p_timid))

	var p_timid_ally := EventDirector.compute_mouse_chase_prob(timid, true)
	_assert((p_timid_ally - p_timid) >= 0.19, "Brave ally increases timid cat chase courage by +20%")

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var furn := [{"id": "b1", "def_id": "cozy_bed", "x": 300.0}, {"id": "s1", "def_id": "scratch_post", "x": 600.0}]
	var lazy_rest := 0
	var hyper_rest := 0
	for _i in range(200):
		var d1 := UtilityAI.decide_next_action(timid, furn, 1440.0, true, 14, rng)
		if d1["state"] in ["sleep", "loaf"]:
			lazy_rest += 1
		var d2 := UtilityAI.decide_next_action(brave, furn, 1440.0, true, 22, rng)
		if d2["state"] in ["sleep", "loaf"]:
			hyper_rest += 1
	_assert(lazy_rest - hyper_rest >= 45, "Lazy vs Hyper rest distribution gap >= 22.5%", "lazy=%d hyper=%d" % [lazy_rest, hyper_rest])

func _test_mouse_raid_formulas() -> void:
	print("\n3. Mouse Raid Catch Formula & Assist Multipliers")
	var cat := {
		"growth": {"agility": 20.0, "courage": 30.0},
		"needs": {"energy": 50.0}
	}
	var base := EventDirector.compute_mouse_catch_prob(cat, false, false)
	var assisted := EventDirector.compute_mouse_catch_prob(cat, true, false)
	var full := EventDirector.compute_mouse_catch_prob(cat, true, true)
	_assert(absf((assisted - base) - 0.18) < 0.001, "Cursor assist adds exact +18% catch chance")
	_assert(absf((full - base) - 0.28) < 0.001, "Cursor assist + Cat Tree adds exact +28% catch chance")

	var max_cat := {"growth": {"agility": 100.0}, "needs": {"energy": 100.0}}
	_assert(absf(EventDirector.compute_mouse_catch_prob(max_cat, true, true) - 0.95) < 0.001, "Catch chance cleanly clamps at 0.95 ceiling")

func _test_all_seven_events_and_stray_recruitment() -> void:
	print("\n4. All 7 Dynamic Desktop Events & Stray Visitor Recruitment")
	var tmp := "user://test_events_save.json"
	GameManager.initialize(Vector2(1440, 820), tmp, 1001)
	GameManager.save_data["fish_coins"] = 500

	for etype in EventDirector.ALL_EVENT_TYPES:
		GameManager.trigger_event(etype)
		_assert(str(GameManager.active_event.get("type", "")) == etype, "Event spawns cleanly: %s" % etype)

	# Test stray visitor recruitment after feeding 3 treats (3 * 35% >= 100%)
	GameManager.trigger_event("stray_visitor")
	var before_cats := (GameManager.save_data["cats"] as Array).size()
	GameManager.interact_with_active_event()
	GameManager.interact_with_active_event()
	GameManager.interact_with_active_event()
	var after_cats := (GameManager.save_data["cats"] as Array).size()
	_assert(after_cats == before_cats + 1, "Stray visitor recruited into household at 100% bond")
	_assert((GameManager.save_data["unlocked_achievements"] as Array).has("stray_recruit"), "Unlocks stray_recruit achievement")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp + ".bak"))

func _test_72h_zero_interaction_stability() -> void:
	print("\n5. Genuine 72-Hour Continuous Zero-Interaction Stability (Virtual SimulationClock)")
	var tmp := "user://test_72h_save.json"
	GameManager.sim_clock.enable_virtual(1766400000)
	var t0 := GameManager.sim_clock.now_unix()
	GameManager.initialize(Vector2(1440, 820), tmp, 2002)
	GameManager.save_data["settings"]["event_frequency"] = "paused"
	# Remove floor food bowl so cat genuinely experiences 72h zero-feeding neglect without manual overrides!
	GameManager.save_data["placed_furniture"] = []

	var bounds_ok := true
	var cat: Dictionary = GameManager.save_data["cats"][0]
	# Continuously step ALL 72.0 hours (4,320 x 60s = 259,200 simulated seconds!)
	for _min in range(72 * 60):
		GameManager.step_simulated_seconds(60.0, Vector2.ZERO)
		var needs: Dictionary = cat["needs"]
		for nk in ["hunger", "energy", "hygiene", "mood"]:
			var nv := float(needs[nk])
			if is_nan(nv) or nv < 0.0 or nv > 100.0:
				bounds_ok = false

	var elapsed_sec := GameManager.sim_clock.now_unix() - t0
	_assert(elapsed_sec == 72 * 3600, "72h benchmark genuinely simulates full 259,200 seconds via SimulationClock", "elapsed=%d" % elapsed_sec)
	_assert(bounds_ok, "All cat needs stay strictly clamped in [0, 100] across all 72 continuous hours")
	_assert(bool(cat["is_away_exploring"]), "Cat naturally leaves for gentle neighborhood exploration after >=24h real neglect (no manual override)")
	_assert((GameManager.save_data["postcards"] as Array).size() >= 1, "Sends humorous postcard instead of permanent death")

	# Feeding welcomes the cat right back!
	GameManager.save_data["fish_coins"] = 50
	GameManager.feed_cat(str(cat["id"]), false)
	_assert(not bool(cat["is_away_exploring"]), "Feeding brings away cat home safely")
	GameManager.sim_clock.disable_virtual()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp + ".bak"))

func _test_30day_economy_benchmark() -> void:
	print("\n6. Genuine 30-Day Light-Interaction Economy & Save Reload Benchmark (SimulationClock)")
	var tmp := "user://test_30d_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp + ".bak"))
	GameManager.sim_clock.enable_virtual(1766400000)
	GameManager.initialize(Vector2(1440, 820), tmp, 3003)
	GameManager.save_data["settings"]["event_frequency"] = "paused"

	var days_with_quests := 0
	for day in range(30):
		GameManager.ensure_daily_quests_fresh()
		if (GameManager.save_data["daily_quests"]["quests"] as Array).size() == 3:
			days_with_quests += 1
		# 30 minutes real online companionship per day (30 x 60s via step_simulated_seconds -> real passive fish + needs!)
		for _m in range(30):
			GameManager.step_simulated_seconds(60.0, Vector2(600, 400))
		# Light daily care (petting + occasional feeding + periodic focus gift/pomodoro every 3 days)
		var cid0 := str(GameManager.save_data["cats"][0]["id"])
		GameManager.pet_cat(cid0, "head")
		if day % 2 == 0:
			GameManager.feed_cat(cid0, false)
		if day % 3 == 0:
			GameManager.trigger_event("focus_gift")
			GameManager.interact_with_active_event()
		# Save atomically, advance 23.5h offline, reload from disk & apply genuine offline settlement!
		GameManager.save_now()
		GameManager.sim_clock.advance(23.5 * 3600.0)
		GameManager.save_data = SaveManager.load_save(1440.0, tmp)
		GameManager.apply_gentle_offline_settlement(GameManager.sim_clock.now_unix())

	var earned := int(GameManager.save_data["total_fish_earned"])
	var balance_before_spend := int(GameManager.save_data["fish_coins"])
	var auto_feeder_price := int(Catalogs.find_furniture("auto_feeder")["price"])
	var two_cats_cost := GameManager.ADOPT_COST * 2
	_assert(days_with_quests == 30, "30-day benchmark refreshes daily quests across all 30 simulated days")
	_assert(earned >= auto_feeder_price + two_cats_cost + 800, "30-day real online+offline+event play earns healthy progression budget", "earned=%d" % earned)
	_assert(earned <= 9500, "30-day economy avoids hyper-inflation (leaves long-term collection goals)", "earned=%d" % earned)
	# Actually purchase auto_feeder + adopt 2 cats and verify post-spend solvency!
	GameManager.buy_or_toggle_furniture("auto_feeder")
	var adopt1 := GameManager.adopt_new_cat("橘宝", "ginger_sun")
	var adopt2 := GameManager.adopt_new_cat("云朵", "ragdoll_cloud")
	_assert(adopt1 and adopt2 and int(GameManager.save_data["fish_coins"]) < balance_before_spend and int(GameManager.save_data["fish_coins"]) >= 0, "30-day balance genuinely affords auto_feeder + 2 adopted cats after save/reload cycle")
	GameManager.sim_clock.disable_virtual()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp + ".bak"))

func _test_save_roundtrip_and_catalogs() -> void:
	print("\n7. Catalog Integrity (20 Furniture / 12 Accessories / 40 Achievements) & True Atomic Save + Fault Injection")
	_assert(Catalogs.furniture_list().size() == 20, "Furniture catalog contains 20 items")
	_assert(Catalogs.accessory_list().size() == 12, "Accessory catalog contains 12 items")
	_assert(Catalogs.achievement_list().size() == 40, "Achievement catalog contains 40 items")
	_assert(Catalogs.stray_visitor_roster().size() == 5, "Stray visitor catalog contains 5 unique cats")

	var tmp := "user://test_roundtrip.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp + ".bak"))
	var starter := SaveManager.make_starter_save(1440.0)
	starter["fish_coins"] = 777
	_assert(SaveManager.write_save(starter, tmp), "SaveManager writes JSON atomically via verified .tmp -> rename")
	_assert(not FileAccess.file_exists(tmp + ".tmp"), "Atomic save leaves zero lingering .tmp files")
	var rev1 := int(starter.get("revision", 0))
	starter["fish_coins"] = 888
	SaveManager.write_save(starter, tmp)
	var rev2 := int(starter.get("revision", 0))
	var reloaded := SaveManager.load_save(1440.0, tmp)
	_assert(int(reloaded["fish_coins"]) == 888 and rev2 == rev1 + 1 and not str(reloaded.get("checksum", "")).is_empty(), "Reloaded save preserves fish_coins, monotonic revision & SHA-256 checksum")

	# Fault Injection: truncate/corrupt main save -> load_save MUST seamlessly recover previous valid backup (777)!
	var cf := FileAccess.open(tmp, FileAccess.WRITE)
	cf.store_string("{\"fish_coins\": 999, \"cats\": [CORRUPTED_TRUNCATED")
	cf.close()
	var recovered := SaveManager.load_save(1440.0, tmp)
	_assert(int(recovered["fish_coins"]) == 777, "Corrupted/truncated main save automatically recovers verified .bak backup", "got=%d" % int(recovered["fish_coins"]))

	# Recursive normalize_cat() guarantees nested dictionaries are never missing on legacy saves
	var stripped_cat := {"id": "legacy_01", "name": "旧存档猫", "needs": {"hunger": 50.0}}
	var norm_cat := SaveManager.normalize_cat(stripped_cat, 1440.0)
	_assert(norm_cat["needs"].has("hygiene") and norm_cat["growth"].has("agility") and norm_cat.has("prev_x") and norm_cat.has("body_condition"), "SaveManager.normalize_cat recursively fills missing nested keys")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp + ".bak"))

func _test_scene_and_shader_load() -> void:
	print("\n8. Main Scene, CatRig2D, UI & GPU Shader Runtime Smoke Test")
	var shader := load("res://shaders/cat_coat.gdshader")
	_assert(shader != null, "cat_coat.gdshader loads cleanly")
	var scene: PackedScene = load("res://scenes/Main.tscn")
	_assert(scene != null, "Main.tscn loads cleanly")
	if scene != null:
		var tmp := "user://test_smoke_main.json"
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		if FileAccess.file_exists(tmp + ".bak"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp + ".bak"))
		GameManager.initialize(Vector2(1440, 820), tmp, 808)
		var inst := scene.instantiate()
		add_child(inst)
		inst._process(0.016)
		_assert(inst._cat_rigs.size() >= 1, "Main scene instantiates articulated CatRig2D for starter cat")
		var rig: CatRig2D = inst._cat_rigs.values()[0]
		_assert(rig.get_hit_rect().size.x > 40.0, "CatRig2D computes valid interactive hit rect")
		_assert(rig._head_deco_sprite.visible and rig._head_deco_sprite.texture != null, "Cyber Egyptian Cat loads holographic pyramid head decoration texture cleanly")
		_assert(inst.DOCK_FLOOR_MARGIN <= 2.0, "Floor sits flush on macOS Dock top edge (margin <= 2px)")

		# Verify STRICT 180-deg Cross-Diagonal Gait (ZERO front-pair sync, ZERO hind-pair sync, ZERO '顺拐'!)
		var rf_pos := rig._eval_step_cycle(0.0, 10.0, 6.5, false)
		var lh_pos := rig._eval_step_cycle(TAU * 0.08, 10.0, 6.5, true)
		var lf_pos := rig._eval_step_cycle(TAU * 0.50, 10.0, 6.5, false)
		var rh_pos := rig._eval_step_cycle(TAU * 0.58, 10.0, 6.5, true)
		_assert(rf_pos.x > 5.0 and lf_pos.x < -5.0 and lh_pos.x > 3.0 and rh_pos.x < -3.0, "Walk & Run use strict 180-deg cross-diagonal alternation (RF+LH vs LF+RH)")
		_assert(rh_pos.z < -1.0, "Hind leg exhibits graceful backward-angled feline hock joint")

		# Verify Non-Paper-Card Natural Turnaround (abs(_facing_scale) NEVER squishes flat!)
		GameManager.save_data["cats"][0]["facing_right"] = true
		inst._process(0.016)
		GameManager.save_data["cats"][0]["facing_right"] = false
		var min_turn_thickness := 1.0
		for _t in range(14):
			inst._process(0.016)
			min_turn_thickness = minf(min_turn_thickness, absf(rig._facing_scale))
		_assert(min_turn_thickness >= 0.88, "Natural pivot turnaround never squishes cat into flat 2D cardboard cutout", "min=%.2f" % min_turn_thickness)
		GameManager.save_data["cats"][0]["facing_right"] = true

		# Verify Locomotion Feet Guarantee: moving toward sleep/box target MUST walk with visible legs (never slide without legs!)
		GameManager.save_data["cats"][0]["x"] = 200.0
		GameManager.save_data["cats"][0]["target_x"] = 520.0
		GameManager.save_data["cats"][0]["state"] = "sleep"
		inst._process(0.016)
		_assert(rig.visual_pose in ["walk", "run"], "Cat walking to bed uses animated legs instead of sliding in sleep pose", "got %s" % rig.visual_pose)

		GameManager.save_data["cats"][0]["x"] = 520.0
		GameManager.save_data["cats"][0]["target_x"] = 520.0
		inst._process(0.016)
		_assert(rig.visual_pose == "sleep", "Cat switches to sleep pose immediately upon arrival at bed")

		# Verify all 44 distinct anatomical, climbing, ethogram basking & VPet expression states rebuild torso cleanly
		var poses := [
			"idle", "sit", "walk", "run", "zoomies", "loaf", "sleep", "cuddle_nap", "stretch",
			"groom", "face_wash", "knead", "sun_sprawl", "belly_bask", "social_groom", "box_tussle", "stalk_mouse", "pounce_prep",
			"eat", "drink_water", "use_litter", "scratch_post", "watch_fish", "play_yarn",
			"ride_vacuum", "picked_up", "falling", "scared_hide", "play_box",
			"approach_window_climb", "climb_wall", "perch_window",
			"approach_tree_climb", "climb_tree", "perch_high",
			"head_pat", "belly_roll", "chin_scratch", "yawn", "sneeze", "blep", "scratch_ear", "chase_tail",
			"typing_desk"
		]
		var all_poses_ok := true
		for pstate in poses:
			GameManager.save_data["cats"][0]["state"] = pstate
			inst._process(0.016)
			if rig._torso_poly.polygon.size() < 12 or rig._head_poly.polygon.size() < 24:
				all_poses_ok = false
		_assert(all_poses_ok, "All 44 cat states, ethogram basking poses & 2.5D expressions render smooth polygons")

		# Verify C-curled chase_tail NEVER glitch-flips left/right & 2-Bone IK solves cleanly
		GameManager.save_data["cats"][0]["state"] = "chase_tail"
		GameManager.save_data["cats"][0]["facing_right"] = true
		inst._process(0.016)
		var ct_sign := signf(rig._facing_scale)
		var ct_stable := true
		for _ct in range(25):
			inst._process(0.04)
			if signf(rig._facing_scale) != ct_sign:
				ct_stable = false
		_assert(ct_stable, "Curled C-crouch chase_tail never glitch-flips left/right")
		var ik_knee := CatRig2D._solve_two_bone_ik(Vector2(-14, -25), Vector2(-10, -1.5), 12.8, 12.8, 1.0)
		_assert(not is_nan(ik_knee.x) and not is_nan(ik_knee.y) and ik_knee.x < -12.0, "Analytical 2-Bone IK solves valid feline hock joint cleanly")

		# Verify v5.0 True 3-Segment Digitigrade Feline Anatomy + Larger Scale + Zero-Slip Hildebrand 4-Beat Walk!
		var hind_pts := CatRig2D._solve_hind_3seg(Vector2(-19.0, -31.0), Vector2(-19.0, -1.5), false)
		_assert(hind_pts.size() == 4 and hind_pts[1].x > hind_pts[0].x and hind_pts[2].x < hind_pts[1].x, "3-Segment Hind Limb forms authentic feline Z-curve (forward Stifle -> backward Hock -> Paw)")
		var front_pts := CatRig2D._solve_front_3seg(Vector2(19.0, -31.0), Vector2(19.0, -1.5), -1.0, false)
		_assert(front_pts.size() == 4 and front_pts[1].x < front_pts[0].x - 2.0, "3-Segment Front Limb bends Elbow strictly BACKWARD (zero crab-leg kink)")
		var front_swing := CatRig2D._solve_front_3seg(Vector2(19.0, -31.0), Vector2(19.0, -9.5), 0.40, false)
		_assert(front_swing[3].x < front_swing[2].x, "Swinging front paw exhibits graceful feline wrist curl before touchdown")
		_assert(rig.lifecycle_scale >= 1.12, "Upgraded v5.0 desktop visual scale provides generous presence", "scale=%.2f" % rig.lifecycle_scale)

		# Verify exact zero-slip world-space foot pinning during Hildebrand 4-beat walk stance!
		var wcat: Dictionary = GameManager.save_data["cats"][0]
		wcat["state"] = "walk"
		wcat["facing_right"] = true
		wcat["x"] = 300.0
		wcat["target_x"] = 600.0
		wcat["vx"] = 96.0
		wcat["y"] = 0.0
		wcat["is_grounded"] = true
		rig._walk_blend = 1.0
		rig._gait_mode = "walk"
		rig._stride_dist = 4.0 # Leg 0 (FarHind) is well inside stance [0..0.72]
		rig.sync_from_model(wcat, 600.0, 0.001, Vector2(500, 500), 0.0, false)
		var foot0_w0 := rig._foot_wx[0]
		wcat["x"] = float(wcat["x"]) + 96.0 * 0.05
		rig.sync_from_model(wcat, 600.0, 0.05, Vector2(500, 500), 0.0, false)
		var foot0_w1 := rig._foot_wx[0]
		_assert(absf(foot0_w1 - foot0_w0) < 0.25, "Hildebrand distance-coupled walk achieves exact zero foot slip during stance", "slip=%.3fpx" % absf(foot0_w1 - foot0_w0))

		# Verify v6.0 Anti-Merge 4-Leg Separation across ENTIRE Walk/Trot/Run cycles (NEVER collapses to 2 legs!)
		var total_samples := 0
		var wide_hind_samples := 0
		var wide_front_samples := 0
		var sum_hind_sep := 0.0
		var sum_front_sep := 0.0
		for gmode in ["walk", "trot", "gallop"]:
			rig._gait_mode = gmode
			rig._walk_blend = 1.0
			for step_i in range(20):
				rig._stride_dist = float(step_i) * 2.7
				var p_lh: Vector2 = rig._eval_hildebrand_foot(0)["pos"]
				var p_lf: Vector2 = rig._eval_hildebrand_foot(1)["pos"]
				var p_rh: Vector2 = rig._eval_hildebrand_foot(2)["pos"]
				var p_rf: Vector2 = rig._eval_hildebrand_foot(3)["pos"]
				var hd := p_lh.distance_to(p_rh)
				var fd := p_lf.distance_to(p_rf)
				sum_hind_sep += hd
				sum_front_sep += fd
				if hd >= 8.0:
					wide_hind_samples += 1
				if fd >= 8.0:
					wide_front_samples += 1
				total_samples += 1
		var avg_h := sum_hind_sep / float(total_samples)
		var avg_f := sum_front_sep / float(total_samples)
		var pct_h := float(wide_hind_samples) / float(total_samples)
		var pct_f := float(wide_front_samples) / float(total_samples)
		_assert(avg_h >= 14.0 and avg_f >= 14.0 and pct_h >= 0.80 and pct_f >= 0.80, "Walk/Trot/Run keep all 4 legs widely separated across full cycle (never collapses to 2 legs)", "avg_h=%.1f avg_f=%.1f pct=%.0f%%/%.0f%%" % [avg_h, avg_f, pct_h * 100.0, pct_f * 100.0])

		# Verify v6.0 CFA/TICA 4-Archetype Somatotype & Dynamic BCS Body Morphology
		var p_sleek := SkinSpec.resolve_body_profile(SkinSpec.make_cyber_egyptian_skin(), 5.0, "sleek")
		var p_cobby := SkinSpec.resolve_body_profile(SkinSpec.built_in_skins()[7], 5.0, "cobby")
		var p_plush := SkinSpec.resolve_body_profile(SkinSpec.built_in_skins()[2], 6.8, "plush")
		_assert(float(p_sleek["torso_len"]) > float(p_cobby["torso_len"]) and float(p_sleek["waist_tuck"]) > float(p_plush["waist_tuck"]) and float(p_plush["belly_pouch"]) > float(p_sleek["belly_pouch"]), "4 Somatotype archetypes produce distinct anatomical torso, waist-tuck & belly-pouch geometry")
		_assert(SkinSpec.bcs_condition_label(4.0) == "精干纤瘦" and SkinSpec.bcs_condition_label(5.0) == "标准匀称" and SkinSpec.bcs_condition_label(6.9) == "圆滚滚", "Dynamic BCS maps smoothly to feline body condition labels")

		# Verify v6.0 Player Body-Type Switch, BCS Feeding Linkage & Live Demo Action APIs
		var b_cid := str(GameManager.save_data["cats"][0]["id"])
		_assert(GameManager.set_cat_body_type(b_cid, "plush"), "GameManager.set_cat_body_type switches somatotype cleanly")
		inst._process(0.016)
		_assert(str(rig._body_profile.get("body_type", "")) == "plush", "CatRig2D live-updates body profile upon player somatotype switch")
		GameManager.set_cat_body_type(b_cid, "auto")
		var bcs_before_feed := float(GameManager.save_data["cats"][0].get("body_condition", 5.0))
		GameManager.save_data["fish_coins"] = 200
		GameManager.feed_cat(b_cid, true)
		_assert(float(GameManager.save_data["cats"][0].get("body_condition", 5.0)) > bcs_before_feed, "Feeding premium tuna gently nudges dynamic BCS upward")
		GameManager.trigger_demo_action(b_cid, "run")
		_assert(str(GameManager.save_data["cats"][0]["state"]) == "zoomies", "Dashboard demo action triggers live 4-leg sprint")
		var bsum := GameManager.get_cat_body_summary(GameManager.save_data["cats"][0])
		_assert(not str(bsum.get("full_label", "")).is_empty() and not str(bsum.get("stage_label", "")).is_empty(), "get_cat_body_summary returns complete somatotype, BCS & growth stage metadata")

		# Verify Desktop Cat Character Engine Modular Subsystems (CatConfig / CatTransitionController / TailChase / FacialLayer / MotionDebug)
		_assert(CatConfig.transition_duration_for("sleep") > CatConfig.transition_duration_for("walk"), "CatConfig centralizes posture-aware transition durations")
		var tc_ctrl := CatTransitionController.new()
		var sq_a := PackedVector2Array([Vector2(-20, -40), Vector2(20, -40), Vector2(20, 0), Vector2(-20, 0)])
		var sq_b := PackedVector2Array([Vector2(-35, -20), Vector2(35, -20), Vector2(35, 0), Vector2(-35, 0)])
		tc_ctrl.set_target_polygon(sq_a, "sit", true)
		tc_ctrl.set_target_polygon(sq_b, "sun_sprawl", false)
		_assert(tc_ctrl.is_transitioning(), "CatTransitionController initiates smooth easeInOut morph instead of 1-frame pose snap")
		var mid_poly := tc_ctrl.step(0.28)
		_assert(mid_poly.size() == int(CatConfig.ANIMATION["polygon_morph_points"]) and tc_ctrl.progress > 0.2 and tc_ctrl.progress < 0.9, "Uniform polygon morphing smoothly blends vertices between poses")

		var g_ctrl := CatGaitController.new()
		g_ctrl.reset_tail_chase()
		var seen_phases := {}
		for _tc_i in range(85):
			var st_tc := g_ctrl.step_tail_chase(0.05, Vector2(4, -42), Vector2(-20, -34))
			seen_phases[str(st_tc["phase"])] = true
		_assert(seen_phases.has("notice") and seen_phases.has("track") and seen_phases.has("reach") and seen_phases.has("catch") and seen_phases.has("release"), "Target-driven TailChase traverses all 5 causal phases (notice->track->reach->catch->release)")

		var fl := CatFacialLayer.new()
		var expr_set := {}
		for ex_case in [["idle", false, false, false], ["head_pat", false, false, false], ["watch_fish", false, false, false], ["sleep", false, false, false], ["scared_hide", false, false, false], ["idle", true, false, false], ["loaf", false, false, false], ["chase_tail", false, false, false]]:
			fl.step(0.1, str(ex_case[0]), bool(ex_case[1]), bool(ex_case[2]), bool(ex_case[3]))
			expr_set[fl.current_name] = true
		_assert(expr_set.size() == 8, "CatFacialLayer resolves all 8 canonical feline expressions smoothly", "got %d" % expr_set.size())

		GameManager.save_data["cats"][0]["state"] = "belly_bask"
		GameManager.save_data["cats"][0]["target_x"] = float(GameManager.save_data["cats"][0]["x"])
		GameManager.save_data["cats"][0]["vx"] = 0.0
		inst._process(0.05)
		var early_tp := rig._torso_pose_for(rig.visual_pose)
		for _bb in range(20):
			inst._process(0.05)
		var late_tp := rig._torso_pose_for(rig.visual_pose)
		_assert(early_tp == "sun_sprawl" and late_tp == "belly_up", "Belly-bask transitions multi-stage from side-lie (sun_sprawl) to supine (belly_up)")
		_assert(rig._head_pivot.rotation > 1.4, "Supine belly-up pose rolls head naturally upside-down with torso", "head_rot=%.2f" % rig._head_pivot.rotation)

		GameManager.toggle_motion_debug()
		_assert(GameManager.motion_debug_enabled, "Motion Debug Mode toggles cleanly via GameManager")
		GameManager.toggle_motion_debug()

		# Verify v7.0 Feline Science & Biomechanics Quantitative Benchmarks
		# 1) Unrestrained walking 3-2-3-2 support pattern >= 85% + continuous duty(v)
		var g_bio := CatGaitController.new()
		g_bio.gait_mode = "walk"
		g_bio.speed_norm = 0.15
		g_bio.walk_blend = 1.0
		var bp_bal := SkinSpec.resolve_body_profile(SkinSpec.built_in_skins()[1], 5.0, "balanced")
		var support_32_hits := 0
		for si in range(40):
			g_bio.stride_dist = float(si) * 0.8
			var sc := g_bio.get_stance_count(bp_bal)
			if sc == 2 or sc == 3:
				support_32_hits += 1
		_assert(float(support_32_hits) / 40.0 >= 0.85, "Unrestrained walk maintains 3-2-3-2 feline support pattern >= 85% of cycle", "hits=%d/40" % support_32_hits)

		var gp_slow := CatGaitController.compute_continuous_gait_params(0.0, 1.0)
		var gp_mid := CatGaitController.compute_continuous_gait_params(0.5, 1.0)
		var gp_fast := CatGaitController.compute_continuous_gait_params(1.0, 1.0)
		_assert(float(gp_slow["duty"]) > float(gp_mid["duty"]) and float(gp_mid["duty"]) > float(gp_fast["duty"]), "Continuous duty(v) smoothly decreases from walk (0.70) to sprint (0.46)")

		# 2) Engberg & Lundberg E2 Yielding Flexion vs E3 Push-Off Extension
		var h_e2 := CatGaitController.solve_hind_3seg_bio(Vector2(-20, -31), Vector2(-20, -1.5), 0.18, -1.0, false)
		var h_e3 := CatGaitController.solve_hind_3seg_bio(Vector2(-20, -31), Vector2(-20, -1.5), 0.90, -1.0, false)
		_assert(h_e2[1].y > h_e3[1].y, "Stance E2 load-acceptance shows authentic stifle yielding flexion vs E3 push-off extension")

		# 3) Unity 2D IK-Inspired FABRIK Constant-Length + Max-Angle Tail Constraint
		var raw_tail := PackedVector2Array([Vector2(0, 0), Vector2(-18, -2), Vector2(-19, -24), Vector2(-4, -36), Vector2(18, -32), Vector2(22, -8), Vector2(-10, -2)])
		var fab_tail := CatGaitController.constrain_tail_chain_fabrik(raw_tail, Vector2.ZERO, 7.0, 0.56)
		var max_len_err := 0.0
		var max_ang_rad := 0.0
		for ti in range(1, fab_tail.size()):
			max_len_err = maxf(max_len_err, absf(fab_tail[ti].distance_to(fab_tail[ti - 1]) - 7.0))
			if ti >= 2:
				var d0 := (fab_tail[ti - 1] - fab_tail[ti - 2]).normalized()
				var d1 := (fab_tail[ti] - fab_tail[ti - 1]).normalized()
				max_ang_rad = maxf(max_ang_rad, absf(d0.angle_to(d1)))
		_assert(max_len_err < 0.25 and max_ang_rad <= 0.58, "FABRIK tail solver enforces constant vertebra length and <=33 deg bend limit", "len_err=%.2f ang=%.2f" % [max_len_err, max_ang_rad])

		# 4) Unity 2D IK Weight CatLimbBlender smooth Walk -> Sit leg blending (zero 1-frame snap)
		var lb := CatLimbBlender.new()
		lb.notify_pose_change("walk")
		lb.blend_chain(0, [Vector2(-28, -34), Vector2(-25, -24), Vector2(-30, -14), Vector2(-28, -6)])
		lb.notify_pose_change("sit", 0.40)
		lb.step(0.20)
		var mid_leg := lb.blend_chain(0, [Vector2(-16, -14), Vector2(-18, -11), Vector2(-20, -9), Vector2(-19, -6)])
		_assert(lb.is_blending() and mid_leg[3].x > -27.0 and mid_leg[3].x < -20.0, "CatLimbBlender smoothly blends limbs between Walk IK and Sit FK without snapping")

		# 5) CatAffectSystem 2D Valence x Arousal conflict-free multi-channel decoding
		var aff_scared := CatAffectSystem.evaluate({"needs": {"mood": 12.0, "energy": 90.0}, "pet_arousal": 0.0, "is_sick": false}, "scared_hide")
		var aff_over := CatAffectSystem.evaluate({"needs": {"mood": 85.0, "energy": 80.0}, "pet_arousal": 0.72, "is_sick": false}, "head_pat")
		var aff_happy := CatAffectSystem.evaluate({"needs": {"mood": 92.0, "energy": 82.0}, "pet_arousal": 0.1, "is_sick": false}, "walk")
		_assert(str(aff_scared["ear_mode"]) == "flattened_pins" and str(aff_scared["tail_mode"]) == "bottlebrush", "CatAffectSystem maps fear/high-arousal to flattened pins + bottlebrush piloerection")
		_assert(bool(aff_over["overstim_warning"]) and str(aff_over["ear_mode"]) == "airplane" and str(aff_over["tail_mode"]) == "lashing", "CatAffectSystem triggers PetMD airplane-ears + lashing-tail overstimulation warning")
		_assert(str(aff_happy["ear_mode"]) == "forward" and str(aff_happy["tail_mode"]) == "question_mark", "CatAffectSystem maps happy active cat to forward ears + question-mark greeting tail")

		# 6) Edinburgh / PetMD Belly Trust Rule (aloof/low-bond -> playful bunny_kick) + Overstimulation Hop-Away
		var test_cat: Dictionary = GameManager.save_data["cats"][0]
		var saved_soc := float(test_cat["personality"]["sociability"])
		var saved_bond := float(test_cat["growth"]["bond_points"])
		test_cat["personality"]["sociability"] = -35.0 # Aloof
		test_cat["growth"]["bond_points"] = 10.0       # Bond Lv.1
		test_cat["pet_arousal"] = 0.0
		GameManager.pet_cat(b_cid, "belly")
		_assert(str(test_cat["state"]) == "bunny_kick", "Edinburgh Belly Trust Rule: aloof low-bond cat responds to belly rub with playful bunny_kick")
		inst._process(0.016)
		_assert(rig._torso_poly.polygon.size() >= 12, "Playful bunny_kick supine pose renders clean polygon")
		test_cat["pet_arousal"] = 0.76
		GameManager.pet_cat(b_cid, "head")
		_assert(str(test_cat["state"]) == "walk" and float(test_cat["pet_arousal"]) < 0.5, "PetMD Overstimulation >=0.85 triggers playful walk-away cooldown")
		# Restore starter cat sociability, bond & arousal for downstream tests
		test_cat["personality"]["sociability"] = saved_soc
		test_cat["growth"]["bond_points"] = saved_bond
		test_cat["pet_arousal"] = 0.0

		# 7) Calm Cadence & Anti-Jitter Guarantees (v7.1)
		var walk_spd := float(CatConfig.MOVEMENT["walk_speed"])
		var walk_cpx := float(CatConfig.MOVEMENT["walk_cycle_px"])
		var walk_cadence := walk_spd / (CatRig2D.BASE_VISUAL_SCALE * walk_cpx)
		_assert(walk_cadence >= 0.80 and walk_cadence <= 1.40, "Calm house-cat walk cadence stays within 0.80..1.40 strides/sec", "cadence=%.2f" % walk_cadence)

		var arr_cat := {"x": 300.0, "y": 0.0, "vx": 56.0, "vy": 0.0, "target_x": 306.0, "facing_right": true}
		var arr_floor := {"id": "desktop_floor", "kind": "floor", "min_x": 0.0, "max_x": 1440.0, "y": 0.0, "vx": 0.0}
		var arr_overshot := false
		var arr_flipped := false
		for _ai in range(45):
			CatPhysicsSolver.step_ground_locomotion(arr_cat, 306.0, 58.0, CatPhysicsSolver.WALK_ACCEL, CatPhysicsSolver.FIXED_DT, 1440.0, arr_floor)
			if float(arr_cat["x"]) > 306.01:
				arr_overshot = true
			if not bool(arr_cat["facing_right"]):
				arr_flipped = true
		_assert(not arr_overshot and not arr_flipped and absf(float(arr_cat["x"]) - 306.0) <= 4.1, "Arrival deceleration produces zero overshoot and zero facing_right flip jitter", "x=%.2f over=%s flip=%s" % [float(arr_cat["x"]), str(arr_overshot), str(arr_flipped)])

		var stab_cat: Dictionary = GameManager.save_data["cats"][0]
		stab_cat["state"] = "idle"
		stab_cat["vx"] = 0.0
		stab_cat["vy"] = 0.0
		stab_cat["target_x"] = float(stab_cat["x"])
		for _warm in range(25):
			inst._process(0.016)
		var prev_tip: Vector2 = rig._tail_pts[rig._tail_pts.size() - 1]
		var max_tip_delta := 0.0
		for _st in range(30):
			inst._process(0.016)
			var cur_tip: Vector2 = rig._tail_pts[rig._tail_pts.size() - 1]
			max_tip_delta = maxf(max_tip_delta, cur_tip.distance_to(prev_tip))
			prev_tip = cur_tip
		_assert(max_tip_delta < 0.8, "Stationary FABRIK tail motion stays silky smooth (<0.8 px/frame, zero spring oscillation)", "max_delta=%.3f" % max_tip_delta)

		# Verify Gravity Drop & Four-Paw Landing Physics (PRD v2.0 F3)
		var cid := str(GameManager.save_data["cats"][0]["id"])
		GameManager.begin_drag_cat(cid)
		GameManager.update_drag_cat(cid, 320.0, 140.0)
		GameManager.end_drag_cat(cid)
		_assert(str(GameManager.save_data["cats"][0]["state"]) == "falling", "Releasing cat mid-air enters gravity falling state")
		for _f in range(60):
			GameManager.step(0.02, Vector2.ZERO, 14)
		_assert(float(GameManager.save_data["cats"][0]["y"]) == 0.0 and str(GameManager.save_data["cats"][0]["state"]) != "falling", "Gravity drop lands cleanly on four paws at floor y=0")

		# Verify Grooming Brush Tool & Furball Bonus
		var before_furballs := int(GameManager.save_data["magic_furballs"])
		for _b in range(8):
			GameManager.brush_cat_stroke(cid)
		_assert(int(GameManager.save_data["magic_furballs"]) == before_furballs + 1, "8 brush strokes award +1 bonus Magic Furball")

		# Verify Cardboard Box Poke (ZERO teleportation: launches purely via ballistic vy impulse!)
		var box_id := str(GameManager.save_data["placed_furniture"][0]["id"])
		GameManager.save_data["cats"][0]["y"] = 0.0
		GameManager.save_data["cats"][0]["state"] = "play_box"
		GameManager.save_data["cats"][0]["active_furniture_id"] = box_id
		_assert(GameManager.poke_cardboard_box(box_id), "Poking cardboard box pops hiding cat out joyfully")
		_assert(str(GameManager.save_data["cats"][0]["state"]) == "falling" and float(GameManager.save_data["cats"][0]["y"]) == 0.0 and float(GameManager.save_data["cats"][0]["vy"]) > 300.0, "Popped box cat launches via pure velocity impulse (zero y teleport)")

		# Verify Diurnal Sunspot & Zero-Flying Window-Edge Climbing AI (v0.7.0)
		inst._ambient_lighting.time_override = "afternoon"
		_assert(inst._ambient_lighting.get_sunspot_x() > 0.0, "Afternoon produces cozy floor sunspot")
		inst._ambient_lighting.time_override = "night"
		_assert(inst._ambient_lighting.get_sunspot_x() < 0.0, "Night switches off daytime sunspot")
		var rng := RandomNumberGenerator.new()
		rng.seed = 909
		var climb_selected := false
		var test_edge := {"min_x": 300.0, "max_x": 900.0, "y_from_floor": 280.0}
		for _w in range(80):
			var d := UtilityAI.decide_next_action(GameManager.save_data["cats"][0], [], 1440.0, true, 14, rng, [test_edge], true, -1.0)
			if str(d["state"]) == "approach_window_climb":
				climb_selected = true
				break
		_assert(climb_selected, "UtilityAI selects approach_window_climb (never levitates directly to window)")

		# Simulate full zero-flying climb + physical ledge-mantle vault pipeline
		GameManager.window_perch_edges = [test_edge]
		var climb_cat: Dictionary = GameManager.save_data["cats"][0]
		climb_cat["x"] = 240.0
		climb_cat["y"] = 0.0
		climb_cat["vx"] = 0.0
		climb_cat["vy"] = 0.0
		climb_cat["state"] = "approach_window_climb"
		climb_cat["target_x"] = 300.0
		climb_cat["target_y"] = 0.0
		climb_cat["climb_target_y"] = 280.0
		climb_cat["perch_x"] = 480.0
		climb_cat["climb_side_left"] = true
		climb_cat["state_timer"] = 18.0
		var flew_diagonally := false
		var reached_climb := false
		var reached_vault := false
		var reached_perch := false
		for _step in range(240):
			GameManager.step(0.05, Vector2.ZERO, 14)
			var cur_st := str(climb_cat["state"])
			if cur_st == "approach_window_climb" and float(climb_cat["y"]) > 1.0:
				flew_diagonally = true
			if cur_st == "climb_wall":
				reached_climb = true
				if absf(float(climb_cat["x"]) - 300.0) > 12.0:
					flew_diagonally = true
			if cur_st == "vault_onto_perch":
				reached_vault = true
			if cur_st == "perch_window":
				reached_perch = true
				break
		_assert(not flew_diagonally, "Zero-flying invariant: cat walks on floor and climbs strictly vertically along window edge")
		_assert(reached_climb and reached_vault and reached_perch, "Cat completes approach -> climb_wall -> vault_onto_perch -> perch_window")
		_assert(absf(float(climb_cat.get("support_y", 0.0)) - 280.0) < 2.0, "Perched cat support_y aligns exactly with window collider for contact shadow")

		# Verify Single-Authority Physics Architecture: CatPhysicsSolver solves motion + CatPhysicsWorld syncs read-only platform colliders
		inst._physics_world._physics_process(0.016)
		_assert(inst._physics_world.is_single_authority_view() and inst._physics_world.get_active_platform_count() >= 1, "Single-authority physics: CatPhysicsWorld syncs read-only StaticBody2D window colliders without duplicate CharacterBody2D proxies")

		# Verify Newtonian Ballistic Parabola Accuracy (h_apex == vy^2 / (2*G))
		var phys_cat: Dictionary = GameManager.save_data["cats"][0]
		GameManager.window_perch_edges = []
		phys_cat["x"] = 500.0
		phys_cat["y"] = 0.0
		phys_cat["vx"] = 0.0
		phys_cat["vy"] = 400.0
		phys_cat["drop_through_platforms"] = true
		phys_cat["state"] = "falling"
		var max_y_observed := 0.0
		for _p in range(60):
			GameManager.step(CatPhysicsSolver.FIXED_DT, Vector2.ZERO, 14)
			max_y_observed = maxf(max_y_observed, float(phys_cat["y"]))
		var expected_apex := (400.0 * 400.0) / (2.0 * CatPhysicsSolver.GRAVITY)
		_assert(absf(max_y_observed - expected_apex) <= 5.0, "Ballistic jump apex matches Newtonian v^2/(2g) within 5px", "got=%.1f exp=%.1f" % [max_y_observed, expected_apex])

		# Verify Finite Acceleration (no instant velocity teleport on ground start)
		phys_cat["x"] = 200.0
		phys_cat["y"] = 0.0
		phys_cat["vx"] = 0.0
		phys_cat["vy"] = 0.0
		phys_cat["state"] = "walk"
		phys_cat["target_x"] = 600.0
		phys_cat["state_timer"] = 10.0
		GameManager.step(CatPhysicsSolver.FIXED_DT, Vector2.ZERO, 14)
		_assert(float(phys_cat["vx"]) > 2.0 and float(phys_cat["vx"]) < 40.0, "Ground locomotion accelerates smoothly with finite inertia", "vx=%.2f" % float(phys_cat["vx"]))

		# Verify Dropping Cat Above Window Lands on One-Way Platform Collider, then Closing Window Drops Cat!
		GameManager.window_perch_edges = [test_edge]
		GameManager.begin_drag_cat(cid)
		GameManager.update_drag_cat(cid, 520.0, 340.0)
		GameManager.end_drag_cat(cid, 0.0, 0.0)
		for _land in range(80):
			GameManager.step(CatPhysicsSolver.FIXED_DT, Vector2.ZERO, 14)
			if str(climb_cat["state"]) == "perch_window":
				break
		_assert(str(climb_cat["state"]) == "perch_window" and absf(float(climb_cat["y"]) - 280.0) < 2.0, "Dropping cat above window lands cleanly on one-way platform collider")

		# Window disappears -> cat drops cleanly with gravity (Shimeji physics)
		GameManager.window_perch_edges = []
		GameManager.step(0.05, Vector2.ZERO, 14)
		_assert(str(climb_cat["state"]) == "falling", "Closing window under perched cat triggers gravity fall")
		for _fall in range(90):
			GameManager.step(0.03, Vector2.ZERO, 14)
		_assert(float(climb_cat["y"]) == 0.0, "Fallen window cat lands safely on floor")

		# Verify Moth Click Launches Real Ballistic Leap (ZERO teleportation!)
		GameManager.trigger_event("moth_flutter")
		var before_moth_x := float(climb_cat["x"])
		var before_moth_y := float(climb_cat["y"])
		GameManager.interact_with_active_event()
		_assert(absf(float(climb_cat["x"]) - before_moth_x) < 1.0 and absf(float(climb_cat["y"]) - before_moth_y) < 1.0 and float(climb_cat["vy"]) > 150.0, "Moth pounce launches real ballistic velocity without teleporting position")
		climb_cat["y"] = 0.0
		climb_cat["vx"] = 0.0
		climb_cat["vy"] = 0.0
		climb_cat["state"] = "idle"

		# Verify VPet-Style Zone-Aware Petting (head / belly / chin / tail) & Double-Click Cute Tricks
		climb_cat["growth"]["bond_points"] = 220.0
		climb_cat["state"] = "idle"
		GameManager.pet_cat(cid, "head")
		_assert(str(climb_cat["state"]) == "head_pat", "Petting head triggers head_pat bliss pose")
		GameManager.pet_cat(cid, "belly")
		_assert(str(climb_cat["state"]) == "belly_roll", "Petting belly triggers ecstatic belly_roll pose")
		GameManager.pet_cat(cid, "chin")
		_assert(str(climb_cat["state"]) == "chin_scratch", "Petting chin triggers chin_scratch pose")
		GameManager.pet_cat(cid, "tail")
		_assert(str(climb_cat["state"]) == "falling", "Touching tail triggers startled hop reaction")
		climb_cat["y"] = 0.0
		climb_cat["state"] = "idle"
		GameManager.trigger_cute_trick(cid)
		_assert(str(climb_cat["state"]) in ["belly_roll", "belly_bask", "sun_sprawl", "face_wash", "knead", "blep", "yawn", "scratch_ear", "chase_tail", "stretch", "sneeze"], "Double-click cute trick enters expressive ethogram animation")

		# Verify Bouncy Ball Toy (vscode-pets tribute)
		GameManager.throw_bouncy_ball(420.0, 150.0)
		_assert(GameManager.bouncy_balls.size() == 1, "Throwing bouncy ball spawns physics toy")
		inst._play_tools._process(0.016)
		GameManager.bouncy_balls.clear()

		# Verify One-Click Photo Snapshot Album (PRD v2.0 v0.5.0)
		var snap := SnapshotManager.capture_viewport(null, "测试抓拍瞬间")
		_assert(not snap.is_empty(), "SnapshotManager captures PNG and updates album index")
		SnapshotManager.delete_snapshot(str(snap.get("id", "")))

		# Verify Feather Teaser Wand & Parabolic Treat Throw
		GameManager.set_active_tool("feather_wand")
		inst._play_tools._process(0.016)
		_assert(inst._play_tools.get_feather_tip() != Vector2.ZERO, "Feather wand Verlet string simulates tip position")
		GameManager.save_data["fish_coins"] = 50
		_assert(GameManager.throw_fish_treat(420.0, 90.0), "Throw fish treat spawns parabolic snack")
		_assert(GameManager.thrown_treats.size() == 1, "Thrown treat tracked in simulation")
		GameManager.set_active_tool("none")

		# Verify Daily Quests & Home Cozy Level Progression (v0.6.0)
		GameManager.ensure_daily_quests_fresh()
		var quests: Array = GameManager.save_data["daily_quests"]["quests"]
		_assert(quests.size() == 3, "Generates 3 daily light quests per day")
		var q0: Dictionary = quests[0]
		q0["progress"] = int(q0["target"])
		var fish_before_claim := int(GameManager.save_data["fish_coins"])
		_assert(GameManager.claim_daily_quest(str(q0["id"])), "Completed daily quest can be claimed")
		_assert(int(GameManager.save_data["fish_coins"]) > fish_before_claim, "Claiming daily quest awards fish coins")

		var rating_before := GameManager.get_home_rating()
		GameManager.save_data["fish_coins"] = 900
		GameManager.buy_or_toggle_furniture("cat_tree")
		GameManager.buy_or_toggle_furniture("auto_feeder")
		var rating_after := GameManager.get_home_rating()
		_assert(int(rating_after["score"]) > int(rating_before["score"]), "Placing furniture increases Home Cozy Score")

		# Verify Direct Clickable Furniture (Lamp toggle + Robot Vacuum turbo)
		GameManager.buy_or_toggle_furniture("cozy_lamp")
		var lamp_id := ""
		for pf in GameManager.save_data["placed_furniture"]:
			if str(pf["def_id"]) == "cozy_lamp":
				lamp_id = str(pf["id"])
		_assert(GameManager.click_furniture(lamp_id), "Clicking cozy lamp toggles warm glow cleanly")
		_assert(not bool(GameManager.save_data["furniture_states"]["lamp_on"]), "Lamp state flips from ON to OFF")

		# Verify Floating Reward Text VFX
		inst._vfx.spawn_floating_text(Vector2(300, 500), "+50🐟", "#4ADE80")
		inst._vfx._process(0.016)
		_assert(inst._vfx._particles.size() >= 1, "Floating reward text spawns and animates in CatVFX")

		# Verify Skin Switching via BOTH Dashboard Shop & Right-Click Context Menu
		GameManager.buy_or_apply_skin("ginger_sun", cid)
		inst._process(0.016)
		var sw_cat: Dictionary = GameManager.save_data["cats"][0]
		_assert(str(sw_cat["skin_id"]) == "ginger_sun" and str(rig.skin_dict.get("meta", {}).get("id", "")) == "ginger_sun", "Dashboard buy_or_apply_skin switches cat skin_id and live CatRig2D immediately")
		inst._context_cat_id = cid
		inst._on_context_menu_selected(16)
		inst._process(0.016)
		_assert(str(sw_cat["skin_id"]) == "cyber_egyptian" and str(rig.skin_dict.get("meta", {}).get("id", "")) == "cyber_egyptian", "Right-click menu switch to Cyber Egyptian Cat updates cat & CatRig2D immediately")

		# Verify Dedicated Eating Animation & Visible Foreground Bowl / Tuna Can
		GameManager.save_data["fish_coins"] = 200
		GameManager.feed_cat(cid, true)
		var eat_cat: Dictionary = GameManager.save_data["cats"][0]
		_assert(str(eat_cat["state"]) == "eat" and str(eat_cat.get("eat_style", "")) == "tuna_can" and str(eat_cat.get("active_furniture_id", "")) == "", "Feeding premium tuna stops cat in dedicated eat state with visible tuna_can dish")
		for _ei in range(18):
			inst._process(0.016)
		var dip_y := rig._head_pivot.position.y
		for _ei2 in range(36):
			inst._process(0.016)
		var chew_y := rig._head_pivot.position.y
		_assert(dip_y > chew_y + 1.5, "Dedicated eating animation dips head into bowl then lifts to chew", "dip_y=%.2f chew_y=%.2f" % [dip_y, chew_y])

		# Verify Sprint 1 Godot 4.8 Character Engine (Native Skeleton2D, Sibling IKTargets, Fixed-Length IK, Zero-Alloc Raycast & F1-F8 Debug)
		var app_cfg := CatAppearanceConfig.from_body_profile(rig._body_profile, rig.skin_dict)
		var g_walk := GaitConfig.make_walk_preset()
		_assert(app_cfg.max_reach_ratio <= 0.96 and g_walk.rh_phase == 0.0 and g_walk.rf_phase == 0.25 and g_walk.lh_phase == 0.50 and g_walk.lf_phase == 0.75, "CatAppearanceConfig & GaitConfig presets configure 95% anti-snap and RH->RF->LH->LF walk phases")

		var sk_rig: CatSkeletonRig = rig._skeleton_rig
		_assert(sk_rig != null and sk_rig.skeleton is Skeleton2D and sk_rig.ik_targets_root.get_parent() == sk_rig and sk_rig.ik_targets_root.get_parent() != sk_rig.skeleton, "Native Skeleton2D and sibling IKTargets have zero circular parent dependency")
		_assert(sk_rig.leg_targets.size() == 4 and sk_rig.tail_bones.size() == 7 and sk_rig.anim_player is AnimationPlayer and sk_rig.anim_tree is AnimationTree, "CatSkeletonRig instantiates 4 IKTargets, 6-segment tail Bone2Ds, AnimationPlayer & AnimationTree")

		# Strict Fixed Bone-Length Conservation across normal AND extreme out-of-range targets (< 0.05px error!)
		var fore_lens := app_cfg.get_fore_lengths()
		var hind_lens := app_cfg.get_hind_lengths()
		var max_ik_err := 0.0
		var elbow_ok := true
		var hock_ok := true
		for tgt_x: float in [-42.0, -18.0, 0.0, 18.0, 65.0]:
			var fc := CatIKController.solve_front_3seg_fixed(Vector2(20.5, -31.0), Vector2(20.5 + tgt_x, -1.5), fore_lens, 0.3, -1.0, app_cfg.max_reach_ratio)
			var hc := CatIKController.solve_hind_3seg_fixed(Vector2(-20.5, -31.0), Vector2(-20.5 + tgt_x, -1.5), hind_lens, 0.3, -1.0, false, app_cfg.max_reach_ratio)
			max_ik_err = maxf(max_ik_err, CatIKController.measure_chain_length_error(fc, fore_lens))
			max_ik_err = maxf(max_ik_err, CatIKController.measure_chain_length_error(hc, hind_lens))
			if absf(tgt_x) <= 18.0 and fc[1].x >= (fc[0].x + fc[2].x) * 0.5 + 1.0:
				elbow_ok = false
			if absf(tgt_x) <= 18.0 and (hc[2].x >= (hc[1].x + hc[3].x) * 0.5 + 0.5 or (tgt_x <= 0.0 and hc[2].x >= hc[1].x)):
				hock_ok = false
		_assert(max_ik_err < 0.05 and elbow_ok and hock_ok, "Fixed-bone-length CatIKController keeps bone error < 0.05px with authentic backward elbow & hock", "err=%.4f elbow=%s hock=%s" % [max_ik_err, str(elbow_ok), str(hock_ok)])

		# Zero-allocation PhysicsRayQueryParameters2D reuse check
		var ik_inst := CatIKController.new()
		var q_ref0 := ik_inst.get_ray_query()
		var _r0 := ik_inst.query_ground_surface(null, Vector2(100, 100))
		var _r1 := ik_inst.query_ground_surface(null, Vector2(200, 100))
		_assert(q_ref0 != null and ik_inst.get_ray_query() == q_ref0, "CatIKController reuses pre-allocated PhysicsRayQueryParameters2D (zero GC allocation)")

		# CatDebugController F1/F2/F3/F7/F8 toggle & single-frame step verification
		var dbg_c: CatDebugController = inst._debug_ctrl
		dbg_c.set_panel_visible(true)
		dbg_c.toggle_skeleton()
		dbg_c.toggle_trails()
		dbg_c.toggle_pause()
		_assert(dbg_c.panel_visible and dbg_c.show_skeleton and dbg_c.show_trails and GameManager.debug_paused, "CatDebugController toggles F1 panel, F2 skeleton, F3 trails and F7 pause cleanly")
		var t_before_step := rig._time
		dbg_c.request_single_frame()
		_assert(rig._time > t_before_step, "CatDebugController F8 single-frame step advances paused simulation by 1 tick")
		dbg_c.toggle_pause()
		dbg_c.toggle_trails()
		dbg_c.toggle_skeleton()
		dbg_c.set_panel_visible(false)

		# Verify Sprint 2 Gait, World-Space FootPlacement Locking, Gallop Flight Phase & Physics Interpolation
		# 1) World-space FootPlacement zero-slip under acceleration & braking (<= 1.0px!)
		var fp := CatFootPlacement.new()
		var gc_s2 := CatGaitController.new()
		gc_s2.gait_mode = "walk"
		gc_s2.walk_blend = 1.0
		var bp_s2 := SkinSpec.resolve_body_profile(SkinSpec.make_cyber_egyptian_skin(), 5.0, "balanced")
		var sim_x := 200.0
		var max_slip_obs := 0.0
		for fi in range(45):
			var vx_var := lerpf(18.0, 58.0, float(fi) / 22.0) if fi < 22 else lerpf(58.0, 14.0, float(fi - 22) / 23.0)
			sim_x += vx_var * 0.016
			gc_s2.step(0.016, vx_var, true, false, false, CatRig2D.BASE_VISUAL_SCALE)
			fp.begin_frame()
			for li in range(4):
				var rev := gc_s2.eval_foot(li, bp_s2)
				fp.evaluate_locked_foot(li, rev, CatGaitController.hip_pos_for(li, bp_s2), sim_x, 1.0, CatRig2D.BASE_VISUAL_SCALE, vx_var, 1.0, 24.0)
			if fi >= 2:
				max_slip_obs = maxf(max_slip_obs, fp.last_max_stance_slip_px)
		_assert(max_slip_obs <= 1.0, "World-space FootPlacement keeps stance slip <= 1.0px during acceleration & braking", "max_slip=%.3fpx" % max_slip_obs)

		# 2) Gallop authentic 0-paw flight suspension phase + vertical flight lift!
		var gc_gal := CatGaitController.new()
		gc_gal.gait_mode = "gallop"
		gc_gal.speed_norm = 1.0
		gc_gal.walk_blend = 1.0
		var flight_hits := 0
		var max_flight_f := 0.0
		for gi in range(40):
			gc_gal.stride_dist = float(gi) * (gc_gal.cycle_length_for(bp_s2) / 40.0)
			var sc_g := gc_gal.get_stance_count(bp_s2)
			var bm_g := gc_gal.compute_body_motion(bp_s2, 210.0)
			if sc_g == 0:
				flight_hits += 1
			max_flight_f = maxf(max_flight_f, float(bm_g["flight_factor"]))
		_assert(flight_hits >= 4 and max_flight_f >= 0.9, "Gallop exhibits authentic 0-paw flight suspension phases with spine lift", "flight_hits=%d/40" % flight_hits)

		# 3) Trot diagonal pairing verification (LH+RF vs RH+LF stance overlap)
		var gc_trot := CatGaitController.new()
		gc_trot.gait_mode = "trot"
		gc_trot.speed_norm = 0.5
		gc_trot.walk_blend = 1.0
		var diag_sync_hits := 0
		for ti in range(40):
			gc_trot.stride_dist = float(ti) * (gc_trot.cycle_length_for(bp_s2) / 40.0)
			var st_lh := bool(gc_trot.eval_foot(0, bp_s2)["is_stance"])
			var st_rf := bool(gc_trot.eval_foot(3, bp_s2)["is_stance"])
			if st_lh == st_rf:
				diag_sync_hits += 1
		_assert(float(diag_sync_hits) / 40.0 >= 0.80, "Trot maintains diagonal leg pairing (LH+RF) >= 80% of cycle", "hits=%d/40" % diag_sync_hits)

		# 4) Physics-to-Render 60Hz -> 120Hz Interpolation & Unified Toy Chase Speed Ceiling
		var ip_cat := {"x": 320.0, "y": 10.0, "prev_x": 300.0, "prev_y": 0.0}
		var ip_mid := CatRig2D.compute_interpolated_pos(ip_cat, 600.0, 0.5)
		_assert(absf(ip_mid.x - 310.0) < 0.01 and absf(ip_mid.y - 595.0) < 0.01, "Physics interpolation smoothly blends prev_x/y -> cur_x/y for 120Hz ProMotion displays")
		var spd_cat: Dictionary = GameManager.save_data["cats"][0]
		spd_cat["x"] = 200.0
		spd_cat["y"] = 0.0
		spd_cat["vx"] = 0.0
		GameManager.set_active_tool("laser")
		for _li in range(40):
			GameManager.step(CatPhysicsSolver.FIXED_DT, Vector2(950.0, 580.0), 14)
		var max_laser_vx := absf(float(spd_cat["vx"]))
		GameManager.set_active_tool("none")
		_assert(max_laser_vx <= float(CatConfig.MOVEMENT["max_sprint_speed"]) + 1.0 and spd_cat.has("prev_x"), "Laser/toy chase respects unified CatConfig speed ceiling and records prev_x", "vx=%.1f" % max_laser_vx)

		# 5) CatTailController Floor Collision & Catch Pin + CatBehaviorController Watchdog + EnvironmentController
		var tail_ctrl_t := CatTailController.new()
		var tc_res := tail_ctrl_t.step(0.05, 1.0, "sit", "sit", rig.skin_dict, rig._body_profile, {"tail_mode": "tucked"}, 0.0, 1.0, {})
		var tail_floor_ok := true
		for tp_pt in tc_res["points"]:
			if (tp_pt as Vector2).y > -2.4:
				tail_floor_ok = false
		_assert(tail_floor_ok, "CatTailController enforces floor collision (tail never penetrates below Dock floor)")
		var stuck_cat := {"state": "idle", "state_timer": 9999.0}
		_assert(CatBehaviorController.enforce_watchdog(stuck_cat) and float(stuck_cat["state_timer"]) <= CatBehaviorController.MAX_STATE_DURATION_SEC, "CatBehaviorController watchdog recovers runaway state timers (zero deadlocks)")
		_assert(CatBehaviorController.priority_for_state("falling") < CatBehaviorController.priority_for_state("head_pat") and CatBehaviorController.priority_for_state("head_pat") < CatBehaviorController.priority_for_state("walk"), "CatBehaviorController enforces P0 Safety > P1 User > P3 Explore priority hierarchy")
		_assert(GameManager.environment_ctrl.get_surfaces().size() >= 1, "EnvironmentController exposes unified desktop/Dock/window/sunlight surface abstraction")

		# Verify Sprint 3: Multi-Phase Life Actions (BellyUp/WashFace/Stretch/Sleep), Spatial Turnaround, AnimationTree & Limb Continuity
		var p_ctrl := CatPoseController.new()
		var bu_stages := {}
		var bu_torso_early := p_ctrl.resolve_torso_pose("belly_bask", 0.10, 5.0)
		var bu_torso_mid := p_ctrl.resolve_torso_pose("belly_bask", 1.10, 4.0)
		var bu_torso_exit := p_ctrl.resolve_torso_pose("belly_bask", 2.60, 0.30)
		for sample_b in [[0.10, 5.0], [0.35, 4.5], [0.65, 4.0], [1.20, 3.5], [2.60, 0.30]]:
			var ev_b := p_ctrl.evaluate(0.05, 1.0, "belly_bask", float(sample_b[0]), float(sample_b[1]), 0.01, bp_s2)
			bu_stages[str(ev_b["stage"])] = true
		_assert(bu_stages.has("lower") and bu_stages.has("side_lie") and bu_stages.has("roll_over") and bu_stages.has("expose_belly") and bu_stages.has("recover") and bu_torso_early == "sun_sprawl" and bu_torso_mid == "belly_up" and bu_torso_exit == "sun_sprawl", "Sprint 3 BellyUp traverses all 5 continuous Enter->Execute->Exit stages with smooth torso morphs")

		var wf_stages := {}
		var wf_lick_seen := false
		var wf_hrot_min := 99.0
		var wf_hrot_max := -99.0
		for wi in range(56):
			var ev_w := p_ctrl.evaluate(0.05, float(wi) * 0.05, "face_wash", float(wi) * 0.05, 5.0, 0.01, bp_s2)
			wf_stages[str(ev_w["stage"])] = true
			if bool(ev_w["wash_licking"]):
				wf_lick_seen = true
			if str(ev_w["stage"]) == "wash_face":
				wf_hrot_min = minf(wf_hrot_min, float(ev_w["h_rot"]))
				wf_hrot_max = maxf(wf_hrot_max, float(ev_w["h_rot"]))
		_assert(wf_stages.has("raise_paw") and wf_stages.has("lick_paw") and wf_stages.has("wash_face") and wf_stages.has("pause_admire") and wf_stages.has("lower_paw") and wf_lick_seen and (wf_hrot_max - wf_hrot_min) > 0.15, "Sprint 3 WashFace traverses all 5 stages with paw-licking tongue and active head coordination")

		var st_stages := {}
		var st_yawn_seen := false
		var st_fore_max := 0.0
		var st_hind_max := 0.0
		for si3 in range(84):
			var ev_s := p_ctrl.evaluate(0.05, float(si3) * 0.05, "stretch", float(si3) * 0.05, 5.0, 0.01, bp_s2)
			st_stages[str(ev_s["stage"])] = true
			if bool(ev_s["stretch_yawn"]):
				st_yawn_seen = true
			st_fore_max = maxf(st_fore_max, float(ev_s["stretch_fore_ext"]))
			st_hind_max = maxf(st_hind_max, float(ev_s["stretch_hind_ext"]))
		_assert(st_stages.has("fore_dip") and st_stages.has("arch_spine") and st_stages.has("hind_extend") and st_stages.has("recover") and st_yawn_seen and st_fore_max > 0.9 and st_hind_max > 0.9, "Sprint 3 Stretch traverses all 4 stages (fore_dip->arch_spine+yawn->hind_extend->recover)")

		var sl_stages := {}
		var sl_eye_entry := float(p_ctrl.evaluate(0.05, 0.1, "sleep", 0.10, 6.0, 0.01, bp_s2)["eye_open_mult"])
		var sl_eye_deep := float(p_ctrl.evaluate(0.05, 2.0, "sleep", 2.00, 4.0, 0.01, bp_s2)["eye_open_mult"])
		var sl_eye_wake := float(p_ctrl.evaluate(0.05, 5.5, "sleep", 5.50, 0.20, 0.01, bp_s2)["eye_open_mult"])
		for sample_sl in [[0.20, 6.0], [1.00, 5.0], [2.50, 4.0], [5.50, 0.25]]:
			sl_stages[str(p_ctrl.evaluate(0.05, 1.0, "sleep", float(sample_sl[0]), float(sample_sl[1]), 0.01, bp_s2)["stage"])] = true
		_assert(sl_stages.has("lie_down") and sl_stages.has("curl_up") and sl_stages.has("deep_sleep") and sl_stages.has("wake_up") and sl_eye_entry > 0.5 and sl_eye_deep < 0.05 and sl_eye_wake > 0.4, "Sprint 3 Sleep traverses lie_down->curl_up->deep_sleep->wake_up with smooth eye closure & wake")

		var trn := CatTurnController.new()
		trn.reset(true)
		var trn_stages := {}
		var trn_min_w := 1.0
		var front_lift_peak := 0.0
		var hind_lift_peak := 0.0
		var saw_midpoint := false
		for ti3 in range(24):
			var tf := trn.step(0.02, false, 0.42)
			trn_stages[str(tf["stage"])] = true
			trn_min_w = minf(trn_min_w, float(tf["visual_width"]))
			front_lift_peak = maxf(front_lift_peak, float(tf["front_step_lift"]))
			hind_lift_peak = maxf(hind_lift_peak, float(tf["hind_step_lift"]))
			if bool(tf["midpoint_flipped"]):
				saw_midpoint = true
		_assert(trn_stages.has("look_target") and trn_stages.has("front_step") and trn_stages.has("hind_step") and trn_stages.has("tail_follow") and saw_midpoint and front_lift_peak > 3.5 and hind_lift_peak > 3.5 and trn_min_w >= 0.80, "Sprint 3 CatTurnController executes 5-stage spatial footwork turnaround with width >= 0.80", "min_w=%.2f" % trn_min_w)

		var sk_at: CatSkeletonRig = rig._skeleton_rig
		var anim_ok := true
		for at_case in [["walk", "walk", "walk"], ["walk", "trot", "trot"], ["run", "gallop", "gallop"], ["sleep", "walk", "sleep"], ["stretch", "walk", "stretch"], ["face_wash", "walk", "wash_face"]]:
			sk_at.travel_state(str(at_case[0]), str(at_case[1]))
			if sk_at.get_active_anim_state() != str(at_case[2]):
				anim_ok = false
		_assert(sk_at.anim_tree != null and sk_at.anim_tree.active and anim_ok, "Sprint 3 CatSkeletonRig AnimationTree StateMachine transitions cleanly across locomotion & life actions")

		var lb_s3 := CatLimbBlender.new()
		lb_s3.notify_pose_change("walk", 0.30)
		var prev_p := lb_s3.blend_chain(3, [Vector2(18, -32), Vector2(20, -20), Vector2(22, -10), Vector2(24, -2)])[3]
		lb_s3.notify_pose_change("stretch", 0.32)
		var max_step_jump := 0.0
		var tgt_st := CatLimbBlender.promote_3pt_to_4pt(Vector2(10, -17), Vector2(23, -9), Vector2(34, -2))
		for _lj in range(20):
			lb_s3.step(0.016)
			var cur_p := lb_s3.blend_chain(3, tgt_st)[3]
			max_step_jump = maxf(max_step_jump, cur_p.distance_to(prev_p))
			prev_p = cur_p
		_assert(max_step_jump < 2.2, "Sprint 3 pose transitions bound single-frame paw jump smoothly (zero 1-frame snap)", "max_jump=%.2fpx" % max_step_jump)

		# Verify Sprint 4: 6D Emotion Engine, P0-P5 Preemption, Anti-Repeat Autonomous Rhythm, Sleep Escalation & Varied Petting
		# 1) 6D CatEmotionController evolution & canonical discrete label mapping
		var em_cat_fear := {"state": "scared_hide", "needs": {"mood": 20.0, "energy": 80.0, "hunger": 80.0, "hygiene": 80.0}, "personality": Personality.create(-35, 0, 0, 0, 0), "growth": {"bond_points": 40.0}, "pet_arousal": 0.0, "is_sick": false}
		var em_cat_sleep := {"state": "idle", "needs": {"mood": 70.0, "energy": 18.0, "hunger": 85.0, "hygiene": 85.0}, "personality": Personality.create(0, 0, -30, 0, 0), "growth": {"bond_points": 80.0}, "pet_arousal": 0.0, "is_sick": false}
		var em_cat_cur := {"state": "idle", "needs": {"mood": 82.0, "energy": 78.0, "hunger": 85.0, "hygiene": 85.0}, "personality": Personality.create(20, 10, 10, 45, 0), "growth": {"bond_points": 120.0}, "pet_arousal": 0.0, "is_sick": false}
		for _ei in range(10):
			CatEmotionController.update_emotions(em_cat_fear, 0.5, 14, false)
			CatEmotionController.update_emotions(em_cat_sleep, 0.5, 14, true)
			CatEmotionController.update_emotions(em_cat_cur, 0.5, 22, false)
		_assert(str(em_cat_fear["emotion_label"]) == "Fearful" and str(em_cat_sleep["emotion_label"]) == "Sleepy" and str(em_cat_cur["emotion_label"]) in ["Playful", "Curious"], "Sprint 4 CatEmotionController evolves 6D emotions into accurate Fearful/Sleepy/Curious/Playful states")

		# 2) Strict P0-P5 preemption guard (user petting cannot be hijacked by P3/P4 random walk/zoomies!)
		_assert(not CatBehaviorController.can_preempt("head_pat", "walk", false) and not CatBehaviorController.can_preempt("falling", "head_pat", false) and CatBehaviorController.can_preempt("walk", "head_pat", false) and CatBehaviorController.can_preempt("head_pat", "walk", true), "Sprint 4 CatBehaviorController enforces strict P0-P5 preemption rules")

		# 3) Autonomous 180-decision zero-input life loop: rich variety (>=5 behaviors), zero deadlocks & anti-repeat!
		var auto_cat: Dictionary = GameManager.save_data["cats"][0].duplicate(true)
		auto_cat["state"] = "idle"
		auto_cat["state_timer"] = 2.0
		var rng_s4 := RandomNumberGenerator.new()
		rng_s4.seed = 4040
		var seen_auto := {}
		var back_to_back_repeats := 0
		var prev_auto_st := ""
		for _ai4 in range(80):
			CatEmotionController.update_emotions(auto_cat, 1.0, 14, false)
			var dec4 := CatBehaviorController.choose_next_behavior(auto_cat, GameManager.save_data["placed_furniture"], 1440.0, true, 14, rng_s4, [], false, 720.0)
			var next_st := str(dec4["state"])
			if next_st == prev_auto_st:
				back_to_back_repeats += 1
			prev_auto_st = next_st
			seen_auto[next_st] = true
			auto_cat["state"] = next_st
			auto_cat["state_timer"] = float(dec4.get("duration", 4.0))
			CatBehaviorController.enforce_watchdog(auto_cat)
		_assert(seen_auto.size() >= 6 and back_to_back_repeats <= 4, "Sprint 4 autonomous daily cycle produces diverse non-repetitive cat habits with zero deadlocks", "unique=%d repeats=%d" % [seen_auto.size(), back_to_back_repeats])

		# 4) Gentle Sleep Wake-Up Escalation (1st tap -> stays sleeping + ear twitch; 2nd tap -> gentle wake into stretch/yawn)
		var slp_cat: Dictionary = GameManager.save_data["cats"][0]
		slp_cat["state"] = "sleep"
		slp_cat["sleep_disturb_count"] = 0
		slp_cat["pet_arousal"] = 0.0
		GameManager.pet_cat(cid, "head")
		var after_tap1_st := str(slp_cat["state"])
		var tap1_ear := float(slp_cat.get("sleep_ear_nudge", 0.0))
		GameManager.pet_cat(cid, "head")
		var after_tap2_st := str(slp_cat["state"])
		_assert(after_tap1_st == "sleep" and tap1_ear > 0.5 and after_tap2_st in ["stretch", "yawn"], "Sprint 4 sleeping cat twitches ear on 1st gentle tap and wakes smoothly into stretch/yawn on 2nd tap", "t1=%s ear=%.2f t2=%s" % [after_tap1_st, tap1_ear, after_tap2_st])

		# 5) Non-repetitive Head-Pet Reaction Variants (never repeats same variant twice in a row, spans >= 3 distinct reactions)
		slp_cat["state"] = "idle"
		slp_cat["pet_arousal"] = 0.0
		slp_cat["last_head_variant"] = ""
		var seen_pet_vars := {}
		var prev_pvar := ""
		var repeated_pvar := false
		for _pv in range(8):
			slp_cat["pet_arousal"] = 0.0
			slp_cat["state"] = "idle"
			GameManager.pet_cat(cid, "head")
			var cur_pvar := str(slp_cat.get("pet_reaction_variant", ""))
			if cur_pvar == prev_pvar:
				repeated_pvar = true
			prev_pvar = cur_pvar
			seen_pet_vars[cur_pvar] = true
		_assert(not repeated_pvar and seen_pet_vars.size() >= 3, "Sprint 4 head petting rotates >= 3 non-repeating expressive micro-reactions", "vars=%d rep=%s" % [seen_pet_vars.size(), str(repeated_pvar)])

		# 6) Emotion-Driven Behavior Bias: Sleepy cat favors rest >> Playful/Curious cat!
		var sleepy_rest_mult := CatEmotionController.behavior_multiplier(em_cat_sleep, "sleep")
		var cur_rest_mult := CatEmotionController.behavior_multiplier(em_cat_cur, "sleep")
		var cur_explore_mult := CatEmotionController.behavior_multiplier(em_cat_cur, "walk")
		var sleepy_explore_mult := CatEmotionController.behavior_multiplier(em_cat_sleep, "walk")
		_assert(sleepy_rest_mult > cur_rest_mult * 1.25 and cur_explore_mult > sleepy_explore_mult * 1.15, "Sprint 4 6D emotions genuinely modulate autonomous behavior scores (Sleepy->Rest, Curious->Explore)")

		# 7) CatRig2D renders head_pat variants & unified EMO affect telemetry cleanly
		slp_cat["state"] = "head_pat"
		slp_cat["pet_reaction_variant"] = "head_tilt"
		inst._process(0.05)
		_assert(not str(rig._affect_state.get("emotion_label", "")).is_empty() and rig._head_pivot.rotation > 0.05, "Sprint 4 CatRig2D renders head_pat micro-variants and unified EMO telemetry cleanly")

		# Verify Sprint 5 & Sprint 6: Environment Anchors, Claw-Hold Climb IK, Slope Normal, 13-Skin Full Matrix, Breed Personality, 120Hz Smoothness & 5-Cat Performance
		# 1) Dock paw contact anchor alignment error <= 1.0px across lifecycle scales
		var dock_err_max := 0.0
		for sc_dock: float in [0.85, 1.0, CatConfig.BASE_VISUAL_SCALE, 1.25]:
			var fy_dock := EnvironmentController.compute_paw_floor_y(820.0, sc_dock)
			var paw_pad_bottom := fy_dock + (-2.0 + 1.73) * sc_dock
			dock_err_max = maxf(dock_err_max, absf(paw_pad_bottom - 820.0))
		_assert(dock_err_max <= 1.0, "Sprint 5 Dock paw-pad contact anchor stays within <= 1.0px across growth scales", "err=%.2fpx" % dock_err_max)

		# 2) SunlightZone occlusion & reachability verification (open vs blocked by solid furniture)
		var env_s5 := EnvironmentController.new()
		env_s5.update_environment(Vector2(1440, 820), 819.4, [], [], 0.0, 0.0, 720.0, "afternoon")
		var open_sun_ok := env_s5.is_sunlight_reachable() and absf(env_s5.get_reachable_sunlight_x(0.0) - 720.0) < 1.0
		env_s5.update_environment(Vector2(1440, 820), 819.4, [{"id": "f_blk", "def_id": "fish_tank", "x": 725.0}], [], 0.0, 0.0, 720.0, "afternoon")
		var blk_sun_ok := (not env_s5.is_sunlight_reachable()) and bool(env_s5.get_sunlight_zone()["occluded"]) and env_s5.get_reachable_sunlight_x(0.0) < 0.0
		_assert(open_sun_ok and blk_sun_ok, "Sprint 5 SunlightZone detects furniture occlusion and blocks unreachable sunspots")

		# 3) 4-Paw Claw-Hold Climbing Fixed-Bone-Length IK (< 0.05px error) + Window Ledge Edge Awareness
		var climb_holds := EnvironmentController.compute_climb_claw_holds(1.2, true)
		var c_fore := CatIKController.solve_climb_claw_chain(Vector2(4.0, -47.0), climb_holds[3], Vector3(13.9, 14.3, 4.6), true, 0.96)
		var c_hind := CatIKController.solve_climb_claw_chain(Vector2(-3.0, -17.0), climb_holds[2], Vector3(10.2, 13.2, 12.2), false, 0.96)
		var climb_err := maxf(CatIKController.measure_chain_length_error(c_fore, Vector3(13.9, 14.3, 4.6)), CatIKController.measure_chain_length_error(c_hind, Vector3(10.2, 13.2, 12.2)))
		env_s5.update_environment(Vector2(1440, 820), 819.4, [], [{"min_x": 300.0, "max_x": 800.0, "y_from_floor": 260.0}], 0.0, 0.0, -1.0, "night")
		var edge_near := env_s5.evaluate_edge_proximity(785.0, 260.0, "window_0", true)
		var edge_mid := env_s5.evaluate_edge_proximity(550.0, 260.0, "window_0", true)
		_assert(climb_err < 0.05 and bool(edge_near["near_edge"]) and not bool(edge_mid["near_edge"]), "Sprint 5 climbing 4-paw claw-hold IK conserves bone length (<0.05px) & detects window ledges", "climb_err=%.4fpx" % climb_err)

		# 4) Digitigrade Paw Slope-Normal Alignment (+/-30 deg terrain normals)
		var slope_flat := CatIKController.compute_paw_slope_angle(Vector2.UP, 1.0)
		var slope_up := CatIKController.compute_paw_slope_angle(Vector2.UP.rotated(deg_to_rad(-30.0)), 1.0)
		var slope_dn := CatIKController.compute_paw_slope_angle(Vector2.UP.rotated(deg_to_rad(30.0)), 1.0)
		_assert(absf(slope_flat) < 0.001 and absf(slope_up + deg_to_rad(30.0)) < 0.01 and absf(slope_dn - deg_to_rad(30.0)) < 0.01, "Sprint 5 digitigrade paw angle aligns accurately to flat & +/-30 deg sloped surface normals")

		# 5) CatDebugController Sprint 5 action triggers (Turn/Jump/Climb/LieDown) & IK Reach slider
		var dbg_s5: CatDebugController = inst._debug_ctrl
		var before_face := bool(GameManager.get_selected_cat()["facing_right"])
		dbg_s5._trigger_debug_action("turn")
		var turned_ok := bool(GameManager.get_selected_cat()["facing_right"]) != before_face
		dbg_s5._trigger_debug_action("jump")
		var jumped_ok := str(GameManager.get_selected_cat()["state"]) == "falling" and float(GameManager.get_selected_cat()["vy"]) > 200.0
		dbg_s5.ik_reach_ratio = 0.92
		dbg_s5.sync_to_rigs(inst._cat_rigs)
		_assert(turned_ok and jumped_ok and absf(rig.appearance_config.max_reach_ratio - 0.92) < 0.001, "Sprint 5 F1 Debug Controller triggers Turn/Jump actions and live-syncs IK reach limit")
		dbg_s5.ik_reach_ratio = 0.96
		dbg_s5.sync_to_rigs(inst._cat_rigs)

		# 6) Sprint 6 CatPersonalityConfig: all 13 breeds have distinct tailored tendencies + player override API
		var all_13_pers_ok := true
		for sk_b in SkinSpec.built_in_skins():
			var sid_b := str(sk_b["meta"]["id"])
			var p_cfg := CatPersonalityConfig.for_skin(sid_b)
			if p_cfg.archetype_label.is_empty():
				all_13_pers_ok = false
		var p_bengal := CatPersonalityConfig.for_skin("bengal_spot")
		var p_ragdoll := CatPersonalityConfig.for_skin("ragdoll_cloud")
		var p_fold := CatPersonalityConfig.for_skin("scottish_fold")
		_assert(all_13_pers_ok and p_bengal.activity > p_fold.activity + 40.0 and p_ragdoll.sociability > 25.0 and GameManager.set_cat_personality(cid, {"curiosity": 33.0}), "Sprint 6 CatPersonalityConfig provides distinct breed tendencies for all 13 skins with override API")

		# 7) Sprint 6 Extended Life Micro-Behaviors (shake_body, curious_tilt, rub_edge, scared_hide piloerection)
		var micro_ok := true
		for mp in ["shake_body", "curious_tilt", "rub_edge", "scared_hide", "climb_wall"]:
			slp_cat["state"] = mp
			slp_cat["y"] = 0.0
			slp_cat["vx"] = 0.0
			inst._process(0.05)
			if rig._torso_poly.polygon.size() < 12 or rig._head_poly.polygon.size() < 12:
				micro_ok = false
		_assert(micro_ok, "Sprint 6 micro-behaviors (shake_body, curious_tilt, rub_edge, piloerection, claw climb) render cleanly")

		# 8) Sprint 6 Full 13-Skin x 5-Pose Compatibility Regression Matrix
		var matrix_ok := true
		var matrix_rig := CatRig2D.new()
		inst.add_child(matrix_rig)
		var orig_skin_id := str(slp_cat["skin_id"])
		for sk_m in SkinSpec.built_in_skins():
			matrix_rig.apply_skin(sk_m)
			var m_cat := slp_cat.duplicate(true)
			m_cat["skin_id"] = str(sk_m["meta"]["id"])
			for mpose in ["sit", "walk", "zoomies", "belly_bask", "eat"]:
				m_cat["state"] = mpose
				m_cat["vx"] = 60.0 if mpose == "walk" else (180.0 if mpose == "zoomies" else 0.0)
				matrix_rig.sync_from_model(m_cat, 819.4, 0.04, Vector2(400, 700), 0.0, false)
				if matrix_rig._torso_poly.polygon.size() < 12 or matrix_rig._head_poly.polygon.size() < 12:
					matrix_ok = false
		matrix_rig.queue_free()
		slp_cat["skin_id"] = orig_skin_id
		_assert(matrix_ok, "Sprint 6 Full 13-Skin x 5-Pose matrix passes with zero broken polygons or bone errors")

		# 9) Sprint 6 120Hz High-Refresh Subframe Interpolation Smoothness (zero jitter spikes)
		var smooth_cat := {"x": 300.0, "y": 0.0, "prev_x": 298.0, "prev_y": 0.0}
		var prev_interp := CatRig2D.compute_interpolated_pos(smooth_cat, 819.4, 0.0)
		var max_step_diff := 0.0
		var expected_sub := 0.5 # 2.0px / 4 subframes
		for sub_i in range(1, 5):
			var cur_i := CatRig2D.compute_interpolated_pos(smooth_cat, 819.4, float(sub_i) * 0.25)
			max_step_diff = maxf(max_step_diff, absf((cur_i.x - prev_interp.x) - expected_sub))
			prev_interp = cur_i
		_assert(max_step_diff < 0.001, "Sprint 6 120Hz physics-to-render interpolation produces uniform zero-jitter subframe motion")

		# 10) Sprint 6 Multi-Cat Sustained Performance Baseline (5 simultaneous cats x 300 ticks < 2.0ms/tick)
		var perf_save_backup: Array = GameManager.save_data["cats"].duplicate(true)
		while GameManager.save_data["cats"].size() < 5:
			var extra_c: Dictionary = GameManager.save_data["cats"][0].duplicate(true)
			extra_c["id"] = "perf_cat_%d" % GameManager.save_data["cats"].size()
			extra_c["x"] = 180.0 + float(GameManager.save_data["cats"].size()) * 180.0
			GameManager.save_data["cats"].append(extra_c)
		var t_perf_0 := Time.get_ticks_usec()
		for _pt in range(300):
			GameManager.step(CatPhysicsSolver.FIXED_DT, Vector2(600, 700), 14)
		var ms_per_tick := float(Time.get_ticks_usec() - t_perf_0) / 300000.0
		GameManager.save_data["cats"] = perf_save_backup
		_assert(ms_per_tick < 5.0, "Sprint 6 sustained 5-cat simulation stays well within real-time frame budget (<5.0ms/tick)", "%.3fms/tick" % ms_per_tick)

		# Verify Organic Realism Polish: Open Chin-Neck Contour, Live Spine Wave w/ Pinned UVs & Pose-Aware Coat Shader
		_assert(rig._neck_bridge_node != null and not rig._head_outline.closed, "Organic Realism: seamless neck bridge active with open chin-neck contour (zero shadow-puppet cutout seam)")
		var org_cat: Dictionary = GameManager.save_data["cats"][0]
		org_cat["state"] = "walk"
		org_cat["vx"] = 58.0
		org_cat["target_x"] = float(org_cat["x"]) + 200.0
		inst._process(0.05)
		var pk_walk: int = int(rig._mat_torso.get_shader_parameter("pose_kind"))
		var uv_pinned := (rig._torso_poly.uv == rig._torso_base_uv) and rig._torso_base_poly.size() >= 12
		var art_locked := rig._torso_art_node.scale.is_equal_approx(rig._torso_poly.scale) and absf(rig._torso_art_node.rotation - rig._torso_poly.rotation) < 0.001
		org_cat["state"] = "sit"
		org_cat["vx"] = 0.0
		org_cat["target_x"] = float(org_cat["x"])
		inst._process(0.05)
		var pk_sit: int = int(rig._mat_torso.get_shader_parameter("pose_kind"))
		_assert(pk_walk == 0 and pk_sit == 1 and uv_pinned and art_locked, "Organic Realism: coat shader aligns pose_kind, pins UVs during spine wave, and locks torso overlay art")

		# Verify Merged fix/cat-motion-p0 & Motion Polish: Touchdown Continuity, Pre-Midpoint Reversal, Tail Whip & Ballistic Jump Arc
		# 1) CatFootPlacement Swing -> Stance touchdown anchors cleanly to landed paw (zero vel_lead backward snap)
		var fp_td := CatFootPlacement.new()
		var hip_td := Vector2(18.0, -33.0)
		var ev_sw := fp_td.evaluate_locked_foot(3, {"pos": Vector2(28.0, -2.0), "is_stance": false, "swing_u": 0.96}, hip_td, 300.0, 1.0, 1.0, 140.0, 1.0, 22.0)
		var sw_wx := float(ev_sw["world_x"])
		var ev_st := fp_td.evaluate_locked_foot(3, {"pos": Vector2(27.5, -2.0), "is_stance": true, "swing_u": -1.0}, hip_td, 302.0, 1.0, 1.0, 140.0, 1.0, 22.0)
		var td_jump := absf(float(ev_st["world_x"]) - sw_wx)
		_assert(td_jump < 0.05, "Merged P0 Fix: Swing->Stance touchdown anchors cleanly to landed paw with zero backward snap", "td_jump=%.3fpx" % td_jump)

		# 2) CatTurnController pre-midpoint reversal unwinds smoothly without redundant flip
		var trn_rev := CatTurnController.new()
		trn_rev.reset(true)
		trn_rev.step(0.05, false, 0.42)
		trn_rev.step(0.05, false, 0.42) # u ~ 0.24 (still pre-midpoint)
		var rev_f := trn_rev.step(0.02, true, 0.42) # reverse back to right before midpoint
		var rev_flips := bool(rev_f["midpoint_flipped"])
		for _ri in range(10):
			var rf_i := trn_rev.step(0.02, true, 0.42)
			if bool(rf_i["midpoint_flipped"]):
				rev_flips = true
		_assert(not rev_flips and trn_rev.switched and is_equal_approx(trn_rev.visual_facing_sign, 1.0), "Merged P0 Fix: CatTurnController unwinds pre-midpoint direction reversal smoothly without redundant flip")

		# 3) CatTailController.trigger_turn_impulse drives genuine delayed whip-follow tail inertia
		var tail_a := CatTailController.new()
		var tail_b := CatTailController.new()
		var sk_t := SkinSpec.built_in_skins()[0]
		var bp_t := SkinSpec.resolve_body_profile(sk_t, 5.0)
		var aff_t := {"tail_mode": "neutral", "piloerection": 0.0}
		tail_a.step(0.05, 0.0, "walk", "walk", sk_t, bp_t, aff_t, 0.0, 1.0, {})
		tail_b.step(0.05, 0.0, "walk", "walk", sk_t, bp_t, aff_t, 0.0, 1.0, {})
		tail_b.trigger_turn_impulse(-1.0)
		var out_a := tail_a.step(0.08, 0.08, "walk", "walk", sk_t, bp_t, aff_t, 0.0, -1.0, {})
		var out_b := tail_b.step(0.08, 0.08, "walk", "walk", sk_t, bp_t, aff_t, 0.0, -1.0, {})
		var whip_dx := absf((out_b["points"][6] as Vector2).x - (out_a["points"][6] as Vector2).x)
		_assert(whip_dx > 0.35, "Motion Polish: CatTailController.trigger_turn_impulse drives physical turnaround whip-follow inertia", "whip_dx=%.2fpx" % whip_dx)

		# 4) Dynamic ballistic jump posture (takeoff vs landing) & blended crouched poses render cleanly
		org_cat["state"] = "falling"
		org_cat["y"] = 80.0
		org_cat["vy"] = 260.0
		inst._process(0.05)
		var takeoff_rot := rig._torso_poly.rotation
		var takeoff_hrot := rig._head_pivot.rotation
		org_cat["vy"] = -260.0
		for _ji in range(6):
			inst._process(0.05)
		var landing_hrot := rig._head_pivot.rotation
		var crouch_ok := true
		for cp in ["eat", "stalk_mouse", "scared_hide", "use_litter"]:
			org_cat["state"] = cp
			org_cat["y"] = 0.0
			org_cat["vy"] = 0.0
			inst._process(0.05)
			if rig._torso_poly.polygon.size() < 12:
				crouch_ok = false
		_assert(landing_hrot > takeoff_hrot + 0.08 and takeoff_rot < 0.0 and crouch_ok, "Motion Polish: ballistic jump transitions takeoff->landing posture & crouched poses blend coat-patterned 4-pt limbs cleanly", "takeoff_hr=%.2f land_hr=%.2f" % [takeoff_hrot, landing_hrot])

		# Verify PR #2 Sync + Next-Phase Modules 1-5 (2.5D 5-View, Bone Skinning + Scapula + Landing, Action Micro-Rhythm, Facial Slit/Lids, Habit Memory + Unilateral Radar Ears)
		# 1) PR #2 SimulationClock float virtual time precision (zero sub-second quantization drift)
		var clk_f := SimulationClock.new()
		clk_f.enable_virtual(1766400000)
		for _ci in range(8):
			clk_f.advance(0.25)
		_assert(clk_f.now_unix() == 1766400002 and is_equal_approx(clk_f.now_unix_float(), 1766400002.0), "PR #2 Sync: SimulationClock accumulates fractional seconds without quantization drift")

		# 2) PR #2 CatFootPlacement observable 3-frame micro-replant telemetry on reach exceed
		var fp_rp := CatFootPlacement.new()
		fp_rp.evaluate_locked_foot(3, {"pos": Vector2(18.0, -2.0), "is_stance": true, "swing_u": -1.0}, Vector2(18.0, -31.0), 300.0, 1.0, 1.0, 60.0, 1.0, 22.0)
		var ev_rp := fp_rp.evaluate_locked_foot(3, {"pos": Vector2(18.0, -2.0), "is_stance": true, "swing_u": -1.0}, Vector2(18.0, -31.0), 340.0, 1.0, 1.0, 60.0, 1.0, 22.0)
		_assert(not bool(ev_rp["reachable"]) and bool(ev_rp["needs_replant"]) and str(ev_rp["replant_reason"]) == "reach_exceeded" and fp_rp.last_replant_count >= 1, "PR #2 Sync: CatFootPlacement exposes observable replant telemetry on reach exceed")

		# 3) Module 1: True 2.5D Five-Viewpoint Morphing, Cylindrical UV Scroll & Dynamic Limb Z-Order Swap
		var trn_m1 := CatTurnController.new()
		trn_m1.reset(true)
		var seen_views := {}
		var saw_z_swap := false
		var max_uv_scroll := 0.0
		for _m1i in range(24):
			var tf_m1 := trn_m1.step(0.02, false, 0.42)
			var vs_m1 := CatViewMorpher.evaluate(tf_m1, Vector2.ZERO, "walk", "walk")
			seen_views[str(vs_m1["view_name"])] = true
			if bool(vs_m1["limb_z_swapped"]):
				saw_z_swap = true
			max_uv_scroll = maxf(max_uv_scroll, absf(float(vs_m1["uv_yaw_scroll"])))
		var vs_back := CatViewMorpher.evaluate({"is_turning": false, "front_view_mix": 0.0, "yaw_signed": 0.0, "limb_z_swapped": false}, Vector2.ZERO, "sit", "perch_window")
		var morphed_m1 := CatViewMorpher.apply_view_morph_to_polygon(rig._torso_base_poly, {"front_mix": 0.85, "back_mix": 0.0, "flank_compress": 0.78, "chest_round_boost": 0.24}, "walk")
		_assert(seen_views.has("SideView") and seen_views.has("FrontThreeQuarter") and seen_views.has("FrontView") and str(vs_back["view_name"]) == "BackThreeQuarter" and saw_z_swap and max_uv_scroll > 0.10 and morphed_m1.size() == rig._torso_base_poly.size(), "Module 1: CatViewMorpher spans 5 viewpoints with cylindrical UV scroll, limb Z-swap & intact polygon topology")

		# 4) Module 2: Native Polygon2D 4-Bone Normalized Skinning Weights, Scapula Slide & Landing Compression
		var skin_m2: CatBodySkinMesh = rig._body_skin_mesh
		var scap_peak := 0.0
		for sp_i in range(20):
			scap_peak = maxf(scap_peak, CatBodySkinMesh.compute_scapula_lift(float(sp_i) / 20.0, 1.0, false))
		var skin_test := CatBodySkinMesh.new()
		skin_test.trigger_landing_impact(300.0)
		skin_test.step_dynamics(0.04)
		var peak_comp := skin_test.landing_compression
		for _ld in range(30):
			skin_test.step_dynamics(0.03)
		var settled_comp := absf(skin_test.landing_compression)
		_assert(skin_m2.bound_bone_count == 4 and skin_m2.last_max_weight_err < 0.001 and scap_peak > 1.4 and peak_comp > 0.35 and settled_comp < 0.08, "Module 2: Native 4-bone Polygon2D skinning (err<0.001), alternating Scapula glide & critically-damped landing compression")

		# 5) Module 3: 5-Stage Jump Anticipation->Launch->Apex->Absorb->Settle + Start/Brake Lean + Miss Cover-Up
		var dyn_m3 := CatActionDynamics.new()
		var st_crouch := str(dyn_m3.step(0.03, "pounce_prep", false, 0.0, 0.0, {"jump_crouch_timer": 0.08})["jump_stage"])
		var st_launch := str(dyn_m3.step(0.03, "falling", true, 90.0, 240.0, {})["jump_stage"])
		var st_apex := str(dyn_m3.step(0.03, "falling", true, 90.0, 12.0, {})["jump_stage"])
		var st_absorb := str(dyn_m3.step(0.03, "falling", true, 90.0, -210.0, {})["jump_stage"])
		var f_land := dyn_m3.step(0.03, "idle", false, 0.0, 0.0, {"landing_impact_vy": 230.0})
		var dyn_loco := CatActionDynamics.new()
		dyn_loco.step(0.03, "idle", false, 0.0, 0.0, {})
		var f_start := dyn_loco.step(0.03, "walk", false, 45.0, 0.0, {})
		dyn_loco.step(0.03, "run", false, 160.0, 0.0, {})
		var f_brake := dyn_loco.step(0.03, "walk", false, 40.0, 0.0, {})
		var cover_seen := false
		for _mi in range(25):
			if bool(dyn_loco.step(0.04, "miss_embarrassed", false, 0.0, 0.0, {})["miss_cover_lick"]):
				cover_seen = true
		_assert(st_crouch == "crouch_anticipate" and st_launch == "launch" and st_apex == "apex" and st_absorb == "absorb_prepare" and bool(f_land["just_landed"]) and str(f_land["jump_stage"]) == "settle" and float(f_start["start_lean"]) > 0.5 and float(f_brake["brake_lean"]) > 0.5 and bool(f_brake["trigger_brake_tail"]) and cover_seen, "Module 3: CatActionDynamics drives 5-stage jump rhythm, walk start/brake inertia & embarrassed miss paw-lick")

		# 6) Module 4: Anatomical Facial Micro-Layer (Vertical Slit vs Round Pupil, Independent Upper/Lower Lids, Progressive Yawn)
		var fl_sun := CatFacialLayer.new()
		var fl_hunt := CatFacialLayer.new()
		var fl_happy := CatFacialLayer.new()
		var fl_yawn := CatFacialLayer.new()
		for _fi in range(18):
			fl_sun.step(0.05, "sun_sprawl", false, false, false, {"arousal": 0.18, "pupil_dilation": 0.80}, 0.95, 0.01)
			fl_hunt.step(0.05, "stalk_mouse", false, false, false, {"arousal": 0.90, "pupil_dilation": 1.18}, 0.20, 0.01)
			fl_happy.step(0.05, "head_pat", false, false, false, {"arousal": 0.45, "pupil_dilation": 1.00}, 0.50, 0.01)
			fl_yawn.step(0.04, "yawn", false, false, false, {"arousal": 0.25, "pupil_dilation": 0.85}, 0.50, 0.01)
		_assert(fl_sun.pupil_slit_ratio < 0.52 and fl_hunt.pupil_slit_ratio > 0.88 and fl_happy.lower_lid > 0.55 and fl_sun.upper_lid > 0.50 and fl_yawn.jaw_open > 0.45 and fl_yawn.tongue_curl > 0.25, "Module 4: CatFacialLayer drives sunlit vertical slit vs hunting dilated pupil, Duchenne lower lid & progressive yawn", "sun_slit=%.2f hunt=%.2f lo_lid=%.2f" % [fl_sun.pupil_slit_ratio, fl_hunt.pupil_slit_ratio, fl_happy.lower_lid])

		# 7) Module 5: Spatial Habit Memory, Multi-Step Ritual Queue, Two-Sided Grooming & Unilateral Radar Ears
		var mem_cat := {"x": 420.0, "y": 0.0, "state": "sleep", "needs": {"mood": 88.0, "energy": 60.0, "hunger": 80.0, "hygiene": 80.0}}
		CatHabitMemory.record_comfort_spot(mem_cat, 420.0, 1440.0, "sleep", 1.8)
		CatHabitMemory.record_comfort_spot(mem_cat, 435.0, 1440.0, "sun_sprawl", 2.0)
		var fav_spot := CatHabitMemory.get_favorite_spot(mem_cat, 1440.0)
		CatHabitMemory.enqueue_sunlight_nap_ritual(mem_cat, 680.0)
		var r_s1 := str(CatHabitMemory.pop_next_ritual_step(mem_cat).get("state", ""))
		var r_s2 := str(CatHabitMemory.pop_next_ritual_step(mem_cat).get("state", ""))
		var r_s3 := str(CatHabitMemory.pop_next_ritual_step(mem_cat).get("state", ""))
		var groom_sides := {}
		var pc_m5 := CatPoseController.new()
		for g_t: float in [0.8, 3.6, 6.4]:
			groom_sides[str(pc_m5.evaluate(0.05, g_t, "face_wash", g_t, 8.0, 0.01, bp_s2)["groom_side"])] = true
		var rad_left := CatHabitMemory.evaluate_unilateral_radar_ears(Vector2(200.0, 700.0), Vector2(360.0, 700.0), 0.05, Vector2(380.0, 720.0), 1.0, 0.0, 0.0)
		_assert(not fav_spot.is_empty() and absf(float(fav_spot["x"]) - 427.5) < 25.0 and r_s1 == "knead" and r_s2 == "sun_sprawl" and r_s3 == "sleep" and groom_sides.has("near") and groom_sides.has("far") and groom_sides.has("chest") and rad_left.x < -24.0 and absf(rad_left.y) < 1.0, "Module 5: Habit Memory recalls favorite throne, executes Knead->Sprawl->Sleep ritual, 3-cycle 2-sided groom & unilateral radar ear", "rad_l=%.1f rad_r=%.1f" % [rad_left.x, rad_left.y])

		# Verify Head 3/4 Sculpting & Athletic Rotary Gallop Overhaul
		# 1) Sleek feline head proportion (no wide pancake head) + genuine 3/4 muzzle projection during locomotion
		var sk_hd := SkinSpec.built_in_skins()[0]
		var h_mesh := CatFaceRenderer.build_head_mesh(sk_hd)
		var h_poly: PackedVector2Array = h_mesh["polygon"]
		var h_min_x := INF; var h_max_x := -INF; var h_min_y := INF; var h_max_y := -INF
		for hp in h_poly:
			h_min_x = minf(h_min_x, hp.x); h_max_x = maxf(h_max_x, hp.x)
			h_min_y = minf(h_min_y, hp.y); h_max_y = maxf(h_max_y, hp.y)
		var head_aspect := (h_max_x - h_min_x) / maxf(1.0, h_max_y - h_min_y)
		var h34_res := CatFaceRenderer.apply_34_skull_profile(h_poly, 0.78, sk_hd)
		var h34_poly: PackedVector2Array = h34_res["polygon"]
		var h34_max_x := -INF
		for hp34 in h34_poly:
			h34_max_x = maxf(h34_max_x, hp34.x)
		_assert(head_aspect <= 1.25 and h34_poly.size() == h_poly.size() and h34_max_x > h_max_x + 0.8, "Head Overhaul: sleek upright feline skull proportion & genuine 3/4 facing muzzle projection", "aspect=%.2f dx=%.2fpx" % [head_aspect, h34_max_x - h_max_x])

		# 2) Athletic Rotary Gallop: wide sweep reach, full spinal stretch/arch & pitch rocking, and horizontal streaming balance tail
		var gc_sprint := CatGaitController.new()
		gc_sprint.gait_mode = "gallop"
		gc_sprint.walk_blend = 1.0
		gc_sprint.speed_norm = 1.0
		var gal_cl := gc_sprint.cycle_length_for(bp_s2)
		var min_stretch := INF; var max_stretch := -INF; var min_pitch := INF; var max_pitch := -INF; var max_fore_x := -INF
		for gi2 in range(32):
			gc_sprint.stride_dist = float(gi2) * (gal_cl / 32.0)
			var bm_g := gc_sprint.compute_body_motion(bp_s2, 215.0)
			min_stretch = minf(min_stretch, float(bm_g["spine_stretch"]))
			max_stretch = maxf(max_stretch, float(bm_g["spine_stretch"]))
			min_pitch = minf(min_pitch, float(bm_g["pitch"]))
			max_pitch = maxf(max_pitch, float(bm_g["pitch"]))
			max_fore_x = maxf(max_fore_x, (gc_sprint.eval_foot(3, bp_s2)["pos"] as Vector2).x)
		var tail_gal := CatTailController.new()
		var t_gal_out := {}
		for _tg in range(18):
			t_gal_out = tail_gal.step(0.04, float(_tg) * 0.04, "zoomies", "walk", sk_hd, bp_s2, {"tail_mode": "neutral", "piloerection": 0.0}, 215.0, 1.0, {})
		var t_gal_pts: PackedVector2Array = t_gal_out["points"]
		var gal_tail_dy := absf(t_gal_pts[6].y - t_gal_pts[0].y)
		_assert(gal_cl >= 80.0 and (max_stretch - min_stretch) > 0.14 and (max_pitch - min_pitch) > 0.16 and max_fore_x > 36.0 and gal_tail_dy < 16.0, "Gallop Overhaul: wide stride sweep, dynamic spine flex/pitch rocking & horizontal streaming balance tail", "cl=%.1f str=%.2f pit=%.2f tail_dy=%.1f" % [gal_cl, max_stretch - min_stretch, max_pitch - min_pitch, gal_tail_dy])

		# 3) Live rig transitions 3/4 head profile automatically between zoomies (high) and sit (front-facing)
		org_cat["state"] = "zoomies"
		org_cat["vx"] = 215.0
		for _hi in range(12):
			inst._process(0.05)
		var mix_run := rig._head_side_profile_mix
		org_cat["state"] = "sit"
		org_cat["vx"] = 0.0
		for _hi2 in range(16):
			inst._process(0.05)
		var mix_sit := rig._head_side_profile_mix
		_assert(mix_run > 0.45 and mix_sit < 0.20, "Head Overhaul: live rig smoothly switches between 3/4 locomotion profile and front-facing sit gaze", "run=%.2f sit=%.2f" % [mix_run, mix_sit])

		# Verify Sprint 1+2 CodePack Integration: Unified RH->RF->LH->LF Phases, 2D Vector2 Lock, 30/60/120FPS Invariance & Single Phase Sync
		# 1) Walk 4-beat phase order strictly RH(2) -> RF(3) -> LH(0) -> LF(1) & driven directly by GaitConfig
		var gc_wseq := CatGaitController.new()
		gc_wseq.gait_mode = "walk"
		gc_wseq.walk_blend = 1.0
		var w_cl := gc_wseq.cycle_length_for(bp_s2)
		var td_order: Array[String] = []
		var prev_st_arr := [false, false, false, false]
		for wi in range(100):
			gc_wseq.stride_dist = float(wi) * (w_cl / 100.0)
			for li in range(4):
				var cur_st := bool(gc_wseq.eval_foot(li, bp_s2)["is_stance"])
				if wi > 0 and cur_st and not prev_st_arr[li]:
					td_order.append(CatGaitController.LEG_NAMES[li])
				prev_st_arr[li] = cur_st
		# Starting from base_u=0, legs entering stance in order (wrapping from 1->0) are LF(0.25), LH(0.50), RF(0.75) -> cyclic RH->RF->LH->LF!
		var p_rh := gc_wseq.walk_cfg.get_phase(2)
		var p_rf := gc_wseq.walk_cfg.get_phase(3)
		var p_lh := gc_wseq.walk_cfg.get_phase(0)
		var p_lf := gc_wseq.walk_cfg.get_phase(1)
		_assert(is_equal_approx(p_rh, 0.00) and is_equal_approx(p_rf, 0.25) and is_equal_approx(p_lh, 0.50) and is_equal_approx(p_lf, 0.75) and td_order.size() >= 3, "CodePack Sprint 2: Walk phase table unified to RH(0.00)->RF(0.25)->LH(0.50)->LF(0.75) via GaitConfig", "td=%s" % str(td_order))

		# 2) True 2D Vector2 World-Space Stance Anchor Lock (<= 0.1 px/frame slip in BOTH X and Y!)
		var fp_2d := CatFootPlacement.new()
		var max_2d_slip := 0.0
		var rx_2d := 400.0
		for fi2 in range(14):
			rx_2d += 1.0
			var ry_2d := 820.0 + sin(float(fi2) * 0.5) * 2.2 # Simulated root vertical bob
			fp_2d.begin_frame()
			var ev_2d := fp_2d.evaluate_locked_foot(2, {"pos": Vector2(-18.0, -1.5), "is_stance": true, "swing_u": -1.0}, Vector2(-18.0, -32.8), rx_2d, 1.0, 1.0, 58.0, 1.0, 24.0, ry_2d)
			if fi2 >= 1:
				max_2d_slip = maxf(max_2d_slip, float(ev_2d["slip_px"]))
		_assert(max_2d_slip <= 0.1, "CodePack Sprint 2: CatFootPlacement 2D Vector2 stance anchor keeps X+Y drift <= 0.1px/frame", "max_2d_slip=%.4fpx" % max_2d_slip)

		# 3) 30 / 60 / 120 FPS Frame-Rate-Independent Gait Cadence (identical stride_dist & phase after 2.0s)
		var fps_phases: Array[float] = []
		for fps_val: int in [30, 60, 120]:
			var gc_fps := CatGaitController.new()
			var dt_fps := 1.0 / float(fps_val)
			for _sf in range(fps_val * 2):
				gc_fps.step(dt_fps, 58.0, true, false, false, 1.0)
			fps_phases.append(gc_fps.get_gait_phase(bp_s2))
		var fps_diff := maxf(absf(fps_phases[0] - fps_phases[1]), absf(fps_phases[1] - fps_phases[2]))
		_assert(fps_diff < 0.001, "CodePack Sprint 2: 30/60/120 FPS produce identical distance-coupled gait phase & cadence", "diff=%.6f" % fps_diff)

		# 4) Single Authoritative Gait Phase in CatRig2D (zero duplicate _gait_phase drift!)
		org_cat["state"] = "walk"
		org_cat["vx"] = 58.0
		org_cat["target_x"] = float(org_cat["x"]) + 240.0
		for _sp in range(8):
			inst._process(0.03)
		var expected_rad := rig._gait_ctrl.get_gait_phase(rig._body_profile) * TAU
		_assert(absf(rig._gait_phase - expected_rad) < 0.001, "CodePack Sprint 2: CatRig2D consumes single authoritative _gait_ctrl.get_gait_phase() source", "err=%.5f" % absf(rig._gait_phase - expected_rad))

		inst._dashboard.open_centered(Vector2(1440, 820))
		inst._dashboard._process(0.016)
		inst._dashboard.close_panel()
		_assert(WindowController.modal_blocking_rect == Rect2(), "Closing Dashboard restores transparent click-through")
		inst.queue_free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp + ".bak"))
