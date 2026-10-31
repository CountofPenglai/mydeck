extends EnemyBasicStrikeEffect
class_name EnemyHungryBiteEffect

## 眩晕在整次打击后检查水域；零伤害也有效，已死亡目标不再加状态。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if targets.size() == 1 and targets[0] is BattleObjectState:
		super.play(context, targets)
		return
	if c == null or u == null or targets.size() != 1 or not targets[0] is BattleUnitState:
		return
	c.perform_unit_strike_with_after_effects(u, targets[0], card, card.card_name, card.resolve_equipment_slot(context), Callable(self, "_after").bind(c, targets[0]))

func _after(c: BattleController, target: BattleUnitState) -> void:
	if target.is_alive() and BattleCombatConditions.on_water(c, target.cell):
		var stun := StunStatus.new()
		stun.stacks = 1
		target.add_status(stun)
