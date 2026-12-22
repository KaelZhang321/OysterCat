class_name WindowEdgeBridge
extends Node

## Non-blocking background bridge that queries OysterWindowProbe on macOS (every 1.4s)
## to discover active app window top edges so cats can jump up and perch on Chrome / VS Code / Xcode!
## Gracefully returns empty array on Windows/headless or when disabled.

var _poll_timer: float = 0.0
var _thread: Thread = null
var _busy: bool = false
var _stopped: bool = false
var _probe_path: String = ""

func _ready() -> void:
	if DisplayServer.get_name() == "headless" or OS.get_name() != "macOS":
		return
	_probe_path = _locate_probe_binary()
	WindowController.shutdown_started.connect(shutdown)

func shutdown() -> void:
	_stopped = true
	if _thread != null:
		if _thread.is_started():
			_thread.wait_to_finish()
		_thread = null
	_busy = false

func _locate_probe_binary() -> String:
	var candidates := [
		OS.get_executable_path().get_base_dir().path_join("OysterWindowProbe"),
		ProjectSettings.globalize_path("res://bin/OysterWindowProbe")
	]
	for p in candidates:
		if FileAccess.file_exists(p):
			return p
	return ""

func _process(delta: float) -> void:
	if _stopped or _probe_path.is_empty() or _busy:
		return
	if not bool(GameManager.save_data.get("settings", {}).get("allow_window_perching", true)):
		GameManager.window_perch_edges = []
		return
	_poll_timer += delta
	if _poll_timer >= 0.8:
		_poll_timer = 0.0
		_start_async_probe()

func _start_async_probe() -> void:
	if _thread != null and _thread.is_alive():
		return
	_busy = true
	var rect := WindowController.usable_rect
	_thread = Thread.new()
	_thread.start(_probe_worker.bind(_probe_path, rect))

func _probe_worker(bin_path: String, usable: Rect2i) -> void:
	var output: Array = []
	var exit_code := OS.execute(bin_path, PackedStringArray(), output, false, false)
	var edges: Array = []
	if exit_code == 0 and not output.is_empty():
		var parsed = JSON.parse_string(str(output[0]))
		if typeof(parsed) == TYPE_ARRAY:
			for item in parsed:
				if typeof(item) != TYPE_DICTIONARY:
					continue
				var gx1 := float(item.get("min_x", 0.0))
				var gx2 := float(item.get("max_x", 0.0))
				var gtop := float(item.get("top_y", 0.0))
				var gbot := float(item.get("bottom_y", float(usable.position.y + usable.size.y)))
				var can_l := bool(item.get("can_climb_left", true))
				var can_r := bool(item.get("can_climb_right", true))
				var lx1 := maxf(0.0, gx1 - float(usable.position.x))
				var lx2 := minf(float(usable.size.x), gx2 - float(usable.position.x))
				var floor_global := float(usable.position.y + usable.size.y)
				var y_from_floor := floor_global - gtop
				var bot_from_floor := maxf(0.0, floor_global - gbot)
				# STRICT FRONTMOST-WINDOW PHYSICAL RULE:
				# 1. Only the #1 outermost foreground window (OysterWindowProbe returns <= 1)
				# 2. At least one vertical border is genuinely exposed inside the screen
				# 3. Window bottom reaches near the Dock (<= 90px) so cat never climbs empty air!
				# 4. Window top has >= 110px headroom below menu bar
				if (can_l or can_r) and (lx2 - lx1) >= 200.0 and bot_from_floor <= 90.0 and y_from_floor >= 120.0 and y_from_floor <= float(usable.size.y) - 110.0:
					edges.append({
						"min_x": lx1,
						"max_x": lx2,
						"y_from_floor": y_from_floor,
						"can_climb_left": can_l,
						"can_climb_right": can_r
					})
	call_deferred("_on_probe_done", edges)

func _on_probe_done(edges: Array) -> void:
	if _thread != null:
		if _thread.is_started():
			_thread.wait_to_finish()
		_thread = null
	_busy = false
	if not _stopped:
		GameManager.window_perch_edges = edges

func _exit_tree() -> void:
	shutdown()
