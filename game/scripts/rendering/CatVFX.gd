class_name CatVFX
extends Node2D

## Ultra-lightweight 2D Particle Pool (hearts, sparkles, dust puffs, Zzz, sweat drops, sakura petals, rain).

var _particles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()

func spawn_floating_text(world_pos: Vector2, text: String, color_hex: String = "#FDE047") -> void:
	_particles.append({
		"kind": "float_text",
		"pos": world_pos,
		"vel": Vector2(0.0, -34.0),
		"life": 1.35,
		"max_life": 1.35,
		"size": 13.0,
		"text": text,
		"color": Color(color_hex)
	})

func spawn_burst(world_pos: Vector2, kind: String) -> void:
	match kind:
		"heart":
			for i in range(5):
				_particles.append({
					"kind": "heart",
					"pos": world_pos + Vector2(_rng.randf_range(-18, 18), _rng.randf_range(-56, -34)),
					"vel": Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-62, -36)),
					"life": 1.15,
					"max_life": 1.15,
					"size": _rng.randf_range(5.0, 7.5),
					"color": Color("#FB7185")
				})
		"sparkle":
			for i in range(10):
				var ang := _rng.randf_range(0.0, TAU)
				var spd := _rng.randf_range(40.0, 110.0)
				_particles.append({
					"kind": "sparkle",
					"pos": world_pos + Vector2(0, -34),
					"vel": Vector2(cos(ang) * spd, sin(ang) * spd - 20.0),
					"life": 0.9,
					"max_life": 0.9,
					"size": _rng.randf_range(4.0, 7.0),
					"color": Color("#FDE047") if i % 2 == 0 else Color("#38BDF8")
				})
		"dust":
			for i in range(6):
				_particles.append({
					"kind": "dust",
					"pos": world_pos + Vector2(_rng.randf_range(-16, 16), -4),
					"vel": Vector2(_rng.randf_range(-42, 42), _rng.randf_range(-24, -8)),
					"life": 0.55,
					"max_life": 0.55,
					"size": _rng.randf_range(4.5, 8.0),
					"color": Color(0.95, 0.95, 0.95, 0.7)
				})
		"sweat":
			_particles.append({
				"kind": "sweat",
				"pos": world_pos + Vector2(18, -56),
				"vel": Vector2(8, 22),
				"life": 0.95,
				"max_life": 0.95,
				"size": 6.0,
				"color": Color("#38BDF8")
			})
		"zzz":
			_particles.append({
				"kind": "zzz",
				"pos": world_pos + Vector2(14, -44),
				"vel": Vector2(12, -26),
				"life": 1.6,
				"max_life": 1.6,
				"size": 12.0,
				"color": Color.WHITE
			})
		"scratch_spark":
			for i in range(4):
				_particles.append({
					"kind": "crumb",
					"pos": world_pos + Vector2(28, _rng.randf_range(-62, -44)),
					"vel": Vector2(_rng.randf_range(-35, 18), _rng.randf_range(-42, 16)),
					"life": 0.45,
					"max_life": 0.45,
					"size": _rng.randf_range(2.2, 3.6),
					"color": Color("#FDE68A")
				})
		"crumb":
			for i in range(3):
				_particles.append({
					"kind": "crumb",
					"pos": world_pos + Vector2(28, -14),
					"vel": Vector2(_rng.randf_range(-24, 24), _rng.randf_range(-52, -22)),
					"life": 0.42,
					"max_life": 0.42,
					"size": _rng.randf_range(2.0, 3.0),
					"color": Color("#B46B35")
				})
		"water_drop":
			for i in range(3):
				_particles.append({
					"kind": "crumb",
					"pos": world_pos + Vector2(26, -18),
					"vel": Vector2(_rng.randf_range(-22, 22), _rng.randf_range(-60, -28)),
					"life": 0.48,
					"max_life": 0.48,
					"size": _rng.randf_range(2.2, 3.4),
					"color": Color("#38BDF8")
				})

func spawn_ambient_rain(world_width: float, world_height: float) -> void:
	for i in range(3):
		_particles.append({
			"kind": "rain",
			"pos": Vector2(_rng.randf_range(0.0, world_width), _rng.randf_range(0.0, world_height * 0.4)),
			"vel": Vector2(-95.0, 520.0),
			"life": 0.75,
			"max_life": 0.75,
			"size": 14.0,
			"color": Color(0.75, 0.88, 1.0, 0.45)
		})

func spawn_sakura_petal(origin: Vector2) -> void:
	_particles.append({
		"kind": "petal",
		"pos": origin + Vector2(_rng.randf_range(-34, 34), _rng.randf_range(-115, -75)),
		"vel": Vector2(_rng.randf_range(-24, 14), _rng.randf_range(18, 36)),
		"life": 2.4,
		"max_life": 2.4,
		"size": 4.2,
		"color": Color("#F9A8D4")
	})

func _process(delta: float) -> void:
	if _particles.is_empty():
		return
	for i in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		p["life"] = float(p["life"]) - delta
		if float(p["life"]) <= 0.0:
			_particles.remove_at(i)
			continue
		var pos: Vector2 = p["pos"]
		var vel: Vector2 = p["vel"]
		if str(p["kind"]) == "petal":
			vel.x += sin(float(p["life"]) * 5.0) * 18.0 * delta
		elif str(p["kind"]) == "crumb":
			vel.y += 220.0 * delta
		p["pos"] = pos + vel * delta
		p["vel"] = vel
	queue_redraw()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	for p in _particles:
		var alpha := clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var c: Color = p["color"]
		c.a *= alpha
		var pos: Vector2 = p["pos"]
		var sz: float = float(p["size"])
		match str(p["kind"]):
			"heart":
				draw_circle(pos + Vector2(-sz * 0.35, -sz * 0.2), sz * 0.45, c)
				draw_circle(pos + Vector2(sz * 0.35, -sz * 0.2), sz * 0.45, c)
				draw_colored_polygon(PackedVector2Array([pos + Vector2(-sz * 0.78, 0), pos + Vector2(sz * 0.78, 0), pos + Vector2(0, sz * 0.95)]), c)
			"sparkle":
				draw_line(pos + Vector2(-sz, 0), pos + Vector2(sz, 0), c, 2.0, true)
				draw_line(pos + Vector2(0, -sz), pos + Vector2(0, sz), c, 2.0, true)
			"dust":
				draw_circle(pos, sz * (1.25 - alpha * 0.35), c)
			"sweat":
				draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -sz), pos + Vector2(-sz * 0.55, 2), pos + Vector2(sz * 0.55, 2)]), c)
				draw_circle(pos + Vector2(0, 2), sz * 0.55, c)
			"zzz":
				draw_string(font, pos, "Z", HORIZONTAL_ALIGNMENT_CENTER, -1, int(sz), c)
			"rain":
				draw_line(pos, pos + Vector2(-4.0, sz), c, 1.4, true)
			"petal":
				draw_circle(pos, sz, c)
			"crumb":
				draw_circle(pos, sz, c)
			"float_text":
				var txt := str(p.get("text", ""))
				draw_string(font, pos + Vector2(1, 1), txt, HORIZONTAL_ALIGNMENT_CENTER, -1, int(sz), Color(0, 0, 0, c.a * 0.85))
				draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, -1, int(sz), c)
