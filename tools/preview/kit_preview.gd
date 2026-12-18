extends Node3D

## The kit-built figures (KitFigure3D) beside Aldric, standing, walking and acting, from
## the front and the back, for checking the models before they go in the game:
##   Godot --path . res://tools/preview/KitPreview.tscn -- --out=C:/some/folder [--set=people]
## The party by default; --set=people for Chapter 1's villagers, brigands and Risen, --set=ch2 for Chapter 2's cast.

const SETS := {
	"party": ["aldric", "elara", "osric", "perrin"],
	"ch2": ["deserter", "deserter_axe", "deserter_bow", "held", "held_f", "tollkeeper", "baker", "physician", "agnes", "merchant", "sick_girl"],
	"people": ["aldric", "brigand", "brigand2", "woman", "gravedigger", "boy", "risen", "risen_f", "sick_man"],
}
## Clips for each pose, by how a figure moves: [stand, walk, act], each [clip, time (fraction)]
const MOVES := {
	"aldric": [["Idle", 0.2], ["Walk", 0.3], ["Sword_Attack", 0.45]],
	"fighter": [["Idle", 0.2], ["Walk", 0.3], ["Sword_Attack", 0.45]],
	"caster": [["Idle", 0.2], ["Walk", 0.3], ["Spell_Simple_Shoot", 0.45]],
	"villager": [["Idle", 0.2], ["Walk", 0.3], ["Idle_Talking", 0.4]],
	"risen": [["Zombie_Idle", 0.3], ["Zombie_Walk_Fwd", 0.3], ["Zombie_Scratch", 0.4]],
	"lying": [["LayToIdle", 0.0], ["LayToIdle", 0.0], ["LayToIdle", 0.0]],
}
const POSES := ["stand", "walk", "act"]

var _out := "user://kit_preview"
var _figs := {}

static func _moves(id: String) -> String:
	if id == "aldric":
		return "aldric"
	var look: Dictionary = KitFigure3D.looks()[id]
	if look.has("lying"):
		return "lying"
	if look.has("moves"):
		return look.moves
	match look.get("weapon", ""):
		"staff":
			return "caster"
		"spear", "axe", "sword":
			return "fighter"
	return "villager" if id != "osric" else "caster"

func _ready() -> void:
	var who: Array = SETS.party
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		if arg.begins_with("--set="):
			who = SETS[arg.substr(6)]
	DirAccess.make_dir_recursive_absolute(_out)
	_stage(who.size())
	var gap := 1.3 if who.size() <= 4 else 1.1
	var x := -gap * (who.size() - 1) / 2.0
	for id in who:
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
		x += gap
		_figs[id] = ap
	for p in POSES.size():
		for id in who:
			var ap: AnimationPlayer = _figs[id]
			var move: Array = MOVES[_moves(id)][p]
			ap.play(move[0], 0.0)
			ap.seek(ap.current_animation_length * float(move[1]), true)
			ap.pause()
			var model: Node = ap.get_parent()
			if model.has_meta("pole"):
				model.get_meta("pole").set_meta("lean", 0.75 if POSES[p] == "act" else 0.0)
		await _shoot(POSES[p], who.size())
	get_tree().quit()

func _shoot(pose: String, n: int) -> void:
	var cam: Camera3D = $Cam
	var far := 7.2 if n <= 4 else 10.5
	for view in [["front", Vector3(0, 1.15, far)], ["back", Vector3(0, 1.3, -far)], ["close", Vector3(0, 1.55, far / 2.0)]]:
		if view[0] == "close" and pose != "stand":
			continue
		cam.look_at_from_position(view[1], Vector3(0, 1.45 if view[0] == "close" else 0.95, 0))
		for i in 4:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [_out, pose, view[0]])

func _stage(n: int) -> void:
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
	plane.size = Vector2(maxf(14.0, n * 1.6), 8)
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
