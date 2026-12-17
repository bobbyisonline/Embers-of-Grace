extends "res://scripts/world/HeroFigure2D.gd"

## Gristle while exploring, for a follower with "figure_3d": true: a rigged horse under
## Aldric's sun, at his camera angle and scale (so life-size beside him). He trots at
## the rate he really covers ground, and stands side-on with his ears back.
##
## No class_name, so that it arrives by live reload: Follower preloads it.

const MODEL := "res://assets/models/gristle/gristle.glb"
const HORSE_BOX := 112           # map pixels square
const HORSE_FEET := 72           # where the ground under his middle is, down the box
const TROT := 2.35               # metres a second the trot's planted hoof travels
const SETTLE := 0.15             # seconds still before he stops trotting
const HORSE_TURN := 7.0
const SIDE_ON := 0.5             # at rest, no further end-on than this (radians)
const TOWARD_CAMERA := 0.25
const GROUND := 0.643            # sin(40 degrees): how much the camera flattens the ground
const SEE_THROUGH := 0.4         # when Aldric is behind him
const EXPOSURE := 0.95           # Aldric's is raised for his steel; it bleaches hide and hair

static var _horse: PackedScene

var _ap: AnimationPlayer
var _ppm := 20.0
var _side := 1.0
var _still_for := 1.0
var _alpha := 1.0

func _build() -> void:
	for child in get_children():
		child.queue_free()
	if _horse == null:
		_horse = load(MODEL)
	_ppm = Player.SPEED / (RiggedFigure3D.WALK_STRIDE * RiggedFigure3D.WALK_RATE * RiggedFigure3D.HEIGHT / PlateRig.HEIGHT)

	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_light()
	for node in _view.get_children():
		if node is WorldEnvironment:
			node.environment.tonemap_exposure = EXPOSURE
			node.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED

	_pivot = Node3D.new()
	_view.add_child(_pivot)
	var model: Node3D = _horse.instantiate()
	model.rotation.y = PI / 2.0         # the model looks along +Z; yaw 0 is screen right
	_pivot.add_child(model)
	_tone(model)
	_ap = model.find_children("*", "AnimationPlayer", true, false)[0]
	for clip in ["idle", "trot"]:
		_ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_ap.play("idle")
	_pivot.rotation.y = _rest()

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = HORSE_BOX / _ppm
	cam.rotation.x = -deg_to_rad(BattleView3D.PITCH)
	cam.position = cam.basis.z * 10.0 + cam.basis.y * (HORSE_FEET - HORSE_BOX / 2.0) / _ppm
	_view.add_child(cam)

	_shown = Sprite2D.new()
	_shown.texture = _view.get_texture()
	_shown.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_shown.centered = false
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_shown.material = blend
	_shown.position = -Vector2(HORSE_BOX / 2.0, HORSE_FEET)
	add_child(_shown)
	_fit()

## Toned like Aldric (RiggedFigure3D.matte, without its brightening, which is for steel):
## a matte hide, the buckles satin rather than mirror; the eyes keep a little wet shine
func _tone(model: Node3D) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var src := mesh.surface_get_material(i) as StandardMaterial3D
			if src == null:
				continue
			var m: StandardMaterial3D = src.duplicate()
			var c := m.albedo_color
			RiggedFigure3D.matte(m)
			if m.metallic < 0.1:
				m.albedo_color = c
				m.roughness = maxf(m.roughness, 0.9) if m.roughness >= 0.5 else 0.4
			(mi as MeshInstance3D).set_surface_override_material(i, m)

func _fit() -> void:
	var k := (get_viewport().get_screen_transform() * get_global_transform_with_canvas()).get_scale().x
	var px := maxi(HORSE_BOX, roundi(HORSE_BOX * k))
	if _view.size.x != px:
		_view.size = Vector2i(px, px)
		_shown.scale = Vector2.ONE * float(HORSE_BOX) / px

func face(dir: Vector2) -> void:
	super(dir)
	if absf(dir.x) > 0.2 * dir.length():
		_side = signf(dir.x)

## Side-on, leaning the way he was going
func _rest() -> float:
	var lean := clampf(asin(sin(_yaw)) - TOWARD_CAMERA, -SIDE_ON, SIDE_ON)
	return lean if _side > 0.0 else PI - lean

## The point along his back nearest `to`, for talking to him from either end
func nearest(to: Vector2) -> Vector2:
	var yaw := _pivot.rotation.y if _pivot else 0.0
	var along := Vector2(cos(yaw), -sin(yaw) * GROUND) * 22.0
	var here: Vector2 = get_parent().position + Vector2(0, -6)
	return Geometry2D.get_closest_point_to_segment(to, here - along, here + along)

func _process(delta: float) -> void:
	if _view == null:
		_build()
	_fit()
	var follower: Follower = get_parent()
	if follower.moved != Vector2.ZERO:
		_still_for = 0.0
		face(follower.moved)
	else:
		_still_for += delta
	var trotting := _still_for < SETTLE
	var anim := "trot" if trotting else "idle"
	if _ap.current_animation != anim:
		_ap.play(anim, 0.2)
	if not trotting:
		_ap.speed_scale = 1.0
	elif follower.moved != Vector2.ZERO:
		_ap.speed_scale = follower.moved.length() / (_ppm * TROT)
	var yaw := _yaw if trotting else _rest()
	_pivot.rotation.y = lerp_angle(_pivot.rotation.y, yaw, minf(1.0, delta * HORSE_TURN))

	_alpha = move_toward(_alpha, SEE_THROUGH if _covers(follower.target) else 1.0, delta * 4.0)
	_shown.self_modulate = Color(_alpha, _alpha, _alpha, _alpha)     # premultiplied
	queue_redraw()

## Is the middle of `who` behind his body? Merely following beside or ahead doesn't count.
func _covers(who: Node2D) -> bool:
	if who == null:
		return false
	var d: Vector2 = who.position - get_parent().position
	var yaw := _pivot.rotation.y
	var wide := absf(cos(yaw)) * 24.0 + 6.0
	var tall := 24.0 + absf(sin(yaw)) * 10.0
	return d.y < -1.5 and d.y > -tall and absf(d.x) < wide

## His shadow on the ground, lying the way he does
func _draw() -> void:
	if _pivot == null:
		return
	var yaw := _pivot.rotation.y
	var along := Vector2(cos(yaw), -sin(yaw))
	var across := Vector2(-along.y, along.x)
	for ring in [[1.0, 0.16], [0.75, 0.2]]:
		var pts := PackedVector2Array()
		for i in 20:
			var a := TAU * i / 20.0
			var p: Vector2 = (along * cos(a) * 24.0 + across * sin(a) * 9.0) * ring[0]
			pts.append(Vector2(p.x, p.y * GROUND))
		draw_colored_polygon(pts, Color(0.05, 0.03, 0.08, ring[1]))
