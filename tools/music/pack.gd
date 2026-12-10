extends SceneTree

## Turns the WAVs from compose.py into the compact looping tracks the game plays:
##   godot --headless --path . -s tools/music/pack.gd -- WAV_DIR

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Usage: -s tools/music/pack.gd -- WAV_DIR")
		quit(1)
		return
	for file in DirAccess.get_files_at(args[0]):
		if file.get_extension() != "wav":
			continue
		# compress/mode 2 is QOA: about a fifth of the size, cheap to decode
		var stream := AudioStreamWAV.load_from_file(args[0].path_join(file), {"compress/mode": 2})
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(round(stream.get_length() * stream.mix_rate))
		var out := "res://assets/music/%s.res" % file.get_basename()
		var err := ResourceSaver.save(stream, out, ResourceSaver.FLAG_COMPRESS)
		print("%s  %.1fs  loop_end %d  %s" % [out, stream.get_length(), stream.loop_end, error_string(err)])
	quit()
