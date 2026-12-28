extends RefCounted
class_name FishChampionRules

## 佯攻后的进攻路线偏好多段命中，突围路线必须实际减少相邻敌人。
static func route(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> Dictionary:
	return BattleHexCharge.towards(c, u, t, 5, u.cell, {"bonus": 4, "push": 1})


static func charge_target(c: BattleController, u: BattleUnitState, targets: Array, breakout: bool) -> BattleUnitState:
	var adjacent := BattleHexLines.opponents(c, u, BattleHexGrid.neighbors(u.cell)).size()
	if breakout and adjacent < 2:
		return null
	var best: BattleUnitState
	var highest := -INF
	for t in targets:
		if not t is BattleUnitState or t == u:
			continue
		var line := route(c, u, t)
		var end: Vector2i = line.path.back()
		var close := 0
		var count := 0
		for victim in c.get_opposing_units(u):
			if not victim.is_deployed or not victim.is_alive():
				continue
			var position := BattleShoulderAside.projected_position(c, u, victim, line)
			var distance := c.map_data.get_distance(end, position)
			close += int(distance == 1)
			count += int(line.cells.has(victim.cell))
			if WarriorStanceService.has_stance(u):
				count += int(distance <= 2)
		if breakout and close >= adjacent:
			continue
		var value := count - (10 * close if breakout else 0)
		if value > highest or (value == highest and EnemyTargetSelectionService.precedes(c, u, t, best)):
			highest = value
			best = t
	return best


static func cleave(c: BattleController, u: BattleUnitState) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	var count := 0
	for direction in 6:
		var area := BattleHexLines.cells(c.map_data, u.cell, direction, 4, 3)
		var hits := BattleHexLines.opponents(c, u, area).size()
		if hits > count:
			count = hits
			best = area
	return best


static func weight(c: BattleController, u: BattleUnitState, id: StringName, targets: Array, can_keep_three: bool) -> int:
	var last := u.enemy_state.last_move_id
	match id:
		&"champion_charge":
			if last == &"champion_parry":
				return 10
			return 30 if last != id and charge_target(c, u, targets, true) != null else 0
		&"champion_parry":
			return 0 if last == id else 10
		&"champion_double":
			var value := 20 if can_keep_three else 14
			return value / 2 if last == id else value
		&"champion_cleave":
			var victims := BattleHexLines.opponents(c, u, cleave(c, u))
			return 0 if victims.is_empty() else 10 + 14 * int(last == &"champion_double") + 6 * int(victims.size() > 1)
	return 0
