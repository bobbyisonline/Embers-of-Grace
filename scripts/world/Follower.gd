extends Node2D
class_name Follower

## Walks the path the player walked, a few steps behind (Gristle the horse).
## It has no collision, so it never blocks Aldric in narrow places.

const GAP := 18.0  # how far behind the player it stops

var target: Node2D
var sprite_kind: String = "horse"

var _sprite: Sprite2D
var _trail: Array[Vector2] = []
var _bob: float = 0.0

func _ready() -> void:
	_sprite = Sprite2D.new()
	_sprite.texture = PixelSprites.get_texture(sprite_kind)
	_sprite.centered = false
	_sprite.scale = Vector2(0.5, 0.5)
	_sprite.position = Vector2(-12, -20)
	add_child(_sprite)

func _physics_process(delta: float) -> void:
	if not target:
		return
	if _trail.is_empty() or _trail.back().distance_to(target.position) > 2.0:
		_trail.append(target.position)

	var gap := position.distance_to(target.position)
	if gap <= GAP or _trail.is_empty():
		_sprite.position.y = -20
		return

	# Catch up a little faster if it has fallen well behind
	var speed := Player.SPEED * (1.35 if gap > GAP * 2.0 else 1.0)
	var step := speed * delta
	var before := position
	while step > 0.0 and not _trail.is_empty():
		var d := position.distance_to(_trail[0])
		if d <= step:
			position = _trail.pop_front()
			step -= d
		else:
			position = position.move_toward(_trail[0], step)
			step = 0.0

	var moved := position - before
	if abs(moved.x) > 0.05:
		_sprite.flip_h = moved.x < 0
	_bob += delta * 10.0
	_sprite.position.y = -20 - abs(sin(_bob)) * 1.0
