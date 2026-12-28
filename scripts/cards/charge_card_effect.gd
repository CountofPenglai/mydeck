extends CardEffect
class_name ChargeCardEffect

## 战士选格决定任意朝向；流寇仍由意图点名决定朝向。余势单独使用武器射程。
@export var fixed_target_radius := -1
@export var long_charge_threshold := 4
@export var long_charge_damage_bonus := 3
@export var strike_bonus := 0


func _init() -> void:
	uses_strike = true


func get_target_type_for_mode(_context: Dictionary = {}, play_mode: int = CardEnums.CardPlayMode.NORMAL, _default_target_type: int = CardEnums.TargetType.NONE) -> int:
	return CardEnums.TargetType.SINGLE if play_mode == CardEnums.CardPlayMode.MOMENTUM or fixed_target_radius >= 0 else CardEnums.TargetType.AREA


func modify_effective_range(user_value, _equipment_slot: String, current_range: int) -> int:
	if fixed_target_radius >= 0:
		return fixed_target_radius
	var user := user_value as BattleUnitState
	if user == null or user.battle_controller == null:
		return current_range
	return user.get_move_distance(user.battle_controller.config)


func validates_target_geometry(context: Dictionary = {}) -> bool:
	return not _is_momentum(context)


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	return ChargeMovementRules.directions(context)


func get_valid_targets(context: Dictionary = {}) -> Array:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	if _is_momentum(context):
		return c.get_units_in_attack_range(u, 0, BattleController.UnitFilter.OPPONENTS, str(context.get("equipment_slot", "")))
	if fixed_target_radius < 0:
		return get_area_target_cells(context)
	return c.get_units_by_filter(u, BattleController.UnitFilter.OPPONENTS).filter(
		func(t): return are_targets_valid(context, [t], false))


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	if targets.size() != 1:
		return false
	if _is_momentum(context):
		return targets[0] is BattleUnitState
	if fixed_target_radius >= 0:
		var origin: Vector2i = context.get("targeting_origin", context.user.cell)
		return targets[0] is BattleUnitState and BattleHexGrid.distance(origin, targets[0].cell) <= fixed_target_radius
	return ChargeMovementRules.valid_direction(context, targets[0])


func preview_charge(context: Dictionary, cell: Vector2i) -> Dictionary:
	var u := context.user as BattleUnitState
	var options := {"piercing": fixed_target_radius < 0, "threshold": long_charge_threshold,
		"bonus": strike_bonus, "long_bonus": long_charge_damage_bonus, "card": context.card,
		"equipment_slot": context.get("equipment_slot", "")}
	return BattleHexCharge.aim(context.controller, u, cell, modify_effective_range(u, "", 0),
		context.get("targeting_origin", u.cell), options)


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	return preview_charge(context, cell).cells


func resolves_hostility_per_target() -> bool:
	return true


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	if targets.is_empty() or _is_momentum(context):
		return super.get_target_declaration(context, targets)
	var cell: Vector2i = targets[0].cell if targets[0] is BattleUnitState else targets[0]
	return BattleHexLines.opponents(context.controller, context.user, preview_affected_cells(context, cell))


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if not are_targets_valid(context, targets, false):
		return
	if _is_momentum(context):
		var c := context.controller as BattleController
		c.perform_strike(context.user, targets[0], context.card, "冲锋·余势", str(context.get("equipment_slot", "")))
		return
	var cell: Vector2i = targets[0].cell if targets[0] is BattleUnitState else targets[0]
	BattleHexCharge.resolve(context, preview_charge(context, cell))


func _is_momentum(context: Dictionary) -> bool:
	return int(context.get("play_mode", CardEnums.CardPlayMode.NORMAL)) == CardEnums.CardPlayMode.MOMENTUM


func effective_range_for_context(user, equipment_slot: String, current_range: int, context: Dictionary = {}) -> int:
	return current_range if _is_momentum(context) else modify_effective_range(user, equipment_slot, current_range)


func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true
