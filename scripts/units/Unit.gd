extends Node2D
class_name Unit

## Base class for all units (player party members and enemies)
## Handles position on grid, stats, and combat actions

signal moved(from_pos: Vector2i, to_pos: Vector2i)
signal attacked(target: Unit)
signal damaged(amount: int)
signal died()
signal action_completed()

@export var stats: UnitStats
@export var is_player_controlled: bool = true
@export var sprite_texture: Texture2D
## A CharacterArt kind; when set, the sprite is an animated character sheet
var sprite_kind: String = ""
var anim: CharAnimator

var grid_position: Vector2i = Vector2i.ZERO
var has_acted_this_turn: bool = false
var has_moved_this_turn: bool = false
var is_selected: bool = false

const PARTY_COLOR := Color(0.36, 0.72, 1.0)
const ENEMY_COLOR := Color(1.0, 0.3, 0.24)

@onready var sprite: Sprite2D = $Sprite2D
@onready var health_bar: ProgressBar = $HealthBar
@onready var animation_player: AnimationPlayer = $AnimationPlayer

func _ready() -> void:
	_initialize_visuals()
	_connect_signals()
	update_health_bar()

## Initialize visual components
func _initialize_visuals() -> void:
	if sprite and sprite_kind != "" and CharacterArt.has_kind(sprite_kind):
		# Feet near the bottom of the cell, drawn at 2x so pixels stay square
		sprite.position = Vector2(Constants.GRID_CELL_SIZE / 2.0, Constants.GRID_CELL_SIZE - 7.0)
		# Face the camera at rest, like classic tactics map sprites; turn to walk
		anim = CharAnimator.attach(sprite, sprite_kind, "down", 2.0)
		anim.rest_facing = "down"
	elif sprite and sprite_texture:
		sprite.texture = sprite_texture
	if health_bar:
		health_bar.max_value = stats.max_hp
		health_bar.value = stats.current_hp
		var back := StyleBoxFlat.new()
		back.bg_color = Color(0.05, 0.04, 0.05)
		back.border_color = Color(0.05, 0.04, 0.05)
		back.set_border_width_all(1)
		health_bar.add_theme_stylebox_override("background", back)
		var fill := StyleBoxFlat.new()
		fill.bg_color = team_color()
		fill.border_color = Color(0.05, 0.04, 0.05)
		fill.set_border_width_all(1)
		health_bar.add_theme_stylebox_override("fill", fill)

	# Night battles darken everything; these stay bright
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var ring := Node2D.new()
	ring.material = unlit
	ring.draw.connect(_draw_team_ring.bind(ring))
	add_child(ring)
	move_child(ring, 0)
	if health_bar:
		health_bar.material = unlit

func team_color() -> Color:
	return PARTY_COLOR if is_player_controlled else ENEMY_COLOR

## A ring on the ground says whose side a unit is on: blue for the party, red for enemies
func _draw_team_ring(ring: Node2D) -> void:
	var center := Vector2(Constants.GRID_CELL_SIZE / 2.0, Constants.GRID_CELL_SIZE - 10.0)
	ring.draw_set_transform(center, 0.0, Vector2(1.0, 0.42))
	ring.draw_circle(Vector2.ZERO, 25.0, Color(team_color(), 0.4))
	ring.draw_arc(Vector2.ZERO, 25.0, 0.0, TAU, 40, Color(0.04, 0.03, 0.04, 0.85), 7.0)
	ring.draw_arc(Vector2.ZERO, 25.0, 0.0, TAU, 40, team_color(), 4.0)
	ring.draw_set_transform(Vector2.ZERO)

## Connect to event bus signals
func _connect_signals() -> void:
	died.connect(_on_died)

## Set unit's position on the grid
func set_grid_position(new_pos: Vector2i, update_visual: bool = true) -> void:
	var old_pos = grid_position
	grid_position = new_pos

	# Only update visual position if requested (for instant placement)
	if update_visual:
		position = Vector2(new_pos.x * Constants.GRID_CELL_SIZE, new_pos.y * Constants.GRID_CELL_SIZE)

	if old_pos != new_pos:
		moved.emit(old_pos, new_pos)
		EventBus.unit_moved.emit(self, old_pos, new_pos)

## Get cells within movement range using BFS
func get_movement_range() -> Array[Vector2i]:
	# This will be calculated by GridManager using pathfinding
	var cells: Array[Vector2i] = []
	return cells

## Get cells within attack range from current position
func get_attack_range() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var range_val = stats.attack_range

	# Get all cells within Manhattan distance
	for x in range(-range_val, range_val + 1):
		for y in range(-range_val, range_val + 1):
			if abs(x) + abs(y) <= range_val and (x != 0 or y != 0):
				cells.append(grid_position + Vector2i(x, y))

	return cells

## Move unit to target position with animation.
## If a path is given, the unit walks it step by step instead of sliding straight there.
func move_to(target_pos: Vector2i, path: Array = []) -> void:
	has_moved_this_turn = true

	# GridManager already set our grid_position, just animate the visual
	var steps: Array = path.slice(1) if path.size() > 1 else [target_pos]
	# A walking 3D figure sets its own pace (BattleView3D); others glide quickly
	var step_secs: float = get_meta("step_seconds", 0.09 if steps.size() > 1 else 0.3)
	var tween = create_tween()
	for step in steps:
		var world_pos = Vector2(step.x * Constants.GRID_CELL_SIZE, step.y * Constants.GRID_CELL_SIZE)
		tween.tween_property(self, "position", world_pos, step_secs)
	await tween.finished

	action_completed.emit()

## Attack `target`: a whole exchange (strike, strike back, second strikes) as
## CombatMath.forecast lays it out, rolled up front by CombatMath.resolve. With battle
## scenes on, the battle shows it close up (play_clash) and the map just catches up;
## otherwise it plays out here on the grid.
func attack(target: Unit) -> void:
	if not target or not target.stats.is_alive():
		return
	var gm := get_parent() as GridManager
	var f := CombatMath.forecast(self, target, gm)
	var events := CombatMath.resolve(self, target, f)
	var scene := get_tree().current_scene
	if GameState.battle_scenes and scene and scene.has_method("play_clash"):
		await scene.play_clash(self, target, f, events)
		for e in events:
			if e.hit:
				var victim: Unit = target if e.side == "atk" else self
				var striker: Unit = self if e.side == "atk" else target
				EventBus.unit_attacked.emit(striker, victim, e.damage)
				victim.take_damage(e.damage, e.crit, false)
	else:
		for e in events:
			if e.side == "atk":
				await strike(target, e)
			else:
				await target.strike(self, e)
			await get_tree().create_timer(0.12).timeout

	has_acted_this_turn = true
	action_completed.emit()

## One blow at `target` on the map, as rolled in `e` (a CombatMath.resolve event)
func strike(target: Unit, e: Dictionary) -> void:
	var original_pos = position
	var direction = (target.position - position).normalized()
	var lunge := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	lunge.tween_property(self, "position", position + direction * (Constants.GRID_CELL_SIZE * 0.4), 0.15)
	await lunge.finished

	if not e.hit:
		target._show_damage_text("MISS", Color.GRAY)
	else:
		target.take_damage(e.damage, e.crit)
		attacked.emit(target)
		EventBus.unit_attacked.emit(self, target, e.damage)

	var back := create_tween().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	back.tween_property(self, "position", original_pos, 0.15)
	await back.finished

## Take damage from a blow that landed (hit and crit were rolled by CombatMath.resolve).
## effects: false after a clash scene, which already showed the blow.
func take_damage(amount: int, crit: bool = false, effects: bool = true) -> void:
	if has_meta("cannot_fall"):
		amount = min(amount, stats.current_hp - 1)
	var died_from_damage = stats.take_damage(amount)
	damaged.emit(amount)
	EventBus.unit_damaged.emit(self, amount, stats.current_hp)
	update_health_bar()

	if effects:
		_play_hit_effect()
		if crit:
			_show_damage_text("CRITICAL %d" % amount, Color(1.0, 0.8, 0.25))
		else:
			_show_damage_text(str(amount), Color.RED)

	if died_from_damage:
		die()

## Heal this unit
func heal(amount: int) -> void:
	var actual_healed = stats.heal(amount)
	EventBus.unit_healed.emit(self, actual_healed)
	update_health_bar()
	_show_damage_text("+%d" % actual_healed, Color(0.4, 1.0, 0.5))
	if sprite:
		sprite.modulate = Color(1.4, 1.6, 1.2)
		create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.5)

## Spend Grace to heal an ally (Elara)
func heal_ally(target: Unit) -> void:
	if stats.grace_points < Constants.GRACE_COST_HEAL:
		return
	var amount := Constants.GRACE_HEAL_BASE + stats.faith
	var scene := get_tree().current_scene
	if GameState.battle_scenes and scene and scene.has_method("play_heal"):
		# The close-up shows the Grace being spent, so spend it after
		var restored: int = min(amount, target.stats.max_hp - target.stats.current_hp)
		await scene.play_heal(self, target, restored)
		stats.use_grace(Constants.GRACE_COST_HEAL)
	else:
		stats.use_grace(Constants.GRACE_COST_HEAL)
		if sprite:
			var glow = create_tween()
			glow.tween_property(sprite, "modulate", Color(1.8, 1.6, 0.9), 0.25)
			glow.tween_property(sprite, "modulate", Color.WHITE, 0.25)
			await glow.finished
	target.heal(amount)
	EventBus.grace_used.emit("heal", Constants.GRACE_COST_HEAL)
	has_acted_this_turn = true
	has_moved_this_turn = true

## Kill this unit
func die() -> void:
	print("[Unit] %s is dying at position %s" % [stats.unit_name, grid_position])

	# Remove selection visual if selected
	deselect()

	died.emit()
	EventBus.unit_died.emit(self)

	# Remove from grid tracking immediately (before animation)
	# This prevents dead units from blocking cells
	var grid_manager = get_parent()
	if grid_manager and grid_manager.has_method("remove_unit"):
		grid_manager.remove_unit(self)

	# Death animation: fade out and shrink
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "modulate:a", 0.0, 0.5)
	tween.tween_property(self, "scale", Vector2(0.5, 0.5), 0.5)
	tween.set_ease(Tween.EASE_IN)
	tween.set_trans(Tween.TRANS_BACK)

	await tween.finished
	queue_free()

## Reset turn state
func start_turn() -> void:
	has_acted_this_turn = false
	has_moved_this_turn = false

	if Constants.DEBUG_MODE:
		print("[Unit] %s turn reset - can_act: true, can_move: true" % stats.unit_name)

	# Restore some grace points at turn start for Elara
	if stats.has_grace:
		stats.restore_grace(1)

## Check if unit can still act
func can_act() -> bool:
	return not has_acted_this_turn and stats.is_alive()

## Check if unit can still move
func can_move() -> bool:
	return not has_moved_this_turn and stats.is_alive()

## Update health bar visual
func update_health_bar() -> void:
	if health_bar:
		health_bar.value = stats.current_hp

## Visual feedback for selection
func select() -> void:
	if is_selected:
		return
	is_selected = true

	# Create selection ring
	var selection_ring = ColorRect.new()
	selection_ring.name = "SelectionRing"
	selection_ring.size = Vector2(Constants.GRID_CELL_SIZE + 8, Constants.GRID_CELL_SIZE + 8)
	selection_ring.position = Vector2(-4, -4)
	selection_ring.color = Color(1.0, 1.0, 0.5, 0.6)
	selection_ring.z_index = -1
	add_child(selection_ring)

	# Pulsing animation (bound to the ring so it stops when the ring is freed)
	var tween = selection_ring.create_tween()
	tween.set_loops()
	tween.tween_property(selection_ring, "modulate:a", 0.3, 0.5)
	tween.tween_property(selection_ring, "modulate:a", 0.8, 0.5)

	# Brighten sprite
	if sprite:
		sprite.modulate = Color(1.3, 1.3, 1.3)

## Remove selection visual
func deselect() -> void:
	is_selected = false

	# Remove selection ring
	var ring = get_node_or_null("SelectionRing")
	if ring:
		ring.queue_free()

	# Reset sprite color
	if sprite:
		sprite.modulate = Color.WHITE

## Handle unit death
func _on_died() -> void:
	if Constants.DEBUG_MODE:
		print("[Unit] %s has died." % stats.unit_name)

## Play hit flash and shake effect
func _play_hit_effect() -> void:
	if not sprite:
		return

	# Store original position and color
	var original_pos = sprite.position
	var original_color = sprite.modulate

	# Flash red
	sprite.modulate = Color(2.0, 0.5, 0.5)

	# Shake effect
	var tween = create_tween()
	tween.set_parallel(true)

	# Shake animation (quick left-right)
	tween.tween_property(sprite, "position", original_pos + Vector2(3, 0), 0.05)
	tween.chain().tween_property(sprite, "position", original_pos + Vector2(-3, 0), 0.05)
	tween.chain().tween_property(sprite, "position", original_pos, 0.05)

	# Fade back to normal color
	tween.tween_property(sprite, "modulate", original_color, 0.2)

## Show floating damage text
func _show_damage_text(text: String, color: Color) -> void:
	# Create label for damage number
	var damage_label = Label.new()
	damage_label.text = text
	damage_label.modulate = color
	damage_label.position = Vector2(Constants.GRID_CELL_SIZE / 2, Constants.GRID_CELL_SIZE / 4)

	# Make text larger and bold
	damage_label.add_theme_font_size_override("font_size", 20)

	add_child(damage_label)

	# Float upward and fade out
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(damage_label, "position", damage_label.position + Vector2(0, -40), 1.0)
	tween.tween_property(damage_label, "modulate:a", 0.0, 1.0)

	await tween.finished
	damage_label.queue_free()
