class_name EnemyAI
extends RefCounted

## How enemies decide. Each turn an enemy considers every cell it could stand on
## (where it is, or anywhere it can walk) and every party member it could strike from
## there, and asks CombatMath how that fight would go. It picks the best by:
##   + the damage it expects to deal
##   + a large bonus for the chance of bringing that unit down
##   - the damage it expects to take back (weighted lower: these are the dead and desperate)
##   + a little for cover (forest), and for not walking further than it needs to
## If it can't reach anyone, it walks the shortest real path (around walls and water)
## toward the nearest party member, preferring cover on the way.
## Units with a "wake_turn" meta value do nothing until that turn.

const KILL_BONUS := 30.0
const TAKEN_WEIGHT := 0.6
const COVER_WEIGHT := 1.5

func take_turn(unit: Unit, gm: GridManager, turn: int) -> void:
	if turn < int(unit.get_meta("wake_turn", 1)):
		return
	var targets := _living_players(gm)
	if targets.is_empty():
		return

	var stands: Array = [unit.grid_position]
	if unit.can_move():
		stands.append_array(gm.calculate_movement_range(unit))

	var best := {"score": -INF}
	for cell in stands:
		for t in targets:
			if not CombatMath.in_range(unit, cell, t.grid_position):
				continue
			var score := _score_attack(unit, t, cell, gm)
			if score > best.score:
				best = {"score": score, "cell": cell, "target": t}

	if best.has("target"):
		await _walk(unit, best.cell, gm)
		var target: Unit = best.target
		if is_instance_valid(target) and target.stats.is_alive():
			await unit.attack(target)
		return

	if unit.can_move():
		await _walk(unit, _approach_cell(unit, stands, targets, gm), gm)

func _score_attack(unit: Unit, target: Unit, cell: Vector2i, gm: GridManager) -> float:
	var f := CombatMath.forecast(unit, target, gm, cell)
	var e := CombatMath.expected(target, f)
	var cover := CombatMath.terrain_bonus(gm, cell)
	var score: float = e.dealt + KILL_BONUS * CombatMath.kill_chance(target, f) - TAKEN_WEIGHT * e.taken
	score += COVER_WEIGHT * (cover.def + cover.avoid / 10.0)
	# Don't walk further than needed: a tie goes to the shorter walk
	score -= 0.01 * CombatMath.distance(unit.grid_position, cell)
	return score

## Out of reach of everyone: the cell, of those it can walk to, closest to any
## party member by real walking cost
func _approach_cell(unit: Unit, stands: Array, targets: Array, gm: GridManager) -> Vector2i:
	var dist := _distance_field(targets, gm)
	var best_cell: Vector2i = unit.grid_position
	var best_score := INF
	for cell in stands:
		if not dist.has(cell):
			continue
		var cover := CombatMath.terrain_bonus(gm, cell)
		var score: float = dist[cell] - 0.3 * (cover.def + cover.avoid / 10.0)
		if score < best_score:
			best_score = score
			best_cell = cell
	return best_cell

## Walking cost from every cell to the nearest party member, through terrain only
## (units are ignored, so a crowd ahead doesn't hide the way)
func _distance_field(targets: Array, gm: GridManager) -> Dictionary:
	var dist := {}
	var frontier: Array = []
	for t in targets:
		dist[t.grid_position] = 0
		frontier.append(t.grid_position)
	while not frontier.is_empty():
		# Small maps: picking the cheapest by scan is plenty fast
		var i_best := 0
		for i in frontier.size():
			if dist[frontier[i]] < dist[frontier[i_best]]:
				i_best = i
		var cur: Vector2i = frontier[i_best]
		frontier.remove_at(i_best)
		for n in gm.get_adjacent_positions(cur):
			var c := gm.get_cell(n)
			if c == null or c.movement_cost >= Constants.MOVEMENT_COST_IMPASSABLE:
				continue
			var nd: int = dist[cur] + c.movement_cost
			if not dist.has(n) or nd < dist[n]:
				dist[n] = nd
				frontier.append(n)
	return dist

func _walk(unit: Unit, cell: Vector2i, gm: GridManager) -> void:
	if cell == unit.grid_position:
		return
	var path := gm.find_path(unit.grid_position, cell, unit)
	gm.move_unit(unit, unit.grid_position, cell)
	await unit.move_to(cell, path)

func _living_players(gm: GridManager) -> Array:
	var result: Array = []
	for u in gm.units.values():
		if u.is_player_controlled and u.stats.is_alive():
			result.append(u)
	return result
