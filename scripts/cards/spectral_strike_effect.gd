extends CardEffect
class_name SpectralStrikeEffect

## 各遗兵的独立行动。残剑只开启警戒，真正借机打击后才耗尽本次唤醒。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func resolves_hostility_per_target() -> bool:
	return true


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	match card.card_id:
		CardIds.ENEMY_RELIC_SWORD:
			if not u.has_status("opportunity"):
				u.gain_armor(4, context)
			var path := _guard_path(c, u)
			if path.size() > 1:
				BattleCardPathMovement.execute(c, u, path, card.card_name)
			c.enqueue_effect(_watch, [u], 0, "亡者警戒")
		CardIds.ENEMY_RELIC_LANCE:
			var step := u.enemy_state.intent_plan.pending_declaration
			if step == null or u.cell != step.warning_origin or not u.can_start_voluntary_movement():
				return
			var line := BattleHexCharge.trace(c, u, step.warning_direction, 6, u.cell, {"bonus": 3})
			BattleHexCharge.resolve(context, line)
			SpectralRelics.after_attack(c, u)
		CardIds.ENEMY_RELIC_BOLT:
			EnemyActionCue.show(c, u, card.card_id, targets[0].cell)
			c.perform_strike_with_modifier(u, targets[0], card, 1, card.card_name, "weapon")
			SpectralRelics.after_attack(c, u)


func _watch(u: BattleUnitState) -> void:
	if u.is_alive() and u.is_deployed:
		OpportunityStatus.grant_until_turn(u, u)
		EnemyActionCue.show(u.battle_controller, u, CardIds.ENEMY_RELIC_SWORD, u.cell)


func _guard_path(c: BattleController, u: BattleUnitState) -> Array[Vector2i]:
	var best: Array[Vector2i] = [u.cell]
	var owner: BattleUnitState
	for other in c.enemy_units:
		if other.unit_id == u.enemy_state.runtime_state.owner_id:
			owner = other
			break
	if owner == null:
		return best
	var enemies := c.get_opposing_units(u).filter(func(t): return t.is_alive() and t.is_deployed)
	var score := -INF
	for cell in c.map_data.get_cells_in_range(u.cell, 3):
		var path := BattleCardPathMovement.query_path(c, u, u.cell, cell, 3)
		if path.is_empty():
			continue
		var value := -0.1 * path.size()
		for t in enemies:
			var distance := c.map_data.get_distance(cell, t.cell)
			var detour := c.map_data.get_distance(owner.cell, cell) + distance - c.map_data.get_distance(owner.cell, t.cell)
			value += 15 * int(distance <= 2) - 3 * detour - distance
		for other in c.enemy_units:
			if other != u and other.is_alive() and other.combat_tags.has("spectral_relic") and other.has_status("opportunity"):
				if BattleHexGrid.direction_index(owner.cell, other.cell) == BattleHexGrid.direction_index(owner.cell, cell):
					value -= 12
		if value > score:
			score = value
			best = path
	return best
