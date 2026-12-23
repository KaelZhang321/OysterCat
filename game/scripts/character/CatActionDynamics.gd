class_name CatActionDynamics
extends RefCounted

## Module 3: Full-Action Anticipation -> Launch -> Absorb -> Settle Micro-Rhythm Controller
## Gives every athletic feline action genuine physical weight & timing:
##   1. 5-Stage Jump Arc: crouch_anticipate -> launch -> apex -> absorb_prepare -> settle
##   2. Start-Walk Anticipation: brief head-forward / weight-shift lead when accelerating from rest
##   3. Hard Braking Inertia: foreleg brace, rump tuck & forward tail kick when decelerating from brisk speed
##   4. Pounce Miss Cover-Up: forepaw skid-stop followed by sheepish paw-lick recovery during miss_embarrassed

var jump_stage: String = "grounded" # grounded | crouch_anticipate | launch | apex | absorb_prepare | settle
var crouch_depth: float = 0.0       # 0..1 pre-jump / pounce crouch compression
var start_lean: float = 0.0         # 0..1 start-walk forward anticipation lean
var brake_lean: float = 0.0         # 0..1 hard-braking counter-lean
var settle_timer: float = 0.0
var last_landing_impact_vy: float = 0.0
var miss_skid_amount: float = 0.0
var miss_cover_lick: bool = false

var _was_airborne: bool = false
var _peak_down_vy: float = 0.0
var _prev_speed: float = 0.0
var _miss_elapsed: float = 0.0

func reset() -> void:
	jump_stage = "grounded"
	crouch_depth = 0.0
	start_lean = 0.0
	brake_lean = 0.0
	settle_timer = 0.0
	last_landing_impact_vy = 0.0
	miss_skid_amount = 0.0
	miss_cover_lick = false
	_was_airborne = false
	_peak_down_vy = 0.0
	_prev_speed = 0.0
	_miss_elapsed = 0.0

## Steps micro-rhythm physics state and returns a frame Dictionary consumed by CatRig2D & CatBodySkinMesh.
func step(
	dt: float,
	visual_pose: String,
	is_airborne: bool,
	phys_vx: float,
	phys_vy: float,
	cat_snapshot: Dictionary
) -> Dictionary:
	var cdt := minf(dt, 0.05)
	var speed := absf(phys_vx)
	var just_landed := false
	var landing_impact := 0.0
	var trigger_brake_tail := false

	# 1. 5-Stage Jump Anticipation -> Launch -> Apex -> Absorb -> Settle state tracking
	var crouch_t := float(cat_snapshot.get("jump_crouch_timer", 0.0))
	if is_airborne:
		settle_timer = 0.0
		_peak_down_vy = maxf(_peak_down_vy, maxf(0.0, -phys_vy))
		if phys_vy > 55.0:
			jump_stage = "launch"
		elif phys_vy < -55.0:
			jump_stage = "absorb_prepare"
		else:
			jump_stage = "apex"
	else:
		if _was_airborne:
			just_landed = true
			landing_impact = maxf(_peak_down_vy, float(cat_snapshot.get("landing_impact_vy", 180.0)))
			last_landing_impact_vy = landing_impact
			settle_timer = 0.28
			jump_stage = "settle"
			_peak_down_vy = 0.0
		elif settle_timer > 0.0:
			settle_timer = maxf(0.0, settle_timer - cdt)
			jump_stage = "settle" if settle_timer > 0.0 else "grounded"
		elif crouch_t > 0.0 or visual_pose == "pounce_prep":
			jump_stage = "crouch_anticipate"
		else:
			jump_stage = "grounded"

	_was_airborne = is_airborne

	var tgt_crouch := 0.0
	if jump_stage == "crouch_anticipate":
		tgt_crouch = 0.85 if visual_pose == "pounce_prep" else clampf(1.0 - crouch_t / 0.16, 0.35, 1.0)
	crouch_depth = lerpf(crouch_depth, tgt_crouch, clampf(cdt * 16.0, 0.0, 1.0))

	# 2. Walk Start Anticipation (brief forward head-lead & weight shift when moving off from standstill)
	if not is_airborne and _prev_speed < 8.0 and speed >= 14.0:
		start_lean = 1.0
	start_lean = maxf(0.0, start_lean - cdt * 5.8)

	# 3. Hard Braking Inertia (when decelerating sharply from trot/gallop speed)
	var speed_drop := _prev_speed - speed
	if not is_airborne and _prev_speed > 75.0 and speed_drop > 32.0:
		brake_lean = clampf(maxf(brake_lean, speed_drop / 120.0), 0.0, 1.0)
		trigger_brake_tail = true
	brake_lean = maxf(0.0, brake_lean - cdt * 4.2)
	_prev_speed = speed

	# 4. Pounce-Miss Skid & Embarrassed Paw-Lick Cover-Up
	if visual_pose == "miss_embarrassed":
		_miss_elapsed += cdt
		miss_skid_amount = maxf(0.0, 1.0 - _miss_elapsed / 0.42)
		miss_cover_lick = _miss_elapsed >= 0.48 and _miss_elapsed <= 1.55
	else:
		_miss_elapsed = 0.0
		miss_skid_amount = 0.0
		miss_cover_lick = false

	return {
		"jump_stage": jump_stage,
		"crouch_depth": crouch_depth,
		"start_lean": start_lean,
		"brake_lean": brake_lean,
		"just_landed": just_landed,
		"landing_impact": landing_impact,
		"settle_progress": 1.0 - clampf(settle_timer / 0.28, 0.0, 1.0) if settle_timer > 0.0 else 1.0,
		"trigger_brake_tail": trigger_brake_tail,
		"miss_skid_amount": miss_skid_amount,
		"miss_cover_lick": miss_cover_lick
	}
