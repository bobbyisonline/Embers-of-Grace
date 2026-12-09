extends Node2D
class_name GridManager

## Manages the tactical grid system for combat
## Handles cell creation, pathfinding, range calculation, and unit positioning

signal grid_initialized()

@export var grid_width: int = Constants.GRID_WIDTH
@export var grid_height: int = Constants.GRID_HEIGHT
@export var cell_scene: PackedScene

var grid: Dictionary = {}  # Vector2i -> GridCell
var units: Dictionary = {}  # Vector2i -> Unit

func _ready() -> void:
	_create_grid()
	_connect_signals()

## Create the grid cells
func _create_grid() -> void:
	print("[GridManager] Creating grid: %dx%d" % [grid_width, grid_height])
	for x in range(grid_width):
		for y in range(grid_height):
			var cell_pos = Vector2i(x, y)
			var cell = _create_cell(cell_pos)
			grid[cell_pos] = cell
			add_child(cell)

	grid_initialized.emit()
	print("[GridManager] Grid created with %d cells" % grid.size())
	if Constants.DEBUG_MODE:
		print("[GridManager] Grid initialized: %dx%d" % [grid_width, grid_height])

## Rebuild the grid at a new size, with terrain from ASCII rows
## (same characters as exploration maps: see TileArt.LEGEND)
func setup(width: int, height: int, terrain_rows: Array = []) -> void:
	for cell in grid.values():
		remove_child(cell)
		cell.free()
	grid.clear()
	units.clear()
	grid_width = width
	grid_height = height
	_create_grid()
	var painted := not terrain_rows.is_empty()
	for y in range(min(height, terrain_rows.size())):
		var row: String = terrain_rows[y]
		for x in range(min(width, row.length())):
			_paint_cell(get_cell(Vector2i(x, y)), row[x], painted)
	if painted:
		_paint_map(terrain_rows)

var _map_art: Node2D

## The battlefield drawn with the same art as exploration, at 4x so each map
## pixel stays square on the 64px grid; the grid itself is faint lines over it
func _paint_map(terrain_rows: Array) -> void:
	if _map_art:
		_map_art.queue_free()
	_map_art = Node2D.new()
	_map_art.z_index = -5
	add_child(_map_art)
	move_child(_map_art, 0)
	var scale_px := Constants.GRID_CELL_SIZE / float(WorldArt.TILE)
	var art := WorldArt.flatten(WorldArt.build(terrain_rows))
	var map_sprite := Sprite2D.new()
	map_sprite.texture = ImageTexture.create_from_image(art)
	map_sprite.centered = false
	map_sprite.scale = Vector2(scale_px, scale_px)
	map_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_map_art.add_child(map_sprite)
	var line_color := Color(0.02, 0.02, 0.04, 0.22)
	var size := Vector2(grid_width, grid_height) * Constants.GRID_CELL_SIZE
	for x in range(grid_width + 1):
		var l := ColorRect.new()
		l.color = line_color
		l.position = Vector2(x * Constants.GRID_CELL_SIZE - 1, 0)
		l.size = Vector2(2, size.y)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_map_art.add_child(l)
	for y in range(grid_height + 1):
		var l := ColorRect.new()
		l.color = line_color
		l.position = Vector2(0, y * Constants.GRID_CELL_SIZE - 1)
		l.size = Vector2(size.x, 2)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_map_art.add_child(l)

const TERRAIN_COLORS := {
	".": Color(0.42, 0.5, 0.3), ",": Color(0.52, 0.5, 0.32),
	"=": Color(0.5, 0.4, 0.28), "_": Color(0.55, 0.45, 0.3),
	"T": Color(0.22, 0.36, 0.2), "~": Color(0.2, 0.3, 0.45),
	"s": Color(0.45, 0.44, 0.45), "f": Color(0.45, 0.33, 0.2),
}

## Set a cell's terrain and color from a map character
func _paint_cell(cell: GridCell, ch: String, art_backdrop: bool = false) -> void:
	if not cell:
		return
	var terrain := Constants.TerrainType.PLAINS
	match ch:
		"=", "_":
			terrain = Constants.TerrainType.ROAD
		"T":
			terrain = Constants.TerrainType.FOREST
		"~":
			terrain = Constants.TerrainType.WATER
		".", ",", "s", "f":
			terrain = Constants.TerrainType.PLAINS
		_:
			terrain = Constants.TerrainType.WALL
	cell.set_terrain(terrain)

	var bg: ColorRect = cell.get_node_or_null("Background")
	if not bg:
		return
	if art_backdrop:
		# The painted map shows through; the cell keeps only its highlight
		bg.color = Color(0, 0, 0, 0)
		var border: ColorRect = cell.get_node_or_null("Border")
		if border:
			border.visible = false
		return
	var base: Color = TERRAIN_COLORS.get(ch, Color(0.3, 0.28, 0.26))
	# Slight checker variation so the grid reads clearly
	if (cell.grid_position.x + cell.grid_position.y) % 2 == 0:
		base = base.lightened(0.04)
	bg.color = base

	match ch:
		"T":
			_add_decor(cell, Rect2(10, 6, 44, 40), Color(0.14, 0.26, 0.13))
			_add_decor(cell, Rect2(28, 44, 8, 14), Color(0.3, 0.2, 0.12))
		"R", "r":
			bg.color = Color(0.5, 0.39, 0.22) if ch == "R" else Color(0.3, 0.32, 0.38)
			for i in range(0, 60, 10):
				_add_decor(cell, Rect2(1, 1 + i, 62, 2), bg.color.darkened(0.25))
		"#", "S", "w":
			bg.color = Color(0.68, 0.62, 0.5) if ch == "#" else Color(0.42, 0.4, 0.4)
			_add_decor(cell, Rect2(1, 30, 62, 4), Color(0.3, 0.2, 0.12))
		"D", "X", "V":
			bg.color = Color(0.68, 0.62, 0.5)
			_add_decor(cell, Rect2(16, 10, 32, 53), Color(0.32, 0.2, 0.11))
			if ch == "X":
				_add_decor(cell, Rect2(29, 16, 6, 36), Color(0.7, 0.08, 0.06))
				_add_decor(cell, Rect2(18, 28, 28, 6), Color(0.7, 0.08, 0.06))
		"W":
			_add_decor(cell, Rect2(8, 8, 48, 48), Color(0.5, 0.48, 0.45))
			_add_decor(cell, Rect2(18, 18, 28, 28), Color(0.06, 0.07, 0.1))
		"g":
			_add_decor(cell, Rect2(10, 30, 44, 24), Color(0.34, 0.25, 0.17))
			_add_decor(cell, Rect2(29, 6, 6, 30), Color(0.5, 0.4, 0.3))
			_add_decor(cell, Rect2(20, 14, 24, 6), Color(0.5, 0.4, 0.3))
		"C", "b":
			_add_decor(cell, Rect2(6, 16, 52, 32), Color(0.45, 0.32, 0.18))

func _add_decor(cell: GridCell, rect: Rect2, color: Color) -> void:
	var r := ColorRect.new()
	r.position = rect.position
	r.size = rect.size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(r)
	# Keep decorations under the highlight overlay
	cell.move_child(r, 1)

## Create a single grid cell
func _create_cell(cell_pos: Vector2i) -> GridCell:
	var cell: GridCell
	if cell_scene:
		cell = cell_scene.instantiate()
	else:
		cell = GridCell.new()
		_setup_default_cell_visuals(cell)

	cell.initialize(cell_pos)
	return cell

## Setup default visuals for cells when no scene is provided
func _setup_default_cell_visuals(cell: GridCell) -> void:
	# Create background ColorRect (more reliable than sprite)
	var background = ColorRect.new()
	background.name = "Background"
	background.size = Vector2(Constants.GRID_CELL_SIZE - 2, Constants.GRID_CELL_SIZE - 2)
	background.position = Vector2(1, 1)
	background.color = Color(0.8, 0.75, 0.6)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Don't block input!
	cell.add_child(background)

	# Create border
	var border = ColorRect.new()
	border.name = "Border"
	border.size = Vector2(Constants.GRID_CELL_SIZE, Constants.GRID_CELL_SIZE)
	border.color = Color(0.3, 0.3, 0.3)
	border.z_index = -1
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Don't block input!
	cell.add_child(border)

	# Create sprite node for compatibility
	var sprite = Sprite2D.new()
	sprite.name = "Sprite2D"
	sprite.visible = false
	cell.add_child(sprite)

	# Create highlight rect
	var highlight = ColorRect.new()
	highlight.name = "Highlight"
	highlight.size = Vector2(Constants.GRID_CELL_SIZE, Constants.GRID_CELL_SIZE)
	highlight.color = Color.TRANSPARENT
	highlight.visible = false
	highlight.z_index = 1
	highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE  # Don't block input!
	cell.add_child(highlight)

	# Add input detection
	var area = Area2D.new()
	area.name = "InputArea"
	area.input_pickable = true
	area.monitorable = false
	area.monitoring = false

	var collision = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = Vector2(Constants.GRID_CELL_SIZE, Constants.GRID_CELL_SIZE)
	collision.shape = shape
	collision.position = Vector2(Constants.GRID_CELL_SIZE / 2, Constants.GRID_CELL_SIZE / 2)
	area.add_child(collision)
	cell.add_child(area)

	area.input_event.connect(cell._on_input_event)
	area.mouse_entered.connect(cell._on_mouse_entered)

## Connect to event bus signals
func _connect_signals() -> void:
	EventBus.cell_clicked.connect(_on_cell_clicked)
	EventBus.ranges_cleared.connect(clear_all_highlights)

## Get cell at grid position
func get_cell(pos: Vector2i) -> GridCell:
	return grid.get(pos)

## Check if position is valid on grid
func is_valid_position(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < grid_width and pos.y >= 0 and pos.y < grid_height

## Place unit on grid
func place_unit(unit: Unit, pos: Vector2i) -> bool:
	if not is_valid_position(pos) or units.has(pos):
		return false

	units[pos] = unit
	unit.set_grid_position(pos)

	var cell = get_cell(pos)
	if cell:
		cell.set_occupant(unit)

	return true

## Move unit from one position to another
func move_unit(unit: Unit, from_pos: Vector2i, to_pos: Vector2i) -> bool:
	if not is_valid_position(to_pos) or units.has(to_pos):
		return false

	# Clear old position
	units.erase(from_pos)
	var old_cell = get_cell(from_pos)
	if old_cell:
		old_cell.clear_occupant()

	# Set new position (don't update visual - let animation handle it)
	units[to_pos] = unit
	unit.set_grid_position(to_pos, false)

	var new_cell = get_cell(to_pos)
	if new_cell:
		new_cell.set_occupant(unit)

	return true

## Get unit at position
func get_unit_at(pos: Vector2i) -> Unit:
	return units.get(pos)

## Remove unit from grid
func remove_unit(unit: Unit) -> void:
	var pos = unit.grid_position
	print("[GridManager] Removing unit %s from position %s" % [unit.stats.unit_name, pos])
	units.erase(pos)

	var cell = get_cell(pos)
	if cell:
		cell.clear_occupant()

	print("[GridManager] Cell %s is now %s" % [pos, "occupied" if get_unit_at(pos) else "empty"])

## Calculate movement range for unit using BFS
func calculate_movement_range(unit: Unit) -> Array[Vector2i]:
	var reachable_cells: Array[Vector2i] = []
	var start_pos = unit.grid_position
	var max_range = unit.stats.movement_range

	# BFS with movement cost tracking
	var queue: Array = [[start_pos, 0]]  # [position, cost_spent]
	var visited: Dictionary = {start_pos: 0}

	while not queue.is_empty():
		var current = queue.pop_front()
		var current_pos: Vector2i = current[0]
		var current_cost: int = current[1]

		if current_pos != start_pos:
			reachable_cells.append(current_pos)

		# Check all adjacent cells
		var neighbors = get_adjacent_positions(current_pos)
		for neighbor_pos in neighbors:
			var cell = get_cell(neighbor_pos)
			if not cell or not cell.is_passable():
				continue

			# Check terrain traversal permissions
			if not can_unit_traverse_terrain(unit, cell.terrain_type):
				continue

			var move_cost = current_cost + cell.movement_cost

			if move_cost <= max_range:
				if not visited.has(neighbor_pos) or visited[neighbor_pos] > move_cost:
					visited[neighbor_pos] = move_cost
					queue.append([neighbor_pos, move_cost])

	return reachable_cells

## Check if unit can traverse specific terrain
func can_unit_traverse_terrain(unit: Unit, terrain: int) -> bool:
	match terrain:
		Constants.TerrainType.FOREST:
			return unit.stats.can_traverse_forest
		Constants.TerrainType.MOUNTAIN:
			return unit.stats.can_traverse_mountain
		Constants.TerrainType.WATER:
			return unit.stats.can_traverse_water
		_:
			return true

## Get adjacent grid positions (4-directional)
func get_adjacent_positions(pos: Vector2i) -> Array[Vector2i]:
	var adjacent: Array[Vector2i] = []
	var directions = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

	for dir in directions:
		var neighbor_pos = pos + dir
		if is_valid_position(neighbor_pos):
			adjacent.append(neighbor_pos)

	return adjacent

## Highlight cells in movement range
func highlight_movement_range(cells: Array[Vector2i]) -> void:
	for cell_pos in cells:
		var cell = get_cell(cell_pos)
		if cell:
			cell.highlight(Constants.TILE_HIGHLIGHT_COLOR_MOVE)

## Highlight cells in attack range
func highlight_attack_range(cells: Array[Vector2i]) -> void:
	for cell_pos in cells:
		var cell = get_cell(cell_pos)
		if cell:
			cell.highlight(Constants.TILE_HIGHLIGHT_COLOR_ATTACK)

## Highlight specific cell as selected
func highlight_selected(pos: Vector2i) -> void:
	var cell = get_cell(pos)
	if cell:
		cell.highlight(Constants.TILE_HIGHLIGHT_COLOR_SELECTED)

## Clear all cell highlights
func clear_all_highlights() -> void:
	for cell in grid.values():
		cell.unhighlight()

## Find path between two points using A*
func find_path(from: Vector2i, to: Vector2i, unit: Unit) -> Array[Vector2i]:
	if not is_valid_position(from) or not is_valid_position(to):
		return []

	var open_set: Array[Vector2i] = [from]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {from: 0}
	var f_score: Dictionary = {from: _heuristic(from, to)}

	while not open_set.is_empty():
		# Get node with lowest f_score
		var current = _get_lowest_f_score(open_set, f_score)

		if current == to:
			return _reconstruct_path(came_from, current)

		open_set.erase(current)

		for neighbor in get_adjacent_positions(current):
			var cell = get_cell(neighbor)
			if not cell:
				continue

			# Allow pathfinding to destination even if occupied
			if not cell.is_passable() and neighbor != to:
				continue

			if not can_unit_traverse_terrain(unit, cell.terrain_type):
				continue

			var tentative_g_score = g_score[current] + cell.movement_cost

			if not g_score.has(neighbor) or tentative_g_score < g_score[neighbor]:
				came_from[neighbor] = current
				g_score[neighbor] = tentative_g_score
				f_score[neighbor] = tentative_g_score + _heuristic(neighbor, to)

				if not open_set.has(neighbor):
					open_set.append(neighbor)

	return []  # No path found

## Manhattan distance heuristic
func _heuristic(from: Vector2i, to: Vector2i) -> int:
	return abs(from.x - to.x) + abs(from.y - to.y)

## Get position with lowest f_score from open set
func _get_lowest_f_score(open_set: Array[Vector2i], f_score: Dictionary) -> Vector2i:
	var lowest = open_set[0]
	var lowest_score = f_score.get(lowest, INF)

	for pos in open_set:
		var score = f_score.get(pos, INF)
		if score < lowest_score:
			lowest = pos
			lowest_score = score

	return lowest

## Reconstruct path from came_from dictionary
func _reconstruct_path(came_from: Dictionary, current: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = [current]

	while came_from.has(current):
		current = came_from[current]
		path.push_front(current)

	return path

## Handle cell clicked event
func _on_cell_clicked(cell_pos: Vector2i) -> void:
	if Constants.DEBUG_MODE:
		print("[GridManager] Cell clicked: ", cell_pos)
