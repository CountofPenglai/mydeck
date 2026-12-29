extends CardEffect
class_name DruidRainEffect

const E := BattleSurfaceState.Element
const HEALING := 8
const DAMAGE := 10
const RADIUS := 2


func requires_preplay_configuration(_context: Dictionary = {}) -> bool:
	return true


func _inverse(context: Dictionary) -> bool:
	return context.card._is_inverted_context(context)


func get_preplay_configuration(context: Dictionary = {}) -> Dictionary:
	return {"title": "选择先降下的元素", "options": ["火", "土"] if _inverse(context) else ["水", "风"],
		"minimum": 1, "maximum": 1}


func elements(context: Dictionary) -> Array[int]:
	var choices: Array = context.get("choice_indices", [])
	var result: Array[int] = []
	if choices.size() != 1 or choices[0] not in [0, 1]:
		return result
	var pair := [E.FIRE, E.EARTH] if _inverse(context) else [E.WATER, E.AIR]
	result.append(pair[choices[0]])
	if context.get("druid_resonance_paid", context.get("pay_resonance", false)):
		result.append(pair[1 - choices[0]])
	return result


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	return context.controller.map_data.get_cells_in_range(context.user.cell, context.card.card_range)


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and not elements(context).is_empty() and get_area_target_cells(context).has(targets[0])


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	return context.controller.map_data.get_cells_in_range(cell, RADIUS)


func _hits(ctx: Dictionary, cells: Array[Vector2i], element: int) -> Array[DamageContext]:
	var result: Array[DamageContext] = []
	for target in BattleHexLines.opponents(ctx.controller, ctx.user, cells):
		var hit := DruidSpellDamage.prepare(ctx.controller, ctx.user, target, ctx.card, DAMAGE, "灾厄之雨")
		hit.metadata.damage_kind = DamageContext.element_kind(element)
		result.append(hit)
	return result


func preview_area_hits(context: Dictionary, center: Vector2i) -> Array[DamageContext]:
	var result: Array[DamageContext] = []
	if not _inverse(context):
		return result
	var cells := preview_affected_cells(context, center)
	var sequence := elements(context)
	var c: BattleController = context.controller
	var first_surface: BattleSurfaceState
	for index in sequence.size():
		var hits := _hits(context, cells, sequence[index])
		if index == 1:
			# 先土后火时，原来的水格可能已变成毒沼。第二段不应再按水格减伤。
			for hit in hits:
				hit.metadata.preview_surfaces = first_surface
		elif sequence.size() > 1:
			first_surface = c.surface_state.preview_copy()
			var request := {"source": context.user, "source_cell": context.user.cell}
			BattleSurfaceService.preview_wave(c, first_surface, BattleSurfaceService.Batch.new(), cells, sequence[0], request)
		result.append_array(hits)
	return result


func play(context: Dictionary = {}, targets: Array = []) -> void:
	_step(context, preview_affected_cells(context, targets[0]), elements(context), 0)


## 锁定区域，不锁定受益者。每段执行完派生效果才进入下一段，整场雨只支付一次。
func _step(ctx: Dictionary, cells: Array[Vector2i], sequence: Array[int], index: int) -> void:
	var c: BattleController = ctx.controller
	var u: BattleUnitState = ctx.user
	if not u.is_alive():
		return
	var element := sequence[index / 2]
	c.resolution_runner.begin_descendant_scope()
	var surface_step := 1 if _inverse(ctx) else 0
	if index % 2 == surface_step:
		for cell in cells:
			c.apply_base_surface_element(cell, element, {"source": u, "source_cell": u.cell, "source_card": ctx.card, "surface_direction": ctx.get("surface_direction", -1)})
	elif _inverse(ctx):
		for hit in _hits(ctx, cells, element):
			c.apply_damage(u, hit.target, hit.amount, hit.label, hit.metadata)
	else:
		for ally in c.units:
			if ally.is_deployed and ally.faction == u.faction and ally.can_receive_pending_effects() and ally.get_occupied_cells().any(cells.has):
				c.heal_unit(u, ally, HEALING, "丰饶之雨")
	if index + 1 < sequence.size() * 2:
		c.resolution_runner.enqueue_after_current_effect_queue(_step, [ctx, cells, sequence, index + 1], "降雨")
	c.resolution_runner.end_descendant_scope()
