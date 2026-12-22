class_name LightingPreset
extends Resource
## The outdoor light at one moment: sky, ambient (fill), sun or moon (key),
## fog, haze, ground mist and lamps, applied by LightingRig. Presets live in
## data/lighting/. A DayCycle blends between them through the day, so every
## field is a number or colour that blends.
##
## In the toon shading the ambient light is the colour of the shade and of
## shadows; the sun lifts lit faces into two brighter bands. Grading is not
## here: the level's environment keeps it neutral, so the mood comes from the
## light itself.

@export var title := ""
@export_multiline var notes := ""

@export_group("Sky")
@export var sky_top := Color(0.52, 0.58, 0.64)
@export var sky_horizon := Color(0.74, 0.77, 0.79)
@export var ground_horizon := Color(0.74, 0.77, 0.79)
@export var ground_bottom := Color(0.2, 0.24, 0.24)
@export var sky_energy := 1.0
## How much of the sky is cloud (0..1): cloud shadows drift over the ground
## and the sun only lands in the gaps.
@export_range(0.0, 1.0) var clouds := 0.0
## The colour of the light the clouds scatter from overhead (white: the sun's
## own brightness in grey). Blue at dawn, when the sky is the light.
@export var cloud_color := Color.WHITE

@export_group("Ambient")
## 0 takes the shade's colour from the sky, 1 from `ambient_color`.
@export_range(0.0, 1.0) var ambient_from_color := 0.0
@export var ambient_color := Color(0.6, 0.64, 0.68)
@export var ambient_energy := 0.95
@export var ssao_intensity := 2.0

@export_group("Sun")
@export var sun_color := Color(0.9, 0.94, 1.0)
@export var sun_energy := 1.05
## Degrees below the horizon the sun shines down from, and its compass
## heading (degrees, 0 = from +Z, 90 = from +X).
@export var sun_elevation := 45.0
@export var sun_heading := 30.0
@export_range(0.0, 1.0) var shadow_opacity := 0.75

@export_group("Fog")
@export var fog_color := Color(0.68, 0.73, 0.76)
@export var fog_density := 1.0
## Fog starts and is full this far from the camera (metres; the camera is
## 40 m off, so the near edge of the view is about 30).
@export var fog_begin := 44.0
@export var fog_end := 68.0
## How much of the sun's colour the fog takes when looking toward it.
@export var fog_sun_scatter := 0.0

@export_group("Mist")
## Volumetric haze in all the air (Forward+ only): what catches the sun.
@export var haze := 0.0
## How strongly the haze lights up toward the sun (0 even, 0.9 strong rays).
@export_range(0.0, 0.95) var haze_rays := 0.0
## Low ground mist (GroundMist): how much of the ground it covers (0..1),
## its colour and opacity, and how high it reaches (metres).
@export_range(0.0, 1.0) var mist := 0.0
@export var mist_color := Color(0.97, 0.94, 0.96)
@export_range(0.0, 1.0) var mist_opacity := 0.55
@export var mist_height := 0.35
## Moisture on grass and forest floor, from dry (0) to full dew (1).
@export_range(0.0, 1.0) var dew := 0.0

@export_group("Lamps")
## How lit the lamps are (PracticalLight: lanterns, lit windows), 0 off .. 1.
@export_range(0.0, 1.0) var practicals := 0.0

@export_group("Night")
## How much it's night, 0 day .. 1 night: what only shows after dark follows it
## (the Imp's glowing eyes; see LightingRig.NIGHT_GROUP).
@export_range(0.0, 1.0) var night := 0.0

## The fields `blend` mixes: every exported number and colour.
static var _blended: Array[Dictionary] = []


## Become `a` mixed `t` of the way (0..1) to `b`: numbers and colours blend,
## whole numbers switch halfway. Returns itself.
func blend(a: LightingPreset, b: LightingPreset, t: float) -> LightingPreset:
	if _blended.is_empty():
		for prop in get_property_list():
			if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and prop.type in [TYPE_FLOAT, TYPE_COLOR, TYPE_INT]:
				_blended.append(prop)
	for prop in _blended:
		var from: Variant = a.get(prop.name)
		var to: Variant = b.get(prop.name)
		set(prop.name, (from if t < 0.5 else to) if prop.type == TYPE_INT else lerp(from, to, t))
	return self
