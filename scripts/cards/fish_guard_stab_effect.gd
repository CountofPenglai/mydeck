extends EnemyBasicStrikeEffect

## 代受者随打击确定，未闪避时附加缓慢。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	if targets[0] is BattleObjectState:
		strike_target(context, targets[0], 2)
		return
	var t := GuardStatus.receiver(c, u, targets[0], true)
	c.perform_unit_strike_with_options_and_after_effects(u, targets[0], context.card, 2, 1.0, "守潮突刺", "weapon", {}, func():
		if t.is_alive() and not c.is_hostile_action_cancelled(u, t):
			t.add_status(SlowStatus.new(1)))
