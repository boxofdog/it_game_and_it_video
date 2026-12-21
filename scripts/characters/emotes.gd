class_name Emotes
extends RefCounted
## The emotes the player can pick from the emote picker, in its order
## (clockwise from the top on the radial, top to bottom on the drum), and
## doing one (proposal: the set, names and order are placeholders for the
## owner to replace). Each is a clip from the shared animation set, a clap,
## or a face pulled for a moment. Moving cuts a clip or clap short, as it
## does the idles.

## Each: [id, name shown, kind, what]. Kinds: &"clip" plays `what` once,
## &"clap" claps for `what` seconds, &"face" pulls face key `what`.
const LIST := [
	[&"wave", "Wave", &"clip", &"wave"],
	[&"wave_big", "Big wave", &"clip", &"wave_big"],
	[&"clap", "Clap", &"clap", 2.5],
	[&"smile", "Smile", &"face", &"cheery"],
	[&"annoyed", "Annoyed", &"face", &"annoyed"],
	[&"scowl", "Scowl", &"face", &"scowl"],
	[&"sneeze", "Sneeze", &"clip", &"fidget_sneeze"],
	[&"dust_off", "Dust off", &"clip", &"fidget_dust"],
]
## How long a pulled face holds (seconds).
const FACE_TIME := 2.5


static func count() -> int:
	return LIST.size()


static func id_of(i: int) -> StringName:
	return LIST[i][0]


static func name_of(i: int) -> String:
	return LIST[i][1]


static func index_of(id: StringName) -> int:
	for i in LIST.size():
		if LIST[i][0] == id:
			return i
	return -1


## Whether `who` is free to emote: standing, awake and not mid get-up.
static func can_emote(who: CharacterMotor) -> bool:
	return who != null and who.visual != null and not who.frozen and who.is_on_floor() \
			and not (who.ragdoll and (who.ragdoll.limp or who.ragdoll.rising))


## `who` does emote `id`: false if it can't now (see can_emote) or has no
## such clip.
static func perform(who: CharacterMotor, id: StringName) -> bool:
	var i := index_of(id)
	if i < 0 or not can_emote(who):
		return false
	var what = LIST[i][3]
	match LIST[i][2]:
		&"clip":
			# Through the idles where he has them, so their moments (a
			# sneeze's shut eyes) come with it.
			var fidgets := who.get_node_or_null(^"IdleFidgets") as IdleFidgets
			if fidgets:
				return fidgets.play_now(what)
			return who.visual.play_action(what)
		&"clap":
			if not &"celebrate_left" in who.visual:
				return false
			who.visual.set(&"celebrate_left", what)
			return true
		&"face":
			return who.visual.pull_face(what, FACE_TIME)
	return false
