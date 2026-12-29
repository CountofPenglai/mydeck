extends CardEffect
class_name RangerOverdrawnInspirationCardEffect

@export_range(1, 9, 1) var draw_count: int = 4


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	# 保留实际抽出的战斗实例，同名牌、派生抽牌均不计入。
	user.ranger_state.inspiration_draws.append_array(user.draw_cards_detailed(draw_count, controller.rng, context))
