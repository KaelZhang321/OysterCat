class_name CatEmotionController
extends RefCounted

## 6-Dimensional Continuous Feline Emotion Engine (Spec Section 3.2 & Sprint 4)
## Maintains orthogonal continuous dimensions in [0.0, 1.0]:
##   happiness, curiosity, energy, comfort, alertness, affection
## Outputs pure state parameters consumed by CatBehaviorController, CatAffectSystem & CatRig2D
## (NEVER directly manipulates Bone2D transforms!).

const DEFAULT_EMOTIONS := {
	"happiness": 0.72,
	"curiosity": 0.52,
	"energy": 0.76,
	"comfort": 0.74,
	"alertness": 0.25,
	"affection": 0.58
}

static func ensure_emotions(cat: Dictionary) -> Dictionary:
	if not cat.has("emotions") or typeof(cat["emotions"]) != TYPE_DICTIONARY:
		cat["emotions"] = DEFAULT_EMOTIONS.duplicate(true)
	var em: Dictionary = cat["emotions"]
	for k in DEFAULT_EMOTIONS.keys():
		if not em.has(k):
			em[k] = DEFAULT_EMOTIONS[k]
	return em

## Smoothly updates all 6 continuous emotion dimensions from needs, personality, current state, and environment.
static func update_emotions(cat: Dictionary, dt: float, hour_of_day: int = 14, in_sunlight: bool = false) -> Dictionary:
	var em := ensure_emotions(cat)
	var needs: Dictionary = cat.get("needs", {})
	var p: Dictionary = cat.get("personality", {})
	var growth: Dictionary = cat.get("growth", {})
	var st := str(cat.get("state", "idle"))
	var is_sick := bool(cat.get("is_sick", false))
	var pet_arousal := clampf(float(cat.get("pet_arousal", 0.0)), 0.0, 1.0)

	var mood_n := clampf(float(needs.get("mood", 75.0)) / 100.0, 0.0, 1.0)
	var energy_n := clampf(float(needs.get("energy", 75.0)) / 100.0, 0.0, 1.0)
	var hunger_n := clampf(float(needs.get("hunger", 80.0)) / 100.0, 0.0, 1.0)
	var hygiene_n := clampf(float(needs.get("hygiene", 85.0)) / 100.0, 0.0, 1.0)
	var bond_n := clampf(float(growth.get("bond_points", 30.0)) / 300.0, 0.0, 1.0)

	var cur_bias := clampf(float(p.get("curiosity", 0.0)) / 100.0, -0.5, 0.5)
	var soc_bias := clampf(float(p.get("sociability", 0.0)) / 100.0, -0.5, 0.5)
	var cour_bias := clampf(float(p.get("courage", 0.0)) / 100.0, -0.5, 0.5)
	var act_bias := clampf(float(p.get("activity", 0.0)) / 100.0, -0.5, 0.5)
	var is_crepuscular := (hour_of_day >= 20 or hour_of_day <= 2)

	# Target continuous equilibrium for each of the 6 dimensions
	var t_happiness := clampf(mood_n * 0.72 + hunger_n * 0.16 + hygiene_n * 0.12 - (0.35 if is_sick else 0.0), 0.0, 1.0)
	var t_energy := clampf(energy_n + act_bias * 0.14 + (0.08 if is_crepuscular else 0.0), 0.0, 1.0)
	var t_comfort := clampf(hunger_n * 0.32 + hygiene_n * 0.28 + mood_n * 0.25 + (0.18 if in_sunlight else 0.0) - pet_arousal * 0.28 - (0.40 if is_sick else 0.0), 0.0, 1.0)
	var t_curiosity := clampf(0.44 + cur_bias * 0.45 + energy_n * 0.24 + (0.12 if is_crepuscular else 0.0) - (0.25 if st in ["sleep", "cuddle_nap"] else 0.0), 0.0, 1.0)
	var t_alertness := clampf(0.22 - cour_bias * 0.22 + (0.58 if st in ["scared_hide", "falling"] else 0.0) + (0.34 if st in ["stalk_mouse", "pounce_prep", "chase_mouse", "watch_fish"] else 0.0) + pet_arousal * 0.25, 0.0, 1.0)
	var t_affection := clampf(0.32 + bond_n * 0.45 + soc_bias * 0.35 + (0.16 if st in ["head_pat", "chin_scratch", "belly_roll", "knead"] else 0.0) - (0.22 if pet_arousal >= 0.70 else 0.0), 0.0, 1.0)

	if st in ["sleep", "cuddle_nap", "sun_sprawl", "loaf"]:
		t_alertness = minf(t_alertness, 0.18)
		t_comfort = maxf(t_comfort, 0.76)

	var rate := clampf(dt * 0.85, 0.0, 1.0)
	em["happiness"] = lerpf(float(em["happiness"]), t_happiness, rate)
	em["curiosity"] = lerpf(float(em["curiosity"]), t_curiosity, rate)
	em["energy"] = lerpf(float(em["energy"]), t_energy, rate)
	em["comfort"] = lerpf(float(em["comfort"]), t_comfort, rate)
	em["alertness"] = lerpf(float(em["alertness"]), t_alertness, clampf(dt * 1.4, 0.0, 1.0))
	em["affection"] = lerpf(float(em["affection"]), t_affection, rate)

	cat["emotions"] = em
	cat["emotion_label"] = resolve_dominant_emotion(cat)
	return em

## Instant impulse nudge upon discrete stimulus (pet, feed, loud noise, mouse raid).
static func apply_stimulus(cat: Dictionary, delta_map: Dictionary) -> void:
	var em := ensure_emotions(cat)
	for k in delta_map.keys():
		if em.has(k):
			em[k] = clampf(float(em[k]) + float(delta_map[k]), 0.0, 1.0)
	cat["emotions"] = em
	cat["emotion_label"] = resolve_dominant_emotion(cat)

## Resolves canonical discrete emotion label from the 6D emotion vector + state overrides.
static func resolve_dominant_emotion(cat: Dictionary) -> String:
	var em := ensure_emotions(cat)
	var st := str(cat.get("state", "idle"))
	var pet_arousal := float(cat.get("pet_arousal", 0.0))

	if st in ["scared_hide", "falling"] or (float(em["alertness"]) >= 0.78 and float(em["happiness"]) < 0.45):
		return "Fearful"
	if pet_arousal >= 0.62 or (float(em["comfort"]) < 0.30 and float(em["alertness"]) >= 0.48):
		return "Annoyed"
	if st in ["sleep", "cuddle_nap"] or (float(em["energy"]) < 0.34 and float(em["alertness"]) < 0.45):
		return "Sleepy"
	if st in ["stalk_mouse", "pounce_prep", "chase_mouse", "chase_tail", "play_yarn", "zoomies"] or (float(em["energy"]) >= 0.72 and float(em["happiness"]) >= 0.62 and float(em["curiosity"]) >= 0.56):
		return "Playful"
	if float(em["curiosity"]) >= 0.64 and float(em["energy"]) >= 0.42:
		return "Curious"
	if float(em["happiness"]) >= 0.72 and float(em["affection"]) >= 0.58:
		return "Happy"
	if float(em["comfort"]) >= 0.66:
		return "Relaxed"
	return "Normal"

## Returns behavior-category score multipliers driven by the cat's live 6D emotional state!
static func behavior_multiplier(cat: Dictionary, state_name: String) -> float:
	var em := ensure_emotions(cat)
	var hap := float(em["happiness"])
	var cur := float(em["curiosity"])
	var eng := float(em["energy"])
	var com := float(em["comfort"])
	var alt := float(em["alertness"])
	var aff := float(em["affection"])

	match state_name:
		"sleep", "loaf", "sun_sprawl", "yawn":
			return clampf(0.75 + (1.0 - eng) * 0.95 + com * 0.25 - alt * 0.40, 0.45, 1.95)
		"walk", "watch_fish", "play_box", "approach_window_climb", "blep":
			return clampf(0.72 + cur * 0.85 + eng * 0.25, 0.55, 1.85)
		"zoomies", "chase_tail", "play_yarn", "scratch_post", "approach_tree_climb":
			return clampf(0.55 + eng * 0.75 + hap * 0.45 + cur * 0.25, 0.35, 1.90)
		"knead", "belly_bask":
			return clampf(0.55 + aff * 0.75 + com * 0.45 + hap * 0.30, 0.35, 1.90)
		"groom", "face_wash", "stretch":
			return clampf(0.80 + com * 0.40 - alt * 0.25, 0.55, 1.45)
		_:
			return 1.0
