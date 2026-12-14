extends Node2D
class_name ThreatOverlay

## Red over every cell an enemy could strike during the coming enemy phase.
## Two layers: the whole enemy side's reach (faint) and one enemy's (stronger, outlined),
## for when you hover over it.

const ZONE_COLOR := Color(0.95, 0.1, 0.1, 0.30)
const FOCUS_COLOR := Color(1.0, 0.15, 0.1, 0.45)
const ZONE_EDGE := Color(1.0, 0.3, 0.25, 0.65)
const EDGE_COLOR := Color(1.0, 0.45, 0.3, 1.0)

var _zone: Dictionary = {}    # Vector2i -> true
var _focus: Dictionary = {}

func _ready() -> void:
	# Night battles darken everything; danger should stay readable
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit

func set_zones(zone: Dictionary, focus: Dictionary) -> void:
	if zone == _zone and focus == _focus:
		return
	_zone = zone
	_focus = focus
	queue_redraw()

## Cells `enemy` could strike this coming enemy phase: anywhere it can walk to,
## plus its weapon's range from there
static func reach_of(enemy: Unit, gm: GridManager) -> Dictionary:
	var out := {}
	var stands: Array = [enemy.grid_position]
	stands.append_array(gm.calculate_movement_range(enemy))
	var r := enemy.stats.attack_range
	for cell in stands:
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var d: int = abs(x) + abs(y)
				var c: Vector2i = cell + Vector2i(x, y)
				if d >= 1 and d <= r and gm.is_valid_position(c):
					out[c] = true
	return out

func _draw() -> void:
	var size := Vector2.ONE * Constants.GRID_CELL_SIZE
	for c in _zone:
		if not _focus.has(c):
			draw_rect(Rect2(Vector2(c) * size, size), ZONE_COLOR)
	for c in _focus:
		draw_rect(Rect2(Vector2(c) * size, size), FOCUS_COLOR)
	# Outline both, the hovered enemy's more strongly, so edges read at a glance
	_outline(_zone, ZONE_EDGE, 2.0)
	_outline(_focus, EDGE_COLOR, 3.0)

func _outline(cells: Dictionary, color: Color, width: float) -> void:
	var size := Vector2.ONE * Constants.GRID_CELL_SIZE
	for c in cells:
		var p := Vector2(c) * size
		if not cells.has(c + Vector2i.UP):
			draw_line(p, p + Vector2(size.x, 0), color, width)
		if not cells.has(c + Vector2i.DOWN):
			draw_line(p + Vector2(0, size.y), p + size, color, width)
		if not cells.has(c + Vector2i.LEFT):
			draw_line(p, p + Vector2(0, size.y), color, width)
		if not cells.has(c + Vector2i.RIGHT):
			draw_line(p + Vector2(size.x, 0), p + size, color, width)
