extends RefCounted
class_name FishChampionRules

## 冠军专属换装组合；架势、终势、实际路径与下一次打击均复用公共机制。
static func on_turn_started(c: BattleController, unit: BattleUnitState) -> void:
	if unit.enemy_state.active_weapon_index == 0:
		WarriorStanceService.enter_stance(c, unit, {"controller": c, "phase": "turn_start"})

static func preview_switch(c: BattleController, unit: BattleUnitState, target: BattleUnitState, after_turn_start: bool = false, origin: Vector2i = BattleHexGrid.INVALID_CELL) -> Dictionary:
	if origin == BattleHexGrid.INVALID_CELL:
		origin = unit.cell
	var enters_spear := unit.enemy_state.active_weapon_index == 0
	var finisher := enters_spear and (WarriorStanceService.has_stance(unit) or after_turn_start)
	var result := {"finisher": finisher, "destination": origin, "damage_bonus": 0, "target_valid": false}
	if not finisher or target == null or not target.is_alive() or not target.is_deployed or target.faction == unit.faction:
		return result
	result.target_valid = true
	result.damage_bonus = 4
	var best_distance := c.map_data.get_distance(origin, target.cell)
	var best_steps := 0
	for cell in c.map_data.get_cells_in_range(origin, 2):
		var path := BattleCardPathMovement.query_path(c, unit, origin, cell, 2)
		if path.is_empty():
			continue
		var distance := c.map_data.get_distance(cell, target.cell)
		var steps := path.size() - 1
		if distance < best_distance or (distance == best_distance and steps < best_steps):
			best_distance = distance
			best_steps = steps
			result.destination = cell
	return result

static func switch_weapon(c: BattleController, unit: BattleUnitState, target: BattleUnitState) -> bool:
	if c == null or unit == null or unit.enemy_state == null or unit.enemy_state.enemy_data.archetype_id != &"fish_champion":
		return false
	var preview := preview_switch(c, unit, target)
	if not unit.enemy_state.switch_weapon():
		return false
	if preview.finisher:
		WarriorStanceService.begin_finisher(c, unit, {"controller": c, "target": target, "reason": "champion_switch"})
		if preview.target_valid:
			BattleCardPathMovement.move_to_committed_cell(c, unit, preview.destination, 2, "冠军长枪突进")
			c.enqueue_effect(Callable(FishChampionRules, "_grant_strike_bonus"), [unit], 0, "冠军下一击", null, 0.0)
	c._emit_log("%s 切换武器。" % unit.get_display_name())
	return true

static func _grant_strike_bonus(unit: BattleUnitState) -> void:
	if unit.is_alive():
		unit.gain_next_strike_damage_bonus(4)
