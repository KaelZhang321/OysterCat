class_name SimulationClock
extends RefCounted

## Injectable Deterministic Clock for Real 72-Hour & 30-Day Benchmarks (Code Review P0-1 Fix!)
## In normal live play, delegates to OS wall-clock; in automated tests, advances deterministically in ms.

var use_virtual: bool = false
var virtual_unix: int = 1766400000 # 2025-12-22 10:40:00 UTC
var virtual_unix_f: float = 1766400000.0

func enable_virtual(start_unix: int = 1766400000) -> void:
	use_virtual = true
	virtual_unix_f = float(start_unix)
	virtual_unix = start_unix

func disable_virtual() -> void:
	use_virtual = false

func advance(seconds: float) -> void:
	if use_virtual:
		virtual_unix_f += maxf(0.0, seconds)
		virtual_unix = int(floor(virtual_unix_f))

func now_unix() -> int:
	if use_virtual:
		return int(floor(virtual_unix_f))
	return int(Time.get_unix_time_from_system())

func now_unix_float() -> float:
	if use_virtual:
		return virtual_unix_f
	return Time.get_unix_time_from_system()

func current_hour() -> int:
	if use_virtual:
		return int((now_unix() / 3600) % 24)
	return int(Time.get_datetime_dict_from_system().get("hour", 14))

func date_key() -> String:
	if use_virtual:
		var dt := Time.get_datetime_dict_from_unix_time(now_unix())
		return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]
	return DailyQuests.today_key()
