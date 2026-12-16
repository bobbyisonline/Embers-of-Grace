class_name View3D
extends SubViewportContainer

## A 3D scene shown over the 1280x720 game canvas at the window's real resolution.
##
## The game stretches its canvas to the window ("canvas_items"), so a viewport sized
## in canvas units would be drawn small and blown up, blurring it. This one is sized
## in the window's own pixels (1280x720 times the stretch) and drawn scaled back down
## by the same amount, so one rendered pixel lands on one screen pixel. It follows the
## window if it's resized. Edges are smoothed with 4x MSAA.
##
## `view` is the SubViewport to add the scene to; `to_canvas` and `from_canvas` turn
## its pixels into canvas positions (for overlays and the mouse) and back.

const CANVAS := Vector2(1280, 720)

var view: SubViewport

func _init() -> void:
	stretch = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	view = SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.positional_shadow_atlas_size = 2048
	view.size = Vector2i(CANVAS)
	add_child(view)

func _ready() -> void:
	_fit()

func _process(_delta: float) -> void:
	_fit()

## Size the viewport to the window's pixels and draw it scaled to the canvas
func _fit() -> void:
	var k := get_tree().root.get_final_transform().get_scale().x
	if k <= 0.0:
		k = 1.0
	var px := Vector2i((CANVAS * k).round())
	if view.size != px:
		view.size = px
		size = Vector2(px)
		scale = Vector2.ONE / k

## A point in the viewport's pixels (Camera3D.unproject_position) on the canvas
func to_canvas(p: Vector2) -> Vector2:
	return p * CANVAS / Vector2(view.size)

## A canvas point (the mouse) in the viewport's pixels (Camera3D.project_ray_*)
func from_canvas(p: Vector2) -> Vector2:
	return p * Vector2(view.size) / CANVAS
