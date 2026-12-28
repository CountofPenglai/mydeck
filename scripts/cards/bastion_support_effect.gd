extends CardEffect
class_name BastionSupportEffect

## 包扎锁定受援者，祷告在实际发动时数留守者。独立命中共用马丁本人的协攻来源。
func resolves_hostility_per_target() -> bool:
	return true


## 走位与支付前按单体射程校验。响应后各段独立重验，首名目标失效不应取消其他人的攻击。
func get_target_type_for_mode(context: Dictionary = {}, _mode: int = CardEnums.CardPlayMode.NORMAL, default_type: int = CardEnums.TargetType.NONE) -> int:
	if context.has("confirmed_target_declaration") and context.card.card_id == CardIds.ENEMY_MARTIN_PRAY:
		return CardEnums.TargetType.ALL
	return default_type


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	if context.card.card_id != CardIds.ENEMY_MARTIN_PRAY:
		return super.get_target_declaration(context, targets)
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var candidates: Array[BattleUnitState] = []
	for t in c.get_opposing_units(u):
		if c._targets_are_valid(u, context.card, [t], false):
			candidates.append(t)
	candidates.sort_custom(func(a, b): return EnemyTargetSelectionService.precedes(c, u, a, b))
	var declared: Array[BattleUnitState] = []
	if not candidates.is_empty():
		for i in MartinCompanion.at_home(c, u):
			declared.append(candidates[i % candidates.size()])
	return declared


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	if context.card.card_id == CardIds.ENEMY_MARTIN_BANDAGE:
		var d := u.enemy_state.intent_plan.pending_declaration
		for ally in BastionInfantry.allies(c, u, u.cell, 3):
			if d.target_ids.has(ally.unit_id):
				MartinCompanion.attach(c, u, ally)
		return
	var declared: Array = context.confirmed_target_declaration if context.has("confirmed_target_declaration") else get_target_declaration(context, targets)
	for t in declared:
		c.enqueue_effect(_prayer, [context, t], 0, "齐声祷告", context)


static func _prayer(context: Dictionary, t: BattleUnitState) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	if not c._targets_are_valid(u, context.card, [t], false):
		return
	var bonus := u.get_damage_bonus({"controller": c, "card": context.card, "target": t, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE})
	c.apply_damage(u, t, 2 + bonus, "齐声祷告", {"source_card": context.card, "attack": true, "range_type": EquipmentData.WeaponRangeType.RANGED})


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


static func armor(c: BattleController, u: BattleUnitState, radius: int, amount: int, context: Dictionary) -> void:
	for ally in c.units:
		if ally.faction == u.faction and ally.is_deployed and ally.is_alive() and u.cell_distance_to(ally) <= radius:
			ally.gain_armor(amount, context)
