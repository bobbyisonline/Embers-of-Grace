extends Node2D

## Runs one battle, built from data/battles/<id>.json:
##   "map":          ASCII terrain rows (see GridManager._paint_cell)
##   "party":        [{"unit": "aldric", "pos": [x, y], "hp_now"?: 10}]
##   "enemies":      [{"unit": "risen", "pos": [x, y], "name"?, "wake_turn"?, "boss"?, "rises_after"?}]
##                   "rises_after": 2 = once struck down, gets up again two turns later
##   "reinforcements": {"3": [enemy, ...]} who arrive at the start of that player turn
##                   Party members, enemies and reinforcements may all have "if" (see GameState.check)
##   "goal":         {"type": "rout"} {"type": "survive", "turns": 6}, or
##                   {"type": "reach", "unit": "elara", "cells": [[x, y], ...]}
##                   (a "boss" enemy dying always wins the battle)
##   "music":        track to play (see assets/music/README.md)
##   "intro":        dialogue id played before the first turn
##   "turn_events":  {"3": "dialogue_id"} played at the start of that player turn
##   "victory":      entry run on victory (dialogue / set / action)
##   "tint", "bg":   colors for night battles etc.
##   "clash_3d":     true shows fights close up in 3D (ClashScene3D) instead of 2D
##   "map_3d":       true shows the battlefield in 3D (BattleView3D); the battle runs the same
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
var _fallen: Array = []   # enemies who will get up again: {"entry", "pos", "turn"}
var forecast: ForecastPanel
var threats: ThreatOverlay
var show_danger: bool = false   # Z: every enemy's reach, all the time
var _hovered := Vector2i(-1, -1)
var phase_banner: PhaseBanner
var view_3d: BattleView3D

func _ready() -> void:
	var battle_id := GameState.current_battle_id if GameState.current_battle_id != "" else "test"
	config = GameState.load_json("res://data/battles/%s.json" % battle_id)
	unit_templates = GameState.load_json("res://data/units.json")
	banner.hide()
	Sound.play_music_for(config)

	# Wait one frame so the grid and state machine are ready
	await get_tree().process_frame

	var rows: Array = config.get("map", [])
	var width: int = rows[0].length() if rows.size() > 0 else Constants.GRID_WIDTH
	var height: int = rows.size() if rows.size() > 0 else Constants.GRID_HEIGHT
	grid_manager.setup(width, height, rows)
	_frame_camera(width, height)
	if config.get("map_3d", false):
		view_3d = BattleView3D.attach(self)
	# Under the units (added after it), over the map and its highlights
	threats = ThreatOverlay.new()
	grid_manager.add_child(threats)
	forecast = ForecastPanel.create()
	$UI.add_child(forecast)
	phase_banner = PhaseBanner.create()
	$UI.add_child(phase_banner)
	combat_state.phase_intro = _play_phase_banner

	$Background.color = Color(config.get("bg", "#141110"))
	if config.has("tint"):
		var tint := CanvasModulate.new()
		tint.color = Color(config.tint)
		add_child(tint)

	for entry in config.get("party", []):
		if GameState.check(entry.get("if", "")):
			_spawn_unit(entry, true)
	for entry in config.get("enemies", []):
		if GameState.check(entry.get("if", "")):
			_spawn_unit(entry, false)
	_mark_goal_cells()
	_prepare_figures()

	combat_state.phase_changed.connect(_on_phase_changed)
	combat_state.round_ended.connect(_on_round_ended)
	combat_state.player_moved.connect(_on_player_moved)
	EventBus.unit_died.connect(_on_unit_died)
	EventBus.cell_hovered.connect(_on_cell_hovered)
	GameState.equipment_changed.connect(_on_equipment_changed)
	combat_state.state_changed.connect(func(_a, _b): _refresh_overlays())
	EventBus.unit_moved.connect(func(_u, _a, _b): _refresh_overlays.call_deferred())
	_update_goal_label()
	_build_team_key()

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
	# Party members carry their equipment (see data/party.json and data/items.json)
	var template: Dictionary = GameState.unit_template(entry.unit) if is_player else unit_templates.get(entry.unit, {})
	if template.is_empty():
		push_error("[Battle] Unknown unit template '%s'" % entry.unit)
		return null

	var stats := UnitStats.new()
	stats.unit_name = entry.get("name", template.get("name", entry.unit))
	_apply_template(stats, template)
	stats.current_hp = stats.max_hp
	if template.has("grace"):
		stats.has_grace = true
		stats.grace_points = template.grace
	# Make the stats editable per battle, e.g. {"unit": "risen", "hp": 20}
	if entry.has("hp"):
		stats.max_hp = entry.hp
		stats.current_hp = entry.hp
	stats.current_hp = entry.get("hp_now", stats.current_hp)
	stats.strength = entry.get("str", stats.strength)
	stats.defense = entry.get("def", stats.defense)
	stats.crit_chance = entry.get("crit", stats.crit_chance)
	stats.dodge_chance = entry.get("dodge", stats.dodge_chance)

	var unit := UNIT_SCENE.instantiate() as Unit
	unit.stats = stats
	unit.is_player_controlled = is_player
	unit.sprite_kind = template.get("sprite", "brigand")
	if entry.has("wake_turn"):
		unit.set_meta("wake_turn", entry.wake_turn)
	unit.set_meta("entry", entry)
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
		unit.get_node("Sprite2D").scale *= 1.15   # on top of the 2x grid scale

	if is_player:
		player_units.append(unit)
	else:
		enemy_units.append(unit)
	return unit

func _apply_template(stats: UnitStats, template: Dictionary) -> void:
	stats.max_hp = template.get("hp", 20)
	stats.strength = template.get("str", 5)
	stats.defense = template.get("def", 3)
	stats.speed = template.get("spd", 5)
	stats.faith = template.get("faith", 0)
	stats.movement_range = template.get("move", 4)
	stats.attack_range = template.get("range", 1)
	stats.crit_chance = template.get("crit", 5)
	stats.dodge_chance = template.get("dodge", 5)
	stats.weapon_type = Constants.WeaponType.get(template.get("weapon", "SWORD"), 0)
	stats.weapon_name = template.get("weapon_name", str(template.get("weapon", "")).capitalize())
	stats.might = template.get("might", 0)

## Equipment changed from the menu mid-battle: the unit's stats change at once.
## Wounds carry over: a unit 5 HP down stays 5 HP down.
func _on_equipment_changed(unit_id: String) -> void:
	for unit in player_units:
		if not is_instance_valid(unit) or not unit.stats.is_alive() or unit.get_meta("entry").unit != unit_id:
			continue
		var entry: Dictionary = unit.get_meta("entry")
		var missing := unit.stats.max_hp - unit.stats.current_hp
		_apply_template(unit.stats, GameState.unit_template(unit_id))
		unit.stats.strength = entry.get("str", unit.stats.strength)
		unit.stats.defense = entry.get("def", unit.stats.defense)
		unit.stats.current_hp = clampi(unit.stats.max_hp - missing, 1, unit.stats.max_hp)
		unit.update_health_bar()

# --- Turn flow -------------------------------------------------------------

func _on_round_ended(turn: int) -> void:
	var goal: Dictionary = config.get("goal", {"type": "rout"})
	if goal.get("type") == "survive" and turn >= int(goal.get("turns", 99)):
		_win()
		return
	await _bring_in_arrivals(turn + 1)
	await _play_turn_event(turn + 1)
	combat_state.start_player_turn()
	_update_goal_label()

## Reinforcements, and the fallen getting back up
func _bring_in_arrivals(turn: int) -> void:
	var arriving: Array = []
	for entry in config.get("reinforcements", {}).get(str(turn), []):
		if GameState.check(entry.get("if", "")):
			arriving.append({"entry": entry, "pos": Vector2i(entry.pos[0], entry.pos[1])})
	for f in _fallen.duplicate():
		if turn >= f.turn:
			arriving.append(f)
			_fallen.erase(f)
	for a in arriving:
		var cell := _free_cell_near(a.pos)
		if cell == Vector2i(-1, -1):
			continue
		var entry: Dictionary = a.entry.duplicate()
		entry.pos = [cell.x, cell.y]
		entry.erase("wake_turn")
		var unit := _spawn_unit(entry, false)
		unit.modulate.a = 0.0
		unit.create_tween().tween_property(unit, "modulate:a", 1.0, 0.7)
	if not arriving.is_empty():
		_prepare_figures()
		await get_tree().create_timer(0.8).timeout

## The closest open cell to `pos`, going around walls and water
func _free_cell_near(pos: Vector2i) -> Vector2i:
	var queue: Array[Vector2i] = [pos]
	var seen := {pos: true}
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		if grid_manager.get_cell(p).is_passable() and grid_manager.get_unit_at(p) == null:
			return p
		for n in grid_manager.get_adjacent_positions(p):
			var terrain := grid_manager.get_cell(n).terrain_type
			if not seen.has(n) and terrain != Constants.TerrainType.WALL and terrain != Constants.TerrainType.WATER:
				seen[n] = true
				queue.append(n)
	return Vector2i(-1, -1)

func _play_turn_event(turn: int) -> void:
	var events: Dictionary = config.get("turn_events", {})
	var key := str(turn)
	if events.has(key):
		await get_tree().create_timer(0.3).timeout
		await Dialogue.play(events[key])

func _play_phase_banner(phase: Constants.TurnPhase) -> void:
	var turn := "Turn %d" % combat_state.turn_number
	if phase == Constants.TurnPhase.PLAYER:
		await phase_banner.play("YOUR TURN", turn, Unit.PARTY_COLOR)
	else:
		await phase_banner.play("ENEMY TURN", turn, Unit.ENEMY_COLOR)

func _on_phase_changed(_old_phase: Constants.TurnPhase, new_phase: Constants.TurnPhase) -> void:
	_refresh_overlays()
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

## Which ring is whose, at the top of the screen
func _build_team_key() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.offset_top = 14
	$UI.add_child(row)
	for side in [["Your party", Unit.PARTY_COLOR], ["Enemies", Unit.ENEMY_COLOR]]:
		var label := Label.new()
		label.text = "\u25cf  " + side[0]
		label.add_theme_font_size_override("font_size", 18)
		label.add_theme_color_override("font_color", side[1])
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 6)
		row.add_child(label)

## Gold tiles where the "reach" goal is
func _mark_goal_cells() -> void:
	for c in config.get("goal", {}).get("cells", []):
		var mark := ColorRect.new()
		mark.color = Color(1.0, 0.78, 0.3, 0.55)
		mark.size = Vector2.ONE * (Constants.GRID_CELL_SIZE - 8)
		mark.position = Vector2(c[0], c[1]) * Constants.GRID_CELL_SIZE + Vector2(4, 4)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.z_index = -2
		grid_manager.add_child(mark)
		var pulse := mark.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		pulse.tween_property(mark, "modulate:a", 0.4, 0.8)
		pulse.tween_property(mark, "modulate:a", 1.0, 0.8)

func _on_player_moved(unit: Unit) -> void:
	var goal: Dictionary = config.get("goal", {})
	if goal.get("type") != "reach" or combat_state.battle_over or unit.get_meta("entry").unit != goal.unit:
		return
	for c in goal.cells:
		if unit.grid_position == Vector2i(c[0], c[1]):
			_win()
			return

# --- Win / lose ------------------------------------------------------------

func _on_unit_died(unit: Node) -> void:
	_refresh_overlays.call_deferred()
	if combat_state.battle_over:
		return
	if unit.has_meta("boss"):
		_win()
		return
	if player_units.any(func(u): return not is_instance_valid(u) or not u.stats.is_alive()):
		_lose(unit)
		return
	if unit.has_meta("entry") and unit.get_meta("entry").has("rises_after"):
		var entry: Dictionary = unit.get_meta("entry")
		_fallen.append({"entry": entry, "pos": unit.grid_position, "turn": combat_state.turn_number + int(entry.rises_after)})
	if config.get("goal", {}).get("type") == "reach":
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
	_hovered = cell_pos
	_refresh_overlays()
	var unit := grid_manager.get_unit_at(cell_pos)
	var t := CombatMath.terrain_bonus(grid_manager, cell_pos)
	var terrain_line: String = t.name
	if t.def > 0 or t.avoid > 0:
		terrain_line += ":  DEF +%d  ·  Avoid +%d" % [t.def, t.avoid]
	if not unit:
		info_label.remove_theme_color_override("font_color")
		info_label.text = terrain_line
		return
	var s := unit.stats
	info_label.add_theme_color_override("font_color", unit.team_color().lightened(0.35))
	var text := ("%s" if unit.is_player_controlled else "%s  (enemy)") % s.unit_name
	text += "\nHP %d / %d   STR %d   DEF %d   MOVE %d" % [s.current_hp, s.max_hp, s.strength, s.defense, s.movement_range]
	text += "\n%s" % s.weapon_name
	if s.might > 0:
		text += "  (might %d)" % s.might
	text += "   Range: %d   SPD %d" % [s.attack_range, s.speed]
	if s.has_grace:
		text += "   Grace: %d" % s.grace_points
	if unit.has_meta("wake_turn") and combat_state.turn_number < int(unit.get_meta("wake_turn")):
		text += "\n(Waiting...)"
	info_label.text = text + "\n" + terrain_line

func _unhandled_input(event: InputEvent) -> void:
	if Dialogue.is_active or GameState.is_transitioning:
		return

	if _awaiting_retry:
		if event.is_action_pressed("interact"):
			_awaiting_retry = false
			GameState.run_action({"type": "battle", "id": GameState.current_battle_id if GameState.current_battle_id != "" else "test"})
		return

	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Z:
		show_danger = not show_danger
		_refresh_overlays()
		return

	if combat_state.input_locked:
		return

	if event.is_action_pressed("end_turn") and combat_state.current_phase == Constants.TurnPhase.PLAYER \
			and combat_state.current_state != Constants.ActionState.MOVING:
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

# --- Clash scene -----------------------------------------------------------

## Unit.attack calls this (with battle scenes on) to show an exchange close up
func play_clash(attacker: Unit, defender: Unit, f: Dictionary, events: Array) -> void:
	forecast.hide()
	threats.set_zones({}, {})
	var terrain: int = grid_manager.get_cell(defender.grid_position).terrain_type
	var tint = Color(config.tint) if config.has("tint") else null
	if config.get("clash_3d", false):
		await ClashScene3D.play(self, camera, attacker, defender, f, events, terrain, tint, Scenery3D.setting_of(config.get("map", [])))
		_refresh_overlays()
		return
	# Normally drawn already (_prepare_figures); this only waits if it isn't done
	BattleFigure.prepare(BattleFigure.config_for(attacker), BattleFigure.view_for(attacker))
	BattleFigure.prepare(BattleFigure.config_for(defender), BattleFigure.view_for(defender))
	await ClashScene.play(self, camera, attacker, defender, f, events, terrain, tint)
	_refresh_overlays()

## Draw every unit's clash figure on worker threads while the battle opens
func _prepare_figures() -> void:
	if not GameState.battle_scenes:
		return
	var figures: Array = []
	for u in player_units + enemy_units:
		var cfg := BattleFigure.config_for(u)
		var view := BattleFigure.view_for(u)
		figures.append([cfg, view, BattleFigure.COMBAT + (BattleFigure.HEALING if u.stats.has_grace else [])])
		if u.is_player_controlled:
			# A heal scene sees the one being healed from the front
			figures.append([cfg, -1, ["idle"] + BattleFigure.HEALED])
	BattleFigure.prepare_async(figures, self)

## The close-up of a heal (see HealScene); `amount` is the HP it restores
func play_heal(healer: Unit, target: Unit, amount: int) -> void:
	forecast.hide()
	threats.set_zones({}, {})
	var terrain: int = grid_manager.get_cell(target.grid_position).terrain_type
	var tint = Color(config.tint) if config.has("tint") else null
	if config.get("clash_3d", false):
		await HealScene3D.play(self, camera, healer, target, amount, terrain, tint, Scenery3D.setting_of(config.get("map", [])))
		_refresh_overlays()
		return
	# Normally drawn already (_prepare_figures); this only waits if it isn't done
	BattleFigure.prepare(BattleFigure.config_for(healer), 1, BattleFigure.HEALING)
	BattleFigure.prepare(BattleFigure.config_for(target), -1, ["idle"] + BattleFigure.HEALED)
	await HealScene.play(self, camera, healer, target, amount, terrain, tint)
	_refresh_overlays()

# --- Forecast & danger -----------------------------------------------------

func _awake(enemy: Unit) -> bool:
	return combat_state.turn_number >= int(enemy.get_meta("wake_turn", 1))

## The forecast under the cursor, and the red of enemy reach:
##   choosing where to move, or Z on -> every awake enemy's reach
##   hovering over an enemy          -> that enemy's reach, outlined
func _refresh_overlays() -> void:
	if not threats:
		return
	forecast.hide()
	if combat_state.battle_over or combat_state.current_phase != Constants.TurnPhase.PLAYER:
		threats.set_zones({}, {})
		return
	var pending := combat_state.pending_action
	var sel := combat_state.selected_unit
	var under := grid_manager.get_unit_at(_hovered)

	if sel and is_instance_valid(sel) and under and _hovered in sel.get_attack_range():
		if pending == "attack" and not under.is_player_controlled:
			forecast.show_attack(sel, under, grid_manager)
		elif pending == "heal" and under.is_player_controlled:
			forecast.show_heal(sel, under, Constants.GRACE_HEAL_BASE + sel.stats.faith)

	var zone := {}
	if show_danger or pending == "move":
		for e in enemy_units:
			if is_instance_valid(e) and e.stats.is_alive() and _awake(e):
				zone.merge(ThreatOverlay.reach_of(e, grid_manager))
	var focus := {}
	if under and not under.is_player_controlled and pending != "attack" and pending != "heal":
		focus = ThreatOverlay.reach_of(under, grid_manager)
	threats.set_zones(zone, focus)
