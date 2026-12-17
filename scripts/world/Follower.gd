extends Node2D
class_name Follower

## Walks the path its target walked, a few steps behind (Elara, Perrin, Gristle the horse).
## Followers can form a line, each with the one ahead as its target.
## It has no collision, so it never blocks Aldric in narrow places.

const GAP := 18.0        # how far behind the player it stops
const GAP_BELOW := 30.0  # the same when it's below him on screen, so its head doesn't cover him
const HORSE_FIGURE := preload("res://scripts/world/HorseFigure2D.gd")
# The rigged horse is life-size, so it stands further off
const FIGURE_GAP := 40.0
const FIGURE_GAP_BELOW := 54.0
const FIGURE_PASSED := 20.0  # this near, it forgets the path rather than doubling back along it
const GAP_3D := 18.0         # the same in an AreaView3D area
const GAP_3D_BELOW := 24.0

var target: Node2D
var sprite_kind: String = "horse"
var rigged: bool = false    # draw it as the rigged horse (a follower's "figure_3d")
var moved := Vector2.ZERO   # map pixels a second, this physics step
var shown_3d: bool = false  # AreaView3D draws it: nothing drawn here
var heading := Vector2.RIGHT    # the way it last went

var _sprite: Sprite2D
var _trail: Array[Vector2] = []
var _figure: Node2D

func _ready() -> void:
	if shown_3d:
		return
	if rigged:
		_figure = HORSE_FIGURE.new()
		add_child(_figure)
		return
	_sprite = Sprite2D.new()
	add_child(_sprite)
	CharAnimator.attach(_sprite, sprite_kind, "right")

func _physics_process(delta: float) -> void:
	moved = Vector2.ZERO
	if not target:
		return
	if _trail.is_empty() or _trail.back().distance_to(target.position) > 2.0:
		_trail.append(target.position)

	var gap := position.distance_to(target.position)
	# How directly below the player it is: 0 beside or above, 1 straight below
	var below := clampf((position.y - target.position.y) / maxf(gap, 0.01), 0.0, 1.0)
	var keep := lerpf(GAP, GAP_BELOW if sprite_kind == "horse" else GAP + 4.0, below)
	if rigged:
		keep = lerpf(FIGURE_GAP, FIGURE_GAP_BELOW, below)
		if gap < FIGURE_PASSED:
			_trail.clear()
	elif shown_3d:
		# The figures are smaller than the 2D sprites; the horse still needs room
		keep = lerpf(GAP_3D, GAP_3D_BELOW, below) * (1.6 if sprite_kind == "horse" else 1.0)
	if gap <= keep or _trail.is_empty():
		return

	# Catch up a little faster if it has fallen well behind
	var speed := Player.pace * (1.35 if gap > keep * 2.0 else 1.0)
	var step := speed * delta
	var was := position
	while step > 0.0 and not _trail.is_empty():
		var d := position.distance_to(_trail[0])
		if d <= step:
			position = _trail.pop_front()
			step -= d
		else:
			position = position.move_toward(_trail[0], step)
			step = 0.0
	moved = (position - was) / delta
	if moved != Vector2.ZERO:
		heading = moved.normalized()

## Where to talk to it from: a horse is long, so anywhere along it
func talk_point(from: Vector2) -> Vector2:
	if shown_3d and sprite_kind == "horse":
		var along := heading * 12.0
		return Geometry2D.get_closest_point_to_segment(from, position - along, position + along)
	return _figure.nearest(from) if _figure else position + Vector2(0, -6)

