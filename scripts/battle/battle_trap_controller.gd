extends RefCounted
class_name BattleTrapController

var controller: BattleController


func setup(new_controller: BattleController) -> void:
	controller = new_controller


func can_place_elemental_trap(owner: BattleUnitState, cell: Vector2i) -> bool:
	return controller != null and owner != null and controller.map_data != null \
		and controller.map_data.is_valid_cell(cell) \
		and controller.get_unit_at_cell(cell) == null \
		and controller.get_battle_object_at_cell(cell) == null \
		and controller.surface_state.get_element(cell) != BattleSurfaceState.Element.NONE


func place_elemental_trap(owner: BattleUnitState, cell: Vector2i) -> BattleObjectState:
	if not can_place_elemental_trap(owner, cell):
		return null
	var trap := controller.spawn_battle_object(BattleObjectDefinition.Kind.ELEMENTAL_TRAP, cell)
	if trap == null:
		return null
	trap.is_trap = true
	trap.owner = owner
	trap.owner_faction = owner.faction
	trap.threat_level = 1
	if get_active_trap_count(owner) > get_trap_limit(owner):
		_resolve_explosion(trap)
	return trap


func get_active_trap_count(owner: BattleUnitState) -> int:
	if controller == null or owner == null:
		return 0
	var count := 0
	for battle_object in controller.battle_objects:
		if battle_object != null and battle_object.is_trap and battle_object.is_active() \
				and battle_object.owner == owner:
			count += 1
	return count


func get_trap_limit(owner: BattleUnitState) -> int:
	return owner.get_trap_limit() if owner != null else 0


func notify_object_attacked(attacker: BattleUnitState, target: BattleObjectState, metadata: Dictionary = {}) -> void:
	if controller == null or target == null or not target.is_trap or target.definition.kind != BattleObjectDefinition.Kind.ELEMENTAL_TRAP or target.destroyed or target.trap_explosion_queued \
			or bool(metadata.get("environmental", false)) or not (bool(metadata.get("strike", false)) or bool(metadata.get("attack", false))):
		return
	queue_explosion(target, int(metadata.get("attack_scope_id", 0)))


func queue_explosion(trap: BattleObjectState, attack_scope := 0) -> void:
	if controller == null or trap == null or trap.trap_explosion_queued:
		return
	trap.trap_explosion_queued = true
	# 冲锋分步入栈，其攻击批次在调度时已经封口。爆炸等待整段及派生效果收束。
	if attack_scope > 0:
		controller.resolution_runner.after_trigger_subtree(attack_scope, _resolve_explosion, [trap], "元素陷阱爆炸")
	else:
		controller.enqueue_after_current_attack(_resolve_explosion, [trap], "元素陷阱爆炸")


func _resolve_explosion(trap: BattleObjectState) -> void:
	if controller == null or trap == null:
		return
	trap.trap_explosion_queued = false
	var element := controller.surface_state.get_element(trap.cell)
	# 先结算直接伤害。即使地表相同或已被移除，也不省略这次爆炸。
	if BattleTalentRules.has(trap.owner, "trap_master"):
		_area_damage(trap, "元素陷阱", 10, 0)
	if element != BattleSurfaceState.Element.NONE:
		var cells: Array[Vector2i] = controller.map_data.get_cells_in_range(trap.cell, 1)
		for cell in cells:
			if cell != trap.cell and controller.map_data.is_valid_cell(cell):
				controller.apply_surface_element(cell, element, {"source_cell": trap.cell, "trap_explosion": true})
	trap.current_health = 0
	trap.destroyed = true
	trap.destruction_queued = false
	controller.state_changed.emit()


func can_place_trap(owner: BattleUnitState, cell: Vector2i) -> bool:
	return controller != null and owner != null and controller.map_data.is_valid_cell(cell) \
		and controller.get_unit_at_cell(cell) == null and controller.get_battle_object_at_cell(cell) == null


## 布设和预览共享射程。超限时只触发新陷阱，不替换已存在的陷阱。
static func placement_range(kind: int) -> int:
	return 4 if kind == BattleObjectDefinition.Kind.SNARE_TRAP else 3


func place_movement_trap(owner: BattleUnitState, cell: Vector2i, kind: int) -> BattleObjectState:
	if not can_place_trap(owner, cell) or controller.map_data.get_distance(owner.cell, cell) > placement_range(kind):
		return null
	var trap := controller.spawn_battle_object(kind, cell)
	if trap == null:
		return null
	trap.is_trap = true
	trap.owner = owner
	trap.owner_faction = owner.faction
	if get_active_trap_count(owner) > get_trap_limit(owner):
		if kind == BattleObjectDefinition.Kind.SNARE_TRAP:
			_capture(trap, _nearest_enemy(trap))
		else:
			_trigger_shock(trap)
	controller.state_changed.emit()
	return trap


func _nearest_enemy(trap: BattleObjectState) -> BattleUnitState:
	var nearest := 1
	var candidates: Array[BattleUnitState] = []
	for unit in controller.units:
		if not unit.is_deployed or not unit.is_alive() or unit.faction == trap.owner_faction:
			continue
		var distance := controller.map_data.get_distance(unit.cell, trap.cell)
		if distance < nearest:
			candidates.clear()
			nearest = distance
		if distance == nearest:
			candidates.append(unit)
	if candidates.is_empty():
		return null
	return candidates[0] if candidates.size() == 1 else candidates[controller.rng.randi_range(0, candidates.size() - 1)]


## 按战场物件的放置顺序选择。预览与正式入格都只比较这一步的两个位置。
func first_snare(unit: BattleUnitState, start: Vector2i, end: Vector2i) -> BattleObjectState:
	if not controller.map_data.is_valid_cell(end):
		return null
	for trap in controller.battle_objects:
		if not trap.is_trap or not trap.is_active() or trap.owner_faction == unit.faction:
			continue
		if trap.definition.kind == BattleObjectDefinition.Kind.SNARE_TRAP \
				and BattleHexGrid.distance(start, trap.cell) > 1 and BattleHexGrid.distance(end, trap.cell) <= 1:
			return trap
	return null


func enters_snare(unit: BattleUnitState, start: Vector2i, end: Vector2i) -> bool:
	return first_snare(unit, start, end) != null


func on_unit_moved(unit: BattleUnitState, from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if unit == null or from_cell == to_cell:
		return false
	if controller.cathedral != null:
		controller.cathedral.enter_chalice(controller, unit, to_cell)
	var snare := first_snare(unit, from_cell, to_cell)
	var shock := controller.get_battle_object_at_cell(to_cell)
	if shock != null and shock.owner_faction != unit.faction and shock.definition.kind == BattleObjectDefinition.Kind.SHOCK_TRAP:
		_trigger_shock(shock)
	if snare != null:
		_capture(snare, unit)
	return snare != null


func _trigger_shock(trap: BattleObjectState) -> void:
	trap.destroyed = true
	trap.current_health = 0
	var enhanced := BattleTalentRules.has(trap.owner, "trap_master")
	_area_damage(trap, "震荡陷阱", 12 if enhanced else 6, 2 if enhanced else 1)
	controller.state_changed.emit()


func _capture(trap: BattleObjectState, unit: BattleUnitState) -> void:
	# 先消费并截停原位移，后续牵引可再次入格，不能递归触发自身。
	trap.destroyed = true
	trap.current_health = 0
	if unit == null:
		return
	if controller.resolution_runner.action_active:
		controller.enqueue_trigger(_resolve_capture, [trap, unit], BattleEffectPriority.PENALTY, "捕兽陷阱")
	else:
		controller.push_action_frame(BattleActionFrame.create(_resolve_capture, [trap, unit], 0, "捕兽陷阱"))


func _resolve_capture(trap: BattleObjectState, unit: BattleUnitState) -> void:
	_hit(trap, unit, "捕兽陷阱", 8 if BattleTalentRules.has(trap.owner, "trap_master") else 4)
	controller.enqueue_effect(_pull, [trap, unit], 0, "捕兽陷阱牵引", null, 0.0)


func _pull(trap: BattleObjectState, unit: BattleUnitState) -> void:
	if unit.is_alive() and unit.is_deployed and BattleHexGrid.distance(unit.cell, trap.cell) == 1:
		controller.force_move_toward(unit, trap.cell, 1, trap.owner)
	controller.resolution_runner.enqueue_after_current_effect_queue(_root, [unit], "捕兽陷阱定身")


func _root(unit: BattleUnitState) -> void:
	if unit.can_receive_pending_effects():
		RangerRootedStatus.apply(controller, unit)
	controller.state_changed.emit()


func _area_damage(trap: BattleObjectState, label: String, base: int, stacks: int) -> void:
	for enemy in controller.units.duplicate():
		if enemy != null and enemy.is_alive() and enemy.is_deployed and enemy.faction != trap.owner_faction and _occupies_area(enemy, trap.cell, 1):
			_hit(trap, enemy, label, base)
			if stacks > 0:
				var stun := StunStatus.new()
				stun.stacks = stacks
				enemy.add_status(stun)


func _hit(trap: BattleObjectState, enemy: BattleUnitState, label: String, base: int) -> void:
	var owner := trap.owner
	var context := {"controller": controller, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE, "trap_damage": true, "explosion": trap.definition.kind != BattleObjectDefinition.Kind.SNARE_TRAP}
	var bonus := owner.get_damage_bonus(context) if owner != null else 0
	if BattleTalentRules.has(owner, "trap_master"):
		bonus += CharacterAttributeRules.get_damage_bonus(owner.get_intelligence())
	controller.apply_damage(owner, enemy, base + bonus, label, context)


func _occupies_area(unit: BattleUnitState, center: Vector2i, radius: int) -> bool:
	for cell in unit.get_occupied_cells():
		if controller.map_data.get_distance(center, cell) <= radius:
			return true
	return false
