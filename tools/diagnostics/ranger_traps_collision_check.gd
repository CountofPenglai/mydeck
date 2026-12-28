extends Node

# 使用固定的副占格，避免依赖已独立成召唤单位的黏菌。
class ExtraCell extends EquipmentEffect:
	func get_additional_occupied_cells(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> Array[Vector2i]:
		return [Vector2i(6, 4)]


var failures := 0

func _ready() -> void:
	_test_traps_and_collision()
	_test_real_card_and_owner_death()
	_test_tether_action()
	_test_stationary_second_body()
	_test_overlapping_traps(true)
	_test_overlapping_traps(false)
	print("RANGER_TRAPS_COLLISION: %d failures" % failures)
	get_tree().quit(1 if failures > 0 else 0)

func _expect(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _test_traps_and_collision() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var owner: BattleUnitState = f.u
	var enemy: BattleUnitState = f.e
	c.battle_objects.clear()
	owner.trap_limit_modifier = 3
	var wire := c.trap_controller.place_movement_trap(owner, Vector2i(4, 4), Vector2i(4, 5), BattleObjectDefinition.Kind.TRIPWIRE_TRAP)
	_expect(wire != null, "tripwire placement")
	enemy.set_hex_cell(Vector2i(5, 4), c.map_data)
	c.force_move_toward(enemy, owner.cell, 2, owner)
	_expect(enemy.cell == Vector2i(4, 4) and enemy.has_status("ranger_rooted") and not wire.is_active(), "pull crosses wire and stops")
	enemy.remove_status("ranger_rooted")
	enemy.set_hex_cell(Vector2i(3, 4), c.map_data)
	var shock := c.trap_controller.place_movement_trap(owner, Vector2i(4, 4), BattleHexGrid.INVALID_CELL, BattleObjectDefinition.Kind.SHOCK_TRAP)
	enemy.set_hex_cell(Vector2i(4, 4), c.map_data)
	c.trap_controller.on_unit_moved(enemy, Vector2i(3, 4), enemy.cell)
	_expect(shock != null and not shock.is_active() and enemy.has_status("stun"), "shock triggers on occupied cell")
	owner.set_hex_cell(Vector2i(1, 4), c.map_data)
	enemy.set_hex_cell(Vector2i(0, 4), c.map_data)
	var hp := enemy.get_current_health()
	c.force_move_away(enemy, owner.cell, 2, owner, 3)
	_expect(enemy.cell == Vector2i(0, 4) and hp - enemy.get_current_health() == 9, "fixed wall collision and scoped bonus")

func _test_real_card_and_owner_death() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var owner: BattleUnitState = c.player_units[1]
	var enemy: BattleUnitState = f.e
	c.battle_objects.clear()
	owner.set_hex_cell(Vector2i(2, 4), c.map_data)
	owner.is_deployed = true
	owner.current_ap = 10
	c.current_unit = owner
	var card := CardRegistry.get_card(CardIds.RANGER_WAITING_PREY)
	owner.hand.assign([card])
	_expect(c.play_card(owner, card, [Vector2i(5, 4)], {"selected_cell": Vector2i(4, 4)}), "two-cell trap card")
	var old := c.get_battle_object_at_cell(Vector2i(4, 4))
	var over := c.trap_controller.place_movement_trap(owner, Vector2i(4, 5), BattleHexGrid.INVALID_CELL, BattleObjectDefinition.Kind.SHOCK_TRAP)
	_expect(old != null and old.is_active() and over != null and not over.is_active(), "new trap alone detonates above limit")
	owner.set_current_health(0)
	var hp := enemy.get_current_health()
	enemy.set_hex_cell(Vector2i(4, 4), c.map_data)
	c.trap_controller.on_unit_moved(enemy, Vector2i(3, 4), enemy.cell)
	_expect(not old.is_active() and enemy.get_current_health() < hp, "trap survives owner death")

func _test_tether_action() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var owner: BattleUnitState = c.player_units[1]
	var enemy: BattleUnitState = f.e
	c.battle_objects.clear()
	owner.set_hex_cell(Vector2i(2, 4), c.map_data)
	owner.is_deployed = true
	owner.current_ap = 10
	f.u.is_deployed = false
	c.map_data.high_ground.append(owner.cell)
	owner.ranger_state.combo_points = 3
	c.current_unit = owner
	enemy.set_hex_cell(Vector2i(5, 4), c.map_data)
	var barrel := c.spawn_battle_object(BattleObjectDefinition.Kind.EXPLOSIVE_BARREL, Vector2i(4, 4))
	var card := CardRegistry.get_card(CardIds.RANGER_CROSSBOW_TETHER)
	owner.hand.assign([card])
	var hp := enemy.get_current_health()
	_expect(c.play_card(owner, card, [enemy]), "tether card accepted")
	_expect(barrel.destroyed and enemy.cell == Vector2i(3, 4) and hp - enemy.get_current_health() >= 11, "collision, barrel effect, then remaining movement")


func _test_stationary_second_body() -> void:
	var f := WarriorWeaponTestFixture.create("druid_double_slime")
	var c: BattleController = f.c
	var mover: BattleUnitState = f.u
	var owner: BattleUnitState = f.e
	c.battle_objects.clear()
	owner.set_hex_cell(Vector2i(6, 3), c.map_data)
	owner.trap_limit_modifier = 1
	f.weapon.passive_effects.append(ExtraCell.new())
	mover.equipment_runtime_states.clear()
	var wire := c.trap_controller.place_movement_trap(owner, Vector2i(5, 4), Vector2i(5, 5), BattleObjectDefinition.Kind.TRIPWIRE_TRAP)
	BattleCardPathMovement.move_to_committed_cell(c, mover, Vector2i(3, 4), 1, "测试")
	_expect(mover.cell == Vector2i(3, 4) and mover.get_occupied_cells().has(Vector2i(6, 4)), "only active body moves")
	_expect(wire != null and wire.is_active() and not mover.has_status("ranger_rooted"), "stationary second body cannot cross tripwire")


func _test_overlapping_traps(wire_first: bool) -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var mover: BattleUnitState = f.u
	var owner: BattleUnitState = f.e
	var landing := Vector2i(3, 4)
	c.battle_objects.clear()
	owner.set_hex_cell(Vector2i(4, 3), c.map_data)
	owner.trap_limit_modifier = 3
	var wire: BattleObjectState
	var shock: BattleObjectState
	# 绊索的一端经过落点；反转放置顺序，两种陷阱都应触发。
	if wire_first:
		wire = c.trap_controller.place_movement_trap(owner, Vector2i(3, 3), landing, BattleObjectDefinition.Kind.TRIPWIRE_TRAP)
	shock = c.trap_controller.place_movement_trap(owner, landing, BattleHexGrid.INVALID_CELL, BattleObjectDefinition.Kind.SHOCK_TRAP)
	if not wire_first:
		# 两格长的绊索穿过已放置震荡陷阱的格子，两个端点仍是空格。
		var axes := BattleHexGrid.offset_to_axial(landing)
		var direction := BattleHexGrid.AXIAL_DIRECTIONS[1]
		wire = c.trap_controller.place_movement_trap(owner, BattleHexGrid.axial_to_offset(axes - direction), BattleHexGrid.axial_to_offset(axes + direction), BattleObjectDefinition.Kind.TRIPWIRE_TRAP)
	var path: Array[Vector2i] = [mover.cell, landing, Vector2i(4, 4)]
	BattleCardPathMovement.execute(c, mover, path, "测试")
	_expect(mover.cell == landing and mover.has_status("ranger_rooted") and mover.has_status("stun"), "same step both roots and stuns; later step interrupted")
	_expect(wire != null and not wire.is_active() and shock != null and not shock.is_active(), "both traps consumed in either placement order")
