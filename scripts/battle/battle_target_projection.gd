extends RefCounted
class_name BattleTargetProjection

# 提供假想起点的只读距离、视线和武器射程计算，不移动真实单位，不触发移动效果。
# 硬性目标权限仍由主控的正常校验链处理；真实起点复用原接口，保留既有规则。
static func distance(controller: BattleController, user: BattleUnitState, target: BattleUnitState, origin: Vector2i, context: Dictionary = {}) -> int:
	var target_cell: Vector2i = context.get("projected_target_cells", {}).get(target.unit_id, target.cell)
	if BattleAttackCoverage.extended_cell(controller, user, target_cell, context):
		return mini(controller.map_data.get_distance(origin, target_cell), user.get_attack_range(str(context.get("equipment_slot", ""))))
	if context.get("projected_target_cells", {}).has(target.unit_id):
		return controller.map_data.get_distance(origin, context.projected_target_cells[target.unit_id])
	if origin == user.cell:
		return user.get_range_distance_to(target, context)
	var result := 999
	for cell in target.get_occupied_cells():
		result = mini(result, controller.map_data.get_distance(origin, cell))
	for alternate in user.get_alternate_range_origins(context):
		result = mini(result, controller.map_data.get_distance(alternate, target.cell))
	return result


static func has_sight(controller: BattleController, user: BattleUnitState, target: BattleUnitState, origin: Vector2i, context: Dictionary = {}) -> bool:
	if context.get("projected_target_cells", {}).has(target.unit_id):
		return controller.targeting.has_line_of_sight(origin, context.projected_target_cells[target.unit_id])
	if origin == user.cell:
		return controller.targeting.has_line_of_sight_between_units(user, target)
	for cell in target.get_occupied_cells():
		if controller.targeting.has_line_of_sight(origin, cell):
			return true
	return false


static func attack_range(controller: BattleController, user: BattleUnitState, target_cell: Vector2i, slot: String, origin: Vector2i, target: BattleUnitState = null) -> int:
	if origin == user.cell:
		return controller.get_effective_attack_range_at_cell(user, target_cell, slot, target)
	var result := user.get_attack_range(slot, {"controller": controller, "target": target, "target_cell": target_cell})
	var profile := user.build_strike_profile_object(slot)
	if profile.primary_range_type == EquipmentData.WeaponRangeType.RANGED \
		and not controller.druid_element_rules.is_surface_protected(user) \
		and (controller.surface_state.is_ranged_range_capped(origin) or controller.surface_state.is_ranged_range_capped(target_cell)):
		result = mini(result, 2)
	return result
