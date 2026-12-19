class_name CleanseSequence
extends RefCounted
## A subjugated villager cleansed back to itself (owner request). Its head
## snaps back as if shot by a high-calibre rifle, whipping it over backwards
## into a ragdoll. Once it lies still it rolls onto its back (if it landed
## any other way), blinks twice, and on the second blink the white
## subjugated eyes shut and open as its own again. Then it rolls onto its
## belly and gets up as from any tumble (the prone get-up, from the roll).
## VillagerBrain runs it: step() every physics frame until it returns false.

enum Stage { SNAP, FALL, ROLL, BLINK, RISE, DONE }

## The snap: the head whips back over `SNAP_IN` seconds and holds `SNAP_HOLD`
## before the body goes, flung back from the head at `KICK` m/s (up `LIFT`).
const SNAP_IN := 0.05
const SNAP_HOLD := 0.05
const KICK := 7.0
const LIFT := 0.3
## Lying still this long before it rolls or blinks (seconds).
const SETTLE := 0.4
## Tries at rolling onto its back before it makes do.
const ROLLS := 4
## The blinks: the first at `FIRST`, the second `GAP` later, shut for `SHUT`
## (the eyes change behind the lids), then up `RISE_AFTER` after it opens.
const FIRST := 0.35
const GAP := 0.45
const SHUT := 0.25
const RISE_AFTER := 0.5

var villager: CharacterMotor
var stage := Stage.SNAP
var t := 0.0
var rolls := 0
var blinks := 0
var cleansed := false  # its own eyes back
var looked := -1.0  # seconds into the blink stage its face came up (or gave up)
## How long it tries to look up before blinking anyway (seconds).
const LOOK_FOR := 1.2


func _init(who: CharacterMotor) -> void:
	villager = who
	villager.frozen = true
	villager.move_direction = Vector3.ZERO
	if villager.visual:
		villager.visual.stop_action()
		var twitch: Twitch = villager.visual.get(&"twitch")
		if twitch:
			twitch.amount = 0.0  # the shot knocks the twitching out: the skull settles straight


## One physics frame of it. False once it's over (up again, or cut off).
func step(delta: float) -> bool:
	if stage == Stage.DONE or not is_instance_valid(villager):
		return false
	t += delta
	var v := villager.visual
	var rag := villager.ragdoll
	match stage:
		Stage.SNAP:
			v.set(&"snap_back", smoothstep(0.0, SNAP_IN, t))
			if t >= SNAP_IN + SNAP_HOLD:
				var back := Vector3(sin(villager.facing_yaw), 0.0, cos(villager.facing_yaw))  # it faces -Z turned by its yaw
				v.set(&"snap_back", 0.0)
				villager.frozen = false
				if not rag.go_limp(Vector3.ZERO, back * KICK + Vector3.UP * LIFT):
					return _end()
				rag.hold_down = true
				_next(Stage.FALL)
		Stage.FALL, Stage.ROLL:
			if not rag.limp:
				return _end()
			if rag.still_for(SETTLE):
				if rag.on_back() or rolls >= ROLLS:
					_next(Stage.BLINK)
				else:
					rolls += 1
					rag.roll_over()
					_next(Stage.ROLL)
		Stage.BLINK:
			# Face up first, held there through the blinks, so they show.
			var up := rag.face_up()
			if looked < 0.0:
				if up or t >= LOOK_FOR:
					looked = t
				return true
			var blinker: Blinker = v.blinker
			var since := t - looked
			if blinks == 0 and since >= FIRST:
				blinker.blink(true)
				blinks = 1
			elif blinks == 1 and since >= FIRST + GAP:
				blinker.close_eyes(SHUT)
				blinks = 2
			elif blinks == 2 and not cleansed and blinker.amount >= 0.99:
				# Behind shut lids: its own eyes back (shut too, to open).
				v.set(&"subjugated", false)
				blinker.subjugated = 0.0
				cleansed = true
			elif cleansed and blinker.amount == 0.0 and since >= FIRST + GAP + SHUT + RISE_AFTER:
				rag.get_up()
				_next(Stage.RISE)
		Stage.RISE:
			if not rag.rising:
				return _end()
	return true


## Whether its eyes are its own again (past the second blink).
func is_cleansed() -> bool:
	return cleansed


func _next(s: Stage) -> void:
	stage = s
	t = 0.0


func _end() -> bool:
	stage = Stage.DONE
	if is_instance_valid(villager):
		villager.ragdoll.hold_down = false
		if villager.visual:
			villager.visual.set(&"snap_back", 0.0)
	return false
