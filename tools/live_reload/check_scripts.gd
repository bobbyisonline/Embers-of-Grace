extends SceneTree

## Run by autoload/LiveReload.gd in a second, headless Godot: exits with 1 if any script
## it's given doesn't compile. It can't be done inside the game, because a failed
## GDScript.reload() breaks the script that's running.

func _initialize() -> void:
	var failed := false
	for path in OS.get_cmdline_user_args():
		var script := load(path) as GDScript
		if script == null or not script.can_instantiate():
			failed = true
	quit(1 if failed else 0)
