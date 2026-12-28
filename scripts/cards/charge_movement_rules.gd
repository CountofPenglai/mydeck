extends RefCounted
class_name ChargeMovementRules

## 方向只决定直线朝向，贴身格与超出冲锋距离的远格都可选择。
static func directions(context: Dictionary) -> Array[Vector2i]:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	if not u.is_alive() or not u.is_deployed or not u.can_start_voluntary_movement():
		return []
	var cells := c.map_data.get_all_cells()
	cells.erase(context.get("targeting_origin", u.cell))
	return cells


static func valid_direction(context: Dictionary, cell: Variant) -> bool:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	return cell is Vector2i and c.map_data.is_valid_cell(cell) and cell != context.get("targeting_origin", u.cell) \
		and u.is_alive() and u.is_deployed and u.can_start_voluntary_movement()


static func can_strike_from(context: Dictionary, target: BattleUnitState, origin: Vector2i) -> bool:
	if not _target_allowed(context, target):
		return false
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var slot := str(context.get("equipment_slot", ""))
	if not c.map_data.is_valid_cell(origin) or not c.targeting.is_unit_cell_clear(u, origin, false):
		return false
	var strike_context := context.merged({"target": target}, true)
	if not u.can_use_attack_mode(slot, strike_context):
		return false
	if BattleTargetProjection.distance(c, u, target, origin, strike_context) > BattleTargetProjection.attack_range(c, u, target.cell, slot, origin, target):
		return false
	return u.build_strike_profile_object(slot, strike_context).primary_range_type != EquipmentData.WeaponRangeType.RANGED \
		or BattleTargetProjection.has_sight(c, u, target, origin)


static func _target_allowed(context: Dictionary, target: BattleUnitState) -> bool:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	return c != null and c.phase == BattleController.Phase.BATTLE and u != null and u.is_alive() and u.is_deployed \
		and target != null and target.is_alive() and target.is_deployed and target.faction != u.faction \
		and not c.is_unit_concealed(target) and target.can_be_targeted_by_other_card(u, card, context)
