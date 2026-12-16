extends BattleUnitState
class_name DruidGuardian

## 独立的友方召唤单位。可被索敌、治疗和护卫，行动由渗流驱动，不占玩家行动位。
var maximum := 1
var health := 1


func get_display_name() -> String:
	return "黏菌守卫"


func get_max_health() -> int:
	return maximum


func get_current_health() -> int:
	return health


func set_current_health(value: int) -> void:
	health = clampi(value, 0, maximum)
	if health > 0 and not is_death_confirmed():
		pending_death_context.clear()


func can_receive_pending_effects() -> bool:
	return not is_death_confirmed()


static func deploy(u: BattleUnitState, runtime: EquipmentRuntimeState) -> void:
	var c := u.battle_controller
	if not u.is_deployed or runtime.data.has("guardian"):
		return
	var guard := DruidGuardian.new()
	guard.battle_controller = c
	guard.faction = u.faction
	guard.maximum = ceili(u.get_max_health() * 0.5)
	guard.health = guard.maximum
	guard.combat_tags.append("minion")
	for unit in c.units:
		guard.unit_id = maxi(guard.unit_id, unit.unit_id + 1)
	for distance in [1, 2]:
		for point in c.map_data.get_cells_in_range(u.cell, distance):
			if not BattlePathfinder.can_land(c, guard, point):
				continue
			guard.set_hex_cell(point, c.map_data)
			guard.is_deployed = true
			c.units.append(guard)
			runtime.set_data("guardian", guard)
			guard.add_status(DruidRootStatus.new())
			guard.add_status(GuardStatus.new())
			c.state_changed.emit()
			return


static func exchange(u: BattleUnitState, runtime: EquipmentRuntimeState) -> void:
	var guard := runtime.get_data("guardian") as DruidGuardian
	if guard == null or not guard.is_alive() or not u.is_alive():
		return
	var c := u.battle_controller
	var start := u.cell
	var end := guard.cell
	# 双方先同时换位，再派发各自落地效果，避免短暂重叠影响目标查询。
	u.set_hex_cell(end, c.map_data)
	guard.set_hex_cell(start, c.map_data)
	for mover: BattleUnitState in [u, guard]:
		BattleCardPathMovement.reveal_adjacent(c, mover)
		c.process_surface_entry(mover, mover.cell)
		c.trap_controller.on_unit_moved(mover, start if mover == u else end, mover.cell, false)
	c.state_changed.emit()


static func actions(u: BattleUnitState, runtime: EquipmentRuntimeState, ready: bool) -> Array[Dictionary]:
	var enabled := ready and not u.discard_pile.is_empty()
	var entries: Array[Dictionary] = [{"action_id":"seep", "label":"渗流 · 原地", "enabled":enabled}]
	var guard := runtime.get_data("guardian") as DruidGuardian
	if not enabled or guard == null or not guard.is_alive() or not guard.can_start_voluntary_movement():
		return entries
	var c := u.battle_controller
	entries[0]["destination"] = guard.cell
	for point in c.map_data.get_cells_in_range(guard.cell, 2):
		if point == guard.cell or BattleCardPathMovement.query_path(c, guard, guard.cell, point, 2).is_empty():
			continue
		entries.append({"action_id":"seep_%d_%d" % [point.x, point.y], "label":"渗流 · %s" % point, "enabled":true, "destination":point})
	return entries


static func seep(u: BattleUnitState, runtime: EquipmentRuntimeState, id: String) -> bool:
	if u.discard_pile.is_empty():
		return false
	var c := u.battle_controller
	if not u.move_discard_card_to_mana(u.discard_pile.back(), {"controller":c, "reason":"seep"}):
		return false
	runtime.set_counter("activated", u.turn_serial)
	var guard := runtime.get_data("guardian") as DruidGuardian
	if id != "seep" and guard != null:
		var parts := id.split("_")
		var destination := Vector2i(int(parts[1]), int(parts[2]))
		c.resolution_runner.enqueue_after_current_effect_queue(BattleCardPathMovement.move_to_committed_cell,
			[c, guard, destination, 2, "渗流"], "渗流移动")
	return true


static func register_heal(u: BattleUnitState, ctx: Dictionary) -> void:
	var root := u.battle_controller.resolution_runner.get_action_root()
	if root != null:
		root.collect_completion("slime:%d:%d" % [u.unit_id, ctx.attack_action_id], heal_roots.bind(u))


static func heal_roots(u: BattleUnitState) -> void:
	var c := u.battle_controller
	for other in c.druid_battle_rules.get_rooted_units(u):
		if other.faction == u.faction:
			c.heal_unit(u, other, 2, "黏菌魔像")
