class_name CatGaitController
extends RefCounted

## Unified Quadruped Gait, 3-Segment Digitigrade IK, Body Motion Coupling & Target-Driven Tail Chase
## Implements Spec Sections 3.1 - 3.6 and 4.2 cleanly decoupled from rendering.

const LEG_NAMES := ["LH", "LF", "RH", "RF"] # 0:FarHind, 1:FarFront, 2:NearHind, 3:NearFront

# Biomechanical Quadruped Gait Phase Table [0:LH, 1:LF, 2:RH, 3:RF]
const GAIT_PHASES := {
	"walk":   [0.50, 0.75, 0.00, 0.25], # Canonical unrestrained feline 4-beat lateral sequence (RH -> RF -> LH -> LF)
	"trot":   [0.00, 0.54, 0.50, 0.04], # Diagonal pairs (LH+RF vs RH+LF) with 2D visual separation
	"gallop": [0.00, 0.50, 0.18, 0.68]  # Left-lead rotary sprint: 2x 0-paw flight phases + zero near/far leg overlap!
}

var stride_dist: float = 0.0
var walk_blend: float = 0.0
var gait_mode: String = "walk"
var speed_norm: float = 0.0 # Continuous [0..1] speed blend (0=walk, 0.5=trot, 1=gallop)
var last_stance_count: int = 4

# Inspector/Debug tunable GaitConfig presets & live tuning multipliers (Sprint 1)
var walk_cfg: GaitConfig = GaitConfig.make_walk_preset()
var trot_cfg: GaitConfig = GaitConfig.make_trot_preset()
var gallop_cfg: GaitConfig = GaitConfig.make_gallop_preset()
var debug_stride_mult: float = 1.0
var debug_lift_mult: float = 1.0
var debug_cycle_mult: float = 1.0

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
	# Anatomically nested shoulder & pelvis sockets with poised feline leg clearance & clean 3/4 depth separation
	match idx:
		0: return Vector2(-wb - 3.4 * tlen, -34.2 - lift) # Far Hind (LH)
		1: return Vector2(wb - 1.2 * tlen, -33.6 - lift)  # Far Front (LF — nested naturally under chest!)
		2: return Vector2(-wb + 0.6 * tlen, -32.8 - lift) # Near Hind (RH)
		_: return Vector2(wb + 2.4 * tlen, -32.2 - lift)  # Near Front (RF — sleek feline shoulder!)

static func ground_y_for(idx: int) -> float:
	return float(CatConfig.APPEARANCE["far_ground_y"]) if idx < 2 else float(CatConfig.APPEARANCE["near_ground_y"])

static func compute_continuous_gait_params(spd_norm: float, tlen: float) -> Dictionary:
	var s := clampf(spd_norm, 0.0, 1.0)
	var duty: float
	if s <= 0.5:
		duty = lerpf(float(CatConfig.MOVEMENT["walk_duty"]), float(CatConfig.MOVEMENT["trot_duty"]), s * 2.0)
	else:
		duty = lerpf(float(CatConfig.MOVEMENT["trot_duty"]), float(CatConfig.MOVEMENT["gallop_duty"]), (s - 0.5) * 2.0)
	var cycle_len := lerpf(float(CatConfig.MOVEMENT["walk_cycle_px"]), float(CatConfig.MOVEMENT["gallop_cycle_px"]), s) * tlen
	var lift_h := lerpf(float(CatConfig.MOVEMENT["walk_lift"]), float(CatConfig.MOVEMENT["gallop_lift"]), s)
	# Smooth 3-stage interlimb phase transition:
	# s=0.0 Walk [0.50, 0.75, 0.00, 0.25] (RH->RF->LH->LF) -> s=0.5 Trot [0.00, 0.54, 0.50, 0.04] -> s=1.0 Gallop [0.00, 0.50, 0.18, 0.68]
	var phases: Array
	if s <= 0.5:
		var u := clampf(s * 2.0, 0.0, 1.0)
		var sm := u * u * (3.0 - 2.0 * u)
		phases = [
			fposmod(lerpf(0.50, 0.00, sm), 1.0),
			fposmod(lerpf(0.75, 0.54, sm), 1.0),
			fposmod(lerpf(0.00, 0.50, sm), 1.0),
			fposmod(lerpf(0.25, 0.04, sm), 1.0)
		]
	else:
		var u := clampf((s - 0.5) * 2.0, 0.0, 1.0)
		var sm := u * u * (3.0 - 2.0 * u)
		if sm >= 0.72:
			phases = [0.00, 0.50, 0.18, 0.68]
		else:
			phases = [0.00, lerpf(0.54, 0.50, sm), lerpf(0.50, 0.18, sm), lerpf(0.04, 0.68, sm)]
	return {
		"duty": duty,
		"cycle_len": maxf(16.0, cycle_len),
		"lift_h": lift_h,
		"phases": phases
	}

func reset_phase() -> void:
	stride_dist = 0.0
	walk_blend = 0.0
	speed_norm = 0.0
	gait_mode = "walk"

func _active_cfg() -> GaitConfig:
	match gait_mode:
		"trot": return trot_cfg
		"gallop": return gallop_cfg
		_: return walk_cfg

func step(dt: float, phys_vx: float, is_walking: bool, is_gallop: bool, is_airborne: bool, lifecycle_scale: float) -> void:
	var d := maxf(0.0, dt)
	var spd := absf(phys_vx)
	if is_walking and not is_airborne:
		if spd > 2.0:
			# Phase is strictly distance-coupled, NOT frame-rate-coupled (identical cadence at 30 / 60 / 120 FPS!)
			stride_dist += spd * d / maxf(0.1, lifecycle_scale)
			walk_blend = move_toward(walk_blend, 1.0, d * 6.5)
		else:
			walk_blend = move_toward(walk_blend, 0.0, d * 5.0)
		var min_v: float = float(CatConfig.MOVEMENT["min_walk_speed"])
		var max_v: float = float(CatConfig.MOVEMENT["max_sprint_speed"])
		var target_sn := clampf((spd - min_v) / maxf(1.0, max_v - min_v), 0.0, 1.0)
		if is_gallop:
			target_sn = maxf(target_sn, 0.78)
		speed_norm = move_toward(speed_norm, target_sn, d * 3.2)
		if is_gallop and spd >= float(CatConfig.MOVEMENT["gallop_speed_threshold"]):
			gait_mode = "gallop"
		elif spd >= float(CatConfig.MOVEMENT["trot_speed_threshold"]) or is_gallop:
			gait_mode = "trot"
		else:
			gait_mode = "walk"
	else:
		walk_blend = move_toward(walk_blend, 0.0, d * 5.0)
		speed_norm = move_toward(speed_norm, 0.0, d * 2.5)

func cycle_length_for(body_profile: Dictionary = {}) -> float:
	var tlen := clampf(float(body_profile.get("torso_len", 1.0)), 0.75, 1.35)
	return maxf(12.0, _active_cfg().stride_length * tlen * maxf(0.25, debug_cycle_mult))

## Unified single gait phase [0..1) shared by all 4 legs AND body/spine/head motion (Audit A-02 fix!)
func get_gait_phase(body_profile: Dictionary = {}) -> float:
	return fposmod(stride_dist / maxf(12.0, cycle_length_for(body_profile)), 1.0)

func eval_foot(idx: int, body_profile: Dictionary) -> Dictionary:
	assert(idx >= 0 and idx < 4, "Leg index must be [LH, LF, RH, RF].")
	var cfg := _active_cfg()
	var cycle_len: float = cycle_length_for(body_profile)
	var duty: float = clampf(cfg.stance_ratio, 0.12, 0.90)
	var lift_h: float = cfg.swing_height * debug_lift_mult

	var base_u := get_gait_phase(body_profile)
	var u := fposmod(base_u + cfg.get_phase(idx), 1.0)
	var is_gal := (gait_mode == "gallop")
	var is_front := (idx == 1 or idx == 3)
	var stance_span := maxf(duty * cycle_len, cycle_len * (0.28 if is_gal else 0.54))
	var half_stance := 0.5 * stance_span * debug_stride_mult
	# In authentic feline gallop, airborne swing sweeps dramatically wider than stance:
	# Forelegs reach forward (+10px) under the chin; hindlegs thrust powerfully back (-10px) then gather deeply under belly!
	var gal_reach_fwd := (half_stance + (9.5 if is_front else 6.5)) if is_gal else half_stance
	var gal_reach_back := (-half_stance - (6.0 if is_front else 10.5)) if is_gal else -half_stance
	var foot_dx := 0.0
	var lift := 0.0
	var swing_u := -1.0
	var stance_s := 0.0
	var toe_off_roll := 0.0

	if u < duty:
		stance_s = u / duty
		foot_dx = lerpf(half_stance, -half_stance, stance_s)
		if stance_s > 0.82:
			toe_off_roll = (stance_s - 0.82) / 0.18
			lift = toe_off_roll * (1.8 if is_gal else 1.1)
	else:
		swing_u = (u - duty) / maxf(0.01, 1.0 - duty)
		if is_gal:
			# Authentic feline gallop ballistic swing arc:
			# Early swing follows through backward/upward, mid-swing tucks high, late swing whips cleanly forward to touchdown!
			if swing_u < 0.24:
				var f_u := swing_u / 0.24
				foot_dx = lerpf(-half_stance, gal_reach_back, sin(f_u * PI * 0.5))
				lift = sin(f_u * PI * 0.5) * lift_h * (0.55 if is_front else 0.72)
			elif swing_u < 0.82:
				var m_u := (swing_u - 0.24) / 0.58
				var sm := m_u * m_u * (3.0 - 2.0 * m_u)
				foot_dx = lerpf(gal_reach_back, gal_reach_fwd, sm)
				lift = lerpf(lift_h * 0.65, lift_h, sin(m_u * PI))
			else:
				var l_u := (swing_u - 0.82) / 0.18
				foot_dx = lerpf(gal_reach_fwd, half_stance, l_u)
				lift = (1.0 - l_u) * lift_h * 0.52
		else:
			var carry := swing_u * swing_u * (3.0 - 2.0 * swing_u)
			foot_dx = lerpf(-half_stance, half_stance, carry)
			lift = sin(pow(swing_u, 0.82) * PI) * lift_h

	var rest_stagger: Array[float] = [2.4, -1.8, -2.4, 1.8]
	var blended_dx := lerpf(rest_stagger[idx], foot_dx, walk_blend)
	var blended_lift := lift * walk_blend
	var hip := hip_pos_for(idx, body_profile)
	var gy := ground_y_for(idx)
	return {
		"leg": LEG_NAMES[idx],
		"pos": Vector2(hip.x + blended_dx, gy - blended_lift),
		"is_stance": (swing_u < 0.0) or (walk_blend <= 0.15),
		"swing_u": swing_u if walk_blend > 0.15 else -1.0,
		"stance_s": stance_s,
		"toe_off_roll": toe_off_roll * walk_blend,
		"phase": u,
		"lift": blended_lift
	}

func get_stance_count(body_profile: Dictionary) -> int:
	var count := 0
	for i in range(4):
		if bool(eval_foot(i, body_profile)["is_stance"]):
			count += 1
	last_stance_count = count
	return count

## Body Motion Coupling (Spec Section 3.6 & Sprint 2 Gallop Flight Suspension):
## Outputs vertical_offset, pitch, spine_stretch, flight_factor, head_stabilization & tail_follow from single gait phase!
func compute_body_motion(body_profile: Dictionary, phys_vx: float) -> Dictionary:
	var ang := get_gait_phase(body_profile) * TAU
	var cfg := _active_cfg()
	var intensity := clampf(absf(phys_vx) / 180.0, 0.0, 1.0) * walk_blend
	var is_gal := (gait_mode == "gallop")
	var st_cnt := get_stance_count(body_profile)
	var flight_f := (1.0 if (is_gal and st_cnt == 0 and walk_blend > 0.4) else 0.0)
	var vert: float
	var pitch_v: float
	var stretch_v: float
	if is_gal:
		# Authentic rotary gallop spinal coupling driven by active GaitConfig:
		# Hind push-off -> nose-up & stretched extended flight -> forepaw catch -> nose-down & arched gathered flight!
		var ext_wave := sin(ang - 0.35)
		var pitch_wave := -cos(ang - 0.55)
		var flight_lift := flight_f * 5.2 * walk_blend
		vert = (-maxf(0.0, sin(ang * 2.0 - 0.4)) * clampf(absf(phys_vx) * 0.032, 3.2, 7.2) * walk_blend) - flight_lift
		pitch_v = pitch_wave * cfg.body_pitch * walk_blend
		stretch_v = ext_wave * cfg.spine_flex * walk_blend
	else:
		vert = -absf(sin(ang)) * cfg.body_bounce * walk_blend
		pitch_v = sin(ang) * cfg.body_pitch * walk_blend
		stretch_v = cos(ang) * cfg.spine_flex * walk_blend
	return {
		"vertical_offset": vert,
		"pitch": pitch_v,
		"spine_stretch": stretch_v,
		"flight_factor": flight_f,
		"stance_count": st_cnt,
		"head_stabilization": float(CatConfig.MOVEMENT["head_stability"]) * intensity,
		"tail_follow": float(CatConfig.ANIMATION["tail_inertia"])
	}

## Analytical 2-Bone IK delegating strictly to CatIKController fixed-length solver (ZERO bone stretch!)
static func solve_two_bone_ik(root: Vector2, target: Vector2, len1: float, len2: float, bend_dir: float) -> Vector2:
	return CatIKController.solve_two_bone_fixed(root, target, len1, len2, bend_dir, 0.98)[1]

## 3-Segment Digitigrade Feline Hindlimb delegating to fixed-bone-length CatIKController!
static func solve_hind_3seg_bio(
	hip: Vector2,
	foot: Vector2,
	stance_s: float,
	swing_u: float,
	is_far: bool,
	appearance: CatAppearanceConfig = null
) -> Array[Vector2]:
	var lens := appearance.get_hind_lengths() if appearance != null else Vector3(10.2, 12.2, 11.2)
	var reach := appearance.max_reach_ratio if appearance != null else 0.96
	return CatIKController.solve_hind_3seg_fixed(hip, foot, lens, stance_s, swing_u, is_far, reach)

static func solve_hind_3seg(hip: Vector2, foot: Vector2, is_far: bool) -> Array[Vector2]:
	return solve_hind_3seg_bio(hip, foot, 0.5, -1.0, is_far)

## 3-Segment Digitigrade Feline Forelimb delegating to fixed-bone-length CatIKController!
static func solve_front_3seg_bio(
	shoulder: Vector2,
	foot: Vector2,
	stance_s: float,
	swing_u: float,
	_is_far: bool,
	appearance: CatAppearanceConfig = null
) -> Array[Vector2]:
	var lens := appearance.get_fore_lengths() if appearance != null else Vector3(13.6, 13.8, 3.8)
	var reach := appearance.max_reach_ratio if appearance != null else 0.96
	return CatIKController.solve_front_3seg_fixed(shoulder, foot, lens, stance_s, swing_u, reach)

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

	# Keep playful tail target cleanly reachable & visible (never forcing front arm backwards through belly!)
	tail_chase_target = Vector2(
		clampf(actual_tail_tip.x, -16.0, 22.0),
		clampf(actual_tail_tip.y, -46.0, -14.0)
	)

	var track_k := 1.0 - exp(-dt * 5.2)
	var to_tail := tail_chase_target - head_pos
	var desired_ang := clampf(atan2(to_tail.y, absf(to_tail.x) + 18.0) * 0.28 - 0.14, -0.34, 0.20)
	tail_chase_head_angle = lerpf(tail_chase_head_angle, desired_ang, track_k)

	var desired_paw := Vector2(14.0, -4.0)
	match tail_chase_phase:
		"notice":
			desired_paw = Vector2(15.0, -4.0)
		"track":
			desired_paw = Vector2(18.0, -14.0)
		"reach":
			desired_paw = Vector2(clampf(tail_chase_target.x + 8.0, 8.0, 24.0), clampf(tail_chase_target.y + 4.0, -34.0, -12.0))
		"catch":
			desired_paw = Vector2(clampf(tail_chase_target.x + 4.0, 6.0, 22.0), clampf(tail_chase_target.y, -32.0, -10.0))
		"release":
			desired_paw = Vector2(16.0, -6.0)
	tail_chase_paw_pos = tail_chase_paw_pos.lerp(desired_paw, 1.0 - exp(-dt * 6.8))
	return {
		"phase": tail_chase_phase,
		"head_angle": tail_chase_head_angle,
		"paw_target": tail_chase_paw_pos,
		"tail_target": tail_chase_target
	}
