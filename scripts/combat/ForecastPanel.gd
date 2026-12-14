extends PanelContainer
class_name ForecastPanel

## What will happen if you attack (or heal) the unit under the cursor:
##
##        Aldric       ·      Risen
##     28 → 25         HP     14 → 0
##       7 ×2         Dmg       3
##       100%         Hit      88%
##        10%         Crit      0%
##
## Built from CombatMath.forecast, so it never disagrees with the real fight.

var _grid: GridContainer
var _note: Label

static func create() -> ForecastPanel:
	var p := ForecastPanel.new()
	p.add_theme_stylebox_override("panel", PaperArt.vellum(24))
	p.theme = MenuStyle.theme()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	p.add_child(box)
	p._grid = GridContainer.new()
	p._grid.columns = 3
	p._grid.add_theme_constant_override("h_separation", 22)
	p._grid.add_theme_constant_override("v_separation", 1)
	box.add_child(p._grid)
	p._note = MenuStyle.label("", 14, MenuStyle.MUTED)
	p._note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(p._note)
	p.hide()
	return p

func show_attack(attacker: Unit, defender: Unit, gm: GridManager) -> void:
	var f := CombatMath.forecast(attacker, defender, gm)
	var hp := CombatMath.worst_case_hp(attacker, defender, f)
	var a := attacker.stats
	var d := defender.stats
	_clear()
	_row(a.unit_name, "", d.unit_name, true)
	_row("%d → %d" % [a.current_hp, hp.atk], "HP", "%d → %d" % [d.current_hp, hp.def])
	_row(_dmg(f.atk), "Dmg", _dmg(f.def) if f.def.counters else "—")
	_row("%d%%" % f.atk.hit, "Hit", "%d%%" % f.def.hit if f.def.counters else "—")
	_row("%d%%" % f.atk.crit, "Crit", "%d%%" % f.def.crit if f.def.counters else "—")
	var notes: Array = []
	if not f.def.counters:
		notes.append("%s can't strike back" % d.unit_name)
	var t := CombatMath.terrain_bonus(gm, defender.grid_position)
	if t.def > 0 or t.avoid > 0:
		notes.append("%s: DEF +%d, avoid +%d" % [t.name, t.def, t.avoid])
	_note.text = "\n".join(notes)
	_note.visible = not notes.is_empty()
	_place()
	show()

func show_heal(healer: Unit, target: Unit, amount: int) -> void:
	var s := target.stats
	_clear()
	_row(healer.stats.unit_name, "", s.unit_name, true)
	_row("", "Heal", "+%d" % min(amount, s.max_hp - s.current_hp))
	_row("", "HP", "%d → %d" % [s.current_hp, min(s.max_hp, s.current_hp + amount)])
	_note.text = "Costs %d Grace (%d left)" % [Constants.GRACE_COST_HEAL, healer.stats.grace_points]
	_note.visible = true
	_place()
	show()

func _dmg(s: Dictionary) -> String:
	return "%d ×%d" % [s.damage, s.count] if s.count > 1 else str(s.damage)

func _row(left: String, mid: String, right: String, names := false) -> void:
	for i in 3:
		var text: String = [left, mid, right][i]
		var l: Label
		if names and i != 1:
			l = MenuStyle.label(text, 18, Unit.PARTY_COLOR.darkened(0.45) if i == 0 else MenuStyle.RUBRIC)
		else:
			l = MenuStyle.label(text, 17 if i != 1 else 14, MenuStyle.INK if i != 1 else MenuStyle.MUTED)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = 40 if i == 1 else 110
		_grid.add_child(l)

func _clear() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()

## Bottom centre, above the hint line
func _place() -> void:
	reset_size()
	await get_tree().process_frame
	var view := get_viewport_rect().size
	position = Vector2((view.x - size.x) / 2.0, view.y - size.y - 46.0)
