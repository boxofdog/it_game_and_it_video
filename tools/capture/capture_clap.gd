extends "res://tools/capture/capture_base.gd"
## The Imp's celebration on its own (see GlbCharacterVisual.clap_hz): facing
## the camera grinning and clapping, then turned three-quarters so the arms
## reaching out front show, then stopping. Every frame into <out>/. Prints
## the crop.


func run() -> void:
	face_camera(player)
	await settle(60)
	crop_around([player.global_position + Vector3.UP * 0.6], Vector2i(90, 100))
	player.visual.set(&"celebrate", 1.0)
	await shoot(120, 1)
	player.facing_yaw += deg_to_rad(60.0)
	await shoot(120, 1)
	player.visual.set(&"celebrate", 0.0)
	await shoot(30, 1)
