extends CardEffect
class_name StandardBearerEffect

## 军旗生命周期和只读选招分离。声明后失旗仍可支付原费用执行弱化呐喊。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log := true) -> bool:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	match context.card.card_id:
		CardIds.ENEMY_BANNER_PLANT:
			return BattleStandard.placement(c, u) != BattleHexGrid.INVALID_CELL
		CardIds.ENEMY_BANNER_RETURN:
			if BattleStandard.placed(c, u) == null:
				return not context.get("planning_move", false) and u.enemy_state.active_weapon_index == 1
			return not BattleStandard.path_back(c, u).is_empty()
		CardIds.ENEMY_BANNER_LEAD:
			return not StandardTactics.approach(c, u, context.get("targeting_origin", u.cell), targets[0]).is_empty()
		CardIds.ENEMY_BANNER_SURROUND:
			return StandardTactics.thrust(c, u, targets[0]).has(targets[0])
	return true


func resolves_hostility_per_target() -> bool:
	return true


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	if context.card.card_id == CardIds.ENEMY_BANNER_SURROUND:
		return StandardTactics.thrust(context.controller, context.user, targets[0])
	return super.get_target_declaration(context, targets)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var card: CardData = context.card
	match card.card_id:
		CardIds.ENEMY_BANNER_ADVANCE:
			u.enemy_state.runtime_state.erase("must_command")
			var formation := EnemyFormationPosition.new(c, u)
			var path := BattleApproachPath.approach(c, u, 3, false, formation.score)
			BattleCardPathMovement.execute(c, u, path, card.card_name)
			c.enqueue_effect(_advance, [context], 0, card.card_name)
		CardIds.ENEMY_BANNER_SIGNAL:
			u.enemy_state.runtime_state.erase("must_command")
			LakeWaveEffect.damage(context, [targets[0]], 4)
			c.enqueue_effect(StandardTactics.mark, [c, u, targets[0], 2], 0, card.card_name)
		CardIds.ENEMY_BANNER_PLANT:
			if BattleStandard.drop(c, u, BattleStandard.placement(c, u)) == null:
				return
			u.enemy_state.runtime_state.erase("attacked")
			u.enemy_state.switch_weapon()
			ChapterTwoEnemyCatalog.apply_art_variant(u.enemy_state, &"sword")
			var t := BattleStandard.victim(c, u)
			if t != null:
				_engage(context, t, true)
		CardIds.ENEMY_BANNER_LEAD:
			_engage(context, targets[0], false)
		CardIds.ENEMY_BANNER_SURROUND:
			var victims := StandardTactics.thrust(c, u, targets[0])
			var d := u.enemy_state.intent_plan.pending_declaration
			c.strike_resolver.perform_area_strike(context, victims, 3, card.card_name, {"high_risk": d, "high_risk_bonus": 12})
			for t in victims:
				c.enqueue_effect(StandardTactics.mark, [c, u, t, 1], 0, "直刺·缓慢与仇恨")
		CardIds.ENEMY_BANNER_RETURN:
			var flag := BattleStandard.placed(c, u)
			if flag == null:
				StandardTactics.shout(c, u, true)
				return
			BattleCardPathMovement.execute(c, u, BattleStandard.path_back(c, u), card.card_name)
			c.enqueue_effect(_retrieve, [c, u, flag], 0, card.card_name)


func _retrieve(c: BattleController, u: BattleUnitState, flag: BattleObjectState) -> void:
	if not u.is_alive():
		return
	if not flag.is_active():
		StandardTactics.shout(c, u, true)
	elif BattleHexGrid.distance(u.cell, flag.cell) == 1:
		BattleStandard.pick_up(c, u, flag)
		StandardTactics.shout(c, u, false)


func _advance(context: Dictionary) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	if not u.is_alive():
		return
	for t in c.enemy_units:
		if not t.is_alive() or not t.is_deployed or u.cell_distance_to(t) > BattleStandard.AURA_RADIUS:
			continue
		t.gain_armor(9, context)
		var status := t.get_status("standard_march") as StandardMarchStatus
		if status == null:
			status = StandardMarchStatus.new()
			t.add_status(status)
		status.end_turn = t.turn_serial + 1


func _engage(context: Dictionary, t: BattleUnitState, plant: bool) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var path := BattleApproachPath.adjacent(c, u, u.cell, t.cell, 3) if plant else StandardTactics.approach(c, u, u.cell, t)
	BattleCardPathMovement.execute(c, u, path, context.card.card_name, not plant)
	c.enqueue_effect(func():
		if not u.is_alive() or not t.is_alive() or u.cell_distance_to(t) != 1:
			return
		var bonus := 4 if plant or BattleStandard.isolated(c, u, t) else 0
		c.perform_strike_with_modifier(u, t, context.card, bonus, context.card.card_name)
		if plant:
			c.enqueue_effect(_splash, [context, t], 0, "拔剑突袭"), [], 0, "进身刺击")


func _splash(context: Dictionary, primary: BattleUnitState) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	if not u.is_alive():
		return
	c.resolution_runner.begin_attack_scope()
	for t in BattleHexLines.opponents(c, u, BattleHexGrid.neighbors(u.cell)):
		if t != primary:
			var bonus := u.get_damage_bonus({"controller": c, "card": context.card, "target": t, "resolved_damage_type": CardEnums.DamageType.AGILITY})
			c.apply_damage(u, t, 6 + bonus, "拔剑突袭", {"source_card": context.card, "attack": true})
	c.resolution_runner.end_attack_scope()
