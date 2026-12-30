extends RefCounted
class_name BattleStandard

## 战旗状态由携带武器与场上物件确定。拾旗保存剩余生命，毁旗后留在佩剑形态。
const AURA_RADIUS := 3


static func placed(c: BattleController, u: BattleUnitState) -> BattleObjectState:
	for flag in c.battle_objects:
		if flag.definition.kind == BattleObjectDefinition.Kind.BATTLE_STANDARD and flag.owner == u and flag.is_active():
			return flag
	return null


static func is_carrier(u: BattleUnitState) -> bool:
	return u.enemy_state != null and u.enemy_state.enemy_data.archetype_id == &"standard_bearer" \
		and u.enemy_state.active_weapon_index == 0 and u.is_alive() and u.is_deployed


static func aura(u: BattleUnitState, planted_only := false) -> int:
	var c := u.battle_controller
	if c == null or not u.is_deployed or u.enemy_state == null or u.enemy_state.enemy_data.chapter != 2:
		return 0
	if not planted_only:
		for other in c.enemy_units:
			if is_carrier(other) and u.cell_distance_to(other) <= AURA_RADIUS:
				return 2
	for flag in c.battle_objects:
		if flag.definition.kind == BattleObjectDefinition.Kind.BATTLE_STANDARD and flag.is_active() and flag.owner_faction == u.faction \
				and c.map_data.get_distance(flag.cell, u.cell) <= AURA_RADIUS:
			return 2
	return 0


static func drop(c: BattleController, u: BattleUnitState, cell: Vector2i) -> BattleObjectState:
	var flag := c.spawn_battle_object(BattleObjectDefinition.Kind.BATTLE_STANDARD, cell)
	if flag != null:
		flag.owner = u
		flag.owner_faction = u.faction
		flag.combat_tags = PackedStringArray(["enemy", "minion"])
		flag.current_health = u.enemy_state.runtime_state.get("carried_health", flag.get_max_health())
	return flag


static func pick_up(c: BattleController, u: BattleUnitState, flag: BattleObjectState) -> void:
	u.enemy_state.runtime_state.carried_health = flag.current_health
	u.enemy_state.runtime_state.must_command = true
	flag.destroyed = true
	u.enemy_state.switch_weapon()
	ChapterTwoEnemyCatalog.apply_art_variant(u.enemy_state, &"base")
	c.state_changed.emit()


static func expire_mark(c: BattleController, u: BattleUnitState) -> void:
	var state := u.enemy_state.runtime_state
	for t in c.units:
		if state.get("marked", []).has(t.unit_id) and t.standard_mark_turn == state.mark_turn:
			t.standard_mark_turn = -1
	state.erase("marked")


static func on_death(c: BattleController, t: BattleUnitState) -> void:
	if t.enemy_state.enemy_data.archetype_id != &"standard_bearer":
		return
	expire_mark(c, t)
	if t.enemy_state.active_weapon_index == 0:
		drop(c, t, t.cell)


static func should_plant(c: BattleController, u: BattleUnitState) -> bool:
	var state := u.enemy_state
	if state.active_weapon_index != 0 or state.runtime_state.has("must_command") or not u.can_start_voluntary_movement():
		return false
	var player_nearby := c.player_units.any(func(t): return t.is_deployed and t.is_alive() and u.cell_distance_to(t) <= AURA_RADIUS)
	var engaged := state.runtime_state.has("attacked") or player_nearby or army_engaged(c, u)
	return engaged and placement(c, u) != BattleHexGrid.INVALID_CELL


static func army_engaged(c: BattleController, u: BattleUnitState) -> bool:
	for t in c.enemy_units:
		if t != u and t.is_alive() and t.is_deployed and BastionInfantry.adjacent_count(c, t, t.cell) > 0:
			return true
	return false


static func victim(c: BattleController, u: BattleUnitState) -> BattleUnitState:
	var legal := []
	for t in c.get_opposing_units(u):
		if t.is_alive() and t.is_deployed and not c.is_unit_concealed(t) and not BattleApproachPath.adjacent(c, u, u.cell, t.cell, 3).is_empty():
			legal.append(t)
	return EnemyTargetSelectionService.select(c, u, legal)


static func placement(c: BattleController, u: BattleUnitState) -> Vector2i:
	var best := BattleHexGrid.INVALID_CELL
	var value := -INF
	var t := victim(c, u)
	var approach: Array[Vector2i] = []
	if t != null:
		approach = BattleApproachPath.adjacent(c, u, u.cell, t.cell, 3)
	for cell in BattleHexGrid.neighbors(u.cell):
		if not c.map_data.is_valid_cell(cell) or c.get_unit_at_cell(cell) != null or c.get_battle_object_at_cell(cell) != null:
			continue
		# 覆盖人数优先，同人数时再让出进攻路径、照顾前线。
		var score := float(EnemyTendencyRules.nearest_distance(c, u, cell))
		if approach.has(cell):
			score -= 50.0
		for ally in BastionInfantry.allies(c, u, cell, AURA_RADIUS):
			score += 100.0 + (10.0 if BastionInfantry.adjacent_count(c, ally, ally.cell) > 0 else 0.0)
		if score > value:
			best = cell
			value = score
	return best


static func path_back(c: BattleController, u: BattleUnitState) -> Array[Vector2i]:
	var flag := placed(c, u)
	if flag == null:
		return []
	return BattleApproachPath.adjacent(c, u, u.cell, flag.cell, 4)


static func isolated(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> bool:
	return BastionInfantry.allies(c, u, t.cell, 1).is_empty()


static func support(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> bool:
	for ally in c.enemy_units:
		if ally == u or not ally.is_alive() or not ally.is_deployed or ally.enemy_state == null:
			continue
		if BattleAttackCoverage.contains_cell(c, ally, t.cell):
			return true
	return false


static func weight(c: BattleController, u: BattleUnitState, id: StringName, targets: Array, base: int) -> float:
	var last := u.enemy_state.last_move_id
	var score := base
	match id:
		&"banner_advance":
			score = 15 if army_engaged(c, u) else 30
		&"banner_signal":
			score = 35 if targets.any(func(t): return support(c, u, t)) else 20
		&"banner_lead":
			score = 30 if targets.any(func(t): return isolated(c, u, t)) else 15
		&"banner_surround":
			var target := EnemyTargetSelectionService.select(c, u, targets) as BattleUnitState
			if target == null or last == id:
				return 0
			return 35 if StandardTactics.thrust(c, u, target).size() >= 2 else 20
		&"banner_return":
			var flag := placed(c, u)
			var path := path_back(c, u)
			if flag == null or path.is_empty() or last == &"banner_plant":
				return 0
			var center: Vector2i = path.back()
			score = 10 + 20 * int(BastionInfantry.adjacent_count(c, u, flag.cell) > 0)
			score += 15 * int(flag.current_health * 2 <= flag.get_max_health())
			score += 10 * int(BastionInfantry.allies(c, u, center, 3).size() >= 2)
			score += 10 * int(BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(center, 3)).size() >= 2)
			return score
	return score * 0.5 if last == id else score
