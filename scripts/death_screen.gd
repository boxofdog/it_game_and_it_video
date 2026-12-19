extends ColorRect
## Full-screen fade to black: with a message when the player dies, plain
## through a door (see InteriorTransit).
## Lives in the UI layer of main.tscn so the text stays crisp.

@export var fade_time: float = 1.0
@export var hold_time: float = 1.6

@onready var label: Label = $Message


func _ready() -> void:
	add_to_group("death_screen")
	color.a = 0.0
	label.modulate.a = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Fade to black, show the message, wait. Await this.
func fade_out(message: String) -> void:
	label.text = message
	var t := create_tween()
	t.tween_property(self, "color:a", 1.0, fade_time)
	t.tween_property(label, "modulate:a", 1.0, 0.5)
	t.tween_interval(hold_time)
	t.tween_property(label, "modulate:a", 0.0, 0.5)
	await t.finished


## Fade back in to the game. Await this.
func fade_in() -> void:
	var t := create_tween()
	t.tween_property(self, "color:a", 0.0, fade_time * 0.8)
	await t.finished


## A plain dip to black with no message, e.g. stepping through a door. Await it.
func cover(seconds: float) -> void:
	label.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(self, "color:a", 1.0, seconds)
	await t.finished


## Back from `cover`. Await it.
func uncover(seconds: float) -> void:
	var t := create_tween()
	t.tween_property(self, "color:a", 0.0, seconds)
	await t.finished
