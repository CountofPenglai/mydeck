extends EnemyBasicStrikeEffect
class_name FishGuardBashEffect

## 先结算整次武器打击，护甲吸收不会阻止眩晕。
func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var target: Variant = targets[0]
	if target is BattleObjectState:
		strike_target(context, target, -2)
		return
	c.perform_unit_strike_with_options_and_after_effects(context.user, target, context.card, -2, 1.0, "盾击", "weapon", {}, func():
		if target.is_alive():
			target.add_status(StunStatus.new()))
