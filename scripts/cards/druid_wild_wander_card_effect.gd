extends CardEffect
class_name DruidWildWanderCardEffect

@export_range(1, 12, 1) var movement_range := 7


class SurfaceImmunity extends StatusEffect:
	func _init() -> void:
		status_id = "surface_immunity"
		display_name = "地表免疫"
		trigger_priorities["on_turn_end"] = BattleEffectPriority.SURFACE - 1

	func on_turn_end(_unit: BattleUnitState, _context: Dictionary = {}) -> void:
		stacks = 0


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null:
		return result
	if _inverse(context):
		for cell in BattleHexGrid.neighbors(u.cell):
			if c.map_data.is_valid_cell(cell):
				result.append(cell)
	else:
		for cell in c.map_data.get_cells_in_range(u.cell, movement_range):
			if _is_valid_landing(c, u, cell):
				result.append(cell)
	return result


func _inverse(context: Dictionary) -> bool:
	var user := context.get("user") as BattleUnitState
	var face := int(context.get("druid_orientation", int(user != null and user.is_druid_transformed())))
	return face == CardEnums.DruidOrientation.INVERTED


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	if not _inverse(context):
		return []
	var u: BattleUnitState = context.user
	var direction := BattleHexGrid.direction_index(u.cell, cell)
	var wide := bool(context.get("druid_resonance_paid", context.get("pay_resonance", false)))
	return BattleHexLines.cells(context.controller.map_data, u.cell, direction, 4, 3 if wide else 1)


func base_damage(c: BattleController, enemy: BattleUnitState, resonating: bool) -> int:
	var bonus := 4 if c.surface_state.get_element(enemy.cell) != BattleSurfaceState.Element.NONE else 0
	return (12 if resonating else 8) + bonus


func preview_area_hits(context: Dictionary, center: Vector2i) -> Array[DamageContext]:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var card: CardData = context.card
	var hits: Array[DamageContext] = []
	for t in BattleHexLines.opponents(c, u, preview_affected_cells(context, center)):
		var base := base_damage(c, t, context.get("pay_resonance", false)) + BattleDamagePreview.pending(u, card)
		hits.append(DruidSpellDamage.prepare(c, u, t, card, base, "万物为途"))
	return hits


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if not are_targets_valid(context, targets):
		return
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	if not _inverse(context):
		u.remove_status("surface_immunity")
		u.add_status(SurfaceImmunity.new())
		c.apply_transfer_to_cell(u, targets[0], "随风入野")
		return
	var area := preview_affected_cells(context, targets[0])
	for enemy in BattleHexLines.opponents(c, u, area):
		var base := base_damage(c, enemy, context.get("druid_resonance_paid", false))
		DruidSpellDamage.deal(c, u, enemy, context.card, base, "万物为途")
	for cell in area:
		c.surface_state.clear_elements(cell)


func _is_valid_landing(controller: BattleController, user: BattleUnitState, cell: Vector2i) -> bool:
	return controller != null and user != null and controller.phase == BattleController.Phase.BATTLE \
		and user.is_alive() and user.can_start_voluntary_movement() and controller.map_data.is_valid_cell(cell) \
		and cell != user.cell \
		and controller.map_data.get_distance(user.cell, cell) <= movement_range \
		and not controller.surface_state.get_readable_elements(cell).is_empty() \
		and controller.targeting.is_unit_cell_clear(user, cell, false)
