extends CardEffect
class_name ChargeCardEffect

## 战士选方向并按架势加强，流寇只按点名目标和自己的固定射程冲锋。
@export var fixed_target_radius := -1


func _init() -> void:
	uses_strike = true


func get_target_type_for_mode(_context: Dictionary = {}, _play_mode: int = CardEnums.CardPlayMode.NORMAL, _default_target_type: int = CardEnums.TargetType.NONE) -> int:
	return CardEnums.TargetType.SINGLE if fixed_target_radius >= 0 else CardEnums.TargetType.AREA


func benefits_from_stance(_context: Dictionary) -> bool:
	return fixed_target_radius < 0


func modify_effective_range(user, _equipment_slot: String, _current_range: int) -> int:
	if fixed_target_radius >= 0:
		return fixed_target_radius
	return 5 if WarriorStanceService.has_stance(user) else 4


func validates_target_geometry(_context: Dictionary = {}) -> bool:
	return true


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	return ChargeMovementRules.directions(context)


func get_valid_targets(context: Dictionary = {}) -> Array:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	if fixed_target_radius < 0:
		return get_area_target_cells(context)
	return c.get_units_by_filter(u, BattleController.UnitFilter.OPPONENTS).filter(
		func(t): return are_targets_valid(context, [t], false))


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	if targets.size() != 1:
		return false
	if fixed_target_radius >= 0:
		var origin: Vector2i = context.get("targeting_origin", context.user.cell)
		return targets[0] is BattleUnitState and BattleHexGrid.distance(origin, targets[0].cell) <= fixed_target_radius
	return ChargeMovementRules.valid_direction(context, targets[0])


func preview_charge(context: Dictionary, cell: Vector2i) -> Dictionary:
	var u := context.user as BattleUnitState
	var empowered := fixed_target_radius < 0 and WarriorStanceService.has_stance(u)
	var options := {"piercing": fixed_target_radius < 0, "bonus": 3 if empowered else 0,
		"card": context.card, "equipment_slot": context.get("equipment_slot", "")}
	return BattleHexCharge.aim(context.controller, u, cell, modify_effective_range(u, "", 0),
		context.get("targeting_origin", u.cell), options)


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	return preview_charge(context, cell).cells


func resolves_hostility_per_target() -> bool:
	return true


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	if targets.is_empty():
		return super.get_target_declaration(context, targets)
	var cell: Vector2i = targets[0].cell if targets[0] is BattleUnitState else targets[0]
	return BattleHexLines.opponents(context.controller, context.user, preview_affected_cells(context, cell))


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if not are_targets_valid(context, targets, false):
		return
	var cell: Vector2i = targets[0].cell if targets[0] is BattleUnitState else targets[0]
	BattleHexCharge.resolve(context, preview_charge(context, cell))


func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true
