class_name UtilityAI
extends RefCounted

## Implements PRD Section 3.1 Utility AI + Softmax Sampling + Diurnal Rhythm + Furniture Affinity.

static func decide_next_action(
	cat: Dictionary,
	placed_furniture: Array,
	world_width: float,
	allow_free_roam: bool,
	hour_of_day: int,
	rng: RandomNumberGenerator,
	window_edges: Array = [],
	allow_window_perching: bool = true,
	sunspot_x: float = -1.0
) -> Dictionary:
	if bool(cat.get("is_away_exploring", false)):
		return _make_decision("away_exploring", 10.0, float(cat["x"]), 0.0, "", "")
	if bool(cat.get("is_typing_mode", false)):
		return _make_decision("typing_desk", 6.0, float(cat["x"]), 0.0, "", "")

	var needs: Dictionary = cat["needs"]
	var p: Dictionary = cat["personality"]
	var cooldowns: Dictionary = cat.get("cooldowns", {})

	var is_crepuscular := (hour_of_day >= 21 or hour_of_day <= 2)
	var night_boost := 1.3 if is_crepuscular else 1.0
	var day_sleep_boost := 1.25 if (hour_of_day >= 11 and hour_of_day <= 17) else 1.0

	var candidates: Array[Dictionary] = []

	# 1. Walk / Patrol
	var patrol_x := rng.randf_range(80.0, maxf(160.0, world_width - 80.0))
	candidates.append(_score_candidate(
		"walk", 18.0,
		1.15 if float(needs["energy"]) > 30.0 else 0.4,
		Personality.multiplier(float(p["activity"]), 0.85),
		night_boost,
		_cd(cooldowns, "walk"),
		patrol_x, 0.0, rng.randf_range(4.0, 8.5), "", ""
	))

	# 2. Loaf / Sit
	candidates.append(_score_candidate(
		"loaf", 14.0,
		1.4 if float(needs["energy"]) < 65.0 else 0.9,
		Personality.multiplier(float(p["activity"]), -0.7),
		day_sleep_boost,
		_cd(cooldowns, "loaf"),
		float(cat["x"]), 0.0, rng.randf_range(6.0, 12.0), "", ""
	))

	# 3. Sleep (seeks cozy bed / radiator / kotatsu / sunbeam)
	var sleep_furn := _find_best_furniture(placed_furniture, func(def: Dictionary): return float(def.get("comfort", 0)) >= 25.0)
	var sleep_need := 4.0 if float(needs["energy"]) < 25.0 else (2.1 if float(needs["energy"]) < 52.0 else 0.72)
	candidates.append(_score_candidate(
		"sleep", 14.0,
		sleep_need,
		Personality.multiplier(float(p["activity"]), -1.0),
		day_sleep_boost * (1.35 if not sleep_furn.is_empty() else 1.0),
		_cd(cooldowns, "sleep"),
		float(sleep_furn.get("x", cat["x"])), 0.0, rng.randf_range(12.0, 22.0),
		str(sleep_furn.get("id", "")), "Zzz..."
	))

	# 4. Groom
	candidates.append(_score_candidate(
		"groom", 10.0,
		2.3 if float(needs["hygiene"]) < 55.0 else 1.0,
		Personality.multiplier(float(p["curiosity"]), -0.25),
		1.0,
		_cd(cooldowns, "groom"),
		float(cat["x"]), 0.0, rng.randf_range(5.0, 8.5), "", ""
	))

	# 5. Stretch
	candidates.append(_score_candidate(
		"stretch", 8.0, 1.0, 1.0, 1.0, _cd(cooldowns, "stretch"),
		float(cat["x"]), 0.0, 3.6, "", ""
	))

	# 6. Knead (high bond or clingy)
	var bond_lv := int(1 + int(float(cat["growth"]["bond_points"]) / 100.0))
	if bond_lv >= 2 or float(p["sociability"]) >= 12.0:
		candidates.append(_score_candidate(
			"knead", 8.5,
			1.45 if float(needs["mood"]) > 55.0 else 0.45,
			Personality.multiplier(float(p["sociability"]), 0.9),
			1.25 if not sleep_furn.is_empty() else 0.9,
			_cd(cooldowns, "knead"),
			float(sleep_furn.get("x", cat["x"])), 0.0, rng.randf_range(5.0, 9.0),
			str(sleep_furn.get("id", "")), "软绵绵踩奶~"
		))

	# 7. Eat from food bowl / auto feeder (aligned 28px left so dipping head reaches right into the bowl!)
	var food_furn := _find_best_furniture(placed_furniture, func(def: Dictionary): return str(def.get("cat", "")) == "food" or bool(def.get("auto_feed", false)))
	if not food_furn.is_empty():
		var h_need := 3.8 if float(needs["hunger"]) < 32.0 else (1.7 if float(needs["hunger"]) < 68.0 else 0.35)
		candidates.append(_score_candidate(
			"eat", 12.0,
			h_need,
			Personality.multiplier(float(p["appetite"]), 1.0),
			1.2,
			_cd(cooldowns, "eat"),
			float(food_furn["x"]) - 42.0, 0.0, 5.4,
			str(food_furn["id"]), "饿扁啦!" if float(needs["hunger"]) < 35.0 else "吧唧吧唧~"
		))

	# 7b. Drink from circulating water fountain
	var fountain := _find_best_furniture(placed_furniture, func(def: Dictionary): return str(def.get("id", "")) == "water_fountain")
	if not fountain.is_empty():
		candidates.append(_score_candidate(
			"drink_water", 9.0, 1.15, 1.0, 1.15, _cd(cooldowns, "drink_water"),
			float(fountain["x"]) - 42.0, 0.0, 4.8,
			str(fountain["id"]), "咕嘟咕嘟喝活水~"
		))

	# 8. Litter box
	var litter_furn := _find_best_furniture(placed_furniture, func(def: Dictionary): return str(def.get("cat", "")) == "hygiene" or bool(def.get("auto_clean", false)))
	if not litter_furn.is_empty():
		candidates.append(_score_candidate(
			"use_litter", 6.0,
			2.6 if float(needs["hygiene"]) < 45.0 else 0.55,
			1.0, 1.0, _cd(cooldowns, "use_litter"),
			float(litter_furn["x"]), 0.0, 4.5,
			str(litter_furn["id"]), "沙沙沙..."
		))

	# 9. Cardboard Box / Kotatsu Hiding
	var box_furn := _find_best_furniture(placed_furniture, func(def: Dictionary): return float(def.get("hiding", 0)) >= 30.0)
	if not box_furn.is_empty():
		var timid_bonus := 1.45 if Personality.is_timid(p) else 1.0
		candidates.append(_score_candidate(
			"play_box", 11.5, 1.1,
			Personality.multiplier(float(p["curiosity"]), 0.85) * timid_bonus,
			1.3,
			_cd(cooldowns, "play_box"),
			float(box_furn["x"]), 0.0, rng.randf_range(7.0, 13.0),
			str(box_furn["id"]), "钻进去超安心!"
		))

	# 10. Scratching Post / Cat Tree / Bookshelf Perch (ZERO FLYING: walk to trunk base -> vertical climb_tree!)
	var climb_furn := _find_best_furniture(placed_furniture, func(def: Dictionary): return float(def.get("agility", 0)) >= 15.0)
	if not climb_furn.is_empty():
		var c_id := str(climb_furn["def_id"])
		var climb_y := 112.0 if c_id == "cat_tree" else (92.0 if c_id == "bookshelf_perch" else 0.0)
		var align_x := float(climb_furn["x"]) - 32.0 if climb_y <= 1.0 else float(climb_furn["x"])
		var dec_st := "scratch_post" if climb_y <= 1.0 else "approach_tree_climb"
		candidates.append(_score_candidate(
			dec_st,
			11.0,
			1.3 if float(needs["energy"]) > 35.0 else 0.35,
			Personality.multiplier(float(p["activity"]), 0.85) * (1.2 if Personality.is_aloof(p) and climb_y > 0.0 else 1.0),
			night_boost * 1.2,
			_cd(cooldowns, "scratch_post"),
			align_x, climb_y, rng.randf_range(7.0, 14.0),
			str(climb_furn["id"]), "去爬猫爬架咯~" if climb_y > 0.0 else "刷刷磨爪爪!"
		))

	# 11. Dedicated interactive furniture animations: Fish Tank / Yarn Basket / Robot Vacuum!
	var watch_furn := _find_best_furniture(placed_furniture, func(def: Dictionary): return str(def.get("id", "")) in ["fish_tank", "yarn_basket", "robot_vacuum"])
	if not watch_furn.is_empty():
		var w_def_id := str(watch_furn["def_id"])
		var target_st := "watch_fish"
		var target_x := float(watch_furn["x"]) - 48.0
		var target_y := 0.0
		var w_bubble := "鱼鱼游好快! 拍一下!"
		if w_def_id == "robot_vacuum":
			target_st = "ride_vacuum"
			target_x = float(watch_furn["x"])
			target_y = 18.0
			w_bubble = "坐扫地机兜风咯~"
		elif w_def_id == "yarn_basket":
			target_st = "play_yarn"
			target_x = float(watch_furn["x"]) - 38.0
			w_bubble = "滚毛线球球~"
		candidates.append(_score_candidate(
			target_st, 12.0, 1.15,
			Personality.multiplier(float(p["curiosity"]), 0.95),
			1.25,
			_cd(cooldowns, target_st),
			target_x, target_y, rng.randf_range(7.0, 12.0),
			str(watch_furn["id"]), w_bubble
		))

	# 12. Perch on frontmost visible unobstructed application window edge (ZERO FLYING, ZERO CLIMBING AIR!)
	if allow_free_roam and allow_window_perching and float(needs["energy"]) > 38.0 and not window_edges.is_empty():
		var valid_edges: Array[Dictionary] = []
		for edge in window_edges:
			var w := float(edge.get("max_x", 0.0)) - float(edge.get("min_x", 0.0))
			var y_floor := float(edge.get("y_from_floor", 0.0))
			var can_l := bool(edge.get("can_climb_left", true))
			var can_r := bool(edge.get("can_climb_right", true))
			if (can_l or can_r) and w >= 180.0 and y_floor >= 110.0 and y_floor <= 720.0:
				valid_edges.append(edge)
		if not valid_edges.is_empty():
			var e: Dictionary = valid_edges[rng.randi() % valid_edges.size()]
			var can_l := bool(e.get("can_climb_left", true))
			var can_r := bool(e.get("can_climb_right", true))
			var dist_left := absf(float(cat["x"]) - float(e["min_x"])) if can_l else INF
			var dist_right := absf(float(cat["x"]) - float(e["max_x"])) if can_r else INF
			var use_left := dist_left <= dist_right
			var climb_x := float(e["min_x"]) if use_left else float(e["max_x"])
			var perch_x := clampf(climb_x + (56.0 if use_left else -56.0), float(e["min_x"]) + 40.0, float(e["max_x"]) - 40.0)
			var c_act := _score_candidate(
				"approach_window_climb", 9.5, 1.05,
				Personality.multiplier(float(p["curiosity"]), 0.85) * Personality.multiplier(float(p["courage"]), 0.45),
				1.15,
				_cd(cooldowns, "perch_window"),
				climb_x, float(e["y_from_floor"]), rng.randf_range(12.0, 20.0), "", "沿着窗口边爬上去!"
			)
			c_act["climb_side_left"] = use_left
			c_act["perch_x"] = perch_x
			c_act["edge_min_x"] = float(e["min_x"])
			c_act["edge_max_x"] = float(e["max_x"])
			candidates.append(c_act)

	# 13. Endearing Ethogram Behaviors (sun_sprawl, belly_bask, face_wash, knead, two-stage stretch, C-curled chase_tail, blep, yawn!)
	candidates.append(_score_candidate(
		"sun_sprawl", 9.5, 1.4 if float(needs["energy"]) < 72.0 else 0.9,
		Personality.multiplier(float(p["activity"]), -0.7), 1.1, _cd(cooldowns, "sun_sprawl"),
		(sunspot_x + rng.randf_range(-24.0, 24.0)) if (sunspot_x > 80.0 and sunspot_x < world_width - 80.0) else float(cat["x"]),
		0.0, rng.randf_range(8.0, 14.0), "", "侧躺摊大饼晒太阳~"
	))
	candidates.append(_score_candidate(
		"belly_bask", 8.8, 1.35 if float(needs["mood"]) > 62.0 else 0.45,
		Personality.multiplier(float(p["sociability"]), 0.85), 1.0, _cd(cooldowns, "belly_bask"),
		float(cat["x"]), 0.0, rng.randf_range(7.0, 12.0), "", "四脚朝天躺炕露肚皮~"
	))
	candidates.append(_score_candidate(
		"face_wash", 8.5, 1.35 if float(needs["hygiene"]) < 82.0 else 0.9,
		1.0, 1.0, _cd(cooldowns, "face_wash"),
		float(cat["x"]), 0.0, 5.2, "", "抱脸洗脸干干净净~"
	))
	candidates.append(_score_candidate(
		"knead", 7.8, 1.25 if float(needs["mood"]) > 65.0 else 0.5,
		Personality.multiplier(float(p["sociability"]), 0.7), 1.0, _cd(cooldowns, "knead"),
		float(cat["x"]), 0.0, 5.4, "", "踩奶呼噜噜♥"
	))
	candidates.append(_score_candidate(
		"yawn", 8.0, 1.4 if float(needs["energy"]) < 65.0 else 0.8, 1.0, 1.0, _cd(cooldowns, "yawn"),
		float(cat["x"]), 0.0, 3.2, "", "哈啊——"
	))
	candidates.append(_score_candidate(
		"blep", 8.2, 1.1, Personality.multiplier(float(p["curiosity"]), 0.4), 1.0, _cd(cooldowns, "blep"),
		float(cat["x"]), 0.0, 5.0, "", "吐个小舌头 :p"
	))
	candidates.append(_score_candidate(
		"scratch_ear", 7.6, 1.3 if float(needs["hygiene"]) < 75.0 else 0.9, 1.0, 1.0, _cd(cooldowns, "scratch_ear"),
		float(cat["x"]), 0.0, 3.8, "", "挠挠痒~"
	))
	candidates.append(_score_candidate(
		"chase_tail", 6.0, 1.2 if float(needs["energy"]) > 55.0 else 0.3,
		Personality.multiplier(float(p["activity"]), 0.9), 1.0, _cd(cooldowns, "chase_tail"),
		float(cat["x"]), 0.0, 4.2, "", "扑住自己的尾巴啦!"
	))
	candidates.append(_score_candidate(
		"sneeze", 4.0, 1.0, 1.0, 1.0, _cd(cooldowns, "sneeze"),
		float(cat["x"]), 0.0, 2.2, "", "阿嚏!!"
	))
	candidates.append(_score_candidate(
		"shake_body", 6.5, 1.3 if float(needs["hygiene"]) < 78.0 else 0.9,
		1.0, 1.0, _cd(cooldowns, "shake_body"),
		float(cat["x"]), 0.0, 2.4, "", "抖抖毛毛~"
	))
	candidates.append(_score_candidate(
		"curious_tilt", 7.8, 1.2 if float(needs["energy"]) > 40.0 else 0.7,
		Personality.multiplier(float(p["curiosity"]), 0.95), 1.0, _cd(cooldowns, "curious_tilt"),
		float(cat["x"]), 0.0, 3.8, "", "歪头好奇观察~"
	))
	var edge_x := 82.0 if float(cat["x"]) < world_width * 0.5 else (world_width - 82.0)
	candidates.append(_score_candidate(
		"rub_edge", 6.2, 1.3 if float(needs["mood"]) > 62.0 else 0.5,
		Personality.multiplier(float(p["sociability"]), 0.85), 1.0, _cd(cooldowns, "rub_edge"),
		edge_x, 0.0, 4.2, "", "拿小脸蹭蹭屏幕边~"
	))

	# 13. Sunspot Napping (Daytime warm sunbeam puddle!)
	if sunspot_x > 60.0 and sunspot_x < world_width - 60.0:
		candidates.append(_score_candidate(
			"sleep", 12.5,
			2.2 if float(needs["energy"]) < 65.0 else 1.0,
			Personality.multiplier(float(p["activity"]), -0.85),
			1.35,
			_cd(cooldowns, "sunspot_nap"),
			sunspot_x + rng.randf_range(-28.0, 28.0), 0.0, rng.randf_range(10.0, 18.0), "", "阳光晒得暖洋洋~"
		))

	# 14. Spontaneous Zoomies
	if allow_free_roam and float(needs["energy"]) > 75.0:
		var sprint_x := (world_width - 90.0) if float(cat["x"]) < world_width * 0.5 else 90.0
		candidates.append(_score_candidate(
			"zoomies", 5.5,
			1.9 if float(needs["energy"]) > 86.0 else 0.8,
			Personality.multiplier(float(p["activity"]), 1.0),
			night_boost * 1.25,
			_cd(cooldowns, "zoomies"),
			sprint_x, 0.0, rng.randf_range(4.0, 6.5), "", "起飞冲刺!!!"
		))

	# Sprint 4: Modulate all Utility candidates with 6D Emotion Engine + anti-repeat recent-state history!
	for c in candidates:
		var st_c := str(c["state"])
		var emo_m := CatEmotionController.behavior_multiplier(cat, st_c)
		var rep_m := CatBehaviorController.recent_repeat_penalty(cat, st_c)
		c["score"] = maxf(0.01, float(c["score"]) * emo_m * rep_m)

	return _softmax_select(candidates, 12.0, rng)

static func _cd(cooldowns: Dictionary, state_name: String) -> float:
	return 0.2 if float(cooldowns.get(state_name, 0.0)) > 0.0 else 1.0

static func _find_best_furniture(placed_furniture: Array, predicate: Callable) -> Dictionary:
	var matches: Array[Dictionary] = []
	for item in placed_furniture:
		var def := Catalogs.find_furniture(str(item.get("def_id", "")))
		if not def.is_empty() and bool(predicate.call(def)):
			matches.append(item)
	if matches.is_empty():
		return {}
	return matches[randi() % matches.size()]

static func _score_candidate(
	state: String,
	base_w: float,
	need_f: float,
	pers_f: float,
	env_f: float,
	cd_f: float,
	tx: float,
	ty: float,
	dur: float,
	furn_id: String,
	bubble: String
) -> Dictionary:
	var score := maxf(0.01, base_w * need_f * pers_f * env_f * cd_f)
	return {
		"state": state,
		"score": score,
		"duration": dur,
		"target_x": tx,
		"target_y": ty,
		"furniture_id": furn_id,
		"bubble": bubble
	}

static func _make_decision(state: String, dur: float, tx: float, ty: float, furn_id: String, bubble: String) -> Dictionary:
	return {
		"state": state,
		"duration": dur,
		"target_x": tx,
		"target_y": ty,
		"furniture_id": furn_id,
		"bubble": bubble
	}

static func _softmax_select(candidates: Array[Dictionary], temperature: float, rng: RandomNumberGenerator) -> Dictionary:
	if candidates.is_empty():
		return _make_decision("idle", 4.0, 240.0, 0.0, "", "")
	var max_s := -1.0
	for c in candidates:
		if float(c["score"]) > max_s:
			max_s = float(c["score"])
	var weights: Array[float] = []
	var total := 0.0
	for c in candidates:
		var w := exp((float(c["score"]) - max_s) / maxf(1.0, temperature))
		weights.append(w)
		total += w
	var roll := rng.randf_range(0.0, total)
	for i in range(candidates.size()):
		roll -= weights[i]
		if roll <= 0.0:
			return candidates[i]
	return candidates[candidates.size() - 1]
