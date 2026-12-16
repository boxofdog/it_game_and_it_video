extends Node
## Autoload "GameState": the game in progress. Systems reach villagers here:
##   GameState.catalog     who exists (authored, read-only)
##   GameState.villagers   this save's villagers (VillagerState)
## A fresh game starts empty; nobody is introduced until a system calls
## GameState.villagers.introduce(id), which always returns the same
## individual. See data/villagers/README.md.

var catalog: VillagerCatalog
var villagers: VillagerState


func _init() -> void:  # not _ready: ready before anything else asks
	catalog = VillagerCatalog.load_file()
	for e in catalog.errors:
		push_error("Villager data: " + e)
	new_game()


func new_game() -> void:
	villagers = VillagerState.new(catalog)


func save_slot(slot: String) -> Error:
	return SaveFile.write(SaveFile.slot_path(slot), villagers)


## Loads a save in place of the current game; on failure the current game is
## untouched and the problems are returned.
func load_slot(slot: String) -> Array:
	var errors := []
	var loaded := SaveFile.read(SaveFile.slot_path(slot), catalog, errors)
	if loaded:
		villagers = loaded
	return errors
