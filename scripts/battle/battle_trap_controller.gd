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


func place_movement_trap(owner: BattleUnitState, cell: Vector2i, endpoint: Vector2i, kind: int) -> BattleObjectState:
	if not can_place_trap(owner, cell) or controller.map_data.get_distance(owner.cell, cell) > 3:
		return null
	if kind == BattleObjectDefinition.Kind.TRIPWIRE_TRAP and (endpoint == cell or not can_place_trap(owner, endpoint) or controller.map_data.get_distance(cell, endpoint) > 2):
		return null
	var trap := controller.spawn_battle_object(kind, cell)
	if trap == null:
		return null
	trap.is_trap = true
	trap.owner = owner
	trap.owner_faction = owner.faction
	trap.trap_endpoint = endpoint
	if get_active_trap_count(owner) > get_trap_limit(owner):
		_trigger_movement_trap(trap, null)
	controller.state_changed.emit()
	return trap


## from/to 是实际移动的身体。先处理已进入格子的全部陷阱，再通知调用者停止后续移动。
func on_unit_moved(unit: BattleUnitState, from_cell: Vector2i, to_cell: Vector2i, crossed_path: bool = true) -> bool:
	if controller == null or unit == null or from_cell == to_cell:
		return false
	if controller.cathedral != null:
		controller.cathedral.enter_chalice(controller, unit, to_cell)
	var interrupted := false
	for trap: BattleObjectState in controller.battle_objects.duplicate():
		if trap == null or not trap.is_active() or not trap.is_trap or trap.owner_faction == unit.faction:
			continue
		match trap.definition.kind:
			BattleObjectDefinition.Kind.SHOCK_TRAP:
				if to_cell == trap.cell:
					_trigger_movement_trap(trap, unit)
			BattleObjectDefinition.Kind.TRIPWIRE_TRAP:
				if crossed_path and _crosses_tripwire(from_cell, to_cell, trap):
					_trigger_movement_trap(trap, unit)
					interrupted = true
	return interrupted


## AI 预判路径只查询绊索，不消耗陷阱。
func crosses_hostile_tripwire(unit: BattleUnitState, from_cell: Vector2i, to_cell: Vector2i) -> bool:
	for trap: BattleObjectState in controller.battle_objects:
		if trap == null or not trap.is_active() or not trap.is_trap or trap.owner_faction == unit.faction:
			continue
		if trap.definition.kind == BattleObjectDefinition.Kind.TRIPWIRE_TRAP and _crosses_tripwire(from_cell, to_cell, trap):
			return true
	return false


func _crosses_tripwire(from_cell: Vector2i, to_cell: Vector2i, trap: BattleObjectState) -> bool:
	var start := controller.map_data.cell_to_map(from_cell)
	var end := controller.map_data.cell_to_map(to_cell)
	var a := controller.map_data.cell_to_map(trap.cell)
	var b := controller.map_data.cell_to_map(trap.trap_endpoint)
	return Geometry2D.segment_intersects_segment(start, end, a, b) != null \
		or Geometry2D.get_closest_point_to_segment(start, a, b).distance_to(start) < 0.01 \
		or Geometry2D.get_closest_point_to_segment(end, a, b).distance_to(end) < 0.01


func _trigger_movement_trap(trap: BattleObjectState, trigger: BattleUnitState) -> void:
	if trap == null or not trap.is_active():
		return
	trap.destroyed = true
	trap.current_health = 0
	var enhanced := BattleTalentRules.has(trap.owner, "trap_master")
	if trap.definition.kind == BattleObjectDefinition.Kind.TRIPWIRE_TRAP:
		if trigger != null and trigger.is_alive():
			_hit(trap, trigger, "绊索陷阱", 10 if enhanced else 5)
			RangerRootedStatus.apply(controller, trigger)
	elif trap.definition.kind == BattleObjectDefinition.Kind.SHOCK_TRAP:
		_area_damage(trap, "震荡陷阱", 12 if enhanced else 6, 2 if enhanced else 1)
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
	var context := {"controller": controller, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE, "trap_damage": true, "explosion": trap.definition.kind != BattleObjectDefinition.Kind.TRIPWIRE_TRAP}
	var bonus := owner.get_damage_bonus(context) if owner != null else 0
	if BattleTalentRules.has(owner, "trap_master"):
		bonus += CharacterAttributeRules.get_damage_bonus(owner.get_intelligence())
	controller.apply_damage(owner, enemy, base + bonus, label, context)


func _occupies_area(unit: BattleUnitState, center: Vector2i, radius: int) -> bool:
	for cell in unit.get_occupied_cells():
		if controller.map_data.get_distance(center, cell) <= radius:
			return true
	return false
