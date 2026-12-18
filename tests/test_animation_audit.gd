extends "res://tools/animation_audit.gd"
## Check the detectors, then exercise every clip on both real rigs.
## Only structural errors fail the suite. Artists review motion peaks.

func _run() -> void:
	var step := Vector3.RIGHT * 0.02
	if not is_equal_approx(reversal(step, -step * 2), 0.02) or reversal(step, step) != 0.0:
		push_error("FAIL reversal detector")
		quit(1)
		return
	for scale in [Vector3.ZERO, Vector3(-1, 1, 1), Vector3(NAN, 1, 1)]:
		if valid(Transform3D(Basis.from_scale(scale), Vector3.ZERO)):
			push_error("FAIL invalid bone accepted")
			quit(1)
			return
	await super._run()
