extends CardEffect
class_name PenitentEffect

## 公开点名锁人，投掷落点与推行路径留到实际出手时计算。
func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func is_unit_target_allowed(context: Dictionary = {}, t: BattleUnitState = null) -> bool:
	return t != context.user and (context.card.card_id == CardIds.ENEMY_PENITENT_SENTENCE or t.faction != context.user.faction)


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	var u: BattleUnitState = context.user
	var c: BattleController = context.controller
	var origin: Vector2i = context.get("targeting_origin", u.cell)
	match context.card.card_id:
		CardIds.ENEMY_PENITENT_RIDE:
			var d := context.get("declaration", u.enemy_state.intent_plan.pending_declaration if u.enemy_state.intent_plan != null else null) as EnemyIntentDeclaration
			var broken := u.enemy_state.runtime_state.has("broken") if d == null or context.get("planning_move", false) else d.berserk
			return not PenitentRoutes.route(c, u, origin, targets[0], broken).is_empty()
		CardIds.ENEMY_PENITENT_SENTENCE, CardIds.ENEMY_PENITENT_VERDICT:
			if BattleHexGrid.distance(origin, targets[0].cell) != 1:
				return false
			# 声明查询统一在 reachable 中计算落点和收益，实际出牌必须重验是否还有空格。
			if context.get("planning_move", false):
				return true
			var wild: bool = context.card.card_id == CardIds.ENEMY_PENITENT_SENTENCE
			return PenitentAttacks.landing(c, u, targets[0], origin, wild).cell != BattleHexGrid.INVALID_CELL
	return true


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var blood: bool = context.card.card_id == CardIds.ENEMY_PENITENT_BLOOD
	match context.card.card_id:
		CardIds.ENEMY_PENITENT_MARCH, CardIds.ENEMY_PENITENT_BLOOD:
			return PenitentAttacks.victims(c, u, PenitentAttacks.march(c, u, blood), blood)
		CardIds.ENEMY_PENITENT_RIDE:
			var line := _plow(c, u, targets[0])
			if line.is_empty():
				return []
			return BattleHexLines.opponents(c, u, line.cells)
		CardIds.ENEMY_PENITENT_STAMPEDE:
			var line := _stampede(c, u)
			var victims := BattleHexLines.opponents(c, u, line.cells)
			var slash := _slash_target(c, u, line.path.back())
			if slash != null and not victims.has(slash):
				victims.append(slash)
			return victims
	return super.get_target_declaration(context, targets)


static func _plow(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> Dictionary:
	var d := u.enemy_state.intent_plan.pending_declaration
	var route := PenitentRoutes.route(c, u, u.cell, t, d.berserk)
	if route.is_empty():
		return {}
	return BattleHexCharge.trace(c, u, route.direction, 6, u.cell, route.options)


static func _stampede(c: BattleController, u: BattleUnitState) -> Dictionary:
	var step := u.enemy_state.intent_plan.pending_declaration
	return BattleHexCharge.trace(c, u, step.warning_direction, 4, u.cell, PenitentRules.charge_options())


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var card: CardData = context.card
	match card.card_id:
		CardIds.ENEMY_PENITENT_MARCH, CardIds.ENEMY_PENITENT_BLOOD:
			var blood := card.card_id == CardIds.ENEMY_PENITENT_BLOOD
			if not blood:
				u.gain_armor(6, context)
			var path := PenitentAttacks.march(c, u, blood)
			var motion := BattleCardPathMovement.execute(c, u, path, card.card_name)
			c.enqueue_effect(_sweep, [context, motion, blood], 0, card.card_name)
		CardIds.ENEMY_PENITENT_VERDICT, CardIds.ENEMY_PENITENT_SENTENCE:
			_throw(context, targets[0], card.card_id == CardIds.ENEMY_PENITENT_SENTENCE)
		CardIds.ENEMY_PENITENT_RIDE:
			var line := _plow(c, u, targets[0])
			if not line.is_empty():
				BattleHexCharge.resolve(context, line)
		CardIds.ENEMY_PENITENT_STAMPEDE:
			BattleHexCharge.resolve(context, _stampede(c, u), func(_cells, _reef): _slash(context))


func _sweep(context: Dictionary, motion: Dictionary, blood: bool) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	if not u.is_alive() or not u.is_deployed:
		return
	var area := {}
	if blood:
		for cell in motion.visited:
			for point in c.map_data.get_cells_in_range(cell, 1):
				area[point] = true
	else:
		for point in PenitentAttacks.sector(c, u, u.cell):
			area[point] = true
	c.resolution_runner.begin_attack_scope()
	for t in c.units:
		if t != u and (blood or t.faction != u.faction) and t.is_alive() and t.is_deployed and area.has(t.cell):
			_hit(context, t, 7 if blood else 5)
	c.resolution_runner.end_attack_scope()


func _throw(context: Dictionary, t: BattleUnitState, wild: bool) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	if not t.is_alive() or u.cell_distance_to(t) != 1 or c.should_cancel_hostile_effect(u, t, context.card.card_name):
		return
	var cell: Vector2i = PenitentAttacks.landing(c, u, t, u.cell, wild).cell
	if cell == BattleHexGrid.INVALID_CELL or not BattleForcedMovement.toss(c, t, cell, context.card.card_name):
		return
	c.enqueue_effect(_impact, [context, t, cell, wild], 0, "投掷落地")


func _impact(context: Dictionary, victim: BattleUnitState, cell: Vector2i, wild: bool) -> void:
	var c: BattleController = context.controller
	c.resolution_runner.begin_attack_scope()
	if victim.is_alive():
		_hit(context, victim, 12 if wild else 8)
	if wild:
		for t in c.units:
			if t != victim and t.is_alive() and t.is_deployed and BattleHexGrid.distance(t.cell, cell) <= 1:
				_hit(context, t, 8)
	c.resolution_runner.end_attack_scope()


func _hit(context: Dictionary, t: BattleUnitState, base: int) -> void:
	var u: BattleUnitState = context.user
	var bonus := u.get_damage_bonus({"controller": context.controller, "target": t, "card": context.card, "resolved_damage_type": CardEnums.DamageType.STRENGTH})
	context.controller.apply_damage(u, t, base + bonus, context.card.card_name, {"source_card": context.card, "attack": true})


static func _slash_target(c: BattleController, u: BattleUnitState, origin: Vector2i) -> BattleUnitState:
	var adjacent := BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(origin, 1))
	adjacent.sort_custom(func(a, b): return EnemyTargetSelectionService.precedes(c, u, a, b, origin, origin))
	return adjacent.front() if not adjacent.is_empty() else null


func _slash(context: Dictionary) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	if not u.is_alive() or not u.is_deployed:
		return
	var target := _slash_target(c, u, u.cell)
	if target != null:
		c.perform_strike(u, target, context.card, "奔踏追斩")
