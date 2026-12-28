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


static func sweep(c: BattleController, u: BattleUnitState, origin: Vector2i) -> Array[BattleUnitState]:
	return BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(origin, u.get_attack_range()))


static func bloom_line(c: BattleController, u: BattleUnitState) -> Array[Vector2i]:
	var target: Variant = EnemyTargetSelectionService.select(c, u, c.get_hostile_target_candidates(u))
	var direction := BattleHexGrid.direction_index(u.cell, target.cell) if target != null else 0
	return BattleHexLines.cells(c.map_data, u.cell, direction, 4)


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	var u: BattleUnitState = context.user
	var c: BattleController = context.controller
	match context.card.card_id:
		CardIds.ENEMY_HOLY_SWEEP:
			return sweep(c, u, u.cell)
		CardIds.ENEMY_HOLY_BLOOM:
			var cells := bloom_line(c, u)
			if not cells.is_empty():
				cells.append_array(c.map_data.get_cells_in_range(cells.back(), 1))
			return BattleHexLines.opponents(c, u, cells)
	return super.get_target_declaration(context, targets)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var card: CardData = context.card
	match card.card_id:
		CardIds.ENEMY_HOLY_STAB:
			var t := targets[0] as BattleUnitState
			strike_target(context, t)
			c.enqueue_effect(func():
				for ally in supporters(c, u, t, u.cell):
					c.enqueue_effect(assist, [c, u, t, ally], 0, "并肩突刺·助攻"), [], 0, "并肩突刺·集结")
		CardIds.ENEMY_HOLY_SWEEP:
			BattleHexCharge.area_strike(context, sweep(c, u, u.cell), 3, card.card_name)
		CardIds.ENEMY_HOLY_BLOOM:
			# 穿刺与末端绽放独立判定。献祭、穿刺与花冠同批完成。
			var cells := bloom_line(c, u)
			c.resolution_runner.begin_attack_scope()
			c.lose_life(u, u, 4, card.card_name)
			BattleHexCharge.area_strike(context, BattleHexLines.opponents(c, u, cells), 0, card.card_name, {"committed_sacrifice": true})
			if not cells.is_empty():
				for t in BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(cells.back(), 1)):
					c.apply_damage(u, t, 10, "花冠", {"attack": true, "source_card": card})
			c.resolution_runner.end_attack_scope()
			c.enqueue_effect(_transform, [u], 0, "血绽")


static func _transform(u: BattleUnitState) -> void:
	if u.is_alive() and u.enemy_state.active_weapon_index == 0 and u.enemy_state.switch_weapon():
		ChapterTwoEnemyCatalog.apply_art_variant(u.enemy_state, &"bloom")
		u.enemy_state.runtime_state.bloom_turn = u.turn_serial


static func assist(c: BattleController, u: BattleUnitState, t: BattleUnitState, ally: BattleUnitState) -> void:
	if t.is_alive() and t.is_deployed and supporters(c, u, t, u.cell).has(ally):
		c.perform_strike(ally, t, null, "并肩突刺·助攻")
