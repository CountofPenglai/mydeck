extends RefCounted
class_name EnemySchemeProjection

## 方案证明只投影确定的位移，不执行效果，不假设抽牌或随机收益。
static func advance(c: BattleController, u: BattleUnitState, action: EnemyIntentAction, context: Dictionary) -> void:
	if action.card == null:
		return
	if action.play_context.has("landing_cell"):
		context.origin = action.play_context.landing_cell
	if action.targets.size() != 1:
		return
	if action.card.card_id == CardIds.ENEMY_KRAKEN_AREA and action.targets[0] is Vector2i and KrakenAbility.can_spawn(c, action.targets[0]):
		var projected: Array = context.get("projected_arm_cells", []).duplicate()
		projected.append(action.targets[0])
		context.projected_arm_cells = projected
	var target := action.targets[0] as BattleUnitState if action.targets[0] is BattleUnitState else null
	if target == null:
		return
	var origin: Vector2i = context.origin
	if action.card.card_id == CardIds.MONSTER_APPROACH_BITE:
		var best := origin
		var distance := c.map_data.get_distance(origin, target.cell)
		if distance <= u.get_attack_range():
			return
		for cell in c.map_data.get_cells_in_range(origin, 1):
			if c.map_data.get_distance(cell, target.cell) < distance and not BattleCardPathMovement.query_path(c, u, origin, cell, 1).is_empty():
				best = cell
				distance = c.map_data.get_distance(cell, target.cell)
		context.origin = best
	elif action.card.card_id == CardIds.ENEMY_HUNTER_PULL:
		# 猎手牵引不依赖伤害；鱼叉正伤拉动不作为必然发生的规划前提。
		var cells: Dictionary = context.get("projected_target_cells", {}).duplicate()
		cells[target.unit_id] = pull_endpoint(c, target, origin, 2, u)
		context.projected_target_cells = cells

static func pull_endpoint(c: BattleController, target: BattleUnitState, origin: Vector2i, steps: int, moving_source: BattleUnitState = null) -> Vector2i:
	var cell := target.cell
	var path := c.map_data.get_line(cell, origin)
	for i in range(1, mini(path.size(), steps + 1)):
		var next: Vector2i = path[i]
		var blocked := next == origin or not c.map_data.is_valid_cell(next)
		for occupant in c.units:
			if occupant == target or not occupant.is_alive() or not occupant.is_deployed:
				continue
			if occupant == moving_source and origin != moving_source.cell:
				continue # 仅移除该单位旧身体，其余单位与物件仍检查。
			blocked = blocked or occupant.get_occupied_cells().has(next)
		var object := c.get_battle_object_at_cell(next)
		blocked = blocked or (object != null and object.blocks_movement())
		if blocked:
			break
		cell = next
		if c.surface_state.stops_movement_on_entry(cell) and not target.is_flying() and not c.druid_element_rules.is_surface_protected(target):
			break
	return cell
