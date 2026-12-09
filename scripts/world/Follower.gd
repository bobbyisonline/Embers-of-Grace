extends Node2D
class_name Follower

## Walks the path the player walked, a few steps behind (Gristle the horse).
## It has no collision, so it never blocks Aldric in narrow places.

const GAP := 18.0  # how far behind the player it stops

var target: Node2D
var sprite_kind: String = "horse"

var _sprite: Sprite2D
var _trail: Array[Vector2] = []

func _ready() -> void:
	_sprite = Sprite2D.new()
	add_child(_sprite)
	CharAnimator.attach(_sprite, sprite_kind, "right")

func _physics_process(delta: float) -> void:
	if not target:
		return
	if _trail.is_empty() or _trail.back().distance_to(target.position) > 2.0:
		_trail.append(target.position)

	var gap := position.distance_to(target.position)
	if gap <= GAP or _trail.is_empty():
		return

	# Catch up a little faster if it has fallen well behind
	var speed := Player.SPEED * (1.35 if gap > GAP * 2.0 else 1.0)
	var step := speed * delta
	while step > 0.0 and not _trail.is_empty():
		var d := position.distance_to(_trail[0])
		if d <= step:
			position = _trail.pop_front()
			step -= d
		else:
			position = position.move_toward(_trail[0], step)
			step = 0.0

