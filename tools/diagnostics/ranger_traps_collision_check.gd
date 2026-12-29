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
	_test_snare_chain(false)
	_test_snare_chain(true)
	_test_snare_priority()
	_test_snare_overflow()
	_test_blocked_center()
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
	var snare := c.trap_controller.place_movement_trap(owner, Vector2i(4, 4), BattleObjectDefinition.Kind.SNARE_TRAP)
	_expect(snare != null, "snare placement")
	enemy.set_hex_cell(Vector2i(6, 4), c.map_data)
	c.force_move_toward(enemy, owner.cell, 3, owner)
	_expect(enemy.cell == Vector2i(4, 4) and enemy.has_status("ranger_rooted") and not snare.is_active(), "entry stops pull before trap pulls to center")
	enemy.remove_status("ranger_rooted")
	enemy.set_hex_cell(Vector2i(3, 4), c.map_data)
	var shock := c.trap_controller.place_movement_trap(owner, Vector2i(4, 4), BattleObjectDefinition.Kind.SHOCK_TRAP)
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
	_expect(c.play_card(owner, card, [Vector2i(4, 4)]), "single-cell trap card")
	var old := c.get_battle_object_at_cell(Vector2i(4, 4))
	var over := c.trap_controller.place_movement_trap(owner, Vector2i(4, 5), BattleObjectDefinition.Kind.SHOCK_TRAP)
	_expect(old != null and old.is_active() and over != null and not over.is_active(), "new trap alone detonates above limit")
	owner.set_current_health(0)
	var hp := enemy.get_current_health()
	enemy.set_hex_cell(Vector2i(5, 4), c.map_data)
	c.trap_controller.on_unit_moved(enemy, Vector2i(6, 4), enemy.cell)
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
	var snare := c.trap_controller.place_movement_trap(owner, Vector2i(5, 4), BattleObjectDefinition.Kind.SNARE_TRAP)
	BattleCardPathMovement.move_to_committed_cell(c, mover, Vector2i(3, 4), 1, "测试")
	_expect(mover.cell == Vector2i(3, 4) and mover.get_occupied_cells().has(Vector2i(6, 4)), "only active body moves")
	_expect(snare != null and snare.is_active() and not mover.has_status("ranger_rooted"), "stationary second body cannot cross tripsnare")


func _test_overlapping_traps(snare_first: bool) -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var mover: BattleUnitState = f.u
	var owner: BattleUnitState = f.e
	var landing := Vector2i(3, 4)
	c.battle_objects.clear()
	owner.set_hex_cell(Vector2i(4, 3), c.map_data)
	owner.trap_limit_modifier = 3
	var snare: BattleObjectState
	var shock: BattleObjectState
	# 入格同时触发震荡与捕兽。两种放置顺序均应先截停原位移，再拉向中心。
	var center := Vector2i(4, 4)
	if snare_first:
		snare = c.trap_controller.place_movement_trap(owner, center, BattleObjectDefinition.Kind.SNARE_TRAP)
	shock = c.trap_controller.place_movement_trap(owner, landing, BattleObjectDefinition.Kind.SHOCK_TRAP)
	if not snare_first:
		snare = c.trap_controller.place_movement_trap(owner, center, BattleObjectDefinition.Kind.SNARE_TRAP)
	var path: Array[Vector2i] = [mover.cell, landing, Vector2i(4, 4)]
	BattleCardPathMovement.execute(c, mover, path, "测试")
	_expect(mover.cell == center and mover.has_status("ranger_rooted") and mover.has_status("stun"), "same step both roots and stuns; later step interrupted")
	_expect(snare != null and not snare.is_active() and shock != null and not shock.is_active(), "both traps consumed in either placement order")


func _test_snare_chain(earth: bool) -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var t: BattleUnitState = f.e
	c.battle_objects.clear()
	f.u.trap_limit_modifier = 2
	c.surface_state.clear()
	if earth:
		c.apply_base_surface_element(Vector2i(6, 4), BattleSurfaceState.Element.EARTH)
	t.set_hex_cell(Vector2i(7, 4), c.map_data)
	var first := c.trap_controller.place_movement_trap(f.u, Vector2i(5, 4), BattleObjectDefinition.Kind.SNARE_TRAP)
	var second := c.trap_controller.place_movement_trap(f.u, Vector2i(4, 4), BattleObjectDefinition.Kind.SNARE_TRAP)
	c.force_move_toward(t, f.u.cell, 5, f.u)
	if earth:
		_expect(not first.is_active() and second.is_active() and t.cell == Vector2i(6, 4) and t.has_status("ranger_rooted"), "earth prevents pull but not root")
		return
	_expect(not first.is_active() and not second.is_active(), "new entry during capture chains")
	_expect(t.cell == second.cell and t.has_status("ranger_rooted"), "chain does not resume original movement")


func _test_snare_priority() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var t: BattleUnitState = f.e
	c.battle_objects.clear()
	f.u.trap_limit_modifier = 2
	var first := c.trap_controller.place_movement_trap(f.u, Vector2i(4, 4), BattleObjectDefinition.Kind.SNARE_TRAP)
	var second := c.trap_controller.place_movement_trap(f.u, Vector2i(3, 3), BattleObjectDefinition.Kind.SNARE_TRAP)
	_expect(first.is_active() and second.is_active(), "placing next to enemy does not trigger")
	t.set_hex_cell(Vector2i(3, 5), c.map_data)
	c.trap_controller.on_unit_moved(t, Vector2i(3, 4), t.cell)
	_expect(first.is_active() and second.is_active(), "moving within or leaving does not trigger")
	var origin := Vector2i(2, 4)
	t.set_hex_cell(Vector2i(3, 4), c.map_data)
	_expect(BattleHexGrid.distance(origin, second.cell) > 1 and BattleHexGrid.distance(t.cell, second.cell) == 1, "second trap also covers this entry")
	c.trap_controller.on_unit_moved(t, origin, t.cell)
	_expect(not first.is_active() and second.is_active() and t.cell == first.cell, "only oldest trap triggers on shared entry")


func _test_snare_overflow() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	c.battle_objects.clear()
	f.u.trap_limit_modifier = 1
	var old := c.trap_controller.place_movement_trap(f.u, Vector2i(1, 4), BattleObjectDefinition.Kind.SNARE_TRAP)
	var empty := c.trap_controller.place_movement_trap(f.u, Vector2i(6, 4), BattleObjectDefinition.Kind.SNARE_TRAP)
	_expect(old.is_active() and not empty.is_active() and not f.e.has_status("ranger_rooted"), "empty overflow expires")
	var nearby := c.trap_controller.place_movement_trap(f.u, Vector2i(4, 4), BattleObjectDefinition.Kind.SNARE_TRAP)
	_expect(old.is_active() and not nearby.is_active() and f.e.cell == nearby.cell and f.e.has_status("ranger_rooted"), "overflow captures nearby enemy immediately")


func _test_blocked_center() -> void:
	var f := WarriorWeaponTestFixture.create("training_sword")
	var c: BattleController = f.c
	var t: BattleUnitState = f.e
	var u: BattleUnitState = f.u
	c.battle_objects.clear()
	c.surface_state.clear()
	u.trap_limit_modifier = 1
	t.set_hex_cell(Vector2i(6, 4), c.map_data)
	var trap := c.trap_controller.place_movement_trap(u, Vector2i(4, 4), BattleObjectDefinition.Kind.SNARE_TRAP)
	u.set_hex_cell(trap.cell, c.map_data)
	var hp := u.get_current_health()
	c.force_move_toward(t, u.cell, 2, u, 3)
	_expect(t.cell == Vector2i(5, 4) and t.has_status("ranger_rooted"), "blocked pull still roots")
	_expect(u.get_current_health() == hp - 4 and u.cell == trap.cell, "occupied center takes collision damage once")
