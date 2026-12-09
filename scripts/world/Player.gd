extends CharacterBody2D
class_name Player

## Top-down player character for exploration areas.

const SPEED := 72.0

var facing: Vector2 = Vector2.DOWN
var frozen: bool = false
var camera: Camera2D

var _sprite: Sprite2D
var _bob: float = 0.0

func _ready() -> void:
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 4.0
	shape.shape = circle
	add_child(shape)

	_sprite = Sprite2D.new()
	_sprite.texture = PixelSprites.get_texture("knight")
	_sprite.centered = false
	_sprite.scale = Vector2(0.5, 0.5)
	_sprite.position = Vector2(-12, -20)
	add_child(_sprite)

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
		_sprite.position.y = -20
		return

	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if dir != Vector2.ZERO:
		if abs(dir.x) > abs(dir.y):
			facing = Vector2(sign(dir.x), 0)
		else:
			facing = Vector2(0, sign(dir.y))
		if dir.x != 0:
			_sprite.flip_h = dir.x < 0
		_bob += delta * 14.0
		_sprite.position.y = -20 - abs(sin(_bob)) * 1.5
	else:
		_sprite.position.y = -20

	velocity = dir * SPEED
	move_and_slide()

## The point in front of the player used to find things to examine
func look_point() -> Vector2:
	return position + Vector2(0, -4) + facing * 10.0
