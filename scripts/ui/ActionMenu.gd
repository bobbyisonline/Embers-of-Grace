extends Control
class_name ActionMenu

## Action menu that appears when selecting a unit
## Shows available actions: Move, Attack, Item, Wait

signal action_selected(action: String)

@onready var menu_container: VBoxContainer = $Panel/VBoxContainer
@onready var move_button: Button = $Panel/VBoxContainer/MoveButton
@onready var attack_button: Button = $Panel/VBoxContainer/AttackButton
@onready var item_button: Button = $Panel/VBoxContainer/ItemButton
@onready var wait_button: Button = $Panel/VBoxContainer/WaitButton

var current_unit: Unit = null

func _ready() -> void:
	hide()

	# Connect buttons
	move_button.pressed.connect(_on_move_pressed)
	attack_button.pressed.connect(_on_attack_pressed)
	item_button.pressed.connect(_on_item_pressed)
	wait_button.pressed.connect(_on_wait_pressed)

## Show menu for a specific unit
func show_for_unit(unit: Unit) -> void:
	current_unit = unit

	# Enable/disable buttons based on what unit can do
	move_button.disabled = not unit.can_move()
	attack_button.disabled = not unit.can_act()
	item_button.disabled = true  # Not implemented yet
	wait_button.disabled = false  # Can always wait

	# Position menu near unit
	position = unit.position + Vector2(Constants.GRID_CELL_SIZE + 10, 0)

	show()

## Hide menu
func hide_menu() -> void:
	current_unit = null
	hide()

func _on_move_pressed() -> void:
	action_selected.emit("move")
	hide_menu()

func _on_attack_pressed() -> void:
	action_selected.emit("attack")
	hide_menu()

func _on_item_pressed() -> void:
	action_selected.emit("item")
	hide_menu()

func _on_wait_pressed() -> void:
	action_selected.emit("wait")
	hide_menu()
