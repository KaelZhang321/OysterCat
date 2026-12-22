class_name PlayTools2D
extends Node2D

## Direct Desktop Play Tools (PRD v2.0 F2):
## 1. Physical 5-segment Verlet String Feather Teaser Wand (羽毛逗猫棒)
## 2. Parabolic Bouncy Thrown Fish Treats (桌面随手抛小鱼干)

var floor_y: float = 800.0
var wand_active: bool = false
var brush_active: bool = false
var brush_pressing: bool = false
var wand_handle: Vector2 = Vector2.ZERO
var _prev_handle: Vector2 = Vector2.ZERO
var _brush_tilt: float = 0.0

var _rope_pts: PackedVector2Array = PackedVector2Array()
var _rope_prev: PackedVector2Array = PackedVector2Array()
var _seg_len: float = 16.0
var _bat_cooldown: float = 0.0

func _ready() -> void:
	_rope_pts.resize(5)
	_rope_prev.resize(5)
	for i in range(5):
		_rope_pts[i] = Vector2(300, 300 + i * _seg_len)
		_rope_prev[i] = _rope_pts[i]

func get_feather_tip() -> Vector2:
	return _rope_pts[_rope_pts.size() - 1]

func apply_cat_bat_impulse(dir_x: float) -> void:
	if _bat_cooldown > 0.0:
		return
	_bat_cooldown = 0.55
	var last := _rope_pts.size() - 1
	_rope_prev[last] -= Vector2(dir_x * 16.0, -14.0)

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_bat_cooldown = maxf(0.0, _bat_cooldown - dt)
	var handle_vel := (wand_handle - _prev_handle) / maxf(0.001, dt)
	_prev_handle = wand_handle
	_brush_tilt = lerpf(_brush_tilt, clampf(handle_vel.x * 0.0008, -0.45, 0.45), clampf(dt * 14.0, 0.0, 1.0))

	if wand_active:
		# Stick tip sits slightly below-left of mouse cursor
		var stick_tip := wand_handle + Vector2(-38.0, 26.0)
		_rope_pts[0] = stick_tip
		_rope_prev[0] = stick_tip

		# Verlet integration with gentle gravity & air drag
		for i in range(1, _rope_pts.size()):
			var cur := _rope_pts[i]
			var vel := (cur - _rope_prev[i]) * 0.94
			_rope_prev[i] = cur
			_rope_pts[i] = cur + vel + Vector2(0.0, 620.0 * dt * dt)

		# Distance constraints (4 relaxation iterations)
		for _iter in range(4):
			_rope_pts[0] = stick_tip
			for i in range(1, _rope_pts.size()):
				var diff := _rope_pts[i] - _rope_pts[i - 1]
				var dist := maxf(0.001, diff.length())
				var err := (dist - _seg_len) / dist
				if i == 1:
					_rope_pts[i] -= diff * err
				else:
					_rope_pts[i - 1] += diff * err * 0.45
					_rope_pts[i] -= diff * err * 0.55
				_rope_pts[i].y = minf(_rope_pts[i].y, floor_y - 8.0)

	# Update parabolic thrown fish treats
	var treats: Array = GameManager.thrown_treats
	for i in range(treats.size() - 1, -1, -1):
		var tr: Dictionary = treats[i]
		tr["life"] = float(tr["life"]) - dt
		if float(tr["life"]) <= 0.0:
			treats.remove_at(i)
			continue
		var y_from_floor := float(tr["y"])
		var vy := float(tr["vy"])
		var vx := float(tr["vx"])
		if y_from_floor > 0.0 or vy > 0.0:
			vy -= 760.0 * dt
			y_from_floor += vy * dt
			tr["x"] = clampf(float(tr["x"]) + vx * dt, 45.0, GameManager.world_width - 45.0)
			if y_from_floor <= 0.0:
				y_from_floor = 0.0
				if absf(vy) > 95.0:
					vy = -vy * 0.42
					vx *= 0.65
				else:
					vy = 0.0
					vx = 0.0
			tr["y"] = y_from_floor
			tr["vy"] = vy
			tr["vx"] = vx

	# Update bouncy rubber balls (inspired by vscode-pets!)
	var balls: Array = GameManager.bouncy_balls
	for i in range(balls.size() - 1, -1, -1):
		var b: Dictionary = balls[i]
		b["life"] = float(b["life"]) - dt
		if float(b["life"]) <= 0.0:
			balls.remove_at(i)
			continue
		var by := float(b["y"])
		var bvy := float(b["vy"]) - 820.0 * dt
		var bvx := float(b["vx"]) * (1.0 - 0.18 * dt)
		var bx := float(b["x"]) + bvx * dt
		by += bvy * dt
		if by <= 0.0:
			by = 0.0
			if absf(bvy) > 75.0:
				bvy = -bvy * 0.72
			else:
				bvy = 0.0
				bvx *= 0.92
		if bx < 24.0:
			bx = 24.0
			bvx = absf(bvx) * 0.8
		elif bx > GameManager.world_width - 24.0:
			bx = GameManager.world_width - 24.0
			bvx = -absf(bvx) * 0.8
		b["x"] = bx
		b["y"] = by
		b["vx"] = bvx
		b["vy"] = bvy
		b["rot"] = float(b.get("rot", 0.0)) + bvx * dt * 0.06

	queue_redraw()

func _draw() -> void:
	# 1. Draw thrown crunchy fish treats on desktop
	for tr in GameManager.thrown_treats:
		var pos := Vector2(float(tr["x"]), floor_y - float(tr["y"]) - 7.0)
		draw_circle(Vector2(pos.x, floor_y - 2.0), 8.0, Color(0, 0, 0, 0.16))
		# Cute golden mini-fish treat silhouette
		var body := CatRig2D._ellipse_points(pos, 9.5, 5.2, 12)
		draw_colored_polygon(body, Color("#F59E0B"))
		draw_colored_polygon(PackedVector2Array([pos + Vector2(-8, 0), pos + Vector2(-14, -5), pos + Vector2(-14, 5)]), Color("#D97706"))
		draw_polyline(body + PackedVector2Array([body[0]]), Color("#78350F"), 1.4, true)
		draw_circle(pos + Vector2(4.5, -1.2), 1.3, Color("#451A03"))

	# 1b. Draw Bouncy Rubber Balls (vscode-pets tribute!)
	for b in GameManager.bouncy_balls:
		var bpos := Vector2(float(b["x"]), floor_y - float(b["y"]) - 10.0)
		var bsc := clampf(1.0 - float(b["y"]) / 300.0, 0.35, 1.0)
		draw_circle(Vector2(bpos.x, floor_y - 2.0), 8.5 * bsc, Color(0, 0, 0, 0.16 * bsc))
		draw_circle(bpos, 10.5, Color("#A3E635"))
		draw_arc(bpos, 10.5, 0, TAU, 16, Color("#365314"), 1.8, true)
		var rot := float(b.get("rot", 0.0))
		draw_arc(bpos, 6.2, rot, rot + PI * 0.8, 10, Color.WHITE, 1.8, true)
		draw_arc(bpos, 6.2, rot + PI, rot + PI * 1.8, 10, Color.WHITE, 1.8, true)

	# 3. Draw Wooden Grooming Brush (PRD v2.0 F2 #3!)
	if brush_active:
		var bp := wand_handle
		var dir := Vector2(cos(_brush_tilt - 0.35), sin(_brush_tilt - 0.35))
		var perp := Vector2(-dir.y, dir.x)
		var head_c := bp - dir * 10.0
		var handle_end := bp + dir * 22.0
		draw_line(head_c, handle_end, Color("#B48A64"), 6.5, true)
		draw_line(head_c, handle_end, Color("#6D4C41"), 1.6, true)
		var oval := CatRig2D._ellipse_points(head_c, 13.0, 9.0, 16)
		draw_colored_polygon(oval, Color("#E3B78A"))
		draw_polyline(oval + PackedVector2Array([oval[0]]), Color("#6D4C41"), 1.8, true)
		# Soft grooming bristles
		for bi in range(-2, 3):
			var b0 := head_c + perp * (bi * 3.2) + Vector2(0, 6)
			draw_line(b0, b0 + Vector2(0, 5.5 if brush_pressing else 4.0), Color("#F8FAFC"), 1.5, true)

	# 2. Draw Feather Teaser Wand
	if not wand_active:
		return
	var stick_tip := _rope_pts[0]
	var stick_base := wand_handle + Vector2(22.0, -16.0)
	draw_line(stick_base, stick_tip, Color("#8D6E63"), 3.8, true)
	draw_line(stick_base, stick_tip, Color("#D7B899"), 1.6, true)

	# Rope string
	draw_polyline(_rope_pts, Color(0.96, 0.94, 0.90, 0.88), 1.6, true)

	# Bell + 3 vibrant feathers at tip
	var tip := _rope_pts[_rope_pts.size() - 1]
	var prev := _rope_pts[_rope_pts.size() - 2]
	var dir := (tip - prev).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.DOWN
	var ang := dir.angle()

	draw_circle(tip, 4.2, Color("#FACC15"))
	draw_arc(tip, 4.2, 0, TAU, 12, Color("#A16207"), 1.2, true)

	var feather_specs := [
		[-0.45, Color("#FB7185"), 18.0],
		[0.0, Color("#38BDF8"), 22.0],
		[0.45, Color("#FDE047"), 17.0]
	]
	for fs in feather_specs:
		var a: float = ang + float(fs[0])
		var col: Color = fs[1]
		var flen: float = float(fs[2])
		var fdir := Vector2(cos(a), sin(a))
		var perp := Vector2(-fdir.y, fdir.x)
		var fpts := PackedVector2Array([
			tip + fdir * 3.0,
			tip + fdir * (flen * 0.55) + perp * 4.5,
			tip + fdir * flen,
			tip + fdir * (flen * 0.55) - perp * 4.5
		])
		draw_colored_polygon(fpts, col)
		draw_line(tip + fdir * 3.0, tip + fdir * (flen * 0.88), col.lightened(0.35), 1.1, true)
