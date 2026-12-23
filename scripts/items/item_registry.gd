@tool
class_name ItemRegistry
extends RefCounted
## Authored item types. IDs survive scene renames and are shared by all copies.
## Handheld scenes carry their ID on Item. A world_kind and tile footprint
## register a large item with WorldObjects instead. Keep saved kinds stable.

const _DEFINITIONS := {
	&"stick": {
		"name": "Stick",
		"scene": "res://scenes/items/stick.tscn",
		"action": &"poke",
	},
	&"cube": {
		"name": "Cube",
		"scene": "res://scenes/props/test_cube.tscn",
		"world_kind": "test_cube",
		"footprint": Vector2i.ONE,
	},
}


static func ids() -> Array:
	return _DEFINITIONS.keys()


static func has(id: StringName) -> bool:
	return _DEFINITIONS.has(id)


## A copy for inspection, or an empty dictionary for an unknown ID.
static func get_def(id: StringName) -> Dictionary:
	return _DEFINITIONS.get(id, {}).duplicate(true)
