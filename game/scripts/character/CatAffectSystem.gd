class_name CatAffectSystem
extends RefCounted

## Single-Source 2D Affective State Engine (Valence x Arousal) — v7.0 Phase 7.3
## Grounded in: Stanton et al. (2015), Bradshaw (Behaviour of the Domestic Cat),
## University of Edinburgh Feline Body Language, and PetMD Overstimulation Guidelines.
## Guarantees conflict-free multi-channel signals across Ears, Tail, Pupils, Piloerection & Expressions!

static func evaluate(cat: Dictionary, visual_pose: String) -> Dictionary:
	var needs: Dictionary = cat.get("needs", {})
	var mood := float(needs.get("mood", 75.0))
	var energy := float(needs.get("energy", 75.0))
	var pet_arousal := clampf(float(cat.get("pet_arousal", 0.0)), 0.0, 1.0)
	var is_sick := bool(cat.get("is_sick", false))

	var valence := clampf((mood - 45.0) / 55.0, -1.0, 1.0)
	var arousal := clampf(energy / 135.0 + pet_arousal * 0.55, 0.0, 1.0)
	var emo_label := str(cat.get("emotion_label", ""))
	if cat.has("emotions") and typeof(cat["emotions"]) == TYPE_DICTIONARY:
		var em: Dictionary = cat["emotions"]
		var em_hap := float(em.get("happiness", 0.7))
		var em_alt := float(em.get("alertness", 0.25))
		var em_eng := float(em.get("energy", 0.7))
		valence = clampf(lerpf(valence, (em_hap - 0.45) * 1.85, 0.35), -1.0, 1.0)
		arousal = clampf(lerpf(arousal, maxf(em_eng * 0.72, em_alt), 0.30), 0.0, 1.0)
	if emo_label.is_empty():
		emo_label = CatEmotionController.resolve_dominant_emotion(cat)

	if is_sick:
		valence = minf(valence, -0.48)
		arousal = minf(arousal, 0.35)
	if visual_pose in ["sleep", "cuddle_nap", "sun_sprawl", "loaf"]:
		arousal = minf(arousal, 0.26)
	elif visual_pose in ["chase_mouse", "zoomies", "chase_tail", "stalk_mouse", "pounce_prep", "bunny_kick"]:
		arousal = maxf(arousal, 0.78)
	elif visual_pose in ["scared_hide", "sneeze", "falling"]:
		valence = minf(valence, -0.78)
		arousal = maxf(arousal, 0.88)

	# Conflict-free multi-channel body language decoder (Edinburgh 4 Ear Modes & 5+ Tail Modes!)
	var overstim_warning := pet_arousal >= 0.62
	var ear_mode := "forward"   # forward | radar | airplane | flattened_pins
	var tail_mode := "neutral"  # question_mark | neutral | hunting_low | tucked | lashing | bottlebrush
	var ear_mood_val := 0.0     # -0.35 relaxed .. 0.0 forward .. 0.65 airplane .. 1.0 flattened_pins

	if valence <= -0.60 and arousal >= 0.72:
		ear_mode = "flattened_pins"
		tail_mode = "bottlebrush"
		ear_mood_val = 1.0
	elif overstim_warning or (valence < -0.22 and arousal >= 0.48):
		ear_mode = "airplane"
		tail_mode = "lashing"
		ear_mood_val = 0.68
	elif valence < -0.35:
		ear_mode = "airplane"
		tail_mode = "tucked"
		ear_mood_val = 0.55
	elif visual_pose in ["stalk_mouse", "pounce_prep"]:
		ear_mode = "forward"
		tail_mode = "hunting_low"
		ear_mood_val = -0.05
	elif visual_pose in ["sleep", "cuddle_nap", "sun_sprawl", "belly_roll", "belly_bask", "head_pat", "knead"]:
		ear_mode = "forward"
		tail_mode = "neutral"
		ear_mood_val = -0.35
	elif visual_pose == "bunny_kick":
		ear_mode = "airplane"
		tail_mode = "lashing"
		ear_mood_val = 0.52
	elif valence >= 0.32 and arousal >= 0.28:
		ear_mode = "forward"
		tail_mode = "question_mark"
		ear_mood_val = 0.0
	else:
		ear_mode = "radar"
		tail_mode = "neutral"
		ear_mood_val = 0.0

	return {
		"valence": valence,
		"arousal": arousal,
		"pet_arousal": pet_arousal,
		"ear_mode": ear_mode,
		"tail_mode": tail_mode,
		"ear_mood": ear_mood_val,
		"piloerection": 1.0 if tail_mode == "bottlebrush" else 0.0,
		"overstim_warning": overstim_warning,
		"pupil_dilation": clampf(0.76 + arousal * 0.44, 0.74, 1.24),
		"emotion_label": emo_label
	}
