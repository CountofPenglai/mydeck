extends CardEffect
class_name RangerDefenseEffect


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var cells: Array[Vector2i] = []
	if not u.can_start_voluntary_movement():
		return cells
	for cell in c.map_data.get_cells_in_range(u.cell, 2):
		if cell != u.cell and c.targeting.is_unit_cell_clear(u, cell, false):
			cells.append(cell)
	return cells


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	match context.card.card_id:
		CardIds.RANGER_ROLL:
			return targets.size() == 1 and get_area_target_cells(context).has(targets[0])
		CardIds.RANGER_PREDICTION:
			return targets.size() == 1 and targets[0] is BattleUnitState and is_unit_target_allowed(context, targets[0])
	return true


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var u := context.user as BattleUnitState
	var c := context.controller as BattleController
	match context.card.card_id:
		CardIds.RANGER_LIGHT_STEP:
			var combo := int(context.get("ranger_preplay_combo", u.ranger_state.combo_points))
			u.bonus_movement += 1
			u.draw_cards(1, c.rng, context)
			if combo >= 5:
				AttackDefenseStatus.grant(u, AttackDefenseStatus.REDUCTION, 3)
		CardIds.RANGER_ROLL:
			if c.apply_transfer_to_cell(u, targets[0], "翻滚"):
				AttackDefenseStatus.grant(u, AttackDefenseStatus.BONUS, 2)
		CardIds.RANGER_PREDICTION:
			AttackDefenseStatus.grant(targets[0], AttackDefenseStatus.WEAKEN)
