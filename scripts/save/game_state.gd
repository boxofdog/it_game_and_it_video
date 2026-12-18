extends Node
## Autoload "GameState": the game in progress. Systems reach villagers here:
##   GameState.catalog     who exists (authored, read-only)
##   GameState.villagers   this save's villagers (VillagerState)
## A fresh game starts empty; nobody is introduced until a system calls
## GameState.villagers.introduce(id), which always returns the same
## individual. See data/villagers/README.md.

var catalog: VillagerCatalog
var villagers: VillagerState
var clock := WorldClock.new()
## UTC seconds. The absence is measured once on entry, independent of debug time.
var last_logout := 0
var seconds_away := 0
var estimated_away := false
var session_error := ""
var _session_slot := ""
var _grid: WorldGrid
var _baseline := {}
var _checkpoint_at := 0
var _poll_at := 0


func _init() -> void:  # not _ready: ready before anything else asks
	catalog = VillagerCatalog.load_file()
	for e in catalog.errors:
		push_error("Villager data: " + e)
	new_game()


func new_game() -> void:
	villagers = VillagerState.new(catalog)
	clock.reset()
	last_logout = 0
	seconds_away = 0
	estimated_away = false
	if is_instance_valid(_grid) and not _baseline.is_empty():
		WorldSnapshot.restore(_grid, _baseline)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	var ticks := Time.get_ticks_msec()
	if ticks >= _poll_at:
		clock.poll()
		_poll_at = ticks + 250
	if not _session_slot.is_empty() and ticks >= _checkpoint_at:
		checkpoint()


## Only the launched game opens the default slot. Editor tools and standalone
## test scenes can use an isolated slot without touching the player's save.
func start_session(grid: WorldGrid, slot := "village") -> void:
	if not _session_slot.is_empty():
		end_session()
	_grid = grid
	_baseline = WorldSnapshot.capture(grid)
	session_error = ""
	if FileAccess.file_exists(SaveFile.slot_path(slot)):
		var errors := load_slot(slot)
		if not errors.is_empty():
			session_error = str(errors)
			push_warning("Autosave disabled: " + session_error)
			return
	_session_slot = slot
	_grid.tree_exiting.connect(end_session, CONNECT_ONE_SHOT)
	checkpoint()


func reload_session() -> Array:
	if _session_slot.is_empty():
		return ["No active save"]
	return load_slot(_session_slot, false)


func checkpoint() -> Error:
	if _session_slot.is_empty():
		return ERR_UNAVAILABLE
	_checkpoint_at = Time.get_ticks_msec() + 60000
	var result := save_slot(_session_slot)
	session_error = "" if result == OK else error_string(result)
	return result


func end_session() -> void:
	if _session_slot.is_empty():
		return
	var result := save_slot(_session_slot, true)
	if result != OK:
		push_error("Logout save failed: " + error_string(result))
	_session_slot = ""
	if is_instance_valid(_grid) and _grid.tree_exiting.is_connected(end_session):
		_grid.tree_exiting.disconnect(end_session)
	_grid = null
	_baseline.clear()


func save_slot(slot: String, logging_out := false) -> Error:
	var stamp := int(Time.get_unix_time_from_system())
	var sections := {"clock_offset": clock.offset_seconds, "saved_at": stamp,
			"logout_at": stamp if logging_out else last_logout, "session_open": not logging_out}
	var grid := _active_grid()
	if grid:
		sections.world = WorldSnapshot.capture(grid)
	return SaveFile.write(SaveFile.slot_path(slot), villagers, sections)


func _active_grid() -> WorldGrid:
	if is_instance_valid(_grid):
		return _grid
	return get_tree().get_first_node_in_group("world_grid") as WorldGrid if is_inside_tree() else null


func load_slot(slot: String, measure_away := true) -> Array:
	var errors := []
	var sections := {}
	var loaded := SaveFile.read(SaveFile.slot_path(slot), catalog, errors, [], sections)
	if not loaded or not errors.is_empty():
		return errors
	for key in ["clock_offset", "saved_at", "logout_at"]:
		if not WorldSnapshot.integer(sections.get(key, 0), -253402300799 if key == "clock_offset" else 0, 253402300799):
			return ["Invalid " + key]
	if sections.has("session_open") and not sections.has("world") and is_instance_valid(_grid):
		return ["Save has no world"]
	if not (sections.get("session_open", false) is bool):
		return ["Invalid session state"]
	var grid := _active_grid()
	var snapshot: Variant = sections.get("world", _baseline)
	if not snapshot is Dictionary or (sections.has("world") and snapshot.is_empty()):
		return ["Invalid world data"]
	if not snapshot.is_empty() and (not grid or not WorldSnapshot.restore(grid, snapshot)):
		return ["Invalid world or incompatible map"]
	villagers = loaded
	clock.offset_seconds = int(sections.get("clock_offset", 0))
	if not measure_away:
		return []
	last_logout = int(sections.get("logout_at", 0))
	estimated_away = sections.get("session_open", false)
	var stamp := int(sections.get("saved_at", 0)) if estimated_away else last_logout
	seconds_away = maxi(0, int(Time.get_unix_time_from_system()) - stamp) if stamp else 0
	return []
