extends Node

## Music and voice playback. Autoloaded as "Sound".
##
##   Sound.play_music("ashby")   crossfade to a track; does nothing if it's already playing
##   Sound.play_music("")        fade to silence
##   Sound.play_voice("Aldric", "Go home, lads.")   play the recording of a line, if there is one
##
## Music:  assets/music/<id>, named by "music" in data/areas, battles and cutscenes.
## Voices: assets/voice/<speaker>_<code>, see voice_key(). A line without a recording is silent,
##         so voices can be added a few at a time, and a reworded line never plays an old take.
## Press O in the game for volume sliders. Volumes are remembered in user://settings.cfg.

const MUSIC_DIR := "res://assets/music/"
const VOICE_DIR := "res://assets/voice/"
## First match wins, so dropping in a recorded .ogg replaces a generated .res
const EXTENSIONS := ["ogg", "mp3", "wav", "res"]
const SETTINGS_PATH := "user://settings.cfg"
const DEFAULT_VOLUME := {"Music": 0.7, "Voice": 1.0}
const FADE_SECONDS := 1.6
const SILENT_DB := -60.0
const DUCK_DB := -8.0   # music drops this much under a voice

var current_music: String = ""

var _players: Array[AudioStreamPlayer] = []
var _active: int = 0
var _fade: Tween
var _duck: Tween
var _voice: AudioStreamPlayer
var _volumes: Dictionary = DEFAULT_VOLUME.duplicate()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Music -> MusicDuck -> Master: the sliders set "Music", voices lower "MusicDuck"
	_add_bus("MusicDuck", "Master")
	_add_bus("Music", "MusicDuck")
	_add_bus("Voice", "Master")
	for i in 2:
		_players.append(_add_player("Music"))
	_voice = _add_player("Voice")
	_voice.finished.connect(func(): _set_ducked(false))
	_load_settings()
	add_child(SoundPanel.new())

func _add_bus(bus_name: String, send: String) -> void:
	var i := AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, send)

func _add_player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p

func _find(base_path: String) -> AudioStream:
	for ext in EXTENSIONS:
		var path := "%s.%s" % [base_path, ext]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null

# --- Music -----------------------------------------------------------------

func play_music(id: String, seconds: float = FADE_SECONDS) -> void:
	if id == current_music:
		return
	var stream: AudioStream = null
	if id != "":
		stream = _find(MUSIC_DIR + id)
		if stream == null:
			push_warning("[Sound] No music track '%s' in %s" % [id, MUSIC_DIR])
	current_music = id
	if stream:
		_make_loop(stream)

	if _fade:
		_fade.kill()
	_fade = create_tween().set_parallel(true)
	var old := _players[_active]
	_active = 1 - _active
	var new := _players[_active]
	new.stop()
	if old.playing:
		_fade.tween_property(old, "volume_db", SILENT_DB, seconds * 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_fade.tween_callback(old.stop).set_delay(seconds * 1.6)
	if stream:
		new.stream = stream
		new.volume_db = -30.0
		new.play()
		_fade.tween_property(new, "volume_db", 0.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	elif not old.playing:
		_fade.kill()

## Start the music named by an area, battle or cutscene. No "music" key: keep what's playing.
func play_music_for(data: Dictionary) -> void:
	if data.has("music"):
		play_music(data.music)

func _make_loop(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		if stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = int(round(stream.get_length() * stream.mix_rate))
	elif "loop" in stream:
		stream.loop = true

# --- Voice -----------------------------------------------------------------

## File name (without extension) for a line's recording, e.g. "aldric_3f9c21ab"
static func voice_key(speaker: String, text: String) -> String:
	return "%s_%s" % [speaker.to_snake_case().replace(" ", "_"), text.md5_text().substr(0, 8)]

func play_voice(speaker: String, text: String) -> void:
	stop_voice()
	var stream := _find(VOICE_DIR + voice_key(speaker, text))
	if stream == null:
		return
	_voice.stream = stream
	_voice.play()
	_set_ducked(true)

func stop_voice() -> void:
	if _voice.playing:
		_voice.stop()
		_set_ducked(false)

func voice_seconds_left() -> float:
	return _voice.stream.get_length() - _voice.get_playback_position() if _voice.playing else 0.0

func _set_ducked(ducked: bool) -> void:
	var bus := AudioServer.get_bus_index("MusicDuck")
	if _duck:
		_duck.kill()
	_duck = create_tween()
	_duck.tween_method(func(db: float): AudioServer.set_bus_volume_db(bus, db),
		AudioServer.get_bus_volume_db(bus), DUCK_DB if ducked else 0.0, 0.2 if ducked else 0.7)

# --- Volume ----------------------------------------------------------------

func get_volume(bus: String) -> float:
	return _volumes[bus]

func set_volume(bus: String, value: float) -> void:
	_volumes[bus] = clampf(value, 0.0, 1.0)
	var i := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(i, _volumes[bus] <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(_volumes[bus], 0.001)))

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	for bus in _volumes:
		cfg.set_value("volume", bus, _volumes[bus])
	cfg.save(SETTINGS_PATH)

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)   # fine if there isn't one yet
	for bus in DEFAULT_VOLUME:
		set_volume(bus, float(cfg.get_value("volume", bus, DEFAULT_VOLUME[bus])))
