extends StatusEffect
class_name PoisonStatus

## 中毒独立于产生它的毒沼。先失去生命，再衰减一层。
func _init() -> void:
	status_id = "poison"
	display_name = "中毒"
	trigger_priorities = {"on_turn_end": BattleEffectPriority.PENALTY}


func on_turn_end(unit: BattleUnitState, context: Dictionary = {}) -> void:
	var c := context.get("controller") as BattleController
	if c != null and unit.can_receive_pending_effects() and stacks > 0:
		c.lose_life(null, unit, stacks, "中毒")
		add_stacks(-1)
