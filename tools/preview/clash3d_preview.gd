extends Node

## Plays 3D clash and heal scenes from the real Chapter 1 battles and saves
## screenshots, for checking ClashScene3D and HealScene3D without playing up to them:
##   Godot --path . res://tools/preview/Clash3DPreview.tscn -- --out=C:/some/folder
## Add --only=heal (or --only=fight, or --only=<number in FIGHTS>) to play just those. Each is shot every 0.2 s;
## the game quits when they're done.

const FIGHTS := [
	# battle, attacker (party index), defender (enemy index)
	["ditch_road", 0, 0],
	["ditch_road", 0, 1],
	["nightfall", 0, 0],
	["nightfall", 1, 5],
	["nightfall", 1, 0],     # a Risen claws back at Elara
	# battle, "heal", healer (party index), patient (party index)
	["nightfall", "heal", 1, 0],
	["nightfall", "heal", 1, 1],
]

var _out := "user://clash3d_preview"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.substr(7)
	DirAccess.make_dir_recursive_absolute(_out)
	await get_tree().process_frame
	for i in FIGHTS.size():
		var heal: bool = FIGHTS[i][1] is String
		if (only == "heal" and not heal) or (only == "fight" and heal) or (only.is_valid_int() and i != int(only)):
			continue
		await _fight(i, FIGHTS[i])
	get_tree().quit()

func _fight(n: int, spec: Array) -> void:
	GameState.current_battle_id = spec[0]
	var battle: Node = load(GameState.BATTLE_SCENE).instantiate()
	get_tree().root.add_child(battle)
	get_tree().current_scene = battle
	battle.config.erase("intro")
	await get_tree().create_timer(1.2).timeout
	var done := [false]
	if spec[1] is String:
		var healer: Unit = battle.player_units[spec[2]]
		var hurt: Unit = battle.player_units[spec[3]]
		hurt.stats.current_hp = maxi(1, hurt.stats.current_hp - 9)
		var amount := mini(8, hurt.stats.max_hp - hurt.stats.current_hp)
		var heal := func() -> void:
			await battle.play_heal(healer, hurt, amount)
			done[0] = true
		heal.call()
		await _shoot(n, spec[0] + "_heal", done)
		battle.queue_free()
		await get_tree().process_frame
		return
	var a: Unit = battle.player_units[spec[1]]
	var d: Unit = battle.enemy_units[spec[2]]
	d.grid_position = a.grid_position + Vector2i(1, 0)   # side by side, for a melee
	var gm: GridManager = battle.grid_manager
	var f := CombatMath.forecast(a, d, gm)
	var events := CombatMath.resolve(a, d, f)
	var run := func() -> void:
		await battle.play_clash(a, d, f, events)
		done[0] = true
	run.call()
	await _shoot(n, spec[0], done)
	battle.queue_free()
	await get_tree().process_frame

func _shoot(n: int, name: String, done: Array) -> void:
	var shot := 0
	while not done[0] and shot < 60:
		await get_tree().create_timer(0.2).timeout
		get_viewport().get_texture().get_image().save_png("%s/%d_%s_%02d.png" % [_out, n, name, shot])
		shot += 1
