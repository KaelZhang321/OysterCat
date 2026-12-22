class_name FurnitureRenderer2D
extends Node2D

## v0.5.0 Storybook Hand-Illustrated Furniture Renderer (All 20 Items)
## Unified warm cocoa ink (#4A3528), rounded bevels, soft top highlights, wood grain,
## animated fish-tank goldfish + bubbles, gliding robot vacuum, and swaying sakura canopy.

const INK := Color("#4A3528")

var floor_y: float = 800.0
var _time: float = 0.0
var _sakura_timer: float = 0.0
var vfx: CatVFX = null

func get_vacuum_glide_offset() -> float:
	var turbo := bool(GameManager.save_data.get("furniture_states", {}).get("vacuum_turbo", false))
	return sin(_time * (2.5 if turbo else 1.1)) * (42.0 if turbo else 26.0)

func _process(delta: float) -> void:
	_time += delta
	_sakura_timer += delta
	if _sakura_timer >= 0.72 and vfx != null:
		_sakura_timer = 0.0
		for f in GameManager.save_data.get("placed_furniture", []):
			if str(f["def_id"]) == "sakura_tree":
				vfx.spawn_sakura_petal(Vector2(float(f["x"]), floor_y))
	queue_redraw()

func get_furniture_rect(placed: Dictionary) -> Rect2:
	var def := Catalogs.find_furniture(str(placed["def_id"]))
	var w := float(def.get("w", 76.0))
	var h := float(def.get("h", 48.0))
	var x := float(placed["x"])
	return Rect2(Vector2(x - w * 0.5, floor_y - h), Vector2(w, h))

func _draw() -> void:
	var placed_list: Array = GameManager.save_data.get("placed_furniture", [])
	for item in placed_list:
		var def := Catalogs.find_furniture(str(item["def_id"]))
		if def.is_empty():
			continue
		var r := get_furniture_rect(item)
		var cx := r.get_center().x
		# Soft warm floor contact shadow
		draw_colored_polygon(
			CatRig2D._ellipse_points(Vector2(cx, floor_y - 2.0), r.size.x * 0.46, 5.5, 18),
			Color(0.14, 0.09, 0.06, 0.16)
		)
		_draw_storybook_item(str(def["id"]), r)

func _draw_round_rect(rect: Rect2, radius: float, fill: Color, stroke: Color = INK, stroke_w: float = 2.0) -> void:
	var rad := minf(radius, minf(rect.size.x * 0.48, rect.size.y * 0.48))
	var pts := PackedVector2Array()
	var corners := [
		[Vector2(rect.end.x - rad, rect.position.y + rad), -PI * 0.5, 0.0],
		[Vector2(rect.end.x - rad, rect.end.y - rad), 0.0, PI * 0.5],
		[Vector2(rect.position.x + rad, rect.end.y - rad), PI * 0.5, PI],
		[Vector2(rect.position.x + rad, rect.position.y + rad), PI, PI * 1.5]
	]
	for c in corners:
		var center: Vector2 = c[0]
		var a0: float = c[1]
		var a1: float = c[2]
		for s in range(4):
			var a := lerpf(a0, a1, float(s) / 3.0)
			pts.append(center + Vector2(cos(a) * rad, sin(a) * rad))
	draw_colored_polygon(pts, fill)
	if stroke_w > 0.0:
		draw_polyline(pts + PackedVector2Array([pts[0]]), stroke, stroke_w, true)

func _draw_storybook_item(fid: String, r: Rect2) -> void:
	var cx := r.get_center().x
	match fid:
		"cardboard_box":
			# Back interior wall + folded back flaps (front wall is drawn by FurnitureForeground2D!)
			var inner := Rect2(r.position.x + 7, r.position.y + 13, r.size.x - 14, r.size.y - 15)
			_draw_round_rect(inner, 4.0, Color("#9F734A"), INK, 2.0)
			# Angled side open flaps
			var flap_l := PackedVector2Array([Vector2(inner.position.x, inner.position.y), Vector2(inner.position.x - 9, inner.position.y - 8), Vector2(cx - 2, inner.position.y - 6), Vector2(cx - 2, inner.position.y)])
			var flap_r := PackedVector2Array([Vector2(cx + 2, inner.position.y), Vector2(cx + 2, inner.position.y - 6), Vector2(inner.end.x + 9, inner.position.y - 8), Vector2(inner.end.x, inner.position.y)])
			draw_colored_polygon(flap_l, Color("#DFB78C"))
			draw_polyline(flap_l + PackedVector2Array([flap_l[0]]), INK, 1.8, true)
			draw_colored_polygon(flap_r, Color("#DFB78C"))
			draw_polyline(flap_r + PackedVector2Array([flap_r[0]]), INK, 1.8, true)

		"food_bowl", "outdoor_dish":
			var tint := Color("#F9A8D4") if fid == "outdoor_dish" else Color("#7DD3FC")
			var shade := Color("#DB2777") if fid == "outdoor_dish" else Color("#0284C7")
			# Crunchy kibble mound with individual highlights
			draw_colored_polygon(CatRig2D._ellipse_points(Vector2(cx, r.end.y - 16), r.size.x * 0.34, 7.5, 14), Color("#9A5B2C"))
			for ki in range(-2, 3):
				draw_circle(Vector2(cx + ki * 5.0, r.end.y - 17.5 + absf(ki) * 1.1), 2.4, Color("#B46B35"))
			# Glazed curved ceramic bowl
			var poly := PackedVector2Array([Vector2(r.position.x + 5, r.end.y - 3), Vector2(r.end.x - 5, r.end.y - 3), Vector2(r.end.x - 9, r.end.y - 18), Vector2(r.position.x + 9, r.end.y - 18)])
			draw_colored_polygon(poly, tint)
			draw_line(Vector2(r.position.x + 12, r.end.y - 13), Vector2(cx - 4, r.end.y - 13), Color(1, 1, 1, 0.55), 2.2, true)
			draw_polyline(poly + PackedVector2Array([poly[0]]), INK, 2.0, true)
			draw_circle(Vector2(cx, r.end.y - 9), 3.0, shade)

		"cozy_bed":
			# Plush back bolster & cloud pillow (front lip drawn by FurnitureForeground2D)
			draw_colored_polygon(CatRig2D._ellipse_points(Vector2(cx, r.end.y - 19), r.size.x * 0.49, 17.0, 22), Color("#FDE68A"))
			draw_polyline(CatRig2D._ellipse_points(Vector2(cx, r.end.y - 19), r.size.x * 0.49, 17.0, 22), INK, 2.0, true)
			draw_colored_polygon(CatRig2D._ellipse_points(Vector2(cx, r.end.y - 17), r.size.x * 0.38, 11.5, 18), Color("#FFFBEB"))
			# Soft stitching dimples
			draw_circle(Vector2(cx - 12, r.end.y - 17), 1.8, Color("#D97706", 0.4))
			draw_circle(Vector2(cx + 12, r.end.y - 17), 1.8, Color("#D97706", 0.4))

		"litter_box":
			_draw_round_rect(Rect2(r.position.x + 4, r.end.y - 30, r.size.x - 8, 28), 9.0, Color("#BAE6FD"), INK, 2.0)
			draw_colored_polygon(CatRig2D._ellipse_points(Vector2(cx, r.end.y - 25), r.size.x * 0.40, 6.0, 14), Color("#F1F5F9"))
			# Cute tiny scoop leaning on side
			draw_line(Vector2(r.end.x - 10, r.end.y - 26), Vector2(r.end.x - 4, r.end.y - 38), Color("#38BDF8"), 3.0, true)

		"scratch_post":
			_draw_round_rect(Rect2(r.position.x + 4, r.end.y - 13, r.size.x - 8, 11), 5.0, Color("#DDD6FE"), INK, 2.0)
			var col := Rect2(cx - 10, r.position.y + 12, 20, r.size.y - 24)
			_draw_round_rect(col, 4.0, Color("#DFC092"), INK, 1.8)
			for y in range(int(col.position.y) + 4, int(col.end.y) - 2, 5):
				draw_line(Vector2(col.position.x + 2, y), Vector2(col.end.x - 2, y + 2), Color("#A67C4E", 0.7), 1.3, true)
			_draw_round_rect(Rect2(cx - 16, r.position.y + 6, 32, 8), 4.0, Color("#DDD6FE"), INK, 1.8)
			var swing := sin(_time * 2.8) * 5.5
			draw_line(Vector2(cx + 12, r.position.y + 14), Vector2(cx + 16 + swing, r.position.y + 34), INK, 1.4, true)
			draw_circle(Vector2(cx + 16 + swing, r.position.y + 34), 6.5, Color("#F472B6"))
			draw_arc(Vector2(cx + 16 + swing, r.position.y + 34), 6.5, 0, TAU, 14, INK, 1.6, true)

		"yarn_basket":
			_draw_round_rect(Rect2(r.position.x + 7, r.end.y - 27, r.size.x - 14, 25), 8.0, Color("#C69B6D"), INK, 2.0)
			for y in range(int(r.end.y) - 20, int(r.end.y) - 4, 6):
				draw_line(Vector2(r.position.x + 10, y), Vector2(r.end.x - 10, y), Color("#8D6138", 0.55), 1.4)
			for ball in [[-11, -28, 9.5, Color("#FB7185")], [9, -30, 10.5, Color("#38BDF8")], [-1, -36, 8.5, Color("#FACC15")]]:
				var bc := Vector2(cx + float(ball[0]), r.end.y + float(ball[1]))
				draw_circle(bc, float(ball[2]), ball[3])
				draw_arc(bc, float(ball[2]), 0, TAU, 16, INK, 1.6, true)
				draw_arc(bc, float(ball[2]) * 0.6, 0.2, 2.1, 8, Color(1, 1, 1, 0.45), 1.2, true)

		"cozy_lamp":
			_draw_round_rect(Rect2(cx - 13, r.end.y - 8, 26, 6), 3.0, Color("#64748B"), INK, 1.8)
			draw_line(Vector2(cx, r.end.y - 8), Vector2(cx, r.position.y + 32), Color("#94A3B8"), 4.2, true)
			var lamp_on := bool(GameManager.save_data.get("furniture_states", {}).get("lamp_on", true))
			if lamp_on:
				var glow := 0.24 + sin(_time * 2.4) * 0.05
				draw_circle(Vector2(cx, r.position.y + 24), 42.0, Color(1.0, 0.88, 0.52, glow))
			var shade := PackedVector2Array([Vector2(cx - 14, r.position.y + 6), Vector2(cx + 14, r.position.y + 6), Vector2(cx + 22, r.position.y + 34), Vector2(cx - 22, r.position.y + 34)])
			draw_colored_polygon(shade, Color("#FEF08A") if lamp_on else Color("#94A3B8"))
			draw_polyline(shade + PackedVector2Array([shade[0]]), INK, 2.0, true)

		"radiator":
			var body := Rect2(r.position.x + 6, r.position.y + 14, r.size.x - 12, r.size.y - 18)
			_draw_round_rect(body, 8.0, Color("#F8FAFC"), INK, 2.0)
			for x in range(int(body.position.x) + 11, int(body.end.x) - 6, 11):
				_draw_round_rect(Rect2(x - 3, body.position.y + 5, 6, body.size.y - 10), 3.0, Color("#E2E8F0"), Color("#94A3B8"), 1.2)
			for i in range(3):
				var wx := body.position.x + 18.0 + i * 21.0
				var wy := body.position.y - 3.0 + sin(_time * 3.0 + i) * 3.5
				draw_line(Vector2(wx, wy), Vector2(wx + 3, wy - 12), Color("#FB923C", 0.65), 2.0, true)

		"water_fountain":
			_draw_round_rect(Rect2(r.position.x + 6, r.end.y - 30, r.size.x - 12, 28), 9.0, Color("#E0F2FE"), INK, 2.0)
			draw_circle(Vector2(cx, r.end.y - 30), 6.0, Color("#F8FAFC"))
			var arc_h := 11.0 + sin(_time * 7.5) * 2.0
			draw_arc(Vector2(cx, r.end.y - 29), arc_h, PI, TAU, 16, Color("#38BDF8"), 2.8, true)
			draw_arc(Vector2(cx, r.end.y - 29), arc_h - 3.0, PI, TAU, 14, Color("#BAE6FD"), 1.4, true)

		"fish_tank":
			var tank := Rect2(r.position.x + 4, r.position.y + 8, r.size.x - 8, r.size.y - 14)
			_draw_round_rect(Rect2(tank.position.x - 2, tank.end.y - 2, tank.size.x + 4, 8), 3.0, Color("#8D6E63"), INK, 1.8)
			_draw_round_rect(tank, 6.0, Color(0.28, 0.78, 0.98, 0.42), INK, 2.2)
			# Sand bed & swaying seagrass
			draw_rect(Rect2(tank.position.x + 2, tank.end.y - 9, tank.size.x - 4, 7), Color("#FDE68A", 0.85), true)
			for gx in [tank.position.x + 14, tank.end.x - 16]:
				var sway := sin(_time * 2.5 + gx) * 3.5
				draw_line(Vector2(gx, tank.end.y - 7), Vector2(gx + sway, tank.end.y - 28), Color("#22C55E"), 2.6, true)
			# Rising water bubbles
			for bi in range(3):
				var bt := fmod(_time * 0.45 + bi * 0.33, 1.0)
				draw_arc(Vector2(tank.position.x + 18 + bi * 22, lerpf(tank.end.y - 10, tank.position.y + 8, bt)), 2.2, 0, TAU, 10, Color(1, 1, 1, 0.7), 1.1, true)
			# Cute animated goldfish!
			var fx := cx + sin(_time * 1.35) * (tank.size.x * 0.28)
			var fy := tank.get_center().y + cos(_time * 2.1) * 7.5
			var fdir := 1.0 if cos(_time * 1.35) >= 0.0 else -1.0
			draw_colored_polygon(CatRig2D._ellipse_points(Vector2(fx, fy), 6.2, 4.0, 12), Color("#FB923C"))
			draw_colored_polygon(PackedVector2Array([Vector2(fx - 5 * fdir, fy), Vector2(fx - 10 * fdir, fy - 4), Vector2(fx - 10 * fdir, fy + 4)]), Color("#F97316"))
			draw_circle(Vector2(fx + 3 * fdir, fy - 1), 1.1, Color.BLACK)

		"sunbeam_sill":
			draw_colored_polygon(PackedVector2Array([Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.end.x + 16, r.end.y), Vector2(r.position.x - 10, r.end.y)]), Color(1.0, 0.94, 0.62, 0.22))
			draw_line(Vector2(r.position.x + 10, r.end.y - 36), Vector2(r.position.x + 10, r.position.y + 8), Color("#94A3B8"), 1.8)
			draw_line(Vector2(r.end.x - 10, r.end.y - 36), Vector2(r.end.x - 10, r.position.y + 8), Color("#94A3B8"), 1.8)
			_draw_round_rect(Rect2(r.position.x + 4, r.end.y - 38, r.size.x - 8, 13), 6.0, Color("#FDE68A"), INK, 2.0)

		"cat_tree":
			_draw_round_rect(Rect2(r.position.x + 8, r.end.y - 13, r.size.x - 16, 11), 5.0, Color("#C69B6D"), INK, 2.0)
			_draw_round_rect(Rect2(cx - 10, r.position.y + 22, 20, r.size.y - 34), 4.0, Color("#DFC092"), INK, 1.8)
			for y in range(int(r.position.y) + 28, int(r.end.y) - 16, 6):
				draw_line(Vector2(cx - 8, y), Vector2(cx + 8, y + 2), Color("#A67C4E", 0.6), 1.2)
			_draw_round_rect(Rect2(r.position.x + 4, r.end.y - 70, 50, 11), 5.0, Color("#FEF3C7"), INK, 1.8)
			_draw_round_rect(Rect2(r.position.x + 10, r.position.y + 8, r.size.x - 20, 18), 8.0, Color("#FEF3C7"), INK, 2.0)

		"bookshelf_perch":
			_draw_round_rect(Rect2(r.position.x + 6, r.position.y + 8, r.size.x - 12, r.size.y - 10), 6.0, Color("#C69B6D"), INK, 2.0)
			for row in range(3):
				var sy := r.position.y + 34 + row * 28
				draw_line(Vector2(r.position.x + 8, sy), Vector2(r.end.x - 8, sy), Color("#785233"), 3.2)
				_draw_round_rect(Rect2(r.position.x + 14 + row * 11, sy - 19, 9, 18), 2.0, Color("#38BDF8") if row % 2 == 0 else Color("#FB7185"), INK, 1.2)
				_draw_round_rect(Rect2(r.position.x + 25 + row * 11, sy - 16, 8, 15), 2.0, Color("#FACC15"), INK, 1.2)

		"gaming_desk":
			_draw_round_rect(Rect2(r.position.x + 6, r.end.y - 34, r.size.x - 12, 9), 4.0, Color("#1E293B"), INK, 1.8)
			draw_rect(Rect2(r.position.x + 12, r.end.y - 25, 6, 23), Color("#334155"), true)
			draw_rect(Rect2(r.end.x - 18, r.end.y - 25, 6, 23), Color("#334155"), true)
			var rgb := Color.from_hsv(fmod(_time * 0.25, 1.0), 0.72, 0.96)
			draw_line(Vector2(r.position.x + 8, r.end.y - 25), Vector2(r.end.x - 8, r.end.y - 25), rgb, 2.5)
			_draw_round_rect(Rect2(cx - 22, r.end.y - 62, 44, 26), 4.0, Color("#0F172A"), INK, 1.8)
			draw_rect(Rect2(cx - 19, r.end.y - 59, 38, 20), rgb.darkened(0.4), true)

		"robot_vacuum":
			var glide := get_vacuum_glide_offset()
			var vr := Rect2(r.position.x + glide, r.end.y - 20, r.size.x, 18)
			_draw_round_rect(vr, 9.0, Color("#334155"), INK, 2.0)
			draw_rect(Rect2(vr.position.x + 8, vr.position.y + 3, vr.size.x - 16, 4), Color("#475569"), true)
			draw_circle(vr.get_center(), 4.5, Color("#38BDF8"))
			draw_circle(vr.get_center(), 2.0, Color.WHITE)

		"kotatsu":
			# Warm orange glow underneath kotatsu!
			draw_colored_polygon(CatRig2D._ellipse_points(Vector2(cx, r.end.y - 10), r.size.x * 0.44, 12.0, 18), Color(1.0, 0.48, 0.16, 0.28))
			_draw_round_rect(Rect2(r.position.x + 4, r.end.y - 34, r.size.x - 8, 32), 10.0, Color("#F87171"), INK, 2.0)
			_draw_round_rect(Rect2(r.position.x + 10, r.end.y - 42, r.size.x - 20, 10), 4.0, Color("#DFB78C"), INK, 1.8)
			# Mandarin orange basket on top
			draw_circle(Vector2(cx, r.end.y - 47), 6.2, Color("#FB923C"))
			draw_arc(Vector2(cx, r.end.y - 47), 6.2, 0, TAU, 12, INK, 1.4, true)
			draw_circle(Vector2(cx + 3, r.end.y - 53), 2.5, Color("#22C55E"))

		"sakura_tree":
			_draw_round_rect(Rect2(cx - 17, r.end.y - 24, 34, 22), 5.0, Color("#B46B35"), INK, 2.0)
			draw_line(Vector2(cx, r.end.y - 24), Vector2(cx - 4, r.position.y + 44), Color("#6D4C41"), 9.5, true)
			for puff in [[-20, 44, 24.0, Color("#FBCFE8")], [18, 40, 26.0, Color("#F9A8D4")], [0, 24, 25.0, Color("#FCE7F3")]]:
				var pc := Vector2(cx + float(puff[0]), r.position.y + float(puff[1]))
				draw_circle(pc, float(puff[2]), puff[3])
				draw_arc(pc, float(puff[2]), 0, TAU, 18, Color("#DB2777", 0.35), 1.5, true)

		"auto_feeder":
			var body := Rect2(r.position.x + 10, r.position.y + 6, r.size.x - 20, r.size.y - 8)
			_draw_round_rect(body, 12.0, Color("#F8FAFC"), INK, 2.0)
			_draw_round_rect(Rect2(body.position.x + 7, body.position.y + 10, body.size.x - 14, 28), 6.0, Color("#D97706", 0.78), Color("#92400E"), 1.4)
			_draw_round_rect(Rect2(body.position.x + 6, body.end.y - 16, body.size.x - 12, 12), 5.0, Color("#E2E8F0"), INK, 1.5)
			draw_circle(Vector2(cx, body.end.y - 24), 4.0, Color("#22C55E"))

		"auto_litter":
			var c := Vector2(cx, r.end.y - 36)
			draw_circle(c, 35.0, Color("#F8FAFC"))
			draw_arc(c, 35.0, 0, TAU, 26, INK, 2.2, true)
			draw_arc(c, 31.0, 0, TAU, 24, Color("#818CF8", 0.45), 2.5, true)
			draw_circle(c + Vector2(0, 4), 17.5, Color("#1E293B"))
			draw_circle(c + Vector2(19, -18), 3.8, Color("#22C55E"))
