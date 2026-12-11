class_name Embers
extends RefCounted

## Falling embers, for the title screen and cutscenes.

static func create(view_size: Vector2) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.position = Vector2(view_size.x / 2.0, -20)
	p.amount = 70
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(view_size.x / 2.0 + 100, 10)
	p.direction = Vector2(0.15, 1)
	p.spread = 20.0
	p.gravity = Vector2(0, 6)
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 90.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.75, 0.35, 1.0))
	ramp.set_color(1, Color(0.8, 0.2, 0.05, 0.0))
	p.color_ramp = ramp
	return p
