extends SceneTree

## Turns the WAVs from generate.py into the compact clips the game plays:
##   godot --headless --path . -s tools/voice/pack.gd -- WAV_DIR

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Usage: -s tools/voice/pack.gd -- WAV_DIR")
		quit(1)
		return
	var count := 0
	for file in DirAccess.get_files_at(args[0]):
		if file.get_extension() != "wav":
			continue
		var stream := AudioStreamWAV.load_from_file(args[0].path_join(file), {"compress/mode": 2})
		var err := ResourceSaver.save(stream, "res://assets/voice/%s.res" % file.get_basename(), ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			push_error("%s: %s" % [file, error_string(err)])
		else:
			count += 1
	print("Packed %d voice clips" % count)
	quit()
