extends StatusEffect
class_name GuardStatus

## 代受按独立武器打击消耗。只选一次承受者，两段双持共用同一承受者。
var used_round := -1
var extra_layers := 0
var _protected: Dictionary[int, int] = {}


func can_protect(round_index: int, target: BattleUnitState) -> bool:
	return used_round != round_index or _protected.get(target.unit_id, 0) < stacks


func _record(round_index: int, target: BattleUnitState) -> void:
	if used_round != round_index:
		_protected.clear()
		used_round = round_index
	_protected[target.unit_id] = _protected.get(target.unit_id, 0) + 1


func _init() -> void:
	status_id = "guard"
	display_name = "护卫"


static func temporary_layer(unit: BattleUnitState) -> void:
	var guard := unit.get_status("guard") as GuardStatus
	if guard == null:
		guard = GuardStatus.new()
		guard.stacks = 1
		unit.add_status(guard)
	else:
		guard.stacks += 1
	guard.extra_layers += 1


func on_turn_start(_unit: BattleUnitState, _context: Dictionary = {}) -> void:
	stacks -= extra_layers
	extra_layers = 0


## 预览和实战共用候选格。水格只限制落点，优先能在代受后回击的位置。
static func rescue_cell(c: BattleController, guard: BattleUnitState, ally: BattleUnitState, attacker: BattleUnitState = null) -> Vector2i:
	if not guard.can_start_voluntary_movement() or guard.cell_distance_to(ally) > 4:
		return BattleHexGrid.INVALID_CELL
	var first := BattleHexGrid.INVALID_CELL
	for cell in BattleHexGrid.neighbors(ally.cell):
		if not BattleCombatConditions.on_water(c, cell) or not c._is_cell_valid_for_unit(guard, cell, false, false):
			continue
		if attacker != null and c.can_basic_attack_target(guard, attacker, cell):
			return cell
		if first == BattleHexGrid.INVALID_CELL:
			first = cell
	return first


static func is_fish_guard(unit: BattleUnitState) -> bool:
	return unit.enemy_state != null and unit.enemy_state.enemy_data.archetype_id == &"fish_guard"


static func receiver(c: BattleController, attacker: BattleUnitState, target: BattleUnitState, preview := false) -> BattleUnitState:
	if attacker.faction == target.faction or not target.is_alive():
		return target
	var order := c.turn_order.duplicate() if not c.turn_order.is_empty() else c.units.duplicate()
	for unit in c.units:
		if unit is DruidGuardian and not order.has(unit):
			order.append(unit)
	for ally in order:
		if ally == target or ally.faction != target.faction or not ally.is_deployed or not ally.is_alive():
			continue
		var guard := ally.get_status("guard") as GuardStatus
		if guard == null or not guard.can_protect(c.battle_round, target):
			continue
		if ally.cell_distance_to(target) != 1:
			if not is_fish_guard(ally):
				continue
			var cell := rescue_cell(c, ally, target, attacker)
			if cell == BattleHexGrid.INVALID_CELL:
				continue
			if not preview and (not c.apply_transfer_to_cell(ally, cell, "潜流驰援") or not ally.is_alive()):
				continue
		if preview:
			return ally
		guard._record(c.battle_round, target)
		c._emit_log("%s 替 %s 承受本次打击。" % [ally.get_display_name(), target.get_display_name()])
		return ally
	return target
