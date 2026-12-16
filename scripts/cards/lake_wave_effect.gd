extends CardEffect
class_name LakeWaveEffect

## 读取声明时保存的三条线。施法者被推离原位也不改变实际命中区域。
func get_target_declaration(context: Dictionary = {}, _targets: Array = []) -> Array[BattleUnitState]:
	var u := context.user as BattleUnitState
	var d := u.enemy_state.intent_plan.pending_declaration
	if d == null:
		return []
	return BattleHexLines.opponents(context.controller, u, d.warning_cells)


func play(context: Dictionary = {}, targets: Array = []) -> void:
	damage(context, get_target_declaration(context, targets), 7)


static func damage(context: Dictionary, victims: Array[BattleUnitState], base: int) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	c.resolution_runner.begin_attack_scope()
	for t in victims:
		var bonus := u.get_damage_bonus({"controller": c, "card": card, "target": t, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE})
		c.apply_damage(u, t, base + bonus, card.card_name, {"source_card": card, "attack": true})
	c.resolution_runner.end_attack_scope()
