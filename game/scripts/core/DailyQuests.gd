class_name DailyQuests
extends RefCounted

## Daily Light Quests & Cat Home Cozy Level (Lv.1 .. Lv.10) Progression System.
## Gives desktop companion players fresh daily goals and meaningful furniture/bond progression.

const QUEST_POOL := [
	{"id": "q_pet_5", "title": "今日吸猫打卡", "desc": "抚摸猫咪 5 次", "metric": "pets", "target": 5, "reward_fish": 35, "reward_furball": 0},
	{"id": "q_feed_2", "title": "按时开饭", "desc": "投喂猫咪或抛小鱼干 2 次", "metric": "feeds", "target": 2, "reward_fish": 30, "reward_furball": 0},
	{"id": "q_mouse_1", "title": "桌面护卫队", "desc": "成功捕获 1 只桌面老鼠", "metric": "mice", "target": 1, "reward_fish": 65, "reward_furball": 1},
	{"id": "q_brush_3", "title": "顺毛护理", "desc": "为猫咪梳毛或顺毛刷互动 3 次", "metric": "grooms", "target": 3, "reward_fish": 40, "reward_furball": 0},
	{"id": "q_typing_40", "title": "搬砖好搭子", "desc": "在趴桌敲键盘模式下陪伴 40 次节拍", "metric": "typing", "target": 40, "reward_fish": 45, "reward_furball": 0},
	{"id": "q_play_3", "title": "逗猫运动时间", "desc": "使用羽毛逗猫棒、抛鱼干或戳纸箱互动 3 次", "metric": "plays", "target": 3, "reward_fish": 45, "reward_furball": 1},
	{"id": "q_snap_1", "title": "今日留念", "desc": "使用抓拍相机记录 1 张猫咪瞬间", "metric": "snaps", "target": 1, "reward_fish": 35, "reward_furball": 0}
]

static func today_key() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(d.get("year", 2026)), int(d.get("month", 1)), int(d.get("day", 1))]

static func generate_daily_set(date_key: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = date_key.hash()
	var pool := QUEST_POOL.duplicate(true)
	var picked: Array = []
	for _i in range(3):
		if pool.is_empty():
			break
		var idx := rng.randi() % pool.size()
		var q: Dictionary = pool[idx]
		pool.remove_at(idx)
		q["progress"] = 0
		q["claimed"] = false
		picked.append(q)
	return {
		"date": date_key,
		"quests": picked
	}

static func record_progress(daily_state: Dictionary, metric: String, delta: int = 1) -> bool:
	var changed := false
	for q in daily_state.get("quests", []):
		if str(q.get("metric", "")) == metric and not bool(q.get("claimed", false)):
			var prev := int(q.get("progress", 0))
			var target := int(q.get("target", 1))
			var next_val := mini(target, prev + delta)
			if next_val != prev:
				q["progress"] = next_val
				changed = true
	return changed

## Computes Home Cozy Score & Level (Lv.1 .. Lv.10) from placed furniture, cat bond levels, and keepsakes.
static func compute_home_rating(save_data: Dictionary) -> Dictionary:
	var score := 0
	var placed: Array = save_data.get("placed_furniture", [])
	for f in placed:
		var def := Catalogs.find_furniture(str(f.get("def_id", "")))
		if def.is_empty():
			continue
		score += 12 + int(float(def.get("comfort", 0)) * 0.5) + int(float(def.get("agility", 0)) * 0.4)
		if bool(def.get("auto_feed", false)) or bool(def.get("auto_clean", false)):
			score += 25

	for c in save_data.get("cats", []):
		var bond_lv := 1 + int(float(c.get("growth", {}).get("bond_points", 0.0)) / 100.0)
		score += bond_lv * 18

	score += (save_data.get("keepsakes", {}) as Dictionary).size() * 15
	score += (save_data.get("unlocked_achievements", []) as Array).size() * 8

	# Level thresholds (Lv.1..Lv.10)
	var thresholds: Array[int] = [0, 60, 140, 240, 370, 520, 700, 920, 1180, 1500]
	var level: int = 1
	for i in range(thresholds.size()):
		if score >= thresholds[i]:
			level = i + 1
	var cur_min: int = thresholds[level - 1]
	var next_req: int = thresholds[level] if level < thresholds.size() else thresholds[thresholds.size() - 1]
	var passive_bonus := 1.0 + float(level - 1) * 0.12 # Up to +108% passive fish rate at Lv.10!
	return {
		"score": score,
		"level": level,
		"cur_min": cur_min,
		"next_req": next_req,
		"passive_multiplier": passive_bonus
	}
