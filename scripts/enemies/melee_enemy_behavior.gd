extends EnemyBehavior
class_name MeleeEnemyBehavior

const BattleHexGrid = preload("res://scripts/battle/battle_hex_grid.gd")

enum State {
	APPROACH,
	ATTACK,
}

@export var state: int = State.APPROACH


func choose_action(context: Dictionary = {}, enemy_state = null) -> Dictionary:
	var controller: BattleController = context.get("controller") as BattleController
	var unit: BattleUnitState = enemy_state as BattleUnitState
	if controller == null or unit == null or not unit.is_alive():
		return {"state": state, "action_started": false}
	var target = controller.get_nearest_legal_hostile_attack_target(unit)
	if target == null:
		target = controller.get_nearest_hostile_target(unit)
	if target == null:
		return {"state": state, "action_started": false}
	var card := controller.find_playable_card_against(unit, target) if target is BattleUnitState else null
	if card != null:
		state = State.ATTACK
		return {"state": state, "action_started": controller.play_card(unit, card, [target])}
	if controller.can_basic_attack_target(unit, target):
		state = State.ATTACK
		return {"state": state, "action_started": controller.basic_attack(unit, target) if target is BattleUnitState else controller.basic_attack_object(unit, target)}
	state = State.APPROACH
	return {"state": state, "action_started": _move_toward_attack_range(controller, unit, target)}


func _move_toward_attack_range(controller: BattleController, unit: BattleUnitState, target) -> bool:
	var best_cell: Vector2i = BattleHexGrid.INVALID_CELL
	var best_score := 2147483647
	var best_move := 2147483647
	for cell in controller.get_reachable_cells_for_ap(unit, maxi(0, unit.current_ap - controller.config.basic_attack_ap_cost)):
		if cell == unit.cell:
			continue
		if not controller.targeting.is_unit_cell_clear(unit, cell, false):
			continue
		var target_distance := controller.map_data.get_distance(cell, target.cell)
		var desired_range := unit.get_attack_range() + (1 if target is BattleObjectState else 0)
		var score: int = absi(target_distance - desired_range)
		var move_distance := controller.map_data.get_distance(unit.cell, cell)
		if score < best_score or (score == best_score and move_distance < best_move):
			best_cell = cell
			best_score = score
			best_move = move_distance
	if best_cell == BattleHexGrid.INVALID_CELL:
		return false
	return controller.move_unit_to_cell(unit, best_cell)
