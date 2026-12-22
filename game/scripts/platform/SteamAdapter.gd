extends Node

## Production abstraction layer for Steamworks (compatible with GodotSteam GDExtension).
## Automatically binds to the Steam singleton when packaged for Steam; runs a clean local fallback in standalone/dev builds.

const APP_ID := 480 # Replace with assigned Steam AppID prior to Steamworks depot upload

var steam_available: bool = false
var steam_user_name: String = "Desktop Player"
var _steam_singleton: Object = null
var _rich_presence_cache: String = ""

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if Engine.has_singleton("Steam"):
		_steam_singleton = Engine.get_singleton("Steam")
		var init_res = _steam_singleton.call("steamInitEx", false, APP_ID)
		if typeof(init_res) == TYPE_DICTIONARY and int(init_res.get("status", 1)) == 0:
			steam_available = true
			steam_user_name = str(_steam_singleton.call("getPersonaName"))

func _process(_delta: float) -> void:
	if steam_available and _steam_singleton != null:
		_steam_singleton.call("run_callbacks")

func unlock_achievement(achievement_id: String) -> void:
	if steam_available and _steam_singleton != null:
		_steam_singleton.call("setAchievement", achievement_id)
		_steam_singleton.call("storeStats")

func set_rich_presence(status_text: String) -> void:
	if status_text == _rich_presence_cache:
		return
	_rich_presence_cache = status_text
	if steam_available and _steam_singleton != null:
		_steam_singleton.call("setRichPresence", "steam_display", "#Status_Custom")
		_steam_singleton.call("setRichPresence", "status", status_text)

func cloud_write_text(file_name: String, content: String) -> bool:
	if steam_available and _steam_singleton != null:
		var bytes := content.to_utf8_buffer()
		return bool(_steam_singleton.call("fileWrite", file_name, bytes, bytes.size()))
	return false

func cloud_read_text(file_name: String) -> String:
	if steam_available and _steam_singleton != null:
		if bool(_steam_singleton.call("fileExists", file_name)):
			var size := int(_steam_singleton.call("getFileSize", file_name))
			var result = _steam_singleton.call("fileRead", file_name, size)
			if typeof(result) == TYPE_DICTIONARY and bool(result.get("ret", false)):
				var buf: PackedByteArray = result.get("buf", PackedByteArray())
				return buf.get_string_from_utf8()
	return ""

func get_status_label() -> String:
	if steam_available:
		return "Steam Connected (%s)" % steam_user_name
	return "Standalone / Steamworks Ready"
