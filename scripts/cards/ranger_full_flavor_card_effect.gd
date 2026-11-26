extends RangerCardEffectBase
class_name RangerFullFlavorCardEffect

@export_range(0, 9, 1) var base_draw_count: int = 2
@export_range(0, 9, 1) var diverse_bonus_draw: int = 1
@export_range(0, 9, 1) var complete_bonus_draw: int = 1


func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var controller: BattleController = context.get("controller") as BattleController
	var user: BattleUnitState = context.get("user") as BattleUnitState
	if controller == null or user == null or not user.is_ranger():
		return
	var draw_total := 4
	controller.enqueue_effect(
		Callable(user, "draw_cards"),
		[draw_total, controller.rng, context],
		effect_priority,
		"百味齐备：抽牌",
		context
	)


func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true
