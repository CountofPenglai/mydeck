extends CardEffect
class_name DruidWildPounceCardEffect

# 逐野负责限步变形；掠袭复用冲锋几何，预览使用选择，结算读取已付费快照。
func _init() -> void:
	uses_strike = true

func requires_weapon_choice(context: Dictionary = {}) -> bool:
	return _inverse(context)

func can_play(context: Dictionary = {}) -> bool:
	var u := context.get("user") as BattleUnitState
	return u != null and (not _inverse(context) or u.get_active_weapon_equipment() != null)

func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false

func validates_target_geometry(context: Dictionary = {}) -> bool:
	return _inverse(context)

func provides_area_target_cells() -> bool:
	return true

func effective_range_for_context(_user, _slot: String, current_range: int, context: Dictionary = {}) -> int:
	if _inverse(context):
		return 5 if context.get("druid_resonance_paid", context.get("pay_resonance", false)) else 3
	return current_range


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null or not u.is_alive() or not u.is_deployed:
		return cells
	if _inverse(context):
		return ChargeMovementRules.directions(context)
	for cell in c.map_data.get_cells_in_range(u.cell, 2):
		if cell != u.cell and not u.can_start_voluntary_movement():
			continue
		var path := c.get_movement_path(u, cell, true)
		if not path.is_empty() and path.size() - 1 <= 2:
			cells.append(cell)
	return cells

func preview_charge(context: Dictionary, cell: Vector2i) -> Dictionary:
	if not _inverse(context):
		return {}
	var empowered := bool(context.get("druid_resonance_paid", context.get("pay_resonance", false)))
	return BattleHexCharge.aim(context.controller, context.user, cell, 5 if empowered else 3, context.user.cell,
		{"piercing": false, "bonus": 3 if empowered else 0, "label": "掠袭", "card": context.card,
		"equipment_slot": context.get("equipment_slot", "")})


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	if _inverse(context):
		return preview_charge(context, cell).cells
	return []


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	if targets.is_empty() or not _inverse(context):
		return []
	return BattleHexLines.opponents(context.controller, context.user, preview_affected_cells(context, targets[0]))


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	if targets.size() != 1 or not targets[0] is Vector2i:
		return false
	return ChargeMovementRules.valid_direction(context, targets[0]) if _inverse(context) else get_area_target_cells(context).has(targets[0])


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if not are_targets_valid(context, targets, false):
		return
	if not _inverse(context):
		BattleCardPathMovement.move_to_committed_cell(context.controller, context.user, targets[0], 2, "逐野")
		return
	BattleHexCharge.resolve(context, preview_charge(context, targets[0]))


func _inverse(context: Dictionary) -> bool:
	var u := context.get("user") as BattleUnitState
	return int(context.get("druid_orientation", CardEnums.DruidOrientation.INVERTED if u != null and u.druid_transformed else CardEnums.DruidOrientation.UPRIGHT)) == CardEnums.DruidOrientation.INVERTED

func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true
