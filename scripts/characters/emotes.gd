class_name Emotes
extends RefCounted
## The emotes the player can pick from the emote picker, in its order
## (clockwise from the top on the radial, top to bottom on the drum), and
## doing one (proposal: the set and order are placeholders for the owner to
## replace). Each is a clap, or a face pulled for a moment. Idle animations
## (IdleFidgets, its waves included) aren't emotes: they don't go here.

## Each: [id, kind, what]. Kinds: &"clap" claps for `what` seconds, &"face"
## pulls face key `what`.
const LIST := [
	[&"clap", &"clap", 2.5],
	[&"smile", &"face", &"cheery"],
	[&"annoyed", &"face", &"annoyed"],
	[&"scowl", &"face", &"scowl"],
]
## How long a pulled face holds (seconds).
const FACE_TIME := 2.5


static func count() -> int:
	return LIST.size()


static func id_of(i: int) -> StringName:
	return LIST[i][0]


static func index_of(id: StringName) -> int:
	for i in LIST.size():
		if LIST[i][0] == id:
			return i
	return -1


## Whether `who` is free to emote: standing, awake and not mid get-up.
static func can_emote(who: CharacterMotor) -> bool:
	return who != null and who.visual != null and not who.frozen and who.is_on_floor() \
			and not (who.ragdoll and (who.ragdoll.limp or who.ragdoll.rising))


## `who` does emote `id`: false if it can't (see can_emote).
static func perform(who: CharacterMotor, id: StringName) -> bool:
	var i := index_of(id)
	if i < 0 or not can_emote(who):
		return false
	var what = LIST[i][2]
	match LIST[i][1]:
		&"clap":
			if not &"celebrate_left" in who.visual:
				return false
			who.visual.set(&"celebrate_left", what)
			return true
		&"face":
			return who.visual.pull_face(what, FACE_TIME)
	return false
