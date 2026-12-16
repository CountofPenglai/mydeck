extends EnemyBasicStrikeEffect
class_name SpectralStrikeEffect

## 先打击再落位，护甲吸收与闪避均不取消落位。断枪始终沿预告线行动。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func resolves_hostility_per_target() -> bool:
	return true


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	if context.card.card_id == CardIds.ENEMY_RELIC_LANCE:
		var step := (context.user as BattleUnitState).enemy_state.intent_plan.pending_declaration
		if step != null:
			return BattleHexLines.opponents(context.controller, context.user, step.warning_cells)
	return super.get_target_declaration(context, targets)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	if card.card_id == CardIds.ENEMY_RELIC_LANCE:
		var step := u.enemy_state.intent_plan.pending_declaration
		for t in get_target_declaration(context, targets):
			c.perform_strike_with_options(u, t, card, 0, 1.0, card.card_name, "weapon", {"area_strike": true})
		if u.cell == step.warning_origin:
			var line := BattleHexCharge.trace(c, u, step.warning_direction, 4)
			BattleCardPathMovement.execute(c, u, line.path, card.card_name, true)
		return
	var target := targets[0] as BattleUnitState
	var origin := u.cell
	var center := target.cell
	strike_target(context, target)
	c.enqueue_effect(func():
		if u.is_alive() and u.cell == origin:
			if card.card_id == CardIds.ENEMY_RELIC_SWORD:
				_cross(c, u, center)
			else:
				_retreat(c, u, center), [], 0, "遗兵落位", context)


func _cross(c: BattleController, u: BattleUnitState, target: Vector2i) -> void:
	var dir := BattleHexGrid.direction_index(u.cell, target)
	if dir < 0:
		return
	var behind := BattleHexGrid.axial_to_offset(BattleHexGrid.offset_to_axial(target) + BattleHexGrid.AXIAL_DIRECTIONS[dir])
	var cells := BattleHexGrid.neighbors(target)
	cells.erase(behind)
	cells.push_front(behind)
	for cell in cells:
		if cell == u.cell or not BattlePathfinder.can_land(c, u, cell):
			continue
		var path := c.map_data.get_line(u.cell, cell)
		if BattleCardPathMovement.is_path_valid(c, u, path, true):
			BattleCardPathMovement.execute(c, u, path, "残剑穿行", true)
			return


func _retreat(c: BattleController, u: BattleUnitState, target: Vector2i) -> void:
	var dir := BattleHexGrid.direction_index(target, u.cell)
	if dir < 0:
		return
	var path: Array[Vector2i] = [u.cell]
	for cell in BattleHexLines.cells(c.map_data, u.cell, dir, 2):
		if not BattlePathfinder.can_land(c, u, cell):
			break
		path.append(cell)
	BattleCardPathMovement.execute(c, u, path, "朽弩后撤")
