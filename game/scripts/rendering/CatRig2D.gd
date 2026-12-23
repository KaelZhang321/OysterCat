class_name CatRig2D
extends Node2D

## v0.7.0 Mochi-Chibi Hand-Illustrated 2D Articulated Cat Rig
## Key upgrades inspired by VPet, Shimeji-ee, KuroCat & Neko Atsume (100% original .ocskin pipeline):
## - True 3/4 Perspective 4-Leg Separation (-23, -10, +9, +21 with 5px ground-plane depth & 16% far-leg shading)
##   so ALL FOUR LEGS are unmistakably visible in every walking, running, sitting, eating, & stretching frame!
## - Keyframed Contact -> Down -> Passing -> Up feline gait cycle + head stabilization (eliminates robotic bobbing)
## - Vertical Wall/Window & Cat-Tree Climbing pose (clinging vertically with alternating scrambling paws!)
## - Rich VPet-style micro-animations & 16 expressions: head_pat bliss, belly_roll with 4 waving toe-bean paws,
##   chin_scratch, yawn (wide pink mouth + tongue), sneeze, blep (:p), hind-leg ear scratch, chase_tail spin,
##   upright scratching, litter digging, bowl munching, fish-tank tapping, yarn batting, box peeking & typing desk!

const COAT_SHADER: Shader = preload("res://shaders/cat_coat.gdshader")
const BASE_VISUAL_SCALE := CatConfig.BASE_VISUAL_SCALE

var cat_id: String = ""
var skin_dict: Dictionary = {}
var current_state: String = "idle"
var visual_pose: String = "sit"
var facing_right: bool = true
var accessories: Array = []
var bubble_text: String = ""
var lifecycle_scale: float = 1.0
var is_sick: bool = false
var is_hungry: bool = false
var is_hovered: bool = false
var hover_duration: float = 0.0
var cat_snapshot: Dictionary = {}
var is_traveling: bool = false

var _time: float = 0.0
var _pos_prev: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO
var _facing_scale: float = 1.0
var _visual_facing_sign: float = 1.0
var _prev_facing_right: bool = true
var _turn_timer: float = 0.0
var _turn_switched: bool = true
var _squash: Vector2 = Vector2.ONE
var _squash_vel: Vector2 = Vector2.ZERO
var _head_rot: float = 0.0
var _ear_l_twitch: float = 0.0
var _ear_r_twitch: float = 0.0
var _next_ear_twitch: float = 2.4
var _blink_timer: float = 2.6
var _blink_amt: float = 0.0
var _gait_phase: float = 0.0
var _tail_pts: PackedVector2Array = PackedVector2Array()
var _tail_vels: Array[Vector2] = []
var _bubble_scale: float = 0.0
var _hover_card_alpha: float = 0.0
var _paw_l_press: float = 0.0
var _paw_r_press: float = 0.0
var _pupil_offset: Vector2 = Vector2.ZERO
var _head_look_25d: Vector2 = Vector2.ZERO
var _ear_mood: float = 0.0 # 0=alert, 1=airplane/flattened, -0.4=relaxed
var _pose_elapsed: float = 0.0
var _last_torso_pose: String = ""
var _smoothed_ax: float = 0.0
var _body_profile: Dictionary = {}
var _last_bcs_key: String = ""
# Modular Character Engine Subsystems (Godot 4.8 Sprint 1: Native Skeleton2D + Fixed-Length IK + Appearance Resource)
var appearance_config: CatAppearanceConfig = CatAppearanceConfig.new()
var _gait_ctrl := CatGaitController.new()
var _ik_ctrl := CatIKController.new()
var _foot_placement := CatFootPlacement.new()
var _tail_ctrl := CatTailController.new()
var _pose_ctrl := CatPoseController.new()
var _turn_ctrl := CatTurnController.new()
var _pose_frame: Dictionary = {}
var _turn_frame: Dictionary = {}
var _transition_ctrl := CatTransitionController.new()
var _limb_blender := CatLimbBlender.new()
var _facial_layer := CatFacialLayer.new()
var _body_skin_mesh := CatBodySkinMesh.new()
var _action_dyn := CatActionDynamics.new()
var _action_frame: Dictionary = {}
var _view_state: Dictionary = {}
var _prev_cursor_local: Vector2 = Vector2.ZERO
var _radar_ears: Vector2 = Vector2.ZERO
var _affect_state: Dictionary = {}
var _skeleton_rig: CatSkeletonRig
var debug_motion_overlay: bool = false
var debug_show_skeleton: bool = false
var debug_show_trails: bool = false
var debug_show_collision: bool = false
var debug_show_behavior: bool = false
var _debug_leg_chains: Array = [[], [], [], []]
var _debug_leg_stance: Array[bool] = [true, true, true, true]
var _tail_chase_state: Dictionary = {}
# v5.0 Hildebrand Distance-Coupled 4-Beat Feline Gait & Living Micro-Behavior state
var _stride_dist: float = 0.0
var _walk_blend: float = 0.0
var _gait_mode: String = "walk"
var _slow_blink_timer: float = 0.0
var _slow_blink_cd: float = 3.5
var _radar_ear_bias: float = 0.0
var _purr_amp: float = 0.0
# Live world-space foot X telemetry (synced from sibling IKTargets Marker2D)
var _foot_wx: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _rng := RandomNumberGenerator.new()

var _shadow_node: Node2D
var _body_pivot: Node2D
var _back_acc_node: Node2D
var _tail_outline: Line2D
var _tail_fill: Line2D
var _tail_art_node: Node2D
var _far_limbs_node: Node2D
var _torso_outline: Line2D
var _torso_poly: Polygon2D
var _torso_art_node: Node2D
var _near_limbs_node: Node2D
var _neck_bridge_node: Node2D
var _head_pivot: Node2D
var _torso_base_poly: PackedVector2Array = PackedVector2Array()
var _torso_base_uv: PackedVector2Array = PackedVector2Array()
var _head_outline: Line2D
var _head_poly: Polygon2D
var _head_art_node: Node2D
var _face_node: Node2D
var _head_deco_sprite: Sprite2D
var _head_deco_base_pos: Vector2 = Vector2(0.0, -43.0)
var _head_deco_float_amp: float = 0.0
var _prop_fg_node: Node2D
var _desk_node: Node2D
var _overlay_node: Node2D

var _mat_torso: ShaderMaterial
var _mat_head: ShaderMaterial

func _ready() -> void:
	_rng.randomize()
	_init_tail_chain()
	_build_rig()

func _init_tail_chain() -> void:
	_tail_pts.resize(7)
	_tail_vels.clear()
	for i in range(7):
		_tail_pts[i] = Vector2(-24.0 - i * 5.2, -24.0 - i * 3.8)
		_tail_vels.append(Vector2.ZERO)

func _build_rig() -> void:
	_mat_torso = ShaderMaterial.new()
	_mat_torso.shader = COAT_SHADER
	_mat_torso.set_shader_parameter("part_kind", 0)

	_mat_head = ShaderMaterial.new()
	_mat_head.shader = COAT_SHADER
	_mat_head.set_shader_parameter("part_kind", 1)

	_shadow_node = _DrawProxy.new(Callable(self, "_draw_shadow"))
	add_child(_shadow_node)

	_body_pivot = Node2D.new()
	_body_pivot.name = "Visuals"
	add_child(_body_pivot)

	# Native Godot 4.8 Skeleton2D + Bone2D hierarchy + Sibling IKTargets (Marker2D x4) + AnimationTree!
	_skeleton_rig = CatSkeletonRig.new()
	_skeleton_rig.name = "CharacterSkeleton"
	_body_pivot.add_child(_skeleton_rig)

	_back_acc_node = _DrawProxy.new(Callable(self, "_draw_back_accessories"))
	_body_pivot.add_child(_back_acc_node)

	var tail_curve := Curve.new()
	tail_curve.add_point(Vector2(0.0, 0.72))
	tail_curve.add_point(Vector2(0.55, 1.0))
	tail_curve.add_point(Vector2(0.88, 1.05))
	tail_curve.add_point(Vector2(1.0, 0.65))

	_tail_outline = Line2D.new()
	_tail_outline.width_curve = tail_curve
	_tail_outline.joint_mode = Line2D.LINE_JOINT_ROUND
	_tail_outline.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_tail_outline.end_cap_mode = Line2D.LINE_CAP_ROUND
	_tail_outline.antialiased = true
	_body_pivot.add_child(_tail_outline)

	_tail_fill = Line2D.new()
	_tail_fill.width_curve = tail_curve
	_tail_fill.joint_mode = Line2D.LINE_JOINT_ROUND
	_tail_fill.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_tail_fill.end_cap_mode = Line2D.LINE_CAP_ROUND
	_tail_fill.antialiased = true
	_body_pivot.add_child(_tail_fill)

	_tail_art_node = _DrawProxy.new(Callable(self, "_draw_tail_art"))
	_body_pivot.add_child(_tail_art_node)

	_far_limbs_node = _DrawProxy.new(Callable(self, "_draw_far_limbs"))
	_body_pivot.add_child(_far_limbs_node)

	_torso_outline = Line2D.new()
	_torso_outline.closed = true
	_torso_outline.width = 1.45
	_torso_outline.joint_mode = Line2D.LINE_JOINT_ROUND
	_torso_outline.antialiased = true
	_body_pivot.add_child(_torso_outline)

	_torso_poly = Polygon2D.new()
	_torso_poly.material = _mat_torso
	_torso_poly.antialiased = true
	_body_pivot.add_child(_torso_poly)

	# Seamless organic fur Neck Bridge fusing torso shoulders/chest directly into skull/throat (ZERO shadow-puppet gap!)
	_neck_bridge_node = _DrawProxy.new(Callable(self, "_draw_neck_bridge"))
	_body_pivot.add_child(_neck_bridge_node)

	# Drawn ABOVE neck bridge and synced to _torso_poly.scale/rotation so Cyber Egyptian golden collar wraps over neck seamlessly!
	_torso_art_node = _DrawProxy.new(Callable(self, "_draw_torso_art"))
	_body_pivot.add_child(_torso_art_node)

	_near_limbs_node = _DrawProxy.new(Callable(self, "_draw_near_limbs_and_chest"))
	_body_pivot.add_child(_near_limbs_node)

	_head_pivot = Node2D.new()
	_head_pivot.position = Vector2(4, -57)
	_body_pivot.add_child(_head_pivot)

	_head_outline = Line2D.new()
	# Open chin-neck contour (frames ears/crown/cheeks crisply while letting throat fur flow unbroken into neck!)
	_head_outline.closed = false
	_head_outline.width = 1.45
	_head_outline.joint_mode = Line2D.LINE_JOINT_ROUND
	_head_outline.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_head_outline.end_cap_mode = Line2D.LINE_CAP_ROUND
	_head_outline.antialiased = true
	_head_pivot.add_child(_head_outline)

	_head_poly = Polygon2D.new()
	_head_poly.material = _mat_head
	_head_poly.antialiased = true
	_head_pivot.add_child(_head_poly)

	_head_art_node = _DrawProxy.new(Callable(self, "_draw_head_art"))
	_head_pivot.add_child(_head_art_node)

	_face_node = _DrawProxy.new(Callable(self, "_draw_face_and_headgear"))
	_head_pivot.add_child(_face_node)

	_head_deco_sprite = Sprite2D.new()
	_head_deco_sprite.visible = false
	_head_deco_sprite.centered = true
	_head_pivot.add_child(_head_deco_sprite)

	_prop_fg_node = _DrawProxy.new(Callable(self, "_draw_eating_dish_prop"))
	_body_pivot.add_child(_prop_fg_node)

	_desk_node = _DrawProxy.new(Callable(self, "_draw_typing_desk"))
	_desk_node.visible = false
	add_child(_desk_node)

	_overlay_node = _DrawProxy.new(Callable(self, "_draw_screen_overlay"))
	add_child(_overlay_node)

	_rebuild_head_mesh()
	_rebuild_torso_mesh("sit")

func apply_skin(skin: Dictionary) -> void:
	if skin.is_empty():
		return
	skin_dict = skin
	var coat: Dictionary = skin.get("coat", {})
	var pat_idx := SkinSpec.VALID_PATTERNS.find(str(coat.get("pattern_type", "solid")))
	if pat_idx < 0:
		pat_idx = 0

	var c_base := Color(str(coat.get("base_color", "#F59E42")))
	var c_shade := Color(str(coat.get("body_shade_color", ""))) if coat.has("body_shade_color") else c_base.darkened(0.16)
	var c_belly := Color(str(coat.get("belly_color", "#FFF6EB")))
	var c_pri := Color(str(coat.get("pattern_primary_color", "#C45D14")))
	var c_sec := Color(str(coat.get("pattern_secondary_color", "#FFFFFF")))
	var c_out := _warm_outline_color()

	for mat in [_mat_torso, _mat_head]:
		mat.set_shader_parameter("base_color", c_base)
		mat.set_shader_parameter("shade_color", c_shade)
		mat.set_shader_parameter("belly_color", c_belly)
		mat.set_shader_parameter("pattern_primary", c_pri)
		mat.set_shader_parameter("pattern_secondary", c_sec)
		mat.set_shader_parameter("pattern_type", pat_idx)
		mat.set_shader_parameter("pattern_scale", float(coat.get("pattern_scale", 1.0)))
		mat.set_shader_parameter("pattern_seed", float(coat.get("pattern_seed", 1.0)))

	var is_cyber_skin := str(skin.get("art_overlay", "")) == "cyber_egyptian"
	var soft_out := c_out if is_cyber_skin else c_base.darkened(0.46).lerp(c_out, 0.50)
	_torso_outline.default_color = soft_out
	_head_outline.default_color = soft_out
	_tail_outline.default_color = soft_out
	_torso_outline.width = 0.95 if is_cyber_skin else 1.50
	_head_outline.width = 0.95 if is_cyber_skin else 1.50
	var pat_name := str(coat.get("pattern_type", "solid"))
	_tail_fill.default_color = c_pri if pat_name == "siamese" else c_base

	# Optional floating head-top decoration sprite (e.g. Kael's Holographic Cyber Pyramid!)
	var deco: Dictionary = skin.get("head_decoration", {})
	if not deco.is_empty() and not str(deco.get("texture", "")).is_empty():
		var tex_path := str(deco["texture"])
		var tex: Texture2D = load(tex_path)
		if tex != null:
			_head_deco_sprite.texture = tex
			var sc := float(deco.get("scale", 0.088))
			_head_deco_sprite.scale = Vector2(sc, sc)
			_head_deco_base_pos = Vector2(float(deco.get("offset_x", 0.0)), float(deco.get("offset_y", -43.0)))
			_head_deco_float_amp = float(deco.get("float_amp", 2.4))
			_head_deco_sprite.position = _head_deco_base_pos
			_head_deco_sprite.visible = true
		else:
			_head_deco_sprite.visible = false
	else:
		_head_deco_sprite.visible = false

	_body_profile = SkinSpec.resolve_body_profile(skin_dict, float(cat_snapshot.get("body_condition", 5.0)), str(cat_snapshot.get("body_type_override", "auto")))
	appearance_config = CatAppearanceConfig.from_body_profile(_body_profile, skin_dict)
	_rebuild_head_mesh()
	_rebuild_torso_mesh(_torso_pose_for(visual_pose))
	for dn in [_shadow_node, _back_acc_node, _tail_art_node, _far_limbs_node, _torso_art_node, _near_limbs_node, _neck_bridge_node, _head_art_node, _face_node, _prop_fg_node, _desk_node, _overlay_node]:
		if dn != null:
			dn.queue_redraw()

func _warm_outline_color() -> Color:
	var coat: Dictionary = skin_dict.get("coat", {})
	var raw := Color(str(coat.get("outline_color", "#3A2B2C")))
	if bool(coat.get("preserve_outline", false)) or raw.a < 0.99:
		return raw
	return raw.lerp(Color("#362628"), 0.22)

func _paw_fill_color() -> Color:
	var coat: Dictionary = skin_dict.get("coat", {})
	if coat.has("paw_color"):
		return Color(str(coat["paw_color"]))
	return _coat_color("base_color", "#F59E42")

func _coat_color(key: String, fallback: String) -> Color:
	return Color(str(skin_dict.get("coat", {}).get(key, fallback)))

## Determines which anatomical zone the user clicked/petted (VPet-inspired!)
func hit_zone_for_point(world_pos: Vector2) -> String:
	var local := (world_pos - position) / maxf(0.1, lifecycle_scale)
	var lx := local.x * signf(_facing_scale)
	var ly := local.y
	if visual_pose == "typing_desk":
		return "head"
	# Tail zone (behind rump)
	if lx < -22.0 and ly > -46.0:
		return "tail"
	# Head & Chin zones relative to head_pivot
	var hp := _head_pivot.position
	if Vector2(lx - hp.x, ly - hp.y).length() < 30.0:
		if ly > hp.y + 11.0:
			return "chin"
		return "head"
	# Lower chest / belly zone
	return "belly"

func _rebuild_head_mesh() -> void:
	var sil: Dictionary = skin_dict.get("silhouette", {})
	var chub := clampf(float(sil.get("body_chubbiness", 1.0)), 0.85, 1.25)
	var cheek := clampf(float(sil.get("cheek_fullness", 1.0)), 0.82, 1.2)
	var hscale := clampf(float(sil.get("head_scale", 1.0)), 0.88, 1.15)
	var ear_sz := clampf(float(sil.get("ear_size", 1.0)), 0.85, 1.38)
	var ear_pt := clampf(float(sil.get("ear_pointiness", 1.0)), 0.85, 1.45)
	var ear_style := str(sil.get("ear_style", "pointed"))
	# Harmonized proportions (v4.0): refined sleek head (width 46px vs torso 52-64px -> ZERO bobblehead!)
	var cw := (0.98 + (chub - 1.0) * 0.22) * cheek * hscale * 0.84
	var hs := hscale * 0.85

	var pts: Array[Vector2] = [
		Vector2(-8.2 * hs, -18.2 * hs),
		Vector2(0.0, -19.2 * hs),
		Vector2(8.2 * hs, -18.2 * hs)
	]

	var etip_y := (-18.5 - 12.2 * ear_sz * (0.88 + 0.12 * ear_pt)) * 0.85
	var emid_y := (-18.0 - 5.2 * ear_sz) * 0.85
	var etip_x := 18.8 * hs
	var eout_x := 23.6 * hs

	if ear_style == "folded":
		pts.append_array([Vector2(15.5 * hs, -19.5 * hs), Vector2(24.5 * hs, -13.0 * hs), Vector2(24.0 * hs, -7.2 * hs)])
	elif ear_style == "rounded":
		pts.append_array([Vector2(11.8 * hs, emid_y), Vector2(etip_x, etip_y + 2.4), Vector2(eout_x, -17.5 * hs), Vector2(25.2 * hs, -8.0 * hs)])
	else:
		pts.append_array([Vector2(11.2 * hs, emid_y), Vector2(etip_x, etip_y), Vector2(eout_x, -16.8 * hs), Vector2(25.2 * hs, -7.6 * hs)])

	pts.append_array([
		Vector2(28.0 * cw, 2.2 * hs),
		Vector2(25.8 * cw, 11.2 * hs),
		Vector2(18.5 * cw, 17.2 * hs),
		Vector2(9.2 * cw, 19.6 * hs),
		Vector2(0.0, 20.2 * hs),
		Vector2(-9.2 * cw, 19.6 * hs),
		Vector2(-18.5 * cw, 17.2 * hs),
		Vector2(-25.8 * cw, 11.2 * hs),
		Vector2(-28.0 * cw, 2.2 * hs)
	])

	if ear_style == "folded":
		pts.append_array([Vector2(-24.0 * hs, -7.2 * hs), Vector2(-24.5 * hs, -13.0 * hs), Vector2(-15.5 * hs, -19.5 * hs)])
	elif ear_style == "rounded":
		pts.append_array([Vector2(-25.2 * hs, -8.0 * hs), Vector2(-eout_x, -17.5 * hs), Vector2(-etip_x, etip_y + 2.4), Vector2(-11.8 * hs, emid_y)])
	else:
		pts.append_array([Vector2(-25.2 * hs, -7.6 * hs), Vector2(-eout_x, -16.8 * hs), Vector2(-etip_x, etip_y), Vector2(-11.2 * hs, emid_y)])

	var smooth := _catmull_rom_closed(pts, 4)
	_head_poly.polygon = smooth
	_head_poly.uv = _compute_bounds_uv(smooth)
	# Build open head contour (left cheek -> left ear -> crown -> right ear -> right cheek), leaving lower throat seam soft & unbroken!
	var open_pts := PackedVector2Array()
	var n_sm := smooth.size()
	var split_idx := 0
	for i in range(n_sm):
		if smooth[i].y > smooth[split_idx].y:
			split_idx = i
	for step_k in range(n_sm):
		var idx := (split_idx + step_k) % n_sm
		var pt := smooth[idx]
		# Omit the central chin-neck overlap arc so head & neck fur merge organically without a sticker cutout line!
		if pt.y > 14.2 * hs and absf(pt.x) < 12.2 * cw:
			continue
		open_pts.append(pt)
	_head_outline.points = open_pts

func _torso_pose_for(vpose: String) -> String:
	var life_tp := _pose_ctrl.resolve_torso_pose(vpose, _pose_elapsed, float(cat_snapshot.get("state_timer", 5.0)))
	if not life_tp.is_empty():
		return life_tp
	match vpose:
		"walk", "run", "zoomies", "chase_mouse", "celebrate_catch", "falling":
			return "walk"
		"chase_tail":
			return "chase_tail_c"
		"sun_sprawl":
			return "sun_sprawl"
		"climb_wall", "climb_tree":
			return "climb_vertical"
		"belly_roll", "belly_bask", "bunny_kick":
			return "belly_up"
		"scratch_post":
			return "upright_scratch"
		"eat", "drink_water":
			return "eat_lean"
		"use_litter":
			return "litter_crouch"
		"loaf", "ride_vacuum":
			return "loaf"
		"sleep", "cuddle_nap":
			return "sleep"
		"stretch":
			return "stretch"
		"stalk_mouse", "pounce_prep":
			return "stalk"
		"picked_up":
			return "picked_up"
		"scared_hide":
			return "scared"
		"play_box":
			return "box"
		"typing_desk":
			return "typing"
		_:
			return "sit"

func _rebuild_torso_mesh(tp: String) -> void:
	_last_torso_pose = tp
	var sil: Dictionary = skin_dict.get("silhouette", {})
	var chub := clampf(float(sil.get("body_chubbiness", 1.0)), 0.85, 1.25)
	if _body_profile.is_empty():
		_body_profile = SkinSpec.resolve_body_profile(skin_dict, 5.0, "auto")
	var tlen: float = float(_body_profile.get("torso_len", 1.0))
	var nlen: float = float(_body_profile.get("neck_len", 1.0))
	var wtuck: float = float(_body_profile.get("waist_tuck", 1.0))
	var llen: float = float(_body_profile.get("leg_len", 1.0))
	var pouch: float = float(_body_profile.get("belly_pouch", 1.0))
	var sit_w: float = float(_body_profile.get("sit_slender", 1.0))
	var pts: Array[Vector2] = []

	match tp:
		"sit", "typing":
			# v6.0 True Bastet / Real-Cat Tapered Pear Silhouette (slender neck -> sloping shoulders -> full rounded haunches!)
			var top_y := -56.0 - (nlen - 1.0) * 14.0
			pts = [
				Vector2(12.2 * sit_w, top_y),
				Vector2(18.8 * sit_w, -42.0),
				Vector2(24.0 * sit_w, -22.0),
				Vector2(20.5 * sit_w, -5.0),
				Vector2(0.0, -2.5),
				Vector2(-22.5 * sit_w, -5.0),
				Vector2(-26.5 * sit_w, -21.0),
				Vector2(-19.5 * sit_w, -42.0),
				Vector2(-12.2 * sit_w, top_y)
			]
		"sun_sprawl":
			# Cozy relaxed side-lying basking sprawl ("侧躺摊大饼晒太阳")
			pts = [
				Vector2(-35.0 * tlen, -14.0), Vector2(-18.0 * tlen, -23.5 * pouch), Vector2(10.0 * tlen, -23.0 * pouch),
				Vector2(29.0 * tlen, -15.0), Vector2(27.0 * tlen, -3.5), Vector2(0.0, -2.0), Vector2(-33.0 * tlen, -3.5)
			]
		"chase_tail_c":
			# Playful curled C-crouch swatting own tail (ZERO weird left-right flipping!)
			pts = [
				Vector2(-26.0, -34.0), Vector2(-8.0, -45.0 * chub), Vector2(14.0, -41.0),
				Vector2(24.0, -27.0), Vector2(16.0, -15.0), Vector2(-12.0, -15.0), Vector2(-27.0, -22.0)
			]
		"climb_vertical":
			pts = [
				Vector2(-2.0, -60.0), Vector2(13.5, -56.0), Vector2(14.5, -36.0),
				Vector2(12.0, -17.0), Vector2(4.0, -6.0), Vector2(-11.5, -9.0),
				Vector2(-18.0 * chub, -26.0), Vector2(-16.5 * chub, -46.0)
			]
		"belly_up":
			# Elongated cozy belly-up lounging sprawl ("四脚朝天仰躺露肚皮")
			pts = [
				Vector2(-32.0 * tlen, -14.0), Vector2(-18.0 * tlen, -25.5 * pouch), Vector2(16.0 * tlen, -26.0 * pouch),
				Vector2(30.0 * tlen, -15.0), Vector2(27.0 * tlen, -3.5), Vector2(0.0, -2.0), Vector2(-29.0 * tlen, -3.5)
			]
		"upright_scratch":
			pts = [
				Vector2(2.0, -66.0), Vector2(16.0, -58.0), Vector2(20.5 * chub, -36.0),
				Vector2(19.5 * chub, -18.0), Vector2(10.0 * chub, -8.0), Vector2(-13.0 * chub, -10.0),
				Vector2(-21.5 * chub, -26.0), Vector2(-15.0 * chub, -48.0), Vector2(-6.0, -62.0)
			]
		"walk":
			# v6.0 True Anatomical Feline S-Curve Torso (sculpted neck root -> withers -> supple back -> rounded croup -> tucked waist / primordial pouch -> proud chest!)
			var hx := 35.5 * tlen
			var leg_lift := (llen - 1.0) * 14.0
			var back_mid := -51.5 - leg_lift - (pouch - 1.0) * 3.0
			var croup_y := -52.5 - leg_lift
			var withers_y := -53.0 - leg_lift
			var neck_y := -55.5 - leg_lift - (nlen - 1.0) * 8.0
			var chest_bot := -27.5 - leg_lift + (pouch - 1.0) * 3.2
			var waist_y := -25.8 - leg_lift - (wtuck - 0.85) * 4.5 + (pouch - 1.0) * 4.2
			var haunch_bot := -27.5 - leg_lift + (pouch - 1.0) * 2.5
			pts = [
				Vector2(-hx * 0.92, croup_y + 7.5),                     # Upper rump / tail base
				Vector2(-hx * 0.48, croup_y),                           # Rounded muscular croup
				Vector2(hx * 0.02, back_mid + 1.5),                     # Supple dipped mid-spine
				Vector2(hx * 0.46, withers_y),                          # Proud feline shoulder withers
				Vector2(hx * 0.78, neck_y + 1.5),                       # Sculpted rising neck crest
				Vector2(hx * 0.94, lerpf(neck_y, chest_bot, 0.46)),     # Smooth throat / upper chest curve
				Vector2(hx * 0.90, chest_bot - 5.5),                    # Proud rounded lower chest (NEVER spikes downward!)
				Vector2(hx * 0.56, chest_bot),                          # Ribcage base
				Vector2(-hx * 0.14, waist_y),                           # Tucked feline waist (or soft ginger primordial pouch!)
				Vector2(-hx * 0.72, haunch_bot),                        # Rounded thigh bottom
				Vector2(-hx * 0.96, haunch_bot - 9.0)                   # Rear haunch curve
			]
		"eat_lean":
			# Authentic low crouched feline feeding silhouette (folded rear haunches -> sloped shoulders dipping toward bowl!)
			pts = [
				Vector2(-28.5 * tlen, -26.0), Vector2(-14.0 * tlen, -36.5 * pouch), Vector2(6.0 * tlen, -34.0),
				Vector2(22.5 * tlen, -24.5), Vector2(21.5 * tlen, -13.5), Vector2(3.0 * tlen, -12.5 + (pouch - 1.0) * 2.5),
				Vector2(-19.5 * tlen, -11.5), Vector2(-30.0 * tlen, -17.5)
			]
		"litter_crouch":
			pts = [
				Vector2(-24.0, -32.0), Vector2(-5.0, -39.0 * pouch), Vector2(15.0, -36.0),
				Vector2(23.0, -24.0), Vector2(16.0, -14.0), Vector2(-15.0, -14.0), Vector2(-26.0, -21.0)
			]
		"loaf":
			var lb := clampf(pouch, 0.86, 1.24)
			pts = [
				Vector2(-25.0 * tlen, -30.0), Vector2(-6.0 * tlen, -41.0 * lb), Vector2(16.0 * tlen, -39.5 * lb),
				Vector2(30.0 * lb, -25.0), Vector2(31.0 * lb, -9.0), Vector2(20.0 * lb, -2.0),
				Vector2(-16.0 * lb, -2.0), Vector2(-30.0 * lb, -9.0), Vector2(-30.5 * lb, -21.0)
			]
		"sleep":
			var sb := clampf(pouch, 0.86, 1.24)
			pts = [
				Vector2(-29.0 * tlen, -23.0), Vector2(-12.0 * tlen, -38.0 * sb), Vector2(12.0 * tlen, -37.0 * sb),
				Vector2(30.0 * sb, -22.0), Vector2(32.0 * sb, -8.0), Vector2(18.0 * sb, -1.5),
				Vector2(-18.0 * sb, -1.5), Vector2(-31.5 * sb, -10.0)
			]
		"stretch":
			pts = [
				Vector2(-26.0 * tlen, -48.0), Vector2(-12.0 * tlen, -51.0), Vector2(4.0 * tlen, -35.0),
				Vector2(20.0 * tlen, -25.0), Vector2(28.0 * tlen, -16.0), Vector2(18.0 * tlen, -10.0),
				Vector2(-2.0 * tlen, -17.0), Vector2(-22.0 * tlen, -27.0), Vector2(-30.0 * tlen, -38.0)
			]
		"stalk":
			pts = [
				Vector2(-27.0 * tlen, -35.0), Vector2(-10.0 * tlen, -38.5), Vector2(12.0 * tlen, -31.0),
				Vector2(28.0 * tlen, -24.0), Vector2(24.0 * tlen, -14.5), Vector2(2.0 * tlen, -13.5),
				Vector2(-22.0 * tlen, -16.0), Vector2(-31.0 * tlen, -25.0)
			]
		"picked_up":
			pts = [
				Vector2(-12.0, -60.0), Vector2(12.0, -60.0), Vector2(18.0 * chub, -36.0),
				Vector2(19.5 * chub, -12.0), Vector2(11.0, 0.0), Vector2(-11.0, 0.0),
				Vector2(-19.5 * chub, -12.0), Vector2(-18.0 * chub, -36.0)
			]
		"scared":
			pts = [
				Vector2(-24.0, -40.0), Vector2(-4.0, -56.0), Vector2(16.0, -48.0),
				Vector2(26.0, -34.0), Vector2(20.0, -24.0), Vector2(-2.0, -32.0),
				Vector2(-20.0, -25.0), Vector2(-28.0, -32.0)
			]
		"box":
			pts = [Vector2(-19.0, -42.0), Vector2(19.0, -42.0), Vector2(23.0, -18.0), Vector2(-23.0, -18.0)]

	var smooth := _catmull_rom_closed(pts, 3)
	var morphed := _transition_ctrl.set_target_polygon(smooth, tp, _torso_poly.polygon.is_empty())
	_torso_base_poly = morphed
	_torso_base_uv = _compute_bounds_uv(morphed)
	_torso_poly.polygon = morphed
	_torso_poly.uv = _torso_base_uv
	_torso_outline.points = morphed
	_body_skin_mesh.bind_weights(_torso_base_poly, _torso_poly, _skeleton_rig)
	var pkind := 1 if tp in ["sit", "typing", "upright_scratch", "picked_up"] else (2 if tp == "belly_up" else 0)
	_mat_torso.set_shader_parameter("pose_kind", pkind)

func trigger_squash_impulse(impulse: Vector2) -> void:
	_squash_vel += impulse

func _resolve_visual_pose(cat: Dictionary) -> String:
	var st := str(cat["state"])
	if st == "vault_onto_perch":
		is_traveling = true
		return "falling"
	if st in ["approach_window_climb", "approach_tree_climb"]:
		is_traveling = true
		return "walk"
	if st in ["climb_wall", "climb_tree", "picked_up", "falling", "typing_desk", "pounce_prep", "chase_mouse", "zoomies", "run", "walk", "celebrate_catch", "scared_hide", "stalk_mouse", "belly_roll", "belly_bask", "bunny_kick", "sun_sprawl", "face_wash", "head_pat", "chin_scratch", "yawn", "sneeze", "blep", "scratch_ear", "chase_tail", "knead"]:
		is_traveling = (st in ["walk", "run", "zoomies", "chase_mouse", "celebrate_catch"])
		return st

	var dist_x := absf(float(cat.get("target_x", cat["x"])) - float(cat["x"]))
	var phys_speed := absf(float(cat.get("vx", 0.0)))
	# Clean hysteresis prevents walk <-> sit pose flicker near arrival!
	var enter_travel := (dist_x > 13.0 or phys_speed > 24.0)
	var stay_travel := is_traveling and (dist_x > 5.5 or phys_speed > 8.5)
	if (enter_travel or stay_travel) and st != "ride_vacuum":
		is_traveling = true
		return "run" if (phys_speed > 132.0 or (st in ["eat", "play_box"] and dist_x > 180.0)) else "walk"

	is_traveling = false
	return st

func sync_from_model(cat: Dictionary, floor_y: float, dt: float, cursor_local: Vector2, typing_pulse: float, typing_left: bool) -> void:
	_time += dt
	cat_snapshot = cat
	cat_id = str(cat["id"])
	current_state = str(cat["state"])
	var prev_vpose := visual_pose
	visual_pose = _resolve_visual_pose(cat)
	facing_right = bool(cat.get("facing_right", true))
	accessories = cat.get("accessories", [])
	bubble_text = str(cat.get("bubble", ""))
	is_sick = bool(cat.get("is_sick", false))
	is_hungry = float(cat["needs"]["hunger"]) < 25.0

	var age_days := float(int(Time.get_unix_time_from_system()) - int(cat.get("adopted_unix", 0))) / 86400.0
	var age_mult := 0.86 if age_days < 3.0 else (0.94 if age_days < 10.0 else 1.0)
	var stage_head_bias := 1.06 if age_days < 3.0 else (0.98 if age_days < 10.0 else 1.0)
	lifecycle_scale = age_mult * BASE_VISUAL_SCALE
	var h_ratio := float(_body_profile.get("head_ratio", 1.0)) * stage_head_bias
	_head_pivot.scale = _head_pivot.scale.lerp(Vector2(h_ratio, h_ratio), clampf(dt * 8.0, 0.0, 1.0))

	var bcs_val := float(cat.get("body_condition", 5.0))
	var btype_ovr := str(cat.get("body_type_override", "auto"))
	var bcs_key := "%s_%.1f" % [btype_ovr, snappedf(bcs_val, 0.2)]
	var new_tp := _torso_pose_for(visual_pose)
	if bcs_key != _last_bcs_key or _body_profile.is_empty():
		_last_bcs_key = bcs_key
		_body_profile = SkinSpec.resolve_body_profile(skin_dict, bcs_val, btype_ovr)
		appearance_config = CatAppearanceConfig.from_body_profile(_body_profile, skin_dict)
		_rebuild_torso_mesh(new_tp)
	elif new_tp != _last_torso_pose:
		_rebuild_torso_mesh(new_tp)
	if prev_vpose != visual_pose:
		_pose_elapsed = 0.0
		if visual_pose == "chase_tail":
			_gait_ctrl.reset_tail_chase()
		if visual_pose in ["chase_mouse", "zoomies", "scared_hide", "scratch_post", "sneeze"]:
			trigger_squash_impulse(Vector2(-0.75, 0.95))
		elif visual_pose in ["sleep", "loaf", "play_box", "eat", "head_pat", "belly_roll", "belly_bask", "sun_sprawl"]:
			trigger_squash_impulse(Vector2(0.85, -0.75))
	else:
		_pose_elapsed += dt
		# Trigger multi-stage life-action torso transitions (BellyUp lower/side_lie/roll/recover & Sleep lie_down/curl/wake)
		if _pose_ctrl.is_life_action(visual_pose) and _last_torso_pose != _torso_pose_for(visual_pose):
			_rebuild_torso_mesh(_torso_pose_for(visual_pose))

	# Smooth easeInOut torso silhouette morphing & Unity-style IK/FK limb blending (ZERO 1-frame snap!)
	_limb_blender.notify_pose_change(new_tp)
	_limb_blender.step(dt)
	if _transition_ctrl.is_transitioning():
		var m_poly := _transition_ctrl.step(dt)
		_torso_base_poly = m_poly
		_torso_base_uv = _compute_bounds_uv(m_poly)
		_torso_poly.polygon = m_poly
		_torso_poly.uv = _torso_base_uv
		_torso_outline.points = m_poly

	var phys_vx := float(cat.get("vx", 0.0))
	var phys_vy := float(cat.get("vy", 0.0))
	var phys_ax := float(cat.get("ax", 0.0))
	var is_airborne := (not bool(cat.get("is_grounded", true))) and (not visual_pose in ["picked_up", "climb_wall", "climb_tree"])

	# Smooth 60Hz -> 120Hz ProMotion physics-interpolated rendering position (ZERO high-refresh judder!)
	var interp_alpha := 1.0 if (DisplayServer.get_name() == "headless" or (GameManager != null and GameManager.debug_paused)) else clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	position = compute_interpolated_pos(cat, floor_y, interp_alpha)
	_velocity = Vector2(phys_vx, -phys_vy)
	_pos_prev = position

	if is_hovered:
		hover_duration += dt
	else:
		hover_duration = 0.0
	_hover_card_alpha = lerpf(_hover_card_alpha, 1.0 if hover_duration >= 0.32 else 0.0, clampf(dt * 12.0, 0.0, 1.0))

	# Overdamped soft squash spring (silky settle with ZERO micro-wobble!)
	var force := (Vector2.ONE - _squash) * 130.0 - _squash_vel * 22.0
	_squash_vel += force * dt
	_squash += _squash_vel * dt
	_squash = Vector2(clampf(_squash.x, 0.80, 1.22), clampf(_squash.y, 0.80, 1.22))

	# Multi-Phase 5-Stage Spatial Footwork Turnaround (Sprint 3 CatTurnController: look -> front_step -> midpoint -> hind_step -> tail_follow!)
	var turn_dur: float = float(CatConfig.ANIMATION["turn_duration"])
	var desired_right := facing_right
	if visual_pose in ["typing_desk", "play_box", "picked_up"]:
		desired_right = true

	_turn_frame = _turn_ctrl.step(dt, desired_right, turn_dur)
	_prev_facing_right = _turn_ctrl.desired_right
	_turn_timer = _turn_ctrl.turn_timer
	_turn_switched = _turn_ctrl.switched
	_visual_facing_sign = float(_turn_frame["facing_sign"])
	_facing_scale = float(_turn_frame["facing_scale"])
	var turn_head_lead := float(_turn_frame["head_lead_25d"])
	if bool(_turn_frame["started_turn"]):
		trigger_squash_impulse(Vector2(-0.85, 0.95))
	if bool(_turn_frame["midpoint_flipped"]):
		_foot_placement.reset()
		if _skeleton_rig != null:
			CatIKController.sync_skeleton_two_bone_ik_flip(_skeleton_rig.skeleton, _visual_facing_sign < 0.0)
		trigger_squash_impulse(Vector2(1.05, -0.85))
		_tail_ctrl.apply_turn_impulse(1.0)

	# Delegate locomotion timing to unified CatGaitController + keep legacy mirror fields synced
	var is_gallop := visual_pose in ["run", "zoomies", "chase_mouse"]
	var is_walking := visual_pose in ["walk", "celebrate_catch"] or is_gallop
	var is_climbing := visual_pose in ["climb_wall", "climb_tree"]
	var spd := absf(phys_vx)
	_gait_ctrl.stride_dist = _stride_dist
	_gait_ctrl.walk_blend = _walk_blend
	_gait_ctrl.gait_mode = _gait_mode
	if is_climbing:
		_gait_phase += dt * clampf(absf(phys_vy) * 0.058, 3.8, 8.5)
	elif is_walking and not is_airborne and spd > 4.0:
		_gait_phase += dt * clampf(spd * 0.055, 2.4, 12.0)
	_gait_ctrl.step(dt, phys_vx, is_walking and not is_climbing, is_gallop, is_airborne, lifecycle_scale)
	_stride_dist = _gait_ctrl.stride_dist
	_walk_blend = _gait_ctrl.walk_blend
	_gait_mode = _gait_ctrl.gait_mode
	_sync_live_ik_and_skeleton(is_walking, is_airborne, phys_vx, is_climbing)
	if _skeleton_rig != null:
		_skeleton_rig.travel_state(visual_pose, _gait_mode)

	# Single-Source 2D Affective State Engine (Valence x Arousal -> conflict-free Ears, Tail, Pupils & Piloerection!)
	_affect_state = CatAffectSystem.evaluate(cat, visual_pose)

	# Module 3: Full-Action Anticipation -> Launch -> Absorb -> Settle Micro-Rhythm Dynamics!
	_action_frame = _action_dyn.step(dt, visual_pose, is_airborne, phys_vx, phys_vy, cat)
	if bool(_action_frame.get("just_landed", false)):
		_body_skin_mesh.trigger_landing_impact(float(_action_frame.get("landing_impact", 180.0)))
		trigger_squash_impulse(Vector2(1.15, -1.25))
	if bool(_action_frame.get("trigger_brake_tail", false)):
		_tail_ctrl.apply_turn_impulse(-0.55)
	_body_skin_mesh.step_dynamics(dt)

	# Calm natural breathing (deeper soothing swell when purring — ZERO high-frequency pixel shaking!)
	var breath := sin(_time * 1.75) * float(CatConfig.ANIMATION["breathing_amp"]) * (1.0 + _purr_amp * 0.65)

	# Module 5: Unilateral Acoustic Radar Ears (sudden motion burst swivels ONLY stimulus-side ear 26..38 deg!)
	if _prev_cursor_local == Vector2.ZERO:
		_prev_cursor_local = cursor_local
	_radar_ears = CatHabitMemory.evaluate_unilateral_radar_ears(
		cursor_local, _prev_cursor_local, dt, position, _visual_facing_sign, _radar_ears.x, _radar_ears.y
	)
	_prev_cursor_local = cursor_local

	# Module 4: Anatomical Facial Micro-Animation Layer (independent upper/lower lids, slit<->round pupils, 3-tier whiskers, unilateral radar ears!)
	var amb_bright := float(cat.get("ambient_brightness", 0.88 if visual_pose == "sun_sprawl" else 0.52))
	_facial_layer.step(dt, visual_pose, is_sick, is_hungry, is_hovered, _affect_state, amb_bright, breath, _radar_ears.x, _radar_ears.y)

	# Module 1: True 2.5D Five-Viewpoint Perspective Morphing & Dynamic Limb Z-Order Parity!
	_view_state = CatViewMorpher.evaluate(_turn_frame, _head_look_25d, _torso_pose_for(visual_pose), visual_pose)
	_mat_torso.set_shader_parameter("yaw_scroll", float(_view_state.get("uv_yaw_scroll", 0.0)))
	if _far_limbs_node != null:
		_far_limbs_node.z_index = 1 if bool(_view_state.get("limb_z_swapped", false)) else 0

	# Target-Driven 5-Phase Tail Chase (Spec Section 4.2: tracks actual live spring-tail tip!)
	if visual_pose == "chase_tail" and _tail_pts.size() >= 7:
		_tail_chase_state = _gait_ctrl.step_tail_chase(dt, _head_pivot.position, _tail_pts[6])

	# Smoothly blend ear posture from single-source CatAffectSystem (-0.35 relaxed .. 0.68 airplane .. 1.0 pins)
	var target_ear_mood := float(_affect_state.get("ear_mood", 0.0))
	_ear_mood = lerpf(_ear_mood, target_ear_mood, clampf(dt * 8.0, 0.0, 1.0))

	var target_purr := 1.0 if visual_pose in ["head_pat", "chin_scratch", "belly_roll", "belly_bask", "knead"] else 0.0
	_purr_amp = lerpf(_purr_amp, target_purr, clampf(dt * 6.0, 0.0, 1.0))

	var dist_cursor := (cursor_local - position).length()
	var mood_now := float(cat.get("needs", {}).get("mood", 75.0))
	_slow_blink_cd = maxf(0.0, _slow_blink_cd - dt)
	if _slow_blink_timer > 0.0:
		_slow_blink_timer = maxf(0.0, _slow_blink_timer - dt)
	elif _slow_blink_cd <= 0.0 and dist_cursor < 185.0 and mood_now >= 65.0 and visual_pose in ["idle", "sit", "loaf", "perch_window", "perch_high"]:
		_slow_blink_timer = float(CatConfig.ANIMATION["slow_blink_sec"])
		_slow_blink_cd = _rng.randf_range(7.0, 14.0)

	_pose_frame = _pose_ctrl.evaluate(dt, _time, visual_pose, _pose_elapsed, float(cat.get("state_timer", 5.0)), breath, _body_profile)
	var dream_ear := maxf(float(_pose_frame.get("sleep_ear_twitch", 0.0)), float(cat.get("sleep_ear_nudge", 0.0)))
	if dream_ear > 0.01:
		_ear_l_twitch = maxf(_ear_l_twitch, dream_ear * 0.85)
		_ear_r_twitch = maxf(_ear_r_twitch, dream_ear * 0.55)
	var body_mot := _gait_ctrl.compute_body_motion(_body_profile, phys_vx)
	var hop_y: float = float(body_mot["vertical_offset"]) if (is_walking and not is_airborne and spd > 10.0) else 0.0
	hop_y += _body_skin_mesh.landing_compression * 3.2 + float(_action_frame.get("crouch_depth", 0.0)) * 3.8

	_smoothed_ax = lerpf(_smoothed_ax, phys_ax, clampf(dt * 5.0, 0.0, 1.0))
	var shake_x := sin(_time * 20.0) * 1.0 if visual_pose == "scared_hide" else 0.0
	var wiggle_x := sin(_time * 10.5) * 1.8 if visual_pose in ["stalk_mouse", "pounce_prep"] else 0.0
	var body_rot := 0.0
	if visual_pose in ["belly_roll", "belly_bask"]:
		body_rot = sin(_time * 1.6) * 0.055
	elif is_airborne:
		body_rot = clampf(-phys_vy * 0.00050, -0.24, 0.26)
	elif is_walking:
		# Smoothly filtered acceleration / start-walk / hard-braking lean (Module 3 micro-rhythm!)
		var start_l := float(_action_frame.get("start_lean", 0.0)) * 0.042
		var brake_l := -float(_action_frame.get("brake_lean", 0.0)) * 0.068
		body_rot = clampf(_smoothed_ax * 0.000024 * signf(_facing_scale) + start_l + brake_l, -0.095, 0.085)

	var typing := (visual_pose == "typing_desk")
	_desk_node.visible = typing
	_tail_fill.visible = not (typing or visual_pose == "play_box")
	_tail_outline.visible = _tail_fill.visible

	if typing:
		_body_pivot.position = Vector2(0, -10)
		_body_pivot.rotation = 0.0
		_body_pivot.scale = Vector2(lifecycle_scale * _squash.x, lifecycle_scale * _squash.y)
		_torso_poly.scale = Vector2(1.06, 0.96 + breath)
		_torso_outline.scale = _torso_poly.scale
		_torso_art_node.scale = _torso_poly.scale
		_torso_art_node.rotation = 0.0
		var look_x := clampf((cursor_local.x - position.x) * 0.016, -6.0, 6.0)
		_head_pivot.position = Vector2(look_x, -60.0 + sin(_time * 2.4) * 1.2)
		_head_pivot.rotation = look_x * 0.024
		var idle_tap := 0.55 if sin(_time * 6.0) > 0.72 else 0.0
		var p_eff := maxf(typing_pulse, idle_tap)
		_paw_l_press = lerpf(_paw_l_press, 1.0 if (p_eff > 0.15 and typing_left) else 0.0, clampf(dt * 24.0, 0.0, 1.0))
		_paw_r_press = lerpf(_paw_r_press, 1.0 if (p_eff > 0.15 and not typing_left) else 0.0, clampf(dt * 24.0, 0.0, 1.0))
	else:
		_body_pivot.position = Vector2(shake_x + wiggle_x, hop_y)
		_body_pivot.rotation = lerpf(_body_pivot.rotation, body_rot, clampf(dt * 14.0, 0.0, 1.0))
		_body_pivot.scale = Vector2(_facing_scale * lifecycle_scale * _squash.x, lifecycle_scale * _squash.y)
		_update_head_and_torso_pose(dt, breath, is_gallop, cursor_local)
		_apply_live_spine_wave(breath, is_walking and not is_airborne, is_gallop)
		if _tail_fill.visible:
			_update_spring_tail(dt)

	var look_target := cursor_local
	if visual_pose == "watch_fish":
		look_target = position + Vector2(sin(_time * 1.35) * 48.0, -28.0)
	elif visual_pose == "chase_tail" and not _tail_chase_state.is_empty():
		var tt: Vector2 = _tail_chase_state["tail_target"]
		look_target = position + Vector2(tt.x * signf(_facing_scale), tt.y) * lifecycle_scale
	var head_world := position + _head_pivot.position * lifecycle_scale
	var to_look := look_target - head_world
	# KuroCat / Live2D 2.5D Spherical Head Perspective Vector ([-1, +1]) + Staged Turnaround Head Lead!
	var raw_25d := Vector2(
		clampf(to_look.x * signf(_facing_scale) / 230.0, -1.0, 1.0),
		clampf(to_look.y / 210.0, -0.85, 0.85)
	)
	if absf(turn_head_lead) > 0.02:
		raw_25d.x = clampf(turn_head_lead, -1.0, 1.0)
	elif is_walking:
		raw_25d = raw_25d.lerp(Vector2(0.45, -0.05), 0.55)
	elif visual_pose in ["sleep", "cuddle_nap", "sun_sprawl"]:
		raw_25d = Vector2(0.15, 0.25)
	elif _torso_pose_for(visual_pose) == "belly_up":
		raw_25d = Vector2(0.0, -0.18)
	_head_look_25d = _head_look_25d.lerp(raw_25d, clampf(dt * 8.5, 0.0, 1.0))
	# Independent Radar Ear swivel subtly tracking cursor horizontal offset
	_radar_ear_bias = lerpf(_radar_ear_bias, clampf(to_look.x * signf(_facing_scale) / 260.0, -1.0, 1.0), clampf(dt * 5.0, 0.0, 1.0))

	var target_pupil := Vector2(
		clampf(to_look.x * signf(_facing_scale) * 0.011, -2.1, 2.1),
		clampf(to_look.y * 0.011, -1.4, 1.4)
	)
	_pupil_offset = _pupil_offset.lerp(target_pupil, clampf(dt * 11.0, 0.0, 1.0))

	_blink_timer -= dt
	if _blink_timer <= 0.0:
		_blink_amt = 1.0
		_blink_timer = _rng.randf_range(2.6, 5.5)
	else:
		_blink_amt = maxf(0.0, _blink_amt - dt * 6.5)

	_next_ear_twitch -= dt
	if _next_ear_twitch <= 0.0:
		_next_ear_twitch = _rng.randf_range(2.4, 6.0)
		if _rng.randf() < 0.5:
			_ear_l_twitch = 1.0
		else:
			_ear_r_twitch = 1.0
	_ear_l_twitch = maxf(0.0, _ear_l_twitch - dt * 6.0)
	_ear_r_twitch = maxf(0.0, _ear_r_twitch - dt * 6.0)

	var want_bubble := (not bubble_text.is_empty()) or is_sick or is_hungry
	_bubble_scale = lerpf(_bubble_scale, 1.0 if want_bubble else 0.0, clampf(dt * 12.0, 0.0, 1.0))

	_shadow_node.queue_redraw()
	_back_acc_node.queue_redraw()
	_tail_art_node.queue_redraw()
	_far_limbs_node.queue_redraw()
	_torso_art_node.queue_redraw()
	_near_limbs_node.queue_redraw()
	if _neck_bridge_node != null:
		_neck_bridge_node.queue_redraw()
	_head_art_node.queue_redraw()
	_face_node.queue_redraw()
	if _prop_fg_node != null:
		_prop_fg_node.queue_redraw()
	if _head_deco_sprite.visible:
		var h_bob := sin(_time * 2.8) * _head_deco_float_amp
		if _torso_pose_for(visual_pose) == "belly_up":
			_head_deco_sprite.rotation = -_head_pivot.rotation
			_head_deco_sprite.position = Vector2(0.0, -34.0 + h_bob).rotated(-_head_pivot.rotation)
		else:
			_head_deco_sprite.rotation = 0.0
			_head_deco_sprite.position = _head_deco_base_pos + Vector2(0.0, h_bob)
		var pulse := 0.90 + 0.10 * sin(_time * 3.6)
		_head_deco_sprite.modulate = Color(1.0, 1.0, 1.0, pulse)
	if typing:
		_desk_node.queue_redraw()
	_overlay_node.queue_redraw()

func _update_head_and_torso_pose(dt: float, breath: float, is_gallop: bool, cursor_local: Vector2) -> void:
	var tlen: float = float(_body_profile.get("torso_len", 1.0))
	var nlen: float = float(_body_profile.get("neck_len", 1.0))
	var llen: float = float(_body_profile.get("leg_len", 1.0))
	var leg_lift := (llen - 1.0) * 14.0
	var target_t_scale := Vector2(1.0 + breath * 0.45, 1.0 - breath * 0.25)
	var target_t_rot := 0.0
	var target_h_pos := Vector2(2.5, -57.5 - (nlen - 1.0) * 10.0)
	var target_h_rot := 0.0

	if bool(_pose_frame.get("handled", false)):
		target_t_scale = _pose_frame["t_scale"]
		target_t_rot = float(_pose_frame["t_rot"])
		target_h_pos = _pose_frame["h_pos"]
		target_h_rot = float(_pose_frame["h_rot"])
	else:
		match visual_pose:
			"sun_sprawl":
				# Lazy side-lying basking sprawl ("侧躺摊大饼晒太阳") with cozy tilted head & deep ribcage breath!
				target_t_scale = Vector2(1.02 + breath * 1.2, 1.0 + breath * 1.8)
				target_h_pos = Vector2(26.5, -16.5)
				target_h_rot = 0.34
			"bunny_kick":
				var bk := sin(_time * 11.0)
				target_t_scale = Vector2(1.0 + bk * 0.025, 1.0 - bk * 0.025)
				target_h_pos = Vector2(26.5, -23.5 + bk * 0.8)
				target_h_rot = 1.62 + bk * 0.07
			"climb_wall", "climb_tree":
				var cl := sin(_gait_phase)
				target_t_scale = Vector2(0.97 - cl * 0.03, 1.02 + cl * 0.05)
				target_t_rot = -0.04 + cl * 0.04
				target_h_pos = Vector2(5.5, -67.0 + cl * 2.2)
				target_h_rot = -0.34 + cl * 0.04
			"head_pat":
				var pvar := str(cat_snapshot.get("pet_reaction_variant", "squint_bliss"))
				match pvar:
					"head_tilt":
						target_t_scale = Vector2(1.02, 0.98 + breath)
						target_h_pos = Vector2(6.5, -58.5 + sin(_time * 2.4) * 0.8)
						target_h_rot = 0.26 + sin(_time * 2.2) * 0.05
					"cheek_rub":
						var rub := sin(_time * 4.6)
						target_t_scale = Vector2(1.04, 0.95 + breath)
						target_h_pos = Vector2(7.5 + rub * 3.8, -55.0 + absf(rub) * 1.4)
						target_h_rot = -0.14 + rub * 0.16
					"ear_flutter":
						target_t_scale = Vector2(1.05, 0.94 + breath)
						target_h_pos = Vector2(5.5, -55.0 + sin(_time * 5.2) * 1.3)
						target_h_rot = 0.04 + sin(_time * 5.2) * 0.06
						_ear_l_twitch = maxf(_ear_l_twitch, absf(sin(_time * 7.5)) * 0.85)
						_ear_r_twitch = maxf(_ear_r_twitch, absf(cos(_time * 7.5)) * 0.85)
					"aloof_glance":
						target_t_scale = Vector2(0.99, 1.02 + breath)
						target_h_pos = Vector2(3.0, -62.0)
						target_h_rot = -0.14
					_:
						target_t_scale = Vector2(1.06, 0.92 + breath)
						target_h_pos = Vector2(5.0, -53.5 + sin(_time * 3.2) * 1.0)
						target_h_rot = 0.06
			"chin_scratch":
				target_h_pos = Vector2(6.0, -63.0)
				target_h_rot = -0.24 + sin(_time * 2.8) * 0.04
			"yawn":
				target_t_scale = Vector2(0.98, 1.04)
				target_h_pos = Vector2(4.0, -63.0)
				target_h_rot = -0.22
			"sneeze":
				var sn := sin(_time * 9.0)
				target_h_pos = Vector2(8.0 + sn * 2.2, -57.5 + absf(sn) * 2.2)
				target_h_rot = 0.20 * sn
			"shake_body":
				var sh := sin(_time * 26.0)
				target_t_scale = Vector2(1.0 + sh * 0.055, 1.0 - sh * 0.045)
				target_t_rot = sh * 0.10
				target_h_pos = Vector2(5.0 + sh * 3.8, -59.0 + absf(sh) * 1.4)
				target_h_rot = sh * 0.28
				_ear_l_twitch = maxf(_ear_l_twitch, absf(sh) * 0.95)
				_ear_r_twitch = maxf(_ear_r_twitch, absf(sh) * 0.95)
			"curious_tilt":
				var ct := sin(_time * 1.8)
				target_t_scale = Vector2(0.99, 1.02 + breath)
				target_h_pos = Vector2(6.5, -60.5 + ct * 0.9)
				target_h_rot = 0.36 + ct * 0.05
			"rub_edge":
				var rb := sin(_time * 3.6)
				target_t_scale = Vector2(1.04 + rb * 0.03, 0.97)
				target_t_rot = 0.06 + rb * 0.05
				target_h_pos = Vector2(14.5 + rb * 4.5, -52.5 + absf(rb) * 2.5)
				target_h_rot = -0.18 + rb * 0.22
			"blep":
				target_h_pos = Vector2(5.0, -61.0)
				target_h_rot = 0.07
			"scratch_ear":
				target_t_rot = 0.10
				target_h_pos = Vector2(4.0, -57.0 + sin(_time * 9.2) * 1.2)
				target_h_rot = -0.24 + sin(_time * 9.2) * 0.05
			"chase_tail":
				# Target-Driven 5-Phase Causal Tail Chase (Spec Section 4.2: tracks actual live tail tip!)
				var tc_ang := float(_tail_chase_state.get("head_angle", -0.28))
				var tc_phase := str(_tail_chase_state.get("phase", "track"))
				var lunge := -3.5 if tc_phase in ["reach", "catch"] else 0.0
				target_t_rot = -0.06 + (-0.06 if tc_phase == "catch" else 0.0)
				target_h_pos = Vector2(4.0 + lunge, -42.5)
				target_h_rot = tc_ang
			"loaf", "ride_vacuum":
				target_t_scale = Vector2(1.0 + breath, 1.0 - breath * 0.5)
				target_h_pos = Vector2(18.0, -37.0)
			"walk", "celebrate_catch":
				# Restrained organic gait coupling (spine wave carries flex; skull nested directly into neck crest!)
				var w_ang := _gait_ctrl.get_gait_phase(_body_profile) * TAU
				target_t_scale = Vector2(1.0 + cos(w_ang) * 0.006 * _walk_blend, 1.0 - cos(w_ang) * 0.005 * _walk_blend)
				target_t_rot = sin(w_ang) * 0.012 * _walk_blend
				target_h_pos = Vector2(26.8 * tlen, -49.5 - leg_lift - (nlen - 1.0) * 5.0 + absf(sin(w_ang)) * 0.18 * _walk_blend)
				target_h_rot = -0.04 if visual_pose == "celebrate_catch" else (-target_t_rot * 0.88)
			"run", "zoomies", "chase_mouse":
				var r_ang := _gait_ctrl.get_gait_phase(_body_profile) * TAU
				var stretch_f := sin(r_ang) * _walk_blend
				target_t_scale = Vector2(1.0 + stretch_f * 0.030, 1.0 - stretch_f * 0.022)
				target_t_rot = cos(r_ang) * 0.036 * _walk_blend
				target_h_pos = Vector2(28.8 * tlen, -48.5 - leg_lift - (nlen - 1.0) * 4.2 + cos(r_ang) * 0.40 * _walk_blend)
				target_h_rot = -0.03 - target_t_rot * 0.62
			"falling":
				var j_vy := float(cat_snapshot.get("vy", 0.0))
				var j_t := clampf(j_vy / 260.0, -1.0, 1.0)
				target_t_scale = Vector2(1.06 + maxf(0.0, j_t) * 0.06, 0.94 - maxf(0.0, j_t) * 0.05)
				target_t_rot = -0.05 - j_t * 0.06
				target_h_pos = Vector2(30.5 * tlen + j_t * 2.0, -55.0 - leg_lift - j_t * 2.5)
				target_h_rot = lerpf(0.24, -0.06, (j_t + 1.0) * 0.5)
			"scratch_post":
				var rake := sin(_time * 7.2)
				target_t_scale = Vector2(0.96, 1.05 + rake * 0.025)
				target_h_pos = Vector2(6.0, -72.0 + rake * 1.6)
				target_h_rot = -0.12
			"eat", "drink_water":
				# Dedicated 3-Phase Rhythmic Eating Animation: Dip & Bite (0..0.46s) -> Lift & Happy Chew (0.46..1.02s) -> Lick Lips (1.02..1.32s)
				var cyc := fmod(_pose_elapsed, 1.32)
				if cyc < 0.46:
					var dip := sin((cyc / 0.46) * PI)
					target_t_scale = Vector2(1.03 + dip * 0.02, 0.96 - dip * 0.03)
					target_t_rot = 0.06 + dip * 0.04
					target_h_pos = Vector2(29.0 + dip * 2.2, -19.5 + dip * 3.2)
					target_h_rot = 0.46 + dip * 0.16
				elif cyc < 1.02:
					var chew := sin(_time * 13.0)
					target_t_scale = Vector2(1.0 + breath * 0.8, 0.99 + chew * 0.014)
					target_t_rot = 0.02
					target_h_pos = Vector2(27.0, -25.0 + chew * 0.95)
					target_h_rot = 0.25 + chew * 0.045
				else:
					var lick := sin(((cyc - 1.02) / 0.30) * PI)
					target_t_scale = Vector2(1.0, 1.0)
					target_h_pos = Vector2(27.5, -24.2 - lick * 1.2)
					target_h_rot = 0.28 - lick * 0.06
			"use_litter":
				target_h_pos = Vector2(16.0, -42.0)
				target_h_rot = 0.12 + sin(_time * 4.8) * 0.06
			"watch_fish":
				target_h_pos = Vector2(11.0, -56.0)
				target_h_rot = sin(_time * 1.1) * 0.16
			"play_yarn":
				target_h_pos = Vector2(14.0, -52.0)
				target_h_rot = 0.22 + sin(_time * 4.4) * 0.06
			"stalk_mouse", "pounce_prep":
				target_h_pos = Vector2(28.0, -29.0)
				target_h_rot = 0.06
			"social_groom":
				target_h_pos = Vector2(15.0, -52.0 + sin(_time * 4.2) * 2.2)
				target_h_rot = 0.24 + sin(_time * 4.2) * 0.09
			"box_tussle":
				target_h_pos = Vector2(12.0, -56.0)
				target_h_rot = sin(_time * 7.0) * 0.08
			"picked_up":
				target_h_pos = Vector2(0.0, -72.0)
				target_h_rot = clampf(-_velocity.x * 0.0012, -0.30, 0.30)
			"scared_hide":
				target_h_pos = Vector2(21.0, -47.0)
				target_h_rot = -0.08
			"play_box":
				target_h_pos = Vector2(0.0, -52.0 + sin(_time * 1.9) * 5.2)
				target_h_rot = sin(_time * 1.3) * 0.08
			_:
				var to_c := cursor_local - position
				if to_c.length() < 260.0:
					target_h_rot = clampf(to_c.y * 0.0005, -0.14, 0.14)

	# Subtle 3/4 turnaround chest/head parallax shift so pivot feels volumetric rather than flat!
	target_h_pos.x += float(_turn_frame.get("chest_yaw_offset", 0.0)) * 0.55

	var k := clampf(dt * (16.0 if is_gallop else 12.0), 0.0, 1.0)
	_torso_poly.scale = _torso_poly.scale.lerp(target_t_scale, k)
	_torso_outline.scale = _torso_poly.scale
	_torso_art_node.scale = _torso_poly.scale
	_torso_poly.rotation = lerpf(_torso_poly.rotation, target_t_rot, k)
	_torso_outline.rotation = _torso_poly.rotation
	_torso_art_node.rotation = _torso_poly.rotation
	_head_pivot.position = _head_pivot.position.lerp(target_h_pos, k)
	_head_rot = lerpf(_head_rot, target_h_rot, k)
	_head_pivot.rotation = _head_rot

func _update_spring_tail(dt: float) -> void:
	var res := _tail_ctrl.step(
		dt, _time, visual_pose, _torso_pose_for(visual_pose),
		skin_dict, _body_profile, _affect_state, _velocity.x, _facing_scale, _tail_chase_state
	)
	var base_w := float(res["width"])
	var is_cyber_t := bool(res["is_cyber"])
	_tail_fill.width = base_w
	_tail_outline.width = base_w + (1.2 if is_cyber_t else 1.8)
	_tail_pts = res["points"]
	_tail_fill.points = _tail_pts
	_tail_outline.points = _tail_pts

# --- Sprint 1 Fixed-Bone-Length IK & Native Skeleton2D Delegation (ZERO dead/duplicated IK code!) ---
func _hip_pos_for(idx: int) -> Vector2:
	var p := CatGaitController.hip_pos_for(idx, _body_profile)
	if _torso_poly != null:
		var pivot := Vector2(0.0, -34.0)
		p = pivot + (p - pivot).rotated(_torso_poly.rotation * 0.65)
	return p

static func _solve_two_bone_ik(hip: Vector2, foot: Vector2, len1: float, len2: float, bend_dir: float) -> Vector2:
	return CatGaitController.solve_two_bone_ik(hip, foot, len1, len2, bend_dir)

static func _solve_hind_3seg(hip: Vector2, foot: Vector2, is_far: bool) -> Array[Vector2]:
	return CatGaitController.solve_hind_3seg(hip, foot, is_far)

static func _solve_front_3seg(shoulder: Vector2, foot: Vector2, swing_u: float, is_far: bool) -> Array[Vector2]:
	return CatGaitController.solve_front_3seg(shoulder, foot, swing_u, is_far)

func _eval_hildebrand_foot(idx: int) -> Dictionary:
	_gait_ctrl.stride_dist = _stride_dist
	_gait_ctrl.walk_blend = _walk_blend
	_gait_ctrl.gait_mode = _gait_mode
	return _gait_ctrl.eval_foot(idx, _body_profile)

## Physics-to-Render Position Interpolation Helper (Spec Sprint 2: 60Hz physics -> smooth 120Hz render!)
static func compute_interpolated_pos(cat: Dictionary, floor_y: float, alpha: float) -> Vector2:
	var cur_x := float(cat["x"])
	var cur_y := float(cat["y"])
	if not cat.has("prev_x") or not cat.has("prev_y"):
		return Vector2(cur_x, floor_y - cur_y)
	var px := float(cat["prev_x"])
	var py := float(cat["prev_y"])
	if absf(cur_x - px) > 80.0 or absf(cur_y - py) > 80.0:
		return Vector2(cur_x, floor_y - cur_y)
	var a := clampf(alpha, 0.0, 1.0)
	return Vector2(lerpf(px, cur_x, a), floor_y - lerpf(py, cur_y, a))

## Single Authoritative World-Locked FootPlacement + Fixed-Length IK + Climb Claw-Hold IK + Skeleton2D Sync!
func _sync_live_ik_and_skeleton(is_walking: bool, is_airborne: bool, phys_vx: float = 0.0, is_climbing: bool = false) -> void:
	if is_climbing:
		_foot_placement.reset()
		var claw_holds := EnvironmentController.compute_climb_claw_holds(_gait_phase, bool(cat_snapshot.get("climb_side_left", true)))
		var climb_roots: Array[Vector2] = [Vector2(2.0, -18.0), Vector2(8.0, -48.0), Vector2(-3.0, -17.0), Vector2(4.0, -47.0)]
		var f_lens := appearance_config.get_fore_lengths() if appearance_config != null else Vector3(13.9, 14.3, 4.6)
		var h_lens := appearance_config.get_hind_lengths() if appearance_config != null else Vector3(10.2, 13.2, 12.2)
		var mr := appearance_config.max_reach_ratio if appearance_config != null else 0.96
		for i in range(4):
			var is_f := (i == 1 or i == 3)
			var raw_c := CatIKController.solve_climb_claw_chain(climb_roots[i], claw_holds[i], f_lens if is_f else h_lens, is_f, mr)
			_debug_leg_chains[i] = _limb_blender.blend_chain(i, raw_c)
			_debug_leg_stance[i] = true
	elif is_walking and not is_airborne:
		_foot_placement.begin_frame()
		var max_reach_dx := maxf(24.0, _gait_ctrl.cycle_length_for(_body_profile) * 0.56)
		for i in range(4):
			var raw_ev := _eval_hildebrand_foot(i)
			var hip := _hip_pos_for(i)
			var ev := _foot_placement.evaluate_locked_foot(
				i, raw_ev, hip, position.x, _visual_facing_sign, lifecycle_scale, phys_vx, _walk_blend, max_reach_dx
			)
			var local_p: Vector2 = ev["pos"]
			_foot_wx[i] = float(ev["world_x"])
			_debug_leg_stance[i] = bool(ev["is_stance"])
			var raw_chain: Array[Vector2]
			if i == 0 or i == 2:
				raw_chain = CatGaitController.solve_hind_3seg_bio(hip, local_p, float(ev["stance_s"]), float(ev["swing_u"]), i < 2, appearance_config)
			else:
				raw_chain = CatGaitController.solve_front_3seg_bio(hip, local_p, float(ev["stance_s"]), float(ev["swing_u"]), i < 2, appearance_config)
			_debug_leg_chains[i] = _limb_blender.blend_chain(i, raw_chain)
	else:
		_foot_placement.reset()
		if _torso_pose_for(visual_pose) == "walk" and visual_pose != "falling":
			for i in range(4):
				var rest_ev := _eval_hildebrand_foot(i)
				var hip := _hip_pos_for(i)
				var rest_chain: Array[Vector2]
				if i == 0 or i == 2:
					rest_chain = CatGaitController.solve_hind_3seg_bio(hip, rest_ev["pos"], 0.5, -1.0, i < 2, appearance_config)
				else:
					rest_chain = CatGaitController.solve_front_3seg_bio(hip, rest_ev["pos"], 0.5, -1.0, i < 2, appearance_config)
				_debug_leg_chains[i] = _limb_blender.blend_chain(i, rest_chain)
				_debug_leg_stance[i] = true

	if _skeleton_rig != null:
		var tlen: float = float(_body_profile.get("torso_len", 1.0))
		var llen: float = float(_body_profile.get("leg_len", 1.0))
		var lift := (llen - 1.0) * 14.0
		var pelvis_p := Vector2(-20.5 * tlen, -31.0 - lift)
		var chest_p := Vector2(20.5 * tlen, -31.0 - lift)
		var ear_l_rad := deg_to_rad(_facial_layer.ear_angle_l - _ear_mood * 28.0)
		var ear_r_rad := deg_to_rad(_facial_layer.ear_angle_r - _ear_mood * 28.0)
		var record_tr := debug_show_trails or debug_motion_overlay or (GameManager != null and GameManager.motion_debug_enabled)
		_skeleton_rig.sync_pose(
			appearance_config,
			pelvis_p,
			chest_p,
			_torso_poly.rotation,
			_head_pivot.position,
			_head_pivot.rotation,
			ear_l_rad,
			ear_r_rad,
			_debug_leg_chains,
			_debug_leg_stance,
			_tail_pts,
			record_tr
		)

func _draw_digitigrade_leg(
	canvas: Node2D,
	pts: Array[Vector2],
	widths: Array[float],
	fill_color: Color,
	sock_color: Color,
	outline: Color,
	paw_curl: float = 0.0,
	seamless_top: bool = true,
	slope_angle: float = 0.0,
	is_far: bool = false
) -> void:
	CatLayerRenderer.draw_digitigrade_leg(canvas, pts, widths, fill_color, sock_color, outline, str(skin_dict.get("art_overlay", "")) == "cyber_egyptian", paw_curl, seamless_top, slope_angle, skin_dict.get("coat", {}), is_far)

## Module 1 + Module 2: Native 4-Bone Linear Blend Skinning + Scapula Slide + Landing Compression + 2.5D 5-Viewpoint Morph!
## Keeps _torso_poly.uv pinned strictly to rest _torso_base_uv so coat markings NEVER swim or stretch!
func _apply_live_spine_wave(breath: float, is_walking: bool, is_gallop: bool) -> void:
	if _torso_base_poly.size() < 6:
		return
	var g_phase := _gait_ctrl.get_gait_phase(_body_profile) if is_walking else 0.0
	var wb := _walk_blend if is_walking else 0.0
	var tp := _torso_pose_for(visual_pose)
	var skinned := _body_skin_mesh.deform_skinned_torso(
		_torso_base_poly,
		breath,
		g_phase,
		wb,
		is_gallop,
		_head_pivot.position,
		tp,
		visual_pose,
		_time,
		float(_action_frame.get("crouch_depth", 0.0)),
		float(_action_frame.get("brake_lean", 0.0))
	)
	var morphed := CatViewMorpher.apply_view_morph_to_polygon(skinned, _view_state, tp)
	_torso_poly.polygon = morphed
	_torso_outline.points = morphed

## Renders seamless curved organic fur Neck Bridge connecting live torso shoulders directly into _head_pivot!
func _draw_neck_bridge(canvas: Node2D) -> void:
	var tp := _torso_pose_for(visual_pose)
	if tp in ["box", "typing"]:
		return
	var tlen: float = float(_body_profile.get("torso_len", 1.0))
	var llen: float = float(_body_profile.get("leg_len", 1.0))
	var lift := (llen - 1.0) * 14.0
	var is_upright := tp in ["sit", "upright_scratch", "picked_up", "climb_vertical"]
	var torso_anchor := Vector2(1.5, -46.0)
	var nw_torso := 13.0
	var nw_head := 11.2
	match tp:
		"walk":
			torso_anchor = Vector2(20.0 * tlen, -44.5 - lift)
			nw_torso = 13.4
			nw_head = 11.4
		"stretch":
			torso_anchor = Vector2(16.0 * tlen, -24.0)
			nw_torso = 11.5
			nw_head = 10.2
		"eat_lean", "stalk":
			torso_anchor = Vector2(18.0 * tlen, -25.0)
			nw_torso = 11.2
			nw_head = 10.0
		"sun_sprawl", "belly_up":
			torso_anchor = Vector2(16.5 * tlen, -16.5)
			nw_torso = 11.8
			nw_head = 10.4
		"sleep", "loaf":
			torso_anchor = Vector2(12.0, -24.0)
			nw_torso = 13.2
			nw_head = 11.0
		"scared":
			torso_anchor = Vector2(15.0, -39.0)
			nw_torso = 11.4
			nw_head = 10.2
		"climb_vertical":
			torso_anchor = Vector2(4.0, -52.0)
			nw_torso = 10.6
			nw_head = 9.8
		"chase_tail_c":
			torso_anchor = Vector2(8.0, -35.0)
			nw_torso = 11.5
			nw_head = 10.2
		_:
			torso_anchor = Vector2(1.5, -45.0)
			nw_torso = 13.4
			nw_head = 11.2

	# Transform torso_anchor through live _torso_poly scale & rotation so neck stays 100% locked to torso!
	var world_anchor := Vector2(torso_anchor.x * _torso_poly.scale.x, torso_anchor.y * _torso_poly.scale.y).rotated(_torso_poly.rotation)
	CatLayerRenderer.draw_organic_neck_bridge(
		canvas,
		world_anchor,
		_head_pivot.position,
		_head_pivot.rotation,
		nw_torso,
		nw_head,
		skin_dict.get("coat", {}),
		_warm_outline_color(),
		str(skin_dict.get("art_overlay", "")) == "cyber_egyptian",
		is_upright
	)

# --- Graceful Anatomically Balanced Feline Gait Evaluator (ZERO jagged crab-kinks!) ---
## Returns [foot_offset_x, foot_lift_y, joint_bend_x] for a single leg at phase in [0..TAU].
func _eval_step_cycle(phase: float, stride: float, lift_h: float, is_hind: bool = false) -> Vector3:
	var t := fposmod(phase, TAU) / TAU # 0..1
	if t < 0.58:
		var u := t / 0.58
		var fx := lerpf(stride, -stride, u)
		# Soft subtle anatomical bend (hind hock gently angled back, front leg sleek & smooth!)
		var jx := lerpf(-1.6, -3.4, u) if is_hind else lerpf(-0.6, -1.4, u)
		return Vector3(fx, 0.0, jx)
	else:
		var u := (t - 0.58) / 0.42
		var fx := lerpf(-stride, stride, u * u * (3.0 - 2.0 * u))
		var fy := sin(u * PI) * lift_h
		var jx := lerpf(-3.2, -1.2, u) if is_hind else (sin(u * PI) * 2.2 - 0.4)
		return Vector3(fx, fy, jx)

func _draw_shadow(canvas: Node2D) -> void:
	if visual_pose in ["climb_wall", "climb_tree"]:
		return
	var support_y := float(cat_snapshot.get("support_y", 0.0))
	var h_above := maxf(0.0, float(cat_snapshot.get("y", 0.0)) - support_y)
	var sc := clampf(1.0 - h_above / 260.0, 0.28, 1.0) * lifecycle_scale
	var tp := _torso_pose_for(visual_pose)
	var base_rx := 54.0 if visual_pose == "typing_desk" else (44.0 if tp in ["walk", "sun_sprawl", "belly_up", "stretch"] else 33.0)
	var rx := base_rx * sc
	var ry := 5.6 * sc
	var c := Vector2(0.0, h_above - 0.8)
	# Soft 3-ring feathered ground contact shadow (premium studio grounded depth!)
	canvas.draw_colored_polygon(_ellipse_points(c, rx * 1.16, ry * 1.28, 22), Color(0.08, 0.06, 0.09, 0.06 * sc))
	canvas.draw_colored_polygon(_ellipse_points(c, rx * 0.94, ry * 0.92, 20), Color(0.08, 0.06, 0.09, 0.11 * sc))
	canvas.draw_colored_polygon(_ellipse_points(c, rx * 0.66, ry * 0.58, 16), Color(0.06, 0.05, 0.08, 0.14 * sc))

func _draw_back_accessories(canvas: Node2D) -> void:
	CatLayerRenderer.draw_back_accessories(canvas, accessories, _time)

func _draw_feline_leg(
	canvas: Node2D,
	hip: Vector2,
	knee: Vector2,
	ankle: Vector2,
	w_hip: float,
	w_ankle: float,
	fill_color: Color,
	sock_color: Color,
	outline: Color,
	show_beans: bool = false,
	seamless_top: bool = true
) -> void:
	if canvas != _desk_node and _limb_blender != null:
		var leg_idx := (3 if hip.x > 0.0 else 2) if seamless_top else (1 if hip.x > 4.0 else 0)
		var blended := _limb_blender.blend_chain(leg_idx, CatLimbBlender.promote_3pt_to_4pt(hip, knee, ankle))
		if leg_idx >= 0 and leg_idx < _debug_leg_chains.size():
			_debug_leg_chains[leg_idx] = blended
		hip = blended[0]
		knee = blended[2]
		ankle = blended[3]
	CatLayerRenderer.draw_feline_leg(canvas, hip, knee, ankle, w_hip, w_ankle, fill_color, sock_color, outline, _coat_color("paw_pad_color", "#F8BBD0"), str(skin_dict.get("art_overlay", "")) == "cyber_egyptian", show_beans, seamless_top, skin_dict.get("coat", {}), not seamless_top)

func _draw_tapered_segment(canvas: Node2D, a: Vector2, b: Vector2, ra: float, rb: float, col: Color, cap_a: bool, cap_b: bool) -> void:
	CatLayerRenderer.draw_tapered_segment(canvas, a, b, ra, rb, col, cap_a, cap_b)

## FAR LIMBS: Clear 3/4 separation (x = -23 back, x = +21 front; 5px higher perspective ground plane; 16% darker depth shade!)
func _draw_far_limbs(canvas: Node2D) -> void:
	var tp := _torso_pose_for(visual_pose)
	if tp in ["sleep", "loaf", "box", "typing"]:
		return
	var raw_base := _coat_color("base_color", "#F59E42")
	var far_shade := float(_view_state.get("far_depth_shade", 0.16))
	# Prevent dark-coat far legs (e.g. cyber_egyptian) from vanishing into pitch black!
	var base := raw_base.lerp(Color("#232B42"), 0.22) if raw_base.get_luminance() < 0.14 else raw_base.darkened(far_shade)
	var sock := _paw_fill_color().darkened(far_shade * 0.75)
	var out := _warm_outline_color()

	match tp:
		"walk":
			if visual_pose == "falling":
				var j_t := clampf(float(cat_snapshot.get("vy", 0.0)) / 260.0, -1.0, 1.0)
				var up_t := maxf(0.0, j_t)
				var dn_t := maxf(0.0, -j_t)
				var fh0 := _hip_pos_for(0)
				var ff1 := _hip_pos_for(1)
				var f0_tgt := fh0 + Vector2(-4.0 - up_t * 13.0 + dn_t * 4.0, 27.0 + up_t * 4.5 + dn_t * 2.5)
				var f1_tgt := ff1 + Vector2(3.5 + up_t * 9.0 + dn_t * 8.5, 22.0 - up_t * 5.5 + dn_t * 9.5)
				var fc0 := _limb_blender.blend_chain(0, CatGaitController.solve_hind_3seg_bio(fh0, f0_tgt, 0.0, 0.55, true, appearance_config))
				var fc1 := _limb_blender.blend_chain(1, CatGaitController.solve_front_3seg_bio(ff1, f1_tgt, 0.0, 0.45, true, appearance_config))
				_debug_leg_chains[0] = fc0
				_debug_leg_chains[1] = fc1
				_draw_digitigrade_leg(canvas, fc0, [6.2, 4.9, 3.5, 3.1], base, sock, out, 0.35, false, 0.0, true)
				_draw_digitigrade_leg(canvas, fc1, [5.4, 4.2, 3.3, 3.0], base, sock, out, 0.55 * up_t, false, 0.0, true)
			else:
				# Sprint 1 Fixed-Bone-Length 3-Segment Far Limbs (pre-solved once in _sync_live_ik_and_skeleton!)
				var ev_lh := _eval_hildebrand_foot(0)
				var ev_lf := _eval_hildebrand_foot(1)
				var pts_lh: Array[Vector2] = _debug_leg_chains[0] if (_debug_leg_chains[0] as Array).size() == 4 else CatGaitController.solve_hind_3seg_bio(_hip_pos_for(0), ev_lh["pos"], float(ev_lh["stance_s"]), float(ev_lh["swing_u"]), true, appearance_config)
				var pts_lf: Array[Vector2] = _debug_leg_chains[1] if (_debug_leg_chains[1] as Array).size() == 4 else CatGaitController.solve_front_3seg_bio(_hip_pos_for(1), ev_lf["pos"], float(ev_lf["stance_s"]), float(ev_lf["swing_u"]), true, appearance_config)
				var su_lf: float = float(ev_lf["swing_u"])
				var curl_lf := sin(clampf(su_lf / 0.78, 0.0, 1.0) * PI) if su_lf >= 0.0 else float(ev_lf.get("toe_off_roll", 0.0)) * 0.35
				var roll_lh := float(ev_lh.get("toe_off_roll", 0.0)) * 0.45
				_draw_digitigrade_leg(canvas, pts_lh, [6.4, 5.0, 3.5, 3.1], base, sock, out, roll_lh, false, 0.0, true)
				_draw_digitigrade_leg(canvas, pts_lf, [5.4, 4.2, 3.3, 3.0], base, sock, out, curl_lf, false, 0.0, true)
		"sun_sprawl":
			var b0 := _limb_blender.blend_chain(0, CatLimbBlender.promote_3pt_to_4pt(Vector2(-24, -10), Vector2(-34, -8), Vector2(-43, -5)))
			var b1 := _limb_blender.blend_chain(1, CatLimbBlender.promote_3pt_to_4pt(Vector2(18, -10), Vector2(27, -7), Vector2(34, -5)))
			_draw_digitigrade_leg(canvas, b0, [5.8, 4.8, 4.0, 3.5], base, sock, out, 0.0, false)
			_draw_digitigrade_leg(canvas, b1, [5.2, 4.4, 3.8, 3.4], base, sock, out, 0.0, false)
		"chase_tail_c":
			_draw_feline_leg(canvas, Vector2(-20, -20), Vector2(-23, -12), Vector2(-20, -6), 6.0, 3.7, base, sock, out, false, false)
			_draw_feline_leg(canvas, Vector2(14, -22), Vector2(16, -13), Vector2(17, -6), 5.4, 3.6, base, sock, out, false, false)
		"climb_vertical":
			if (_debug_leg_chains[0] as Array).size() == 4 and (_debug_leg_chains[1] as Array).size() == 4:
				_draw_digitigrade_leg(canvas, _debug_leg_chains[0], [5.8, 4.8, 3.8, 3.4], base, sock, out, 0.45, false, -0.75)
				_draw_digitigrade_leg(canvas, _debug_leg_chains[1], [5.4, 4.4, 3.6, 3.3], base, sock, out, 0.45, false, -0.75)
			else:
				var cf := sin(_gait_phase) * 8.5
				var cb := sin(_gait_phase + PI * 0.85) * 7.5
				_draw_feline_leg(canvas, Vector2(10, -50), Vector2(18, -54 + cf * 0.4), Vector2(21, -63 + cf), 5.4, 3.8, base, sock, out, true, false)
				_draw_feline_leg(canvas, Vector2(2, -16), Vector2(-4, -12 + cb * 0.3), Vector2(16, -8 + cb), 6.2, 3.9, base, sock, out, true, false)
		"belly_up":
			if visual_pose == "bunny_kick":
				var kick := sin(_time * 11.0) * 5.8
				_draw_feline_leg(canvas, Vector2(-21, -22), Vector2(-17 + kick * 0.4, -31), Vector2(-9 + kick, -37 - absf(kick) * 0.4), 5.6, 3.8, base, sock, out, true, false)
				_draw_feline_leg(canvas, Vector2(6, -22), Vector2(13, -31), Vector2(18, -28), 5.0, 3.6, base, sock, out, true, false)
			else:
				var w := sin(_time * 2.1) * 2.8
				var bu0 := _limb_blender.blend_chain(0, CatLimbBlender.promote_3pt_to_4pt(Vector2(-21, -22), Vector2(-24, -31 + w * 0.4), Vector2(-19 + w * 0.3, -36 + w)))
				var bu1 := _limb_blender.blend_chain(1, CatLimbBlender.promote_3pt_to_4pt(Vector2(6, -22), Vector2(7, -31 - w * 0.4), Vector2(10 - w * 0.3, -35 - w)))
				_draw_digitigrade_leg(canvas, bu0, [5.4, 4.6, 4.0, 3.5], base, sock, out, 0.4, false)
				_draw_digitigrade_leg(canvas, bu1, [5.0, 4.4, 3.8, 3.4], base, sock, out, 0.4, false)
		"upright_scratch":
			var rake := sin(_time * 7.2 + PI) * 8.5
			_draw_feline_leg(canvas, Vector2(-14, -18), Vector2(-18, -10), Vector2(-15, -6), 6.6, 4.0, base, sock, out, false, false)
			_draw_feline_leg(canvas, Vector2(11, -48), Vector2(23, -52 + rake * 0.5), Vector2(31, -58 + rake), 5.4, 4.0, base, sock, out, true, false)
		"eat_lean":
			# Smoothly blended coat-patterned far legs bracing neatly behind the food bowl!
			var e0 := _limb_blender.blend_chain(0, CatLimbBlender.promote_3pt_to_4pt(Vector2(-22, -18), Vector2(-26, -10), Vector2(-20, -6)))
			var e1 := _limb_blender.blend_chain(1, CatLimbBlender.promote_3pt_to_4pt(Vector2(17, -18), Vector2(20, -10), Vector2(21, -6)))
			_draw_digitigrade_leg(canvas, e0, [6.0, 4.9, 3.9, 3.4], base, sock, out, 0.0, false, 0.0, true)
			_draw_digitigrade_leg(canvas, e1, [5.2, 4.4, 3.7, 3.3], base, sock, out, 0.0, false, 0.0, true)
		"litter_crouch":
			var l0 := _limb_blender.blend_chain(0, CatLimbBlender.promote_3pt_to_4pt(Vector2(-20, -19), Vector2(-23, -11), Vector2(-20, -6)))
			var l1 := _limb_blender.blend_chain(1, CatLimbBlender.promote_3pt_to_4pt(Vector2(18, -19), Vector2(20, -11), Vector2(20, -6)))
			_draw_digitigrade_leg(canvas, l0, [6.0, 4.9, 4.0, 3.5], base, sock, out, 0.0, false, 0.0, true)
			_draw_digitigrade_leg(canvas, l1, [5.3, 4.5, 3.8, 3.4], base, sock, out, 0.0, false, 0.0, true)
		"sit":
			# Harmonized Bastet-style seated far hind paw & tucked far front leg aligned cleanly under chest!
			var sw_f: float = float(_body_profile.get("sit_slender", 1.0))
			var hl_t := float(_turn_frame.get("hind_step_lift", 0.0))
			var fl_t := float(_turn_frame.get("front_step_lift", 0.0))
			var s0 := _limb_blender.blend_chain(0, CatLimbBlender.promote_3pt_to_4pt(Vector2(-15.0 * sw_f, -14.0), Vector2(-18.5 * sw_f, -9.0 - hl_t * 0.4), Vector2(-17.5 * sw_f, -5.5 - hl_t)))
			_draw_digitigrade_leg(canvas, s0, [5.4, 4.6, 4.0, 3.6], base, sock, out, 0.0, false, 0.0, true)
			if (visual_pose == "groom" or visual_pose == "face_wash") and str(_pose_frame.get("groom_side", "near")) == "far":
				var elb_f: Vector2 = _pose_frame.get("wash_elbow_pos", Vector2(17.0, -44.0)) + Vector2(3.5, -2.0)
				var paw_f: Vector2 = _pose_frame.get("wash_paw_pos", Vector2(12.0, -54.0)) + Vector2(3.0, -2.0)
				_draw_feline_leg(canvas, Vector2(11.5 * sw_f, -31.0), elb_f, paw_f, 5.2, 3.6, base, sock, out, true, false)
			else:
				var s1 := _limb_blender.blend_chain(1, CatLimbBlender.promote_3pt_to_4pt(Vector2(11.5 * sw_f, -27.0), Vector2(13.0 * sw_f, -15.0 - fl_t * 0.4), Vector2(13.2 * sw_f, -5.5 - fl_t)))
				_draw_digitigrade_leg(canvas, s1, [5.2, 4.5, 3.9, 3.5], base, sock, out, 0.0, false, 0.0, true)
		"stretch":
			var f_ext := float(_pose_frame.get("stretch_fore_ext", 0.8))
			var h_ext := float(_pose_frame.get("stretch_hind_ext", 0.0))
			var st0 := _limb_blender.blend_chain(0, CatLimbBlender.promote_3pt_to_4pt(Vector2(-21, -30), Vector2(-25 - h_ext * 6.0, -17), Vector2(-23 - h_ext * 12.0, -7 - h_ext * 2.0)))
			var st1 := _limb_blender.blend_chain(1, CatLimbBlender.promote_3pt_to_4pt(Vector2(20, -16), Vector2(26 + f_ext * 7.0, -10), Vector2(32 + f_ext * 12.0, -7)))
			_draw_digitigrade_leg(canvas, st0, [6.2, 5.2, 4.2, 3.7], base, sock, out, 0.0, false)
			_draw_digitigrade_leg(canvas, st1, [5.2, 4.4, 3.8, 3.5], base, sock, out, 0.0, false)
		"stalk":
			var sk0 := _limb_blender.blend_chain(0, CatLimbBlender.promote_3pt_to_4pt(Vector2(-23, -21), Vector2(-27, -12), Vector2(-24, -6)))
			var sk1 := _limb_blender.blend_chain(1, CatLimbBlender.promote_3pt_to_4pt(Vector2(21, -19), Vector2(26, -11), Vector2(30, -6)))
			_draw_digitigrade_leg(canvas, sk0, [6.2, 5.1, 4.0, 3.5], base, sock, out, 0.0, false, 0.0, true)
			_draw_digitigrade_leg(canvas, sk1, [5.2, 4.4, 3.8, 3.4], base, sock, out, 0.0, false, 0.0, true)
		"scared":
			var sc0 := _limb_blender.blend_chain(0, CatLimbBlender.promote_3pt_to_4pt(Vector2(-22, -26), Vector2(-24, -15), Vector2(-24, -7)))
			var sc1 := _limb_blender.blend_chain(1, CatLimbBlender.promote_3pt_to_4pt(Vector2(20, -26), Vector2(22, -15), Vector2(23, -7)))
			_draw_digitigrade_leg(canvas, sc0, [6.0, 4.9, 3.9, 3.4], base, sock, out, 0.0, false, 0.0, true)
			_draw_digitigrade_leg(canvas, sc1, [5.4, 4.5, 3.8, 3.4], base, sock, out, 0.0, false, 0.0, true)
		"picked_up":
			var sw := sin(_time * 7.5) * 4.0
			_draw_feline_leg(canvas, Vector2(-12, -4), Vector2(-15 + sw, 8), Vector2(-14 + sw * 1.3, 18), 6.0, 4.2, base, sock, out, true, false)

## NEAR LIMBS: Clear 3/4 foreground separation (x = -10 back, x = +9 front; ankle y = -2)
func _draw_near_limbs_and_chest(canvas: Node2D) -> void:
	var tp := _torso_pose_for(visual_pose)
	var base := _coat_color("base_color", "#F59E42")
	var belly := _paw_fill_color()
	var out := _warm_outline_color()

	match tp:
		"walk":
			if visual_pose == "falling":
				var j_t := clampf(float(cat_snapshot.get("vy", 0.0)) / 260.0, -1.0, 1.0)
				var up_t := maxf(0.0, j_t)
				var dn_t := maxf(0.0, -j_t)
				var nh2 := _hip_pos_for(2)
				var nf3 := _hip_pos_for(3)
				var n2_tgt := nh2 + Vector2(-3.0 - up_t * 14.0 + dn_t * 4.5, 28.0 + up_t * 5.0 + dn_t * 2.5)
				var n3_tgt := nf3 + Vector2(4.0 + up_t * 9.5 + dn_t * 9.0, 23.0 - up_t * 5.5 + dn_t * 10.0)
				var nc2 := _limb_blender.blend_chain(2, CatGaitController.solve_hind_3seg_bio(nh2, n2_tgt, 0.0, 0.55, false, appearance_config))
				var nc3 := _limb_blender.blend_chain(3, CatGaitController.solve_front_3seg_bio(nf3, n3_tgt, 0.0, 0.45, false, appearance_config))
				_debug_leg_chains[2] = nc2
				_debug_leg_chains[3] = nc3
				_draw_digitigrade_leg(canvas, nc2, [6.6, 5.2, 3.7, 3.3], base, belly, out, 0.35, true)
				_draw_digitigrade_leg(canvas, nc3, [5.8, 4.5, 3.5, 3.2], base, belly, out, 0.55 * up_t, true)
			else:
				# Sprint 1 Fixed-Bone-Length 3-Segment Near Limbs (pre-solved once in _sync_live_ik_and_skeleton!)
				var ev_rh := _eval_hildebrand_foot(2)
				var ev_rf := _eval_hildebrand_foot(3)
				var pts_rh: Array[Vector2] = _debug_leg_chains[2] if (_debug_leg_chains[2] as Array).size() == 4 else CatGaitController.solve_hind_3seg_bio(_hip_pos_for(2), ev_rh["pos"], float(ev_rh["stance_s"]), float(ev_rh["swing_u"]), false, appearance_config)
				var pts_rf: Array[Vector2] = _debug_leg_chains[3] if (_debug_leg_chains[3] as Array).size() == 4 else CatGaitController.solve_front_3seg_bio(_hip_pos_for(3), ev_rf["pos"], float(ev_rf["stance_s"]), float(ev_rf["swing_u"]), false, appearance_config)
				var su_rf: float = float(ev_rf["swing_u"])
				var curl_rf := sin(clampf(su_rf / 0.78, 0.0, 1.0) * PI) if su_rf >= 0.0 else float(ev_rf.get("toe_off_roll", 0.0)) * 0.35
				var roll_rh := float(ev_rh.get("toe_off_roll", 0.0)) * 0.45
				_draw_digitigrade_leg(canvas, pts_rh, [6.8, 5.4, 3.7, 3.3], base, belly, out, roll_rh, true)
				_draw_digitigrade_leg(canvas, pts_rf, [5.8, 4.5, 3.5, 3.2], base, belly, out, curl_rf, true)
		"sun_sprawl":
			var bn2 := _limb_blender.blend_chain(2, CatLimbBlender.promote_3pt_to_4pt(Vector2(-18, -9), Vector2(-28, -5), Vector2(-38, -2)))
			var bn3 := _limb_blender.blend_chain(3, CatLimbBlender.promote_3pt_to_4pt(Vector2(14, -9), Vector2(22, -4), Vector2(28, -2)))
			_draw_digitigrade_leg(canvas, bn2, [6.2, 5.0, 4.2, 3.7], base, belly, out, 0.0, true)
			_draw_digitigrade_leg(canvas, bn3, [5.6, 4.6, 4.0, 3.6], base, belly, out, 0.0, true)
		"chase_tail_c":
			# Target-Driven 2-Bone IK Near Front Paw physically reaching for live tail tip!
			_draw_feline_leg(canvas, Vector2(-12, -20), Vector2(-14, -10), Vector2(-11, -2), 6.4, 3.8, base, belly, out, false, true)
			var paw_tgt: Vector2 = _tail_chase_state.get("paw_target", Vector2(-10.0, -34.0))
			var sh_p := Vector2(8.0, -28.0)
			var elb_p := CatGaitController.solve_two_bone_ik(sh_p, paw_tgt, 13.0, 13.5, -1.0)
			_draw_feline_leg(canvas, sh_p, elb_p, paw_tgt, 5.6, 3.8, base, belly, out, true, true)
		"climb_vertical":
			if (_debug_leg_chains[2] as Array).size() == 4 and (_debug_leg_chains[3] as Array).size() == 4:
				_draw_digitigrade_leg(canvas, _debug_leg_chains[2], [6.2, 5.0, 4.0, 3.6], base, belly, out, 0.45, true, -0.75)
				_draw_digitigrade_leg(canvas, _debug_leg_chains[3], [5.6, 4.6, 3.8, 3.5], base, belly, out, 0.45, true, -0.75)
			else:
				var cf := sin(_gait_phase + PI) * 8.5
				var cb := sin(_gait_phase + PI * 1.85) * 7.5
				_draw_feline_leg(canvas, Vector2(5, -47), Vector2(13, -51 + cf * 0.4), Vector2(18, -60 + cf), 5.8, 4.0, base, belly, out, true, true)
				_draw_feline_leg(canvas, Vector2(-3, -17), Vector2(-9, -12 + cb * 0.3), Vector2(12, -5 + cb), 6.6, 4.1, base, belly, out, true, true)
		"belly_up":
			canvas.draw_colored_polygon(_ellipse_points(Vector2(-3, -14), 17.5, 7.2, 16), _coat_color("belly_color", "#FFF6EB"))
			if visual_pose == "bunny_kick":
				var kick_n := sin(_time * 11.0 + PI) * 5.8
				_draw_feline_leg(canvas, Vector2(-13, -18), Vector2(-9 + kick_n * 0.4, -29), Vector2(-1 + kick_n, -35 - absf(kick_n) * 0.4), 5.8, 3.8, base, belly, out, true, true)
				_draw_feline_leg(canvas, Vector2(1, -18), Vector2(9, -29), Vector2(15, -26), 5.2, 3.7, base, belly, out, true, true)
			else:
				var w := sin(_time * 2.1 + PI) * 2.8
				var bu2 := _limb_blender.blend_chain(2, CatLimbBlender.promote_3pt_to_4pt(Vector2(-13, -18), Vector2(-15, -28 + w * 0.4), Vector2(-11 + w * 0.3, -33 + w)))
				var bu3 := _limb_blender.blend_chain(3, CatLimbBlender.promote_3pt_to_4pt(Vector2(-1, -18), Vector2(0, -28 - w * 0.4), Vector2(4 - w * 0.3, -32 - w)))
				_draw_digitigrade_leg(canvas, bu2, [5.6, 4.8, 4.1, 3.6], base, belly, out, 0.4, true)
				_draw_digitigrade_leg(canvas, bu3, [5.2, 4.5, 3.9, 3.5], base, belly, out, 0.4, true)

		"upright_scratch":
			var rake := sin(_time * 7.2) * 8.5
			_draw_feline_leg(canvas, Vector2(-4, -19), Vector2(-7, -10), Vector2(-2, -2), 7.2, 4.3, base, belly, out, false, true)
			_draw_feline_leg(canvas, Vector2(6, -48), Vector2(19, -52 + rake * 0.5), Vector2(28, -58 + rake), 5.8, 4.2, base, belly, out, true, true)

		"eat_lean":
			# Smoothly blended coat-patterned near hind haunch + front paw braced steadily beside the dish!
			var e2 := _limb_blender.blend_chain(2, CatLimbBlender.promote_3pt_to_4pt(Vector2(-13, -16), Vector2(-17, -8), Vector2(-9, -2)))
			var e3 := _limb_blender.blend_chain(3, CatLimbBlender.promote_3pt_to_4pt(Vector2(9, -18), Vector2(13, -9), Vector2(15, -2)))
			_draw_digitigrade_leg(canvas, e2, [6.6, 5.4, 4.2, 3.7], base, belly, out, 0.0, true)
			_draw_digitigrade_leg(canvas, e3, [5.6, 4.7, 4.0, 3.6], base, belly, out, 0.0, true)

		"litter_crouch":
			var dig := sin(_time * 6.2) * 6.5
			var l2 := _limb_blender.blend_chain(2, CatLimbBlender.promote_3pt_to_4pt(Vector2(-9, -18), Vector2(-11, -10), Vector2(-9, -2)))
			var l3 := _limb_blender.blend_chain(3, CatLimbBlender.promote_3pt_to_4pt(Vector2(9, -18), Vector2(13 + dig * 0.4, -11), Vector2(16 + dig, -2)))
			_draw_digitigrade_leg(canvas, l2, [6.6, 5.4, 4.2, 3.7], base, belly, out, 0.0, true)
			_draw_digitigrade_leg(canvas, l3, [5.6, 4.7, 4.0, 3.6], base, belly, out, 0.0, true)

		"sit":
			# Coat-matched folded near hind haunch with delicate fur-blended crease (NEVER covers tuxedo/tabby coat with flat paint!)
			var pat_sit := str(skin_dict.get("coat", {}).get("pattern_type", "solid"))
			var haunch_col := _coat_color("pattern_primary_color", "#1E293B") if pat_sit == "tuxedo" else base
			var haunch := _ellipse_points(Vector2(-10, -13), 13.0, 9.8, 18)
			canvas.draw_colored_polygon(haunch, haunch_col)
			var soft_h_out := haunch_col.darkened(0.42).lerp(out, 0.42)
			canvas.draw_arc(Vector2(-10, -13), 11.0, PI * 0.65, PI * 1.44, 12, soft_h_out, 1.35, true)
			var hl_n := float(_turn_frame.get("hind_step_lift", 0.0))
			var fl_n := float(_turn_frame.get("front_step_lift", 0.0))
			if visual_pose == "scratch_ear":
				var sc := sin(_time * 9.2) * 3.5
				_draw_feline_leg(canvas, Vector2(-8, -16), Vector2(-4, -34 + sc * 0.5), Vector2(1, -48 + sc), 6.2, 4.0, base, belly, out, true, true)
			else:
				var sn2 := _limb_blender.blend_chain(2, CatLimbBlender.promote_3pt_to_4pt(Vector2(-11, -9), Vector2(-7, -4.5 - hl_n * 0.3), Vector2(-4, -2.5 - hl_n * 0.6)))
				_draw_digitigrade_leg(canvas, sn2, [5.4, 4.8, 4.2, 3.7], base, belly, out, 0.0, true)

			if (visual_pose == "groom" or visual_pose == "face_wash") and str(_pose_frame.get("groom_side", "near")) == "near":
				var elb_w: Vector2 = _pose_frame.get("wash_elbow_pos", Vector2(17.0, -44.0))
				var paw_w: Vector2 = _pose_frame.get("wash_paw_pos", Vector2(12.0, -54.0))
				_draw_feline_leg(canvas, Vector2(7, -34), elb_w, paw_w, 5.4, 3.8, base, belly, out, true, true)
			elif visual_pose == "miss_embarrassed" and bool(_action_frame.get("miss_cover_lick", false)):
				# Module 3: Embarrassed pounce-miss sheepish paw-lick cover-up!
				var lk := sin(_time * 9.0) * 1.6
				_draw_feline_leg(canvas, Vector2(7, -32), Vector2(16, -39 + lk * 0.5), Vector2(13, -48 + lk), 5.4, 3.8, base, belly, out, true, true)
			elif visual_pose == "watch_fish":
				var tap := maxf(0.0, sin(_time * 2.5))
				if tap > 0.3:
					_draw_feline_leg(canvas, Vector2(6, -30), Vector2(19, -34 - tap * 5.5), Vector2(28, -36 - tap * 7.2), 5.6, 4.0, base, belly, out, true, true)
				else:
					_draw_feline_leg(canvas, Vector2(6, -28), Vector2(7, -15), Vector2(7, -2), 5.8, 4.1, base, belly, out, false, true)
			elif visual_pose == "play_yarn":
				var swat := sin(_time * 4.4) * 8.0
				_draw_feline_leg(canvas, Vector2(6, -28), Vector2(15 + swat * 0.4, -18), Vector2(22 + swat, -4), 5.8, 4.1, base, belly, out, false, true)
				var yb := Vector2(36.0 + swat * 1.1, -9.0)
				canvas.draw_circle(yb, 7.2, Color("#FB7185"))
				canvas.draw_arc(yb, 7.2, 0, TAU, 14, out, 1.6, true)
			elif visual_pose == "box_tussle":
				var bap := sin(_time * 7.2) * 8.0
				_draw_feline_leg(canvas, Vector2(6, -30), Vector2(16, -34 + bap * 0.4), Vector2(24, -32 + bap), 5.6, 4.0, base, belly, out, false, true)
			elif visual_pose == "knead":
				var kn := absf(sin(_time * 3.2)) * 5.0
				_draw_feline_leg(canvas, Vector2(6, -28), Vector2(8, -15 - kn), Vector2(10, -3 - kn), 5.8, 4.1, base, belly, out, false, true)
			else:
				var sn3 := _limb_blender.blend_chain(3, CatLimbBlender.promote_3pt_to_4pt(Vector2(5.2, -28.0), Vector2(5.5, -15.0 - fl_n * 0.4), Vector2(5.2, -2.0 - fl_n)))
				_draw_digitigrade_leg(canvas, sn3, [5.6, 4.9, 4.2, 3.7], base, belly, out, 0.0, true)

		"loaf":
			for px: float in [8.0, 20.0]:
				var nub := _ellipse_points(Vector2(px, -4.5), 6.4, 4.0, 12)
				canvas.draw_colored_polygon(nub, belly)
				canvas.draw_arc(Vector2(px, -4.5), 5.6, -0.1 * PI, 1.05 * PI, 10, out, 2.0, true)

		"sleep":
			var p_tw := float(_pose_frame.get("sleep_paw_twitch", 0.0)) * 2.4
			var paw := _ellipse_points(Vector2(19.0 + p_tw * 0.6, -5.5 - p_tw), 7.2, 4.2, 12)
			canvas.draw_colored_polygon(paw, belly)
			canvas.draw_polyline(paw + PackedVector2Array([paw[0]]), out, 2.0, true)

		"stretch":
			var nf_ext := float(_pose_frame.get("stretch_fore_ext", 0.8))
			var nh_ext := float(_pose_frame.get("stretch_hind_ext", 0.0))
			var st2 := _limb_blender.blend_chain(2, CatLimbBlender.promote_3pt_to_4pt(Vector2(-10, -32), Vector2(-12 - nh_ext * 6.5, -16), Vector2(-10 - nh_ext * 13.0, -2 - nh_ext * 2.0)))
			var st3 := _limb_blender.blend_chain(3, CatLimbBlender.promote_3pt_to_4pt(Vector2(10, -17), Vector2(16 + nf_ext * 7.5, -9), Vector2(22 + nf_ext * 12.5, -2)))
			_draw_digitigrade_leg(canvas, st2, [6.8, 5.6, 4.4, 3.8], base, belly, out, 0.0, true)
			_draw_digitigrade_leg(canvas, st3, [5.6, 4.8, 4.1, 3.7], base, belly, out, 0.0, true)

		"stalk":
			var sk2 := _limb_blender.blend_chain(2, CatLimbBlender.promote_3pt_to_4pt(Vector2(-11, -20), Vector2(-14, -10), Vector2(-10, -2)))
			var sk3 := _limb_blender.blend_chain(3, CatLimbBlender.promote_3pt_to_4pt(Vector2(10, -18), Vector2(16, -9), Vector2(20, -2)))
			_draw_digitigrade_leg(canvas, sk2, [6.8, 5.6, 4.3, 3.8], base, belly, out, 0.0, true)
			_draw_digitigrade_leg(canvas, sk3, [5.6, 4.8, 4.1, 3.7], base, belly, out, 0.0, true)

		"scared":
			var sc2 := _limb_blender.blend_chain(2, CatLimbBlender.promote_3pt_to_4pt(Vector2(-10, -26), Vector2(-11, -14), Vector2(-11, -2)))
			var sc3 := _limb_blender.blend_chain(3, CatLimbBlender.promote_3pt_to_4pt(Vector2(10, -26), Vector2(12, -14), Vector2(13, -2)))
			_draw_digitigrade_leg(canvas, sc2, [6.6, 5.4, 4.2, 3.7], base, belly, out, 0.0, true)
			_draw_digitigrade_leg(canvas, sc3, [5.8, 4.8, 4.1, 3.7], base, belly, out, 0.0, true)

		"picked_up":
			var sw := -sin(_time * 7.5) * 4.0
			_draw_feline_leg(canvas, Vector2(-10, -45), Vector2(-15, -33), Vector2(-13, -24), 5.2, 3.8, base, belly, out, true, true)
			_draw_feline_leg(canvas, Vector2(10, -45), Vector2(15, -33), Vector2(13, -24), 5.2, 3.8, base, belly, out, true, true)
			_draw_feline_leg(canvas, Vector2(10, -4), Vector2(13 + sw, 8), Vector2(12 + sw * 1.3, 18), 6.4, 4.2, base, belly, out, true, true)

		"box":
			var peek_paw := sin(_time * 1.9) * 2.5
			for side: float in [-1.0, 1.0]:
				var px: float = side * 15.0
				var p := _ellipse_points(Vector2(px, -36.0 + peek_paw * 0.4), 6.6, 4.8, 12)
				canvas.draw_colored_polygon(p, belly)
				canvas.draw_polyline(p + PackedVector2Array([p[0]]), out, 2.0, true)
				canvas.draw_line(Vector2(px - 2.0, -34.0 + peek_paw * 0.4), Vector2(px - 2.0, -31.5 + peek_paw * 0.4), out, 1.2)
				canvas.draw_line(Vector2(px + 2.0, -34.0 + peek_paw * 0.4), Vector2(px + 2.0, -31.5 + peek_paw * 0.4), out, 1.2)

	# Seamless Tail-Root Fur Blend Cap painted ABOVE _torso_outline so tail grows organically from the croup!
	if _tail_fill.visible and _tail_pts.size() >= 2 and not tp in ["sleep", "loaf", "belly_up", "box", "typing"]:
		var pat_tr := str(skin_dict.get("coat", {}).get("pattern_type", "solid"))
		var root_col := _coat_color("pattern_primary_color", "#1E293B") if pat_tr == "tuxedo" else (base.lerp(_tail_fill.default_color, 0.45) if pat_tr == "siamese" else base)
		var p0 := _tail_pts[0]
		var p1 := _tail_pts[0].lerp(_tail_pts[1], 0.42)
		var r_root := _tail_fill.width * 0.36
		_draw_tapered_segment(canvas, p0 + Vector2(2.0, 0.4), p1, r_root * 1.12, r_root * 0.92, root_col, true, true)

	# Subtle warm under-chin depth shadow + neck accessories
	if tp != "sleep" and tp != "box" and tp != "belly_up":
		var neck := Vector2(10, -44)
		if tp == "walk":
			neck = Vector2(21, -42.5)
		elif tp in ["stalk", "stretch", "eat_lean"]:
			neck = Vector2(21, -37)
		elif tp == "upright_scratch":
			neck = Vector2(8, -56)
		elif tp == "climb_vertical":
			neck = Vector2(0, -54)
		elif tp == "picked_up":
			neck = Vector2(0, -56)
		elif tp == "loaf":
			neck = Vector2(16, -27)
		elif tp == "typing":
			neck = Vector2(0, -44)
		canvas.draw_colored_polygon(_ellipse_points(neck + Vector2(0, 2), 11.0, 4.2, 12), Color(0.18, 0.10, 0.08, 0.12))
		_draw_neck_accessory(canvas, neck)

func _draw_neck_accessory(canvas: Node2D, neck: Vector2) -> void:
	CatLayerRenderer.draw_neck_accessory(canvas, accessories, neck)

func _draw_tail_art(canvas: Node2D) -> void:
	if not _tail_fill.visible or _tail_pts.size() < 7:
		return
	var coat: Dictionary = skin_dict.get("coat", {})
	var art_id := str(skin_dict.get("art_overlay", ""))
	if art_id == "cyber_egyptian":
		var cyan := Color("#2AF5E4")
		for ring_cfg in [[3, 0.85, 2.4], [4, 0.62, 2.0]]:
			var idx: int = int(ring_cfg[0])
			var p_prev := _tail_pts[idx - 1]
			var p_cur := _tail_pts[idx]
			var p_next := _tail_pts[idx + 1]
			var dir := (p_next - p_prev).normalized()
			if dir.length_squared() < 0.01:
				dir = Vector2.RIGHT
			var perp := Vector2(-dir.y, dir.x) * (_tail_fill.width * 0.48)
			canvas.draw_line(p_cur - perp, p_cur + perp, Color(cyan.r, cyan.g, cyan.b, float(ring_cfg[1])), float(ring_cfg[2]), true)
	else:
		CatLayerRenderer.draw_tail_coat_patterns(canvas, _tail_pts, _tail_fill.width, coat)
	if coat.has("tail_tip_color"):
		var tip_col := Color(str(coat["tail_tip_color"]))
		var p5 := _tail_pts[5]
		var p6 := _tail_pts[6]
		var r5 := _tail_fill.width * 0.42
		var r6 := _tail_fill.width * 0.30
		_draw_tapered_segment(canvas, p5, p6, r5, r6, tip_col, true, true)

func _draw_torso_art(canvas: Node2D) -> void:
	# Sprint 6: Full-body dorsal piloerection fur tufts when frightened across ALL 13 breeds (never during athletic jumps!)
	if visual_pose == "scared_hide" or (visual_pose != "falling" and float(_affect_state.get("piloerection", 0.0)) > 0.5):
		CatLayerRenderer.draw_piloerection_tufts(canvas, _coat_color("base_color", "#F59E42"), _warm_outline_color(), _time)
	if str(skin_dict.get("art_overlay", "")) != "cyber_egyptian":
		return
	var tp := _torso_pose_for(visual_pose)
	if tp in ["box", "sleep"]:
		return
	var gold := Color("#E9B24A")
	var cyan := Color("#2AF5E4")
	var ink := Color("#0E0F16", 0.48)
	var jewel := Color("#FFD879")

	# Side-profile walking/running/stalking layout: golden collar wraps around front neck/chest,
	# cyan PCB circuits flow cleanly along the horizontal flank (100% inside somatotype torso!)
	if tp in ["walk", "eat_lean", "stalk", "stretch"]:
		var tlen_a: float = float(_body_profile.get("torso_len", 1.0)) if tp == "walk" else 1.0
		var llen_a: float = float(_body_profile.get("leg_len", 1.0)) if tp == "walk" else 1.0
		var ys := (-7.5 - (llen_a - 1.0) * 14.0) if tp == "walk" else 0.0
		var xs := tlen_a
		var col_poly := PackedVector2Array([
			Vector2(14.0 * xs, -42.5 + ys), Vector2(25.0 * xs, -40.5 + ys), Vector2(28.5 * xs, -34.0 + ys),
			Vector2(24.0 * xs, -27.5 + ys), Vector2(15.5 * xs, -30.0 + ys), Vector2(11.5 * xs, -36.5 + ys)
		])
		canvas.draw_colored_polygon(col_poly, gold)
		canvas.draw_polyline(PackedVector2Array([Vector2(14.0 * xs, -42.5 + ys), Vector2(25.0 * xs, -40.5 + ys), Vector2(28.5 * xs, -34.0 + ys)]), Color(cyan.r, cyan.g, cyan.b, 0.92), 1.4, true)
		canvas.draw_line(Vector2(14.5 * xs, -37.5 + ys), Vector2(24.5 * xs, -34.0 + ys), ink, 1.0, true)
		var g_c := Vector2(21.5 * xs, -33.8 + ys)
		var g_hex := PackedVector2Array([
			g_c + Vector2(0.0, -3.0), g_c + Vector2(2.6, -1.5), g_c + Vector2(2.6, 1.5),
			g_c + Vector2(0.0, 3.0), g_c + Vector2(-2.6, 1.5), g_c + Vector2(-2.6, -1.5)
		])
		canvas.draw_colored_polygon(g_hex, Color(cyan.r, cyan.g, cyan.b, 0.95))
		canvas.draw_circle(g_c, 1.2, jewel)
		# Sleek horizontal flank PCB circuit traces & glowing cyber nodes
		canvas.draw_polyline(PackedVector2Array([
			Vector2(10.0 * xs, -35.0 + ys), Vector2(-4.0 * xs, -35.0 + ys), Vector2(-11.0 * xs, -31.5 + ys), Vector2(-23.5 * xs, -31.5 + ys)
		]), Color(cyan.r, cyan.g, cyan.b, 0.82), 1.35, true)
		canvas.draw_polyline(PackedVector2Array([
			Vector2(7.5 * xs, -29.0 + ys), Vector2(-6.5 * xs, -29.0 + ys), Vector2(-12.5 * xs, -26.0 + ys), Vector2(-21.5 * xs, -26.0 + ys)
		]), Color(cyan.r, cyan.g, cyan.b, 0.58), 1.15, true)
		canvas.draw_rect(Rect2(Vector2(-25.8 * xs, -32.8 + ys), Vector2(2.6, 2.6)), Color(cyan.r, cyan.g, cyan.b, 0.72), true)
		canvas.draw_rect(Rect2(Vector2(-16.5 * xs, -37.2 + ys), Vector2(2.2, 2.2)), Color(cyan.r, cyan.g, cyan.b, 0.55), true)
		return

	if tp == "climb_vertical":
		# Side-profile vertical wall-clinging collar & spine PCB traces
		var cc := PackedVector2Array([
			Vector2(-7.0, -51.0), Vector2(9.5, -52.0), Vector2(11.5, -45.5), Vector2(-6.5, -44.5)
		])
		canvas.draw_colored_polygon(cc, gold)
		canvas.draw_line(Vector2(-7.0, -51.0), Vector2(9.5, -52.0), Color(cyan.r, cyan.g, cyan.b, 0.92), 1.4, true)
		canvas.draw_polyline(PackedVector2Array([
			Vector2(-2.0, -42.0), Vector2(-2.0, -30.0), Vector2(-7.0, -24.0), Vector2(-7.0, -14.0)
		]), Color(cyan.r, cyan.g, cyan.b, 0.82), 1.35, true)
		canvas.draw_polyline(PackedVector2Array([
			Vector2(4.0, -42.0), Vector2(4.0, -28.0), Vector2(0.0, -22.0), Vector2(0.0, -13.0)
		]), Color(cyan.r, cyan.g, cyan.b, 0.58), 1.15, true)
		canvas.draw_rect(Rect2(Vector2(-11.0, -34.0), Vector2(2.6, 2.6)), Color(cyan.r, cyan.g, cyan.b, 0.70), true)
		return

	if tp == "sun_sprawl":
		# Relaxed side-lying basking collar hugging right shoulder + horizontal flank PCB circuits (100% inside silhouette!)
		var sc_poly := PackedVector2Array([
			Vector2(10.0, -21.0), Vector2(19.0, -19.5), Vector2(22.5, -13.0),
			Vector2(19.0, -6.5), Vector2(11.5, -8.0), Vector2(8.5, -15.0)
		])
		canvas.draw_colored_polygon(sc_poly, gold)
		canvas.draw_polyline(PackedVector2Array([Vector2(10.0, -21.0), Vector2(19.0, -19.5), Vector2(22.5, -13.0)]), Color(cyan.r, cyan.g, cyan.b, 0.90), 1.3, true)
		canvas.draw_line(Vector2(10.5, -15.5), Vector2(19.5, -13.0), ink, 0.95, true)
		var sg_c := Vector2(16.2, -13.2)
		canvas.draw_circle(sg_c, 2.3, Color(cyan.r, cyan.g, cyan.b, 0.95))
		canvas.draw_circle(sg_c, 1.0, jewel)
		canvas.draw_polyline(PackedVector2Array([
			Vector2(7.0, -16.5), Vector2(-5.0, -16.5), Vector2(-11.0, -13.0), Vector2(-23.0, -13.0)
		]), Color(cyan.r, cyan.g, cyan.b, 0.80), 1.3, true)
		canvas.draw_polyline(PackedVector2Array([
			Vector2(5.5, -11.0), Vector2(-7.0, -11.0), Vector2(-12.0, -8.0), Vector2(-21.0, -8.0)
		]), Color(cyan.r, cyan.g, cyan.b, 0.56), 1.1, true)
		canvas.draw_rect(Rect2(Vector2(-25.2, -14.2), Vector2(2.4, 2.4)), Color(cyan.r, cyan.g, cyan.b, 0.72), true)
		return

	if tp == "chase_tail_c":
		# Curled C-crouch profile collar & flank PCB circuits snugly inside crouched curve
		var ct_poly := PackedVector2Array([
			Vector2(4.0, -39.0), Vector2(14.0, -37.0), Vector2(18.5, -30.5),
			Vector2(14.5, -24.5), Vector2(6.5, -26.5), Vector2(2.5, -33.0)
		])
		canvas.draw_colored_polygon(ct_poly, gold)
		canvas.draw_polyline(PackedVector2Array([Vector2(4.0, -39.0), Vector2(14.0, -37.0), Vector2(18.5, -30.5)]), Color(cyan.r, cyan.g, cyan.b, 0.90), 1.3, true)
		canvas.draw_line(Vector2(5.0, -34.0), Vector2(15.0, -30.5), ink, 0.95, true)
		var cg_c := Vector2(12.0, -30.8)
		canvas.draw_circle(cg_c, 2.3, Color(cyan.r, cyan.g, cyan.b, 0.95))
		canvas.draw_circle(cg_c, 1.0, jewel)
		canvas.draw_polyline(PackedVector2Array([
			Vector2(1.5, -34.0), Vector2(-8.0, -34.0), Vector2(-13.5, -29.5), Vector2(-20.5, -29.5)
		]), Color(cyan.r, cyan.g, cyan.b, 0.80), 1.3, true)
		canvas.draw_polyline(PackedVector2Array([
			Vector2(0.5, -28.0), Vector2(-9.0, -28.0), Vector2(-13.5, -24.0), Vector2(-19.0, -24.0)
		]), Color(cyan.r, cyan.g, cyan.b, 0.56), 1.1, true)
		canvas.draw_rect(Rect2(Vector2(-22.2, -30.8), Vector2(2.4, 2.4)), Color(cyan.r, cyan.g, cyan.b, 0.72), true)
		return

	# Map Egyptian royal collar, Ankh & cyber PCB circuits cleanly onto upright/seated torso poses!
	var center := Vector2(1.0, -28.0)
	var sx := 1.0
	var sy := 1.0
	var rot := 0.0
	match tp:
		"sit", "typing":
			var sit_w_a: float = float(_body_profile.get("sit_slender", 1.0))
			var nlen_a: float = float(_body_profile.get("neck_len", 1.0))
			center = Vector2(0.0, -31.5 - (nlen_a - 1.0) * 9.0)
			sx = 0.84 * sit_w_a
			sy = 0.96
		"loaf":
			center = Vector2(3.0, -16.5)
			sx = 0.98
			sy = 0.58
		"upright_scratch":
			center = Vector2(4.0, -38.0)
			sx = 0.88
			sy = 1.0
		"climb_vertical", "picked_up":
			center = Vector2(0.0, -33.0)
			sx = 0.82
			sy = 0.94
		"belly_up":
			center = Vector2(-2.0, -13.0)
			sx = 0.86
			sy = 0.45
		"scared":
			center = Vector2(0.0, -36.0)
			sx = 0.90
			sy = 0.74

	var xform := func(pt: Vector2) -> Vector2:
		var scaled := Vector2(pt.x * sx, pt.y * sy)
		if absf(rot) > 0.001:
			scaled = scaled.rotated(rot)
		return center + scaled

	# 1. Full-width Golden Egyptian Broad Collar (Usekh) matching Image #1 seamlessly across neck/shoulders!
	var collar_top: Array[Vector2] = [
		xform.call(Vector2(-18.5, -20.5)),
		xform.call(Vector2(-9.0, -18.5)),
		xform.call(Vector2(0.0, -17.8)),
		xform.call(Vector2(9.0, -18.5)),
		xform.call(Vector2(18.5, -20.5))
	]
	var collar_bot: Array[Vector2] = [
		xform.call(Vector2(19.5, -11.5)),
		xform.call(Vector2(9.5, -9.2)),
		xform.call(Vector2(0.0, -8.5)),
		xform.call(Vector2(-9.5, -9.2)),
		xform.call(Vector2(-19.5, -11.5))
	]
	var collar_poly := PackedVector2Array()
	for pt in collar_top:
		collar_poly.append(pt)
	for pt in collar_bot:
		collar_poly.append(pt)
	canvas.draw_colored_polygon(collar_poly, gold)
	# Subtle cyan collar rim + 3 crisp dark horizontal engraved tiers
	canvas.draw_polyline(PackedVector2Array(collar_top), Color(cyan.r, cyan.g, cyan.b, 0.85), 1.3, true)
	for tier_off: float in [2.6, 5.2, 7.6]:
		var tier_pts := PackedVector2Array([
			xform.call(Vector2(-17.8, -19.8 + tier_off)),
			xform.call(Vector2(0.0, -17.2 + tier_off)),
			xform.call(Vector2(17.8, -19.8 + tier_off))
		])
		canvas.draw_polyline(tier_pts, Color(ink.r, ink.g, ink.b, 0.36), 0.9, true)

	# 2. Hexagonal Cyan Chest Gem + Warm Golden Jewel Core centered on collar bottom
	var gem_c: Vector2 = xform.call(Vector2(0.0, -10.8))
	var hex := PackedVector2Array([
		gem_c + Vector2(0.0, -3.5), gem_c + Vector2(3.1, -1.6), gem_c + Vector2(3.1, 1.6),
		gem_c + Vector2(0.0, 3.5), gem_c + Vector2(-3.1, 1.6), gem_c + Vector2(-3.1, -1.6)
	])
	canvas.draw_colored_polygon(hex, Color(cyan.r, cyan.g, cyan.b, 0.96))
	canvas.draw_circle(gem_c, 1.35, jewel)

	# 3. Clean Glowing Neon Cyan Ankh (☥) centered on obsidian chest (exact Image #1 focal emblem!)
	var ankh_loop_c: Vector2 = xform.call(Vector2(0.0, -2.5))
	canvas.draw_arc(ankh_loop_c, 3.0, 0.0, TAU, 16, Color(cyan.r, cyan.g, cyan.b, 0.94), 1.55, true)
	canvas.draw_line(xform.call(Vector2(0.0, 0.5)), xform.call(Vector2(0.0, 12.2)), Color(cyan.r, cyan.g, cyan.b, 0.94), 1.55, true)
	canvas.draw_line(xform.call(Vector2(-5.4, 5.2)), xform.call(Vector2(5.4, 5.2)), Color(cyan.r, cyan.g, cyan.b, 0.94), 1.55, true)

	# 4. Crisp Twin Symmetrical Cyber PCB Circuit Traces down left/right flanks
	for side: float in [-1.0, 1.0]:
		var inner_trace := PackedVector2Array([
			xform.call(Vector2(side * 9.5, -7.5)),
			xform.call(Vector2(side * 9.5, 4.5)),
			xform.call(Vector2(side * 15.0, 10.2)),
			xform.call(Vector2(side * 15.0, 18.0))
		])
		canvas.draw_polyline(inner_trace, Color(cyan.r, cyan.g, cyan.b, 0.80), 1.35, true)
		var outer_trace := PackedVector2Array([
			xform.call(Vector2(side * 15.8, -6.5)),
			xform.call(Vector2(side * 15.8, 2.0)),
			xform.call(Vector2(side * 19.8, 6.8)),
			xform.call(Vector2(side * 19.8, 14.5))
		])
		canvas.draw_polyline(outer_trace, Color(cyan.r, cyan.g, cyan.b, 0.52), 1.1, true)

func _draw_head_art(canvas: Node2D) -> void:
	if str(skin_dict.get("art_overlay", "")) != "cyber_egyptian":
		return
	var sil: Dictionary = skin_dict.get("silhouette", {})
	var hs := clampf(float(sil.get("head_scale", 1.0)), 0.88, 1.15)
	var ear_sz := clampf(float(sil.get("ear_size", 1.0)), 0.85, 1.38)
	var ear_pt := clampf(float(sil.get("ear_pointiness", 1.0)), 0.85, 1.45)
	var gold := Color("#E9B24A")
	var cyan := Color("#2AF5E4")
	var ink := Color("#0E0F16", 0.92)

	# 1. Subtle Golden Pharaoh Ear Tips aligned to harmonized 0.85x sleek dome head + 2.5D reverse ear parallax!
	var s_hs := hs * 0.85
	var ear_px := -_head_look_25d.x * 1.4
	var etip_y := (-18.5 - 12.2 * ear_sz * (0.88 + 0.12 * ear_pt)) * 0.85
	var etip_x := 18.8 * s_hs
	for side: float in [-1.0, 1.0]:
		var ear_cap := PackedVector2Array([
			Vector2(side * (etip_x - 2.1) + ear_px, etip_y + 5.6),
			Vector2(side * (etip_x - 0.1) + ear_px, etip_y + 0.9),
			Vector2(side * (etip_x + 1.2) + ear_px, etip_y + 6.2)
		])
		canvas.draw_colored_polygon(ear_cap, gold)

	# 2. Clipped Golden Egyptian Nemes Crown across harmonized upper dome
	var crown := PackedVector2Array([
		Vector2(-24.8 * s_hs, -5.2 * s_hs),
		Vector2(-21.8 * s_hs, -13.0 * s_hs),
		Vector2(-11.0 * s_hs, -18.0 * s_hs),
		Vector2(0.0, -19.2 * s_hs),
		Vector2(11.0 * s_hs, -18.0 * s_hs),
		Vector2(21.8 * s_hs, -13.0 * s_hs),
		Vector2(24.8 * s_hs, -5.2 * s_hs),
		Vector2(13.5 * s_hs, -7.8 * s_hs),
		Vector2(0.0, -9.8 * s_hs),
		Vector2(-13.5 * s_hs, -7.8 * s_hs)
	])
	canvas.draw_colored_polygon(crown, gold)
	canvas.draw_polyline(PackedVector2Array([
		Vector2(-24.0 * s_hs, -5.4 * s_hs), Vector2(-12.5 * s_hs, -7.9 * s_hs),
		Vector2(0.0, -9.9 * s_hs), Vector2(12.5 * s_hs, -7.9 * s_hs), Vector2(24.0 * s_hs, -5.4 * s_hs)
	]), Color(ink.r, ink.g, ink.b, 0.72), 1.0, true)

	# 3. Forehead Eye of Horus Emblem with 2.5D spherical head parallax!
	var f_off := Vector2(_head_look_25d.x * 2.4, _head_look_25d.y * 1.3)
	var brow := PackedVector2Array([
		Vector2(-6.8, -14.5) + f_off, Vector2(-3.2, -15.6) + f_off, Vector2(0.0, -15.9) + f_off, Vector2(3.2, -15.6) + f_off, Vector2(6.8, -14.5) + f_off
	])
	canvas.draw_polyline(brow, ink, 1.3, true)
	var horus_ring := _ellipse_points(Vector2(0.0, -11.7) + f_off, 4.4, 2.3, 16)
	canvas.draw_polyline(horus_ring + PackedVector2Array([horus_ring[0]]), ink, 1.3, true)
	canvas.draw_circle(Vector2(0.0, -11.7) + f_off, 2.0, Color(cyan.r, cyan.g, cyan.b, 0.98))
	canvas.draw_polyline(PackedVector2Array([
		Vector2(0.0, -9.3) + f_off, Vector2(0.0, -7.2) + f_off, Vector2(-1.2, -6.1) + f_off, Vector2(-1.9, -5.6) + f_off
	]), ink, 1.05, true)

	# 4. Sleek Cyber-Egyptian Winged Temple Accents & Subtle Vertical Nose Bridge
	for side: float in [-1.0, 1.0]:
		canvas.draw_polyline(PackedVector2Array([
			Vector2(side * 13.4, -1.6) + f_off * 0.65, Vector2(side * 17.4, -3.5) + f_off * 0.45, Vector2(side * 20.6, -6.0) + f_off * 0.25
		]), Color(cyan.r, cyan.g, cyan.b, 0.94), 1.45, true)
		canvas.draw_polyline(PackedVector2Array([
			Vector2(side * 12.8, -3.6) + f_off * 0.65, Vector2(side * 16.6, -5.4) + f_off * 0.45, Vector2(side * 19.8, -7.6) + f_off * 0.25
		]), Color(gold.r, gold.g, gold.b, 0.78), 0.9, true)
	canvas.draw_line(Vector2(0.0, -6.4) + f_off, Vector2(0.0, 3.0) + f_off, Color(gold.r, gold.g, gold.b, 0.65), 1.05, true)

# --- 18 Expressive 2.5D Spherical-Perspective Feline Faces ---

func _draw_face_and_headgear(canvas: Node2D) -> void:
	var coat: Dictionary = skin_dict.get("coat", {})
	var sil: Dictionary = skin_dict.get("silhouette", {})
	var out := _warm_outline_color()
	var nose := _coat_color("nose_color", "#F28BA8")
	var mouth_col := Color(str(coat.get("mouth_color", ""))) if coat.has("mouth_color") else out
	var ear_in := _coat_color("ear_inner_color", "#F8BBD0")
	var eye_l := _coat_color("eye_left_color", "#10B981")
	var eye_r := _coat_color("eye_right_color", "#10B981")
	var ear_style := str(sil.get("ear_style", "pointed"))
	var hs := clampf(float(sil.get("head_scale", 1.0)), 0.88, 1.15) * 0.85
	var ear_sz := clampf(float(sil.get("ear_size", 1.0)), 0.85, 1.38)
	var ear_pt := clampf(float(sil.get("ear_pointiness", 1.0)), 0.85, 1.45)
	var is_cyber := str(skin_dict.get("art_overlay", "")) == "cyber_egyptian"

	# 2.5D Spherical Head Parallax offsets (KuroCat / Live2D projection!)
	var p25 := Vector2(_head_look_25d.x * 3.1, _head_look_25d.y * 1.9)
	var ear_px := -_head_look_25d.x * 1.4
	var ear_flat_y := maxf(0.0, _ear_mood) * 4.5 # Airplane ears flatten outward/down!

	if ear_style != "folded":
		# Module 5: Independent Unilateral Radar Ear Swivel (single-side acoustic stimulus rotates ONLY that ear!)
		var lt := _ear_l_twitch * 2.0 + clampf(-_radar_ear_bias * 1.4, -1.2, 1.4) + _facial_layer.ear_angle_l * 0.22 + _facial_layer.ear_radar_l * 0.14
		var rt := _ear_r_twitch * 2.0 + clampf(_radar_ear_bias * 1.4, -1.2, 1.4) + _facial_layer.ear_angle_r * 0.22 + _facial_layer.ear_radar_r * 0.14
		var in_tip_y := (-17.5 - 9.2 * ear_sz * (0.88 + 0.12 * ear_pt)) * 0.85 + ear_flat_y
		var rad_ly := absf(_facial_layer.ear_radar_l) * 0.06
		var rad_ry := absf(_facial_layer.ear_radar_r) * 0.06
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(-20.4 * hs + ear_px, -11.5 * hs), Vector2(-12.4 * hs + ear_px, -16.2 * hs), Vector2(-18.4 * hs + lt + ear_px - ear_flat_y * 0.6, in_tip_y + rad_ly)]), ear_in)
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(20.4 * hs + ear_px, -11.5 * hs), Vector2(12.4 * hs + ear_px, -16.2 * hs), Vector2(18.4 * hs - rt + ear_px + ear_flat_y * 0.6, in_tip_y + rad_ry)]), ear_in)

	var base_lum := _coat_color("base_color", "#F59E42").get_luminance()
	if not is_cyber and base_lum > 0.36:
		var blush_a := 0.45 if visual_pose in ["head_pat", "belly_roll", "belly_bask", "chin_scratch", "cuddle_nap"] else 0.26
		canvas.draw_colored_polygon(_ellipse_points(Vector2(-13.8, 6.8) + p25, 3.9, 2.1, 12), Color(1.0, 0.55, 0.68, blush_a))
		canvas.draw_colored_polygon(_ellipse_points(Vector2(13.8, 6.8) + p25, 3.9, 2.1, 12), Color(1.0, 0.55, 0.68, blush_a))

	# 18 Distinct Eye Expressions (with 2.5D foreshortening + multi-stage drowsy Sleep lie_down/wake_up + dynamic pupil dilation!)
	var sleep_eye_open := float(_pose_frame.get("eye_open_mult", 0.0)) if visual_pose in ["sleep", "cuddle_nap"] else 1.0
	var is_sleep := visual_pose in ["sleep", "cuddle_nap"] and sleep_eye_open < 0.18
	var is_dreamy := visual_pose == "sun_sprawl" or (visual_pose in ["sleep", "cuddle_nap"] and sleep_eye_open >= 0.18)
	var head_pat_open_eyes := (visual_pose == "head_pat" and str(cat_snapshot.get("pet_reaction_variant", "")) in ["head_tilt", "aloof_glance"])
	var is_happy := (visual_pose in ["celebrate_catch", "knead", "groom", "face_wash", "social_groom", "eat", "drink_water", "head_pat", "belly_roll", "belly_bask", "chin_scratch", "rub_edge"]) and not head_pat_open_eyes
	var is_yawn_now := (visual_pose == "yawn") or bool(_pose_frame.get("stretch_yawn", false))
	var is_squint_gt := visual_pose in ["use_litter", "scratch_post", "climb_wall", "climb_tree", "sneeze", "scratch_ear", "shake_body"] or is_yawn_now
	var is_embarrassed := visual_pose == "miss_embarrassed"
	var is_dizzy := is_sick
	var is_starry := (not GameManager.thrown_treats.is_empty() or not GameManager.bouncy_balls.is_empty()) and visual_pose == "run"
	var is_wide := visual_pose in ["scared_hide", "chase_mouse", "zoomies", "stalk_mouse", "pounce_prep", "falling", "chase_tail", "play_yarn", "curious_tilt"]
	var is_calm_slit := visual_pose in ["loaf", "perch_window", "perch_high"] and not is_hovered
	var slow_blink_closed := _slow_blink_timer > 0.14 and _slow_blink_timer < 0.72
	var blink_closed := _blink_amt > 0.35 or slow_blink_closed
	var lash_col := Color("#E9B24A") if is_cyber else out

	for idx in range(2):
		var side_s := -1.0 if idx == 0 else 1.0
		var ex := side_s * 8.8 + p25.x
		var ey := 1.4 + p25.y
		# 2.5D spherical foreshortening: far-side eye gently narrows horizontally when turning head!
		var is_far_eye := (side_s * _head_look_25d.x) < 0.0
		var fore_x := (1.0 - absf(_head_look_25d.x) * 0.14) if is_far_eye else 1.0

		if is_dizzy:
			canvas.draw_arc(Vector2(ex, ey), 4.0, 0, PI * 1.6, 12, lash_col, 1.8, true)
			canvas.draw_arc(Vector2(ex, ey), 1.9, 0, PI * 1.4, 8, lash_col, 1.4, true)
		elif is_sleep:
			canvas.draw_arc(Vector2(ex, ey - 0.8), 4.4, 0.14 * PI, 0.86 * PI, 12, lash_col, 2.0, true)
		elif is_dreamy:
			# Dreamy half-closed basking sun-sprawl eyes!
			var r_d := 5.6
			canvas.draw_colored_polygon(_ellipse_points(Vector2(ex, ey + 1.0), r_d * fore_x, 2.8, 12), eye_l if idx == 0 else eye_r)
			canvas.draw_colored_polygon(_ellipse_points(Vector2(ex, ey + 1.2), 3.6 * fore_x, 2.2, 12), Color("#0D101A"))
			canvas.draw_line(Vector2(ex - r_d * fore_x, ey - 0.8), Vector2(ex + r_d * fore_x, ey - 0.8), lash_col, 1.8, true)
		elif is_happy or blink_closed:
			canvas.draw_arc(Vector2(ex, ey + 2.0), 4.4, 1.14 * PI, 1.86 * PI, 12, lash_col, 2.0, true)
		elif is_squint_gt:
			canvas.draw_line(Vector2(ex - 3.4 * side_s, ey - 2.6), Vector2(ex + 3.0 * side_s, ey), lash_col, 2.0, true)
			canvas.draw_line(Vector2(ex + 3.0 * side_s, ey), Vector2(ex - 3.4 * side_s, ey + 2.6), lash_col, 2.0, true)
		elif is_embarrassed:
			canvas.draw_line(Vector2(ex - 4.2, ey + 0.8), Vector2(ex + 4.2, ey + 0.8), lash_col, 2.0, true)
		else:
			# Module 4: Glassy Luminous Ring Eyes + Dual-Driven Vertical Slit<->Round Pupils + Independent Upper/Lower Curved Eyelids!
			var wink_delta := (_facial_layer.asymmetric_wink if idx == 0 else -_facial_layer.asymmetric_wink) * 0.45
			var r := (6.4 if is_wide else 6.1) * clampf(0.88 + _facial_layer.eye_open * 0.12, 0.86, 1.08)
			var ry_open := r * clampf(_facial_layer.eye_open - maxf(0.0, wink_delta), 0.52, 1.06)
			var iris := eye_l if idx == 0 else eye_r
			var pc := Vector2(ex, ey) + _pupil_offset * 0.40
			canvas.draw_colored_polygon(_ellipse_points(Vector2(ex, ey), r * fore_x, ry_open, 18), iris)
			# Soft lower-iris glassy crescent luminescence (soulful Studio Ghibli / KuroCat eye depth!)
			var glow_col := iris.lightened(0.38)
			glow_col.a = 0.48
			canvas.draw_colored_polygon(_ellipse_points(Vector2(ex, ey + ry_open * 0.34), r * 0.68 * fore_x, ry_open * 0.34, 14), glow_col)
			var pr_y := ry_open * clampf((0.75 if is_wide else 0.69) * _facial_layer.pupil_scale, 0.52, 0.84)
			var slit_r := clampf(_facial_layer.pupil_slit_ratio, 0.34, 1.0)
			if is_calm_slit:
				slit_r = minf(slit_r, 0.52)
			var pr_x := pr_y * slit_r
			canvas.draw_colored_polygon(_ellipse_points(pc, pr_x * fore_x, pr_y, 16), Color("#0D101A"))
			if is_starry:
				canvas.draw_line(Vector2(ex - 3.0, ey), Vector2(ex + 3.0, ey), Color("#FEF08A"), 1.6, true)
				canvas.draw_line(Vector2(ex, ey - 3.0), Vector2(ex, ey + 3.0), Color("#FEF08A"), 1.6, true)
			else:
				canvas.draw_circle(pc + Vector2(pr_x * 0.34 * fore_x, -pr_y * 0.32), pr_y * 0.33, Color.WHITE)
				canvas.draw_circle(pc + Vector2(-pr_x * 0.30 * fore_x, pr_y * 0.32), pr_y * 0.14, Color(1, 1, 1, 0.82))
			# Independent Upper Eyelid Drop (drowsy/relaxed/annoyed) & Lower Cheek-Lift Lid (Duchenne happy squint!)
			var lid_col := _coat_color("base_color", "#F59E42")
			if str(coat.get("pattern_type", "solid")) == "tuxedo":
				lid_col = _coat_color("pattern_primary_color", "#1E293B")
			var up_amt := clampf(_facial_layer.upper_lid + maxf(0.0, wink_delta), 0.0, 0.72)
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
				canvas.draw_polyline(PackedVector2Array([Vector2(ex - r * fore_x, lid_y), Vector2(ex, lid_y + 0.8), Vector2(ex + r * fore_x, lid_y)]), lash_col, 1.35, true)
			var lo_amt := clampf(_facial_layer.lower_lid, 0.0, 0.65)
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
				canvas.draw_polyline(PackedVector2Array([Vector2(ex - r * fore_x * 0.85, lo_y), Vector2(ex, lo_y - 1.1), Vector2(ex + r * fore_x * 0.85, lo_y)]), lash_col, 1.1, true)

	# Dainty 2.5D-projected Nose (with subtle sniffing twitch + crisp dew highlight!) & Clean Delicate Mouth
	var nc := p25 + Vector2(0.0, -_facial_layer.nose_twitch * 0.85)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-2.0, 6.1) + nc, Vector2(2.0, 6.1) + nc, Vector2(0.0, 8.2) + nc]), nose)
	canvas.draw_circle(Vector2(-0.5, 6.7) + nc, 0.55, Color(1, 1, 1, 0.55))
	if is_yawn_now:
		# Module 4: Progressive Yawn Jaw Opening + Curled Pink Tongue Tip!
		var j_o := maxf(0.55, _facial_layer.jaw_open)
		var t_c := maxf(0.45, _facial_layer.tongue_curl)
		canvas.draw_colored_polygon(_ellipse_points(Vector2(0, 10.6 + j_o * 1.1) + nc, 4.4 * (0.75 + j_o * 0.30), 2.4 + j_o * 2.4, 14), Color("#F43F5E"))
		canvas.draw_colored_polygon(_ellipse_points(Vector2(0, 12.2 + j_o * 1.5 - t_c * 0.6) + nc, 2.8, 1.4 + t_c * 0.8, 10), Color("#FDA4AF"))
		canvas.draw_polyline(_ellipse_points(Vector2(0, 10.6 + j_o * 1.1) + nc, 4.4 * (0.75 + j_o * 0.30), 2.4 + j_o * 2.4, 14), mouth_col, 1.3, true)
	elif visual_pose == "blep" or bool(_pose_frame.get("wash_licking", false)) or bool(_action_frame.get("miss_cover_lick", false)) or (visual_pose == "belly_bask" and sin(_time * 0.8) > 0.2):
		canvas.draw_arc(Vector2(-2.2, 9.2) + nc, 2.2, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.25, true)
		canvas.draw_arc(Vector2(2.2, 9.2) + nc, 2.2, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.25, true)
		canvas.draw_colored_polygon(_ellipse_points(Vector2(0, 11.8) + nc, 2.6, 2.9, 10), Color("#FB7185"))
	elif visual_pose in ["eat", "drink_water"]:
		var e_cyc := fmod(_pose_elapsed, 1.32)
		if e_cyc < 0.46:
			# Dipping into bowl: lapping pink tongue & nibbling mouth!
			var lap := absf(sin(_time * 16.0))
			canvas.draw_colored_polygon(_ellipse_points(Vector2(0, 10.6) + nc, 2.8, 2.2 + lap * 1.1, 10), Color("#F43F5E"))
			canvas.draw_colored_polygon(_ellipse_points(Vector2(0, 12.2 + lap * 1.4) + nc, 2.2, 2.4, 10), Color("#FB7185"))
		elif e_cyc < 1.02:
			# Rhythmic happy munch-chew!
			var ch_open := maxf(0.0, sin(_time * 13.0))
			if ch_open > 0.35:
				canvas.draw_colored_polygon(_ellipse_points(Vector2(0, 10.2) + nc, 2.6, 1.4 + ch_open * 1.4, 10), Color("#FB7185"))
			else:
				canvas.draw_arc(Vector2(-2.2, 9.1) + nc, 2.2, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.3, true)
				canvas.draw_arc(Vector2(2.2, 9.1) + nc, 2.2, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.3, true)
		else:
			# Cute lip-licking pink tongue!
			var lk_x := sin(((e_cyc - 1.02) / 0.30) * PI) * 2.4
			canvas.draw_arc(Vector2(-2.1, 9.1) + nc, 2.1, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.25, true)
			canvas.draw_arc(Vector2(2.1, 9.1) + nc, 2.1, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.25, true)
			canvas.draw_colored_polygon(_ellipse_points(Vector2(lk_x, 11.4) + nc, 2.5, 2.3, 10), Color("#FB7185"))
	elif visual_pose in ["scared_hide", "falling", "sneeze"]:
		canvas.draw_circle(Vector2(0, 10.4) + nc, 2.5, Color("#FB7185"))
	else:
		canvas.draw_arc(Vector2(-2.1, 9.1) + nc, 2.1, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.25, true)
		canvas.draw_arc(Vector2(2.1, 9.1) + nc, 2.1, 0.08 * PI, 0.92 * PI, 10, mouth_col, 1.25, true)

	# Module 4: 3-Tier Dynamic 2.5D Whiskers (upper/mid/lower vibrissae coupled to breathing & curious sniffing!)
	var wc := Color(str(coat["whisker_color"])) if coat.has("whisker_color") else Color(out.r, out.g, out.b, 0.50)
	var w_flare := _facial_layer.whisker_fan * 0.85
	for side: float in [-1.0, 1.0]:
		var w_scale := 1.0 + side * _head_look_25d.x * 0.16
		var w_start := Vector2(side * 13.6, 4.4) + p25 * 0.85
		canvas.draw_line(w_start, w_start + Vector2(side * 9.2 * w_scale, -2.0 - w_flare), wc, 0.92, true)
		canvas.draw_line(w_start + Vector2(0.0, 2.0), w_start + Vector2(side * 10.0 * w_scale, 1.4 - w_flare * 0.55), wc, 0.95, true)
		canvas.draw_line(w_start + Vector2(-side * 0.4, 4.0), w_start + Vector2(side * 8.4 * w_scale, 4.8 - w_flare * 0.25), wc, 0.85, true)

	if visual_pose == "celebrate_catch":
		canvas.draw_colored_polygon(_ellipse_points(Vector2(10, 13), 7.8, 4.6, 12), Color("#94A3B8"))
		canvas.draw_circle(Vector2(13, 10), 2.8, Color("#F9A8D4"))

	if accessories.has("pixel_shades"):
		canvas.draw_rect(Rect2(-18.0, -3.5, 14.5, 8.8), Color("#111827"), true)
		canvas.draw_rect(Rect2(3.5, -3.5, 14.5, 8.8), Color("#111827"), true)
		canvas.draw_rect(Rect2(-3.5, -1.5, 7.0, 2.5), Color("#111827"), true)
		canvas.draw_rect(Rect2(-15.5, -1.5, 3.5, 2.0), Color.WHITE, true)
		canvas.draw_rect(Rect2(5.5, -1.5, 3.5, 2.0), Color.WHITE, true)
	elif accessories.has("round_glasses"):
		canvas.draw_arc(Vector2(-10.5, 2.0), 6.8, 0, TAU, 18, Color("#D97706"), 1.8, true)
		canvas.draw_arc(Vector2(10.5, 2.0), 6.8, 0, TAU, 18, Color("#D97706"), 1.8, true)
		canvas.draw_line(Vector2(-3.7, 2.0), Vector2(3.7, 2.0), Color("#D97706"), 1.6, true)

	if accessories.has("orange_hat"):
		canvas.draw_circle(Vector2(0, -26.5), 8.8, Color("#FB923C"))
		canvas.draw_arc(Vector2(0, -26.5), 8.8, 0, TAU, 16, Color("#9A3412"), 1.5, true)
		canvas.draw_colored_polygon(_ellipse_points(Vector2(5, -34.5), 5.2, 2.8, 10), Color("#22C55E"))
	elif accessories.has("detective_hat"):
		canvas.draw_colored_polygon(_ellipse_points(Vector2(0, -24), 16.0, 7.8, 16), Color("#92400E"))
		canvas.draw_rect(Rect2(-20, -23, 40, 4.5), Color("#78350F"), true)
	elif accessories.has("crown_mini"):
		var cr := PackedVector2Array([Vector2(-9.5, -21), Vector2(-10.5, -33), Vector2(-4, -27), Vector2(0, -35), Vector2(4, -27), Vector2(10.5, -33), Vector2(9.5, -21)])
		canvas.draw_colored_polygon(cr, Color("#FACC15"))
		canvas.draw_polyline(cr + PackedVector2Array([cr[0]]), Color("#B45309"), 1.6, true)
	elif accessories.has("leaf_sprout"):
		var sway := sin(_time * 4.0) * 3.0
		canvas.draw_line(Vector2(0, -21), Vector2(sway * 0.5, -33), Color("#16A34A"), 2.2, true)
		canvas.draw_colored_polygon(_ellipse_points(Vector2(-5 + sway, -34), 5.5, 3.0, 10), Color("#4ADE80"))
		canvas.draw_colored_polygon(_ellipse_points(Vector2(5 + sway, -34), 5.5, 3.0, 10), Color("#22C55E"))
	elif accessories.has("witch_hat"):
		canvas.draw_colored_polygon(_ellipse_points(Vector2(0, -21), 21.0, 5.2, 16), Color("#312E81"))
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(-12, -22), Vector2(12, -22), Vector2(4, -45)]), Color("#3730A3"))
		canvas.draw_rect(Rect2(-10, -26, 20, 3.5), Color("#F59E0B"), true)

func _draw_eating_dish_prop(canvas: Node2D) -> void:
	CatLayerRenderer.draw_eating_dish_prop(canvas, visual_pose, cat_snapshot, _pose_elapsed, _time)

func _draw_typing_desk(canvas: Node2D) -> void:
	CatLayerRenderer.draw_typing_desk(canvas, skin_dict, _coat_color("base_color", "#F59E42"), _paw_fill_color(), _warm_outline_color(), _coat_color("paw_pad_color", "#F8BBD0"), str(skin_dict.get("art_overlay", "")) == "cyber_egyptian", _paw_l_press, _paw_r_press)

func _draw_screen_overlay(canvas: Node2D) -> void:
	var font := ThemeDB.fallback_font
	if _bubble_scale > 0.05:
		var text := bubble_text
		if text.is_empty():
			text = "🤒 需要药丸" if is_sick else ("🐟 饿了喵..." if is_hungry else "")
		if not text.is_empty():
			var fsize := 12
			var tsize := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
			var pad := Vector2(10, 6)
			var box_size := (tsize + pad * 2.0) * _bubble_scale
			var top_y := (-118.0 if visual_pose in ["typing_desk", "scratch_post", "climb_wall", "climb_tree"] else -110.0) * lifecycle_scale
			var rect := Rect2(Vector2(-box_size.x * 0.5, top_y - box_size.y), box_size)
			canvas.draw_rect(rect, Color(1, 1, 1, 0.95), true)
			canvas.draw_rect(rect, Color(0.18, 0.14, 0.14, 0.28), false, 1.4)
			if _bubble_scale > 0.75:
				canvas.draw_string(font, rect.position + Vector2(pad.x, tsize.y + pad.y * 0.45), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color("#292020"))

	if _hover_card_alpha > 0.04 and not cat_snapshot.is_empty():
		var a := _hover_card_alpha
		var card := Rect2(Vector2(-86, -152.0 * lifecycle_scale - 22.0), Vector2(172, 62))
		canvas.draw_rect(card, Color(0.09, 0.11, 0.16, 0.90 * a), true)
		canvas.draw_rect(card, Color(0.96, 0.62, 0.26, 0.75 * a), false, 1.4)
		var body_full := str(_body_profile.get("full_label", "均衡矫健 · 标准匀称"))
		var bcs_v := float(_body_profile.get("bcs", 5.0))
		canvas.draw_string(font, card.position + Vector2(10, 16), "%s · %s" % [cat_snapshot["name"], body_full], HORIZONTAL_ALIGNMENT_LEFT, 164, 10, Color(1, 0.92, 0.72, a))
		var needs: Dictionary = cat_snapshot["needs"]
		_draw_mini_bar(canvas, card.position + Vector2(10, 25), 152, float(needs["hunger"]), Color(0.98, 0.57, 0.24, a), "饱")
		_draw_mini_bar(canvas, card.position + Vector2(10, 36), 152, float(needs["mood"]), Color(0.96, 0.45, 0.71, a), "心")
		_draw_mini_bar(canvas, card.position + Vector2(10, 47), 152, float(needs["energy"]), Color(0.29, 0.87, 0.50, a), "精")
		canvas.draw_string(font, card.position + Vector2(10, 60), "BCS %.1f" % bcs_v, HORIZONTAL_ALIGNMENT_LEFT, 152, 9, Color(0.58, 0.82, 0.96, a))

	var show_all := debug_motion_overlay or (GameManager != null and GameManager.motion_debug_enabled)
	if show_all or debug_show_skeleton or debug_show_trails or debug_show_collision or debug_show_behavior:
		_draw_motion_debug(canvas, show_all)

## Godot 4.8 Spec Section 13 Motion & Bone Debug Mode (F2 Skeleton / F3 Paw Trails / F4 Collision+COM / F5 Behavior+Layers):
func _draw_motion_debug(canvas: Node2D, show_all: bool = true) -> void:
	var font := ThemeDB.fallback_font
	var leg_cols := [Color("#FBBF24"), Color("#38BDF8"), Color("#4ADE80"), Color("#FB7185")] # LH, LF, RH, RF
	var leg_tags := ["LH", "LF", "RH", "RF"]
	var xf := func(p: Vector2) -> Vector2:
		return _body_pivot.position + Vector2(p.x * _body_pivot.scale.x, p.y * _body_pivot.scale.y).rotated(_body_pivot.rotation)

	var draw_skel := show_all or debug_show_skeleton
	var draw_trails := show_all or debug_show_trails
	var draw_coll := show_all or debug_show_collision
	var draw_beh := show_all or debug_show_behavior

	# F4: Ground reference line, collision box & Center of Mass (COM) crosshair
	if draw_coll:
		canvas.draw_line(Vector2(-75, 0), Vector2(75, 0), Color(0.22, 0.92, 0.45, 0.60), 1.5, true)
		var hr := get_hit_rect()
		canvas.draw_rect(Rect2(hr.position - position, hr.size), Color(0.98, 0.45, 0.25, 0.45), false, 1.2)
		var com: Vector2 = xf.call(Vector2(0.0, -34.0))
		canvas.draw_circle(com, 4.0, Color("#FDE047"))
		canvas.draw_line(com + Vector2(-8, 0), com + Vector2(8, 0), Color("#FDE047"), 1.3)
		canvas.draw_line(com + Vector2(0, -8), com + Vector2(0, 8), Color("#FDE047"), 1.3)

	# F3: 4-Paw Historical Motion Trail Curves
	if draw_trails and _skeleton_rig != null:
		for i in range(4):
			var tr: Array = _skeleton_rig.last_paw_trails[i]
			if tr.size() >= 2:
				var tc: Color = leg_cols[i]
				for k in range(1, tr.size()):
					var a_tr: Vector2 = xf.call(tr[k - 1])
					var b_tr: Vector2 = xf.call(tr[k])
					var alpha := (float(k) / float(tr.size())) * 0.78
					canvas.draw_line(a_tr, b_tr, Color(tc.r, tc.g, tc.b, alpha), 1.6, true)

	# F2: Native Skeleton2D Spine, 4-Leg Fixed-Length Bone2D Chains, Sibling IKTargets & 6-Seg Tail
	if draw_skel:
		if _skeleton_rig != null:
			var sp_pts := _skeleton_rig.get_spine_segments_local()
			for si in range(sp_pts.size() - 1):
				var sa: Vector2 = xf.call(sp_pts[si])
				var sb: Vector2 = xf.call(sp_pts[si + 1])
				canvas.draw_line(sa, sb, Color("#F8FAFC", 0.85), 2.2, true)
				canvas.draw_circle(sa, 3.0, Color("#38BDF8"))
			if not sp_pts.is_empty():
				canvas.draw_circle(xf.call(sp_pts[sp_pts.size() - 1]), 3.2, Color("#F472B6"))

		for i in range(4):
			var chain: Array = _debug_leg_chains[i]
			if chain.size() == 4:
				var c: Color = leg_cols[i]
				for j in range(3):
					var a: Vector2 = xf.call(chain[j])
					var b: Vector2 = xf.call(chain[j + 1])
					canvas.draw_line(a, b, c, 2.0, true)
					canvas.draw_circle(a, 2.8, c)
				var foot_s: Vector2 = xf.call(chain[3])
				var is_st := _debug_leg_stance[i]
				if is_st:
					canvas.draw_circle(foot_s, 4.2, Color("#22C55E")) # Solid green = Stance grounded!
				else:
					canvas.draw_arc(foot_s, 4.8, 0.0, TAU, 12, Color("#22D3EE"), 2.0, true) # Cyan ring = Swing lifted!
				# Sibling IKTargets Marker2D diamond crosshair
				if _skeleton_rig != null and i < _skeleton_rig.leg_targets.size():
					var mk: Vector2 = xf.call(_skeleton_rig.leg_targets[i].position)
					canvas.draw_line(mk + Vector2(-4, 0), mk + Vector2(4, 0), Color.WHITE, 1.1)
					canvas.draw_line(mk + Vector2(0, -4), mk + Vector2(0, 4), Color.WHITE, 1.1)
				canvas.draw_string(font, foot_s + Vector2(-6, 13), leg_tags[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, c)

		if _tail_fill.visible and _tail_pts.size() >= 2:
			for ti in range(_tail_pts.size()):
				var tp_w: Vector2 = xf.call(_tail_pts[ti])
				canvas.draw_circle(tp_w, 2.2, Color("#E879F9", 0.88))
				if ti > 0:
					canvas.draw_line(xf.call(_tail_pts[ti - 1]), tp_w, Color("#E879F9", 0.65), 1.4, true)
		if visual_pose == "chase_tail" and not _tail_chase_state.is_empty():
			var hp_w: Vector2 = xf.call(_head_pivot.position)
			var tt_w: Vector2 = xf.call(_tail_chase_state["tail_target"])
			var pt_w: Vector2 = xf.call(_tail_chase_state["paw_target"])
			canvas.draw_line(hp_w, tt_w, Color("#F472B6", 0.85), 1.4, true)
			canvas.draw_circle(tt_w, 4.5, Color("#F472B6"))
			canvas.draw_circle(pt_w, 3.8, Color("#38BDF8"))

	# F5: Behavior, Gait, Bone Length Error, Stance Foot Slip & Animation Layer Ownership HUD
	if draw_beh:
		var morph_pct := int(round(_transition_ctrl.progress * 100.0))
		var st_cnt := _gait_ctrl.get_stance_count(_body_profile) if _torso_pose_for(visual_pose) == "walk" else 4
		var b_err := _skeleton_rig.last_max_bone_len_err if _skeleton_rig != null else 0.0
		var slip_px := _foot_placement.last_max_stance_slip_px
		var flight_tag := " FLIGHT!" if (_gait_mode == "gallop" and st_cnt == 0 and _walk_blend > 0.4) else ""
		var anim_st := _skeleton_rig.get_active_anim_state() if _skeleton_rig != null else "idle"
		var stg_tag := " STG:%s" % str(_pose_frame.get("stage", "")) if bool(_pose_frame.get("handled", false)) else (" TURN:%s" % str(_turn_frame.get("stage", "")) if bool(_turn_frame.get("is_turning", false)) else "")
		var dbg_txt := "%s | %s (%d-PAW%s) | SLIP:%.2fpx | BERR:%.2fpx | M:%d%%%s" % [
			visual_pose, _gait_mode.to_upper(), st_cnt, flight_tag, slip_px, b_err, morph_pct, stg_tag
		]
		var emo_lbl := str(_affect_state.get("emotion_label", "Normal"))
		var aff_txt := "EMO:%s V:%+.2f A:%.2f | EAR:%s | TAIL:%s | ANIM:%s" % [
			emo_lbl,
			float(_affect_state.get("valence", 0.5)),
			float(_affect_state.get("arousal", 0.4)),
			str(_affect_state.get("ear_mode", "forward")),
			str(_affect_state.get("tail_mode", "neutral")),
			anim_st
		]
		var w1 := font.get_string_size(dbg_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var w2 := font.get_string_size(aff_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		var bw := maxf(w1, w2) + 12.0
		var box := Rect2(Vector2(-bw * 0.5, 16.0), Vector2(bw, 31.0))
		canvas.draw_rect(box, Color(0.05, 0.08, 0.14, 0.88), true)
		canvas.draw_rect(box, Color(0.22, 0.78, 0.96, 0.75), false, 1.0)
		canvas.draw_string(font, box.position + Vector2(6.0, 12.0), dbg_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#7DD3FC"))
		canvas.draw_string(font, box.position + Vector2(6.0, 25.0), aff_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#FDE68A"))

func _draw_mini_bar(canvas: Node2D, pos: Vector2, width: float, val: float, col: Color, lbl: String) -> void:
	var font := ThemeDB.fallback_font
	canvas.draw_string(font, pos + Vector2(0, 7), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.82, 0.86, 0.92, col.a))
	var bar_x := pos.x + 15.0
	var bar_w := width - 16.0
	canvas.draw_rect(Rect2(bar_x, pos.y + 1.0, bar_w, 6.0), Color(1, 1, 1, 0.12 * col.a), true)
	canvas.draw_rect(Rect2(bar_x, pos.y + 1.0, bar_w * clampf(val / 100.0, 0.0, 1.0), 6.0), col, true)

func get_hit_rect() -> Rect2:
	if visual_pose == "typing_desk":
		return Rect2(position + Vector2(-72, -106), Vector2(144, 106))
	var w := 96.0 * lifecycle_scale
	var h := 98.0 * lifecycle_scale
	return Rect2(position + Vector2(-w * 0.5, -h), Vector2(w, h))

static func _ellipse_points(center: Vector2, rx: float, ry: float, segs: int) -> PackedVector2Array:
	return CatLayerRenderer.ellipse_points(center, rx, ry, segs)

static func _catmull_rom_closed(ctrl: Array[Vector2], subdiv: int) -> PackedVector2Array:
	return CatLayerRenderer.catmull_rom_closed(ctrl, subdiv)

static func _compute_bounds_uv(pts: PackedVector2Array) -> PackedVector2Array:
	return CatLayerRenderer.compute_bounds_uv(pts)

class _DrawProxy extends Node2D:
	var _cb: Callable
	func _init(cb: Callable) -> void:
		_cb = cb
	func _draw() -> void:
		if _cb.is_valid():
			_cb.call(self)
