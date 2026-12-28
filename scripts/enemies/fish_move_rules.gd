extends RefCounted
class_name FishMoveRules

## 只有鱼叉鱼人严格轮换。游荡保留待用招式，施咒后重置，发动结果不参与轮换。
const ROTATION := {&"harpoon_hide": &"harpoon_pursuit", &"harpoon_pursuit": &"harpoon_hide"}


static func record(state: EnemyState, move_id: StringName) -> void:
	if state.enemy_data.archetype_id != &"harpoon_fish" or move_id == &"sprint_close":
		return
	state.runtime_state["harpoon_next"] = ROTATION.get(move_id, &"")


static func permits(state: EnemyState, move: EnemyMoveDefinition) -> bool:
	if not ROTATION.has(move.move_id):
		return true
	var required: StringName = state.runtime_state.get("harpoon_next", &"")
	return required.is_empty() or move.move_id == required


static func bonus(c: BattleController, u: BattleUnitState, move_id: StringName, targets: Array) -> int:
	if ROTATION.has(move_id):
		if not StringName(u.enemy_state.runtime_state.get("harpoon_next", &"")).is_empty():
			return 0
		return 10 if BattleCombatConditions.on_water(c, u.cell) == (move_id == &"harpoon_pursuit") else 0
	if move_id not in [&"fish_pounce", &"fish_spray"]:
		return 0
	var target: Variant = EnemyTargetSelectionService.select(c, u, targets)
	if target == null:
		return 0
	var water := BattleCombatConditions.on_water(c, target.cell)
	if move_id == &"fish_spray":
		return 0 if water else 10
	var distance := c.map_data.get_distance(u.cell, target.cell)
	var closing := distance == u.get_attack_range() + 1 and can_bite(c, u, u.cell, target)
	return 10 * int(closing) + 10 * int(water)


static func can_bite(c: BattleController, u: BattleUnitState, origin: Vector2i, target: BattleUnitState) -> bool:
	if c.map_data.get_distance(origin, target.cell) <= u.get_attack_range():
		return true
	for cell in BattleHexGrid.neighbors(origin):
		if c.map_data.get_distance(cell, target.cell) <= u.get_attack_range() and not BattleCardPathMovement.query_path(c, u, origin, cell, 1).is_empty():
			return true
	return false


## 只预演可到达的水格，不在规划阶段实际铺水。地表反应发生时仍由第二步按实况重验。
static func can_hide(c: BattleController, u: BattleUnitState, origin: Vector2i, target: BattleUnitState) -> bool:
	var line := BattleHexLines.through(c.map_data, origin, target.cell, 3)
	for cell in c.map_data.get_cells_in_range(origin, 4):
		if (line.has(cell) or BattleCombatConditions.on_water(c, cell)) and not BattleCardPathMovement.query_path(c, u, origin, cell, 4).is_empty():
			return true
	return false
