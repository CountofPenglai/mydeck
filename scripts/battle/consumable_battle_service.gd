extends RefCounted
class_name ConsumableBattleService

const TIMED_STATUS := preload("res://scripts/status/consumable_timed_status.gd")
const RECIPES := [&"stone", &"insight", &"blast", &"giant", &"small", &"haste", &"invisibility", &"flight", &"breath"]

static func can_use(c: BattleController, unit: BattleUnitState, slot: int) -> bool:
	return c != null and c._can_submit_turn_action(unit, "使用消耗品", false) and unit.character_state != null \
		and not unit.ranger_state.used_consumable_this_turn and slot >= 0 and slot < unit.character_state.consumable_slots.size() \
		and not unit.battle_action_flags.has("used_flask_%d" % slot) \
		and unit.character_state.consumable_slots[slot] != null and RECIPES.has(unit.character_state.consumable_slots[slot].recipe_id)

static func valid_target(c: BattleController, unit: BattleUnitState, cell: Vector2i) -> bool:
	return c != null and unit != null and AttackComponentRules.can_aim(c, unit, unit.cell, cell, 3, CardEnums.AttackMode.THROWN)

static func use(c: BattleController, unit: BattleUnitState, slot: int, cell: Vector2i = BattleHexGrid.INVALID_CELL) -> bool:
	if not can_use(c, unit, slot):
		return false
	var item := unit.character_state.consumable_slots[slot]
	if item.is_thrown() and not valid_target(c, unit, cell):
		return false
	return c.push_action_frame(BattleActionFrame.create(Callable(ConsumableBattleService, "_resolve"), [c, unit, slot, item, cell], 0, "使用消耗品"))

static func _resolve(c: BattleController, unit: BattleUnitState, slot: int, item: ConsumableData, cell: Vector2i) -> void:
	if not c._is_turn_action_execution_valid(unit) or unit.ranger_state.used_consumable_this_turn or unit.character_state.consumable_slots[slot] != item:
		return
	if item.is_thrown() and not valid_target(c, unit, cell):
		return
	if item.refillable:
		var flag := "used_flask_%d" % slot
		if unit.battle_action_flags.has(flag):
			return
		unit.battle_action_flags[flag] = true
	else:
		unit.character_state.consumable_slots[slot] = null
	unit.ranger_state.used_consumable_this_turn = true
	match item.recipe_id:
		&"flight", &"breath", &"invisibility":
			SecretPotionStatus.drink(c, unit, item)
		&"stone": unit.gain_armor(8, {"controller": c})
		&"insight": unit.draw_cards(2, c.rng, {"controller": c, "reason": "consumable"})
		&"blast":
			for target in c.units:
				if target != null and target.is_deployed and target.is_alive() and _unit_in_blast(target, cell):
					c.apply_damage(unit, target, 6, "爆裂瓶", AttackComponentRules.thrown_attack_metadata({"fixed_damage": true, "area": true, "damage_kind": CardEnums.DamageKind.FIRE}))
		&"giant", &"small", &"haste":
			if item.recipe_id == &"giant": unit.remove_status("consumable_small")
			if item.recipe_id == &"small": unit.remove_status("consumable_giant")
			unit.remove_status("consumable_" + str(item.recipe_id))
			var status := TIMED_STATUS.new()
			status.configure(item.recipe_id, unit)
			unit.add_status(status)
			if item.recipe_id == &"haste": unit.current_ap += 1
	if not item.is_thrown():
		unit.notify_equipment_event("on_consumable_drunk", {"controller": c})
	c._emit_log("%s 使用了%s。" % [unit.get_display_name(), item.get_display_name()])
	c.state_changed.emit()

static func _unit_in_blast(unit: BattleUnitState, center: Vector2i) -> bool:
	for occupied in unit.get_occupied_cells():
		if BattleHexGrid.distance(occupied, center) <= 1:
			return true
	return false
