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

signal flag_set(flag: String)
signal equipment_changed(unit_id: String)

const ITEMS_PATH := "res://data/items.json"
const PARTY_PATH := "res://data/party.json"
const UNITS_PATH := "res://data/units.json"
const COMPENDIUM_PATH := "res://data/compendium.json"
const SAVE_DIR := "user://saves/"
const SAVE_VERSION := 1
const AUTOSAVE_SLOT := 0
const SAVE_SLOTS := 3   # manual slots, numbered 1..SAVE_SLOTS
const SLOTS := ["weapon", "armor", "charm"]
## Stats an item's "bonus" can change, in the order the menus show them
const STAT_KEYS := ["hp", "str", "def", "spd", "faith", "move", "crit", "dodge"]
const STAT_NAMES := {"hp": "HP", "str": "Strength", "def": "Defense", "spd": "Speed", "faith": "Faith",
	"move": "Move", "range": "Range", "crit": "Critical", "dodge": "Dodge", "might": "Might"}
## Item quality, worst to best: the name shown and the ink it's written in
const QUALITIES := {
	"rusted": ["Rusted", Color("#6a4630")],
	"plain": ["Plain", Color("#4a3d2e")],
	"fine": ["Fine", Color("#2e5a3c")],
	"masterwork": ["Masterwork", Color("#2c4a7c")],
	"hallowed": ["Hallowed", Color("#8a6414")],
}
## Each point of gear weight costs this much dodge
const DODGE_PER_WEIGHT := 2

var flags: Dictionary = {}
var inventory: Dictionary = {}
## unit id -> {"weapon": item id, "armor": ..., "charm": ...}. Missing units use data/party.json's "equip".
var equipment: Dictionary = {}
## Compendium entry ids the player has opened
var compendium_seen: Dictionary = {}
var play_seconds: float = 0.0

var current_area_id: String = ""
var current_spawn: String = "start"
var current_battle_id: String = ""
var current_cutscene_id: String = ""
## Set by loading a save: where Aldric stands when the area opens (pixels), instead of a spawn point
var pending_position = null

var is_transitioning: bool = false
var in_game: bool = false   # false on the title screen

## Player settings, kept in user://settings.cfg with the volumes
var text_speed: float = 1.0
## Show attacks close up in the clash scene (off: they play out on the map)
var battle_scenes: bool = true
var fullscreen: bool = false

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
	KEY_F8: {"flags": ["met_elara", "night_survived"], "action": {"type": "cutscene", "id": "road_north"}},
	KEY_F9: {"flags": ["met_elara", "night_survived"], "action": {"type": "area", "id": "river_road"}},
	KEY_F10: {"flags": ["met_elara", "night_survived", "perrin_joined"], "action": {"type": "area", "id": "staithe"}},
	KEY_F11: {"flags": ["met_elara", "night_survived", "perrin_joined", "tried_bridge"], "action": {"type": "area", "id": "tollhouse"}},
	KEY_F12: {"flags": ["met_elara", "night_survived", "perrin_joined", "tried_bridge", "told_thornby"], "action": {"type": "battle", "id": "bridge"}},
	KEY_F1: {"flags": ["met_elara", "night_survived", "perrin_joined", "told_thornby"], "action": {"type": "cutscene", "id": "far_bank"}},
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.set_default_clear_color(Color(0.04, 0.035, 0.035))
	_setup_input()
	_build_fade()
	_load_settings()

func _process(delta: float) -> void:
	if in_game and not get_tree().paused:
		play_seconds += delta

# --- Input -----------------------------------------------------------------

func _setup_input() -> void:
	_add_keys("move_up", [KEY_W, KEY_UP])
	_add_keys("move_down", [KEY_S, KEY_DOWN])
	_add_keys("move_left", [KEY_A, KEY_LEFT])
	_add_keys("move_right", [KEY_D, KEY_RIGHT])
	_add_keys("interact", [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER])
	_add_keys("end_turn", [KEY_SPACE, KEY_ENTER])
	_add_keys("cancel", [KEY_ESCAPE, KEY_BACKSPACE])
	_add_keys("menu", [KEY_TAB, KEY_M])
	_add_keys("ui_page_left", [KEY_Q])
	_add_keys("ui_page_right", [KEY_E])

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
		_reset()
		for f in jump.flags:
			flags[f] = true
		_stock_armory()
		print("[GameState] Debug jump: ", jump.action)
		is_transitioning = false
		in_game = true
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
	var was := has_flag(flag)
	flags[flag] = value
	if value and not was:
		flag_set.emit(flag)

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
	_reset()
	_stock_armory()
	in_game = true
	run_action({"type": "cutscene", "id": "prologue"})

func _reset() -> void:
	flags.clear()
	inventory.clear()
	equipment.clear()
	compendium_seen.clear()
	play_seconds = 0.0
	pending_position = null
	GameMenu.reset_known()

## Debug builds start with one of every piece of gear in the pack, so it can all be tried on.
## Anything already carried or worn isn't added again.
func _stock_armory() -> void:
	if not Constants.DEBUG_MODE:
		return
	var worn := {}
	for unit_id in equipment:
		for slot in SLOTS:
			worn[equipment[unit_id].get(slot, "")] = true
	for m in load_json(PARTY_PATH).get("members", []):
		if not equipment.has(m.unit):
			for slot in m.get("equip", {}):
				worn[m.equip[slot]] = true
	var items: Dictionary = load_json(ITEMS_PATH)
	for id in items:
		if not id.begins_with("_") and SLOTS.has(items[id].get("kind", "")) and not worn.has(id) and not inventory.has(id):
			inventory[id] = 1

func return_to_title() -> void:
	get_tree().paused = false
	in_game = false
	is_transitioning = false
	run_action({"type": "title"})

# --- Party & equipment -----------------------------------------------------

func item_def(id: String) -> Dictionary:
	return load_json(ITEMS_PATH).get(id, {})

func item_name(id: String) -> String:
	return item_def(id).get("name", id.capitalize())

## [name, ink color] of an item's quality; plain when it has none
func item_quality(id: String) -> Array:
	return QUALITIES.get(item_def(id).get("quality", "plain"), QUALITIES.plain)

## What an item does, as short phrases: "Might 4", "Weight 2", "Faith +1"...
func item_stat_bits(id: String) -> Array:
	var def := item_def(id)
	var bits: Array = []
	match def.get("kind", ""):
		"weapon":
			bits.append("Might %d" % int(def.get("might", 0)))
			bits.append("Range %d" % int(def.get("range", 1)))
			if int(def.get("crit", 0)) != 0:
				bits.append("Critical %+d" % int(def.crit))
		"armor":
			bits.append("Guard %d" % int(def.get("guard", 0)))
	if int(def.get("weight", 0)) > 0:
		bits.append("Weight %d" % int(def.weight))
	var bonus: Dictionary = def.get("bonus", {})
	for stat in STAT_KEYS:
		if bonus.has(stat):
			bits.append("%s %+d" % [STAT_NAMES[stat], int(bonus[stat])])
	return bits

## How a party member looks in this gear: CharacterDesigns config changes from each item's "look"
func gear_look(gear: Dictionary) -> Dictionary:
	var look := {}
	for slot in ["armor", "charm", "weapon"]:
		var id: String = gear.get(slot, "")
		if id != "":
			look.merge(item_def(id).get("look", {}), true)
	return look

## Everyone travelling with Aldric right now: entries from data/party.json
func party() -> Array:
	var out: Array = []
	for m in load_json(PARTY_PATH).get("members", []):
		if check(m.get("if", "")):
			out.append(m)
	return out

func party_member(unit_id: String) -> Dictionary:
	for m in load_json(PARTY_PATH).get("members", []):
		if m.unit == unit_id:
			return m
	return {}

func is_party_unit(unit_id: String) -> bool:
	return not party_member(unit_id).is_empty()

## What a party unit has in each slot ("" for nothing)
func equipped(unit_id: String) -> Dictionary:
	if not equipment.has(unit_id):
		var start: Dictionary = party_member(unit_id).get("equip", {})
		equipment[unit_id] = {}
		for slot in SLOTS:
			equipment[unit_id][slot] = start.get(slot, "")
	return equipment[unit_id]

func slot_of(item_id: String) -> String:
	var kind: String = item_def(item_id).get("kind", "")
	return kind if SLOTS.has(kind) else ""

func can_equip(unit_id: String, item_id: String) -> bool:
	var def := item_def(item_id)
	return slot_of(item_id) != "" and def.get("users", []).has(unit_id)

## Put an item from the pack on a unit; whatever was in that slot goes back in the pack.
## Pass "" as item_id to empty the slot (a weapon slot can't be emptied).
func equip(unit_id: String, slot: String, item_id: String) -> bool:
	var gear := equipped(unit_id)
	if item_id == "":
		if slot == "weapon" or gear[slot] == "":
			return false
	elif not can_equip(unit_id, item_id) or slot_of(item_id) != slot or item_count(item_id) <= 0:
		return false
	var old: String = gear[slot]
	if item_id != "":
		inventory[item_id] -= 1
		if inventory[item_id] <= 0:
			inventory.erase(item_id)
	if old != "":
		inventory[old] = inventory.get(old, 0) + 1
	gear[slot] = item_id
	equipment_changed.emit(unit_id)
	EventBus.inventory_changed.emit()
	return true

## Gear in the pack that this unit could put in this slot
func equippable(unit_id: String, slot: String) -> Array:
	var out: Array = []
	for id in inventory:
		if inventory[id] > 0 and slot_of(id) == slot and can_equip(unit_id, id):
			out.append(id)
	return out

## A unit's template from data/units.json with its equipment applied.
## Pass `gear` to see what the stats would be with different equipment.
func unit_template(unit_id: String, gear = null) -> Dictionary:
	var t: Dictionary = load_json(UNITS_PATH).get(unit_id, {}).duplicate()
	if not is_party_unit(unit_id):
		return t
	if gear == null:
		gear = equipped(unit_id)
	var weight := 0
	for slot in SLOTS:
		var id: String = gear.get(slot, "")
		if id == "":
			continue
		var def := item_def(id)
		for stat in def.get("bonus", {}):
			t[stat] = int(t.get(stat, 0)) + int(def.bonus[stat])
		weight += int(def.get("weight", 0))
		if slot == "weapon":
			if def.has("type"):
				t["weapon"] = def.type
			if def.has("range"):
				t["range"] = def.range
			t["weapon_name"] = def.get("name", id)
			t["might"] = int(def.get("might", 0))
			t["crit"] = int(t.get("crit", 0)) + int(def.get("crit", 0))
		elif slot == "armor":
			t["def"] = int(t.get("def", 0)) + int(def.get("guard", 0))
	t["weight"] = weight
	t["dodge"] = int(t.get("dodge", 0)) - weight * DODGE_PER_WEIGHT
	for stat in ["hp", "move"]:
		t[stat] = max(1, int(t.get(stat, 1)))
	for stat in ["str", "def", "spd", "faith", "crit", "dodge", "might"]:
		t[stat] = max(0, int(t.get(stat, 0)))
	return t

# --- Settings --------------------------------------------------------------

func set_text_speed(value: float) -> void:
	text_speed = clampf(value, 0.5, 3.0)
	_save_setting("text", "speed", text_speed)

func set_battle_scenes(on: bool) -> void:
	battle_scenes = on
	_save_setting("display", "battle_scenes", on)

func set_fullscreen(on: bool) -> void:
	fullscreen = on
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_MAXIMIZED)
	_save_setting("display", "fullscreen", on)

func _save_setting(section: String, key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(Sound.SETTINGS_PATH)
	cfg.set_value(section, key, value)
	cfg.save(Sound.SETTINGS_PATH)

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(Sound.SETTINGS_PATH)
	text_speed = float(cfg.get_value("text", "speed", 1.0))
	battle_scenes = bool(cfg.get_value("display", "battle_scenes", true))
	if bool(cfg.get_value("display", "fullscreen", false)):
		fullscreen = true
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

# --- Saving ----------------------------------------------------------------

func _slot_path(slot: int) -> String:
	return SAVE_DIR + ("autosave.json" if slot == AUTOSAVE_SLOT else "slot_%d.json" % slot)

## The scene the player can save from right now, or null (only while exploring)
func _saveable_scene() -> Node:
	var scene := get_tree().current_scene
	if in_game and not is_transitioning and scene and scene.has_method("save_position") \
			and not Dialogue.is_active and not scene.busy:
		return scene
	return null

func can_save() -> bool:
	return _saveable_scene() != null

## Why saving is off right now, for the menu
func save_blocked_reason() -> String:
	var scene := get_tree().current_scene
	if scene and scene.has_method("save_position"):
		return "You can't save in the middle of a conversation."
	if current_battle_id != "" and scene and scene.scene_file_path == BATTLE_SCENE:
		return "You can't save during a battle. The game saves itself when you arrive somewhere new."
	return "You can only save while exploring."

func chapter_name() -> String:
	if has_flag("night_survived"):
		return "Chapter 2 · The Toll"
	return "Chapter 1 · Ashby"

func save_game(slot: int) -> bool:
	var scene := _saveable_scene()
	if scene == null:
		return false
	var area: Dictionary = load_json("res://data/areas/%s.json" % current_area_id)
	var pos: Vector2 = scene.save_position()
	var data := {
		"version": SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"unix_time": Time.get_unix_time_from_system(),
		"play_seconds": play_seconds,
		"chapter": chapter_name(),
		"place": area.get("name", current_area_id.capitalize()),
		"party": party().map(func(m): return m.unit),
		"area": current_area_id,
		"position": [pos.x, pos.y],
		"flags": flags,
		"inventory": inventory,
		"equipment": equipment,
		"compendium_seen": compendium_seen,
	}
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var file := FileAccess.open(_slot_path(slot), FileAccess.WRITE)
	if file == null:
		push_error("[GameState] Could not write save %s" % _slot_path(slot))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	print("[GameState] Saved to slot %d (%s)" % [slot, data.place])
	EventBus.game_saved.emit()
	return true

func autosave() -> void:
	if Constants.AUTOSAVE_ENABLED:
		save_game(AUTOSAVE_SLOT)

## What's in a slot, or {} if it's empty
func read_save(slot: int) -> Dictionary:
	var path := _slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or not parsed.has("area"):
		return {}
	return parsed

func has_any_save() -> bool:
	return latest_slot() != -1

## The slot saved most recently, or -1
func latest_slot() -> int:
	var best := -1
	var best_time := -1.0
	for slot in range(SAVE_SLOTS + 1):
		var s := read_save(slot)
		if not s.is_empty() and float(s.get("unix_time", 0)) > best_time:
			best_time = float(s.get("unix_time", 0))
			best = slot
	return best

func load_game(slot: int) -> bool:
	var data := read_save(slot)
	if data.is_empty():
		return false
	_reset()
	flags = data.get("flags", {})
	for id in data.get("inventory", {}):
		inventory[id] = int(data.inventory[id])
	equipment = data.get("equipment", {})
	compendium_seen = data.get("compendium_seen", {})
	_stock_armory()
	play_seconds = float(data.get("play_seconds", 0.0))
	var p: Array = data.get("position", [])
	pending_position = Vector2(p[0], p[1]) if p.size() == 2 else null
	get_tree().paused = false
	in_game = true
	is_transitioning = false
	print("[GameState] Loaded slot %d (%s)" % [slot, data.get("place", "")])
	run_action({"type": "area", "id": data.area})
	EventBus.game_loaded.emit()
	return true

func delete_save(slot: int) -> void:
	DirAccess.remove_absolute(_slot_path(slot))

static func format_time(seconds: float) -> String:
	var s := int(seconds)
	return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]

# --- Compendium ------------------------------------------------------------

## Entries the player has learned, each with its unlocked paragraphs joined into "body"
func compendium_entries() -> Array:
	var out: Array = []
	for e in load_json(COMPENDIUM_PATH).get("entries", []):
		if not check(e.get("if", "")):
			continue
		var paragraphs: Array = [e.get("text", "")]
		for more in e.get("more", []):
			if check(more.get("if", "")):
				paragraphs.append(more.text)
		var entry: Dictionary = e.duplicate()
		entry["body"] = "\n\n".join(paragraphs)
		entry["parts"] = paragraphs.size()
		out.append(entry)
	return out

## True if an entry is new, or has learned something since it was last read
func compendium_is_new(entry: Dictionary) -> bool:
	return int(compendium_seen.get(entry.id, 0)) < int(entry.parts)

func compendium_mark_seen(entry: Dictionary) -> void:
	compendium_seen[entry.id] = entry.parts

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
		var to_give = entry.give
		if to_give is String:
			to_give = [to_give]
		for item in to_give:
			give_item(item)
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
			in_game = false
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
