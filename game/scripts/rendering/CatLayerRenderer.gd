class_name CatLayerRenderer
extends RefCounted

## Stateless Illustration & Geometry Layer Renderer (Sprint 6 Architecture Slimming)
## Extracted from CatRig2D.gd to separate procedural drawing primitives, accessories, props,
## slope-aligned digitigrade paws & full-body piloerection fur tufts from rig state management.

static func ellipse_points(center: Vector2, rx: float, ry: float, segs: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(segs):
		var a := TAU * float(i) / float(segs)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

static func catmull_rom_closed(ctrl: Array[Vector2], subdiv: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := ctrl.size()
	if n < 3:
		return out
	for i in range(n):
		var p0 := ctrl[(i - 1 + n) % n]
		var p1 := ctrl[i]
		var p2 := ctrl[(i + 1) % n]
		var p3 := ctrl[(i + 2) % n]
		for s in range(subdiv):
			var t := float(s) / float(subdiv)
			out.append(catmull_eval(p0, p1, p2, p3, t))
	return out

static func catmull_eval(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)

static func compute_bounds_uv(pts: PackedVector2Array) -> PackedVector2Array:
	var min_v := Vector2(INF, INF)
	var max_v := Vector2(-INF, -INF)
	for p in pts:
		min_v.x = minf(min_v.x, p.x)
		min_v.y = minf(min_v.y, p.y)
		max_v.x = maxf(max_v.x, p.x)
		max_v.y = maxf(max_v.y, p.y)
	var sz := Vector2(maxf(0.001, max_v.x - min_v.x), maxf(0.001, max_v.y - min_v.y))
	var uvs := PackedVector2Array()
	for p in pts:
		uvs.append(Vector2((p.x - min_v.x) / sz.x, (p.y - min_v.y) / sz.y))
	return uvs

static func draw_tapered_segment(canvas: Node2D, a: Vector2, b: Vector2, ra: float, rb: float, col: Color, cap_a: bool, cap_b: bool) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.001:
		canvas.draw_circle(a, maxf(ra, rb), col)
		return
	var dir := d / length
	var perp := Vector2(-dir.y, dir.x)
	var quad := PackedVector2Array([a + perp * ra, b + perp * rb, b - perp * rb, a - perp * ra])
	canvas.draw_colored_polygon(quad, col)
	if cap_a:
		canvas.draw_circle(a, ra, col)
	if cap_b:
		canvas.draw_circle(b, rb, col)

static func _rotated_ellipse_points(center: Vector2, rx: float, ry: float, angle: float, segs: int) -> PackedVector2Array:
	if absf(angle) < 0.001:
		return ellipse_points(center, rx, ry, segs)
	var pts := PackedVector2Array()
	var ca := cos(angle)
	var sa := sin(angle)
	for i in range(segs):
		var a := TAU * float(i) / float(segs)
		var lx := cos(a) * rx
		var ly := sin(a) * ry
		pts.append(center + Vector2(lx * ca - ly * sa, lx * sa + ly * ca))
	return pts

## Renders a 3-segment digitigrade limb with optional terrain slope_angle alignment & plump paw toe creases!
static func draw_digitigrade_leg(
	canvas: Node2D,
	pts: Array[Vector2],
	widths: Array[float],
	fill_color: Color,
	sock_color: Color,
	outline: Color,
	is_cyber: bool,
	paw_curl: float = 0.0,
	seamless_top: bool = true,
	slope_angle: float = 0.0
) -> void:
	var stroke := 0.85 if is_cyber else 0.95
	var eff_outline := Color("#2F3B57", 0.78) if is_cyber else outline
	var p0 := pts[0]
	var p1 := pts[1]
	var p2 := pts[2]
	var p3 := pts[3]
	var w0 := widths[0] * 0.82
	var w1 := widths[1] * 0.82
	var w2 := widths[2] * 0.84
	var w3 := widths[3] * 0.84
	var sock_mid := p2.lerp(p3, 0.42)
	var w_sock := lerpf(w2, w3, 0.42)
	var paw_off := Vector2(lerpf(2.2, -1.0, paw_curl), lerpf(0.6, 1.4, paw_curl)).rotated(slope_angle)
	var paw_tip := p3 + paw_off

	if stroke > 0.01:
		if not seamless_top:
			draw_tapered_segment(canvas, p0, p1, w0 + stroke, w1 + stroke, eff_outline, true, true)
		else:
			var mid01 := p0.lerp(p1, 0.48)
			draw_tapered_segment(canvas, mid01, p1, lerpf(w0, w1, 0.48) + stroke, w1 + stroke, eff_outline, false, true)
		draw_tapered_segment(canvas, p1, p2, w1 + stroke, w2 + stroke, eff_outline, true, true)
		draw_tapered_segment(canvas, p2, p3, w2 + stroke, w3 + stroke, eff_outline, true, true)
		canvas.draw_colored_polygon(_rotated_ellipse_points(paw_tip, w3 + stroke + 0.9, w3 * 0.72 + stroke, slope_angle, 12), eff_outline)

	if seamless_top:
		canvas.draw_colored_polygon(ellipse_points(p0 + Vector2(0.0, 1.0), w0 * 1.35, w0 * 1.15, 14), fill_color)
	draw_tapered_segment(canvas, p0, p1, w0, w1, fill_color, true, true)
	draw_tapered_segment(canvas, p1, p2, w1, w2, fill_color, true, true)
	draw_tapered_segment(canvas, p2, sock_mid, w2, w_sock, fill_color, true, true)
	draw_tapered_segment(canvas, sock_mid, p3, w_sock, w3, sock_color, true, true)
	canvas.draw_colored_polygon(_rotated_ellipse_points(paw_tip, w3 + 1.0, w3 * 0.72, slope_angle, 12), sock_color)
	var toe_col := sock_color.darkened(0.32)
	toe_col.a = 0.52
	canvas.draw_line(paw_tip + Vector2(w3 * 0.28, -w3 * 0.10).rotated(slope_angle), paw_tip + Vector2(w3 * 0.72, w3 * 0.28).rotated(slope_angle), toe_col, 0.85, true)
	canvas.draw_line(paw_tip + Vector2(-w3 * 0.12, w3 * 0.05).rotated(slope_angle), paw_tip + Vector2(w3 * 0.18, w3 * 0.44).rotated(slope_angle), toe_col, 0.85, true)

static func draw_feline_leg(
	canvas: Node2D,
	hip: Vector2,
	knee: Vector2,
	ankle: Vector2,
	w_hip: float,
	w_ankle: float,
	fill_color: Color,
	sock_color: Color,
	outline: Color,
	pad_color: Color,
	is_cyber: bool,
	show_beans: bool = false,
	seamless_top: bool = true
) -> void:
	var w_h := w_hip * 0.78
	var w_a := w_ankle * 0.84
	var w_mid := (w_h + w_a) * 0.52
	var stroke := 0.0 if is_cyber else 0.95
	var paw_tip := ankle + Vector2(1.8, 0.7)
	var sock_start := knee.lerp(ankle, 0.55)

	if stroke > 0.01:
		draw_tapered_segment(canvas, hip, knee, w_h + stroke, w_mid + stroke, outline, not seamless_top, true)
		draw_tapered_segment(canvas, knee, ankle, w_mid + stroke, w_a + stroke, outline, true, true)
		canvas.draw_colored_polygon(ellipse_points(paw_tip, w_a + stroke + 0.8, w_a * 0.76 + stroke, 12), outline)

	draw_tapered_segment(canvas, hip, knee, w_h, w_mid, fill_color, true, true)
	draw_tapered_segment(canvas, knee, sock_start, w_mid, (w_mid + w_a) * 0.5, fill_color, true, true)
	draw_tapered_segment(canvas, sock_start, ankle, (w_mid + w_a) * 0.5, w_a, sock_color, true, true)
	canvas.draw_colored_polygon(ellipse_points(paw_tip, w_a + 0.9, w_a * 0.76, 12), sock_color)

	if show_beans:
		canvas.draw_circle(paw_tip + Vector2(0.2, 0.4), 1.8, pad_color)
		canvas.draw_circle(paw_tip + Vector2(-1.2, -0.9), 0.85, pad_color)
		canvas.draw_circle(paw_tip + Vector2(0.5, -1.4), 0.85, pad_color)
		canvas.draw_circle(paw_tip + Vector2(2.0, -0.8), 0.85, pad_color)
	elif not is_cyber:
		var crease := outline.lerp(sock_color, 0.45)
		crease.a = 0.65
		canvas.draw_line(paw_tip + Vector2(w_a * 0.15, w_a * 0.48), paw_tip + Vector2(w_a * 0.35, -w_a * 0.08), crease, 0.78, true)
		canvas.draw_line(paw_tip + Vector2(w_a * 0.56, w_a * 0.36), paw_tip + Vector2(w_a * 0.70, -w_a * 0.16), crease, 0.75, true)

## Draws authentic bristled dorsal fur tufts along the arched spine during frightened piloerection (Sprint 6)!
static func draw_piloerection_tufts(canvas: Node2D, base_color: Color, outline: Color, time_sec: float) -> void:
	var jitter := sin(time_sec * 18.0) * 0.8
	var spine_anchors := [
		Vector2(-19.0, -49.0),
		Vector2(-11.0, -54.5),
		Vector2(-2.0, -57.5),
		Vector2(7.0, -55.0),
		Vector2(15.0, -49.5)
	]
	for i in range(spine_anchors.size()):
		var a: Vector2 = spine_anchors[i]
		var dir_x := (float(i) - 2.0) * 1.4
		var spike := PackedVector2Array([
			a + Vector2(-4.2, 2.0),
			a + Vector2(dir_x + jitter * 0.4, -7.8 - (2.0 - absf(float(i) - 2.0)) * 1.3),
			a + Vector2(4.2, 2.0)
		])
		canvas.draw_colored_polygon(spike, base_color)
		canvas.draw_polyline(spike, outline, 1.3, true)

static func draw_back_accessories(canvas: Node2D, accessories: Array, time_sec: float) -> void:
	if accessories.has("angel_wings"):
		var flap := sin(time_sec * 7.2) * 6.0
		var wing := PackedVector2Array([Vector2(-4, -40), Vector2(-26, -58 + flap), Vector2(-30, -43 + flap * 0.5), Vector2(-14, -34)])
		canvas.draw_colored_polygon(wing, Color(1, 1, 1, 0.95))
		canvas.draw_polyline(wing + PackedVector2Array([wing[0]]), Color("#94A3B8"), 1.6, true)
	elif accessories.has("hero_cape"):
		var wave := sin(time_sec * 8.5) * 4.5
		var cape := PackedVector2Array([Vector2(10, -42), Vector2(-28, -36 + wave), Vector2(-35, -20 + wave), Vector2(0, -28)])
		canvas.draw_colored_polygon(cape, Color("#EF4444"))
		canvas.draw_polyline(cape + PackedVector2Array([cape[0]]), Color("#991B1B"), 1.8, true)

static func draw_neck_accessory(canvas: Node2D, accessories: Array, neck: Vector2) -> void:
	if accessories.has("red_bell"):
		canvas.draw_line(neck + Vector2(-11, 0), neck + Vector2(11, 2), Color("#EF4444"), 4.2, true)
		canvas.draw_circle(neck + Vector2(3, 6), 4.4, Color("#FACC15"))
		canvas.draw_arc(neck + Vector2(3, 6), 4.4, 0, TAU, 14, Color("#A16207"), 1.3, true)
	elif accessories.has("bow_tie"):
		canvas.draw_colored_polygon(PackedVector2Array([neck + Vector2(2, 2), neck + Vector2(-9, -3), neck + Vector2(-9, 7)]), Color("#E11D48"))
		canvas.draw_colored_polygon(PackedVector2Array([neck + Vector2(2, 2), neck + Vector2(13, -3), neck + Vector2(13, 7)]), Color("#E11D48"))
		canvas.draw_circle(neck + Vector2(2, 2), 3.3, Color("#9F1239"))
	elif accessories.has("blue_scarf"):
		canvas.draw_rect(Rect2(neck + Vector2(-13, -2), Vector2(26, 7.5)), Color("#38BDF8"), true)
		canvas.draw_rect(Rect2(neck + Vector2(4, 3), Vector2(7.5, 13)), Color("#0284C7"), true)

static func draw_eating_dish_prop(canvas: Node2D, visual_pose: String, cat_snapshot: Dictionary, pose_elapsed: float, time_sec: float) -> void:
	if not visual_pose in ["eat", "drink_water"]:
		return
	if not str(cat_snapshot.get("active_furniture_id", "")).is_empty():
		return

	var ink := Color("#3E2B22")
	var bx := 42.0
	var by := -1.8
	var eat_dur := maxf(2.0, float(cat_snapshot.get("eat_duration", 5.2)))
	var fill_ratio := clampf(1.0 - (pose_elapsed / eat_dur) * 0.78, 0.18, 1.0)
	var eat_style := str(cat_snapshot.get("eat_style", "kibble"))
	var cyc := fmod(pose_elapsed, 1.32)

	canvas.draw_colored_polygon(ellipse_points(Vector2(bx, by + 0.6), 21.0, 3.6, 16), Color(0.08, 0.06, 0.09, 0.16))

	if visual_pose == "drink_water":
		canvas.draw_colored_polygon(ellipse_points(Vector2(bx, by - 11.0), 14.5, 4.2, 16), Color("#7DD3FC"))
		var rip := fmod(time_sec * 1.8, 1.0)
		canvas.draw_arc(Vector2(bx - 1.5, by - 11.0), 3.0 + rip * 8.5, 0.0, TAU, 16, Color(1, 1, 1, (1.0 - rip) * 0.75), 1.1, true)
		var bowl := PackedVector2Array([
			Vector2(bx - 18.0, by), Vector2(bx + 18.0, by),
			Vector2(bx + 15.0, by - 11.5), Vector2(bx - 15.0, by - 11.5)
		])
		canvas.draw_colored_polygon(bowl, Color("#E0F2FE"))
		canvas.draw_line(Vector2(bx - 12.0, by - 7.5), Vector2(bx - 2.0, by - 7.5), Color(1, 1, 1, 0.72), 2.0, true)
		canvas.draw_polyline(bowl + PackedVector2Array([bowl[0]]), ink, 1.6, true)
		return

	if eat_style == "tuna_can":
		var lid := ellipse_points(Vector2(bx + 15.5, by - 13.5), 6.2, 3.0, 12)
		canvas.draw_colored_polygon(lid, Color("#CBD5E1"))
		canvas.draw_polyline(lid + PackedVector2Array([lid[0]]), ink, 1.3, true)
		canvas.draw_arc(Vector2(bx + 20.5, by - 15.0), 2.2, 0.0, TAU, 10, Color("#94A3B8"), 1.2, true)
		var mound_h := 2.4 + fill_ratio * 5.2
		canvas.draw_colored_polygon(ellipse_points(Vector2(bx, by - 10.5 - mound_h * 0.35), 13.5, mound_h, 14), Color("#FB923C"))
		for ti in range(-2, 3):
			var tx := bx + float(ti) * 4.2
			var ty := by - 11.0 - mound_h * 0.55 + absf(float(ti)) * 0.85
			canvas.draw_circle(Vector2(tx, ty), 2.1 * (0.65 + 0.35 * fill_ratio), Color("#FDA4AF") if ti % 2 == 0 else Color("#FDBA74"))
		var can := PackedVector2Array([
			Vector2(bx - 16.5, by), Vector2(bx + 16.5, by),
			Vector2(bx + 16.5, by - 11.5), Vector2(bx - 16.5, by - 11.5)
		])
		canvas.draw_colored_polygon(can, Color("#F59E0B"))
		canvas.draw_rect(Rect2(bx - 16.5, by - 8.2, 33.0, 4.8), Color("#FEF3C7"), true)
		canvas.draw_line(Vector2(bx - 13.0, by - 10.2), Vector2(bx + 13.0, by - 10.2), Color(1, 1, 1, 0.65), 1.6, true)
		canvas.draw_polyline(can + PackedVector2Array([can[0]]), ink, 1.6, true)
		canvas.draw_colored_polygon(ellipse_points(Vector2(bx - 1.0, by - 5.8), 4.2, 2.0, 10), Color("#0284C7"))
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(bx + 2.8, by - 5.8), Vector2(bx + 5.8, by - 7.8), Vector2(bx + 5.8, by - 3.8)]), Color("#0284C7"))
		for wi in range(2):
			var wt := fmod(time_sec * 0.85 + float(wi) * 0.5, 1.0)
			var wx := bx - 4.0 + float(wi) * 9.0 + sin(time_sec * 3.2 + float(wi) * 2.0) * 2.2
			var wy := by - 17.0 - wt * 14.0
			var wa := sin(wt * PI) * 0.45
			canvas.draw_arc(Vector2(wx, wy), 2.6, -PI * 0.4, PI * 0.6, 8, Color(1.0, 0.96, 0.85, wa), 1.1, true)
	else:
		var mound_h := 2.2 + fill_ratio * 5.8
		canvas.draw_colored_polygon(ellipse_points(Vector2(bx, by - 12.2 - mound_h * 0.25), 14.2, mound_h, 14), Color("#8B5228"))
		for ki in range(-2, 3):
			var kx := bx + float(ki) * 4.5
			var ky := by - 13.0 - mound_h * 0.48 + absf(float(ki)) * 1.0
			canvas.draw_circle(Vector2(kx, ky), 2.2 * (0.65 + 0.35 * fill_ratio), Color("#C27838") if ki % 2 == 0 else Color("#A55F2B"))
		var bowl := PackedVector2Array([
			Vector2(bx - 19.5, by), Vector2(bx + 19.5, by),
			Vector2(bx + 15.8, by - 13.2), Vector2(bx - 15.8, by - 13.2)
		])
		canvas.draw_colored_polygon(bowl, Color("#7DD3FC"))
		canvas.draw_line(Vector2(bx - 13.0, by - 9.5), Vector2(bx - 3.5, by - 9.5), Color(1, 1, 1, 0.65), 2.0, true)
		canvas.draw_polyline(bowl + PackedVector2Array([bowl[0]]), ink, 1.7, true)
		canvas.draw_circle(Vector2(bx, by - 5.5), 2.4, Color("#0284C7"))
		for dx_p: float in [-2.6, 0.0, 2.6]:
			canvas.draw_circle(Vector2(bx + dx_p, by - 8.6 + absf(dx_p) * 0.25), 1.0, Color("#0284C7"))

	if cyc < 0.46:
		var ct := cyc / 0.46
		for ci in range(2):
			var dir_x := -1.0 if ci == 0 else 1.0
			var cx_c := bx + dir_x * (4.0 + ct * 9.0)
			var cy_c := by - 16.0 - sin(ct * PI) * (7.0 + float(ci) * 3.0)
			var ca := (1.0 - ct) * 0.85
			canvas.draw_circle(Vector2(cx_c, cy_c), 1.4, Color(0.85, 0.58, 0.30, ca) if eat_style != "tuna_can" else Color(0.99, 0.72, 0.52, ca))

static func draw_typing_desk(
	canvas: Node2D,
	skin_dict: Dictionary,
	base: Color,
	belly: Color,
	out: Color,
	pad_col: Color,
	is_cyber: bool,
	paw_l_press: float,
	paw_r_press: float
) -> void:
	var desk_cfg: Dictionary = skin_dict.get("desk_theme", {})
	var wood := Color(str(desk_cfg.get("desk_wood_color", "#D9B38C")))
	var kb_col := Color(str(desk_cfg.get("keyboard_case_color", "#EEF2F6")))
	var accent := Color(str(desk_cfg.get("keycap_accent_color", "#FB923C")))

	var desk := PackedVector2Array([Vector2(-66, -4), Vector2(66, -4), Vector2(56, -42), Vector2(-56, -42)])
	canvas.draw_colored_polygon(desk, wood)
	canvas.draw_polyline(desk + PackedVector2Array([desk[0]]), out, 2.2, true)

	canvas.draw_rect(Rect2(-45, -34, 62, 22), kb_col, true)
	canvas.draw_rect(Rect2(-45, -34, 62, 22), out, false, 1.6)
	for r in range(2):
		for c in range(6):
			var kx := -41.0 + c * 9.0
			var ky := -30.5 + r * 8.0
			var kc := accent if (r == 0 and c == 0) else Color("#94A3B8")
			if (paw_l_press > 0.4 and c < 3) or (paw_r_press > 0.4 and c >= 3):
				kc = accent.lightened(0.28)
			canvas.draw_rect(Rect2(kx, ky, 6.6, 4.6), kc, true)

	var mp := ellipse_points(Vector2(36, -22), 9.2, 6.5, 14)
	canvas.draw_colored_polygon(mp, Color.WHITE)
	canvas.draw_polyline(mp + PackedVector2Array([mp[0]]), out, 1.5, true)

	var ly := -22.0 if paw_l_press > 0.35 else -34.0
	var ry := -22.0 if paw_r_press > 0.35 else -34.0
	draw_feline_leg(canvas, Vector2(-21, -42), Vector2(-25, (ly - 42.0) * 0.5), Vector2(-25, ly), 6.2, 4.6, base, belly, out, pad_col, is_cyber, paw_l_press <= 0.35, false)
	draw_feline_leg(canvas, Vector2(15, -42), Vector2(9, (ry - 42.0) * 0.5), Vector2(5, ry), 6.2, 4.6, base, belly, out, pad_col, is_cyber, paw_r_press <= 0.35, false)
