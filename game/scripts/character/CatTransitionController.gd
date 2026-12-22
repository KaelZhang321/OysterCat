class_name CatTransitionController
extends RefCounted

## Smooth Pose & Polygon Morph Transition Controller (Spec Sections 4 & 8.2)
## Eliminates 1-frame torso silhouette snaps by resampling closed torso polygons to a uniform
## vertex ring and interpolating smoothly with easeInOut whenever the cat changes posture
## (e.g., walk -> sit -> side_lie -> belly_up -> sleep).

var from_poly: PackedVector2Array = PackedVector2Array()
var target_poly: PackedVector2Array = PackedVector2Array()
var current_poly: PackedVector2Array = PackedVector2Array()
var progress: float = 1.0
var duration: float = 0.32
var from_pose: String = ""
var to_pose: String = ""

static func ease_in_out(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return (2.0 * c * c) if c < 0.5 else (1.0 - pow(-2.0 * c + 2.0, 2.0) * 0.5)

## Resamples any closed polygon into exactly `count` uniformly spaced perimeter points
## anchored consistently starting from the top-most centroid direction so morphing never twists!
static func resample_closed(poly: PackedVector2Array, count: int) -> PackedVector2Array:
	var n := poly.size()
	if n < 3 or count < 3:
		return poly
	var centroid := Vector2.ZERO
	for p in poly:
		centroid += p
	centroid /= float(n)

	# Align start index to the vertex closest to straight UP (-PI/2) from centroid to prevent twist during morph
	var start_idx := 0
	var best_score := -INF
	for i in range(n):
		var d := (poly[i] - centroid).normalized()
		var score := -d.y - absf(d.x) * 0.25 # Prefer top-center
		if score > best_score:
			best_score = score
			start_idx = i

	var ordered := PackedVector2Array()
	ordered.resize(n)
	for i in range(n):
		ordered[i] = poly[(start_idx + i) % n]

	var cum := PackedFloat32Array()
	cum.resize(n + 1)
	cum[0] = 0.0
	for i in range(n):
		cum[i + 1] = cum[i] + ordered[i].distance_to(ordered[(i + 1) % n])
	var total_len := maxf(0.001, cum[n])

	var out := PackedVector2Array()
	out.resize(count)
	var seg := 0
	for k in range(count):
		var target_d := total_len * (float(k) / float(count))
		while seg < n - 1 and cum[seg + 1] < target_d:
			seg += 1
		var seg_len := maxf(0.0001, cum[seg + 1] - cum[seg])
		var local_t := clampf((target_d - cum[seg]) / seg_len, 0.0, 1.0)
		out[k] = ordered[seg].lerp(ordered[(seg + 1) % n], local_t)
	return out

func set_target_polygon(raw_poly: PackedVector2Array, pose_name: String, instant: bool = false) -> PackedVector2Array:
	var count: int = int(CatConfig.ANIMATION["polygon_morph_points"])
	var resampled := resample_closed(raw_poly, count)
	if instant or current_poly.size() != count or pose_name == to_pose:
		from_poly = resampled
		target_poly = resampled
		current_poly = resampled
		from_pose = pose_name
		to_pose = pose_name
		progress = 1.0
		return current_poly

	from_poly = current_poly.duplicate()
	target_poly = resampled
	from_pose = to_pose
	to_pose = pose_name
	duration = maxf(0.12, CatConfig.transition_duration_for(pose_name))
	progress = 0.0
	return current_poly

func step(dt: float) -> PackedVector2Array:
	if progress >= 1.0 or current_poly.size() != target_poly.size() or from_poly.size() != target_poly.size():
		return current_poly
	progress = minf(1.0, progress + dt / maxf(0.05, duration))
	var w := ease_in_out(progress)
	for i in range(current_poly.size()):
		current_poly[i] = from_poly[i].lerp(target_poly[i], w)
	return current_poly

func is_transitioning() -> bool:
	return progress < 0.999
