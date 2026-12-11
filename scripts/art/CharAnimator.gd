extends Node
class_name CharAnimator

## Drives a Sprite2D showing a CharacterArt sheet: idle breathing, a walk cycle
## while its parent node moves, facing from the direction of travel, and a soft
## shadow on the ground. Attach with CharAnimator.attach(sprite, "knight").

const WALK_FPS := 8.0
const IDLE_SECONDS := 0.75   # per breathing frame

var sprite: Sprite2D
var kind: String
var facing: String = "down"     # down, up, left, right
var rest_facing: String = ""    # if set, turn back to this after moving
var still: bool = false         # never animate (corpses)

var _shadow: Sprite2D
var _last_pos: Vector2
var _moving_for: float = 0.0
var _walk_t: float = 0.0
var _idle_t: float = 0.0

static var _shadow_tex: Dictionary = {}

## Set up `sprite` to show `kind`, feet at the sprite's position.
## pixel_scale: 1 in exploration, 2 on the battle grid.
static func attach(target: Sprite2D, kind_name: String, face: String = "down", pixel_scale: float = 1.0, with_shadow: bool = true) -> CharAnimator:
	var a := CharAnimator.new()
	a.sprite = target
	a.kind = kind_name
	a.facing = face
	var fs := CharacterArt.frame_size(kind_name)
	target.texture = CharacterArt.get_sheet(kind_name)
	target.hframes = CharacterArt.COLS
	target.vframes = CharacterArt.ROWS
	target.centered = false
	target.offset = Vector2(-fs.x / 2.0, -CharacterArt.feet_y(kind_name))
	target.scale = Vector2(pixel_scale, pixel_scale)
	target.add_child(a)
	if with_shadow:
		a._make_shadow(fs, pixel_scale)
	a._idle_t = randf() * IDLE_SECONDS * 2.0
	return a

func _ready() -> void:
	_last_pos = _body().global_position
	_apply_frame()

## The node whose movement we watch: the sprite's parent (player, unit, prop)
func _body() -> Node2D:
	var p := sprite.get_parent()
	return p if p is Node2D else sprite

func set_facing_vec(v: Vector2) -> void:
	if v == Vector2.ZERO:
		return
	if abs(v.x) > abs(v.y) * 0.8:
		facing = "right" if v.x > 0 else "left"
	else:
		facing = "down" if v.y > 0 else "up"

func _process(delta: float) -> void:
	if not is_instance_valid(sprite):
		return
	var pos := _body().global_position
	var moved := pos - _last_pos
	_last_pos = pos
	if moved.length() > 0.05 and not still:
		_moving_for = 0.12
		set_facing_vec(moved)
	else:
		_moving_for = max(0.0, _moving_for - delta)
		if _moving_for == 0.0 and rest_facing != "":
			facing = rest_facing
	if _moving_for > 0.0:
		_walk_t += delta
	else:
		_walk_t = 0.0
		_idle_t += delta
	_apply_frame()
	if _shadow:
		_shadow.position = sprite.position
		_shadow.visible = sprite.visible
		if kind == "horse":
			# Long from the side, narrow end-on
			var end_on := facing == "up" or facing == "down"
			_shadow.scale.x = sprite.scale.x * (0.6 if end_on else 1.0)

func _apply_frame() -> void:
	var row := CharacterArt.ROW_DOWN
	match facing:
		"up": row = CharacterArt.ROW_UP
		"left", "right": row = CharacterArt.ROW_SIDE
	sprite.flip_h = facing == "left"
	var col := 0
	if still:
		col = 0
	elif _moving_for > 0.0:
		col = 2 + int(_walk_t * WALK_FPS) % 4
	else:
		col = int(_idle_t / IDLE_SECONDS) % 2
	sprite.frame = row * CharacterArt.COLS + col

func _make_shadow(fs: Vector2i, pixel_scale: float) -> void:
	var w := 14 if fs.x <= 32 else 30
	if kind == "crow":
		w = 8
	if not _shadow_tex.has(w):
		var h := maxi(3, int(w * 0.36))
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for y in h:
			for x in w:
				var dx := (x + 0.5 - w / 2.0) / (w / 2.0)
				var dy := (y + 0.5 - h / 2.0) / (h / 2.0)
				var d := dx * dx + dy * dy
				if d <= 1.0:
					img.set_pixel(x, y, Color(0.05, 0.03, 0.08, 0.42 if d < 0.55 else 0.24))
		_shadow_tex[w] = ImageTexture.create_from_image(img)
	_shadow = Sprite2D.new()
	_shadow.texture = _shadow_tex[w]
	_shadow.scale = Vector2(pixel_scale, pixel_scale)
	_shadow.offset = Vector2(0, -1)
	var parent := sprite.get_parent()
	parent.add_child(_shadow)
	parent.move_child(_shadow, 0)
	_shadow.position = sprite.position
