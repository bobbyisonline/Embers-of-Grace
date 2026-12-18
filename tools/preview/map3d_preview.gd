extends Node

## Opens the Chapter 1 battles with their 3D map (BattleView3D) and saves screenshots:
## the map as it opens, a party member selected, and every enemy's reach shown.
## Also checks that the mouse finds the right cell. Run:
##   Godot --path . res://tools/preview/Map3DPreview.tscn -- --out=C:/some/folder

const BATTLES := ["ditch_road", "nightfall", "river_road", "bridge"]

var _out := "user://map3d_preview"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	await get_tree().process_frame
	for id in BATTLES:
		await _battle(id)
	get_tree().quit()

func _battle(id: String) -> void:
	GameState.current_battle_id = id
	var battle: Node = load(GameState.BATTLE_SCENE).instantiate()
	get_tree().root.add_child(battle)
	get_tree().current_scene = battle
	battle.config.erase("intro")
	await get_tree().create_timer(3.5).timeout
	_shot(id, "open")

	# Picking: every cell's centre should come back as that cell
	var view: BattleView3D = battle.view_3d
	var wrong := 0
	for pos in battle.grid_manager.grid:
		if battle.grid_manager.get_unit_at(pos):
			continue
		var at := view.screen_of(Vector3(pos.x + 0.5, 0, pos.y + 0.5))
		if view.cell_at(at) != pos:
			wrong += 1
	print("[map3d_preview] %s: %d cells, %d picked wrong" % [id, battle.grid_manager.grid.size(), wrong])

	# Click the hero the way a player would: a real mouse click at its body on screen
	var hero: Unit = battle.player_units[0]
	var at := view.screen_of(view._mirrors[hero].global_position + Vector3(0, 0.4, 0))
	_click(at)
	await get_tree().create_timer(0.3).timeout
	print("[map3d_preview] %s: clicked at %s (cell %s, hero on %s), selected: %s, locked: %s, state: %s" % [id, at,
		view.cell_at(at), hero.grid_position, battle.combat_state.selected_unit, battle.combat_state.input_locked, battle.combat_state.current_state])
	await get_tree().create_timer(0.3).timeout
	_shot(id, "selected")
	# Move: press the button, then click the furthest cell it can reach
	battle.get_node("UI/ActionMenu/Panel/VBoxContainer/MoveButton").emit_signal("pressed")
	await get_tree().create_timer(0.3).timeout
	var reach: Array = battle.grid_manager.calculate_movement_range(hero)
	reach.sort_custom(func(a, b): return (a - hero.grid_position).length() > (b - hero.grid_position).length())
	var dest: Vector2i = reach[0]
	_shot(id, "move_range")
	_click(view.screen_of(Vector3(dest.x + 0.5, 0, dest.y + 0.5)))
	await get_tree().create_timer(0.25).timeout
	_shot(id, "walking")
	await get_tree().create_timer(1.0).timeout
	print("[map3d_preview] %s: moved to %s (wanted %s)" % [id, hero.grid_position, dest])
	_shot(id, "moved")
	battle.combat_state.cancel()
	await get_tree().create_timer(0.2).timeout
	battle.combat_state.cancel()
	await get_tree().create_timer(0.2).timeout
	battle.show_danger = true
	battle._refresh_overlays()
	await get_tree().create_timer(0.4).timeout
	_shot(id, "danger")
	battle.queue_free()
	await get_tree().process_frame

func _click(at: Vector2) -> void:
	# Events arrive in window pixels; the game's canvas may be scaled up to fit the window
	at = get_viewport().get_screen_transform() * at
	var move := InputEventMouseMotion.new()
	move.position = at
	Input.parse_input_event(move)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		Input.parse_input_event(e)

func _shot(id: String, what: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_out, id, what])
