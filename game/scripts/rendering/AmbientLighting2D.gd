class_name AmbientLighting2D
extends Node2D

## v3.0 Subtle Atmospheric Floor Sunspot (Zero Sharp Mid-Air Polygons!)
## Draws a softly feathered multi-ring warm floor sunspot flush along the Dock edge
## where cats naturally love to curl up, without obstructing workspace windows.

var world_size: Vector2 = Vector2(1440, 820)
var floor_y: float = 819.0
var time_override: String = "auto" # "auto", "morning", "afternoon", "sunset", "night"
var _time: float = 0.0
var _motes: Array[Dictionary] = []

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for _i in range(10):
		_motes.append({
			"t": rng.randf(),
			"offset": rng.randf_range(-62.0, 62.0),
			"speed": rng.randf_range(0.04, 0.09),
			"size": rng.randf_range(1.2, 2.2),
			"phase": rng.randf_range(0.0, TAU)
		})

func current_period() -> String:
	if time_override != "auto":
		return time_override
	var h := int(Time.get_datetime_dict_from_system().get("hour", 14))
	if h >= 6 and h < 11:
		return "morning"
	elif h >= 11 and h < 18:
		return "afternoon"
	elif h >= 18 and h < 21:
		return "sunset"
	return "night"

## Returns the X coordinate of the cozy floor sunspot so cats can seek it for napping!
func get_sunspot_x() -> float:
	var p := current_period()
	if p == "morning":
		return world_size.x * 0.28
	elif p == "afternoon":
		return world_size.x * 0.62
	elif p == "sunset":
		return world_size.x * 0.78
	return -1.0

func _process(delta: float) -> void:
	_time += delta
	for m in _motes:
		m["t"] = fmod(float(m["t"]) + float(m["speed"]) * delta, 1.0)
	queue_redraw()

func _draw() -> void:
	var period := current_period()
	var spot_x := get_sunspot_x()
	var breathe := 1.0 + sin(_time * 1.1) * 0.04

	if spot_x > 0.0:
		var base_col := Color(1.0, 0.94, 0.74)
		if period == "morning":
			base_col = Color(1.0, 0.91, 0.70)
		elif period == "sunset":
			base_col = Color(1.0, 0.72, 0.46)

		# Soft multi-ring feathered floor glow flush on the Dock surface (ZERO sharp mid-air beam polygon!)
		var rings := [
			[108.0, 12.0, 0.035],
			[84.0, 9.5, 0.055],
			[58.0, 7.0, 0.075],
			[34.0, 4.5, 0.095]
		]
		for rcfg in rings:
			var rx := float(rcfg[0]) * breathe
			var ry := float(rcfg[1]) * breathe
			var a := float(rcfg[2])
			draw_colored_polygon(
				CatRig2D._ellipse_points(Vector2(spot_x, floor_y - 3.0), rx, ry, 24),
				Color(base_col.r, base_col.g, base_col.b, a)
			)

		# Tiny delicate floating golden motes rising gently right above the sunspot puddle
		for m in _motes:
			var t := float(m["t"])
			var cx := spot_x + float(m["offset"]) + sin(_time * 1.3 + float(m["phase"])) * 7.0
			var cy := lerpf(floor_y - 8.0, floor_y - 95.0, t)
			var alpha := sin(t * PI) * 0.32
			draw_circle(Vector2(cx, cy), float(m["size"]), Color(1.0, 0.96, 0.84, alpha))
	else:
		# Nighttime subtle tranquil moonlit puddle flush on Dock
		var moon_x := world_size.x * 0.74
		for rcfg in [[86.0, 9.5, 0.035], [52.0, 6.2, 0.055]]:
			draw_colored_polygon(
				CatRig2D._ellipse_points(Vector2(moon_x, floor_y - 3.0), float(rcfg[0]) * breathe, float(rcfg[1]) * breathe, 20),
				Color(0.58, 0.74, 1.0, float(rcfg[2]))
			)
