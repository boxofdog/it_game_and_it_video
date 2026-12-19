class_name DayCycle
extends Resource
## Lighting through the day: a LightingPreset at each listed local time
## ("HH:MM"), blended in between and round midnight. LightingRig follows the
## world clock with it. List one preset at two times to hold it in between.

@export var keys: Dictionary[String, LightingPreset] = {}


## "HH:MM" as minutes past midnight, or -1 if it isn't a time.
static func minute_of(text: String) -> int:
	var parts := text.strip_edges().split(":")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return -1
	var hour := parts[0].to_int()
	var minute := parts[1].to_int()
	if hour < 0 or hour > 23 or minute < 0 or minute > 59:
		return -1
	return hour * 60 + minute


## Minutes past midnight as "HH:MM", wrapping round the day.
static func text_of(minute: int) -> String:
	minute = posmod(minute, 1440)
	return "%02d:%02d" % [minute / 60, minute % 60]


## The keys as [minute past midnight, preset], earliest first. A key that
## isn't a time or has no preset is skipped with a warning.
func timeline() -> Array:
	var line := []
	for text: String in keys:
		var minute := minute_of(text)
		if minute < 0 or keys[text] == null:
			push_warning("DayCycle: skipping key \"%s\" (needs HH:MM and a preset)" % text)
			continue
		line.append([minute, keys[text]])
	line.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return line


## The look `minute` minutes past midnight (fractions allowed), written into
## `into` and returned.
func sample(minute: float, into := LightingPreset.new()) -> LightingPreset:
	var line := timeline()
	if line.is_empty():
		return into
	var now := fposmod(minute, 1440.0)
	var i := line.size() - 1  # before the first key: still the last one's
	for j in line.size():
		if line[j][0] <= now:
			i = j
	var next := (i + 1) % line.size()
	var span := fposmod(line[next][0] - line[i][0], 1440.0)
	var t := fposmod(now - line[i][0], 1440.0) / span if span > 0.0 else 0.0
	return into.blend(line[i][1], line[next][1], t)
