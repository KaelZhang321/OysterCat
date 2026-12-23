extends Node

## Manages cross-platform transparent overlay window, macOS Dock-above positioning via usable_rect,
## precise zero-deadzone mouse click-through, multi-monitor support, and adaptive frame-rate budgets.

signal usable_area_changed(area: Rect2)
signal ghost_mode_changed(enabled: bool)
signal boss_hidden_changed(hidden: bool)
signal shutdown_started()

var current_screen_index: int = 0
var usable_rect: Rect2i = Rect2i(0, 0, 1440, 820)
var ghost_mode: bool = false
var boss_hidden: bool = false
var is_shutting_down: bool = false
var modal_blocking_rect: Rect2 = Rect2()
var is_dragging_entity: bool = false
var is_popup_open: bool = false
var battery_saver_mode: bool = false
var overlay_level_mode: String = "above_dock" # "above_dock", "standard", "desktop"

var _interactive_rects: Array[Rect2] = []
var _always_clickable_rects: Array[Rect2] = []
var _screen_poll_timer: float = 0.0
var _last_passthrough_key: String = ""
var _headless: bool = false

func _ready() -> void:
	_headless = (DisplayServer.get_name() == "headless")
	if _headless:
		usable_rect = Rect2i(0, 0, 1440, 820)
		return

	get_tree().root.transparent_bg = true
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, true)

	current_screen_index = DisplayServer.get_primary_screen()
	sync_to_screen_usable_rect(true)
	apply_fps_policy()

func _process(delta: float) -> void:
	if _headless or is_shutting_down:
		return

	_screen_poll_timer += delta
	if _screen_poll_timer >= 1.5:
		_screen_poll_timer = 0.0
		sync_to_screen_usable_rect(false)

	_update_dynamic_passthrough()

func sync_to_screen_usable_rect(force: bool) -> void:
	if _headless:
		return
	var screen_count := DisplayServer.get_screen_count()
	if current_screen_index < 0 or current_screen_index >= screen_count:
		current_screen_index = DisplayServer.get_primary_screen()

	# CRITICAL FIX: screen_get_usable_rect excludes the macOS Menu Bar AND macOS Dock (bottom/left/right)!
	# Placing the overlay window strictly inside usable_rect guarantees cats & furniture sit cleanly ABOVE the Dock.
	var rect: Rect2i = DisplayServer.screen_get_usable_rect(current_screen_index)
	if rect.size.x < 320 or rect.size.y < 240:
		rect = Rect2i(0, 0, 1440, 820)

	if force or rect != usable_rect:
		usable_rect = rect
		DisplayServer.window_set_position(rect.position)
		DisplayServer.window_set_size(rect.size)
		get_window().size = rect.size
		usable_area_changed.emit(Rect2(Vector2.ZERO, Vector2(rect.size)))

func set_screen_index(index: int) -> void:
	if _headless:
		return
	if index >= 0 and index < DisplayServer.get_screen_count():
		current_screen_index = index
		sync_to_screen_usable_rect(true)

func set_overlay_level(mode: String) -> void:
	overlay_level_mode = mode
	if _headless:
		return
	match mode:
		"above_dock", "standard":
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
		"desktop":
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, false)

func set_ghost_mode(enabled: bool) -> void:
	ghost_mode = enabled
	ghost_mode_changed.emit(enabled)
	if not _headless:
		_last_passthrough_key = ""
		_update_dynamic_passthrough()

func toggle_boss_hide() -> void:
	boss_hidden = not boss_hidden
	boss_hidden_changed.emit(boss_hidden)
	if not _headless:
		if boss_hidden:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			sync_to_screen_usable_rect(true)
			set_overlay_level(overlay_level_mode)

func set_battery_saver(enabled: bool) -> void:
	battery_saver_mode = enabled
	apply_fps_policy()

func apply_fps_policy() -> void:
	if battery_saver_mode:
		Engine.max_fps = 30
		return
	# Sprint 6: Adaptive ProMotion high-refresh support (60Hz..120Hz) paired with physics interpolation!
	if _headless:
		Engine.max_fps = 60
		return
	var hz := DisplayServer.screen_get_refresh_rate(current_screen_index)
	if hz >= 90.0:
		Engine.max_fps = mini(120, int(round(hz)))
	else:
		Engine.max_fps = 60

func get_local_mouse_position() -> Vector2:
	if _headless:
		return Vector2(usable_rect.size.x * 0.5, usable_rect.size.y * 0.5)
	var global_mouse: Vector2i = DisplayServer.mouse_get_position()
	return Vector2(global_mouse - usable_rect.position)

func set_interactive_rects(rects: Array[Rect2], always_clickable: Array[Rect2] = []) -> void:
	_interactive_rects = rects
	_always_clickable_rects = always_clickable

func _update_dynamic_passthrough() -> void:
	if boss_hidden:
		return

	# While a popup context menu is open, disable passthrough completely so menu clicks never miss!
	if is_popup_open:
		if _last_passthrough_key != "popup_full":
			_last_passthrough_key = "popup_full"
			DisplayServer.window_set_mouse_passthrough(PackedVector2Array())
		return

	# If a UI modal/dashboard is open, let its rect receive all input cleanly
	if modal_blocking_rect.size.x > 10.0 and modal_blocking_rect.size.y > 10.0:
		_apply_passthrough_rect(modal_blocking_rect, "modal")
		return

	# While dragging a cat or furniture, keep full window responsive until release
	if is_dragging_entity:
		_apply_passthrough_rect(Rect2(Vector2.ZERO, Vector2(usable_rect.size)), "drag")
		return

	var mouse_local := get_local_mouse_position()
	for rect in _always_clickable_rects:
		if rect.grow(8.0).has_point(mouse_local):
			_apply_passthrough_rect(rect.grow(14.0), "pinned")
			return

	if not ghost_mode:
		for rect in _interactive_rects:
			if rect.grow(8.0).has_point(mouse_local):
				_apply_passthrough_rect(rect.grow(14.0), "hit")
				return

	# Cursor is over transparent desktop -> pass 100% of clicks through to apps below!
	if _last_passthrough_key != "empty":
		_last_passthrough_key = "empty"
		# Tiny 1x1 off-cursor corner polygon lets everything else pass straight through on macOS & Windows
		var tiny := PackedVector2Array([
			Vector2(0, 0),
			Vector2(1, 0),
			Vector2(1, 1),
			Vector2(0, 1)
		])
		DisplayServer.window_set_mouse_passthrough(tiny)

func _apply_passthrough_rect(rect: Rect2, tag: String) -> void:
	var key := "%s_%d_%d_%d_%d" % [tag, int(rect.position.x), int(rect.position.y), int(rect.size.x), int(rect.size.y)]
	if key == _last_passthrough_key:
		return
	_last_passthrough_key = key
	var poly := PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y)
	])
	DisplayServer.window_set_mouse_passthrough(poly)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		request_clean_quit()

func prepare_for_shutdown() -> void:
	if is_shutting_down:
		return
	is_shutting_down = true
	is_popup_open = false
	shutdown_started.emit()
	if GameManager != null and not GameManager.save_data.is_empty():
		GameManager.save_now()
	if AudioManager != null:
		AudioManager.shutdown()
	if not _headless:
		DisplayServer.window_set_mouse_passthrough(PackedVector2Array())

func request_clean_quit() -> void:
	prepare_for_shutdown()
	# Defer quit one idle tick so PopupMenu/Button unwinds cleanly, without hiding root window (hiding stalls macOS loop!)
	call_deferred("_finalize_quit")

func _finalize_quit() -> void:
	var tree := get_tree()
	if tree != null:
		tree.quit(0)

func get_performance_metrics() -> Dictionary:
	return {
		"fps": Engine.get_frames_per_second(),
		"max_fps": Engine.max_fps,
		"memory_mb": snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1),
		"screen_count": 1 if _headless else DisplayServer.get_screen_count(),
		"usable_size": Vector2(usable_rect.size)
	}
