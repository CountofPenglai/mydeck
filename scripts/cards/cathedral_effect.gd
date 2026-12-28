extends CardEffect
class_name CathedralEffect

## 神谕与两阶段首领共用奇迹结算。普通招式从当前步骤读预警，追加奇迹只认公开时的快照。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func resolves_hostility_per_target() -> bool:
	return true


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log := true) -> bool:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	match context.card.card_id:
		CardIds.ENEMY_GOD_WING:
			return targets.size() == 1 and targets[0] is BattleUnitState and u.cell_distance_to(targets[0]) <= 7
		CardIds.ENEMY_PALADIN_THROW:
			return CathedralMoves.grab(c, u) != null
		CardIds.ENEMY_GOD_ORACLE:
			var oracle := u.get_status("oracle") as OracleStatus
			if oracle == null or oracle.warning == null or CardRegistry.get_card(oracle.miracle).is_movement_blocked_for(u):
				return false
			if oracle.miracle == CardIds.ENEMY_GOD_FALL:
				return oracle.warning.warning_origin == u.cell
			if oracle.miracle == CardIds.ENEMY_GOD_WING:
				return _oracle_target(c, u, oracle) != null
	return true


func _oracle_target(c: BattleController, u: BattleUnitState, oracle: OracleStatus) -> BattleUnitState:
	for t in c.get_opposing_units(u):
		if t.is_deployed and oracle.warning.target_ids.has(t.unit_id) and u.cell_distance_to(t) <= 7:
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
		if id == CardIds.ENEMY_GOD_WING:
			t = _oracle_target(c, u, oracle)
	var label := CardRegistry.get_card(id).card_name
	# 神谕此时已经还原为真正的奇迹。迫阵、擒杀和万军之剑需要等实际受招者确定。
	if id not in [CardIds.ENEMY_PALADIN_PRESS, CardIds.ENEMY_PALADIN_THROW, CardIds.ENEMY_GOD_BLADES]:
		c.cathedral_presented.emit(id, u, t, d)
	match id:
		CardIds.ENEMY_PALADIN_PRESS:
			var primary := CathedralMoves.press_target(c, u, u.cell, true)
			var victims := CathedralMoves.sharing(c, u, primary)
			c.cathedral_presented.emit(id, u, primary, d)
			for victim in victims:
				_hit(context, victim, roundi(30.0 / victims.size()), label)
			for victim in victims:
				if victim.is_alive() and not c.is_hostile_action_cancelled(u, victim):
					c.force_move_away(victim, u.cell, maxi(1, 4 - victims.size()), u)
		CardIds.ENEMY_PALADIN_DOUBLE:
			var plan := u.enemy_state.intent_plan
			var mark := func(victim: BattleUnitState, loss: int):
				if loss > 0:
					plan.paladin_marks.append(victim.unit_id)
			BattleHexCharge.resolve(context, CathedralMoves.double_line(c, u, t, mark), func(_cells, _wall):
				c.cathedral_presented.emit(CathedralBattle.CHARGE_LANDED, u, t, null))
		CardIds.ENEMY_PALADIN_THROW:
			var victim := CathedralMoves.grab(c, u)
			if victim != null and not c.should_cancel_hostile_effect(u, victim, label, card):
				c.cathedral_presented.emit(id, u, victim, d)
				_hit(context, victim, 14, label)
				if victim.is_alive():
					BattleForcedMovement.throw_over(c, u, victim)
		CardIds.ENEMY_PALADIN_GUARD:
			u.gain_armor(10, context)
			OpportunityStatus.grant_until_turn(u, u)
		CardIds.ENEMY_PALADIN_VERDICT:
			_area(context, d.warning_cells, 16, label)
			for cell in d.warning_cells:
				var obj := c.get_battle_object_at_cell(cell)
				if obj != null and obj.can_be_damaged():
					c.apply_object_damage(u, obj, 16, label, {"source_card": card})
		CardIds.ENEMY_GOD_CUP:
			if c.cathedral != null:
				c.heal_unit(u, u, 20 * c.cathedral.clear_cups(), label)
		CardIds.ENEMY_GOD_THIRST:
			u.active_attack_lifesteal_cards[card.get_instance_id()] = true
			for victim in c.get_opposing_units(u):
				if victim.is_deployed:
					_hit(context, victim, 8, label)
		CardIds.ENEMY_GOD_SHIELD:
			u.gain_armor(24, context)
			for victim in BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(u.cell, 2)):
				if not c.should_cancel_hostile_effect(u, victim, label, card):
					c.force_move_away(victim, u.cell, 2, u)
			OpportunityStatus.grant_until_turn(u, u)
		CardIds.ENEMY_GOD_STRIP:
			var total := 0
			var victims: Array[BattleUnitState] = []
			for victim in c.get_opposing_units(u):
				if victim.is_deployed and not c.should_cancel_hostile_effect(u, victim, label, card):
					total += victim.lose_armor(8, context)
					victims.append(victim)
			u.gain_armor(total, context)
			for victim in victims:
				c.force_move_toward(victim, u.cell, 3, u)
		CardIds.ENEMY_GOD_WING:
			var health := t.get_current_health()
			c.perform_strike_with_modifier(u, t, card, 8, label)
			var marked := health > t.get_current_health()
			c.enqueue_effect(func():
				if not u.is_alive() or not t.is_alive():
					return
				var destination := CathedralMoves.landing(c, u, t)
				if destination == BattleHexGrid.INVALID_CELL or not c.apply_transfer_to_cell(u, destination, label):
					return
				c.cathedral_presented.emit(CathedralBattle.WING_LANDED, u, t, null)
				if marked:
					c.enqueue_effect(func():
						if u.is_alive() and t.is_alive() and u.cell_distance_to(t) == 1:
							c.cathedral_presented.emit(CathedralBattle.WING_SLAM, u, t, null)
							_area(context, c.map_data.get_cells_in_range(t.cell, 2), 8, label), [], 0, label, context), [], 0, label, context)
		CardIds.ENEMY_GOD_FALL:
			_fall(context, d, label)
		CardIds.ENEMY_GOD_BLADES:
			var victims := BattleHexLines.opponents(c, u, CathedralMoves.blades(c, d.warning_origin))
			c.cathedral_presented.emit(id, u, victims.front() if not victims.is_empty() else null, d)
			c.strike_resolver.perform_area_strike(context, victims, 6, label)
		CardIds.ENEMY_GOD_RAIN:
			for center in d.target_cells:
				_area(context, CathedralMoves.rain(c, center), 10, label)


func _fall(context: Dictionary, d: EnemyIntentDeclaration, label: String) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var line := BattleHexCharge.trace(c, u, d.warning_direction, 8, u.cell, CathedralMoves.fall_options(u))
	BattleHexCharge.resolve(context, line, func(_steps, wall):
		c.cathedral_presented.emit(CathedralBattle.CHARGE_LANDED, u, null, null)
		if wall:
			c.apply_damage(u, u, 10, "撞墙", DamageContext.fixed_metadata())
		c.enqueue_effect(func():
			if u.is_alive():
				_area(context, c.map_data.get_cells_in_range(u.cell, 2), 10, label), [], 0, "折翼坠击落地"))


func _area(context: Dictionary, area: Array[Vector2i], amount: int, label: String) -> void:
	for victim in BattleHexLines.opponents(context.controller, context.user, area):
		_hit(context, victim, amount, label)


func _hit(context: Dictionary, t: BattleUnitState, amount: int, label: String) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	# 表中给的是最终基线，剔除武器面板已经计入的力量，仅叠加实际战斗修正。
	var bonus := u.get_damage_bonus({"controller": c, "target": t, "card": context.card, "resolved_damage_type": CardEnums.DamageType.STRENGTH})
	c.apply_damage(u, t, amount + bonus - CharacterAttributeRules.get_damage_bonus(u.get_strength()), label, {"source_card": context.card, "attack": true})
