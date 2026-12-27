extends RefCounted
class_name AbyssScaleRules

const SINK_RADIUS := 2

## 甲板沉没时只有当前战斗的地形变化，原始部署区保留在布局快照中。
static func is_deck(c: BattleController, cell: Vector2i) -> bool:
	return is_deck_tile(c.map_data, cell, c.surface_state.get_terrain(cell))


static func is_deck_tile(map: BattleMapData, cell: Vector2i, terrain: int) -> bool:
	return map.is_player_deployment_cell(cell) and terrain != BattleSurfaceState.Terrain.ABYSS


static func can_pair(c: BattleController, u: BattleUnitState) -> bool:
	var found := false
	for target in c.get_opposing_units(u):
		if target.is_deployed and target.is_alive():
			if found:
				return true
			found = true
	return false


## 折返目标只在公开时按预计落点评分。经过甲板的加分每条线只计一次。
static func return_target(c: BattleController, u: BattleUnitState, first: BattleUnitState, targets: Array) -> BattleUnitState:
	var origin: Vector2i = BattleHexCharge.towards(c, u, first, 6).path.back()
	var best: BattleUnitState
	var highest := -INF
	for t in targets:
		if t == first or not t is BattleUnitState:
			continue
		var line := BattleHexCharge.towards(c, u, t, 6, origin)
		var score := EnemyTargetSelectionService.score(c, u, t, origin)
		for cell in line.cells:
			if is_deck(c, cell):
				score += 12.0
				break
		score += 6.0 * maxi(0, BattleHexLines.opponents(c, u, line.cells).size() - 1)
		if score > highest or (is_equal_approx(score, highest) and best != null and EnemyTargetSelectionService.precedes(c, u, t, best, origin, origin)):
			best = t
			highest = score
	return best


static func sink_center(c: BattleController, u: BattleUnitState, centers: Array) -> Vector2i:
	var best := BattleHexGrid.INVALID_CELL
	var count := -1
	var threat := -INF
	var direct := false
	var adjacent := -1
	for cell in centers:
		var victims := BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, SINK_RADIUS))
		var occupant := c.get_unit_at_cell(cell)
		var hit := occupant != null and victims.has(occupant)
		var target: Variant = occupant if hit else EnemyTargetSelectionService.select(c, u, victims)
		var score := EnemyTargetSelectionService.score(c, u, target) if target != null else -INF
		var neighbors := 0
		for other in BattleHexGrid.neighbors(cell):
			neighbors += int(is_deck(c, other))
		# 同样能震到多人时优先咬有敌人的甲板，仍允许预告空格。
		var better := hit if hit != direct else (score > threat or (score == threat and neighbors > adjacent))
		if victims.size() > count or (victims.size() == count and better):
			direct = hit
			count = victims.size()
			threat = score
			adjacent = neighbors
			best = cell
	return best


static func hide_score(c: BattleController, u: BattleUnitState, cell: Vector2i) -> float:
	var score := 0.0
	for neighbor in BattleHexGrid.neighbors(cell):
		if c.surface_state.get_terrain(neighbor) == BattleSurfaceState.Terrain.ABYSS:
			score += 2.0
	var distance := 999
	for t in c.get_opposing_units(u):
		if not t.is_deployed:
			continue
		distance = mini(distance, c.map_data.get_distance(t.cell, cell))
		if BattleHexLines.through(c.map_data, cell, t.cell, 6).has(t.cell):
			score += 1.0
	return score + (5.0 if distance in [4, 5] else 0.0)


## 是否发动只由付款决定。预测斩杀的收益仅用于选招、选人，后续治疗不会取消施咒。
static func gluttony_weight(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> int:
	if t.has_status("tenacity") or GuardStatus.receiver(c, u, t, true) != t or t.is_stealthed():
		return 0
	var threshold := floori(t.get_max_health() * 0.25)
	var health := t.get_current_health()
	if health <= threshold:
		return 500
	var damage := AdventureBattleDangerService.scale_damage(u.get_attack(), u, {"target": t})
	var defense := t.get_damage_reduction({"controller": c, "source": u, "strike": true}) + t.get_armor_stacks()
	var expected := health - (0 if t.has_status("block") else maxi(0, damage - defense))
	if expected > threshold:
		return 0
	return 500 if threshold + 1 - expected >= 5 else 100


static func gluttony_target(c: BattleController, u: BattleUnitState, targets: Array) -> BattleUnitState:
	var best: BattleUnitState
	var highest := 0
	for t in targets:
		var value := gluttony_weight(c, u, t)
		if value > highest or (value == highest and best != null and EnemyTargetSelectionService.precedes(c, u, t, best)):
			highest = value
			best = t
	return best


static func weight(c: BattleController, u: BattleUnitState, id: StringName, targets: Array, base: float) -> float:
	if u.is_stealthed():
		return 10.0 if id in [&"abyss_charge", &"abyss_sink"] else 0.0
	var enhanced := false
	match id:
		&"abyss_charge":
			var t := EnemyTargetSelectionService.select(c, u, targets) as BattleUnitState
			if t == null:
				return 0.0
			enhanced = BattleHexLines.opponents(c, u, BattleHexCharge.towards(c, u, t, 6).cells).size() >= 2
		&"abyss_sink":
			var cell := sink_center(c, u, targets)
			enhanced = BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cell, SINK_RADIUS)).size() >= 2
		&"abyss_hunt":
			for t in targets:
				if EnemyTendencyRules.health_ratio(t) <= 0.5:
					enhanced = true
					break
		&"abyss_hide":
			return 20.0 if BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(u.cell, 2)).size() >= 2 else 10.0
		&"abyss_gluttony":
			var chosen := gluttony_target(c, u, targets)
			return gluttony_weight(c, u, chosen) if chosen != null else 0.0
	return (base + (5.0 if enhanced else 0.0)) * (0.5 if u.enemy_state.last_move_id == id else 1.0)
