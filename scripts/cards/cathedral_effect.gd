extends CardEffect
class_name CathedralEffect

## 神谕与两阶段首领共用奇迹结算。普通招式从当前步骤读预警，追加奇迹只认公开时的快照。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log := true) -> bool:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	match context.card.card_id:
		CardIds.ENEMY_GOD_WING:
			return targets.size() == 1 and targets[0] is BattleUnitState and CathedralMoves.landing(c, u, targets[0]) != BattleHexGrid.INVALID_CELL
		CardIds.ENEMY_GOD_ORACLE:
			var oracle := u.get_status("oracle") as OracleStatus
			if oracle == null or oracle.warning == null or CardRegistry.get_card(oracle.miracle).is_movement_blocked_for(u):
				return false
			if oracle.miracle == CardIds.ENEMY_GOD_FALL:
				return oracle.warning.warning_origin == u.cell
			if oracle.miracle in [CardIds.ENEMY_GOD_CUP, CardIds.ENEMY_GOD_WING]:
				return _oracle_target(c, u, oracle) != null
	return true


func _oracle_target(c: BattleController, u: BattleUnitState, oracle: OracleStatus) -> BattleUnitState:
	if oracle.miracle == CardIds.ENEMY_GOD_CUP:
		return CathedralMoves.select_target(c, u, false)
	for t in c.get_opposing_units(u):
		if t.is_deployed and oracle.warning.target_ids.has(t.unit_id) and u.cell_distance_to(t) <= 5 and CathedralMoves.landing(c, u, t) != BattleHexGrid.INVALID_CELL:
			return t
	return null


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	var id := card.card_id
	var d := u.enemy_state.intent_plan.pending_declaration
	var t := targets[0] as BattleUnitState if not targets.is_empty() else null
	if id == CardIds.ENEMY_GOD_ORACLE:
		var oracle := u.get_status("oracle") as OracleStatus
		id = oracle.miracle
		d = oracle.warning
		if id in [CardIds.ENEMY_GOD_CUP, CardIds.ENEMY_GOD_WING]:
			t = _oracle_target(c, u, oracle)
	var label := CardRegistry.get_card(id).card_name
	var adjacent := c.map_data.get_cells_in_range(u.cell, 1)
	match id:
		CardIds.ENEMY_PALADIN_PRESS:
			for victim in BattleHexLines.opponents(c, u, CathedralMoves.fan(c, u, u.cell)):
				_hit(context, victim, 6, label)
				if victim.is_alive() and not c.is_hostile_action_cancelled(u, victim):
					c.force_move_away(victim, u.cell, 1, u)
		CardIds.ENEMY_PALADIN_DOUBLE:
			c.perform_strike(u, t, card, label)
			c.enqueue_effect(func():
				if u.is_alive() and t.is_alive() and u.cell_distance_to(t) <= u.get_attack_range():
					c.perform_strike_with_modifier(u, t, card, 3, label), [], 0, "回身第二斩", context)
		CardIds.ENEMY_PALADIN_GUARD:
			u.gain_armor(10, context)
		CardIds.ENEMY_PALADIN_VERDICT:
			_area(context, d.warning_cells, 16, label)
			for cell in d.warning_cells:
				var obj := c.get_battle_object_at_cell(cell)
				if obj != null and obj.can_be_damaged():
					c.apply_object_damage(u, obj, 16, label, {"source_card": card})
		CardIds.ENEMY_GOD_CUP:
			if t != null:
				_hit(context, t, 6, label)
				c.heal_unit(u, u, 12, label)
		CardIds.ENEMY_GOD_THIRST:
			u.active_attack_lifesteal_cards[card.get_instance_id()] = true
			for victim in c.get_opposing_units(u):
				if victim.is_deployed:
					_hit(context, victim, 6, label)
		CardIds.ENEMY_GOD_SHIELD:
			u.gain_armor(14, context)
			for victim in BattleHexLines.opponents(c, u, adjacent):
				if not c.should_cancel_hostile_effect(u, victim, label, card):
					c.force_move_away(victim, u.cell, 2, u)
		CardIds.ENEMY_GOD_STRIP:
			var total := 0
			for victim in c.get_opposing_units(u):
				if victim.is_deployed and not c.should_cancel_hostile_effect(u, victim, label, card):
					total += victim.lose_armor(6, context)
			u.gain_armor(total, context)
		CardIds.ENEMY_GOD_WING:
			if t == null or not c.apply_transfer_to_cell(u, CathedralMoves.landing(c, u, t), label):
				return
			c.enqueue_effect(func():
				if u.is_alive() and t.is_alive() and u.cell_distance_to(t) == 1:
					c.perform_strike_with_modifier(u, t, card, 2, label), [], 0, label, context)
		CardIds.ENEMY_GOD_FALL:
			_fall(context, d, label)
		CardIds.ENEMY_GOD_BLADES:
			for victim in BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(u.cell, u.get_attack_range())):
				c.perform_strike_with_options(u, victim, card, 2, 1.0, label, "weapon", {"area_strike": true})
		CardIds.ENEMY_GOD_RAIN:
			for center in d.target_cells:
				_area(context, c.map_data.get_cells_in_range(center, 1), 10, label)


func _fall(context: Dictionary, d: EnemyIntentDeclaration, label: String) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var line := BattleHexCharge.trace(c, u, d.warning_direction, 6)
	BattleHexCharge.execute(c, u, line, label, func(steps, wall):
		var area := BattleHexLines.cells(c.map_data, d.warning_origin, d.warning_direction, steps.size(), 3)
		_area(context, area.filter(func(cell): return d.warning_path.has(cell)), 10, label)
		if wall:
			c.apply_damage(u, u, 6, "撞墙", DamageContext.fixed_metadata())
		_area(context, c.map_data.get_cells_in_range(u.cell, 1), 6, label))


func _area(context: Dictionary, area: Array[Vector2i], amount: int, label: String) -> void:
	for victim in BattleHexLines.opponents(context.controller, context.user, area):
		_hit(context, victim, amount, label)


func _hit(context: Dictionary, t: BattleUnitState, amount: int, label: String) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	# 表中给的是最终基线，剔除武器面板已经计入的力量，仅叠加实际战斗修正。
	var bonus := u.get_damage_bonus({"controller": c, "target": t, "card": context.card, "resolved_damage_type": CardEnums.DamageType.STRENGTH})
	c.apply_damage(u, t, amount + bonus - CharacterAttributeRules.get_damage_bonus(u.get_strength()), label, {"source_card": context.card, "attack": true})
