extends Node

## Global game state: story flags, inventory, and moving between scenes.
## Autoloaded as "GameState".
##
## Scenes are driven by "actions" (Dictionaries loaded from data/*.json):
##   {"type": "cutscene", "id": "prologue"}
##   {"type": "area", "id": "ashby", "spawn": "west"}
##   {"type": "battle", "id": "ditch_road"}
##   {"type": "title"}

const TITLE_SCENE := "res://scenes/main/TitleScreen.tscn"
const CUTSCENE_SCENE := "res://scenes/cutscene/Cutscene.tscn"
const AREA_SCENE := "res://scenes/world/Area.tscn"
const BATTLE_SCENE := "res://scenes/combat/Battle.tscn"

var flags: Dictionary = {}
var inventory: Dictionary = {}

var current_area_id: String = ""
var current_spawn: String = "start"
var current_battle_id: String = ""
var current_cutscene_id: String = ""

var is_transitioning: bool = false

var _json_cache: Dictionary = {}
var _fade_layer: CanvasLayer
var _fade_rect: ColorRect

## Debug jumps (F1-F12) so you can test a scene without replaying everything
const DEBUG_JUMPS := {
	KEY_F2: {"flags": [], "action": {"type": "cutscene", "id": "prologue"}},
	KEY_F3: {"flags": [], "action": {"type": "area", "id": "ditch_road"}},
	KEY_F4: {"flags": ["ambush_seen"], "action": {"type": "battle", "id": "ditch_road"}},
	KEY_F5: {"flags": ["ambush_seen", "brigands_dead", "has_bird"], "action": {"type": "area", "id": "ashby", "spawn": "west"}},
	KEY_F6: {"flags": ["ambush_seen", "brigands_dead", "has_bird", "talked_wat"], "action": {"type": "area", "id": "chapel"}},
	KEY_F7: {"flags": ["ambush_seen", "brigands_dead", "has_bird", "talked_wat", "met_elara"], "action": {"type": "battle", "id": "nightfall"}},
	KEY_F8: {"flags": ["night_survived"], "action": {"type": "cutscene", "id": "road_north"}},
	KEY_F9: {"flags": ["night_survived"], "action": {"type": "area", "id": "river_road"}},
	KEY_F10: {"flags": ["night_survived", "perrin_joined"], "action": {"type": "area", "id": "staithe"}},
	KEY_F11: {"flags": ["night_survived", "perrin_joined", "tried_bridge"], "action": {"type": "area", "id": "tollhouse"}},
	KEY_F12: {"flags": ["night_survived", "perrin_joined", "tried_bridge", "told_thornby"], "action": {"type": "battle", "id": "bridge"}},
	KEY_F1: {"flags": ["night_survived", "perrin_joined", "told_thornby"], "action": {"type": "cutscene", "id": "far_bank"}},
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.set_default_clear_color(Color(0.04, 0.035, 0.035))
	_setup_input()
	_build_fade()

# --- Input -----------------------------------------------------------------

func _setup_input() -> void:
	_add_keys("move_up", [KEY_W, KEY_UP])
	_add_keys("move_down", [KEY_S, KEY_DOWN])
	_add_keys("move_left", [KEY_A, KEY_LEFT])
	_add_keys("move_right", [KEY_D, KEY_RIGHT])
	_add_keys("interact", [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER])
	_add_keys("end_turn", [KEY_SPACE, KEY_ENTER])
	_add_keys("cancel", [KEY_ESCAPE, KEY_BACKSPACE])

func _add_keys(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)

func _unhandled_input(event: InputEvent) -> void:
	if not Constants.DEBUG_MODE or get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo and DEBUG_JUMPS.has(event.physical_keycode):
		var jump: Dictionary = DEBUG_JUMPS[event.physical_keycode]
		flags.clear()
		for f in jump.flags:
			flags[f] = true
		print("[GameState] Debug jump: ", jump.action)
		is_transitioning = false
		run_action(jump.action)

# --- Data ------------------------------------------------------------------

func load_json(path: String) -> Variant:
	if _json_cache.has(path) and not Constants.DEBUG_MODE:
		return _json_cache[path]
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("[GameState] Missing data file: %s" % path)
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed == null:
		push_error("[GameState] Could not parse JSON: %s" % path)
		return {}
	_json_cache[path] = parsed
	return parsed

# --- Flags & items ---------------------------------------------------------

func set_flag(flag: String, value: bool = true) -> void:
	flags[flag] = value

func has_flag(flag: String) -> bool:
	return flags.get(flag, false)

## Condition strings: "" (always), "flag", "!flag", or several joined by commas (all must hold)
func check(condition: String) -> bool:
	if condition.strip_edges() == "":
		return true
	for part in condition.split(","):
		var p := part.strip_edges()
		if p.begins_with("!"):
			if has_flag(p.substr(1)):
				return false
		elif not has_flag(p):
			return false
	return true

func give_item(item: String, amount: int = 1) -> void:
	inventory[item] = inventory.get(item, 0) + amount
	EventBus.inventory_changed.emit()

func item_count(item: String) -> int:
	return inventory.get(item, 0)

func use_item(item: String) -> bool:
	if item_count(item) <= 0:
		return false
	inventory[item] -= 1
	EventBus.inventory_changed.emit()
	return true

# --- Story flow ------------------------------------------------------------

func start_new_game() -> void:
	flags.clear()
	inventory.clear()
	run_action({"type": "cutscene", "id": "prologue"})

## Run one story "entry": optional dialogue, flags, items, then an optional scene change.
## Returns true if the entry leaves the current scene.
func run_entry(entry: Dictionary) -> bool:
	if entry.has("dialogue"):
		await Dialogue.play(entry.dialogue)
	if entry.has("set"):
		var to_set = entry.set
		if to_set is String:
			to_set = [to_set]
		for f in to_set:
			set_flag(f)
	if entry.has("give"):
		give_item(entry.give)
	if entry.has("action"):
		run_action(entry.action)
		return true
	return false

func run_action(action: Dictionary) -> void:
	if is_transitioning:
		return
	match action.get("type", ""):
		"cutscene":
			current_cutscene_id = action.id
			_go(CUTSCENE_SCENE)
		"area":
			current_area_id = action.id
			current_spawn = action.get("spawn", "start")
			_go(AREA_SCENE)
		"battle":
			current_battle_id = action.id
			_go(BATTLE_SCENE)
		"title":
			_go(TITLE_SCENE)
		_:
			push_error("[GameState] Unknown action: %s" % action)

func _go(scene_path: String) -> void:
	is_transitioning = true
	Sound.stop_voice()
	await _fade_to(1.0, 0.45)
	get_tree().change_scene_to_file(scene_path)
	await get_tree().process_frame
	await get_tree().process_frame
	is_transitioning = false
	await _fade_to(0.0, 0.45)

# --- Fade ------------------------------------------------------------------

func _build_fade() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color.BLACK
	_fade_rect.modulate.a = 0.0
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade_rect)

func _fade_to(alpha: float, duration: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade_rect, "modulate:a", alpha, duration)
	await tween.finished
