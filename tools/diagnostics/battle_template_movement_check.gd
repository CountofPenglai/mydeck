extends Node
var failures := 0
class ObservedController extends BattleController:
	var invalid_callback := false
	var stop_flying_at := BattleHexGrid.INVALID_CELL
	var completed_moves := 0
	func _notify_opponents_movement_completed(unit: BattleUnitState) -> void:
		completed_moves += 1
		super._notify_opponents_movement_completed(unit)
	func process_surface_entry(unit: BattleUnitState, cell: Vector2i) -> bool:
		invalid_callback = invalid_callback or not map_data.is_valid_cell(unit.cell)
		if cell == stop_flying_at:
			unit.druid_transformed = false
		return super.process_surface_entry(unit, cell)
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
func _ready() -> void:
	var c := ObservedController.new()
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	c.setup(s)
	for unit in c.units:
		unit.is_deployed = false
	c.map_data = BattleTemplateFixtures.map_from_rows(PackedStringArray([".~~."]))
	c.surface_state.setup(c.map_data)
	var u: BattleUnitState = c.player_units[0]
	u.is_deployed = true
	u.set_hex_cell(Vector2i.ZERO, c.map_data)
	c.current_unit = u
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	u.current_ap = 20
	check(c.get_movement_path(u, Vector2i(3, 0)).is_empty(), "walk cannot cross gap")
	BattleTemplateFixtures.set_flying(u, true)
	var path := c.get_movement_path(u, Vector2i(3, 0))
	check(path.size() == 4, "flying preview crosses gap")
	var result := BattleCardPathMovement.execute(c, u, path, "test flight")
	check(result.reached and result.steps == 3 and u.cell == Vector2i(3, 0), "flight executes across gaps")
	check(not c.invalid_callback, "callbacks see only legal landings")
	u.set_hex_cell(Vector2i.ZERO, c.map_data)
	u.set_hex_cell(Vector2i(1, 0), c.map_data)
	check(u.cell == Vector2i.ZERO, "unit refuses gap occupation")
	c.map_data = BattleTemplateFixtures.map_from_rows(PackedStringArray(["..~~."]))
	c.surface_state.setup(c.map_data)
	u.set_hex_cell(Vector2i.ZERO, c.map_data)
	c.stop_flying_at = Vector2i(1, 0)
	result = BattleCardPathMovement.execute(c, u, c.get_movement_path(u, Vector2i(4, 0)), "interrupted flight")
	check(not result.reached and u.cell == Vector2i(1, 0), "flight loss stops before gap")
	c.map_data = BattleTemplateFixtures.map_from_rows(PackedStringArray([".#."]))
	c.surface_state.setup(c.map_data)
	u.set_hex_cell(Vector2i.ZERO, c.map_data)
	BattleTemplateFixtures.set_flying(u, true)
	check(c.get_movement_path(u, Vector2i(2, 0)).is_empty(), "flight cannot cross wall")
	check(c.apply_transfer_to_cell(u, Vector2i(2, 0), "teleport"), "teleport retains landing-only semantics")
	c.surface_state.set_terrain(Vector2i(1, 0), BattleSurfaceState.Terrain.SHALLOW_WATER)
	check(c.map_data.get_cell_kind(Vector2i(1, 0)) == BattleMapData.CellKind.SOLID, "terrain does not replace topology")
	u.set_hex_cell(Vector2i.ZERO, c.map_data)
	check(c.force_move_toward(u, Vector2i(2, 0), 2) == 0, "push stops before wall")
	c.map_data = BattleTemplateFixtures.map_from_rows(PackedStringArray([".~~."]))
	c.surface_state.setup(c.map_data)
	u.set_hex_cell(Vector2i.ZERO, c.map_data)
	check(c.force_move_toward(u, Vector2i(3, 0), 3) == 0, "forced flight still stops before gap")
	c.stop_flying_at = BattleHexGrid.INVALID_CELL
	c.completed_moves = 0
	var before_ap := u.current_ap
	var expected_cost := int(c.get_movement_costs(u).get(Vector2i(3, 0), -1))
	check(c.move_unit_to_cell(u, Vector2i(3, 0)), "basic flight starts")
	check(u.cell == Vector2i(3, 0) and u.current_ap == before_ap and u.movement_spent == expected_cost, "preview and paid movement agree")
	check(c.completed_moves == 1, "movement completes once")
	c.map_data = BattleTemplateFixtures.map_from_rows(["...", "..~", "..."])
	c.surface_state.setup(c.map_data)
	u.set_hex_cell(Vector2i(1, 1), c.map_data)
	u.character_state.weapon_equipment = load("res://resources/items/druid_double_slime.tres") as EquipmentData
	u.druid_transformed = false
	u.equipment_runtime_states.clear()
	u.notify_equipment_battle_started({"controller": c})
	c.resolve_effect_queue()
	# 黏菌守卫是独立占格的友军。换图后重置前一场飞行消耗的距离。
	u.start_turn(c.config)
	var runtime := u.get_equipment_runtime_state(u.character_state.weapon_equipment)
	var guard := runtime.get_data("guardian") as DruidGuardian
	check(guard != null and guard.is_deployed and c.map_data.is_valid_cell(guard.cell), "guardian deploys on floor")
	if guard != null:
		var extra := guard.cell
		check(c.map_data.get_distance(extra, u.cell) == 1 and extra != u.cell, "guardian starts adjacent")
		check(c.move_unit_to_cell(u, Vector2i(2, 2)), "druid can walk around gap")
		check(guard.cell == extra, "walking leaves guardian in place")
		var prior := u.cell
		check(not c.apply_transfer_to_cell(u, extra, "转移") and u.cell == prior, "transfer rejects guardian cell")
		var empty := BattleHexGrid.INVALID_CELL
		for cell in c.map_data.get_all_cells():
			if cell != u.cell and cell != extra and c.targeting.is_unit_cell_clear(u, cell, false):
				empty = cell
				break
		check(empty != BattleHexGrid.INVALID_CELL and c.apply_transfer_to_cell(u, empty, "转移"), "transfer onto empty floor")
		check(u.cell == empty and guard.cell == extra, "transfer leaves guardian in place")
	print("BATTLE_TEMPLATE_MOVEMENT_CHECK: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)
