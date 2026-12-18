class_name WorldClock
extends RefCounted
## Local civil time represented as calendar seconds. Only the debug offset is
## saved. Pausing the scene, changing Engine.time_scale or quitting cannot
## stop this clock. Consumers receive both ends of a jump, not a tick storm.

signal minute_changed(previous: int, current: int)

var offset_seconds := 0
var _last_minute := -1


func local_seconds() -> int:
	return int(Time.get_unix_time_from_system()) + int(Time.get_time_zone_from_system().bias) * 60


func now() -> int:
	return local_seconds() + offset_seconds


func calendar() -> Dictionary:
	return Time.get_datetime_dict_from_unix_time(now())


func display() -> String:
	return Time.get_datetime_string_from_unix_time(now(), true)


func set_time(hour: int, minute: int) -> void:
	if hour < 0 or hour > 23 or minute < 0 or minute > 59:
		return
	var base := local_seconds()
	var current := base + offset_seconds
	offset_seconds += hour * 3600 + minute * 60 - posmod(current, 86400)
	poll()


func advance_minutes(minutes: int) -> void:
	offset_seconds += minutes * 60
	poll()


func reset() -> void:
	offset_seconds = 0
	poll()


func poll() -> void:
	var current := floori(now() / 60.0)
	var previous := _last_minute
	_last_minute = current
	if previous != -1 and previous != current:
		minute_changed.emit(previous, current)
