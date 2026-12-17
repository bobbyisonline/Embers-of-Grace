extends Node3D

## Elara, Osric and Perrin (KitFigure3D) beside Aldric, standing, walking and acting,
## from the front and the back, for checking the models before they go in the game:
##   Godot --path . res://tools/preview/KitPreview.tscn -- --out=C:/some/folder

const WHO := ["aldric", "elara", "osric", "perrin"]
## [name, clip for Aldric, clip for the rest, time into it (fraction)]
const POSES := [
	["stand", "Idle", "Idle", 0.2],
	["walk", "Walk", "Walk", 0.3],
	["act", "Sword_Attack", "Spell_Simple_Shoot", 0.45],
]

var _out := "user://kit_preview"
var _figs := {}

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	_stage()
	var x := -1.95
	for id in WHO:
		var f: Node3D
		var ap: AnimationPlayer
		if id == "aldric":
			var cfg := CharacterDesigns._config("knight")
			var fig := Figure3D.make(cfg)
			add_child(fig)
			fig.setup(cfg, 1.0)
			fig.get_child(0).rotation.y = 0.0     # face the camera, like the rest
			f = fig
			ap = fig.find_children("*", "AnimationPlayer", true, false)[0]
		else:
			f = KitFigure3D.build(id)
			add_child(f)
			ap = f.get_meta("ap")
		f.position.x = x
		x += 1.3
		_figs[id] = ap
	for pose in POSES:
		for id in WHO:
			var ap: AnimationPlayer = _figs[id]
			var clip: String = pose[1] if id == "aldric" else pose[2]
			ap.play(clip, 0.0)
			ap.seek(ap.current_animation_length * float(pose[3]), true)
			ap.pause()
			var model: Node = ap.get_parent()
			if model.has_meta("pole"):
				model.get_meta("pole").set_meta("lean", 0.75 if pose[0] == "act" else 0.0)
		await _shoot(pose[0])
	get_tree().quit()

func _shoot(pose: String) -> void:
	var cam: Camera3D = $Cam
	for view in [["front", Vector3(0, 1.15, 7.2)], ["back", Vector3(0, 1.3, -7.2)], ["close", Vector3(0, 1.55, 3.6)]]:
		if view[0] == "close" and pose != "stand":
			continue
		cam.look_at_from_position(view[1], Vector3(0, 1.45 if view[0] == "close" else 0.95, 0))
		for i in 4:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_out, pose, view[0]])

func _stage() -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#5f7fa0")
	sky_mat.sky_horizon_color = Color("#d6c69c")
	sky_mat.ground_horizon_color = Color("#a8a87a")
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	sun.look_at_from_position(Vector3(-4, 8, 7), Vector3.ZERO)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14, 8)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#7d8a5a")
	gm.roughness = 1.0
	ground.material_override = gm
	add_child(ground)
	var cam := Camera3D.new()
	cam.name = "Cam"
	cam.fov = 32.0
	add_child(cam)
