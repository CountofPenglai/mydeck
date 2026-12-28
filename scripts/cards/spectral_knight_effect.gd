extends CardEffect
class_name SpectralKnightEffect

## 骑士的本体行动。两道命令共用正常出牌流程，各自在执行入口复核 AP 和遗兵。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func resolves_hostility_per_target() -> bool:
	return true


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log := true) -> bool:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	match context.card.card_id:
		CardIds.ENEMY_SPECTRAL_DANCE:
			return SpectralKnightRules.destination(c, u) != BattleHexGrid.INVALID_CELL
		CardIds.ENEMY_SPECTRAL_RANK:
			if context.get("planning_move", false):
				return not SpectralKnightRules.formation(c, u).is_empty()
			return u.enemy_state.intent_plan != null and not u.enemy_state.intent_plan.relic_destinations.is_empty()
		CardIds.ENEMY_SPECTRAL_VOLLEY, CardIds.ENEMY_SPECTRAL_CHARGE:
			return targets.size() == 1 and targets[0] is BattleUnitState
	return false


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	match card.card_id:
		CardIds.ENEMY_SPECTRAL_DANCE:
			u.gain_armor(8, context)
			var start := u.cell
			if c.apply_transfer_to_cell(u, SpectralKnightRules.destination(c, u), card.card_name):
				EnemyActionCue.show(c, u, card.card_id, start)
		CardIds.ENEMY_SPECTRAL_CHARGE:
			BattleHexCharge.resolve(context, SpectralKnightRules.charge(c, u, targets[0]))
		CardIds.ENEMY_SPECTRAL_VOLLEY:
			var origin := u.cell
			var point: Vector2i = targets[0].cell
			EnemyActionCue.show(c, u, card.card_id, point)
			c.perform_strike_with_modifier(u, targets[0], card, 2, card.card_name, "paired")
			c.enqueue_effect(SpectralRelics.throw_lance, [c, u, origin, point], 0, "投枪落地")
		CardIds.ENEMY_SPECTRAL_RANK:
			var moved: Array[Vector2i] = []
			var destinations := u.enemy_state.intent_plan.relic_destinations
			for index: int in destinations:
				c.enqueue_effect(_place, [c, u, index, destinations[index], moved], 0, "调度遗兵")
			c.enqueue_effect(_strike_formation, [c, u, card, moved], 0, "亡魂列阵")


func _place(c: BattleController, u: BattleUnitState, index: int, cell: Vector2i, moved: Array[Vector2i]) -> void:
	if not u.is_alive() or not SpectralRelics._free(c, cell):
		return
	var relic: Variant = u.enemy_state.runtime_state.relics[index]
	var from: Vector2i
	if relic is BattleObjectState and relic.is_active():
		from = relic.cell
		relic.cell = cell
	elif relic is BattleUnitState and relic.is_alive():
		from = relic.cell
		if not c.apply_transfer_to_cell(relic, cell, "亡魂列阵", false):
			return
	else:
		return
	moved.append(cell)
	EnemyActionCue.show(c, u, EnemyActionCue.PLACE, cell, [from])


func _strike_formation(c: BattleController, knight: BattleUnitState, card: CardData, moved: Array[Vector2i]) -> void:
	if not knight.is_alive():
		return
	if not moved.is_empty():
		EnemyActionCue.show(c, knight, card.card_id, moved[0], moved)
	for center in moved:
		for target in BattleHexLines.opponents(c, knight, c.map_data.get_cells_in_range(center, 1)):
			c.apply_damage(knight, target, 5, card.card_name, {"source_card": card, "area": true, "attack": true, "intelligence_damage": true})
	c.state_changed.emit()
