extends CharacterBody2D
class_name Player

## Top-down player character for exploration areas.

const SPEED := 72.0
## How fast he walks in this area (AreaView3D's areas match it to the figure's stride)
static var pace := SPEED
const HERO_FIGURE := preload("res://scripts/world/HeroFigure2D.gd")

var facing: Vector2 = Vector2.DOWN
var frozen: bool = false
var camera: Camera2D
var rigged: bool = false   # draw him as the rigged figure (an area's "player_3d")

var _sprite: Sprite2D
var _anim: CharAnimator
var _figure: Node2D

func _ready() -> void:
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 4.0
	shape.shape = circle
	add_child(shape)

	_sprite = Sprite2D.new()
	add_child(_sprite)
	_anim = CharAnimator.attach(_sprite, "knight", "right")
	if rigged:
		_figure = HERO_FIGURE.new()
		add_child(_figure)
		# Unseen, not hidden: the animator's shadow shows only while the sprite is visible
		_sprite.self_modulate.a = 0.0

	camera = Camera2D.new()
	camera.zoom = Vector2(3, 3)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	add_child(camera)
	camera.make_current()

func can_move() -> bool:
	return not frozen and not Dialogue.is_active and not GameState.is_transitioning

func _physics_process(delta: float) -> void:
	if not can_move():
		velocity = Vector2.ZERO
		return

	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if dir != Vector2.ZERO:
		if abs(dir.x) > abs(dir.y):
			facing = Vector2(sign(dir.x), 0)
		else:
			facing = Vector2(0, sign(dir.y))
		_anim.set_facing_vec(dir)
		if _figure:
			_figure.face(dir)

	velocity = dir * pace
	move_and_slide()

## The point in front of the player used to find things to examine
func look_point() -> Vector2:
	return position + Vector2(0, -4) + facing * 10.0
