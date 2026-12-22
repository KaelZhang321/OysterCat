class_name SnapshotManager
extends RefCounted

## PRD v2.0 v0.5.0: One-Click Desktop Snapshot & Photo Album Manager
## Saves cropped cozy PNG snapshots of your cats into user://snapshots/ with metadata index.

const ALBUM_DIR := "user://snapshots"
const INDEX_PATH := "user://snapshots/album.json"
const MAX_SNAPSHOTS := 48

static func ensure_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ALBUM_DIR))

static func list_snapshots() -> Array:
	if not FileAccess.file_exists(INDEX_PATH):
		return []
	var f := FileAccess.open(INDEX_PATH, FileAccess.READ)
	if f == null:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if typeof(parsed) == TYPE_ARRAY else []

static func save_index(entries: Array) -> void:
	ensure_dir()
	var f := FileAccess.open(INDEX_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(entries, "\t"))
		f.close()

static func capture_viewport(viewport: Viewport, caption: String, focus_x: float = -1.0) -> Dictionary:
	ensure_dir()
	var img: Image = null
	if viewport != null and DisplayServer.get_name() != "headless":
		var tex := viewport.get_texture()
		if tex != null:
			img = tex.get_image()
	if img == null or img.is_empty():
		img = Image.create(360, 200, false, Image.FORMAT_RGBA8)
		img.fill(Color("#1E293B"))
	else:
		# Crop a clean cozy frame around the bottom cat territory (or focus_x)
		var iw := img.get_width()
		var ih := img.get_height()
		var cw := mini(iw, 640)
		var ch := mini(ih, 320)
		var cx := int(focus_x) if focus_x > 0.0 else (iw / 2)
		var rx := clampi(cx - cw / 2, 0, maxi(0, iw - cw))
		var ry := maxi(0, ih - ch)
		img = img.get_region(Rect2i(rx, ry, cw, ch))

	var now_unix := int(Time.get_unix_time_from_system())
	var snap_id := "snap_%d_%d" % [now_unix, Time.get_ticks_msec() % 1000]
	var file_path := "%s/%s.png" % [ALBUM_DIR, snap_id]
	var err := img.save_png(file_path)
	if err != OK:
		return {}

	var entry := {
		"id": snap_id,
		"path": file_path,
		"caption": caption,
		"unix": now_unix
	}
	var list := list_snapshots()
	list.push_front(entry)
	while list.size() > MAX_SNAPSHOTS:
		var removed: Dictionary = list.pop_back()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(removed.get("path", ""))))
	save_index(list)
	return entry

static func delete_snapshot(snap_id: String) -> void:
	var list := list_snapshots()
	for i in range(list.size() - 1, -1, -1):
		if str(list[i].get("id", "")) == snap_id:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(str(list[i].get("path", ""))))
			list.remove_at(i)
	save_index(list)

static func load_thumbnail(path: String) -> ImageTexture:
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		return null
	img.resize(220, 110, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(img)
