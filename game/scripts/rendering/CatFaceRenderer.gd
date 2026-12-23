class_name CatFaceRenderer
extends RefCounted

## Dedicated Feline Head Geometry, 3/4 Side-Profile Sculpting & Anatomical Face Renderer
## Extracted from CatRig2D.gd to:
##   1. Fix flat pancake skull proportions -> sleek apple/acorn feline dome (~1.20:1) with tall upright cat ears
##   2. Dynamically sculpt a natural 3/4 side-profile muzzle & ear depth shift during side locomotion (Walk/Run/Stalk/Eat)
##      instead of slapping a symmetrical front-on mask sideways onto a walking/running body!
##   3. Render all 18 expressions, independent upper/lower eyelids, sunlit vertical-slit <-> round pupils,
##      unilateral radar ears, 3-tier dynamic whiskers, headgear & Cyber Egyptian Nemes crown cleanly!

## Builds the sleek harmonized rest feline skull polygon, UV array & open chin-throat outline.
static func build_head_mesh(skin_dict: Dictionary) -> Dictionary:
	var sil: Dictionary = skin_dict.get("silhouette", {})
	var chub := clampf(float(sil.get("body_chubbiness", 1.0)), 0.85, 1.25)
	var cheek := clampf(float(sil.get("cheek_fullness", 1.0)), 0.82, 1.2)
	var hscale := clampf(float(sil.get("head_scale", 1.0)), 0.88, 1.15)
	var ear_sz := clampf(float(sil.get("ear_size", 1.0)), 0.85, 1.38)
	var ear_pt := clampf(float(sil.get("ear_pointiness", 1.0)), 0.85, 1.45)
	var ear_style := str(sil.get("ear_style", "pointed"))

	# Sleek refined feline skull (narrower graceful cheeks ~38px vs 33px tall -> natural 1.18:1 feline proportion!)
	var cw := (0.96 + (chub - 1.0) * 0.18) * cheek * hscale * 0.82
	var hs := hscale * 0.84

	var pts: Array[Vector2] = [
		Vector2(-6.6 * hs, -18.4 * hs),
		Vector2(0.0, -19.6 * hs),
		Vector2(6.6 * hs, -18.4 * hs)
	]

	# Tall graceful upright triangular cat ears seated cleanly on the upper dome (not sticking sideways!)
	var etip_y := (-19.2 - 14.0 * ear_sz * (0.88 + 0.12 * ear_pt)) * 0.84
	var emid_y := (-18.4 - 6.0 * ear_sz) * 0.84
	var etip_x := 14.8 * hs
	var eout_x := 19.8 * hs

	if ear_style == "folded":
		pts.append_array([Vector2(13.2 * hs, -19.2 * hs), Vector2(21.0 * hs, -12.8 * hs), Vector2(20.6 * hs, -6.8 * hs)])
	elif ear_style == "rounded":
		pts.append_array([Vector2(9.2 * hs, emid_y), Vector2(etip_x, etip_y + 2.2), Vector2(eout_x, -15.6 * hs), Vector2(21.6 * hs, -6.4 * hs)])
	else:
		pts.append_array([Vector2(8.8 * hs, emid_y), Vector2(etip_x, etip_y), Vector2(eout_x, -15.0 * hs), Vector2(21.6 * hs, -6.0 * hs)])

	pts.append_array([
		Vector2(23.4 * cw, 2.0 * hs),
		Vector2(21.4 * cw, 10.0 * hs),
		Vector2(15.2 * cw, 15.6 * hs),
		Vector2(7.6 * cw, 17.8 * hs),
		Vector2(0.0, 18.4 * hs),
		Vector2(-7.6 * cw, 17.8 * hs),
		Vector2(-15.2 * cw, 15.6 * hs),
		Vector2(-21.4 * cw, 10.0 * hs),
		Vector2(-23.4 * cw, 2.0 * hs)
	])

	if ear_style == "folded":
		pts.append_array([Vector2(-20.6 * hs, -6.8 * hs), Vector2(-21.0 * hs, -12.8 * hs), Vector2(-13.2 * hs, -19.2 * hs)])
	elif ear_style == "rounded":
		pts.append_array([Vector2(-21.6 * hs, -6.4 * hs), Vector2(-eout_x, -15.6 * hs), Vector2(-etip_x, etip_y + 2.2), Vector2(-9.2 * hs, emid_y)])
	else:
		pts.append_array([Vector2(-21.6 * hs, -6.0 * hs), Vector2(-eout_x, -15.0 * hs), Vector2(-etip_x, etip_y), Vector2(-8.8 * hs, emid_y)])

	var smooth := CatLayerRenderer.catmull_rom_closed(pts, 4)
	var uvs := CatLayerRenderer.compute_bounds_uv(smooth)
	return {
		"polygon": smooth,
		"uv": uvs,
		"outline": build_open_head_outline(smooth, hs, cw)
	}

## Builds the open chin-throat head contour so the skull merges organically into the neck bridge!
static func build_open_head_outline(smooth: PackedVector2Array, hs: float, cw: float) -> PackedVector2Array:
	var open_pts := PackedVector2Array()
	var n_sm := smooth.size()
	if n_sm < 4:
		return open_pts
	var split_idx := 0
	for i in range(n_sm):
		if smooth[i].y > smooth[split_idx].y:
			split_idx = i
	for step_k in range(n_sm):
		var idx := (split_idx + step_k) % n_sm
		var pt := smooth[idx]
		if pt.y > 12.6 * hs and absf(pt.x) < 10.8 * cw:
			continue
		open_pts.append(pt)
	return open_pts

## Dynamically sculpts the rest skull into a natural 3/4 facing profile during side locomotion (Walk/Run/Stalk/Eat),
## projecting a gentle feline muzzle forward (+X) and rounding the rear occiput (-X) while keeping UVs 100% locked!
static func apply_34_skull_profile(
	base_poly: PackedVector2Array,
	side_profile_mix: float,
	skin_dict: Dictionary
) -> Dictionary:
	var n := base_poly.size()
	var sil: Dictionary = skin_dict.get("silhouette", {})
	var chub := clampf(float(sil.get("body_chubbiness", 1.0)), 0.85, 1.25)
	var cheek := clampf(float(sil.get("cheek_fullness", 1.0)), 0.82, 1.2)
	var hscale := clampf(float(sil.get("head_scale", 1.0)), 0.88, 1.15)
	var cw := (0.96 + (chub - 1.0) * 0.18) * cheek * hscale * 0.82
	var hs := hscale * 0.84

	if n < 8 or absf(side_profile_mix) < 0.015:
		return {
			"polygon": base_poly,
			"outline": build_open_head_outline(base_poly, hs, cw)
		}

	var sm := clampf(side_profile_mix, 0.0, 1.0)
	var out := PackedVector2Array()
	out.resize(n)
	for i in range(n):
		var p := base_poly[i]
		var dx := 0.0
		var dy := 0.0
		# Facing-side lower cheek / muzzle gently projects forward like a real feline 3/4 snout!
		if p.x > 0.0 and p.y > -4.0:
			var muzzle_w := clampf(p.x / 18.0, 0.0, 1.0) * sin(clampf((p.y + 4.0) / 22.0, 0.0, 1.0) * PI)
			dx += 3.1 * sm * muzzle_w
			dy += 0.6 * sm * muzzle_w
		# Rear occiput rounds sleekly inward so head doesn't feel flat or overly wide from the side
		elif p.x < -2.0 and p.y > -12.0:
			var rear_w := clampf(-p.x / 20.0, 0.0, 1.0)
			dx += 2.2 * sm * rear_w
		# Far ear (x > 6, y < -14) shifts subtly forward/inward for 3/4 depth perspective!
		if p.y < -14.0:
			if p.x > 6.0:
				dx -= 1.5 * sm
				dy += 0.8 * sm
			elif p.x < -6.0:
				dx += 1.2 * sm
		out[i] = Vector2(p.x + dx, p.y + dy)
	return {
		"polygon": out,
		"outline": build_open_head_outline(out, hs, cw)
	}

## Draws Cyber Egyptian Nemes Crown, Pharaoh Ear Caps, Eye of Horus & Winged Temples aligned to the refined sleek skull!
static func draw_cyber_head_art(canvas: Node2D, skin_dict: Dictionary, head_look_25d: Vector2, side_profile_mix: float) -> void:
	if str(skin_dict.get("art_overlay", "")) != "cyber_egyptian":
		return
	var sil: Dictionary = skin_dict.get("silhouette", {})
	var hs := clampf(float(sil.get("head_scale", 1.0)), 0.88, 1.15)
	var ear_sz := clampf(float(sil.get("ear_size", 1.0)), 0.85, 1.38)
	var ear_pt := clampf(float(sil.get("ear_pointiness", 1.0)), 0.85, 1.45)
	var gold := Color("#E9B24A")
	var cyan := Color("#2AF5E4")
	var ink := Color("#0E0F16", 0.92)

	var s_hs := hs * 0.84
	var ear_px := -head_look_25d.x * 1.1
	var etip_y := (-19.2 - 14.0 * ear_sz * (0.88 + 0.12 * ear_pt)) * 0.84
	var etip_x := 14.8 * s_hs
	for side: float in [-1.0, 1.0]:
		var sx_off := (-1.4 * side_profile_mix) if side > 0.0 else (1.1 * side_profile_mix)
		var ear_cap := PackedVector2Array([
			Vector2(side * (etip_x - 2.0) + ear_px + sx_off, etip_y + 5.6),
			Vector2(side * (etip_x - 0.1) + ear_px + sx_off, etip_y + 0.8),
			Vector2(side * (etip_x + 1.2) + ear_px + sx_off, etip_y + 6.0)
		])
		canvas.draw_colored_polygon(ear_cap, gold)

	var crown := PackedVector2Array([
		Vector2(-21.2 * s_hs, -4.8 * s_hs),
		Vector2(-18.8 * s_hs, -12.6 * s_hs),
		Vector2(-9.5 * s_hs, -17.8 * s_hs),
		Vector2(0.0, -19.2 * s_hs),
		Vector2(9.5 * s_hs, -17.8 * s_hs),
		Vector2(18.8 * s_hs, -12.6 * s_hs),
		Vector2(21.2 * s_hs, -4.8 * s_hs),
		Vector2(11.6 * s_hs, -7.4 * s_hs),
		Vector2(0.0, -9.4 * s_hs),
		Vector2(-11.6 * s_hs, -7.4 * s_hs)
	])
	canvas.draw_colored_polygon(crown, gold)
	canvas.draw_polyline(PackedVector2Array([
		Vector2(-20.4 * s_hs, -5.0 * s_hs), Vector2(-10.8 * s_hs, -7.5 * s_hs),
		Vector2(0.0, -9.5 * s_hs), Vector2(10.8 * s_hs, -7.5 * s_hs), Vector2(20.4 * s_hs, -5.0 * s_hs)
	]), Color(ink.r, ink.g, ink.b, 0.72), 1.0, true)

	var f_off := Vector2(head_look_25d.x * 2.8 + side_profile_mix * 2.4, head_look_25d.y * 1.3)
	var brow := PackedVector2Array([
		Vector2(-6.2, -14.2) + f_off, Vector2(-2.9, -15.3) + f_off, Vector2(0.0, -15.6) + f_off, Vector2(2.9, -15.3) + f_off, Vector2(6.2, -14.2) + f_off
	])
	canvas.draw_polyline(brow, ink, 1.25, true)
	var horus_ring := CatLayerRenderer.ellipse_points(Vector2(0.0, -11.4) + f_off, 4.1, 2.2, 16)
	canvas.draw_polyline(horus_ring + PackedVector2Array([horus_ring[0]]), ink, 1.25, true)
	canvas.draw_circle(Vector2(0.0, -11.4) + f_off, 1.9, Color(cyan.r, cyan.g, cyan.b, 0.98))
	canvas.draw_polyline(PackedVector2Array([
		Vector2(0.0, -9.1) + f_off, Vector2(0.0, -7.0) + f_off, Vector2(-1.1, -6.0) + f_off, Vector2(-1.8, -5.5) + f_off
	]), ink, 1.0, true)

	for side: float in [-1.0, 1.0]:
		canvas.draw_polyline(PackedVector2Array([
			Vector2(side * 11.4, -1.6) + f_off * 0.65, Vector2(side * 15.0, -3.4) + f_off * 0.45, Vector2(side * 17.8, -5.6) + f_off * 0.25
		]), Color(cyan.r, cyan.g, cyan.b, 0.94), 1.35, true)
		canvas.draw_polyline(PackedVector2Array([
			Vector2(side * 11.0, -3.4) + f_off * 0.65, Vector2(side * 14.4, -5.1) + f_off * 0.45, Vector2(side * 17.0, -7.1) + f_off * 0.25
		]), Color(gold.r, gold.g, gold.b, 0.78), 0.85, true)
	canvas.draw_line(Vector2(0.0, -6.2) + f_off, Vector2(0.0, 2.6) + f_off, Color(gold.r, gold.g, gold.b, 0.65), 1.0, true)

## Renders the complete expressive feline face, 3/4-projected eyes/ears/muzzle, anatomical eyelids & headgear!
static func draw_face_and_headgear(canvas: Node2D, rig: CatRig2D, side_profile_mix: float) -> void:
	var skin_dict: Dictionary = rig.skin_dict
	var coat: Dictionary = skin_dict.get("coat", {})
	var sil: Dictionary = skin_dict.get("silhouette", {})
	var out: Color = rig._warm_outline_color()
	var nose := Color(str(coat.get("nose_color", "#F28BA8")))
	var mouth_col := Color(str(coat.get("mouth_color", ""))) if coat.has("mouth_color") else out
	var ear_in := Color(str(coat.get("ear_inner_color", "#F8BBD0")))
	var eye_l := Color(str(coat.get("eye_left_color", "#10B981")))
	var eye_r := Color(str(coat.get("eye_right_color", "#10B981")))
	var ear_style := str(sil.get("ear_style", "pointed"))
	var hs := clampf(float(sil.get("head_scale", 1.0)), 0.88, 1.15) * 0.84
	var ear_sz := clampf(float(sil.get("ear_size", 1.0)), 0.85, 1.38)
	var ear_pt := clampf(float(sil.get("ear_pointiness", 1.0)), 0.85, 1.45)
	var is_cyber := str(skin_dict.get("art_overlay", "")) == "cyber_egyptian"
	var sm := clampf(side_profile_mix, 0.0, 1.0)

	# 2.5D Spherical + 3/4 Locomotion Facing Projection (in Walk/Run/Stalk, face genuinely looks forward along path!)
	var eff_look_x := clampf(rig._head_look_25d.x + sm * 0.58, -1.0, 1.0)
	var p25 := Vector2(rig._head_look_25d.x * 2.9 + sm * 3.8, rig._head_look_25d.y * 1.7)
	var ear_px := -rig._head_look_25d.x * 1.1
	var ear_flat_y := maxf(0.0, rig._ear_mood) * 4.2

	if ear_style != "folded":
		var fl: CatFacialLayer = rig._facial_layer
		var lt := rig._ear_l_twitch * 2.0 + clampf(-rig._radar_ear_bias * 1.3, -1.1, 1.3) + fl.ear_angle_l * 0.22 + fl.ear_radar_l * 0.14
		var rt := rig._ear_r_twitch * 2.0 + clampf(rig._radar_ear_bias * 1.3, -1.1, 1.3) + fl.ear_angle_r * 0.22 + fl.ear_radar_r * 0.14
		var in_tip_y := (-18.4 - 10.6 * ear_sz * (0.88 + 0.12 * ear_pt)) * 0.84 + ear_flat_y
		var rad_ly := absf(fl.ear_radar_l) * 0.06
		var rad_ry := absf(fl.ear_radar_r) * 0.06
		var near_ear_dx := 1.1 * sm
		var far_ear_dx := -1.5 * sm
		var far_ear_in := ear_in.darkened(0.08 * sm)
		# Near (left) inner ear — crisp foreground upright triangle
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(-16.8 * hs + ear_px + near_ear_dx, -11.4 * hs),
			Vector2(-9.6 * hs + ear_px + near_ear_dx, -16.0 * hs),
			Vector2(-14.6 * hs + lt + ear_px + near_ear_dx - ear_flat_y * 0.5, in_tip_y + rad_ly)
		]), ear_in)
		# Far (right) inner ear — gently recessed behind crown in 3/4 side view
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(16.6 * hs + ear_px + far_ear_dx, -11.2 * hs + 0.5 * sm),
			Vector2(9.8 * hs + ear_px + far_ear_dx, -15.8 * hs + 0.5 * sm),
			Vector2(14.6 * hs - rt + ear_px + far_ear_dx + ear_flat_y * 0.5, in_tip_y + rad_ry + 0.8 * sm)
		]), far_ear_in)

	var base_lum := Color(str(coat.get("base_color", "#F59E42"))).get_luminance()
	if not is_cyber and base_lum > 0.36:
		var blush_a := 0.42 if rig.visual_pose in ["head_pat", "belly_roll", "belly_bask", "chin_scratch", "cuddle_nap"] else 0.24
		canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(-11.4, 5.8) + p25, 3.4, 1.9, 12), Color(1.0, 0.55, 0.68, blush_a))
		canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(11.4 - sm * 1.4, 5.8) + p25, 3.4 * (1.0 - sm * 0.22), 1.9, 12), Color(1.0, 0.55, 0.68, blush_a * (1.0 - sm * 0.3)))

	var visual_pose: String = rig.visual_pose
	var pose_frame: Dictionary = rig._pose_frame
	var fl: CatFacialLayer = rig._facial_layer
	var sleep_eye_open := float(pose_frame.get("eye_open_mult", 0.0)) if visual_pose in ["sleep", "cuddle_nap"] else 1.0
	var is_sleep := visual_pose in ["sleep", "cuddle_nap"] and sleep_eye_open < 0.18
	var is_dreamy := visual_pose == "sun_sprawl" or (visual_pose in ["sleep", "cuddle_nap"] and sleep_eye_open >= 0.18)
	var head_pat_open_eyes := (visual_pose == "head_pat" and str(rig.cat_snapshot.get("pet_reaction_variant", "")) in ["head_tilt", "aloof_glance"])
	var is_happy := (visual_pose in ["celebrate_catch", "knead", "groom", "face_wash", "social_groom", "eat", "drink_water", "head_pat", "belly_roll", "belly_bask", "chin_scratch", "rub_edge"]) and not head_pat_open_eyes
	var is_yawn_now := (visual_pose == "yawn") or bool(pose_frame.get("stretch_yawn", false))
	var is_squint_gt := visual_pose in ["use_litter", "scratch_post", "climb_wall", "climb_tree", "sneeze", "scratch_ear", "shake_body"] or is_yawn_now
	var is_embarrassed := visual_pose == "miss_embarrassed"
	var is_dizzy: bool = rig.is_sick
	var is_starry := (not GameManager.thrown_treats.is_empty() or not GameManager.bouncy_balls.is_empty()) and visual_pose == "run"
	var is_wide := visual_pose in ["scared_hide", "chase_mouse", "zoomies", "stalk_mouse", "pounce_prep", "falling", "chase_tail", "play_yarn", "curious_tilt"]
	var is_calm_slit := visual_pose in ["loaf", "perch_window", "perch_high"] and not rig.is_hovered
	var slow_blink_closed := rig._slow_blink_timer > 0.14 and rig._slow_blink_timer < 0.72
	var blink_closed := rig._blink_amt > 0.35 or slow_blink_closed
	var lash_col := Color("#E9B24A") if is_cyber else out

	for idx in range(2):
		var side_s := -1.0 if idx == 0 else 1.0
		# Sleeker eye spacing (7.5px) matching refined skull + 3/4 facing foreshortening on the far (right) eye!
		var ex := side_s * (7.5 - (1.2 * sm if idx == 1 else 0.0)) + p25.x
		var ey := 0.8 + p25.y
		var is_far_eye := (side_s * eff_look_x) > 0.0 if sm > 0.25 else ((side_s * rig._head_look_25d.x) < 0.0)
		var fore_x := (1.0 - maxf(absf(rig._head_look_25d.x) * 0.14, sm * 0.22)) if is_far_eye else 1.0

		if is_dizzy:
			canvas.draw_arc(Vector2(ex, ey), 3.6, 0, PI * 1.6, 12, lash_col, 1.7, true)
			canvas.draw_arc(Vector2(ex, ey), 1.7, 0, PI * 1.4, 8, lash_col, 1.3, true)
		elif is_sleep:
			canvas.draw_arc(Vector2(ex, ey - 0.6), 4.0 * fore_x, 0.14 * PI, 0.86 * PI, 12, lash_col, 1.9, true)
		elif is_dreamy:
			var r_d := 5.1
			canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(ex, ey + 0.9), r_d * fore_x, 2.5, 12), eye_l if idx == 0 else eye_r)
			canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(ex, ey + 1.1), 3.2 * fore_x, 2.0, 12), Color("#0D101A"))
			canvas.draw_line(Vector2(ex - r_d * fore_x, ey - 0.7), Vector2(ex + r_d * fore_x, ey - 0.7), lash_col, 1.7, true)
		elif is_happy or blink_closed:
			canvas.draw_arc(Vector2(ex, ey + 1.8), 4.0 * fore_x, 1.14 * PI, 1.86 * PI, 12, lash_col, 1.9, true)
		elif is_squint_gt:
			canvas.draw_line(Vector2(ex - 3.1 * side_s * fore_x, ey - 2.4), Vector2(ex + 2.8 * side_s * fore_x, ey), lash_col, 1.9, true)
			canvas.draw_line(Vector2(ex + 2.8 * side_s * fore_x, ey), Vector2(ex - 3.1 * side_s * fore_x, ey + 2.4), lash_col, 1.9, true)
		elif is_embarrassed:
			canvas.draw_line(Vector2(ex - 3.8 * fore_x, ey + 0.8), Vector2(ex + 3.8 * fore_x, ey + 0.8), lash_col, 1.9, true)
		else:
			var wink_delta := (fl.asymmetric_wink if idx == 0 else -fl.asymmetric_wink) * 0.45
			var r := (5.8 if is_wide else 5.5) * clampf(0.88 + fl.eye_open * 0.12, 0.86, 1.08)
			var ry_open := r * clampf(fl.eye_open - maxf(0.0, wink_delta), 0.52, 1.06)
			var iris := eye_l if idx == 0 else eye_r
			var pc := Vector2(ex, ey) + rig._pupil_offset * 0.38 + Vector2(sm * 0.75, 0.0)
			canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(ex, ey), r * fore_x, ry_open, 18), iris)
			var glow_col := iris.lightened(0.38)
			glow_col.a = 0.48
			canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(ex, ey + ry_open * 0.34), r * 0.68 * fore_x, ry_open * 0.34, 14), glow_col)
			var pr_y := ry_open * clampf((0.75 if is_wide else 0.69) * fl.pupil_scale, 0.52, 0.84)
			var slit_r := clampf(fl.pupil_slit_ratio, 0.34, 1.0)
			if is_calm_slit:
				slit_r = minf(slit_r, 0.52)
			var pr_x := pr_y * slit_r
			canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(pc, pr_x * fore_x, pr_y, 16), Color("#0D101A"))
			if is_starry:
				canvas.draw_line(Vector2(ex - 2.8, ey), Vector2(ex + 2.8, ey), Color("#FEF08A"), 1.5, true)
				canvas.draw_line(Vector2(ex, ey - 2.8), Vector2(ex, ey + 2.8), Color("#FEF08A"), 1.5, true)
			else:
				canvas.draw_circle(pc + Vector2(pr_x * 0.34 * fore_x, -pr_y * 0.32), pr_y * 0.33, Color.WHITE)
				canvas.draw_circle(pc + Vector2(-pr_x * 0.30 * fore_x, pr_y * 0.32), pr_y * 0.14, Color(1, 1, 1, 0.82))
			var lid_col := Color(str(coat.get("base_color", "#F59E42")))
			if str(coat.get("pattern_type", "solid")) == "tuxedo":
				lid_col = Color(str(coat.get("pattern_primary_color", "#1E293B")))
			var up_amt := clampf(fl.upper_lid + maxf(0.0, wink_delta), 0.0, 0.72)
			if up_amt > 0.14 and not is_wide:
				var lid_y := ey - ry_open + up_amt * ry_open * 0.85
				var lid_poly := PackedVector2Array([
					Vector2(ex - r * fore_x - 0.8, ey - ry_open - 1.0),
					Vector2(ex + r * fore_x + 0.8, ey - ry_open - 1.0),
					Vector2(ex + r * fore_x + 0.5, lid_y),
					Vector2(ex, lid_y + 0.8),
					Vector2(ex - r * fore_x - 0.5, lid_y)
				])
				canvas.draw_colored_polygon(lid_poly, lid_col)
				canvas.draw_polyline(PackedVector2Array([Vector2(ex - r * fore_x, lid_y), Vector2(ex, lid_y + 0.8), Vector2(ex + r * fore_x, lid_y)]), lash_col, 1.3, true)
			var lo_amt := clampf(fl.lower_lid, 0.0, 0.65)
			if lo_amt > 0.16 and not is_wide:
				var lo_y := ey + ry_open - lo_amt * ry_open * 0.65
				var lo_poly := PackedVector2Array([
					Vector2(ex - r * fore_x - 0.5, lo_y),
					Vector2(ex, lo_y - 1.1),
					Vector2(ex + r * fore_x + 0.5, lo_y),
					Vector2(ex + r * fore_x + 0.8, ey + ry_open + 1.0),
					Vector2(ex - r * fore_x - 0.8, ey + ry_open + 1.0)
				])
				canvas.draw_colored_polygon(lo_poly, lid_col)
				canvas.draw_polyline(PackedVector2Array([Vector2(ex - r * fore_x * 0.85, lo_y), Vector2(ex, lo_y - 1.1), Vector2(ex + r * fore_x * 0.85, lo_y)]), lash_col, 1.05, true)

	# Dainty 3/4-projected Nose & Delicate Feline Mouth
	var nc := p25 + Vector2(sm * 1.4, -fl.nose_twitch * 0.85)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-1.9, 5.4) + nc, Vector2(1.9, 5.4) + nc, Vector2(0.0, 7.4) + nc]), nose)
	canvas.draw_circle(Vector2(-0.5, 6.0) + nc, 0.52, Color(1, 1, 1, 0.55))
	if is_yawn_now:
		var j_o := maxf(0.55, fl.jaw_open)
		var t_c := maxf(0.45, fl.tongue_curl)
		canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(0, 9.8 + j_o * 1.1) + nc, 4.1 * (0.75 + j_o * 0.30), 2.3 + j_o * 2.3, 14), Color("#F43F5E"))
		canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(0, 11.4 + j_o * 1.5 - t_c * 0.6) + nc, 2.6, 1.3 + t_c * 0.8, 10), Color("#FDA4AF"))
		canvas.draw_polyline(CatLayerRenderer.ellipse_points(Vector2(0, 9.8 + j_o * 1.1) + nc, 4.1 * (0.75 + j_o * 0.30), 2.3 + j_o * 2.3, 14), mouth_col, 1.25, true)
	elif visual_pose == "blep" or bool(pose_frame.get("wash_licking", false)) or bool(rig._action_frame.get("miss_cover_lick", false)) or (visual_pose == "belly_bask" and sin(rig._time * 0.8) > 0.2):
		canvas.draw_arc(Vector2(-2.0, 8.4) + nc, 2.0, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.2, true)
		canvas.draw_arc(Vector2(2.0, 8.4) + nc, 2.0, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.2, true)
		canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(0, 10.9) + nc, 2.4, 2.7, 10), Color("#FB7185"))
	elif visual_pose in ["eat", "drink_water"]:
		var e_cyc := fmod(rig._pose_elapsed, 1.32)
		if e_cyc < 0.46:
			var lap := absf(sin(rig._time * 16.0))
			canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(0, 9.8) + nc, 2.6, 2.0 + lap * 1.0, 10), Color("#F43F5E"))
			canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(0, 11.4 + lap * 1.3) + nc, 2.0, 2.2, 10), Color("#FB7185"))
		elif e_cyc < 1.02:
			var ch_open := maxf(0.0, sin(rig._time * 13.0))
			if ch_open > 0.35:
				canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(0, 9.4) + nc, 2.4, 1.3 + ch_open * 1.3, 10), Color("#FB7185"))
			else:
				canvas.draw_arc(Vector2(-2.0, 8.3) + nc, 2.0, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.25, true)
				canvas.draw_arc(Vector2(2.0, 8.3) + nc, 2.0, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.25, true)
		else:
			var lk_x := sin(((e_cyc - 1.02) / 0.30) * PI) * 2.2
			canvas.draw_arc(Vector2(-1.9, 8.3) + nc, 1.9, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.2, true)
			canvas.draw_arc(Vector2(1.9, 8.3) + nc, 1.9, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.2, true)
			canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(lk_x, 10.6) + nc, 2.3, 2.1, 10), Color("#FB7185"))
	elif visual_pose in ["scared_hide", "falling", "sneeze"]:
		canvas.draw_circle(Vector2(0, 9.6) + nc, 2.3, Color("#FB7185"))
	else:
		canvas.draw_arc(Vector2(-1.9, 8.3) + nc, 1.9, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.2, true)
		canvas.draw_arc(Vector2(1.9, 8.3) + nc, 1.9, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.2, true)

	# 3-Tier Dynamic 2.5D Whiskers (near cheek sweeping back, far muzzle whiskers subtly foreshortened!)
	var wc := Color(str(coat["whisker_color"])) if coat.has("whisker_color") else Color(out.r, out.g, out.b, 0.50)
	var w_flare := fl.whisker_fan * 0.85
	for side: float in [-1.0, 1.0]:
		var w_scale := (1.0 - sm * 0.28) if side > 0.0 else (1.0 + sm * 0.14)
		var w_start := Vector2(side * (11.2 - (1.4 * sm if side > 0.0 else 0.0)), 4.0) + p25 * 0.85
		canvas.draw_line(w_start, w_start + Vector2(side * 8.6 * w_scale, -1.8 - w_flare), wc, 0.90, true)
		canvas.draw_line(w_start + Vector2(0.0, 1.9), w_start + Vector2(side * 9.4 * w_scale, 1.3 - w_flare * 0.55), wc, 0.92, true)
		canvas.draw_line(w_start + Vector2(-side * 0.4, 3.8), w_start + Vector2(side * 7.8 * w_scale, 4.4 - w_flare * 0.25), wc, 0.82, true)

	if visual_pose == "celebrate_catch":
		canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(9, 12) + nc * 0.4, 7.2, 4.2, 12), Color("#94A3B8"))
		canvas.draw_circle(Vector2(12, 9) + nc * 0.4, 2.5, Color("#F9A8D4"))

	_draw_headgear(canvas, rig.accessories, rig._time, p25)

static func _draw_headgear(canvas: Node2D, accessories: Array, time_sec: float, p25: Vector2) -> void:
	if accessories.has("pixel_shades"):
		canvas.draw_rect(Rect2(-15.5 + p25.x, -3.5 + p25.y, 12.5, 8.0), Color("#111827"), true)
		canvas.draw_rect(Rect2(3.0 + p25.x, -3.5 + p25.y, 12.5, 8.0), Color("#111827"), true)
		canvas.draw_rect(Rect2(-3.0 + p25.x, -1.5 + p25.y, 6.0, 2.2), Color("#111827"), true)
		canvas.draw_rect(Rect2(-13.2 + p25.x, -1.5 + p25.y, 3.2, 1.8), Color.WHITE, true)
		canvas.draw_rect(Rect2(4.8 + p25.x, -1.5 + p25.y, 3.2, 1.8), Color.WHITE, true)
	elif accessories.has("round_glasses"):
		canvas.draw_arc(Vector2(-8.6, 1.2) + p25, 6.0, 0, TAU, 18, Color("#D97706"), 1.7, true)
		canvas.draw_arc(Vector2(8.6, 1.2) + p25, 6.0, 0, TAU, 18, Color("#D97706"), 1.7, true)
		canvas.draw_line(Vector2(-2.6, 1.2) + p25, Vector2(2.6, 1.2) + p25, Color("#D97706"), 1.5, true)

	if accessories.has("orange_hat"):
		canvas.draw_circle(Vector2(0, -25.5), 8.2, Color("#FB923C"))
		canvas.draw_arc(Vector2(0, -25.5), 8.2, 0, TAU, 16, Color("#9A3412"), 1.4, true)
		canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(4.8, -33.0), 4.8, 2.6, 10), Color("#22C55E"))
	elif accessories.has("detective_hat"):
		canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(0, -23.5), 14.5, 7.2, 16), Color("#92400E"))
		canvas.draw_rect(Rect2(-18, -22.5, 36, 4.2), Color("#78350F"), true)
	elif accessories.has("crown_mini"):
		var cr := PackedVector2Array([Vector2(-8.5, -20.5), Vector2(-9.5, -31.5), Vector2(-3.5, -26.0), Vector2(0, -33.5), Vector2(3.5, -26.0), Vector2(9.5, -31.5), Vector2(8.5, -20.5)])
		canvas.draw_colored_polygon(cr, Color("#FACC15"))
		canvas.draw_polyline(cr + PackedVector2Array([cr[0]]), Color("#B45309"), 1.5, true)
	elif accessories.has("leaf_sprout"):
		var sway := sin(time_sec * 4.0) * 2.8
		canvas.draw_line(Vector2(0, -20.5), Vector2(sway * 0.5, -32.0), Color("#16A34A"), 2.0, true)
		canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(-4.8 + sway, -33.0), 5.0, 2.8, 10), Color("#4ADE80"))
		canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(4.8 + sway, -33.0), 5.0, 2.8, 10), Color("#22C55E"))
	elif accessories.has("witch_hat"):
		canvas.draw_colored_polygon(CatLayerRenderer.ellipse_points(Vector2(0, -20.5), 19.0, 4.8, 16), Color("#312E81"))
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(-11, -21.5), Vector2(11, -21.5), Vector2(3.5, -43.0)]), Color("#3730A3"))
		canvas.draw_rect(Rect2(-9, -25.0, 18, 3.2), Color("#F59E0B"), true)
