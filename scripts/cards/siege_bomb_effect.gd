extends CardEffect
class_name SiegeBombEffect

## 三枚爆弹分别命中，共用当前出牌的爆燃记录。最后一枚直到落下才读取点名目标的位置。
func are_targets_valid(context: Dictionary = {}, _targets: Array = [], _write_log := true) -> bool:
	if context.card.card_id != CardIds.ENEMY_SIEGE_FRAGMENT:
		return true
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var t := SiegeGeometry.target(c, u.enemy_state.intent_plan.order.target)
	var origin: Vector2i = context.get("targeting_origin", u.cell)
	return t != null and AttackComponentRules.can_aim(c, u, origin, t.cell, 6, CardEnums.AttackMode.THROWN)


func get_target_declaration(context: Dictionary = {}, _targets: Array = []) -> Array[BattleUnitState]:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	if context.card.card_id == CardIds.ENEMY_SIEGE_ESCAPE:
		return BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(u.cell, 1))
	var o := u.enemy_state.intent_plan.order
	var sites := o.centers.duplicate()
	var t := SiegeGeometry.target(c, o.target)
	if t != null:
		sites.append(t.cell)
	var cells: Array[Vector2i] = []
	for site in sites:
		if AttackComponentRules.can_aim(c, u, u.cell, site, 6, CardEnums.AttackMode.THROWN):
			cells.append_array(c.map_data.get_cells_in_range(site, 1))
	return BattleHexLines.opponents(c, u, cells)


func uses_queued_resolution_steps(context: Dictionary = {}, _targets: Array = []) -> bool:
	var card := context.get("card") as CardData
	return card != null and card.card_id in [CardIds.ENEMY_SIEGE_FIRE, CardIds.ENEMY_SIEGE_FRAGMENT]


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var o := u.enemy_state.intent_plan.order
	match context.card.card_id:
		CardIds.ENEMY_SIEGE_FIRE:
			for site in o.centers:
				c.enqueue_effect(_explode, [context, site], 0, "火焰爆弹", context, 0.0)
			c.enqueue_effect(_track, [context, o.target], 0, "追踪爆弹", context, 0.0)
		CardIds.ENEMY_SIEGE_FRAGMENT:
			_track(context, o.target)
		CardIds.ENEMY_SIEGE_ESCAPE:
			EnemyActionCue.show(c, u, context.card.card_id, u.cell)
			for t in BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(u.cell, 1)):
				c.apply_damage(u, t, 4, "爆破脱身", {"source_card": context.card, "fixed_damage": true, "area": true, "explosion": true, "attack": true})
				c.enqueue_effect(c.force_move_away, [t, u.cell, 1, u], 0, "脱身击退", context)
			c.enqueue_effect(_escape, [c, u], 0, "向队友撤退", context)


func _track(context: Dictionary, id: int) -> void:
	var t := SiegeGeometry.target(context.controller, id)
	if t != null:
		_explode(context, t.cell)


func _explode(context: Dictionary, cell: Vector2i) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	if not AttackComponentRules.can_aim(c, u, u.cell, cell, 6, CardEnums.AttackMode.THROWN):
		return
	EnemyActionCue.show(c, u, card.card_id, cell)
	# 直到弹体落地才刷新火场、伤害和爆燃。下一颗仍由原队列依次复核。
	c.enqueue_effect(_detonate, [context, cell], 0, card.card_name, context)


func _detonate(context: Dictionary, cell: Vector2i) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	var fire := card.card_id == CardIds.ENEMY_SIEGE_FIRE
	for hit in c.map_data.get_cells_in_range(cell, 1):
		var t := c.get_unit_at_cell(hit)
		if t != null:
			var damage := 6 if not fire and hit == cell else 4
			c.apply_damage(u, t, damage, card.card_name, {"damage_kind": CardEnums.DamageKind.FIRE if fire else CardEnums.DamageKind.PHYSICAL, "source_card": card, "fixed_damage": true, "area": true, "explosion": true, "attack": true})
	if fire:
		c.apply_base_surface_element(cell, BattleSurfaceState.Element.FIRE, {"source": u, "source_cell": u.cell, "volley": true})


func _escape(c: BattleController, u: BattleUnitState) -> void:
	if not u.is_alive() or not u.can_start_voluntary_movement():
		return
	var group := SiegeOrders.team(c)
	var best: Array[Vector2i] = []
	var score := -INF
	for cell in c.map_data.get_cells_in_range(u.cell, 3):
		var path := BattleCardPathMovement.query_path(c, u, u.cell, cell, 3)
		if path.is_empty():
			continue
		var distance := EnemyTendencyRules.nearest_distance(c, u, cell)
		var value := float(distance)
		for role in [SiegeOrders.K, SiegeOrders.S]:
			var ally := group.get(role) as BattleUnitState
			if ally != null and distance > EnemyTendencyRules.nearest_distance(c, u, ally.cell):
				value = maxf(value, distance + 8 - 2 * c.map_data.get_distance(cell, ally.cell))
		if value > score:
			best = path
			score = value
	if not best.is_empty():
		BattleCardPathMovement.execute(c, u, best, "爆破脱身")
