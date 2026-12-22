class_name EventRenderer2D
extends Node2D

## Renders all 7 Dynamic Desktop Events (Mouse Raid, Mystery Box, Moth, Zoomies, Thunderstorm, Stray Visitor, Focus Gift)
## plus interactive laser pointer dot.

var floor_y: float = 800.0
var world_size: Vector2 = Vector2(1440, 820)
var vfx: CatVFX = null
var _time: float = 0.0
var _rain_acc: float = 0.0

func _process(delta: float) -> void:
	_time += delta
	var ev: Dictionary = GameManager.active_event
	if not ev.is_empty() and str(ev.get("type", "")) == "thunderstorm" and vfx != null:
		_rain_acc += delta
		if _rain_acc >= 0.06:
			_rain_acc = 0.0
			vfx.spawn_ambient_rain(world_size.x, world_size.y)
	queue_redraw()

func get_event_hit_rect() -> Rect2:
	var ev: Dictionary = GameManager.active_event
	if ev.is_empty():
		return Rect2()
	var x := float(ev.get("x", 0.0))
	var y := floor_y - float(ev.get("y", 0.0))
	match str(ev.get("type", "")):
		"mouse_raid":
			return Rect2(Vector2(x - 32, y - 34), Vector2(64, 34))
		"mystery_box":
			return Rect2(Vector2(x - 36, y - 62), Vector2(72, 62))
		"moth_flutter":
			return Rect2(Vector2(x - 28, y - 28), Vector2(56, 56))
		"stray_visitor":
			return Rect2(Vector2(x - 42, y - 78), Vector2(84, 78))
		"focus_gift":
			return Rect2(Vector2(x - 32, y - 54), Vector2(64, 54))
	return Rect2()

func _draw() -> void:
	# Laser pointer dot
	if GameManager.laser_active:
		var lp := GameManager.laser_pos
		var pulse := 1.0 + sin(_time * 18.0) * 0.22
		draw_circle(lp, 11.0 * pulse, Color(1.0, 0.1, 0.1, 0.32))
		draw_circle(lp, 4.5, Color("#EF4444"))

	var ev: Dictionary = GameManager.active_event
	if ev.is_empty():
		return

	var etype := str(ev.get("type", ""))
	var x := float(ev.get("x", 0.0))
	var y := floor_y - float(ev.get("y", 0.0))
	var font := ThemeDB.fallback_font

	match etype:
		"mouse_raid":
			var dir := 1.0 if float(ev.get("vx", 1.0)) >= 0.0 else -1.0
			var hop := -absf(sin(_time * 20.0)) * 4.0
			var p := Vector2(x, y - 10.0 + hop)
			if bool(ev.get("player_assisted", false)):
				draw_arc(p, 24.0, 0, TAU, 20, Color("#FACC15"), 2.5, true)
			# Animated pink tail
			var tail_pts := PackedVector2Array([
				p + Vector2(-14 * dir, 2),
				p + Vector2(-24 * dir, -2 + sin(_time * 22.0) * 4.0),
				p + Vector2(-33 * dir, -6 - sin(_time * 22.0) * 4.0)
			])
			draw_polyline(tail_pts, Color("#F472B6"), 2.2, true)
			# Gray body + pink ear + nose
			var body := CatRig2D._ellipse_points(p, 16.0, 9.0, 16)
			draw_colored_polygon(body, Color("#94A3B8"))
			draw_polyline(body + PackedVector2Array([body[0]]), Color("#334155"), 1.6, true)
			draw_circle(p + Vector2(5 * dir, -8), 5.2, Color("#F9A8D4"))
			draw_circle(p + Vector2(10 * dir, -2), 1.8, Color.BLACK)
			draw_circle(p + Vector2(15 * dir, 0), 2.5, Color("#FB7185"))

		"mystery_box":
			var sway := sin(_time * 4.0) * 6.0 if float(ev.get("y", 0.0)) > 2.0 else 0.0
			var p := Vector2(x + sway, y)
			if float(ev.get("y", 0.0)) > 4.0:
				draw_arc(p + Vector2(0, -68), 26.0, PI, TAU, 18, Color("#FB7185"), 12.0, true)
				draw_line(p + Vector2(-22, -68), p + Vector2(-14, -44), Color.WHITE, 1.4)
				draw_line(p + Vector2(22, -68), p + Vector2(14, -44), Color.WHITE, 1.4)
			var box := Rect2(p + Vector2(-26, -44), Vector2(52, 42))
			draw_rect(box, Color("#D9A066"), true)
			draw_rect(Rect2(p.x - 5, box.position.y, 10, 42), Color("#EF4444"), true)
			draw_rect(Rect2(box.position.x, p.y - 27, 52, 8), Color("#EF4444"), true)
			draw_rect(box, Color("#78350F"), false, 2.0)
			draw_string(font, p + Vector2(-28, -50), "点击拆箱!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

		"moth_flutter":
			var flap := absf(sin(_time * 24.0)) * 10.0
			var p := Vector2(x, y)
			draw_circle(p, 20.0, Color(0.99, 0.88, 0.28, 0.28))
			draw_colored_polygon(CatRig2D._ellipse_points(p + Vector2(-9, 0), 9.0, 5.0 + flap * 0.45, 12), Color("#FEF08A"))
			draw_colored_polygon(CatRig2D._ellipse_points(p + Vector2(9, 0), 9.0, 5.0 + flap * 0.45, 12), Color("#FEF08A"))
			draw_colored_polygon(CatRig2D._ellipse_points(p, 3.0, 7.0, 10), Color("#78350F"))

		"thunderstorm":
			var flash := float(ev.get("flash_alpha", 0.0))
			if flash > 0.01:
				draw_rect(Rect2(Vector2.ZERO, world_size), Color(0.85, 0.92, 1.0, flash), true)

		"stray_visitor":
			var skin := SkinSpec.find_skin(str(ev.get("skin_id", "snow_pearl")), [])
			var coat := Color(str(skin["coat"]["base_color"]))
			var outline := Color(str(skin["coat"]["outline_color"]))
			var bob := absf(sin(_time * 5.0)) * 2.5
			var p := Vector2(x, y - 22.0 - bob)
			# Cute stray silhouette
			var body := CatRig2D._ellipse_points(p, 22.0, 15.0, 18)
			draw_colored_polygon(body, coat)
			draw_polyline(body + PackedVector2Array([body[0]]), outline, 2.0, true)
			var head := CatRig2D._ellipse_points(p + Vector2(14, -18), 16.0, 14.0, 16)
			draw_colored_polygon(head, coat)
			draw_polyline(head + PackedVector2Array([head[0]]), outline, 2.0, true)
			draw_circle(p + Vector2(10, -19), 2.5, Color.BLACK)
			draw_circle(p + Vector2(20, -19), 2.5, Color.BLACK)
			# Visitor bond tag above head
			var sid := str(ev.get("stray_id", ""))
			var bond := int(GameManager.save_data["stray_bonds"].get(sid, 0))
			var label := "🐾 %s (%d%%) 点我投喂" % [str(ev.get("stray_name", "流浪猫")), bond]
			var sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
			var rect := Rect2(p + Vector2(-sz.x * 0.5 - 8, -60), sz + Vector2(16, 10))
			draw_rect(rect, Color(1, 0.94, 0.97, 0.95), true)
			draw_rect(rect, Color("#EC4899"), false, 1.5)
			draw_string(font, rect.position + Vector2(8, sz.y + 2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#831843"))

		"focus_gift":
			var float_y := sin(_time * 4.0) * 5.0
			var p := Vector2(x, y - 24.0 + float_y)
			draw_circle(p, 28.0, Color(0.2, 0.85, 0.6, 0.25))
			var rect := Rect2(p + Vector2(-18, -16), Vector2(36, 32))
			draw_rect(rect, Color("#34D399"), true)
			draw_rect(Rect2(p.x - 4, rect.position.y, 8, 32), Color("#FEF08A"), true)
			draw_rect(rect, Color("#065F46"), false, 2.0)
			draw_string(font, p + Vector2(-28, -24), "🎁 专注礼物!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
