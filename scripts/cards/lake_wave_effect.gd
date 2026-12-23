extends CardEffect
class_name LakeWaveEffect

## 读取声明时保存的五条线和方向。施法者被推离原位也不改变实际命中区域。
func get_target_declaration(context: Dictionary = {}, _targets: Array = []) -> Array[BattleUnitState]:
	var u := context.user as BattleUnitState
	var d := u.enemy_state.intent_plan.pending_declaration
	if d == null:
		return []
	return BattleHexLines.opponents(context.controller, u, d.warning_cells)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var step := u.enemy_state.intent_plan.pending_declaration
	if step == null or step.warning_direction < 0:
		return
	var victims := get_target_declaration(context, targets)
	damage(context, victims, 12)
	# 每条线按由远到近的顺序推，让前方单位先腾出位置。方向不受主祭后续位移影响。
	var forward := BattleHexGrid.AXIAL_DIRECTIONS[step.warning_direction]
	victims.sort_custom(func(a, b): return step.warning_cells.find(a.cell) > step.warning_cells.find(b.cell))
	for t in victims:
		c.enqueue_effect(_push, [c, u, t, forward], 0, "潮水推动", context)
	for cell in step.warning_cells:
		c.enqueue_effect(c.apply_base_surface_element, [cell, BattleSurfaceState.Element.WATER], 0, "大潮铺水", context, 0.0)
	c.enqueue_effect(_rally, [context], 0, "大潮警戒", context)


func _push(c: BattleController, u: BattleUnitState, t: BattleUnitState, forward: Vector2i) -> void:
	if t.is_alive() and t.is_deployed:
		c.force_move_away(t, BattleForcedMovement.next_cell(t.cell, -forward), 2, u)


func _rally(context: Dictionary) -> void:
	var u := context.user as BattleUnitState
	if not u.is_alive():
		return
	for ally in HighPriestRules.wet_allies(context.controller, u):
		ally.gain_armor(4, context)
		OpportunityStatus.grant_until_turn(ally, u)


static func damage(context: Dictionary, victims: Array[BattleUnitState], base: int) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	c.resolution_runner.begin_attack_scope()
	for t in victims:
		var bonus := u.get_damage_bonus({"controller": c, "card": card, "target": t, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE})
		c.apply_damage(u, t, base + bonus, card.card_name, {"source_card": card, "attack": true})
	c.resolution_runner.end_attack_scope()
