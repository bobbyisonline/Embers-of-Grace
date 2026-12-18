extends Node

## Bakes every speaker's dialogue portrait from their 3D model: a head-and-shoulders
## shot of the same rigged figure the game shows, on a tinted, lit backdrop, saved as
## res://assets/portraits/<id>.png (the dialogue box, save page and compendium prefer a
## PNG there to the old pixel bust: PortraitArt.get_portrait). Run, then import once:
##   Godot --path . res://tools/portraits/PortraitBake.tscn [-- --only=perrin --out=C:/dir]
##   Godot --headless --path . --import
## Add a speaker: a row in BUSTS, and "portrait": "<id>" in data/characters.json.

const AldricFace := preload("res://tools/portraits/aldric_face.gd")
const SHOT := 592             # rendered at 2x, then scaled down to FINAL for smooth edges
var FINAL := 296

## portrait id: [design kind, speaker colour in data/characters.json]
## "dist" pulls the camera back (a hood, a pole), "look" lifts where it aims (metres above
## the head bone), "yaw" turns the camera round the face (degrees, + toward their left).
const BUSTS := {
	"aldric": {"kind": "knight", "builder": "aldric_face", "dist": 0.95, "look": 0.0},
	"elara": {"kind": "cleric", "dist": 1.05},
	"wat": {"kind": "boy", "dist": 0.8},
	"maud": {"kind": "woman", "dist": 1.0},
	"gravedigger": {"kind": "gravedigger", "dist": 1.05},
	"brigand_hungry": {"kind": "brigand", "dist": 1.05},
	"brigand_thin": {"kind": "brigand2", "dist": 1.05},
	"sick_man": {"kind": "sick_man", "dist": 1.1, "lying": true},
	"osric": {"kind": "priest", "dist": 1.1},
	"perrin": {"kind": "perrin", "dist": 1.05},
	"sergeant": {"kind": "deserter", "dist": 1.05},
	"hobb": {"kind": "baker", "dist": 1.05},
	"aylward": {"kind": "physician", "dist": 1.1},
	"agnes": {"kind": "agnes", "dist": 1.0},
	"merchant": {"kind": "merchant", "dist": 1.1},
	"corwin": {"kind": "tollkeeper", "dist": 1.05},
	"linnet": {"kind": "sick_girl", "dist": 0.9, "lying": true},
	"tam": {"kind": "held", "dist": 1.05},
}

var _out := "res://assets/portraits"
var _only := ""

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		if arg.begins_with("--only="):
			_only = arg.substr(7)
		if arg.begins_with("--size="):
			FINAL = int(arg.substr(7))
	DirAccess.make_dir_recursive_absolute(_out)
	var colours: Dictionary = {}
	for name in GameState.load_json("res://data/characters.json"):
		var c: Dictionary = GameState.load_json("res://data/characters.json")[name]
		colours[c.portrait] = Color(c.color)
	await get_tree().process_frame
	for id in BUSTS:
		if _only != "" and id != _only:
			continue
		var img := await _shoot(id, BUSTS[id], colours.get(id, Color("#d0c090")))
		img.save_png("%s/%s.png" % [_out, id])
		print("[portrait_bake] ", id)
	get_tree().quit()

func _shoot(id: String, spec: Dictionary, tint: Color) -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(SHOT, SHOT)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = tint.lerp(Color.WHITE, 0.6)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var fig: Node3D
	var head: Vector3
	if spec.get("builder", "") == "aldric_face":
		# Not the rigged helmeted suit: the bare realistic head on his pauldrons (AldricFace)
		var built := AldricFace.build()
		fig = built.node
		vp.add_child(fig)
		head = built.aim
		for i in 4:
			await get_tree().process_frame
	else:
		var cfg: Dictionary = CharacterDesigns._config(spec.kind)
		fig = Figure3D.make(cfg)
		vp.add_child(fig)
		fig.setup(cfg, 1.0)
		fig.loop("stand")
		for i in 12:
			await get_tree().process_frame
		head = _head_point(fig, spec.get("lying", false))
		if fig._staff:
			fig._staff.visible = false          # a staff or spear only pokes in at the edge
	if spec.get("lying", false):
		# Just the face and shoulders: no pallet or blanket behind them
		for mi in fig.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh is BoxMesh or mi.mesh is CapsuleMesh:
				mi.visible = false

	var key := DirectionalLight3D.new()           # warm, from the front and above
	key.light_color = Color(1.0, 0.93, 0.82)
	key.light_energy = 1.5
	vp.add_child(key)
	var rim := DirectionalLight3D.new()           # the speaker's colour, from behind
	rim.light_color = tint.lerp(Color.WHITE, 0.25)
	rim.light_energy = 1.1
	vp.add_child(rim)

	var cam := Camera3D.new()
	cam.fov = 26.0
	cam.near = 0.05
	vp.add_child(cam)
	var dist: float = spec.get("dist", 1.05)
	var yaw := deg_to_rad(float(spec.get("yaw", 22.0)))
	# They face +X, turned a little toward +Z; shoot from in front of that
	var face := Vector3(cos(yaw), 0.0, sin(yaw))
	var aim := head + Vector3.UP * float(spec.get("look", -0.02))
	if spec.get("lying", false):
		# On a pallet: from above, at the foot end, so the head is at the top of the shot
		var sk: Skeleton3D = fig.find_children("*", "Skeleton3D", true, false)[0]
		var hips := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("pelvis")).origin
		var feet := Vector3(hips.x - head.x, 0.0, hips.z - head.z).normalized()
		var dir := (Vector3.UP * 0.85 + feet * 0.5).normalized()
		cam.look_at_from_position(aim + dir * dist, aim)
		key.look_at_from_position(Vector3(1, 4, -2) + aim, aim)
		rim.look_at_from_position(Vector3(-2, 1, 2) + aim, aim)
	else:
		cam.look_at_from_position(aim + face * dist + Vector3.UP * 0.02, aim)
		key.look_at_from_position(aim + (face + Vector3(-0.6, 0.0, 0.7)).normalized() * 3.0 + Vector3.UP * 2.0, aim)
		rim.look_at_from_position(aim + Vector3(-1.0, 0.7, -1.0) * 2.0, aim)
	for i in 4:
		await get_tree().process_frame
	var shot := vp.get_texture().get_image()
	vp.queue_free()
	shot.convert(Image.FORMAT_RGBA8)
	return _frame(shot, tint)

## Where the head is: the model's head bone, lifted to the middle of the face
func _head_point(fig: Node3D, lying: bool) -> Vector3:
	var sk: Skeleton3D = fig.find_children("*", "Skeleton3D", true, false)[0]
	var bone := sk.find_bone("Head")
	if bone < 0:
		bone = sk.find_bone("head")
	var p := sk.global_transform * sk.get_bone_global_pose(bone).origin
	return p + (Vector3.ZERO if lying else Vector3.UP * 0.07)

## The figure on a backdrop: the speaker's colour dimmed to dusk, lit from behind the
## head, darkened at the edges
func _frame(shot: Image, tint: Color) -> Image:
	var n := shot.get_width()
	var back := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var base := tint.darkened(0.72)
	var glow := tint.darkened(0.35)
	for y in n:
		for x in n:
			var u := Vector2(x, y) / n
			var g := clampf(1.0 - u.distance_to(Vector2(0.5, 0.42)) * 1.5, 0.0, 1.0)
			var c := base.lerp(glow, g * g)
			c = c.darkened(clampf(u.y - 0.55, 0.0, 1.0) * 0.5)
			var v := 1.0 - clampf((u.distance_to(Vector2(0.5, 0.5)) - 0.38) * 1.5, 0.0, 0.55)
			back.set_pixel(x, y, Color(c.r * v, c.g * v, c.b * v, 1.0))
	back.blend_rect(shot, Rect2i(0, 0, n, n), Vector2i.ZERO)
	back.resize(FINAL, FINAL, Image.INTERPOLATE_LANCZOS)
	return back
