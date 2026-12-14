class_name CombatMath

## The rules of a fight, in one place. Attacks, the forecast panel and the enemy AI all
## ask this, so what the forecast promises is exactly what happens.
##
## One strike:
##   damage = attacker STR + weapon might - (defender DEF + terrain DEF)    (never below 0)
##   hit %  = 100 - (defender dodge + terrain avoid)                        (0..100)
##   crit % = attacker crit; a critical hit deals triple damage
## An exchange (when someone attacks):
##   1. the attacker strikes
##   2. the defender strikes back, if the attacker stands within its weapon's range
##      (healers never strike back)
##   3. whoever is DOUBLE_SPEED_GAP or more SPD faster strikes a second time
## The exchange stops the moment either side falls.

const DOUBLE_SPEED_GAP := 4
const CRIT_MULTIPLIER := 3

static func distance(a: Vector2i, b: Vector2i) -> int:
	return abs(a.x - b.x) + abs(a.y - b.y)

## Defense and avoid that standing on `cell` gives
static func terrain_bonus(gm: GridManager, cell: Vector2i) -> Dictionary:
	var c := gm.get_cell(cell)
	if c == null:
		return {"def": 0, "avoid": 0, "name": ""}
	return {"def": c.defense_bonus, "avoid": c.avoid_bonus, "name": terrain_name(c.terrain_type)}

static func terrain_name(terrain: int) -> String:
	return str(Constants.TerrainType.keys()[terrain]).capitalize().replace("_", " ")

## Can `unit` hurt anyone at all? (Elara's staff heals; it doesn't strike)
static func can_strike(unit: Unit) -> bool:
	return not unit.stats.has_grace

## Is `target_cell` within `unit`'s weapon range when `unit` stands on `from_cell`?
static func in_range(unit: Unit, from_cell: Vector2i, target_cell: Vector2i) -> bool:
	var d := distance(from_cell, target_cell)
	return d >= 1 and d <= unit.stats.attack_range

## One strike by `attacker` (standing on a_cell) against `defender` (standing on d_cell)
static func strike(attacker: Unit, defender: Unit, gm: GridManager, a_cell: Vector2i, d_cell: Vector2i) -> Dictionary:
	var t := terrain_bonus(gm, d_cell)
	var s := attacker.stats
	var damage: int = max(0, s.strength + s.might - (defender.stats.defense + t.def))
	var hit: int = clampi(100 - (defender.stats.dodge_chance + t.avoid), 0, 100)
	var crit: int = clampi(s.crit_chance, 0, 100)
	return {"damage": damage, "hit": hit, "crit": crit}

static func doubles(fast: Unit, slow: Unit) -> bool:
	return fast.stats.speed >= slow.stats.speed + DOUBLE_SPEED_GAP

## Everything about `attacker` attacking `defender`, with the attacker standing on `a_cell`
## (its own cell unless given; the AI asks about cells it could move to).
## Returns {"atk": strike + "count", "def": strike + "count", "sequence": ["atk", "def", ...]}
static func forecast(attacker: Unit, defender: Unit, gm: GridManager, a_cell: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	if a_cell == Vector2i(-1, -1):
		a_cell = attacker.grid_position
	var d_cell := defender.grid_position
	var atk := strike(attacker, defender, gm, a_cell, d_cell)
	var def := strike(defender, attacker, gm, d_cell, a_cell)
	var counters := can_strike(defender) and in_range(defender, d_cell, a_cell)
	var sequence: Array = ["atk"]
	if counters:
		sequence.append("def")
	if doubles(attacker, defender):
		sequence.append("atk")
	elif counters and doubles(defender, attacker):
		sequence.append("def")
	atk["count"] = sequence.count("atk")
	def["count"] = sequence.count("def")
	def["counters"] = counters
	return {"atk": atk, "def": def, "sequence": sequence}

## HP each side would have left if every strike landed (crits aside), playing the
## sequence in order so nobody strikes after falling
static func worst_case_hp(attacker: Unit, defender: Unit, f: Dictionary) -> Dictionary:
	var hp := {"atk": attacker.stats.current_hp, "def": defender.stats.current_hp}
	for side in f.sequence:
		var other := "def" if side == "atk" else "atk"
		if hp[side] <= 0 or hp[other] <= 0:
			break
		hp[other] = max(0, hp[other] - f[side].damage)
	return hp

## Chance (0..1) that the attacker's strikes bring the defender down, crits aside
static func kill_chance(defender: Unit, f: Dictionary) -> float:
	var dmg: int = f.atk.damage
	if dmg <= 0:
		return 0.0
	var needed := int(ceil(float(defender.stats.current_hp) / dmg))
	var p: float = f.atk.hit / 100.0
	match [f.atk.count, needed]:
		[1, 1]: return p
		[2, 1]: return 1.0 - (1.0 - p) * (1.0 - p)
		[2, 2]: return p * p
	return 0.0

## Average damage the attacker deals and takes back over the exchange (for the AI)
static func expected(defender: Unit, f: Dictionary) -> Dictionary:
	var dealt: float = min(defender.stats.current_hp, f.atk.damage * f.atk.count * f.atk.hit / 100.0)
	# A defender that falls to the first strike never strikes back
	var survives: float = 1.0 - (f.atk.hit / 100.0 if f.atk.damage >= defender.stats.current_hp else 0.0)
	var taken: float = f.def.damage * f.def.count * f.def.hit / 100.0 * survives
	return {"dealt": dealt, "taken": taken}

## Roll a whole exchange ahead of time, so it can be shown either on the map or in the
## close-up clash scene and come out the same. Returns one event per strike thrown:
##   {"side": "atk"|"def", "hit": bool, "crit": bool, "damage": int,
##    "atk_hp": int, "def_hp": int}   (both sides' HP after that strike)
## Stops after a strike that brings someone down.
static func resolve(attacker: Unit, defender: Unit, f: Dictionary) -> Array:
	var hp := {"atk": attacker.stats.current_hp, "def": defender.stats.current_hp}
	var units := {"atk": attacker, "def": defender}
	var events: Array = []
	for side in f.sequence:
		var other := "def" if side == "atk" else "atk"
		if hp.atk <= 0 or hp.def <= 0:
			break
		var s: Dictionary = f[side]
		var e := {"side": side, "hit": randf() * 100.0 < s.hit, "crit": false, "damage": 0}
		if e.hit:
			e.crit = randf() * 100.0 < s.crit
			var dmg: int = s.damage * (CRIT_MULTIPLIER if e.crit else 1)
			# Tutorial fights: the party is left standing at 1 HP at worst
			if units[other].has_meta("cannot_fall"):
				dmg = min(dmg, hp[other] - 1)
			e.damage = dmg
			hp[other] = max(0, hp[other] - dmg)
		e["atk_hp"] = hp.atk
		e["def_hp"] = hp.def
		events.append(e)
	return events
