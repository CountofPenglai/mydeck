extends CardEffect
class_name DruidElementInvocationCardEffect

## 两面共享选格。第一格与第二格都在付费前确认，打击目标可独立指定。
func _init() -> void:
	uses_strike = true


func _inverse(ctx: Dictionary) -> bool:
	var u := ctx.get("user") as BattleUnitState
	return ctx.get("druid_orientation", int(u != null and u.is_druid_transformed())) == CardEnums.DruidOrientation.INVERTED


func _resonance(ctx: Dictionary) -> bool:
	return bool(ctx.get("druid_resonance_paid", ctx.get("pay_resonance", false)))


func _wants(ctx: Dictionary, index: int) -> bool:
	return not _inverse(ctx) and (_resonance(ctx) or ctx.get("choice_indices", []) == [index])


func requires_weapon_choice(context: Dictionary = {}) -> bool:
	return _wants(context, 1)


func uses_weapon_target_geometry(context: Dictionary = {}) -> bool:
	return _wants(context, 1)


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func requires_preplay_configuration(context: Dictionary = {}) -> bool:
	return not _inverse(context)


func get_preplay_configuration(context: Dictionary = {}) -> Dictionary:
	if _inverse(context):
		return {"title":"唤灵 · 选择是否额外唤起1格", "resonance_cost":2}
	return {"title":"引灵 · 选择效果与铺设元素", "options":["铺设地表", "武器打击"],
		"minimum":1, "maximum":2, "resonance_cost":1, "resonance_all":true, "requires_element":true}


func requires_preplay_cell(context: Dictionary = {}) -> bool:
	return not context.has("surface_cells") and (_wants(context, 0) or (_inverse(context) and _resonance(context)))


func get_target_type_for_mode(context: Dictionary = {}, _play_mode: int = 0, _default: int = 0) -> int:
	return CardEnums.TargetType.AREA if requires_preplay_cell(context) or not _wants(context, 1) else CardEnums.TargetType.SINGLE


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null:
		return result
	for cell in c.map_data.get_cells_in_range(u.cell, 3):
		if _inverse(context) and (cell == context.get("selected_cell") or c.surface_state.get_element(cell) == BattleSurfaceState.Element.NONE):
			continue
		result.append(cell)
	return result


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	var area: Array[Vector2i] = []
	if _inverse(context):
		area.assign(context.controller.map_data.get_cells_in_range(cell, 1))
	if context.has("selected_cell"):
		area.append(context.selected_cell)
	return area


func can_pay_play_cost(context: Dictionary = {}) -> bool:
	if _inverse(context):
		return true
	if _wants(context, 0):
		return BattleSurfaceState.BASE_ELEMENTS.has(int(context.get("selected_element", 0)))
	return _wants(context, 1)


func _cells(ctx: Dictionary, targets: Array) -> Array:
	if _inverse(ctx):
		return [ctx.get("selected_cell"), targets[0]] if _resonance(ctx) else [targets[0]]
	if ctx.has("surface_cells"):
		return ctx.surface_cells
	if ctx.has("selected_cell"):
		return [ctx.selected_cell]
	return targets if not _wants(ctx, 1) else []


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	if targets.size() != 1:
		return false
	if _wants(context, 1):
		if not targets[0] is BattleUnitState or targets[0].faction == context.user.faction:
			return false
		if not _wants(context, 0):
			return true
	elif not targets[0] is Vector2i:
		return false
	var cells := _cells(context, targets)
	if cells.size() < 1 or cells.size() > 2 or (cells.size() == 2 and cells[0] == cells[1]):
		return false
	var full := context.duplicate()
	full.erase("selected_cell")
	var legal := get_area_target_cells(full)
	for cell in cells:
		if not cell is Vector2i or not legal.has(cell):
			return false
	return _wants(context, 1) or targets[0] == cells.back()


func play(context: Dictionary = {}, targets: Array = []) -> void:
	_step(context, _cells(context, targets), 0, targets[0] as BattleUnitState if _wants(context, 1) else null)


## 等到前一格的地表、击退等派生事件全部完成，再按新站位重新索敌。
func _step(ctx: Dictionary, cells: Array, index: int, target: BattleUnitState) -> void:
	var u: BattleUnitState = ctx.user
	var c: BattleController = ctx.controller
	if not u.is_alive():
		return
	if index < cells.size():
		c.resolution_runner.begin_descendant_scope()
		if _inverse(ctx):
			_awaken(c, u, ctx.card, cells[index])
		else:
			c.apply_base_surface_element(cells[index], ctx.selected_element, {"source":u, "source_cell":u.cell, "surface_direction":ctx.get("surface_direction", -1)})
		c.resolution_runner.enqueue_after_current_effect_queue(_step, [ctx, cells, index + 1, target], "引灵与唤灵后续")
		c.resolution_runner.end_descendant_scope()
	elif target != null and target.is_alive() and not c.druid_battle_rules.get_automatic_strike(u, target).is_empty():
		var has_surface := c.surface_state.get_element(target.cell) != BattleSurfaceState.Element.NONE
		c.perform_unit_strike_with_options_and_after_effects(u, target, ctx.card, 3 if has_surface else 0,
			1.0, "引灵", ctx.get("equipment_slot", ""), {}, Callable())


func _awaken(c: BattleController, u: BattleUnitState, card: CardData, center: Vector2i) -> void:
	var element := c.surface_state.get_element(center)
	if element == BattleSurfaceState.Element.NONE:
		return
	var area: Array[Vector2i] = []
	area.assign(c.map_data.get_cells_in_range(center, 1))
	var base := 6 if c.druid_element_rules.has_creation(element) else 8
	for enemy in BattleHexLines.opponents(c, u, area):
		DruidSpellDamage.deal(c, u, enemy, card, base, "唤灵", DamageContext.element_kind(element))
		if enemy.is_alive():
			c.druid_element_rules.apply_creation(enemy, element, {"source":u, "source_cell":u.cell if enemy.cell == center else center})
