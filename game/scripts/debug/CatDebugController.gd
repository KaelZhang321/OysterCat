class_name CatDebugController
extends CanvasLayer

## Godot 4.8 Spec Section 13 Character & Motion Debug Controller (F1 - F8)
## F1: Toggle Debug Control Panel (Action Trigger + Live Stride/Cycle/Lift Sliders + Bone Telemetry)
## F2: Toggle Skeleton2D + Bone2D + Sibling IKTargets Markers
## F3: Toggle 4-Paw Historical Motion Trails
## F4: Toggle Collision Bounds & Center of Mass (CoM)
## F5: Toggle Behavior / Animation State & Layer Ownership HUD
## F6: Toggle Environment Walkable/Climbable Surfaces & Sunspot Zone
## F7: Pause / Resume Simulation
## F8: Single-Frame Step (1/60s when paused)

signal single_frame_requested()

var panel_visible: bool = false
var show_skeleton: bool = false
var show_trails: bool = false
var show_collision: bool = false
var show_behavior: bool = false
var show_environment: bool = false
var is_paused: bool = false

var stride_mult: float = 1.0
var lift_mult: float = 1.0
var cycle_mult: float = 1.0
var ik_reach_ratio: float = 0.96

var floor_y: float = 800.0
var world_size: Vector2 = Vector2(1440, 820)

var _panel: PanelContainer
var _env_draw: Node2D
var _status_lbl: Label
var _pause_btn: Button
var _layer_btns: Dictionary = {}

func _ready() -> void:
	layer = 50
	_env_draw = _EnvOverlay.new(Callable(self, "_draw_environment_debug"))
	add_child(_env_draw)
	_build_panel()

func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.position = Vector2(16, 48)
	_panel.custom_minimum_size = Vector2(310, 0)
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#0D1321", 0.93)
	st.border_color = Color("#38BDF8", 0.85)
	st.set_border_width_all(1)
	st.set_corner_radius_all(10)
	st.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", st)
	add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	var title := Label.new()
	title.text = "🦴 Cat Engine Debug (F1-F8)"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color("#7DD3FC"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_b := Button.new()
	close_b.text = "✕"
	close_b.flat = true
	close_b.pressed.connect(func(): set_panel_visible(false))
	hdr.add_child(close_b)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 10)
	_status_lbl.add_theme_color_override("font_color", Color("#FDE68A"))
	_status_lbl.text = "Ready"
	v.add_child(_status_lbl)

	# F2 - F6 Layer Toggles
	var tog_grid := GridContainer.new()
	tog_grid.columns = 3
	tog_grid.add_theme_constant_override("h_separation", 4)
	tog_grid.add_theme_constant_override("v_separation", 4)
	v.add_child(tog_grid)
	for spec in [
		["F2 骨骼", "skeleton", Callable(self, "toggle_skeleton")],
		["F3 轨迹", "trails", Callable(self, "toggle_trails")],
		["F4 碰撞", "collision", Callable(self, "toggle_collision")],
		["F5 状态", "behavior", Callable(self, "toggle_behavior")],
		["F6 环境", "environment", Callable(self, "toggle_environment")]
	]:
		var b := Button.new()
		b.text = str(spec[0])
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(spec[2])
		tog_grid.add_child(b)
		_layer_btns[str(spec[1])] = b

	# F7 Pause / F8 Step
	var play_row := HBoxContainer.new()
	play_row.add_theme_constant_override("separation", 6)
	v.add_child(play_row)
	_pause_btn = Button.new()
	_pause_btn.text = "⏸ F7 暂停"
	_pause_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_btn.pressed.connect(toggle_pause)
	play_row.add_child(_pause_btn)
	var step_btn := Button.new()
	step_btn.text = "⏭ F8 逐帧"
	step_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	step_btn.pressed.connect(request_single_frame)
	play_row.add_child(step_btn)

	# Manual Action Triggers (Spec Section 13)
	var act_lbl := Label.new()
	act_lbl.text = "手动触发动作:"
	act_lbl.add_theme_font_size_override("font_size", 11)
	act_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
	v.add_child(act_lbl)

	var act_grid := GridContainer.new()
	act_grid.columns = 4
	act_grid.add_theme_constant_override("h_separation", 4)
	act_grid.add_theme_constant_override("v_separation", 4)
	v.add_child(act_grid)
	for act in [
		["Idle", "idle"], ["Walk", "walk"], ["Trot", "run"], ["Gallop", "zoomies"],
		["Turn", "turn"], ["Jump", "jump"], ["Climb", "climb_wall"], ["LieDown", "sun_sprawl"],
		["Sit", "sit"], ["Belly", "belly_roll"], ["Stretch", "stretch"], ["Wash", "face_wash"],
		["Sleep", "sleep"], ["Tail", "chase_tail"], ["Eat", "eat"], ["Shake", "shake_body"]
	]:
		var ab := Button.new()
		ab.text = str(act[0])
		ab.add_theme_font_size_override("font_size", 10)
		var state_id := str(act[1])
		ab.pressed.connect(func(): _trigger_debug_action(state_id))
		act_grid.add_child(ab)

	# Live Gait & IK Parameter Sliders
	_add_slider(v, "步幅倍率 (Stride)", 0.5, 1.6, 0.05, 1.0, func(val: float): stride_mult = val)
	_add_slider(v, "步态周期 (Cycle)", 0.6, 1.8, 0.05, 1.0, func(val: float): cycle_mult = val)
	_add_slider(v, "抬爪高度 (Lift)", 0.4, 2.0, 0.05, 1.0, func(val: float): lift_mult = val)
	_add_slider(v, "IK 伸展上限", 0.86, 0.99, 0.01, 0.96, func(val: float): ik_reach_ratio = val)

func _add_slider(parent: VBoxContainer, title: String, mn: float, mx: float, stp: float, init_v: float, cb: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = "%s: %.2f" % [title, init_v]
	lbl.custom_minimum_size = Vector2(142, 0)
	lbl.add_theme_font_size_override("font_size", 10)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = stp
	sl.value = init_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(func(v_new: float):
		lbl.text = "%s: %.2f" % [title, v_new]
		cb.call(v_new)
	)
	row.add_child(sl)

func _trigger_debug_action(state_id: String) -> void:
	if GameManager == null or GameManager.save_data.is_empty():
		return
	var sel := GameManager.get_selected_cat()
	if sel.is_empty():
		return
	if state_id == "turn":
		sel["facing_right"] = not bool(sel.get("facing_right", true))
		sel["state"] = "sit"
		sel["state_timer"] = 4.0
		sel["vx"] = 0.0
		sel["target_x"] = float(sel["x"])
		return
	if state_id == "jump":
		sel["state"] = "falling"
		sel["vy"] = 360.0
		sel["vx"] = 120.0 if bool(sel.get("facing_right", true)) else -120.0
		sel["is_grounded"] = false
		sel["drop_through_platforms"] = false
		return
	if state_id == "climb_wall":
		var wins := GameManager.environment_ctrl.get_climbable_windows()
		if not wins.is_empty():
			var w: Dictionary = wins[0]
			var use_l := bool(w.get("can_climb_left", true))
			sel["state"] = "approach_window_climb"
			sel["target_x"] = float(w["min_x"]) if use_l else float(w["max_x"])
			sel["climb_target_y"] = float(w["y"])
			sel["climb_side_left"] = use_l
			sel["state_timer"] = 14.0
		else:
			sel["state"] = "scratch_post"
			sel["state_timer"] = 5.0
		return
	sel["state"] = state_id
	sel["state_timer"] = 8.0
	sel["y"] = 0.0
	sel["vy"] = 0.0
	if state_id in ["walk", "run", "zoomies"]:
		var dir := 1.0 if float(sel["x"]) < GameManager.world_width * 0.5 else -1.0
		sel["target_x"] = clampf(float(sel["x"]) + dir * 420.0, 80.0, GameManager.world_width - 80.0)
		sel["facing_right"] = dir > 0.0
	else:
		sel["target_x"] = float(sel["x"])
		sel["vx"] = 0.0
		if state_id == "eat":
			sel["eat_style"] = "kibble"
			sel["eat_duration"] = 5.2
			sel["active_furniture_id"] = ""

func handle_key_event(k: InputEventKey) -> bool:
	match k.keycode:
		KEY_F1:
			set_panel_visible(not panel_visible)
			return true
		KEY_F2:
			toggle_skeleton()
			return true
		KEY_F3:
			toggle_trails()
			return true
		KEY_F4:
			toggle_collision()
			return true
		KEY_F5:
			toggle_behavior()
			return true
		KEY_F6:
			toggle_environment()
			return true
		KEY_F7:
			toggle_pause()
			return true
		KEY_F8:
			request_single_frame()
			return true
	return false

func set_panel_visible(on: bool) -> void:
	panel_visible = on
	if _panel != null:
		_panel.visible = on
	_refresh_button_states()

func toggle_skeleton() -> void:
	show_skeleton = not show_skeleton
	_refresh_button_states()

func toggle_trails() -> void:
	show_trails = not show_trails
	_refresh_button_states()

func toggle_collision() -> void:
	show_collision = not show_collision
	_refresh_button_states()

func toggle_behavior() -> void:
	show_behavior = not show_behavior
	_refresh_button_states()

func toggle_environment() -> void:
	show_environment = not show_environment
	_refresh_button_states()
	if _env_draw != null:
		_env_draw.queue_redraw()

func toggle_pause() -> void:
	is_paused = not is_paused
	if GameManager != null:
		GameManager.debug_paused = is_paused
	_refresh_button_states()

func request_single_frame() -> void:
	if not is_paused:
		is_paused = true
		if GameManager != null:
			GameManager.debug_paused = true
	single_frame_requested.emit()
	_refresh_button_states()

func get_panel_rect() -> Rect2:
	if _panel != null and _panel.visible:
		return Rect2(_panel.position, _panel.size)
	return Rect2()

func sync_to_rigs(rigs: Dictionary) -> void:
	var any_global := (GameManager != null and GameManager.motion_debug_enabled)
	var first_rig: CatRig2D = null
	for cid in rigs.keys():
		var rig: CatRig2D = rigs[cid]
		if first_rig == null:
			first_rig = rig
		rig.debug_show_skeleton = show_skeleton or any_global
		rig.debug_show_trails = show_trails or any_global
		rig.debug_show_collision = show_collision or any_global
		rig.debug_show_behavior = show_behavior or any_global
		rig._gait_ctrl.debug_stride_mult = stride_mult
		rig._gait_ctrl.debug_lift_mult = lift_mult
		rig._gait_ctrl.debug_cycle_mult = cycle_mult
		if rig.appearance_config != null:
			rig.appearance_config.max_reach_ratio = ik_reach_ratio

	if _status_lbl != null and panel_visible and first_rig != null:
		var b_err := first_rig._skeleton_rig.last_max_bone_len_err if first_rig._skeleton_rig != null else 0.0
		var s_err := first_rig._foot_placement.last_max_stance_slip_px if first_rig._foot_placement != null else 0.0
		var pause_tag := "PAUSED" if is_paused else "LIVE"
		_status_lbl.text = "%s | %s (%s) | Slip:%.2fpx | BoneErr:%.2fpx" % [
			pause_tag, first_rig.visual_pose, first_rig._gait_mode.to_upper(), s_err, b_err
		]

	if _env_draw != null:
		_env_draw.visible = show_environment or any_global
		if _env_draw.visible:
			_env_draw.queue_redraw()

func _refresh_button_states() -> void:
	if _pause_btn != null:
		_pause_btn.text = "▶ F7 继续" if is_paused else "⏸ F7 暂停"
	var map := {
		"skeleton": show_skeleton,
		"trails": show_trails,
		"collision": show_collision,
		"behavior": show_behavior,
		"environment": show_environment
	}
	for k in map.keys():
		if _layer_btns.has(k):
			var btn: Button = _layer_btns[k]
			btn.modulate = Color("#7DD3FC") if bool(map[k]) else Color(1, 1, 1, 0.72)

func _draw_environment_debug(canvas: Node2D) -> void:
	if not (show_environment or (GameManager != null and GameManager.motion_debug_enabled)):
		return
	var font := ThemeDB.fallback_font
	# 1. Dock Floor Surface Line
	canvas.draw_line(Vector2(0, floor_y), Vector2(world_size.x, floor_y), Color("#22C55E", 0.75), 2.5, true)
	canvas.draw_string(font, Vector2(14, floor_y - 6), "SURFACE: DOCK_FLOOR (y=%.0f)" % floor_y, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#4ADE80"))

	# 2. Active Window / Furniture Surfaces
	if GameManager != null:
		for s in GameManager.active_physics_surfaces:
			var kind := str(s.get("kind", "floor"))
			if kind == "floor":
				continue
			var sy := floor_y - float(s.get("y", 0.0))
			var x1 := float(s.get("min_x", 0.0))
			var x2 := float(s.get("max_x", 0.0))
			var col := Color("#38BDF8", 0.85) if kind == "window" else Color("#F59E0B", 0.85)
			canvas.draw_line(Vector2(x1, sy), Vector2(x2, sy), col, 3.0, true)
			if kind == "window":
				if bool(s.get("can_climb_left", true)):
					canvas.draw_line(Vector2(x1, sy), Vector2(x1, floor_y), Color("#C084FC", 0.65), 2.0, true)
				if bool(s.get("can_climb_right", true)):
					canvas.draw_line(Vector2(x2, sy), Vector2(x2, floor_y), Color("#C084FC", 0.65), 2.0, true)
			canvas.draw_string(font, Vector2(x1 + 6, sy - 5), "%s [%d..%d]" % [kind.to_upper(), int(x1), int(x2)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)

		# 3. Sunspot Zone (with reachability/occlusion status from EnvironmentController!)
		var sz := GameManager.environment_ctrl.get_sunlight_zone()
		if bool(sz.get("valid", false)):
			var sx := float(sz["x"])
			var s_ok := bool(sz.get("reachable", false))
			var scol := Color("#FDE047", 0.72) if s_ok else Color("#F87171", 0.65)
			canvas.draw_arc(Vector2(sx, floor_y - 4.0), 58.0, PI, TAU, 20, scol, 1.6, true)
			canvas.draw_string(font, Vector2(sx - 56, floor_y - 66), "SUNLIGHT (%s)" % ("REACHABLE" if s_ok else "OCCLUDED"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, scol)

class _EnvOverlay extends Node2D:
	var _cb: Callable
	func _init(cb: Callable) -> void:
		_cb = cb
	func _draw() -> void:
		if _cb.is_valid():
			_cb.call(self)
