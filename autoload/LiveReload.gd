extends Node

## Live reload for development. While the game runs it watches the project on disk:
##   .gd saved         -> once it compiles and nothing is mid-action, the script is swapped
##                        in place; everything keeps its state.
##                        (_ready doesn't rerun: press Ctrl+R if the change is in setup code)
##   .tscn / map JSON  -> the current scene is rebuilt from disk. Story flags, party and
##                        items live in the autoloads and survive; in an area Aldric stays put.
##   dialogue, items,  -> nothing to do: GameState/Dialogue reread these on every use in
##   compendium JSON      DEBUG_MODE, so the next time they're needed they're fresh.
## Ctrl+R rebuilds the current scene by hand, taking any waiting scripts with it. (Not
## during a close-up, which takes every key; the scripts go in when it ends.)
##
## Scripts have to wait because of how GDScript reloads:
##   - it cancels the script's suspended awaits, so whatever awaited them waits forever.
##     Swaps are held while anything is playing out (_is_busy).
##   - a failed reload breaks the script, and putting the old source back doesn't always
##     mend it. Saves are compiled in a second Godot first (CHECKER).
##   - a script that reloads itself crashes Godot. Changes to this file need a restart.
## Only active with Constants.DEBUG_MODE on and when running from the project folder
## (never in an exported build).

const WATCH_DIRS := ["res://autoload", "res://scripts", "res://scenes", "res://data"]
const WATCH_EXTS := ["gd", "tscn", "json"]
## JSON read fresh on each use, so editing it never needs a rebuild
const READ_ON_USE := ["res://data/dialogue/", "res://data/characters.json",
	"res://data/compendium.json", "res://data/items.json"]
const POLL_SECONDS := 0.4
const CHECKER := "res://tools/live_reload/check_scripts.gd"
const CHECK_TIMEOUT := 30.0
## Quiet time needed before a swap: short awaits outlive the action that started them
## (a unit fading out as it dies, a damage number, the fade into a scene)
const SETTLE_SECONDS := 1.2

var _mtimes: Dictionary = {}
var _poll := 0.0
var _scripts: Dictionary = {}     # path -> script, held so there's always working code to keep
var _pending: Array[String] = []  # saved scripts not swapped in yet
var _checking: Dictionary = {}    # path -> source being compiled by the checker
var _checked: Dictionary = {}     # path -> source that compiled, waiting to be swapped in
var _needs_check := false
var _check_pid := -1
var _check_log := ""
var _check_time := 0.0
var _quiet_time := 0.0
var _told_waiting := false
var _toast: Label
var _toast_tween: Tween

func _ready() -> void:
	# The checker is a whole Godot, autoloads included: it mustn't watch anything itself
	if not Constants.DEBUG_MODE or OS.has_feature("template") or CHECKER in OS.get_cmdline_args():
		set_process(false)
		set_process_unhandled_input(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_toast()
	for path in _scan():
		_mtimes[path] = FileAccess.get_modified_time(path)
		if path.get_extension() == "gd":
			_scripts[path] = load(path)
	_check_log = ProjectSettings.globalize_path("user://live_reload_check_%d.log" % OS.get_process_id())
	print("[LiveReload] Watching %d files" % _mtimes.size())

func _process(delta: float) -> void:
	_quiet_time = 0.0 if _is_busy() else _quiet_time + delta
	if _check_pid != -1:
		_check_time += delta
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
	elif _check_pid != -1:
		_poll_check()
	elif _needs_check:
		_start_check()      # a poll after the last save, so files saved together go together
	elif not _checked.is_empty():
		if _quiet_time >= SETTLE_SECONDS:
			_swap_checked()
		elif not _told_waiting:
			_told_waiting = true
			var waiting := "%s: waiting for the action to finish" % _names(_pending)
			print("[LiveReload] ", waiting)
			_show(waiting)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.ctrl_pressed and event.physical_keycode == KEY_R:
		# The rebuild throws away the scene's awaits anyway. Dialogue's and a transition's
		# live in autoloads and outlast it, so during those the scripts still wait.
		if not _checked.is_empty() and not Dialogue.is_active and not GameState.is_transitioning:
			_swap_checked()
		_rebuild_scene("Ctrl+R")
		get_viewport().set_input_as_handled()

# --- Applying changes ------------------------------------------------------

func _apply(changed: Array) -> void:
	var rebuild := false
	var notes: Array = []
	for path in changed:
		match path.get_extension():
			"gd":
				_queue_script(path)
			"tscn":
				ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
				notes.append(path.get_file())
				rebuild = true
			"json":
				notes.append(path.get_file())
				if not READ_ON_USE.any(func(p): return path.begins_with(p)):
					rebuild = true
	if notes.is_empty():
		return
	print("[LiveReload] Changed: ", ", ".join(notes))
	if rebuild:
		_rebuild_scene(", ".join(notes))
	else:
		_show("Reloaded " + ", ".join(notes))

# --- Scripts: queue, check, swap -------------------------------------------

func _queue_script(path: String) -> void:
	if path == (get_script() as Script).resource_path:
		push_warning("[LiveReload] LiveReload.gd changed: restart the game to apply it")
		_show("LiveReload.gd changed: restart the game to apply it")
		return
	if path not in _pending:
		_pending.append(path)
	_recheck()

func _recheck() -> void:
	_end_check()
	_checked.clear()
	_told_waiting = false
	_needs_check = true

func _start_check() -> void:
	_needs_check = false
	_pending.assign(_pending.filter(func(p): return FileAccess.file_exists(p)))
	if _pending.is_empty():
		return
	_checking.clear()
	for path in _pending:
		_checking[path] = FileAccess.get_file_as_string(path)
	# Every script, as an edit can break the ones that use it; the edited ones first, so
	# the first error reported is the one that matters
	var paths: Array = _pending.duplicate()
	for path in _scan():
		if path.get_extension() == "gd" and path not in paths:
			paths.append(path)
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", _check_log, "-s", CHECKER, "--"])
	args.append_array(PackedStringArray(paths))
	_check_time = 0.0
	_check_pid = OS.create_process(OS.get_executable_path(), args)
	if _check_pid == -1:
		_reject("couldn't start Godot to check it")

func _poll_check() -> void:
	if OS.is_process_running(_check_pid):
		if _check_time > CHECK_TIMEOUT:
			_end_check()
			_reject("the compile check timed out")
		return
	var code := OS.get_process_exit_code(_check_pid)
	_check_pid = -1
	if code == 0:
		_checked = _checking.duplicate()
	else:
		_reject(_first_error())
	DirAccess.remove_absolute(_check_log)

func _end_check() -> void:
	if _check_pid != -1 and OS.is_process_running(_check_pid):
		OS.kill(_check_pid)
	_check_pid = -1

## Nothing has been touched yet, so the old code carries on. The next save tries again.
func _reject(why: String) -> void:
	push_error("[LiveReload] Kept old code for %s: %s" % [_names(_pending), why])
	_show("ERROR, kept old code: %s\n%s" % [_names(_pending), why])

func _first_error() -> String:
	var lines := FileAccess.get_file_as_string(_check_log).split("\n")
	for i in lines.size():
		if lines[i].begins_with("SCRIPT ERROR:"):
			var at := lines[i + 1].get_slice("(", 1).trim_suffix(")") if i + 1 < lines.size() else ""
			return "%s %s" % [lines[i].trim_prefix("SCRIPT ERROR: ").strip_edges(), at]
	return "it doesn't compile"

func _swap_checked() -> void:
	for path in _checked:
		if FileAccess.get_file_as_string(path) != _checked[path]:
			_recheck()      # saved again since it was checked
			return
	var changed: Array = []
	for path in _checked:
		# A script nothing has loaded yet will be read fresh when it is
		if not _scripts.has(path) and ResourceLoader.has_cached(path):
			_scripts[path] = load(path)
		if _scripts.has(path):
			_scripts[path].source_code = _checked[path]
			changed.append(_scripts[path])
	var failed: Array = []
	for script in _with_subclasses(changed):
		if script.reload(true) != OK:
			failed.append(script)
	# One saved script can need another's new code, so give those that failed another go
	failed = failed.filter(func(s): return s.reload(true) != OK)
	var names := _names(_pending)
	_pending.clear()
	_checked.clear()
	_told_waiting = false
	if failed.is_empty():
		print("[LiveReload] Changed: ", names)
		_show("Reloaded " + names)
	else:
		var broken := _names(failed.map(func(s): return s.resource_path))
		push_error("[LiveReload] Couldn't swap in %s: restart the game" % broken)
		_show("Couldn't swap in %s: restart the game" % broken)

## The changed scripts and any that extend them (their compiled code depends on the
## base's layout), bases first
func _with_subclasses(changed: Array) -> Array:
	var ranked: Array = []
	for script in _scripts.values():
		var depth := 0
		var affected := false
		var s: Script = script
		while s != null:
			affected = affected or s in changed
			depth += 1
			s = s.get_base_script()
		if affected:
			ranked.append([depth, script])
	ranked.sort_custom(func(a, b): return a[0] < b[0])
	return ranked.map(func(r): return r[1])

## Is anything suspended in an await that has to finish? Read from the states the game
## already keeps; get() because only some scenes have each one.
func _is_busy() -> bool:
	if GameState.is_transitioning or Dialogue.is_active:
		return true
	var scene := get_tree().current_scene
	if scene == null:
		return true
	if scene.scene_file_path == GameState.CUTSCENE_SCENE:
		return true         # one long chain of awaits from start to end
	var combat = scene.get("combat_state")
	if is_instance_valid(combat):
		if scene.get("_awaiting_retry"):
			return false
		return combat.turn_number == 0 or combat.battle_over or combat.input_locked \
				or combat.current_phase != Constants.TurnPhase.PLAYER \
				or combat.current_state in [Constants.ActionState.MOVING,
					Constants.ActionState.ATTACKING, Constants.ActionState.ANIMATING]
	if scene.get("busy"):
		return true         # an area running an event
	var player = scene.get("player")
	return is_instance_valid(player) and player.get("frozen") == true

func _names(paths: Array) -> String:
	return ", ".join(paths.map(func(p): return p.get_file()))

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
