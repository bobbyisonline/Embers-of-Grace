extends Node

## Opens every exploration area in 3D (AreaView3D) and saves screenshots: as it opens,
## and after Aldric has walked a little way (his followers behind him). Prints how long
## each took to build. Run:
##   Godot --path . res://tools/preview/Area3DPreview.tscn -- --out=C:/some/folder [--only=ashby] [--at=25,7]

const AREAS := ["ditch_road", "ashby", "river_road", "staithe", "chapel", "tollhouse"]

var _out := "user://area3d_preview"
var _only := ""
var _at := Vector2.INF       # --at=x,y: stand Aldric on this tile and shoot (no walking)

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		if arg.begins_with("--only="):
			_only = arg.substr(7)
		if arg.begins_with("--at="):
			var xy := arg.substr(5).split(",")
			_at = Vector2(float(xy[0]), float(xy[1]))
	DirAccess.make_dir_recursive_absolute(_out)
	await get_tree().process_frame
	for id in AREAS:
		if _only != "" and id != _only:
			continue
		await _area(id)
	get_tree().quit()

func _area(id: String) -> void:
	GameState.current_area_id = id
	GameState.current_spawn = "start"
	# Skip the arrival talk and title card, so Aldric can walk
	var data: Dictionary = GameState.load_json("res://data/areas/%s.json" % id)
	for entry in data.get("on_enter", []):
		if entry.has("once"):
			GameState.set_flag(entry.once)
	GameState.set_flag("visited_" + id)
	var ready := "kept or built ahead" if AreaView3D._cache.has(id) else ("being built ahead" if AreaView3D._task_id == id and AreaView3D._task != -1 else "cold")
	var t0 := Time.get_ticks_msec()
	var area: Node = load(GameState.AREA_SCENE).instantiate()
	get_tree().root.add_child(area)
	get_tree().current_scene = area
	print("[area3d_preview] %s: opened in %d ms (%s)" % [id, Time.get_ticks_msec() - t0, ready])
	await get_tree().create_timer(2.5).timeout
	_shot(id, "open")
	var p: Player = area.player
	p.frozen = false
	if _at != Vector2.INF:
		p.position = (_at + Vector2(0.5, 0.5)) * AreaView3D.TILE
		p.camera.reset_smoothing()
		await get_tree().create_timer(1.5).timeout
		_shot(id, "at")
		get_tree().quit()
		return
	var start := p.position
	for dir in ["move_right", "move_down"]:
		Input.action_press(dir)
		await get_tree().create_timer(0.7).timeout
		if dir == "move_right":
			_shot(id, "walking")
		Input.action_release(dir)
	await get_tree().create_timer(1.2).timeout
	if not is_instance_valid(area):
		print("[area3d_preview] %s: walked out (a door or the edge)" % id)
		return
	print("[area3d_preview] %s: walked %s -> %s" % [id, start, p.position])
	_shot(id, "walked")
	area.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _shot(id: String, what: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s_%s.png" % [_out, id, what])
