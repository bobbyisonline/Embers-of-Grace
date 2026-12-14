extends Node

## Live reload for development. While the game runs it watches the project on disk:
##   .gd saved         -> the script is swapped in place; everything keeps its state.
##                        (_ready doesn't rerun: press Ctrl+R if the change is in setup code)
##   .tscn / map JSON  -> the current scene is rebuilt from disk. Story flags, party and
##                        items live in the autoloads and survive; in an area Aldric stays put.
##   dialogue, items,  -> nothing to do: GameState/Dialogue reread these on every use in
##   compendium JSON      DEBUG_MODE, so the next time they're needed they're fresh.
## Ctrl+R rebuilds the current scene by hand.
## Only active with Constants.DEBUG_MODE on and when running from the project folder
## (never in an exported build).

const WATCH_DIRS := ["res://autoload", "res://scripts", "res://scenes", "res://data"]
const WATCH_EXTS := ["gd", "tscn", "json"]
## JSON read fresh on each use, so editing it never needs a rebuild
const READ_ON_USE := ["res://data/dialogue/", "res://data/characters.json",
	"res://data/compendium.json", "res://data/items.json"]
const POLL_SECONDS := 0.4

var _mtimes: Dictionary = {}
var _poll := 0.0
var _toast: Label
var _toast_tween: Tween

func _ready() -> void:
	if not Constants.DEBUG_MODE or OS.has_feature("template"):
		set_process(false)
		set_process_unhandled_input(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_toast()
	for path in _scan():
		_mtimes[path] = FileAccess.get_modified_time(path)
	print("[LiveReload] Watching %d files" % _mtimes.size())

func _process(delta: float) -> void:
	_poll += delta
	if _poll < POLL_SECONDS:
		return
	_poll = 0.0
	var changed: Array = []
	for path in _scan():
		var t := FileAccess.get_modified_time(path)
		if _mtimes.get(path, -1) != t:
			if _mtimes.has(path):
				changed.append(path)
			_mtimes[path] = t
	if not changed.is_empty():
		_apply(changed)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.ctrl_pressed and event.physical_keycode == KEY_R:
		_rebuild_scene("Ctrl+R")
		get_viewport().set_input_as_handled()

# --- Applying changes ------------------------------------------------------

func _apply(changed: Array) -> void:
	var rebuild := false
	var notes: Array = []
	for path in changed:
		var file: String = path.get_file()
		match path.get_extension():
			"gd":
				var err := _swap_script(path)
				notes.append(file if err == OK else "%s (ERROR, kept old code)" % file)
			"tscn":
				ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
				notes.append(file)
				rebuild = true
			"json":
				notes.append(file)
				if not READ_ON_USE.any(func(p): return path.begins_with(p)):
					rebuild = true
	print("[LiveReload] Changed: ", ", ".join(notes))
	if rebuild:
		_rebuild_scene(", ".join(notes))
	else:
		_show("Reloaded " + ", ".join(notes))

func _swap_script(path: String) -> int:
	# A script nothing has loaded yet will be read fresh when it is
	if not ResourceLoader.has_cached(path):
		return OK
	var script := load(path) as GDScript
	if script == null:
		return ERR_CANT_OPEN
	var old_source := script.source_code
	script.source_code = FileAccess.get_file_as_string(path)
	var err := script.reload(true)
	if err != OK:
		push_error("[LiveReload] %s didn't compile; still running the old version" % path)
		script.source_code = old_source
		script.reload(true)
	return err

func _rebuild_scene(reason: String) -> void:
	var tree := get_tree()
	var scene := tree.current_scene
	if scene == null or scene.scene_file_path.is_empty():
		return
	if GameState.is_transitioning:
		# Mid-fade the next scene is about to load from disk anyway
		_show("Reloaded " + reason)
		return
	# Keep Aldric where he's standing (Area reads this when it spawns him)
	var player = scene.get("player")
	if player is Node2D and is_instance_valid(player):
		GameState.pending_position = player.position
	var packed := ResourceLoader.load(scene.scene_file_path, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
	tree.change_scene_to_packed(packed)
	_show("Rebuilt scene: " + reason)

# --- Files -----------------------------------------------------------------

func _scan() -> Array:
	var out: Array = []
	for dir in WATCH_DIRS:
		_scan_dir(dir, out)
	return out

func _scan_dir(dir_path: String, out: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for f in dir.get_files():
		if f.get_extension() in WATCH_EXTS:
			out.append(dir_path.path_join(f))
	for sub in dir.get_directories():
		if not sub.begins_with("."):
			_scan_dir(dir_path.path_join(sub), out)

# --- Toast -----------------------------------------------------------------

func _build_toast() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 128
	add_child(layer)
	_toast = Label.new()
	_toast.position = Vector2(12, 8)
	_toast.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	layer.add_child(_toast)

func _show(text: String) -> void:
	_toast.text = "⟳ " + text
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)
