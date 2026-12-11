class_name EnemyAI
extends RefCounted

## Simple enemy behavior: walk toward the nearest player unit and attack it.
## Prefers cells from which it can attack this turn, and the weakest target in reach.
## Units with a "wake_turn" meta value do nothing until that turn.

func take_turn(unit: Unit, gm: GridManager, turn: int) -> void:
	if turn < int(unit.get_meta("wake_turn", 1)):
		return

	var targets := _living_players(gm)
	if targets.is_empty():
		return

	var target := _best_target_from(unit, unit.grid_position, targets)
	if target == null and unit.can_move():
		var best_cell := unit.grid_position
		var best_score := _score_cell(unit, unit.grid_position, targets)
		for cell in gm.calculate_movement_range(unit):
			var score := _score_cell(unit, cell, targets)
			if score < best_score:
				best_score = score
				best_cell = cell
		if best_cell != unit.grid_position:
			var path := gm.find_path(unit.grid_position, best_cell, unit)
			gm.move_unit(unit, unit.grid_position, best_cell)
			await unit.move_to(best_cell, path)
		target = _best_target_from(unit, unit.grid_position, targets)

	if target and is_instance_valid(target) and target.stats.is_alive():
		await unit.attack(target)

func _living_players(gm: GridManager) -> Array:
	var result: Array = []
	for u in gm.units.values():
		if u.is_player_controlled and u.stats.is_alive():
			result.append(u)
	return result

func _distance(a: Vector2i, b: Vector2i) -> int:
	return abs(a.x - b.x) + abs(a.y - b.y)

## The weakest target this unit could attack from `cell`, or null
func _best_target_from(unit: Unit, cell: Vector2i, targets: Array) -> Unit:
	var best: Unit = null
	for t in targets:
		var d := _distance(cell, t.grid_position)
		if d >= 1 and d <= unit.stats.attack_range:
			if best == null or t.stats.current_hp < best.stats.current_hp:
				best = t
	return best

## Lower is better: attack positions win, otherwise get as close as possible
func _score_cell(unit: Unit, cell: Vector2i, targets: Array) -> float:
	var best := INF
	for t in targets:
		var d := _distance(cell, t.grid_position)
		var score: float
		if d >= 1 and d <= unit.stats.attack_range:
			score = -100.0 + t.stats.current_hp
		else:
			score = d
		best = min(best, score)
	return best
