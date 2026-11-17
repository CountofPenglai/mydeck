extends CardEffect
class_name DruidWildPounceCardEffect

# 逐野负责限步变形；掠袭复用冲锋几何，仅在确认后自动支付一次法力。
func _init() -> void:
	uses_strike = true

func requires_weapon_choice(context: Dictionary = {}) -> bool:
	return _inverse(context)

func can_play(context: Dictionary = {}) -> bool:
	var u := context.get("user") as BattleUnitState
	return u != null and (not _inverse(context) or u.get_active_weapon_equipment() != null)

func can_pay_play_cost(context: Dictionary = {}) -> bool:
	return not _inverse(context) or context.get("landing_cell") is Vector2i

func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false

func validates_target_geometry(context: Dictionary = {}) -> bool:
	return _inverse(context)

func provides_area_target_cells() -> bool:
	return true

func provides_landing_target_cells() -> bool:
	return true

func modify_effective_range(user_value, _equipment_slot: String, current_range: int) -> int:
	var u := user_value as BattleUnitState
	if u == null or not u.druid_transformed:
		return current_range
	return 5 if u.can_pay_mana(1) else 3

func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null or not u.is_alive() or not u.is_deployed or _inverse(context):
		return cells
	for cell in c.map_data.get_cells_in_range(u.cell, 2):
		if cell != u.cell and not u.can_start_voluntary_movement():
			continue
		var path := c.get_movement_path(u, cell, true)
		if not path.is_empty() and path.size() - 1 <= 2:
			cells.append(cell)
	return cells

func get_landing_target_cells(context: Dictionary = {}, targets: Array = []) -> Array[Vector2i]:
	if not _inverse(context):
		return []
	var u := context.get("user") as BattleUnitState
	var target := targets[0] as BattleUnitState if targets.size() == 1 else null
	return ChargeMovementRules.get_legal_landings(context, target, 5 if u != null and u.can_pay_mana(1) else 3)

func get_valid_targets(context: Dictionary = {}) -> Array:
	var result: Array = []
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c != null and u != null and _inverse(context):
		for target in c.get_units_by_filter(u, BattleController.UnitFilter.OPPONENTS):
			if not get_landing_target_cells(context, [target]).is_empty():
				result.append(target)
	return result

func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	if not _inverse(context):
		return targets.size() == 1 and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])
	var cells := get_landing_target_cells(context, targets)
	return not cells.is_empty() and (not context.has("landing_cell") or cells.has(context["landing_cell"]))

func play(context: Dictionary = {}, targets: Array = []) -> void:
	if not are_targets_valid(context, targets, false):
		return
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if not _inverse(context):
		BattleCardPathMovement.move_to_committed_cell(c, u, targets[0], 2, "逐野")
		c.enqueue_effect(func():
			if u.is_alive() and u.is_deployed:
				c.request_druid_form_change(u, true, context), [], 0, "逐野变形", context)
		return
	if not context.get("landing_cell") is Vector2i:
		return
	# 支付后保留本次强化快照，不能用扣费后的余额重新缩减路径上限。
	var empowered := u.pay_mana(1, context)
	var max_steps := 6 if empowered else 4
	var moved := ChargeMovementRules.move_to_landing(context, context["landing_cell"], max_steps, "掠袭")
	var target := targets[0] as BattleUnitState
	c.enqueue_effect(func():
		if not moved.reached or not ChargeMovementRules.can_strike_from(context, target, u.cell):
			return
		c.perform_unit_strike_with_options_and_after_effects(u, target, context.get("card"), 3 if empowered else 0,
			1.0, "掠袭", str(context.get("equipment_slot", "")), {}, Callable()), [], 0, "掠袭打击", context)

func _inverse(context: Dictionary) -> bool:
	var u := context.get("user") as BattleUnitState
	return int(context.get("druid_orientation", CardEnums.DruidOrientation.INVERTED if u != null and u.druid_transformed else CardEnums.DruidOrientation.UPRIGHT)) == CardEnums.DruidOrientation.INVERTED

func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return true
