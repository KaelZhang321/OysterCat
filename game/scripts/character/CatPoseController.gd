class_name CatPoseController
extends RefCounted

## Standalone Multi-Phase Life-Action Choreography Controller (Godot 4.8 Spec Section 8 & Sprint 3)
## Guarantees every major feline life action has continuous Enter -> Execute -> Exit phases with ZERO abrupt snaps:
## 1. BellyUp (belly_roll / belly_bask): lower -> side_lie -> roll_over -> expose_belly -> recover
## 2. WashFace (face_wash / groom): raise_paw -> lick_paw -> wash_face -> pause_admire -> lower_paw
## 3. Stretch: fore_dip -> arch_spine -> hind_extend -> recover
## 4. Sleep (sleep / cuddle_nap): lie_down -> curl_up -> deep_sleep (dream twitches!) -> wake_up

var last_stage: String = "idle"
var _sleep_twitch_timer: float = 2.6
var _sleep_paw_twitch: float = 0.0
var _sleep_ear_twitch: float = 0.0
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	_rng.randomize()

func is_life_action(visual_pose: String) -> bool:
	return visual_pose in ["belly_roll", "belly_bask", "face_wash", "groom", "stretch", "sleep", "cuddle_nap"]

## Resolves the active torso silhouette key for multi-stage life actions so transitions morph smoothly!
func resolve_torso_pose(visual_pose: String, pose_elapsed: float, state_remaining: float) -> String:
	match visual_pose:
		"belly_roll", "belly_bask":
			if pose_elapsed < 0.48:
				return "sun_sprawl"
			elif state_remaining >= 0.0 and state_remaining < 0.65 and pose_elapsed > 1.30:
				return "sun_sprawl"
			return "belly_up"
		"sleep", "cuddle_nap":
			if pose_elapsed < 0.65:
				return "loaf"
			elif state_remaining >= 0.0 and state_remaining < 0.85 and pose_elapsed > 2.0:
				return "loaf"
			return "sleep"
		"stretch":
			return "stretch"
		"face_wash", "groom":
			return "sit"
	return ""

## Evaluates continuous torso, head, eye, and limb choreography for life actions.
func evaluate(
	dt: float,
	time_sec: float,
	visual_pose: String,
	pose_elapsed: float,
	state_remaining: float,
	breath: float,
	body_profile: Dictionary
) -> Dictionary:
	var nlen: float = float(body_profile.get("neck_len", 1.0))
	var out := {
		"handled": false,
		"stage": "none",
		"t_scale": Vector2(1.0 + breath * 0.7, 1.0 - breath * 0.4),
		"t_rot": 0.0,
		"h_pos": Vector2(3.5, -61.5 - (nlen - 1.0) * 12.0),
		"h_rot": 0.0,
		"eye_open_mult": 1.0,
		"wash_paw_pos": Vector2(7.0, -2.0),
		"wash_elbow_pos": Vector2(7.0, -15.0),
		"wash_licking": false,
		"groom_side": "near", # Module 5: alternates "near" -> "far" -> "chest" across grooming cycles!
		"stretch_fore_ext": 0.0,
		"stretch_hind_ext": 0.0,
		"stretch_yawn": false,
		"sleep_paw_twitch": 0.0,
		"sleep_ear_twitch": 0.0
	}

	match visual_pose:
		"belly_roll", "belly_bask":
			out["handled"] = true
			if pose_elapsed < 0.20:
				var u := clampf(pose_elapsed / 0.20, 0.0, 1.0)
				out["stage"] = "lower"
				out["t_scale"] = Vector2(lerpf(1.0, 1.04, u), lerpf(1.0, 0.94, u))
				out["h_pos"] = Vector2(lerpf(12.0, 20.0, u), lerpf(-42.0, -28.0, u))
				out["h_rot"] = lerpf(0.08, 0.26, u)
			elif pose_elapsed < 0.48:
				var u := clampf((pose_elapsed - 0.20) / 0.28, 0.0, 1.0)
				out["stage"] = "side_lie"
				out["t_scale"] = Vector2(1.02 + breath * 1.2, 1.0 + breath * 1.6)
				out["h_pos"] = Vector2(lerpf(20.0, 26.5, u), lerpf(-28.0, -17.0, u))
				out["h_rot"] = lerpf(0.26, 0.48, u)
			elif pose_elapsed < 0.84:
				var u := clampf((pose_elapsed - 0.48) / 0.36, 0.0, 1.0)
				var sm := u * u * (3.0 - 2.0 * u)
				out["stage"] = "roll_over"
				out["t_scale"] = Vector2(1.02 + breath, 0.98 + breath * 1.8)
				out["t_rot"] = sin(sm * PI) * 0.08
				out["h_pos"] = Vector2(lerpf(26.5, 27.5, sm), lerpf(-17.0, -24.0, sm))
				out["h_rot"] = lerpf(0.48, 1.98, sm)
			elif state_remaining >= 0.0 and state_remaining < 0.65 and pose_elapsed > 1.30:
				var u := clampf(1.0 - (state_remaining / 0.65), 0.0, 1.0)
				var sm := u * u * (3.0 - 2.0 * u)
				out["stage"] = "recover"
				out["t_scale"] = Vector2(1.02 + breath, 0.99 + breath)
				out["h_pos"] = Vector2(lerpf(27.5, 24.0, sm), lerpf(-24.0, -18.5, sm))
				out["h_rot"] = lerpf(1.98, 0.32, sm)
			else:
				out["stage"] = "expose_belly"
				out["t_scale"] = Vector2(1.02 + breath, 0.98 + breath * 2.0)
				out["h_pos"] = Vector2(27.5, -24.0)
				out["h_rot"] = 1.98 + sin(time_sec * 1.6) * 0.06

		"face_wash", "groom":
			out["handled"] = true
			var cyc_idx := int(floor(pose_elapsed / 2.80)) % 3
			var g_side := "near" if cyc_idx == 0 else ("far" if cyc_idx == 1 else "chest")
			out["groom_side"] = g_side
			var cyc := fmod(pose_elapsed, 2.80)
			var side_sign := -1.0 if g_side == "far" else 1.0
			if cyc < 0.35:
				var u := cyc / 0.35
				var sm := u * u * (3.0 - 2.0 * u)
				out["stage"] = "raise_paw"
				out["h_pos"] = Vector2(lerpf(3.5, 7.5, sm), lerpf(-61.0, -58.0, sm))
				out["h_rot"] = lerpf(0.0, 0.14 * side_sign, sm)
				out["wash_elbow_pos"] = Vector2(lerpf(7.0, 17.5, sm), lerpf(-15.0, -39.0, sm))
				out["wash_paw_pos"] = Vector2(lerpf(7.0, 13.5, sm), lerpf(-2.0, -49.0, sm))
			elif cyc < 0.95:
				var u := (cyc - 0.35) / 0.60
				var lick_bob := sin(u * PI * 3.0)
				out["stage"] = "lick_paw"
				out["wash_licking"] = lick_bob > 0.0
				if g_side == "chest":
					# Low head dip grooming plush chest bib!
					out["h_pos"] = Vector2(6.5, -51.5 + absf(lick_bob) * 2.4)
					out["h_rot"] = 0.42 + lick_bob * 0.10
					out["wash_elbow_pos"] = Vector2(7.0, -15.0)
					out["wash_paw_pos"] = Vector2(7.0, -2.0)
				else:
					out["h_pos"] = Vector2(8.5 + lick_bob * 1.0, -56.5 + absf(lick_bob) * 1.8)
					out["h_rot"] = 0.24 * side_sign + lick_bob * 0.08
					out["wash_elbow_pos"] = Vector2(18.0, -40.0 + lick_bob * 1.2)
					out["wash_paw_pos"] = Vector2(14.0, -49.5 + lick_bob * 1.5)
			elif cyc < 1.90:
				var u := (cyc - 0.95) / 0.95
				var sweep := sin(u * TAU * 1.5)
				var lift_c := cos(u * TAU * 1.5)
				out["stage"] = "wash_face"
				if g_side == "chest":
					out["wash_licking"] = sweep > 0.15
					out["h_pos"] = Vector2(6.0 + sweep * 1.6, -50.8 + absf(lift_c) * 2.2)
					out["h_rot"] = 0.44 + sweep * 0.11
					out["wash_elbow_pos"] = Vector2(7.0, -15.0)
					out["wash_paw_pos"] = Vector2(7.0, -2.0)
				else:
					# Head actively coordinates & tilts with circular paw strokes across cheek & ear!
					out["h_pos"] = Vector2(5.0 + sweep * 2.4 * side_sign, -59.5 + lift_c * 1.6)
					out["h_rot"] = 0.14 * side_sign + sweep * 0.15
					out["wash_elbow_pos"] = Vector2(17.5 + sweep * 1.8, -45.0 + lift_c * 2.5)
					out["wash_paw_pos"] = Vector2(11.5 + sweep * 5.2, -57.5 + lift_c * 5.5)
			elif cyc < 2.35:
				out["stage"] = "pause_admire"
				out["h_pos"] = Vector2(4.5, -60.5)
				out["h_rot"] = 0.06 * side_sign
				out["wash_elbow_pos"] = Vector2(15.0, -36.0)
				out["wash_paw_pos"] = Vector2(12.0, -43.0)
			else:
				var u := (cyc - 2.35) / 0.45
				var sm := u * u * (3.0 - 2.0 * u)
				out["stage"] = "lower_paw"
				out["h_pos"] = Vector2(lerpf(4.5, 3.5, sm), lerpf(-60.5, -61.5, sm))
				out["h_rot"] = lerpf(0.06 * side_sign, 0.0, sm)
				out["wash_elbow_pos"] = Vector2(lerpf(15.0, 7.0, sm), lerpf(-36.0, -15.0, sm))
				out["wash_paw_pos"] = Vector2(lerpf(12.0, 7.0, sm), lerpf(-43.0, -2.0, sm))

		"stretch":
			out["handled"] = true
			if pose_elapsed < 1.45:
				var u := clampf(pose_elapsed / 1.45, 0.0, 1.0)
				var sm := u * u * (3.0 - 2.0 * u)
				out["stage"] = "fore_dip"
				out["stretch_fore_ext"] = sm
				out["t_scale"] = Vector2(lerpf(1.0, 1.10, sm), lerpf(1.0, 0.92, sm))
				out["t_rot"] = lerpf(0.0, 0.14, sm)
				out["h_pos"] = Vector2(lerpf(18.0, 28.0, sm), lerpf(-44.0, -22.5, sm))
				out["h_rot"] = lerpf(0.0, 0.12, sm)
			elif pose_elapsed < 2.85:
				var u := clampf((pose_elapsed - 1.45) / 1.40, 0.0, 1.0)
				var sm := u * u * (3.0 - 2.0 * u)
				out["stage"] = "arch_spine"
				out["stretch_fore_ext"] = 1.0 - sm * 0.55
				out["stretch_yawn"] = u > 0.20 and u < 0.85
				out["t_scale"] = Vector2(lerpf(1.10, 0.92, sm), lerpf(0.92, 1.14, sm))
				out["t_rot"] = lerpf(0.14, -0.15, sm)
				out["h_pos"] = Vector2(lerpf(28.0, 17.5, sm), lerpf(-22.5, -49.0, sm))
				out["h_rot"] = lerpf(0.12, -0.24, sm)
			elif pose_elapsed < 3.55:
				var u := clampf((pose_elapsed - 2.85) / 0.70, 0.0, 1.0)
				var sm := sin(u * PI)
				out["stage"] = "hind_extend"
				out["stretch_hind_ext"] = sm
				out["t_scale"] = Vector2(1.0 + sm * 0.06, 1.0 - sm * 0.03)
				out["t_rot"] = -0.06 * (1.0 - u)
				out["h_pos"] = Vector2(lerpf(17.5, 22.0, u), lerpf(-49.0, -45.0, u))
				out["h_rot"] = lerpf(-0.24, -0.06, u)
			else:
				var u := clampf((pose_elapsed - 3.55) / 0.65, 0.0, 1.0)
				var sm := u * u * (3.0 - 2.0 * u)
				out["stage"] = "recover"
				out["t_scale"] = Vector2.ONE
				out["t_rot"] = 0.0
				out["h_pos"] = Vector2(lerpf(22.0, 12.0, sm), lerpf(-45.0, -56.0, sm))
				out["h_rot"] = lerpf(-0.06, 0.0, sm)

		"sleep", "cuddle_nap":
			out["handled"] = true
			_sleep_twitch_timer -= dt
			if _sleep_twitch_timer <= 0.0:
				_sleep_twitch_timer = _rng.randf_range(2.8, 6.2)
				if _rng.randf() < 0.55:
					_sleep_ear_twitch = 1.0
				else:
					_sleep_paw_twitch = 1.0
			_sleep_ear_twitch = maxf(0.0, _sleep_ear_twitch - dt * 5.2)
			_sleep_paw_twitch = maxf(0.0, _sleep_paw_twitch - dt * 4.5)

			if pose_elapsed < 0.65:
				var u := clampf(pose_elapsed / 0.65, 0.0, 1.0)
				var sm := u * u * (3.0 - 2.0 * u)
				out["stage"] = "lie_down"
				out["eye_open_mult"] = lerpf(0.85, 0.30, sm)
				out["t_scale"] = Vector2(1.0 + breath, 1.0 - breath * 0.5)
				out["h_pos"] = Vector2(lerpf(16.0, 17.5, sm), lerpf(-38.0, -29.0, sm))
				out["h_rot"] = lerpf(0.04, 0.12, sm)
			elif pose_elapsed < 1.35:
				var u := clampf((pose_elapsed - 0.65) / 0.70, 0.0, 1.0)
				var sm := u * u * (3.0 - 2.0 * u)
				out["stage"] = "curl_up"
				out["eye_open_mult"] = lerpf(0.30, 0.0, sm)
				out["t_scale"] = Vector2(1.02 + breath * 1.4, 1.0 - breath * 0.8)
				out["h_pos"] = Vector2(lerpf(17.5, 14.0, sm), lerpf(-29.0, -18.0, sm))
				out["h_rot"] = lerpf(0.12, 0.16, sm)
			elif state_remaining >= 0.0 and state_remaining < 0.85 and pose_elapsed > 2.0:
				var u := clampf(1.0 - (state_remaining / 0.85), 0.0, 1.0)
				var sm := u * u * (3.0 - 2.0 * u)
				out["stage"] = "wake_up"
				out["eye_open_mult"] = lerpf(0.0, 0.75, sm)
				out["t_scale"] = Vector2(1.01 + breath, 1.0 - breath * 0.4)
				out["h_pos"] = Vector2(lerpf(14.0, 17.5, sm), lerpf(-18.0, -34.0, sm))
				out["h_rot"] = lerpf(0.16, 0.02, sm)
			else:
				out["stage"] = "deep_sleep"
				out["eye_open_mult"] = 0.0
				out["t_scale"] = Vector2(1.02 + breath * 1.45, 1.0 - breath * 0.85)
				out["h_pos"] = Vector2(14.0, -18.0 + sin(time_sec * 1.75) * 0.45)
				out["h_rot"] = 0.16
				out["sleep_paw_twitch"] = _sleep_paw_twitch
				out["sleep_ear_twitch"] = _sleep_ear_twitch

	last_stage = str(out["stage"])
	return out
