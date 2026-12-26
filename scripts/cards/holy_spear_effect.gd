extends EnemyBasicStrikeEffect
class_name HolySpearEffect

## 助攻者在首击之后按实际顺位逐个重验，不消费其 AP 或预告。
static func supporters(c: BattleController, u: BattleUnitState, target: BattleUnitState, origin: Vector2i) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	for ally in c.turn_order if not c.turn_order.is_empty() else c.units:
		if not target.is_alive() or not target.is_deployed or c.is_unit_concealed(target):
			break
		if ally == u or ally.faction != u.faction or not ally.is_alive() or not ally.is_deployed or ally.enemy_state == null:
			continue
		var weapon := ally.enemy_state.get_active_weapon()
		if weapon != null and weapon.range_type == EquipmentData.WeaponRangeType.MELEE and c.map_data.get_distance(ally.cell, origin) == 1 \
				and ally.cell_distance_to(target) <= ally.get_attack_range() and ally.can_use_attack_mode("weapon", {"controller": c, "target": target}):
			result.append(ally)
	return result


static func aim(c: BattleController, u: BattleUnitState, origin: Vector2i, line: bool) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	var score := -1
	for direction in 6:
		var cells := BattleHexLines.cells(c.map_data, origin, direction, 4) if line else BattleHexLines.fan(c.map_data, origin, direction, 2)
		var hits := BattleHexLines.opponents(c, u, cells).size()
		if hits > score or (score == hits and cells.size() > best.size()):
			score = hits
			best = cells
	return best


static func sweep(c: BattleController, u: BattleUnitState, origin: Vector2i) -> Array[BattleUnitState]:
	var cells := aim(c, u, origin, false) if u.enemy_state.active_weapon_index == 1 else c.map_data.get_cells_in_range(origin, 1)
	return BattleHexLines.opponents(c, u, cells)


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	var u := context.user as BattleUnitState
	match context.card.card_id:
		CardIds.ENEMY_HOLY_SWEEP:
			return sweep(context.controller, u, u.cell)
		CardIds.ENEMY_HOLY_BLOOM:
			var step := u.enemy_state.intent_plan.pending_declaration
			if step != null:
				return BattleHexLines.opponents(context.controller, u, step.warning_cells)
	return super.get_target_declaration(context, targets)


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	if card.card_id == CardIds.ENEMY_HOLY_STAB:
		var t := targets[0] as BattleUnitState
		strike_target(context, t)
		c.enqueue_effect(func():
			for ally in supporters(c, u, t, u.cell):
				c.enqueue_effect(Callable(HolySpearEffect, "assist"), [c, u, t, ally], 0, "并肩突刺·助攻"), [], 0, "并肩突刺·集结")
		return
	var bloom := card.card_id == CardIds.ENEMY_HOLY_BLOOM
	var affected := get_target_declaration(context, targets)
	# 献祭与挥击同批，允许为本次招式付出最后的生命。
	c.resolution_runner.begin_attack_scope()
	if bloom:
		c.lose_life(u, u, 4, "殉圣")
	for victim in affected:
		c.perform_strike_with_options(u, victim, card, 4 if bloom else 0, 1.0, card.card_name, "weapon", {"area_strike": true, "committed_sacrifice": bloom})
	c.resolution_runner.end_attack_scope()
	if bloom:
		c.enqueue_effect(func():
			if u.is_alive() and u.enemy_state.active_weapon_index == 0:
				if u.enemy_state.switch_weapon():
					ChapterTwoEnemyCatalog.apply_art_variant(u.enemy_state, &"bloom")
				u.enemy_state.runtime_state.bloom_turn = u.turn_serial, [], 0, "血绽")


static func assist(c: BattleController, u: BattleUnitState, t: BattleUnitState, ally: BattleUnitState) -> void:
	if t.is_alive() and t.is_deployed and supporters(c, u, t, u.cell).has(ally):
		c.perform_strike(ally, t, null, "并肩突刺·助攻")
