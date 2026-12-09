extends Node2D

## Runs one battle, built from data/battles/<id>.json:
##   "map":          ASCII terrain rows (see GridManager._paint_cell)
##   "party":        [{"unit": "aldric", "pos": [x, y]}]
##   "enemies":      [{"unit": "risen", "pos": [x, y], "name"?, "wake_turn"?, "boss"?}]
##   "goal":         {"type": "rout"} or {"type": "survive", "turns": 6}
##                   (a "boss" enemy dying always wins the battle)
##   "intro":        dialogue id played before the first turn
##   "turn_events":  {"3": "dialogue_id"} played at the start of that player turn
##   "victory":      entry run on victory (dialogue / set / action)
##   "tint", "bg":   colors for night battles etc.
## Unit templates live in data/units.json.

const UNIT_SCENE := preload("res://scenes/units/Unit.tscn")

@onready var grid_manager: GridManager = $GridManager
@onready var combat_state: CombatState = $CombatState
@onready var turn_label: Label = $UI/TurnLabel
@onready var goal_label: Label = $UI/GoalLabel
@onready var info_label: Label = $UI/InfoLabel
@onready var banner: Label = $UI/Banner
@onready var camera: Camera2D = $Camera2D

var config: Dictionary
var unit_templates: Dictionary
var player_units: Array[Unit] = []
var enemy_units: Array[Unit] = []
var _awaiting_retry: bool = false

func _ready() -> void:
	var battle_id := GameState.current_battle_id if GameState.current_battle_id != "" else "test"
	config = GameState.load_json("res://data/battles/%s.json" % battle_id)
	unit_templates = GameState.load_json("res://data/units.json")
	banner.hide()

	# Wait one frame so the grid and state machine are ready
	await get_tree().process_frame

	var rows: Array = config.get("map", [])
	var width: int = rows[0].length() if rows.size() > 0 else Constants.GRID_WIDTH
	var height: int = rows.size() if rows.size() > 0 else Constants.GRID_HEIGHT
	grid_manager.setup(width, height, rows)
	_frame_camera(width, height)

	$Background.color = Color(config.get("bg", "#141110"))
	if config.has("tint"):
		var tint := CanvasModulate.new()
		tint.color = Color(config.tint)
		add_child(tint)

	for entry in config.get("party", []):
		_spawn_unit(entry, true)
	for entry in config.get("enemies", []):
		_spawn_unit(entry, false)

	combat_state.phase_changed.connect(_on_phase_changed)
	combat_state.round_ended.connect(_on_round_ended)
	EventBus.unit_died.connect(_on_unit_died)
	EventBus.cell_hovered.connect(_on_cell_hovered)
	_update_goal_label()

	await get_tree().create_timer(0.5).timeout
	if config.has("intro"):
		await Dialogue.play(config.intro)
	await _play_turn_event(1)
	combat_state.start_player_turn()
	_update_goal_label()

## Fit the grid on screen between the top labels and the bottom hint line
func _frame_camera(width: int, height: int) -> void:
	const TOP_BAND := 92.0
	const BOTTOM_BAND := 40.0
	var view := get_viewport_rect().size
	var grid_px := Vector2(width, height) * Constants.GRID_CELL_SIZE
	var zoom: float = min(1.0, min((view.y - TOP_BAND - BOTTOM_BAND) / grid_px.y, (view.x - 40.0) / grid_px.x))
	camera.zoom = Vector2(zoom, zoom)
	var shift_down := (TOP_BAND - BOTTOM_BAND) / 2.0
	camera.position = grid_px / 2.0 - Vector2(0, shift_down / zoom)

# --- Units -----------------------------------------------------------------

func _spawn_unit(entry: Dictionary, is_player: bool) -> Unit:
	var template: Dictionary = unit_templates.get(entry.unit, {})
	if template.is_empty():
		push_error("[Battle] Unknown unit template '%s'" % entry.unit)
		return null

	var stats := UnitStats.new()
	stats.unit_name = entry.get("name", template.get("name", entry.unit))
	stats.max_hp = template.get("hp", 20)
	stats.current_hp = stats.max_hp
	stats.strength = template.get("str", 5)
	stats.defense = template.get("def", 3)
	stats.speed = template.get("spd", 5)
	stats.faith = template.get("faith", 0)
	stats.movement_range = template.get("move", 4)
	stats.attack_range = template.get("range", 1)
	stats.crit_chance = template.get("crit", 5)
	stats.dodge_chance = template.get("dodge", 5)
	stats.weapon_type = Constants.WeaponType.get(template.get("weapon", "SWORD"), 0)
	if template.has("grace"):
		stats.has_grace = true
		stats.grace_points = template.grace
	# Make the stats editable per battle, e.g. {"unit": "risen", "hp": 20}
	if entry.has("hp"):
		stats.max_hp = entry.hp
		stats.current_hp = entry.hp
	stats.strength = entry.get("str", stats.strength)
	stats.defense = entry.get("def", stats.defense)
	stats.crit_chance = entry.get("crit", stats.crit_chance)
	stats.dodge_chance = entry.get("dodge", stats.dodge_chance)

	var unit := UNIT_SCENE.instantiate() as Unit
	unit.stats = stats
	unit.is_player_controlled = is_player
	unit.sprite_texture = PixelSprites.get_texture(template.get("sprite", "brigand"))
	if entry.has("wake_turn"):
		unit.set_meta("wake_turn", entry.wake_turn)
	if entry.get("boss", false):
		unit.set_meta("boss", true)
	# Tutorial fights can't be lost: the party is left standing at 1 HP at worst
	if is_player and config.get("tutorial", false):
		unit.set_meta("cannot_fall", true)

	grid_manager.add_child(unit)
	grid_manager.place_unit(unit, Vector2i(entry.pos[0], entry.pos[1]))
	if not is_player:
		unit.get_node("Sprite2D").flip_h = true
	if unit.has_meta("boss"):
		unit.get_node("Sprite2D").scale = Vector2(1.15, 1.15)

	if is_player:
		player_units.append(unit)
	else:
		enemy_units.append(unit)
	return unit

# --- Turn flow -------------------------------------------------------------

func _on_round_ended(turn: int) -> void:
	var goal: Dictionary = config.get("goal", {"type": "rout"})
	if goal.get("type") == "survive" and turn >= int(goal.get("turns", 99)):
		_win()
		return
	await _play_turn_event(turn + 1)
	combat_state.start_player_turn()
	_update_goal_label()

func _play_turn_event(turn: int) -> void:
	var events: Dictionary = config.get("turn_events", {})
	var key := str(turn)
	if events.has(key):
		await get_tree().create_timer(0.3).timeout
		await Dialogue.play(events[key])

func _on_phase_changed(_old_phase: Constants.TurnPhase, new_phase: Constants.TurnPhase) -> void:
	match new_phase:
		Constants.TurnPhase.PLAYER:
			turn_label.text = "Turn %d  ·  Your move" % combat_state.turn_number
			turn_label.modulate = Color(0.55, 0.78, 1.0)
		Constants.TurnPhase.ENEMY:
			turn_label.text = "Turn %d  ·  Enemy phase" % combat_state.turn_number
			turn_label.modulate = Color(1.0, 0.5, 0.45)

func _update_goal_label() -> void:
	var goal: Dictionary = config.get("goal", {"type": "rout"})
	if goal.get("type") == "survive":
		var left: int = max(1, int(goal.turns) - max(1, combat_state.turn_number) + 1)
		goal_label.text = "%s\nTurns until dawn: %d" % [config.get("goal_text", "Survive"), left]
	else:
		goal_label.text = config.get("goal_text", "Defeat all enemies")

# --- Win / lose ------------------------------------------------------------

func _on_unit_died(unit: Node) -> void:
	if combat_state.battle_over:
		return
	if unit.has_meta("boss"):
		_win()
		return
	if player_units.any(func(u): return not is_instance_valid(u) or not u.stats.is_alive()):
		_lose(unit)
		return
	if enemy_units.all(func(u): return not is_instance_valid(u) or not u.stats.is_alive()):
		_win()

func _win() -> void:
	combat_state.battle_over = true
	# Whatever is left of the enemy collapses
	for enemy in enemy_units:
		if is_instance_valid(enemy) and enemy.stats.is_alive():
			var fall := enemy.create_tween().set_parallel(true)
			fall.tween_property(enemy, "modulate", Color(0.4, 0.4, 0.5, 0.0), 1.4)
			fall.tween_property(enemy, "position:y", enemy.position.y + 10.0, 1.4)
	await _show_banner("VICTORY", Color(0.98, 0.75, 0.35))
	var victory: Dictionary = config.get("victory", {"action": {"type": "title"}})
	GameState.run_entry(victory)

func _lose(fallen: Node) -> void:
	combat_state.battle_over = true
	var fallen_name: String = fallen.stats.unit_name if "stats" in fallen else "An ally"
	await _show_banner("%s has fallen" % fallen_name, Color(0.85, 0.3, 0.28))
	banner.text += "\n\nPress Enter to try again"
	_awaiting_retry = true

func _show_banner(text: String, color: Color) -> void:
	await get_tree().create_timer(0.7).timeout
	banner.text = text
	banner.modulate = color
	banner.modulate.a = 0.0
	banner.show()
	var tween := create_tween()
	tween.tween_property(banner, "modulate:a", 1.0, 0.6)
	await tween.finished
	await get_tree().create_timer(1.2).timeout

# --- Input & info ----------------------------------------------------------

func _on_cell_hovered(cell_pos: Vector2i) -> void:
	var unit := grid_manager.get_unit_at(cell_pos)
	if not unit:
		info_label.text = ""
		return
	var s := unit.stats
	var text := "%s\nHP %d / %d   STR %d   DEF %d   MOVE %d" % [s.unit_name, s.current_hp, s.max_hp, s.strength, s.defense, s.movement_range]
	text += "\nWeapon: %s   Range: %d" % [Constants.WeaponType.keys()[s.weapon_type].capitalize(), s.attack_range]
	if s.has_grace:
		text += "   Grace: %d" % s.grace_points
	if unit.has_meta("wake_turn") and combat_state.turn_number < int(unit.get_meta("wake_turn")):
		text += "\n(Waiting...)"
	info_label.text = text

func _unhandled_input(event: InputEvent) -> void:
	if Dialogue.is_active or GameState.is_transitioning:
		return

	if _awaiting_retry:
		if event.is_action_pressed("interact"):
			_awaiting_retry = false
			GameState.run_action({"type": "battle", "id": GameState.current_battle_id if GameState.current_battle_id != "" else "test"})
		return

	if event.is_action_pressed("end_turn") and combat_state.current_phase == Constants.TurnPhase.PLAYER:
		combat_state.start_enemy_turn()
	elif event.is_action_pressed("cancel"):
		combat_state.cancel()

	# Camera panning
	var pan := Vector2.ZERO
	if event.is_action_pressed("move_up"):
		pan.y -= 32
	if event.is_action_pressed("move_down"):
		pan.y += 32
	if event.is_action_pressed("move_left"):
		pan.x -= 32
	if event.is_action_pressed("move_right"):
		pan.x += 32
	camera.position += pan
