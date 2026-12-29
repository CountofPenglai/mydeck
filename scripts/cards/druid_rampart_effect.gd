extends CardEffect
class_name DruidRampartEffect

const BONUS := 3
const DISTANCE := 3
const WALL_BONUS := 18


func requires_preplay_cell(context: Dictionary = {}) -> bool:
	return not context.card._is_inverted_context(context) and not context.has("selected_cell")


func provides_area_target_cells() -> bool:
	return true


func resolves_hostility_per_target() -> bool:
	return true


func _empty(c: BattleController, cell: Vector2i) -> bool:
	return c.map_data.is_valid_cell(cell) and c.get_battle_object_at_cell(cell) == null and c.get_unit_at_cell(cell) == null


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var result: Array[Vector2i] = []
	if requires_preplay_cell(context):
		for cell in c.map_data.get_cells_in_range(u.cell, context.card.card_range):
			if _empty(c, cell):
				result.append(cell)
	else:
		for cell in BattleHexGrid.neighbors(context.get("selected_cell", u.cell)):
			if c.map_data.is_valid_cell(cell):
				result.append(cell)
	return result


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	if targets.size() != 1 or not targets[0] is Vector2i or requires_preplay_cell(context):
		return false
	if context.card._is_inverted_context(context):
		return not context.has("selected_cell") and get_area_target_cells(context).has(targets[0])
	var center: Vector2i = context.selected_cell
	return _empty(context.controller, center) and BattleHexGrid.distance(context.user.cell, center) <= context.card.card_range \
		and get_area_target_cells(context).has(targets[0])


func preview_affected_cells(context: Dictionary, aim: Vector2i) -> Array[Vector2i]:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var card: CardData = context.card
	if card._is_inverted_context(context):
		var radius := card.get_effective_range(u, context.get("equipment_slot", ""), context)
		return BattleHexLines.semicircle(c.map_data, u.cell, BattleHexGrid.direction_index(u.cell, aim), radius)
	if not context.has("selected_cell"):
		return [aim]
	var center: Vector2i = context.selected_cell
	var opposite := BattleForcedMovement.next_cell(center, BattleForcedMovement.direction_to(center, aim, true))
	var result: Array[Vector2i] = [center]
	for cell in [aim, opposite]:
		if _empty(c, cell):
			result.append(cell)
	return result


func area_weapon_hits(context: Dictionary, aim: Vector2i) -> Dictionary:
	var hits := {}
	if not context.card._is_inverted_context(context):
		return hits
	var cells := preview_affected_cells(context, aim)
	var origin: Vector2i = context.user.cell
	var axis := BattleForcedMovement.direction_to(origin, aim, false)
	var targets := BattleHexLines.opponents(context.controller, context.user, cells)
	# 先推最前一排，给后排腾出位置。预览按相同顺序处理。
	targets.sort_custom(func(a: BattleUnitState, b: BattleUnitState) -> bool:
		var da := BattleHexLines.depth_along(origin, a.cell, axis)
		var db := BattleHexLines.depth_along(origin, b.cell, axis)
		return da > db if da != db else a.unit_id < b.unit_id)
	for unit in targets:
		hits[unit] = {"bonus": BONUS, "multiplier": 1}
	return hits


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	if not context.card._is_inverted_context(context):
		for cell in preview_affected_cells(context, targets[0]):
			var wall := c.spawn_battle_object(BattleObjectDefinition.Kind.ROCK_WALL, cell)
			wall.owner = u
			wall.expires_on_owner_turn = u.turn_serial + 1
		return
	var victims := area_weapon_hits(context, targets[0]).keys()
	var axis := BattleForcedMovement.direction_to(u.cell, targets[0], false)
	c.resolution_runner.begin_descendant_scope()
	c.strike_resolver.perform_area_strike(context, victims, BONUS, "撼山")
	c.resolution_runner.enqueue_after_current_effect_queue(_push, [context, victims, axis, 0], "撼山击退")
	c.resolution_runner.end_descendant_scope()


func _push(ctx: Dictionary, targets: Array, axis: Vector2i, index: int) -> void:
	if index >= targets.size():
		return
	var c: BattleController = ctx.controller
	var unit: BattleUnitState = targets[index]
	c.resolution_runner.begin_descendant_scope()
	if unit.is_alive() and unit.is_deployed:
		var bonus := WALL_BONUS if ctx.get("druid_resonance_paid", false) else 0
		BattleForcedMovement.start(c, unit, BattleForcedMovement.next_cell(unit.cell, axis), DISTANCE, ctx.user, false, 0, bonus)
	c.resolution_runner.enqueue_after_current_effect_queue(_push, [ctx, targets, axis, index + 1], "撼山击退")
	c.resolution_runner.end_descendant_scope()
