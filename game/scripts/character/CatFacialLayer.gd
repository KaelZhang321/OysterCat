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

# Module 4: Anatomical Facial Micro-Channels
var upper_lid: float = 0.0         # 0.0 (wide open) .. 1.0 (heavy drowsy upper eyelid drop)
var lower_lid: float = 0.0         # 0.0 (flat) .. 1.0 (Duchenne happy cheek-lift squint!)
var asymmetric_wink: float = 0.0   # -0.35..+0.35 subtle asymmetric eye blink/curious squint
var pupil_slit_ratio: float = 0.72 # 0.34 (bright sun vertical slit) .. 1.00 (dilated round hunter pupil)
var whisker_fan: float = 0.0       # 3-tier dynamic vibrissae flare + breath/sniff micro-quiver
var jaw_open: float = 0.0          # 0.0..1.0 progressive yawn / meow jaw opening
var tongue_curl: float = 0.0       # 0.0..1.0 curled pink tongue tip during yawn / lick
var ear_radar_l: float = 0.0       # Independent unilateral left radar ear swivel (degrees)
var ear_radar_r: float = 0.0       # Independent unilateral right radar ear swivel (degrees)

var _nose_timer: float = 2.2
var _wink_timer: float = 4.5
var _sniff_acc: float = 0.0
var _yawn_acc: float = 0.0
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

func step(
	dt: float,
	visual_pose: String,
	is_sick: bool,
	is_hungry: bool,
	is_hovered: bool,
	affect: Dictionary = {},
	ambient_brightness: float = 0.5,
	breath_val: float = 0.0,
	radar_l_deg: float = 0.0,
	radar_r_deg: float = 0.0
) -> void:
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

	# 1. Independent Upper & Lower Eyelid Curves (Duchenne happy cheek-lift vs heavy drowsy upper lid!)
	var tgt_upper := clampf(1.0 - eye_open, 0.0, 1.0)
	var tgt_lower := 0.0
	if current_name == "happy":
		tgt_upper = 0.34
		tgt_lower = 0.72
	elif current_name == "relaxed":
		tgt_upper = 0.32
		tgt_lower = 0.16
	elif current_name == "sleepy":
		tgt_upper = 0.68
		tgt_lower = 0.08
	elif current_name == "annoyed":
		tgt_upper = 0.42
		tgt_lower = 0.14
	elif current_name in ["surprised", "playful", "curious"]:
		tgt_upper = 0.0
		tgt_lower = 0.04
	upper_lid = lerpf(upper_lid, tgt_upper, k)
	lower_lid = lerpf(lower_lid, tgt_lower, k)

	# Subtle playful/curious asymmetric wink pulse
	_wink_timer -= dt
	if _wink_timer <= 0.0:
		_wink_timer = _rng.randf_range(5.0, 11.0)
		if current_name in ["curious", "playful", "relaxed"]:
			asymmetric_wink = 0.28 * (1.0 if _rng.randf() < 0.5 else -1.0)
	asymmetric_wink = lerpf(asymmetric_wink, 0.0, clampf(dt * 4.2, 0.0, 1.0))

	# 2. Dual-Driven Vertical Slit <-> Dilated Round Pupil (Ambient Brightness x Emotional Arousal!)
	var arousal := clampf(float(affect.get("arousal", 0.45)), 0.0, 1.0)
	var bright := clampf(ambient_brightness, 0.0, 1.0)
	var is_hunt_wide := visual_pose in ["stalk_mouse", "pounce_prep", "chase_mouse", "zoomies", "scared_hide", "play_yarn", "chase_tail"]
	var tgt_slit := clampf(0.42 + arousal * 0.52 + (1.0 - bright) * 0.34, 0.34, 1.0)
	if is_hunt_wide:
		tgt_slit = maxf(tgt_slit, 0.94)
	elif visual_pose in ["sun_sprawl", "loaf"] and bright > 0.65:
		tgt_slit = minf(tgt_slit, 0.44)
	pupil_slit_ratio = lerpf(pupil_slit_ratio, tgt_slit, clampf(dt * 5.2, 0.0, 1.0))

	# 3. Occasional subtle sniffing nose twitch + breathing-coupled 3-tier whisker vibration
	_sniff_acc += dt * (22.0 if current_name in ["curious", "playful"] else 8.0)
	_nose_timer -= dt
	if _nose_timer <= 0.0:
		_nose_timer = _rng.randf_range(2.4, 5.8)
		if current_name in ["curious", "playful", "normal"]:
			nose_twitch = 1.0
	nose_twitch = maxf(0.0, nose_twitch - dt * 7.5)
	var sniff_quiver := sin(_sniff_acc) * nose_twitch * 0.95
	whisker_fan = lerpf(whisker_fan, whisker_offset + breath_val * 24.0 + sniff_quiver, clampf(dt * 12.0, 0.0, 1.0))

	# 4. Progressive Yawn Jaw Opening & Curled Tongue Tip
	if visual_pose == "yawn":
		_yawn_acc += dt
		var yu := clampf(_yawn_acc / 1.45, 0.0, 1.0)
		var y_curve := sin(yu * PI)
		jaw_open = lerpf(jaw_open, y_curve, clampf(dt * 12.0, 0.0, 1.0))
		tongue_curl = lerpf(tongue_curl, clampf((y_curve - 0.30) * 1.45, 0.0, 1.0), clampf(dt * 10.0, 0.0, 1.0))
	else:
		_yawn_acc = 0.0
		jaw_open = lerpf(jaw_open, 0.0, clampf(dt * 10.0, 0.0, 1.0))
		tongue_curl = lerpf(tongue_curl, 0.0, clampf(dt * 10.0, 0.0, 1.0))

	# 5. Unilateral Acoustic Radar Ears (single-ear independent swivel toward sudden sound/motion!)
	ear_radar_l = lerpf(ear_radar_l, clampf(radar_l_deg, -38.0, 38.0), clampf(dt * 14.0, 0.0, 1.0))
	ear_radar_r = lerpf(ear_radar_r, clampf(radar_r_deg, -38.0, 38.0), clampf(dt * 14.0, 0.0, 1.0))
