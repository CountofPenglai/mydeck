extends CardEffect
class_name WeaponZoneEffect

## 一次范围打击共用弹药、冷却和破隐。中线与贴身只改变对应目标的倍率。
enum Pattern { LANES, SPLIT, ELEMENTS }
@export var pattern := Pattern.LANES


func _init() -> void:
	uses_strike = true


func has_finisher(_context: Dictionary = {}) -> bool:
	return pattern == Pattern.LANES


func get_fixed_equipment_slot(_context: Dictionary = {}) -> String:
	return "paired" if pattern == Pattern.SPLIT else ""


func spell_mode(context: Dictionary) -> int:
	return CardEnums.AttackMode.THROWN if _is_rock(context) else CardEnums.AttackMode.UNRESTRICTED


func _is_rock(context: Dictionary) -> bool:
	if pattern != Pattern.ELEMENTS:
		return false
	var u := context.get("user") as BattleUnitState
	var face := int(context.get("druid_orientation", int(u != null and u.is_druid_transformed())))
	return face == CardEnums.DruidOrientation.INVERTED


func provides_area_target_cells() -> bool:
	return true


func resolves_hostility_per_target() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var result: Array[Vector2i] = []
	if pattern == Pattern.LANES:
		for cell in BattleHexGrid.neighbors(u.cell):
			if c.map_data.is_valid_cell(cell):
				result.append(cell)
	elif _is_rock(context):
		# 圆形射程只因高低差多出一格，范围外不必逐格构造武器面板。
		var reach := AttackComponentRules.spell_reach(context, u.cell)
		for cell in c.map_data.get_cells_in_range(u.cell, reach + 1):
			var distance := BattleHexGrid.distance(u.cell, cell)
			if distance <= reach or distance <= AttackComponentRules.spell_reach(context, cell):
				result.append(cell)
	else:
		result = c.map_data.get_all_cells().duplicate()
		result.erase(u.cell)
	return result


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])


func preview_affected_cells(context: Dictionary, aim: Vector2i) -> Array[Vector2i]:
	var u: BattleUnitState = context.user
	var c: BattleController = context.controller
	if pattern == Pattern.LANES:
		return BattleHexLines.cells(c.map_data, u.cell, BattleHexGrid.direction_index(u.cell, aim), 4, 3)
	if _is_rock(context):
		# 选格时按共鸣选择预览，出牌后以实际支付为准。只有中心格受射程限制。
		if context.get("druid_resonance_paid", context.get("pay_resonance", false)):
			return c.map_data.get_cells_in_range(aim, 1)
		return [aim]
	var slot := get_fixed_equipment_slot(context)
	var bonus: int = context.card.range_modifier if pattern == Pattern.ELEMENTS else 0
	# 高台只增加对低处地格的射程，按格复查实际距离与视线。
	var radius := u.get_attack_range(slot) + bonus + 1
	var result: Array[Vector2i] = []
	for cell in BattleHexLines.sector_toward(c.map_data, u.cell, aim, radius):
		if BattleHexGrid.distance(u.cell, cell) > c.get_effective_attack_range_at_cell(u, cell, slot) + bonus:
			continue
		if pattern == Pattern.SPLIT and AttackComponentRules.needs_sight(CardEnums.AttackMode.RANGED,
				EquipmentData.WeaponRangeType.RANGED, u) and not c.targeting.has_line_of_sight(u.cell, cell):
			continue
		result.append(cell)
	return result


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	if targets.is_empty():
		return []
	return BattleHexLines.opponents(context.controller, context.user, preview_affected_cells(context, targets[0]))


func weapon_bonus(context: Dictionary) -> int:
	match pattern:
		Pattern.LANES:
			return 4
		Pattern.ELEMENTS:
			return 5 if _is_rock(context) else 3
	return 0


func area_weapon_hits(context: Dictionary, aim: Vector2i) -> Dictionary:
	return _hits(context, aim, preview_affected_cells(context, aim))


func _hits(context: Dictionary, aim: Vector2i, cells: Array[Vector2i]) -> Dictionary:
	var u: BattleUnitState = context.user
	var hits := {}
	var center: Array[Vector2i] = []
	if pattern == Pattern.LANES:
		center = BattleHexLines.cells(context.controller.map_data, u.cell, BattleHexGrid.direction_index(u.cell, aim), 4)
	for t in BattleHexLines.opponents(context.controller, u, cells):
		var multiplier := 1
		if pattern == Pattern.LANES and t.get_occupied_cells().any(center.has):
			multiplier = 3 if context.get("finisher_active", WarriorStanceService.has_stance(u)) else 2
		elif pattern == Pattern.SPLIT and u.cell_distance_to(t) == 1:
			multiplier = 2
		hits[t] = {"bonus": weapon_bonus(context), "multiplier": multiplier}
	return hits


func surface_element(context: Dictionary) -> int:
	if pattern != Pattern.ELEMENTS:
		return BattleSurfaceState.Element.NONE
	return BattleSurfaceState.Element.EARTH if _is_rock(context) else BattleSurfaceState.Element.WATER


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var card: CardData = context.card
	var label := card.inverted_name if card._is_inverted_context(context) else card.card_name
	var cells := preview_affected_cells(context, targets[0])
	var hits := _hits(context, targets[0], cells)
	if pattern == Pattern.SPLIT:
		context.user.remove_status("recoil_reach")
	c.strike_resolver.perform_weapon_zone(context, hits, label)
	if pattern == Pattern.LANES:
		c.resolution_runner.enqueue_after_current_effect_queue(c.surface_state.remove_surfaces, [cells], "移除地表")
	elif pattern == Pattern.ELEMENTS:
		c.resolution_runner.enqueue_after_current_effect_queue(_lay, [context, cells, surface_element(context)], label)


func _lay(context: Dictionary, cells: Array[Vector2i], element: int) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	for cell in cells:
		c.apply_base_surface_element(cell, element, {"source": u, "source_card": context.card, "source_cell": u.cell})
