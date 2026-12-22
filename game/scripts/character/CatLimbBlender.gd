class_name CatLimbBlender
extends RefCounted

## Unity 2D IK-Style Per-Leg IK/FK Weight & Pose Blender (v7.0 Phase 7.2)
## Eliminates 1-frame limb jumps when transitioning between Walk/Run (IK) and Sit/Sprawl/Stretch/Climb (FK)
## by maintaining uniform 4-point chains [root, mid1, mid2, paw] per leg and smoothly easing them!

var _prev_chains: Array = [[], [], [], []]
var _curr_chains: Array = [[], [], [], []]
var _active_pose: String = ""
var progress: float = 1.0
var duration: float = 0.30

static func promote_3pt_to_4pt(a: Vector2, b: Vector2, c: Vector2) -> Array[Vector2]:
	return [a, a.lerp(b, 0.55), b, c]

func notify_pose_change(new_pose: String, custom_dur: float = -1.0) -> void:
	if new_pose == _active_pose:
		return
	if not _active_pose.is_empty():
		for i in range(4):
			if (_curr_chains[i] as Array).size() == 4:
				_prev_chains[i] = (_curr_chains[i] as Array).duplicate()
		duration = custom_dur if custom_dur > 0.0 else maxf(0.14, CatConfig.transition_duration_for(new_pose) * 0.85)
		progress = 0.0
	_active_pose = new_pose

func step(dt: float) -> void:
	if progress < 1.0:
		progress = minf(1.0, progress + dt / maxf(0.05, duration))

## Blends a target 4-point chain for leg `idx` against its pre-transition chain using easeInOut weight!
func blend_chain(idx: int, target_4pt: Array[Vector2]) -> Array[Vector2]:
	if target_4pt.size() != 4:
		return target_4pt
	var prev: Array = _prev_chains[idx]
	if progress >= 0.999 or prev.size() != 4:
		_curr_chains[idx] = target_4pt.duplicate()
		return target_4pt

	var w := CatTransitionController.ease_in_out(progress)
	var out: Array[Vector2] = [
		(prev[0] as Vector2).lerp(target_4pt[0], w),
		(prev[1] as Vector2).lerp(target_4pt[1], w),
		(prev[2] as Vector2).lerp(target_4pt[2], w),
		(prev[3] as Vector2).lerp(target_4pt[3], w)
	]
	_curr_chains[idx] = out
	return out

func get_chain(idx: int) -> Array:
	return _curr_chains[idx]

func is_blending() -> bool:
	return progress < 0.999
