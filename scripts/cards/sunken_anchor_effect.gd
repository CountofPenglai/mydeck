extends CardEffect

## 轰落按首次碰撞，呼唤按声明的固定范围，挥锚按已公开转向和实际链长。
func resolves_hostility_per_target() -> bool:
	return true


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	if targets.size() != 1 or not targets[0] is BattleUnitState:
		return false
	if context.card.card_id != CardIds.ENEMY_ANCHOR_CALL or context.get("planning_move", false):
		return true
	var u := context.user as BattleUnitState
	var d := context.get("declaration", u.enemy_state.intent_plan.pending_declaration) as EnemyIntentDeclaration
	if d == null or d.warning_cells.is_empty():
		return false
	var obj := SunkenHuntCoordination.anchor(context.controller, u)
	return (d.partner_id == u.unit_id and u.enemy_state.runtime_state.get("solo_last", &"") == &"anchor_call") or (obj != null and d.partner_id == obj.object_id)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var d := u.enemy_state.intent_plan.pending_declaration
	match context.card.card_id:
		CardIds.ENEMY_ANCHOR_THROW:
			SunkenHuntCoordination.collect(c, u)
			var line := SunkenHuntCoordination.trajectory(c, u, targets[0])
			_damage(context, line.area, func(t): return 9 if t == line.direct else 3)
			c.enqueue_effect(SunkenHuntCoordination.place, [c, u, line.path, context], 0, "湖底裂隙", context)
		CardIds.ENEMY_ANCHOR_CALL:
			_damage(context, d.warning_cells, func(t): return 10 if c.surface_state.is_water(t.cell) else 7)
			FishPriestTideEffect.flood(context, d.warning_cells)
		CardIds.ENEMY_ANCHOR_RECALL:
			var zone := SunkenHuntCoordination.sweep(c, u, d.warning_direction)
			_damage(context, zone.area, func(t): return 10 if zone.outer.has(t.cell) else 5)
			c.enqueue_effect(SunkenHuntCoordination.collect, [c, u], 0, "收锚", context)


func _damage(context: Dictionary, cells: Array[Vector2i], base: Callable) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	c.resolution_runner.begin_attack_scope()
	for t in BattleHexLines.opponents(c, u, cells):
		var bonus := u.get_damage_bonus({"controller": c, "card": card, "target": t, "resolved_damage_type": card.damage_type})
		c.apply_damage(u, t, int(base.call(t)) + bonus, card.card_name, {"source_card": card, "attack": true})
	c.resolution_runner.end_attack_scope()
