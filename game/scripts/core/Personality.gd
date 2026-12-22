class_name Personality
extends RefCounted

## "Feline Five" 5-Axis Cat Personality Model (-50.0 ... +50.0)
## Directly drives Utility AI weights, mouse chase courage, petting reaction, and furniture preference.

static func create(courage: float = 0.0, sociability: float = 0.0, activity: float = 0.0, curiosity: float = 0.0, appetite: float = 0.0) -> Dictionary:
	return {
		"courage": clampf(courage, -50.0, 50.0),
		"sociability": clampf(sociability, -50.0, 50.0),
		"activity": clampf(activity, -50.0, 50.0),
		"curiosity": clampf(curiosity, -50.0, 50.0),
		"appetite": clampf(appetite, -50.0, 50.0)
	}

static func create_random(rng: RandomNumberGenerator) -> Dictionary:
	return create(
		rng.randf_range(-46.0, 46.0),
		rng.randf_range(-46.0, 46.0),
		rng.randf_range(-46.0, 46.0),
		rng.randf_range(-46.0, 46.0),
		rng.randf_range(-46.0, 46.0)
	)

static func nudge(p: Dictionary, dc: float = 0.0, ds: float = 0.0, da: float = 0.0, dcu: float = 0.0, dap: float = 0.0) -> void:
	p["courage"] = clampf(float(p.get("courage", 0.0)) + dc, -50.0, 50.0)
	p["sociability"] = clampf(float(p.get("sociability", 0.0)) + ds, -50.0, 50.0)
	p["activity"] = clampf(float(p.get("activity", 0.0)) + da, -50.0, 50.0)
	p["curiosity"] = clampf(float(p.get("curiosity", 0.0)) + dcu, -50.0, 50.0)
	p["appetite"] = clampf(float(p.get("appetite", 0.0)) + dap, -50.0, 50.0)

static func multiplier(axis_value: float, affinity: float) -> float:
	return clampf(1.0 + 0.012 * axis_value * affinity, 0.4, 1.6)

static func is_timid(p: Dictionary) -> bool:
	return float(p.get("courage", 0.0)) <= -20.0

static func is_brave(p: Dictionary) -> bool:
	return float(p.get("courage", 0.0)) >= 20.0

static func is_clingy(p: Dictionary) -> bool:
	return float(p.get("sociability", 0.0)) >= 20.0

static func is_aloof(p: Dictionary) -> bool:
	return float(p.get("sociability", 0.0)) <= -20.0

static func is_lazy(p: Dictionary) -> bool:
	return float(p.get("activity", 0.0)) <= -20.0

static func is_hyper(p: Dictionary) -> bool:
	return float(p.get("activity", 0.0)) >= 20.0

static func is_picky(p: Dictionary) -> bool:
	return float(p.get("appetite", 0.0)) <= -20.0

static func trait_tags(p: Dictionary) -> Array[String]:
	var pairs := [
		[absf(float(p.get("courage", 0.0))), "小霸王" if float(p.get("courage", 0.0)) >= 0.0 else "胆小鬼"],
		[absf(float(p.get("sociability", 0.0))), "粘人精" if float(p.get("sociability", 0.0)) >= 0.0 else "高冷主子"],
		[absf(float(p.get("activity", 0.0))), "跑酷达人" if float(p.get("activity", 0.0)) >= 0.0 else "嗜睡宅猫"],
		[absf(float(p.get("curiosity", 0.0))), "拆箱狂魔" if float(p.get("curiosity", 0.0)) >= 0.0 else "谨慎观察员"],
		[absf(float(p.get("appetite", 0.0))), "干饭狂魔" if float(p.get("appetite", 0.0)) >= 0.0 else "精致挑食"]
	]
	pairs.sort_custom(func(a, b): return a[0] > b[0])
	var result: Array[String] = []
	for item in pairs:
		if float(item[0]) >= 15.0 and result.size() < 2:
			result.append(str(item[1]))
	if result.is_empty():
		result.append("温和乖巧")
	return result
