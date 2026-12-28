extends CardEffect
class_name DefensiveStanceCardEffect

func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null:
		return
	# 切换失败不阻止后续；切入派生全部结算后才进入架势并获得一次性减免。
	c.enqueue_effect(Callable(c, "switch_prepared_weapon"), [u], 0, "防御架势：切换武器", context, 0.0)
	c.enqueue_effect(Callable(self, "_defend"), [c, u, context], 0, "防御架势", context)

func _defend(c: BattleController, u: BattleUnitState, context: Dictionary) -> void:
	WarriorStanceService.enter_stance(c, u, context)
	AttackDefenseStatus.grant(u, AttackDefenseStatus.REDUCTION, 8)

func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true
