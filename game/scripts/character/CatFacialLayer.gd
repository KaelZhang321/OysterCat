class_name CatFacialLayer
extends RefCounted

## Continuous Interpolated 8-Expression Facial Micro-Animation Layer (Spec Section 7.1)
## Supports: normal, happy, curious, sleepy, surprised, annoyed, relaxed, playful
## Smoothly interpolates eye_open, pupil_scale, ear_angle_l/r, mouth_shape, whisker_offset, and nose_twitch.

const EXPRESSIONS := {
	"normal":    {"eye_open": 1.00, "pupil_scale": 1.00, "ear_l": 0.0,  "ear_r": 0.0,  "mouth": 0.0,  "whisker": 0.0},
	"happy":     {"eye_open": 0.18, "pupil_scale": 1.05, "ear_l": 3.0,  "ear_r": 3.0,  "mouth": 0.35, "whisker": 1.0},
	"curious":   {"eye_open": 1.12, "pupil_scale": 1.12, "ear_l": 6.5,  "ear_r": -5.5, "mouth": 0.12, "whisker": 1.2},
	"sleepy":    {"eye_open": 0.36, "pupil_scale": 0.82, "ear_l": -4.5, "ear_r": -4.5, "mouth": -0.1, "whisker": -0.6},
	"surprised": {"eye_open": 1.22, "pupil_scale": 1.22, "ear_l": -9.0, "ear_r": -9.0, "mouth": 0.85, "whisker": 1.8},
	"annoyed":   {"eye_open": 0.65, "pupil_scale": 0.78, "ear_l": -8.0, "ear_r": -8.0, "mouth": -0.3, "whisker": -1.0},
	"relaxed":   {"eye_open": 0.72, "pupil_scale": 0.86, "ear_l": -2.0, "ear_r": -2.0, "mouth": 0.18, "whisker": -0.3},
	"playful":   {"eye_open": 1.14, "pupil_scale": 1.18, "ear_l": 5.0,  "ear_r": 5.0,  "mouth": 0.45, "whisker": 1.4}
}

var current_name: String = "normal"
var eye_open: float = 1.0
var pupil_scale: float = 1.0
var ear_angle_l: float = 0.0
var ear_angle_r: float = 0.0
var mouth_shape: float = 0.0
var whisker_offset: float = 0.0
var nose_twitch: float = 0.0
var _nose_timer: float = 2.2
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	_rng.randomize()

static func resolve_expression_name(visual_pose: String, is_sick: bool, is_hungry: bool, is_hovered: bool, affect: Dictionary = {}) -> String:
	if is_sick:
		return "annoyed"
	if bool(affect.get("overstim_warning", false)):
		return "annoyed"
	if visual_pose in ["sleep", "cuddle_nap", "sun_sprawl", "yawn"]:
		return "sleepy"
	if visual_pose in ["head_pat", "belly_roll", "belly_bask", "chin_scratch", "knead", "celebrate_catch", "eat", "drink_water", "groom", "face_wash", "social_groom"]:
		return "happy"
	if visual_pose in ["scared_hide", "falling", "sneeze"]:
		return "surprised"
	if visual_pose in ["chase_tail", "chase_mouse", "zoomies", "play_yarn", "box_tussle", "blep", "bunny_kick"]:
		return "playful"
	if visual_pose in ["watch_fish", "stalk_mouse", "pounce_prep", "play_box", "watch_decor"]:
		return "curious"
	if visual_pose in ["loaf", "perch_window", "perch_high"]:
		return "relaxed"
	if is_hungry:
		return "annoyed"
	if is_hovered:
		return "curious"
	return "normal"

func step(dt: float, visual_pose: String, is_sick: bool, is_hungry: bool, is_hovered: bool, affect: Dictionary = {}) -> void:
	current_name = resolve_expression_name(visual_pose, is_sick, is_hungry, is_hovered, affect)
	var tgt: Dictionary = EXPRESSIONS.get(current_name, EXPRESSIONS["normal"])
	var k := clampf(dt * 7.5, 0.0, 1.0)
	var aff_pupil: float = float(affect.get("pupil_dilation", float(tgt["pupil_scale"])))
	var tgt_pupil := lerpf(float(tgt["pupil_scale"]), aff_pupil, 0.55) if not affect.is_empty() else float(tgt["pupil_scale"])
	eye_open = lerpf(eye_open, float(tgt["eye_open"]), k)
	pupil_scale = lerpf(pupil_scale, tgt_pupil, k)
	ear_angle_l = lerpf(ear_angle_l, float(tgt["ear_l"]), k)
	ear_angle_r = lerpf(ear_angle_r, float(tgt["ear_r"]), k)
	mouth_shape = lerpf(mouth_shape, float(tgt["mouth"]), k)
	whisker_offset = lerpf(whisker_offset, float(tgt["whisker"]), k)

	# Occasional subtle sniffing nose twitch during curious / walk / sit states!
	_nose_timer -= dt
	if _nose_timer <= 0.0:
		_nose_timer = _rng.randf_range(2.4, 5.8)
		if current_name in ["curious", "playful", "normal"]:
			nose_twitch = 1.0
	nose_twitch = maxf(0.0, nose_twitch - dt * 7.5)
