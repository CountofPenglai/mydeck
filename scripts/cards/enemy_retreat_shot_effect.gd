extends EnemyBasicStrikeEffect
class_name EnemyRetreatShotEffect

## 所有选点在付费前完成；移动在整次打击及派生之后、同一行动帧内执行。
func provides_landing_target_cells() -> bool:
	return true

func can_pay_play_cost(context: Dictionary = {}) -> bool:
	return context.get("landing_cell") is Vector2i

func get_landing_target_cells(context: Dictionary = {}, _targets: Array = []) -> Array[Vector2i]:
	var controller := context.get("controller") as BattleController
	if controller != null and controller.planning_queries != null:
		return controller.planning_queries.landing_cells(&"retreat_shot", context, _targets, 2,
			func() -> Array[Vector2i]: return _collect_landing_target_cells(context))
	return _collect_landing_target_cells(context)


func _collect_landing_target_cells(context: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null:
		return result
	var origin: Vector2i = context.get("targeting_origin", u.cell)
	for cell in c.map_data.get_cells_in_range(origin, 2):
		if not BattleCardPathMovement.query_path(c, u, origin, cell, 2).is_empty():
			result.append(cell)
	return result

func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	var cells := get_landing_target_cells(context, targets)
	return targets.size() == 1 and targets[0] is BattleUnitState and not cells.is_empty() and (not context.has("landing_cell") or cells.has(context.landing_cell))

func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if c == null or u == null or targets.size() != 1 or not context.get("landing_cell") is Vector2i:
		return
	c.perform_unit_strike_with_after_effects(u, targets[0], card, card.card_name, card.resolve_equipment_slot(context),
		Callable(self, "_retreat").bind(c, u, context.landing_cell))

func _retreat(c: BattleController, u: BattleUnitState, destination: Vector2i) -> void:
	BattleCardPathMovement.move_to_committed_cell(c, u, destination, 2, "退射")
