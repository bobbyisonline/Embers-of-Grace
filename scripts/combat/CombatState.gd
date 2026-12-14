extends Node
class_name CombatState

## State machine for managing combat flow
## Handles turn phases, player actions (via the action menu) and the enemy phase

signal state_changed(old_state: Constants.ActionState, new_state: Constants.ActionState)
signal phase_changed(old_phase: Constants.TurnPhase, new_phase: Constants.TurnPhase)
## Emitted after the enemy phase; the battle controller decides what happens next
signal round_ended(turn_number: int)
## Emitted when a player unit has finished walking
signal player_moved(unit: Unit)

var current_state: Constants.ActionState = Constants.ActionState.IDLE
var current_phase: Constants.TurnPhase = Constants.TurnPhase.PLAYER
var selected_unit: Unit = null
var hovered_cell: Vector2i = Vector2i(-1, -1)
var pending_action: String = ""  # "move", "attack" or "heal"
var turn_number: int = 0
var battle_over: bool = false
## Played at the start of each phase and awaited (the YOUR TURN / ENEMY TURN banner).
## Set by the battle; takes the new phase. Clicks are ignored while it plays.
var phase_intro: Callable
var input_locked: bool = false

var _ai := EnemyAI.new()

@onready var grid_manager: GridManager = get_node("../GridManager")
@onready var action_menu: Control = get_node("../UI/ActionMenu")

func _ready() -> void:
	_connect_signals()
	_connect_menu_signals()
	_hide_action_menu()

func _connect_menu_signals() -> void:
	if not action_menu:
		return
	_menu_button("MoveButton").pressed.connect(_on_menu_move)
	_menu_button("AttackButton").pressed.connect(_on_menu_attack)
	_menu_button("ItemButton").pressed.connect(_on_menu_item)
	_menu_button("WaitButton").pressed.connect(_on_menu_wait)

func _menu_button(button_name: String) -> Button:
	return action_menu.get_node("Panel/VBoxContainer/" + button_name)

## Connect to event bus signals
func _connect_signals() -> void:
	EventBus.unit_selected.connect(_on_unit_selected)
	EventBus.unit_deselected.connect(_on_unit_deselected)
	EventBus.cell_clicked.connect(_on_cell_clicked)
	EventBus.cell_hovered.connect(_on_cell_hovered)
	EventBus.turn_started.connect(_on_turn_started)

## Change current action state
func change_state(new_state: Constants.ActionState) -> void:
	if current_state == new_state:
		return

	var old_state = current_state
	current_state = new_state
	state_changed.emit(old_state, new_state)

	if Constants.DEBUG_MODE:
		print("[CombatState] State changed: %s -> %s" % [
			Constants.ActionState.keys()[old_state],
			Constants.ActionState.keys()[new_state]
		])

	_handle_state_enter(new_state)

## Change current turn phase (always announces it, even if the phase is unchanged)
func change_phase(new_phase: Constants.TurnPhase) -> void:
	var old_phase = current_phase
	current_phase = new_phase
	phase_changed.emit(old_phase, new_phase)
	EventBus.turn_started.emit(new_phase)

	if Constants.DEBUG_MODE:
		print("[CombatState] Phase: %s (turn %d)" % [Constants.TurnPhase.keys()[new_phase], turn_number])

## Handle entering a new state
func _handle_state_enter(state: Constants.ActionState) -> void:
	match state:
		Constants.ActionState.IDLE:
			_enter_idle_state()
		Constants.ActionState.SELECTING:
			_enter_selecting_state()

## Enter IDLE state
func _enter_idle_state() -> void:
	_hide_action_menu()
	pending_action = ""

	if selected_unit:
		selected_unit.deselect()
		selected_unit = null
	EventBus.ranges_cleared.emit()

## Enter SELECTING state
func _enter_selecting_state() -> void:
	if selected_unit:
		selected_unit.select()
		_show_action_menu()

## Handle unit selection
func _on_unit_selected(unit: Node) -> void:
	if unit is Unit:
		# Deselect previous unit if any
		if selected_unit and selected_unit != unit:
			selected_unit.deselect()

		selected_unit = unit
		change_state(Constants.ActionState.SELECTING)

## Handle unit deselection
func _on_unit_deselected() -> void:
	if selected_unit and is_instance_valid(selected_unit):
		selected_unit.deselect()
	selected_unit = null
	change_state(Constants.ActionState.IDLE)

## Handle cell click based on current state
func _on_cell_clicked(cell_pos: Vector2i) -> void:
	if battle_over or input_locked or current_phase != Constants.TurnPhase.PLAYER:
		return

	match current_state:
		Constants.ActionState.IDLE:
			_handle_idle_click(cell_pos)
		Constants.ActionState.SELECTING:
			_handle_selecting_click(cell_pos)

## Handle click in IDLE state - select a unit
func _handle_idle_click(cell_pos: Vector2i) -> void:
	var unit = grid_manager.get_unit_at(cell_pos)
	if unit and unit.is_player_controlled and unit.can_act():
		EventBus.unit_selected.emit(unit)

## Handle click in SELECTING state - execute pending action or switch units
func _handle_selecting_click(cell_pos: Vector2i) -> void:
	if not selected_unit:
		return

	match pending_action:
		"move":
			if cell_pos in grid_manager.calculate_movement_range(selected_unit):
				pending_action = ""
				_initiate_movement(cell_pos)
			return
		"attack":
			if cell_pos in selected_unit.get_attack_range():
				var target = grid_manager.get_unit_at(cell_pos)
				if target and not target.is_player_controlled:
					pending_action = ""
					_initiate_attack(target)
			return
		"heal":
			if cell_pos in selected_unit.get_attack_range():
				var target = grid_manager.get_unit_at(cell_pos)
				if target and target.is_player_controlled:
					pending_action = ""
					_initiate_heal(target)
			return

	# No pending action - clicking another ready unit switches to it
	var clicked_unit = grid_manager.get_unit_at(cell_pos)
	if clicked_unit and clicked_unit != selected_unit and clicked_unit.is_player_controlled and clicked_unit.can_act():
		_hide_action_menu()
		EventBus.unit_deselected.emit()
		EventBus.unit_selected.emit(clicked_unit)

## Initiate unit movement
func _initiate_movement(destination: Vector2i) -> void:
	if not selected_unit or not selected_unit.can_move():
		return

	var path = grid_manager.find_path(selected_unit.grid_position, destination, selected_unit)
	if path.is_empty():
		return

	change_state(Constants.ActionState.MOVING)
	EventBus.ranges_cleared.emit()
	grid_manager.move_unit(selected_unit, selected_unit.grid_position, destination)
	await selected_unit.move_to(destination, path)
	player_moved.emit(selected_unit)
	if battle_over:
		change_state(Constants.ActionState.IDLE)
		return

	# After moving, return to SELECTING so the menu (with Move disabled) works again
	change_state(Constants.ActionState.SELECTING)

## Initiate attack on target
func _initiate_attack(target: Unit) -> void:
	change_state(Constants.ActionState.ATTACKING)
	EventBus.ranges_cleared.emit()
	await selected_unit.attack(target)
	_finish_unit_action()

## Elara spends Grace to heal an ally
func _initiate_heal(target: Unit) -> void:
	change_state(Constants.ActionState.ANIMATING)
	EventBus.ranges_cleared.emit()
	await selected_unit.heal_ally(target)
	_finish_unit_action()

func _finish_unit_action() -> void:
	if selected_unit and is_instance_valid(selected_unit):
		selected_unit.has_acted_this_turn = true
		selected_unit.has_moved_this_turn = true
	EventBus.unit_deselected.emit()
	_check_auto_end_turn()

## Handle cell hover
func _on_cell_hovered(cell_pos: Vector2i) -> void:
	hovered_cell = cell_pos

## Handle turn start
func _on_turn_started(phase: Constants.TurnPhase) -> void:
	current_phase = phase
	change_state(Constants.ActionState.IDLE)

## Start player turn
func start_player_turn() -> void:
	if battle_over:
		return
	turn_number += 1
	for unit in grid_manager.units.values():
		if unit.is_player_controlled:
			unit.start_turn()
	change_phase(Constants.TurnPhase.PLAYER)
	await _play_phase_intro(Constants.TurnPhase.PLAYER)

## Start enemy turn: every enemy acts in order, then the round ends
func start_enemy_turn() -> void:
	if battle_over or current_phase != Constants.TurnPhase.PLAYER:
		return
	change_phase(Constants.TurnPhase.ENEMY)

	var enemies: Array = []
	for unit in grid_manager.units.values():
		if not unit.is_player_controlled:
			unit.start_turn()
			enemies.append(unit)

	await _play_phase_intro(Constants.TurnPhase.ENEMY)
	await get_tree().create_timer(0.15).timeout
	for enemy in enemies:
		if battle_over:
			return
		if not is_instance_valid(enemy) or not enemy.stats.is_alive():
			continue
		await _ai.take_turn(enemy, grid_manager, turn_number)
		await get_tree().create_timer(0.15).timeout

	if not battle_over:
		round_ended.emit(turn_number)

func _play_phase_intro(phase: Constants.TurnPhase) -> void:
	if not phase_intro.is_valid() or battle_over:
		return
	input_locked = true
	await phase_intro.call(phase)
	input_locked = false

## Show action menu for selected unit
func _show_action_menu() -> void:
	if not action_menu or not selected_unit:
		return

	var heals: bool = selected_unit.stats.has_grace
	var move_btn := _menu_button("MoveButton")
	var attack_btn := _menu_button("AttackButton")
	var item_btn := _menu_button("ItemButton")

	move_btn.disabled = not selected_unit.can_move()
	if heals:
		attack_btn.text = "Heal (%d Grace)" % selected_unit.stats.grace_points
		attack_btn.disabled = not selected_unit.can_act() or selected_unit.stats.grace_points < Constants.GRACE_COST_HEAL
	else:
		attack_btn.text = "Attack"
		attack_btn.disabled = not selected_unit.can_act()
	var poultices := GameState.item_count("poultice")
	item_btn.text = "Poultice (%d)" % poultices if poultices > 0 else "Item"
	item_btn.disabled = poultices <= 0 or not selected_unit.can_act()

	# Position menu next to the unit, in screen coordinates
	var screen_pos: Vector2 = selected_unit.get_global_transform_with_canvas().origin
	action_menu.position = screen_pos + Vector2(Constants.GRID_CELL_SIZE + 10, 0)
	action_menu.show()

## Hide action menu
func _hide_action_menu() -> void:
	if action_menu:
		action_menu.hide()

## Handle Move button press
func _on_menu_move() -> void:
	_hide_action_menu()
	pending_action = "move"
	var movement_range = grid_manager.calculate_movement_range(selected_unit)
	grid_manager.highlight_movement_range(movement_range)
	EventBus.movement_range_displayed.emit(movement_range)

## Handle Attack (or Heal) button press
func _on_menu_attack() -> void:
	_hide_action_menu()
	var cells = selected_unit.get_attack_range()
	if selected_unit.stats.has_grace:
		pending_action = "heal"
		for cell_pos in cells:
			var cell = grid_manager.get_cell(cell_pos)
			if cell:
				cell.highlight(Constants.TILE_HIGHLIGHT_COLOR_HEAL)
	else:
		pending_action = "attack"
		grid_manager.highlight_attack_range(cells)
		EventBus.attack_range_displayed.emit(cells)

## Handle Item button press: use a poultice on the selected unit
func _on_menu_item() -> void:
	_hide_action_menu()
	if not GameState.use_item("poultice"):
		return
	selected_unit.heal(Constants.POULTICE_HEAL)
	_finish_unit_action()

## Handle Wait button press
func _on_menu_wait() -> void:
	_hide_action_menu()
	_finish_unit_action()

## Cancel a pending move/attack and reopen the menu, or deselect
func cancel() -> void:
	if current_state != Constants.ActionState.SELECTING or not selected_unit:
		return
	if pending_action != "":
		pending_action = ""
		EventBus.ranges_cleared.emit()
		_show_action_menu()
	else:
		EventBus.unit_deselected.emit()

## End the player phase automatically once every player unit has acted
func _check_auto_end_turn() -> void:
	if battle_over or current_phase != Constants.TurnPhase.PLAYER:
		return

	for unit in grid_manager.units.values():
		if unit.is_player_controlled and unit.can_act():
			return

	start_enemy_turn()
