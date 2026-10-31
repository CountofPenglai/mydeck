extends CardEffect
class_name ChargeCardEffect

# 战士专属费用/距离和长冲锋收益；几何、移动与 UI 均由共享接口负责。
@export_range(0, 12, 1) var move_ap_budget: int = 2
@export_range(0, 12, 1) var target_range_bonus: int = 3
@export_range(0, 12, 1) var long_charge_threshold: int = 5
@export_range(0, 99, 1) var long_charge_damage_bonus: int = 3
@export var fixed_target_radius: int = -1

func _init() -> void:
	uses_strike = true

func modify_effective_range(user_value, _equipment_slot: String, current_range: int) -> int:
	if fixed_target_radius >= 0:
		return fixed_target_radius
	var user := user_value as BattleUnitState
	if user == null or user.battle_controller == null:
		return current_range
	return user.battle_controller.get_ap_movement_distance(user, move_ap_budget) + target_range_bonus

func provides_landing_target_cells() -> bool:
	return true

func validates_target_geometry(_context: Dictionary = {}) -> bool:
	return true

func can_pay_play_cost(context: Dictionary = {}) -> bool:
	# 手牌启用查询尚未选点；仅提交行动时要求明确落点，避免提前禁用整张牌。
	return context.get("landing_cell") is Vector2i

func get_landing_target_cells(context: Dictionary = {}, targets: Array = []) -> Array[Vector2i]:
	var target := targets[0] as BattleUnitState if targets.size() == 1 else null
	return ChargeMovementRules.get_legal_landings(context, target, modify_effective_range(context.get("user"), "", 0))

func get_valid_targets(context: Dictionary = {}) -> Array:
	var result: Array = []
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	if controller != null and user != null:
		for target in controller.get_units_by_filter(user, BattleController.UnitFilter.OPPONENTS):
			if not get_landing_target_cells(context, [target]).is_empty():
				result.append(target)
	return result

func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false

func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	var cells := get_landing_target_cells(context, targets)
	return not cells.is_empty() and (not context.has("landing_cell") or cells.has(context["landing_cell"]))

func play(context: Dictionary = {}, targets: Array = []) -> void:
	if not can_play(context) or not are_targets_valid(context, targets, false):
		return
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var target := targets[0] as BattleUnitState
	var radius := modify_effective_range(u, "", 0)
	var moved := ChargeMovementRules.move_to_landing(context, context["landing_cell"], radius + 1, "冲锋")
	if not moved.reached or not ChargeMovementRules.can_strike_from(context, target, u.cell):
		return
	var bonus := long_charge_damage_bonus if int(moved.steps) > long_charge_threshold else 0
	c.perform_strike_with_modifier(u, target, context.get("card"), bonus, "冲锋打击", str(context.get("equipment_slot", "")))
