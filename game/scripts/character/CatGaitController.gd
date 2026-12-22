class_name CatGaitController
extends RefCounted

## Unified Quadruped Gait, 3-Segment Digitigrade IK, Body Motion Coupling & Target-Driven Tail Chase
## Implements Spec Sections 3.1 - 3.6 and 4.2 cleanly decoupled from rendering.

const LEG_NAMES := ["LH", "LF", "RH", "RF"] # 0:FarHind, 1:FarFront, 2:NearHind, 3:NearFront

# Strict 180-deg Left/Right Anti-Merge phase table across Walk, Trot & Run (NEVER collapses into 2 legs!)
const GAIT_PHASES := {
	"walk": [0.00, 0.25, 0.50, 0.75],   # Hildebrand 4-beat lateral sequence (LH -> LF -> RH -> RF)
	"trot": [0.00, 0.62, 0.50, 0.12],   # Wide diagonal trot (LH+RF vs RH+LF)
	"gallop": [0.00, 0.68, 0.50, 0.18]  # Wide scissor 4-leg sprint (strict 180-deg opposition per pair!)
}

var stride_dist: float = 0.0
var walk_blend: float = 0.0
var gait_mode: String = "walk"
var speed_norm: float = 0.0 # Continuous [0..1] speed blend (0=walk, 0.5=trot, 1=gallop)
var last_stance_count: int = 4

# 5-Phase Causal Target-Driven Tail Chase state (Spec Section 4.2)
var tail_chase_phase: String = "notice" # notice -> track -> reach -> catch -> release
var tail_chase_timer: float = 0.0
var tail_chase_head_angle: float = 0.0
var tail_chase_paw_pos: Vector2 = Vector2(8.0, -24.0)
var tail_chase_target: Vector2 = Vector2(-20.0, -34.0)

static func hip_pos_for(idx: int, body_profile: Dictionary) -> Vector2:
	var tlen: float = float(body_profile.get("torso_len", 1.0))
	var llen: float = float(body_profile.get("leg_len", 1.0))
	var wb: float = float(CatConfig.APPEARANCE["base_half_wheelbase"]) * tlen
	var lift := (llen - 1.0) * 14.0
	var far_off: Vector2 = CatConfig.APPEARANCE["far_depth_offset"]
	match idx:
		0: return Vector2(-wb + far_off.x, -31.0 + far_off.y - lift) # Far Hind (LH)
		1: return Vector2(wb + far_off.x, -31.0 + far_off.y - lift)  # Far Front (LF)
		2: return Vector2(-wb, -31.0 - lift)                         # Near Hind (RH)
		_: return Vector2(wb, -31.0 - lift)                          # Near Front (RF)

static func ground_y_for(idx: int) -> float:
	return float(CatConfig.APPEARANCE["far_ground_y"]) if idx < 2 else float(CatConfig.APPEARANCE["near_ground_y"])

static func compute_continuous_gait_params(spd_norm: float, tlen: float) -> Dictionary:
	var s := clampf(spd_norm, 0.0, 1.0)
	var duty := lerpf(float(CatConfig.MOVEMENT["walk_duty"]), float(CatConfig.MOVEMENT["gallop_duty"]), s)
	var cycle_len := lerpf(float(CatConfig.MOVEMENT["walk_cycle_px"]), float(CatConfig.MOVEMENT["gallop_cycle_px"]), s) * tlen
	var lift_h := lerpf(float(CatConfig.MOVEMENT["walk_lift"]), float(CatConfig.MOVEMENT["gallop_lift"]), s)
	# Smooth interlimb phase transition: 0.25 (4-beat walk) -> 0.62 (diagonal trot) -> 0.68 (wide 4-leg gallop)
	# Left/Right pairs ALWAYS remain strictly 0.50 (180-deg) opposite -> ZERO 2-leg collapse!
	var blend_f := clampf((s - 0.20) / 0.65, 0.0, 1.0)
	var smooth_f := blend_f * blend_f * (3.0 - 2.0 * blend_f)
	var front_off := lerpf(0.25, 0.68, smooth_f)
	return {
		"duty": duty,
		"cycle_len": maxf(16.0, cycle_len),
		"lift_h": lift_h,
		"phases": [0.00, front_off, 0.50, fposmod(front_off + 0.50, 1.0)]
	}

func step(dt: float, phys_vx: float, is_walking: bool, is_gallop: bool, is_airborne: bool, lifecycle_scale: float) -> void:
	var spd := absf(phys_vx)
	if is_walking and not is_airborne:
		if spd > 4.0:
			stride_dist += spd * dt / maxf(0.1, lifecycle_scale)
			walk_blend = lerpf(walk_blend, 1.0, clampf(dt * 11.0, 0.0, 1.0))
		else:
			walk_blend = lerpf(walk_blend, 0.0, clampf(dt * 9.0, 0.0, 1.0))
		var min_v: float = float(CatConfig.MOVEMENT["min_walk_speed"])
		var max_v: float = float(CatConfig.MOVEMENT["max_sprint_speed"])
		var target_sn := clampf((spd - min_v) / maxf(1.0, max_v - min_v), 0.0, 1.0)
		if is_gallop:
			target_sn = maxf(target_sn, 0.65)
		speed_norm = lerpf(speed_norm, target_sn, clampf(dt * 8.0, 0.0, 1.0))
		if is_gallop and spd >= float(CatConfig.MOVEMENT["gallop_speed_threshold"]):
			gait_mode = "gallop"
		elif spd >= float(CatConfig.MOVEMENT["trot_speed_threshold"]) or is_gallop:
			gait_mode = "trot"
		else:
			gait_mode = "walk"
	else:
		walk_blend = lerpf(walk_blend, 0.0, clampf(dt * 10.0, 0.0, 1.0))
		speed_norm = lerpf(speed_norm, 0.0, clampf(dt * 6.0, 0.0, 1.0))

func _effective_speed_norm() -> float:
	if gait_mode == "gallop":
		return maxf(speed_norm, 0.92)
	elif gait_mode == "trot":
		return clampf(speed_norm, 0.48, 0.72)
	return minf(speed_norm, 0.28)

func cycle_length_for(body_profile: Dictionary) -> float:
	var tlen: float = float(body_profile.get("torso_len", 1.0))
	return float(compute_continuous_gait_params(_effective_speed_norm(), tlen)["cycle_len"])

func eval_foot(idx: int, body_profile: Dictionary) -> Dictionary:
	var tlen: float = float(body_profile.get("torso_len", 1.0))
	var gp := compute_continuous_gait_params(_effective_speed_norm(), tlen)
	var cycle_len: float = float(gp["cycle_len"])
	var duty: float = float(gp["duty"])
	var lift_h: float = float(gp["lift_h"])
	var phases: Array = gp["phases"]

	var base_u := fposmod(stride_dist / cycle_len, 1.0)
	var u := fposmod(base_u + float(phases[idx]), 1.0)
	var half_stride := 0.5 * duty * cycle_len
	var foot_dx := 0.0
	var lift := 0.0
	var swing_u := -1.0
	var stance_s := 0.0
	var toe_off_roll := 0.0

	if u < duty:
		stance_s = u / duty
		foot_dx = lerpf(half_stride, -half_stride, stance_s)
		if stance_s > 0.82:
			toe_off_roll = (stance_s - 0.82) / 0.18
			lift = toe_off_roll * 1.1
	else:
		swing_u = (u - duty) / maxf(0.01, 1.0 - duty)
		var carry := swing_u * swing_u * (3.0 - 2.0 * swing_u)
		foot_dx = lerpf(-half_stride, half_stride, carry)
		lift = sin(pow(swing_u, 0.82) * PI) * lift_h

	var rest_stagger: Array[float] = [2.4, -1.8, -2.4, 1.8]
	var blended_dx := lerpf(rest_stagger[idx], foot_dx, walk_blend)
	var blended_lift := lift * walk_blend
	var hip := hip_pos_for(idx, body_profile)
	var gy := ground_y_for(idx)
	return {
		"leg": LEG_NAMES[idx],
		"pos": Vector2(hip.x + blended_dx, gy - blended_lift),
		"is_stance": (swing_u < 0.0) or (walk_blend <= 0.25),
		"swing_u": swing_u if walk_blend > 0.25 else -1.0,
		"stance_s": stance_s,
		"toe_off_roll": toe_off_roll * walk_blend,
	}

func get_stance_count(body_profile: Dictionary) -> int:
	var count := 0
	for i in range(4):
		if bool(eval_foot(i, body_profile)["is_stance"]):
			count += 1
	last_stance_count = count
	return count

## Body Motion Coupling (Spec Section 3.6): verticalOffset, pitch, spineBend, headStabilization, tailFollow
func compute_body_motion(body_profile: Dictionary, phys_vx: float) -> Dictionary:
	var cycle_len := maxf(16.0, cycle_length_for(body_profile))
	var ang := fposmod(stride_dist / cycle_len, 1.0) * TAU
	var intensity := clampf(absf(phys_vx) / 120.0, 0.0, 1.0) * walk_blend
	var is_gal := (gait_mode == "gallop")
	var vert := (-maxf(0.0, sin(ang)) * clampf(absf(phys_vx) * 0.028, 2.2, 7.5) * walk_blend) if is_gal else (-absf(sin(ang)) * float(CatConfig.MOVEMENT["body_bounce"]) * walk_blend)
	return {
		"vertical_offset": vert,
		"pitch": (cos(ang) * 0.068 if is_gal else sin(ang) * 0.024) * walk_blend,
		"spine_stretch": (sin(ang) * 0.072 if is_gal else cos(ang) * 0.015) * walk_blend,
		"head_stabilization": float(CatConfig.MOVEMENT["head_stability"]) * intensity,
		"tail_follow": float(CatConfig.ANIMATION["tail_inertia"])
	}

## Analytical 2-Bone IK with safe distance clamping & controlled bend direction
static func solve_two_bone_ik(root: Vector2, target: Vector2, len1: float, len2: float, bend_dir: float) -> Vector2:
	var to_foot := target - root
	var dist := clampf(to_foot.length(), absf(len1 - len2) + 0.5, len1 + len2 - 0.15)
	var base_ang := to_foot.angle()
	var cos_a := clampf((len1 * len1 + dist * dist - len2 * len2) / maxf(0.001, 2.0 * len1 * dist), -1.0, 1.0)
	var a := acos(cos_a)
	var ang := base_ang + a * bend_dir
	return root + Vector2(cos(ang), sin(ang)) * len1

## 3-Segment Digitigrade Feline Hindlimb with Engberg & Lundberg F/E1/E2/E3 biomechanical subphases!
## - E2 (stance_s 0..0.35): load-acceptance yielding flexion (weight-bearing cushion)
## - E3 (stance_s 0.65..1.0): active terminal push-off extension
## - F  (swing_u 0..0.60): active stifle flexion shortening limb for clean ground clearance
static func solve_hind_3seg_bio(hip: Vector2, foot: Vector2, stance_s: float, swing_u: float, is_far: bool) -> Array[Vector2]:
	var dx := foot.x - hip.x
	var ground_y := float(CatConfig.APPEARANCE["far_ground_y"]) if is_far else float(CatConfig.APPEARANCE["near_ground_y"])
	var lift := maxf(0.0, ground_y - foot.y)
	var in_stance := swing_u < 0.0
	var e2_yield := sin(clampf(stance_s / 0.35, 0.0, 1.0) * PI) * 0.040 if in_stance else 0.0
	var e3_extend := clampf((stance_s - 0.65) / 0.35, 0.0, 1.0) * 0.020 if in_stance else 0.0
	var f_tuck := sin(clampf(swing_u / 0.65, 0.0, 1.0) * PI) if not in_stance else 0.0

	var stifle := hip + Vector2(
		2.8 + clampf(dx * 0.16, -2.2, 2.4) + f_tuck * 2.0,
		8.8 - clampf(lift * 0.18, 0.0, 2.4) - f_tuck * 1.8 + e2_yield * 20.0
	)
	var dist := maxf(8.0, (foot - stifle).length())
	var slack := clampf(1.028 + e2_yield - e3_extend + f_tuck * 0.058, 1.010, 1.11)
	var hock := solve_two_bone_ik(stifle, foot, dist * 0.52 * slack, dist * 0.48 * slack, 1.0)
	return [hip, stifle, hock, foot]

static func solve_hind_3seg(hip: Vector2, foot: Vector2, is_far: bool) -> Array[Vector2]:
	return solve_hind_3seg_bio(hip, foot, 0.5, -1.0, is_far)

## 3-Segment Digitigrade Feline Forelimb with E2 stance load cushion & graceful F-phase wrist curl!
static func solve_front_3seg_bio(shoulder: Vector2, foot: Vector2, stance_s: float, swing_u: float, _is_far: bool) -> Array[Vector2]:
	var in_stance := swing_u < 0.0
	var e2_yield := sin(clampf(stance_s / 0.35, 0.0, 1.0) * PI) * 0.028 if in_stance else 0.0
	var curl := sin(clampf(swing_u / 0.78, 0.0, 1.0) * PI) if not in_stance else 0.0
	var wrist := foot + Vector2(-0.8 + curl * 2.2, -4.4 - curl * 1.4 + e2_yield * 12.0)
	var paw := wrist + Vector2(0.8 - curl * 2.6, 4.4 + curl * 0.4 - e2_yield * 12.0)
	var dist := maxf(8.0, (wrist - shoulder).length())
	var slack := clampf(1.014 + e2_yield + curl * 0.068, 1.008, 1.10)
	var elbow := solve_two_bone_ik(shoulder, wrist, dist * 0.48 * slack, dist * 0.52 * slack, 1.0)
	return [shoulder, elbow, wrist, paw]

static func solve_front_3seg(shoulder: Vector2, foot: Vector2, swing_u: float, is_far: bool) -> Array[Vector2]:
	return solve_front_3seg_bio(shoulder, foot, 0.5, swing_u, is_far)

## Unity 2D IK-Inspired 2-Pass FABRIK + Per-Vertebra Angular Constraint for Feline Tail!
## Guarantees constant anatomical tail segment lengths & max ±32° bend per vertebra (ZERO stretching/kinks).
static func constrain_tail_chain_fabrik(
	pts: PackedVector2Array,
	anchor: Vector2,
	seg_len: float,
	max_bend_rad: float = 0.56
) -> PackedVector2Array:
	var out := pts.duplicate()
	var n := out.size()
	if n < 2:
		return out
	out[0] = anchor
	var safe_len := maxf(2.0, seg_len)
	for _pass in range(2):
		out[0] = anchor
		for i in range(1, n):
			var prev_dir := (out[i - 1] - out[i - 2]).normalized() if i >= 2 else Vector2(-0.72, -0.69).normalized()
			var raw_dir := out[i] - out[i - 1]
			var cur_dir := raw_dir.normalized() if raw_dir.length_squared() > 0.0001 else prev_dir
			if i >= 2:
				var rel_ang := clampf(prev_dir.angle_to(cur_dir), -max_bend_rad, max_bend_rad)
				cur_dir = prev_dir.rotated(rel_ang)
			out[i] = out[i - 1] + cur_dir * safe_len
	return out

## 5-Phase Causal Target-Driven Tail Chase Update (Spec Section 4.2: notice -> track -> reach -> catch -> release)
func reset_tail_chase() -> void:
	tail_chase_phase = "notice"
	tail_chase_timer = 0.0
	tail_chase_paw_pos = Vector2(10.0, -4.0)

func step_tail_chase(dt: float, head_pos: Vector2, actual_tail_tip: Vector2) -> Dictionary:
	tail_chase_timer += dt
	# Calm, natural causal loop (3.85s total): notice (0..0.55s) -> track (0.55..1.50s) -> reach (1.50..2.45s) -> catch (2.45..3.15s) -> release (3.15..3.85s)
	var cyc := fmod(tail_chase_timer, 3.85)
	if cyc < 0.55:
		tail_chase_phase = "notice"
	elif cyc < 1.50:
		tail_chase_phase = "track"
	elif cyc < 2.45:
		tail_chase_phase = "reach"
	elif cyc < 3.15:
		tail_chase_phase = "catch"
	else:
		tail_chase_phase = "release"

	tail_chase_target = Vector2(
		clampf(actual_tail_tip.x, -26.0, 4.0),
		clampf(actual_tail_tip.y, -48.0, -14.0)
	)

	var track_k := 1.0 - exp(-dt * 5.2)
	var to_tail := tail_chase_target - head_pos
	var desired_ang := clampf(atan2(to_tail.y, absf(to_tail.x) + 12.0) * 0.35 - 0.22, -0.45, 0.25)
	tail_chase_head_angle = lerpf(tail_chase_head_angle, desired_ang, track_k)

	var desired_paw := Vector2(10.0, -4.0)
	match tail_chase_phase:
		"notice":
			desired_paw = Vector2(10.0, -6.0)
		"track":
			desired_paw = Vector2(4.0, -18.0)
		"reach":
			desired_paw = tail_chase_target.lerp(Vector2(-8.0, -30.0), 0.15)
		"catch":
			desired_paw = tail_chase_target
		"release":
			desired_paw = Vector2(8.0, -10.0)
	tail_chase_paw_pos = tail_chase_paw_pos.lerp(desired_paw, 1.0 - exp(-dt * 6.8))
	return {
		"phase": tail_chase_phase,
		"head_angle": tail_chase_head_angle,
		"paw_target": tail_chase_paw_pos,
		"tail_target": tail_chase_target
	}
