extends Node2D

## Main Scene Controller: connects WindowController (Dock-above usable area + dynamic click-through),
## CatRig2D pool, FurnitureRenderer2D, EventRenderer2D, CatVFX, DashboardPanel, Onboarding, Toast & Context Menu.

const DOCK_FLOOR_MARGIN: float = 1.0

var _ambient_lighting: AmbientLighting2D
var _window_bridge: WindowEdgeBridge
var _physics_world: CatPhysicsWorld
var _furniture_renderer: FurnitureRenderer2D
var _cats_layer: Node2D
var _furniture_fg: FurnitureForeground2D
var _event_renderer: EventRenderer2D
var _vfx: CatVFX
var _play_tools: PlayTools2D
var _ui_layer: CanvasLayer
var _dashboard: DashboardPanel
var _corner_pill: PanelContainer
var _corner_fish_lbl: Label
var _wand_btn: Button
var _ball_btn: Button
var _treat_btn: Button
var _brush_btn: Button
var _snap_btn: Button
var _ghost_btn: Button
var _brush_stroke_cd: float = 0.0
var _brush_mouse_held: bool = false
var _toast_panel: PanelContainer
var _toast_title: Label
var _toast_sub: Label
var _toast_timer: float = 0.0
var _onboard_panel: PanelContainer
var _onboard_title: Label
var _onboard_body: Label
var _perf_hud: Label
var _debug_ctrl: CatDebugController
var _cat_context_menu: PopupMenu
var _context_cat_id: String = ""

var _cat_rigs: Dictionary = {} # cat_id -> CatRig2D
var _drag_cat_id: String = ""
var _drag_furn_id: String = ""
var _drag_start: Vector2 = Vector2.ZERO
var _last_drag_pos: Vector2 = Vector2.ZERO
var _last_drag_ms: int = 0
var _drag_vel: Vector2 = Vector2.ZERO
var _did_drag_move: bool = false
var _zzz_acc: float = 0.0

func _ready() -> void:
	# Keep auto_accept_quit = true so macOS Dock Quit & Cmd+Q return NSTerminateNow (zero -128 cancel error!)
	get_tree().set_auto_accept_quit(true)
	_build_scene_layers()
	_connect_signals()
	_sync_layout_to_usable_rect(Rect2(Vector2.ZERO, Vector2(WindowController.usable_rect.size)))
	_refresh_hud()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		WindowController.request_clean_quit()

func _build_scene_layers() -> void:
	_vfx = CatVFX.new()

	_ambient_lighting = AmbientLighting2D.new()
	add_child(_ambient_lighting)

	_window_bridge = WindowEdgeBridge.new()
	add_child(_window_bridge)

	_physics_world = CatPhysicsWorld.new()
	add_child(_physics_world)

	_furniture_renderer = FurnitureRenderer2D.new()
	_furniture_renderer.vfx = _vfx
	add_child(_furniture_renderer)

	_cats_layer = Node2D.new()
	add_child(_cats_layer)

	_furniture_fg = FurnitureForeground2D.new()
	add_child(_furniture_fg)

	_event_renderer = EventRenderer2D.new()
	_event_renderer.vfx = _vfx
	add_child(_event_renderer)

	add_child(_vfx)

	_play_tools = PlayTools2D.new()
	add_child(_play_tools)

	# UI Layer (Dashboard, Corner Badge, Onboarding, Toast, Perf HUD, Context Menu)
	_ui_layer = CanvasLayer.new()
	add_child(_ui_layer)

	_build_corner_badge()
	_build_toast_banner()
	_build_onboarding_card()
	_build_perf_hud()
	_build_context_menu()

	_dashboard = DashboardPanel.new()
	_ui_layer.add_child(_dashboard)

	_debug_ctrl = CatDebugController.new()
	_debug_ctrl.single_frame_requested.connect(_step_single_debug_frame)
	add_child(_debug_ctrl)

func _build_corner_badge() -> void:
	_corner_pill = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#131722", 0.88)
	st.border_color = Color("#F59E0B", 0.7)
	st.set_border_width_all(1)
	st.set_corner_radius_all(18)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	_corner_pill.add_theme_stylebox_override("panel", st)
	_ui_layer.add_child(_corner_pill)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	_corner_pill.add_child(h)

	var open_btn := Button.new()
	open_btn.text = "🐱 猫窝"
	open_btn.flat = true
	open_btn.pressed.connect(func():
		if _dashboard.visible:
			_dashboard.close_panel()
		else:
			_dashboard.open_centered(Vector2(WindowController.usable_rect.size))
	)
	h.add_child(open_btn)

	_corner_fish_lbl = Label.new()
	_corner_fish_lbl.add_theme_color_override("font_color", Color("#FB923C"))
	_corner_fish_lbl.add_theme_font_size_override("font_size", 12)
	h.add_child(_corner_fish_lbl)

	_wand_btn = Button.new()
	_wand_btn.text = "🪶"
	_wand_btn.tooltip_text = "羽毛逗猫棒（物理绳索逗猫）"
	_wand_btn.flat = true
	_wand_btn.pressed.connect(func():
		GameManager.set_active_tool("none" if GameManager.active_tool == "feather_wand" else "feather_wand")
	)
	h.add_child(_wand_btn)

	_ball_btn = Button.new()
	_ball_btn.text = "🎾"
	_ball_btn.tooltip_text = "抛弹力球玩具（点击桌面丢出，猫咪追逐拍球）"
	_ball_btn.flat = true
	_ball_btn.pressed.connect(func():
		GameManager.set_active_tool("none" if GameManager.active_tool == "throw_ball" else "throw_ball")
	)
	h.add_child(_ball_btn)

	_treat_btn = Button.new()
	_treat_btn.text = "🐟"
	_treat_btn.tooltip_text = "抛小鱼干零食（点击桌面投喂，5鱼干）"
	_treat_btn.flat = true
	_treat_btn.pressed.connect(func():
		GameManager.set_active_tool("none" if GameManager.active_tool == "throw_treat" else "throw_treat")
	)
	h.add_child(_treat_btn)

	_brush_btn = Button.new()
	_brush_btn.text = "🪮"
	_brush_btn.tooltip_text = "随手顺毛梳（按住鼠标来回轻刷猫咪）"
	_brush_btn.flat = true
	_brush_btn.pressed.connect(func():
		GameManager.set_active_tool("none" if GameManager.active_tool == "brush" else "brush")
	)
	h.add_child(_brush_btn)

	_snap_btn = Button.new()
	_snap_btn.text = "📷"
	_snap_btn.tooltip_text = "一键抓拍桌面猫咪瞬间到相册"
	_snap_btn.flat = true
	_snap_btn.pressed.connect(func():
		_capture_snapshot("手动抓拍的治愈瞬间 🐾")
	)
	h.add_child(_snap_btn)

	_ghost_btn = Button.new()
	_ghost_btn.text = "👻"
	_ghost_btn.tooltip_text = "切换点击穿透模式 (Ghost Mode)"
	_ghost_btn.flat = true
	_ghost_btn.pressed.connect(func():
		WindowController.set_ghost_mode(not WindowController.ghost_mode)
		_refresh_hud()
	)
	h.add_child(_ghost_btn)

	var quit_btn := Button.new()
	quit_btn.text = "✕"
	quit_btn.tooltip_text = "退出桌面猫语 (⌘Q)"
	quit_btn.flat = true
	quit_btn.add_theme_color_override("font_color", Color("#FCA5A5"))
	quit_btn.pressed.connect(func():
		WindowController.request_clean_quit()
	)
	h.add_child(quit_btn)

func _build_toast_banner() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.custom_minimum_size = Vector2(320, 62)
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#111827", 0.94)
	st.border_color = Color("#F59E0B")
	st.set_border_width_all(2)
	st.set_corner_radius_all(12)
	st.set_content_margin_all(10)
	_toast_panel.add_theme_stylebox_override("panel", st)
	_ui_layer.add_child(_toast_panel)

	var v := VBoxContainer.new()
	_toast_panel.add_child(v)
	_toast_title = Label.new()
	_toast_title.add_theme_font_size_override("font_size", 13)
	_toast_title.add_theme_color_override("font_color", Color("#FDE68A"))
	v.add_child(_toast_title)
	_toast_sub = Label.new()
	_toast_sub.add_theme_font_size_override("font_size", 11)
	_toast_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_toast_sub)

func _build_onboarding_card() -> void:
	_onboard_panel = PanelContainer.new()
	_onboard_panel.visible = false
	_onboard_panel.custom_minimum_size = Vector2(350, 118)
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#1E293B", 0.95)
	st.border_color = Color("#38BDF8")
	st.set_border_width_all(2)
	st.set_corner_radius_all(14)
	st.set_content_margin_all(12)
	_onboard_panel.add_theme_stylebox_override("panel", st)
	_ui_layer.add_child(_onboard_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_onboard_panel.add_child(v)
	_onboard_title = Label.new()
	_onboard_title.add_theme_font_size_override("font_size", 14)
	_onboard_title.add_theme_color_override("font_color", Color("#7DD3FC"))
	v.add_child(_onboard_title)
	_onboard_body = Label.new()
	_onboard_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_onboard_body.add_theme_font_size_override("font_size", 12)
	v.add_child(_onboard_body)

	var row := HBoxContainer.new()
	v.add_child(row)
	var skip_btn := Button.new()
	skip_btn.text = "跳过引导"
	skip_btn.flat = true
	skip_btn.pressed.connect(func(): GameManager.skip_onboarding())
	row.add_child(skip_btn)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	var next_btn := Button.new()
	next_btn.text = "下一步 →"
	next_btn.pressed.connect(func(): GameManager.advance_onboarding())
	row.add_child(next_btn)

func _build_perf_hud() -> void:
	_perf_hud = Label.new()
	_perf_hud.position = Vector2(14, 10)
	_perf_hud.visible = false
	_perf_hud.add_theme_font_size_override("font_size", 11)
	_perf_hud.add_theme_color_override("font_color", Color("#34D399"))
	_ui_layer.add_child(_perf_hud)

func _build_context_menu() -> void:
	_cat_context_menu = PopupMenu.new()
	_cat_context_menu.theme = GameTheme.build()
	_cat_context_menu.id_pressed.connect(_on_context_menu_selected)
	_cat_context_menu.popup_hide.connect(func():
		WindowController.is_popup_open = false
	)
	_ui_layer.add_child(_cat_context_menu)

func _connect_signals() -> void:
	WindowController.usable_area_changed.connect(_sync_layout_to_usable_rect)
	WindowController.shutdown_started.connect(func():
		if is_instance_valid(_cat_context_menu):
			_cat_context_menu.hide()
		if is_instance_valid(_dashboard):
			_dashboard.visible = false
	)
	WindowController.ghost_mode_changed.connect(func(on: bool):
		modulate.a = float(GameManager.save_data["settings"].get("ghost_opacity", 0.55)) if on else 1.0
		_refresh_hud()
	)
	GameManager.state_changed.connect(_refresh_hud)
	GameManager.toast_pushed.connect(_on_toast_pushed)
	GameManager.cat_vfx_requested.connect(_on_cat_vfx)
	GameManager.floating_text_requested.connect(func(fx: float, fy_floor: float, txt: String, col_hex: String):
		var floor_y := _get_floor_y()
		_vfx.spawn_floating_text(Vector2(fx, floor_y - fy_floor), txt, col_hex)
	)
	GameManager.cat_landed_impact.connect(func(cid: String, impact_vy: float):
		if _cat_rigs.has(cid):
			var ratio := clampf(impact_vy / 380.0, 0.35, 1.55)
			_cat_rigs[cid].trigger_squash_impulse(Vector2(2.6 * ratio, -2.3 * ratio))
	)
	GameManager.snapshot_requested.connect(_capture_snapshot)

func _get_floor_y() -> float:
	return EnvironmentController.compute_paw_floor_y(float(WindowController.usable_rect.size.y), CatConfig.BASE_VISUAL_SCALE)

func _sync_layout_to_usable_rect(area: Rect2) -> void:
	var floor_y := EnvironmentController.compute_paw_floor_y(area.size.y, CatConfig.BASE_VISUAL_SCALE)
	_ambient_lighting.world_size = area.size
	_ambient_lighting.floor_y = floor_y
	_physics_world.sync_bounds(area.size, floor_y)
	_furniture_renderer.floor_y = floor_y
	_furniture_fg.floor_y = floor_y
	_event_renderer.floor_y = floor_y
	_event_renderer.world_size = area.size
	_play_tools.floor_y = floor_y
	if _debug_ctrl != null:
		_debug_ctrl.floor_y = floor_y
		_debug_ctrl.world_size = area.size
	_corner_pill.position = Vector2(area.size.x - 392.0, area.size.y - 38.0)
	_toast_panel.position = Vector2(area.size.x - 344.0, 22.0)
	_onboard_panel.position = Vector2(area.size.x * 0.5 - 175.0, area.size.y - 260.0)

func _process(delta: float) -> void:
	if WindowController.is_shutting_down or GameManager.save_data.is_empty():
		return

	var area := Vector2(WindowController.usable_rect.size)
	var floor_y := EnvironmentController.compute_paw_floor_y(area.y, CatConfig.BASE_VISUAL_SCALE)
	var cursor := WindowController.get_local_mouse_position()

	# Sync moving robot vacuum offset, diurnal sunspot & direct play tools
	_brush_stroke_cd = maxf(0.0, _brush_stroke_cd - delta)
	_ambient_lighting.time_override = str(GameManager.save_data["settings"].get("time_of_day_override", "auto"))
	GameManager.sunspot_x = _ambient_lighting.get_sunspot_x()
	GameManager.vacuum_glide_offset = _furniture_renderer.get_vacuum_glide_offset()
	_play_tools.wand_active = (GameManager.active_tool == "feather_wand")
	_play_tools.brush_active = (GameManager.active_tool == "brush")
	_play_tools.brush_pressing = _brush_mouse_held
	_play_tools.wand_handle = cursor
	GameManager.feather_tip_local = _play_tools.get_feather_tip()

	# Sync CatRig2D pool to match 1..5 cats
	var active_ids: Array[String] = []
	for cat in GameManager.save_data["cats"]:
		var cid := str(cat["id"])
		active_ids.append(cid)
		var rig: CatRig2D = _cat_rigs.get(cid)
		if rig == null:
			rig = CatRig2D.new()
			_cats_layer.add_child(rig)
			_cat_rigs[cid] = rig
			rig.apply_skin(SkinSpec.find_skin(str(cat["skin_id"]), GameManager.save_data["custom_skins"]))
		else:
			if str(rig.skin_dict.get("meta", {}).get("id", "")) != str(cat["skin_id"]):
				rig.apply_skin(SkinSpec.find_skin(str(cat["skin_id"]), GameManager.save_data["custom_skins"]))

		rig.visible = not bool(cat.get("is_away_exploring", false))
		if rig.visible:
			rig.is_hovered = (not _dashboard.visible) and (not WindowController.ghost_mode) and rig.get_hit_rect().has_point(cursor)
			if not GameManager.debug_paused:
				rig.sync_from_model(cat, floor_y, delta, cursor, GameManager.typing_pulse, GameManager.typing_left_paw)
			else:
				rig._overlay_node.queue_redraw()

	if _debug_ctrl != null:
		_debug_ctrl.sync_to_rigs(_cat_rigs)

	for old_id in _cat_rigs.keys():
		if not active_ids.has(old_id):
			_cat_rigs[old_id].queue_free()
			_cat_rigs.erase(old_id)

	# Periodic Zzz particle for sleeping cats
	_zzz_acc += delta
	if _zzz_acc >= 1.25:
		_zzz_acc = 0.0
		for cid in _cat_rigs.keys():
			var rig: CatRig2D = _cat_rigs[cid]
			if rig.visible and rig.current_state == "sleep":
				_vfx.spawn_burst(rig.position, "zzz")

	# Toast countdown
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false

	# Perf HUD update
	if _perf_hud.visible:
		var m := WindowController.get_performance_metrics()
		_perf_hud.text = "OysterCat Perf | FPS: %d/%d | RAM: %.1f MB | Cats: %d | Usable: %dx%d" % [
			int(m["fps"]), int(m["max_fps"]), float(m["memory_mb"]), active_ids.size(), int(area.x), int(area.y)
		]

	# Register all interactive hitboxes with WindowController for precision zero-deadzone click-through!
	var hit_rects: Array[Rect2] = []
	if GameManager.active_tool in ["throw_treat", "throw_ball", "laser", "brush"]:
		hit_rects.append(Rect2(Vector2.ZERO, area))
	hit_rects.append(Rect2(_corner_pill.position, _corner_pill.size))
	if _onboard_panel.visible:
		hit_rects.append(Rect2(_onboard_panel.position, _onboard_panel.size))
	var ev_rect := _event_renderer.get_event_hit_rect()
	if ev_rect.size.x > 1.0:
		hit_rects.append(ev_rect)
	for cid in _cat_rigs.keys():
		var rig: CatRig2D = _cat_rigs[cid]
		if rig.visible:
			hit_rects.append(rig.get_hit_rect())
	for placed in GameManager.save_data.get("placed_furniture", []):
		hit_rects.append(_furniture_renderer.get_furniture_rect(placed))

	WindowController.is_popup_open = is_instance_valid(_cat_context_menu) and _cat_context_menu.visible
	var always_rects: Array[Rect2] = [Rect2(_corner_pill.position, _corner_pill.size)]
	if _debug_ctrl != null:
		var dbg_rect := _debug_ctrl.get_panel_rect()
		if dbg_rect.size.x > 1.0:
			hit_rects.append(dbg_rect)
			always_rects.append(dbg_rect)
	WindowController.set_interactive_rects(hit_rects, always_rects)
	_corner_fish_lbl.text = "🐟%d" % int(GameManager.save_data["fish_coins"])

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if _debug_ctrl != null and _debug_ctrl.handle_key_event(k):
			return
		if (k.meta_pressed or k.ctrl_pressed) and not k.shift_pressed and k.keycode == KEY_Q:
			WindowController.request_clean_quit()
			return
		if (k.ctrl_pressed or k.meta_pressed) and k.shift_pressed:
			var s: Dictionary = GameManager.save_data.get("settings", {})
			var key_str := OS.get_keycode_string(k.keycode).to_upper()
			if key_str == str(s.get("hotkey_ghost", "G")).to_upper():
				WindowController.set_ghost_mode(not WindowController.ghost_mode)
				return
			if key_str == str(s.get("hotkey_boss", "H")).to_upper():
				WindowController.toggle_boss_hide()
				return
			if key_str == str(s.get("hotkey_snapshot", "S")).to_upper():
				_capture_snapshot("快捷键抓拍瞬间 📸")
				return
			if key_str == str(s.get("hotkey_recall", "R")).to_upper():
				GameManager.recall_all_cats()
				GameManager.push_toast("🐾 已召回全部猫咪", "猫咪们乖乖回到 Dock 上方猫窝啦！", "#38BDF8")
				return
		if k.keycode == KEY_ESCAPE:
			if GameManager.active_tool != "none" or GameManager.laser_active:
				GameManager.set_active_tool("none")
			elif _dashboard.visible:
				_dashboard.close_panel()
			return
		# Privacy-safe rhythm beat for typing mode (never reads character content!)
		GameManager.on_typing_beat()

	if _dashboard.visible or WindowController.ghost_mode:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var pos := mb.position
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_on_left_press(pos, mb.double_click)
			else:
				_on_left_release()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_on_right_click(pos)
	elif event is InputEventMouseMotion:
		_on_mouse_motion((event as InputEventMouseMotion).position)

func _on_left_press(pos: Vector2, is_double_click: bool = false) -> void:
	_drag_start = pos
	_last_drag_pos = pos
	_last_drag_ms = Time.get_ticks_msec()
	_drag_vel = Vector2.ZERO
	_did_drag_move = false
	if Rect2(_corner_pill.position, _corner_pill.size).has_point(pos):
		return
	if _onboard_panel.visible and Rect2(_onboard_panel.position, _onboard_panel.size).has_point(pos):
		return

	if GameManager.laser_active:
		GameManager.set_active_tool("none")
		return
	if GameManager.active_tool == "throw_treat":
		var floor_y := _get_floor_y()
		GameManager.throw_fish_treat(pos.x, maxf(50.0, floor_y - pos.y))
		return
	if GameManager.active_tool == "throw_ball":
		var floor_y := _get_floor_y()
		GameManager.throw_bouncy_ball(pos.x, maxf(60.0, floor_y - pos.y))
		return
	if GameManager.active_tool == "brush":
		_brush_mouse_held = true
		_try_brush_at(pos)
		return

	var ev_rect := _event_renderer.get_event_hit_rect()
	if ev_rect.size.x > 1.0 and ev_rect.grow(10.0).has_point(pos):
		GameManager.interact_with_active_event()
		return

	# Check cats (double-click triggers random cute trick; single click/drag -> zone-aware pet or pickup)
	for cid in _cat_rigs.keys():
		var rig: CatRig2D = _cat_rigs[cid]
		if rig.visible and rig.get_hit_rect().grow(6.0).has_point(pos):
			if is_double_click:
				GameManager.trigger_cute_trick(cid)
				rig.trigger_squash_impulse(Vector2(2.4, -2.2))
				return
			_drag_cat_id = cid
			WindowController.is_dragging_entity = true
			return

	# Check placed furniture (poke cardboard box if a cat is hiding inside!)
	for f in GameManager.save_data.get("placed_furniture", []):
		if _furniture_renderer.get_furniture_rect(f).has_point(pos):
			if str(f["def_id"]) == "cardboard_box" and GameManager.poke_cardboard_box(str(f["id"])):
				return
			_drag_furn_id = str(f["id"])
			WindowController.is_dragging_entity = true
			return

func _on_mouse_motion(pos: Vector2) -> void:
	if GameManager.active_tool == "brush" and _brush_mouse_held:
		_try_brush_at(pos)
		return
	if _drag_cat_id.is_empty() and _drag_furn_id.is_empty():
		return
	if pos.distance_to(_drag_start) > 6.0:
		_did_drag_move = true
	if not _did_drag_move:
		return
	var floor_y := _get_floor_y()
	if not _drag_cat_id.is_empty():
		var now_ms := Time.get_ticks_msec()
		var dt_drag := maxf(0.008, float(now_ms - _last_drag_ms) / 1000.0)
		var inst_vel := (pos - _last_drag_pos) / dt_drag
		_drag_vel = _drag_vel.lerp(inst_vel, 0.55)
		_last_drag_pos = pos
		_last_drag_ms = now_ms
		var idx := GameManager.get_cat_index(_drag_cat_id)
		if idx >= 0 and str(GameManager.save_data["cats"][idx]["state"]) != "picked_up":
			GameManager.begin_drag_cat(_drag_cat_id)
		GameManager.update_drag_cat(_drag_cat_id, pos.x, maxf(0.0, floor_y - pos.y - 24.0))
	elif not _drag_furn_id.is_empty():
		GameManager.move_furniture(_drag_furn_id, pos.x)

func _on_left_release() -> void:
	_brush_mouse_held = false
	WindowController.is_dragging_entity = false
	if not _drag_cat_id.is_empty():
		if _did_drag_move:
			var stale_ms := Time.get_ticks_msec() - _last_drag_ms
			var rvx := _drag_vel.x * 0.52 if stale_ms < 120 else 0.0
			var rvy := -_drag_vel.y * 0.45 if stale_ms < 120 else 0.0
			GameManager.end_drag_cat(_drag_cat_id, rvx, rvy)
			if _cat_rigs.has(_drag_cat_id):
				_cat_rigs[_drag_cat_id].trigger_squash_impulse(Vector2(2.6, -2.4))
		else:
			var zone := "head"
			if _cat_rigs.has(_drag_cat_id):
				var rig: CatRig2D = _cat_rigs[_drag_cat_id]
				zone = rig.hit_zone_for_point(_drag_start)
				rig.trigger_squash_impulse(Vector2(1.8, -1.6))
			GameManager.pet_cat(_drag_cat_id, zone)
	elif not _drag_furn_id.is_empty():
		if _did_drag_move:
			GameManager.save_now()
		else:
			GameManager.click_furniture(_drag_furn_id)
	_drag_cat_id = ""
	_drag_furn_id = ""
	_did_drag_move = false

func _on_right_click(pos: Vector2) -> void:
	for cid in _cat_rigs.keys():
		var rig: CatRig2D = _cat_rigs[cid]
		if rig.visible and rig.get_hit_rect().grow(8.0).has_point(pos):
			_context_cat_id = cid
			var idx := GameManager.get_cat_index(cid)
			var cat: Dictionary = GameManager.save_data["cats"][idx]
			_cat_context_menu.clear()
			_cat_context_menu.add_item("🐟 喂猫粮 (8 鱼干)", 1)
			_cat_context_menu.add_item("🥫 豪华金枪鱼罐头 (25 鱼干)", 2)
			_cat_context_menu.add_item("🪮 梳毛清洁", 3)
			if bool(cat["is_sick"]):
				_cat_context_menu.add_item("💊 喂猫猫药丸 (20 鱼干)", 4)
			_cat_context_menu.add_separator()
			_cat_context_menu.add_item("🐾 退出趴桌敲键盘" if bool(cat["is_typing_mode"]) else "⌨️ 切换「趴桌敲键盘」陪伴", 5)
			_cat_context_menu.add_item("🪶 拿出羽毛逗猫棒", 10)
			_cat_context_menu.add_item("🎾 抛弹力球玩具", 14)
			_cat_context_menu.add_item("🐟 抛小鱼干零食 (5 鱼干)", 11)
			_cat_context_menu.add_item("🪮 拿出随手顺毛梳", 12)
			_cat_context_menu.add_item("🔴 激光笔逗猫（左键退出）", 6)
			_cat_context_menu.add_item("🎲 让小猫表演卖萌动作", 15)
			if str(cat.get("skin_id", "")) != "cyber_egyptian":
				_cat_context_menu.add_item("✨ 换上「赛博数字埃及猫」皮肤", 16)
			_cat_context_menu.add_item("📷 抓拍此刻桌面瞬间", 13)
			_cat_context_menu.add_item("🐭 立即放出桌面老鼠！", 7)
			_cat_context_menu.add_item("🦴 关闭骨骼步态调试视图" if GameManager.motion_debug_enabled else "🦴 开启骨骼步态调试视图", 17)
			_cat_context_menu.add_separator()
			_cat_context_menu.add_item("🏠 打开猫窝管理与捏猫工坊", 8)
			_cat_context_menu.add_item("退出桌面猫语", 9)
			WindowController.is_popup_open = true
			_cat_context_menu.position = Vector2i(pos) + WindowController.usable_rect.position
			_cat_context_menu.popup()
			return

func _on_context_menu_selected(id: int) -> void:
	match id:
		1: GameManager.feed_cat(_context_cat_id, false)
		2: GameManager.feed_cat(_context_cat_id, true)
		3: GameManager.groom_cat(_context_cat_id)
		4: GameManager.give_medicine(_context_cat_id)
		5: GameManager.toggle_typing_mode(_context_cat_id)
		6: GameManager.set_active_tool("laser")
		7: GameManager.trigger_event("mouse_raid")
		8: _dashboard.open_centered(Vector2(WindowController.usable_rect.size))
		9: WindowController.request_clean_quit()
		10: GameManager.set_active_tool("feather_wand")
		11: GameManager.set_active_tool("throw_treat")
		12: GameManager.set_active_tool("brush")
		13: _capture_snapshot("抓拍到了 %s 的可爱瞬间 🐾" % GameManager.get_selected_cat().get("name", "小猫"))
		14: GameManager.set_active_tool("throw_ball")
		15: GameManager.trigger_cute_trick(_context_cat_id)
		16: GameManager.buy_or_apply_skin("cyber_egyptian", _context_cat_id)
		17: GameManager.toggle_motion_debug()

func _try_brush_at(pos: Vector2) -> void:
	if _brush_stroke_cd > 0.0:
		return
	for cid in _cat_rigs.keys():
		var rig: CatRig2D = _cat_rigs[cid]
		if rig.visible and rig.get_hit_rect().grow(8.0).has_point(pos):
			_brush_stroke_cd = 0.28
			GameManager.brush_cat_stroke(cid)
			rig.trigger_squash_impulse(Vector2(1.4, -1.2))
			return

func _capture_snapshot(caption: String) -> void:
	var sel := GameManager.get_selected_cat()
	var fx := float(sel.get("x", WindowController.usable_rect.size.x * 0.5))
	var entry := SnapshotManager.capture_viewport(get_viewport(), caption, fx)
	if not entry.is_empty():
		if AudioManager != null:
			AudioManager.play_sfx("click", 1.35)
		GameManager._record_daily("snaps")
		GameManager.push_toast("📷 抓拍成功！", "%s（已保存至图鉴与相册）" % caption, "#38BDF8")
		if _dashboard.visible:
			_dashboard.refresh_all()

func _step_single_debug_frame() -> void:
	if GameManager.save_data.is_empty():
		return
	var dt := CatPhysicsSolver.FIXED_DT
	var cursor := WindowController.get_local_mouse_position()
	var floor_y := _get_floor_y()
	GameManager.step(dt, cursor, Time.get_datetime_dict_from_system()["hour"])
	for cat in GameManager.save_data["cats"]:
		var cid := str(cat["id"])
		if _cat_rigs.has(cid):
			var rig: CatRig2D = _cat_rigs[cid]
			if rig.visible:
				rig.sync_from_model(cat, floor_y, dt, cursor, GameManager.typing_pulse, GameManager.typing_left_paw)
	if _debug_ctrl != null:
		_debug_ctrl.sync_to_rigs(_cat_rigs)

func _on_toast_pushed(title: String, subtitle: String, accent: String) -> void:
	_toast_title.text = title
	_toast_sub.text = subtitle
	var st := _toast_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if st != null:
		st.border_color = Color(accent)
	_toast_panel.visible = true
	_toast_timer = 4.8

func _on_cat_vfx(cat_id: String, vfx_type: String) -> void:
	if _cat_rigs.has(cat_id):
		_vfx.spawn_burst(_cat_rigs[cat_id].position, vfx_type)
		if vfx_type == "sparkle" and GameManager.active_tool == "feather_wand":
			var dir_x := 1.0 if _cat_rigs[cat_id].facing_right else -1.0
			_play_tools.apply_cat_bat_impulse(dir_x)

func _refresh_hud() -> void:
	if GameManager.save_data.is_empty():
		return
	_ghost_btn.text = "👻开" if WindowController.ghost_mode else "👻"
	_wand_btn.text = "🪶开" if GameManager.active_tool == "feather_wand" else "🪶"
	_ball_btn.text = "🎾投" if GameManager.active_tool == "throw_ball" else "🎾"
	_treat_btn.text = "🐟投" if GameManager.active_tool == "throw_treat" else "🐟"
	_brush_btn.text = "🪮梳" if GameManager.active_tool == "brush" else "🪮"
	_perf_hud.visible = bool(GameManager.save_data["settings"].get("show_perf_hud", false))

	var step := int(GameManager.save_data.get("onboarding_step", 4))
	if step < 4 and not _dashboard.visible:
		_onboard_panel.visible = true
		_onboard_title.text = "%s (%d/4)" % [Loc.t("onboard_%d_title" % (step + 1)), step + 1]
		_onboard_body.text = Loc.t("onboard_%d_body" % (step + 1))
	else:
		_onboard_panel.visible = false
