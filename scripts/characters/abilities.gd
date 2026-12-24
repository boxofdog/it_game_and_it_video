class_name Abilities
extends RefCounted
## The Imp's abilities, in the ability picker's order (the owner's set for
## now), and using one:
##
## - Subjugate: the nearest villager within REACH that can be (not already
##   subjugated), the whole sequence (VillagerBrain.subjugate; he turns to
##   face it as he conducts it, SubjugationChannel).
## - Place block: starts placing the cube (EntityPlacer.begin).
## - Cleanse: the nearest subjugated villager within REACH, shot back to
##   itself (VillagerBrain.cleanse); he turns to face it and watches it go.
## - Wisp: turns into a wisp of void and shoots off the way he's going (or
##   facing), over rivers and up cliffs, to the furthest spot in reach he can
##   stand on (VoidBlanket.shoot, WispPath).
##
## None of them work indoors (owner's rule).

const LIST: Array[StringName] = [&"subjugate", &"place_block", &"cleanse", &"wisp"]
## How far (m, along the ground) a villager can be for him to subjugate or
## cleanse it (proposal).
const REACH := 4.0


static func count() -> int:
	return LIST.size()


static func id_of(i: int) -> StringName:
	return LIST[i]


## Whether abilities work where `imp` is.
static func work_here(imp: CharacterMotor) -> bool:
	return InteriorTransit.outdoors(imp)


## `imp` uses ability `id`: false if nothing came of it (nobody in reach, he's
## indoors, or he's not free to: limp, frozen, rising or in the air).
static func use(imp: CharacterMotor, id: StringName) -> bool:
	if imp == null or not work_here(imp) or not imp.hands.can_act() or not imp.is_on_floor():
		return false
	match id:
		&"subjugate":
			for brain in _in_reach(imp):
				if brain.subjugate(imp):
					return true
		&"place_block":
			var placer := imp.get_tree().get_first_node_in_group(&"entity_placer") as EntityPlacer
			return placer != null and placer.begin(ItemRegistry.get_def(&"cube").world_kind)
		&"cleanse":
			for brain in _in_reach(imp):
				if brain.cleanse():
					# Its body, at eye height: the head itself twitches about.
					var body := brain.get_parent() as CharacterMotor
					var at := body.global_position
					at.y = body.visual.get_eye_position().y
					imp.face(at)
					return true
		&"wisp":
			var stash := imp.get_node_or_null(^"Stash") as VoidStash
			return stash != null and stash.wisp()
	return false


## Villagers within REACH of `imp`, nearest first.
static func _in_reach(imp: CharacterMotor) -> Array[VillagerBrain]:
	var near: Array[VillagerBrain] = []
	for brain in imp.get_tree().get_nodes_in_group(&"villager_brain"):
		if _apart(imp, brain) <= REACH:
			near.append(brain)
	near.sort_custom(func(a: VillagerBrain, b: VillagerBrain) -> bool: return _apart(imp, a) < _apart(imp, b))
	return near


## How far (m, along the ground) a villager's brain's body is from `imp`.
static func _apart(imp: CharacterMotor, brain: Node) -> float:
	var to := (brain.get_parent() as Node3D).global_position - imp.global_position
	return Vector2(to.x, to.z).length()
