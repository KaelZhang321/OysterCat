class_name CatInteractionController
extends RefCounted

## Context-Aware Non-Repetitive User Interaction Controller (Spec Section 5.3 & Sprint 4)
## Handles anatomical zone petting (head/chin/belly/tail), gentle sleep wake-up escalation,
## Edinburgh Belly Trust Rule, PetMD overstimulation cooldown, and non-repeating reaction variants!

const HEAD_VARIANTS := [
	{"id": "squint_bliss", "bubble": "眯眼享受摸头~ 呼噜噜♥", "clingy_bubble": "贴贴手心最幸福啦♥"},
	{"id": "head_tilt", "bubble": "歪头看着你…再摸一下喵？", "clingy_bubble": "歪头卖萌求继续贴贴♥"},
	{"id": "cheek_rub", "bubble": "主动拿小脸蹭蹭你的手~", "clingy_bubble": "用力蹭蹭铲屎官标记气味♥"},
	{"id": "ear_flutter", "bubble": "耳朵开心得一抖一抖✨", "clingy_bubble": "耳朵摇摆呼噜引擎全开♥"},
	{"id": "aloof_glance", "bubble": "哼…就准你再摸两秒", "clingy_bubble": "傲娇一下但尾巴出卖了我♥"}
]

const CHIN_BUBBLES := [
	"挠下巴最舒服啦~ 呼噜♥",
	"仰起小下巴…就是这个位置!",
	"呼噜呼噜…下巴按摩满昏♥"
]

const BELLY_BUBBLES := [
	"翻肚皮给撸~ 呼噜噜♥",
	"露出软乎乎小肚皮任你吸♥",
	"四脚朝天打滚撒娇~"
]

## Resolves a single user pet/click event on a cat and returns a structured result dictionary:
## { state_changed, bubble, bubble_dur, vfx, sfx, sfx_pitch, fish_gain, float_text,
##   pet_variant, woke_from_sleep, comfort_thunder, overstimulated }
static func resolve_pet(
	cat: Dictionary,
	zone: String,
	world_width: float,
	rng: RandomNumberGenerator,
	is_thunderstorm: bool = false
) -> Dictionary:
	var out := {
		"bubble": "",
		"bubble_dur": 3.0,
		"vfx": "heart",
		"sfx": "purr_short",
		"sfx_pitch": 1.0,
		"fish_gain": 0,
		"float_text": "",
		"pet_variant": "squint_bliss",
		"woke_from_sleep": false,
		"comfort_thunder": false,
		"overstimulated": false
	}

	var p: Dictionary = cat["personality"]
	var needs: Dictionary = cat["needs"]
	var growth: Dictionary = cat["growth"]
	var st := str(cat.get("state", "idle"))
	var is_typing := bool(cat.get("is_typing_mode", false))

	# 1. Gentle Sleep Escalation (Spec Section 3.1):
	#    1st light pet while sleeping -> stays asleep + cute ear twitch!
	#    2nd sustained pet -> gently wakes up into stretch/yawn!
	if st in ["sleep", "cuddle_nap"] and zone != "tail":
		var disturb := int(cat.get("sleep_disturb_count", 0))
		if disturb < 1:
			cat["sleep_disturb_count"] = disturb + 1
			cat["sleep_ear_nudge"] = 1.0
			needs["mood"] = minf(100.0, float(needs["mood"]) + 6.0)
			growth["bond_points"] = float(growth["bond_points"]) + 3.0
			CatEmotionController.apply_stimulus(cat, {"comfort": 0.08, "affection": 0.07, "happiness": 0.05})
			out["bubble"] = "呼噜…耳朵轻轻抖了一下（熟睡中）"
			out["bubble_dur"] = 2.8
			out["vfx"] = "heart"
			out["sfx"] = "purr_short"
			out["sfx_pitch"] = 0.92
			out["pet_variant"] = "sleep_twitch"
			return out
		else:
			cat["sleep_disturb_count"] = 0
			cat["sleep_ear_nudge"] = 0.0
			if not is_typing:
				cat["state"] = "stretch" if rng.randf() < 0.65 else "yawn"
				cat["state_timer"] = 4.2 if str(cat["state"]) == "stretch" else 3.0
			needs["mood"] = minf(100.0, float(needs["mood"]) + 9.0)
			growth["bond_points"] = float(growth["bond_points"]) + 4.5
			CatEmotionController.apply_stimulus(cat, {"happiness": 0.08, "affection": 0.08, "alertness": 0.14})
			out["bubble"] = "唔…被你摸醒啦，伸个大懒腰~"
			out["bubble_dur"] = 3.2
			out["vfx"] = "sparkle"
			out["sfx"] = "meow"
			out["sfx_pitch"] = 0.96
			out["woke_from_sleep"] = true
			out["pet_variant"] = "gentle_wake"
			return out

	cat["sleep_disturb_count"] = 0

	# 2. PetMD Petting-Induced Overstimulation Curve (0.62..0.85 warning tell -> >=0.85 playful walk-away!)
	var next_arousal := clampf(float(cat.get("pet_arousal", 0.0)) + 0.16, 0.0, 1.0)
	cat["pet_arousal"] = next_arousal
	if st != "scared_hide" and zone != "tail" and next_arousal >= 0.85:
		cat["pet_arousal"] = 0.28
		if not is_typing:
			var away_dir := -1.0 if float(cat["x"]) > world_width * 0.5 else 1.0
			cat["facing_right"] = away_dir > 0.0
			cat["state"] = "walk"
			cat["target_x"] = clampf(float(cat["x"]) + away_dir * 135.0, 90.0, world_width - 90.0)
			cat["state_timer"] = 3.2
		CatEmotionController.apply_stimulus(cat, {"comfort": -0.18, "alertness": 0.22})
		out["bubble"] = "摸够啦本喵要冷静一下~"
		out["bubble_dur"] = 3.2
		out["vfx"] = "sparkle"
		out["overstimulated"] = true
		out["pet_variant"] = "overstim_walk"
		return out

	# 3. Comforting a Scared Cat (Thunderstorm / Mouse fright)
	if st == "scared_hide":
		cat["state"] = "loaf"
		cat["state_timer"] = 4.0
		growth["courage"] = minf(100.0, float(growth["courage"]) + 2.5)
		growth["bond_points"] = float(growth["bond_points"]) + 8.0
		needs["mood"] = minf(100.0, float(needs["mood"]) + 16.0)
		CatEmotionController.apply_stimulus(cat, {"happiness": 0.18, "comfort": 0.28, "alertness": -0.35, "affection": 0.16})
		out["bubble"] = "不害怕啦，呼噜噜♥"
		out["bubble_dur"] = 3.6
		out["comfort_thunder"] = is_thunderstorm
		out["pet_variant"] = "comforted"
		out["float_text"] = "+2.5胆量 +心情"
		return out

	# 4. Anatomical Zone Dispatch
	if zone == "tail":
		cat["facing_right"] = not bool(cat["facing_right"])
		cat["vx"] = (105.0 if bool(cat["facing_right"]) else -105.0)
		cat["vy"] = 310.0
		cat["drop_through_platforms"] = true
		cat["state"] = "falling"
		needs["mood"] = minf(100.0, float(needs["mood"]) + 5.0)
		CatEmotionController.apply_stimulus(cat, {"alertness": 0.32, "curiosity": 0.10})
		out["bubble"] = "呀! 别抓本喵尾巴!"
		out["bubble_dur"] = 2.8
		out["vfx"] = "sparkle"
		out["sfx"] = "meow"
		out["sfx_pitch"] = 1.18
		out["pet_variant"] = "tail_startle"
		return out

	if zone == "belly":
		# Edinburgh / PetMD Belly Trust Rule
		var bond_lv := 1 + int(float(growth["bond_points"]) / 100.0)
		if (bond_lv >= 2 or not Personality.is_aloof(p)) and next_arousal < 0.62:
			if not is_typing:
				cat["state"] = "belly_roll"
				cat["state_timer"] = 4.6
			needs["mood"] = minf(100.0, float(needs["mood"]) + 14.0)
			growth["bond_points"] = float(growth["bond_points"]) + 6.0
			CatEmotionController.apply_stimulus(cat, {"happiness": 0.15, "comfort": 0.14, "affection": 0.14})
			out["fish_gain"] = 3
			out["bubble"] = _pick_non_repeating_string(cat, "last_belly_bubble", BELLY_BUBBLES, rng)
			out["bubble_dur"] = 3.4
			out["float_text"] = "+3🐟 +心情"
			out["pet_variant"] = "belly_trust"
		else:
			if not is_typing:
				cat["state"] = "bunny_kick"
				cat["state_timer"] = 3.2
			needs["mood"] = minf(100.0, float(needs["mood"]) + 5.0)
			CatEmotionController.apply_stimulus(cat, {"alertness": 0.24, "comfort": -0.08})
			out["bubble"] = "肚皮只是展示信任，不准乱摸喵!"
			out["bubble_dur"] = 3.2
			out["pet_variant"] = "bunny_kick_guard"
		return out

	if zone == "chin":
		if not is_typing:
			cat["state"] = "chin_scratch"
			cat["state_timer"] = 3.8
		needs["mood"] = minf(100.0, float(needs["mood"]) + 13.0)
		growth["bond_points"] = float(growth["bond_points"]) + 5.5
		CatEmotionController.apply_stimulus(cat, {"happiness": 0.14, "comfort": 0.15, "affection": 0.12})
		out["fish_gain"] = 2
		out["bubble"] = "（耳朵微微压平，尾巴轻甩…）" if next_arousal >= 0.62 else _pick_non_repeating_string(cat, "last_chin_bubble", CHIN_BUBBLES, rng)
		out["bubble_dur"] = 3.2
		out["float_text"] = "+2🐟 +心情"
		out["pet_variant"] = "chin_bliss"
		return out

	# Default: Head Pet — Non-Repetitive Varied Micro-Reaction Engine (Spec Section 5.3!)
	if Personality.is_aloof(p) and float(needs["mood"]) > 90.0:
		growth["bond_points"] = float(growth["bond_points"]) + 1.5
		cat["pet_reaction_variant"] = "aloof_glance"
		out["bubble"] = "摸够啦，朕要高冷一会儿"
		out["bubble_dur"] = 2.8
		out["pet_variant"] = "aloof_glance"
		return out

	if not is_typing:
		cat["state"] = "head_pat"
		cat["state_timer"] = 2.8
	needs["mood"] = minf(100.0, float(needs["mood"]) + 11.0)
	growth["bond_points"] = float(growth["bond_points"]) + 4.5
	CatEmotionController.apply_stimulus(cat, {"happiness": 0.12, "comfort": 0.10, "affection": 0.12})
	out["fish_gain"] = 2
	out["float_text"] = "+2🐟 +心情"

	var picked_var := _pick_head_variant(cat, rng)
	cat["pet_reaction_variant"] = str(picked_var["id"])
	out["pet_variant"] = str(picked_var["id"])
	if next_arousal >= 0.62:
		out["bubble"] = "（耳朵微微压平，尾巴轻甩…）"
		out["bubble_dur"] = 3.0
	else:
		out["bubble"] = str(picked_var["clingy_bubble"]) if Personality.is_clingy(p) else str(picked_var["bubble"])
		out["bubble_dur"] = 2.8
	return out

static func _pick_head_variant(cat: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var prev := str(cat.get("last_head_variant", ""))
	var em := CatEmotionController.ensure_emotions(cat)
	var p: Dictionary = cat.get("personality", {})
	var pool: Array[Dictionary] = []
	for item in HEAD_VARIANTS:
		var vid := str(item["id"])
		if vid == prev:
			continue
		if vid == "aloof_glance" and not Personality.is_aloof(p) and float(em["affection"]) > 0.65:
			continue
		pool.append(item)
	if pool.is_empty():
		pool.append(HEAD_VARIANTS[0])
	# Bias slightly toward curiosity/affection while still rotating freely
	var chosen: Dictionary = pool[rng.randi() % pool.size()]
	if float(em["curiosity"]) > 0.72 and prev != "head_tilt" and rng.randf() < 0.45:
		chosen = HEAD_VARIANTS[1]
	elif float(em["affection"]) > 0.72 and prev != "cheek_rub" and rng.randf() < 0.45:
		chosen = HEAD_VARIANTS[2]
	cat["last_head_variant"] = str(chosen["id"])
	return chosen

static func _pick_non_repeating_string(cat: Dictionary, key: String, items: Array, rng: RandomNumberGenerator) -> String:
	var prev := str(cat.get(key, ""))
	var candidates: Array[String] = []
	for s in items:
		if str(s) != prev:
			candidates.append(str(s))
	var picked := candidates[rng.randi() % candidates.size()] if not candidates.is_empty() else str(items[0])
	cat[key] = picked
	return picked
