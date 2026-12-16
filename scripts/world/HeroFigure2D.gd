extends Node2D

## Aldric while exploring, for areas with "player_3d": true: the battle map's figure,
## unaltered (RiggedFigure3D: the same suit, helmet, sword, materials and walk), under
## the battle map's daylight and at its camera angle. Out of battle he stands upright
## rather than on guard. Only the drawing: Player still does the moving and colliding.
##
## He's rendered at the screen's resolution rather than the map's, as in battle, and
## scaled so that his walk covers the ground at exactly the player's speed.
##
## No class_name, so that it arrives by live reload: Player preloads it.

const BOX := 96                  # map pixels square, with room for the sword
const FEET := 66                 # where the feet are, down the box
const LIFT := 2                  # map pixels: the tilt draws his nearer foot below his middle
const TURN_SPEED := 10.0         # as BattleView3D.UnitMirror
const REST_YAW := 0.55           # the same: at rest he turns this far toward the camera

## Kept between areas: loading the models takes about half a second
static var _models: Array = []

var _figure: RiggedFigure3D
var _pivot: Node3D
var _view: SubViewport
var _shown: Sprite2D
var _yaw := 0.0                  # 0 is screen right

func _ready() -> void:
	_build()

func _build() -> void:
	for child in get_children():     # what an older version built, after a live reload
		child.queue_free()
	var cfg := CharacterDesigns._config("knight")
	var rig: Dictionary = cfg.rig
	_models = [load(rig.mesh), load(rig.skin), load(rig.weapon.scene), load(RiggedFigure3D.UAL + "UAL1_Standard.glb")]

	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_light()

	_pivot = Node3D.new()
	_view.add_child(_pivot)
	_figure = Figure3D.make(cfg) as RiggedFigure3D
	_pivot.add_child(_figure)
	_figure.setup(cfg, 1.0)
	_figure.loop("stand")
	_pivot.rotation.y = _rest()

	# The size at which the walk's planted foot keeps up with Player.SPEED
	var pixels_per_metre := Player.SPEED * _figure.walk_seconds(1.0)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = BOX / pixels_per_metre
	cam.rotation.x = -deg_to_rad(BattleView3D.PITCH)
	cam.position = cam.basis.z * 10.0 + cam.basis.y * (FEET - BOX / 2.0) / pixels_per_metre
	_view.add_child(cam)

	_shown = Sprite2D.new()
	_shown.texture = _view.get_texture()
	_shown.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_shown.centered = false
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_shown.material = blend
	_shown.position = -Vector2(BOX / 2.0, FEET + LIFT)
	add_child(_shown)
	_fit()

## The battle map's daylight (BattleView3D._light), less its ground, sky and fog
func _light() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#5f7fa0")
	sky_mat.sky_horizon_color = Color("#d6c69c")
	sky_mat.ground_horizon_color = Color("#a8a87a")
	var env := Environment.new()
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.7      # stands in for the lift battle's haze gives, without its wash
	var world := WorldEnvironment.new()
	world.environment = env
	_view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_blur = 0.6
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.25
	_view.add_child(sun)
	sun.look_at_from_position(Vector3(-6, 10, 12), Vector3(2, 0, 0))

## One rendered pixel to one pixel of the screen, whatever the zoom or window
func _fit() -> void:
	var k := (get_viewport().get_screen_transform() * get_global_transform_with_canvas()).get_scale().x
	var px := maxi(BOX, roundi(BOX * k))
	if _view.size.x != px:
		_view.size = Vector2i(px, px)
		_shown.scale = Vector2.ONE * float(BOX) / px

## Turn toward a direction on the screen (pushing against a wall turns him too)
func face(dir: Vector2) -> void:
	if dir != Vector2.ZERO:
		_yaw = atan2(-dir.y, dir.x)

## At rest facing left or right he turns as far toward the camera as in battle, where
## the mirror's turn and the guard stance's own add up (standing has none of its own).
func _rest() -> float:
	var across := cos(_yaw)
	return _yaw - (REST_YAW + RiggedFigure3D.TURN) * across

func _process(delta: float) -> void:
	if _view == null:
		_build()
	_fit()
	var body := get_parent() as CharacterBody2D
	# What he really moved, so he stands still against a wall
	var walking := body.get_real_velocity().length() > 4.0 and body.velocity != Vector2.ZERO
	var anim := "walk" if walking else "stand"
	if _figure.current() != anim:
		_figure.loop(anim)
	var yaw := _yaw if walking else _rest()
	_pivot.rotation.y = lerp_angle(_pivot.rotation.y, yaw, minf(1.0, delta * TURN_SPEED))
