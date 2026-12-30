extends Node

var _failures := 0
var _checks := 0


func _ready() -> void:
	_test_contour_geometry()
	_test_cost_query_and_commit()
	_test_readonly_and_zero_ap()
	_test_cache_state_changes()
	_test_terrain_stop_flight_and_equipment()
	_test_cancel_pointer_motion_and_move_reentry()
	print("MOVEMENT_CONTOURS_DIAG: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures else 0)


func _test_contour_geometry() -> void:
	var path := "res://scripts/battle/ui/movement_contours.gd"
	if not FileAccess.file_exists(path):
		_expect(false, "contour builder must exist")
		return
	var contours: Script = load(path)
	var map := BattleMapData.new()
	var origin := BattleHexGrid.INVALID_CELL
	# Adjacent hexes share one interior edge: 6 + 6 - 2 = 10.
	var layers: Array = contours.build_layers(map, {Vector2i(2, 2): 1, Vector2i(3, 2): 1}, 1, origin)
	_expect(layers.size() == 1, "one AP creates one contour")
	if layers.is_empty():
		return
	_expect(_edge_count(layers[0]) == 10, "adjacent cells expose ten exterior edges")
	_expect(layers[0].segments.size() == 1, "adjacent edges form one continuous loop")
	var ring := {}
	for cell in BattleHexGrid.neighbors(Vector2i(4, 4)):
		ring[cell] = 1
	layers = contours.build_layers(map, ring, 1, origin)
	_expect(layers.size() == 1 and layers[0].segments.size() == 2, "single-cell obstacle hole retains its own boundary")
	if not layers.is_empty():
		_expect(_edge_count(layers[0]) == 24, "ring preserves eighteen exterior and six hole edges")
	origin = Vector2i(2, 2)
	var costs := {origin: 0, Vector2i(3, 2): 1, Vector2i(4, 2): 2, Vector2i(8, 6): 3}
	layers = contours.build_layers(map, costs, 1, origin)
	_expect(layers.size() == 1 and _edge_count(layers[0]) == 10, "one point includes departure cell without an artificial origin hole")
	layers = contours.build_layers(map, costs, 2, origin)
	_expect(layers.size() == 2 and _edge_count(layers[1]) == 14, "two points expand cumulative legal boundary")
	layers = contours.build_layers(map, {origin: 0}, 0, origin)
	_expect(layers.is_empty(), "origin alone cannot invent a free movement region")
	layers = contours.build_layers(map, {origin: 0, Vector2i(3, 2): 0}, 0, origin)
	_expect(layers.size() == 1 and layers[0].distance == 0 and _edge_count(layers[0]) == 10, "real positive-distance free movement has a zero cost contour")
	layers = contours.build_layers(map, {Vector2i(3, 2): 1}, 3, origin)
	_expect(layers.size() == 1 and layers[0].distance == 1, "identical budget boundaries retain lowest distance label")


func _test_cost_query_and_commit() -> void:
	for modifier in ["terrain", "discount", "surcharge"]:
		var c := _fixture()
		var u := c.current_unit
		var destination := Vector2i(3, 2)
		if modifier == "terrain":
			c.surface_state.set_terrain(destination, BattleSurfaceState.Terrain.SHALLOW_WATER)
		elif modifier == "discount":
			u.add_status(NextMoveApDiscountStatus.new())
		else:
			u.add_status(RangerMoveSurchargeStatus.new())
		if not c.has_method("get_movement_costs"):
			_expect(false, "controller supplies authoritative distance costs")
			return
		var costs: Dictionary = c.call("get_movement_costs", u)
		_expect(costs.has(destination), "%s destination is present" % modifier)
		if not costs.has(destination):
			continue
		var predicted := int(costs[destination])
		var before := u.current_ap
		_expect(c.move_unit_to_cell(u, destination), "%s move is accepted" % modifier)
		_expect(u.cell == destination and before == u.current_ap and u.movement_spent == predicted, "%s contour cost matches committed distance" % modifier)


func _test_readonly_and_zero_ap() -> void:
	var c := _fixture()
	var u := c.current_unit
	if not c.has_method("get_movement_costs"):
		return
	u.current_ap = 0
	var discount := NextMoveApDiscountStatus.new()
	u.add_status(discount)
	var rng_before := c.rng.state
	var hand_before := u.hand.duplicate()
	var position_before := u.cell
	var costs: Dictionary = c.call("get_movement_costs", u)
	_expect(costs.get(Vector2i(3, 2), -1) == 1, "zero AP still permits ordinary movement")
	for _i in range(20):
		c.call("get_movement_costs", u)
	_expect(discount.stacks == 1 and u.current_ap == 0 and u.cell == position_before and u.hand == hand_before and c.rng.state == rng_before, "preview consumes no one-shot state, AP, hand or randomness")
	_expect(c.move_unit_to_cell(u, Vector2i(3, 2)) and u.current_ap == 0 and discount.stacks == 1, "walking does not consume a dash discount")
	u.add_status(RangerRootedStatus.new())
	_expect((c.call("get_movement_costs", u) as Dictionary).is_empty(), "rooted basic move cannot preview legal cells")
	u.remove_status("ranger_rooted")
	c.phase = BattleController.Phase.DEPLOYMENT
	_expect((c.call("get_movement_costs", u) as Dictionary).is_empty(), "phase lock cannot preview executable movement")


func _test_cache_state_changes() -> void:
	var c := _fixture()
	var view := BattleMapView.new()
	view.controller = c
	if not view.has_method("_ensure_movement_preview"):
		_expect(false, "map view owns movement cache lifecycle")
		view.free()
		return
	view.call("_ensure_movement_preview")
	var initial: Dictionary = view.get("_move_preview_costs").duplicate()
	_expect(initial.get(Vector2i(3, 2)) == 1 and initial.get(Vector2i(4, 2)) == 2, "contours use terrain cost")
	c.current_unit.add_status(NextMoveApDiscountStatus.new())
	view._ensure_movement_preview()
	_expect(view._move_preview_costs == initial, "dash discount does not extend walking distance")
	c.current_unit.movement_spent = 2
	view._ensure_movement_preview()
	_expect(not view._move_preview_costs.has(Vector2i(4, 2)), "remaining distance updates without an AP or position change")
	c.current_unit.movement_spent = 0
	c.enemy_units[0].is_deployed = true
	c.enemy_units[0].set_hex_cell(Vector2i(3, 2), c.map_data)
	view.call("_ensure_movement_preview")
	_expect(not view.get("_move_preview_costs").has(Vector2i(3, 2)), "occupancy change invalidates cache")
	c.enemy_units[0].is_deployed = false
	c.surface_state.set_terrain(Vector2i(3, 2), BattleSurfaceState.Terrain.SHALLOW_WATER)
	view.call("_ensure_movement_preview")
	_expect(view.get("_move_preview_costs").get(Vector2i(3, 2)) == 1, "shallow water has no movement surcharge")
	c.map_data.high_ground.append(Vector2i(3, 2))
	view.call("_ensure_movement_preview")
	_expect(view.get("_move_preview_costs").get(Vector2i(3, 2)) == 2, "new platform changes the cached landing cost")
	view.invalidate_preview_cache()
	_expect((view.get("_move_preview_costs") as Dictionary).is_empty() and (view.get("_move_contour_layers") as Array).is_empty(), "mode cleanup clears contours and costs")
	view.free()


func _test_terrain_stop_flight_and_equipment() -> void:
	var c := _fixture()
	c.map_data.grid_rows = 1
	var u := c.current_unit
	u.set_hex_cell(Vector2i(0, 0), c.map_data)
	c.surface_state.create_advanced_surface(Vector2i(1, 0), BattleSurfaceState.Element.ICE, 1)
	# 仅余一步，排除滑过冰面后再折返的路径。
	u.movement_spent = 2
	var costs := c.get_movement_costs(u)
	var landing := Vector2i(3, 0)
	_expect(not costs.has(Vector2i(1, 0)) and costs.get(landing, -1) == 1, "ice slides two extra cells for one paid step")
	var route := c.get_movement_path(u, landing)
	_expect(route == [u.cell, Vector2i(1, 0), Vector2i(2, 0), landing] and BattlePathfinder.paid_steps(u, route) == 1,
		"ice traversal and voluntary step limit use the same paid distance")
	_expect(c.move_unit_to_cell(u, landing) and u.cell == landing and u.movement_spent == 3, "ice preview matches actual landing")

	c = _fixture()
	c.map_data.grid_rows = 1
	u = c.current_unit
	u.set_hex_cell(Vector2i(0, 0), c.map_data)
	c.surface_state.set_terrain(Vector2i(1, 0), BattleSurfaceState.Terrain.SHALLOW_WATER)
	costs = c.get_movement_costs(u)
	_expect(costs.get(Vector2i(2, 0), -1) == 2, "water corridor has no surcharge")
	c.map_data.high_ground.append(Vector2i(1, 0))
	costs = c.get_movement_costs(u)
	_expect(costs.get(Vector2i(2, 0), -1) == 3, "crossing a raised tile adds one ascent")
	c.map_data.high_ground.clear()
	c.enemy_units[0].is_deployed = true
	c.enemy_units[0].set_hex_cell(Vector2i(1, 0), c.map_data)
	_expect(not c.get_movement_costs(u).has(Vector2i(2, 0)), "occupied corridor cannot invent a route")
	u.is_deployed = false
	var druid := c.player_units[2]
	druid.is_deployed = true
	druid.set_hex_cell(Vector2i(0, 0), c.map_data)
	druid.character_state.weapon_equipment = load("res://resources/items/druid_rise_eagle.tres") as EquipmentData
	druid.druid_transformed = true
	druid.equipment_runtime_states.clear()
	druid.current_ap = 5
	c.current_unit = druid
	_expect(druid.is_flying(), "real eagle fixture flies")
	costs = c.get_movement_costs(druid)
	_expect(not costs.has(Vector2i(1, 0)) and costs.get(Vector2i(2, 0), -1) == 2, "flight skips intermediate occupancy and terrain but not occupied landing")
	var before := druid.current_ap
	_expect(c.move_unit_to_cell(druid, Vector2i(2, 0)) and before == druid.current_ap and druid.movement_spent == 2, "flight contour agrees with committed distance")

	c = _fixture()
	c.current_unit.is_deployed = false
	var ranger := c.player_units[1]
	ranger.is_deployed = true
	ranger.set_hex_cell(Vector2i(2, 2), c.map_data)
	ranger.current_ap = 5
	ranger.movement_spent = 1
	c.current_unit = ranger
	var weapon := load("res://resources/items/ranger_dagger_crossbow.tres") as EquipmentData
	ranger.character_state.weapon_equipment = weapon
	ranger.character_state.weapon_face = 0
	ranger.equipment_runtime_states.clear()
	var runtime := ranger.get_equipment_runtime_state(weapon)
	runtime.set_counter("transient_turn", ranger.turn_serial)
	runtime.set_flag("next_move_bonus", true)
	var view := BattleMapView.new()
	view.controller = c
	var snapshot := ranger.snapshot_equipment_runtime_states()
	view._ensure_movement_preview()
	var bonus_cost: int = view._move_preview_costs.get(Vector2i(5, 2), -1)
	for _i in range(10):
		_expect(not view._ensure_movement_preview(), "unchanged movement rules reuse search and geometry")
	_expect(ranger.snapshot_equipment_runtime_states() == snapshot, "cache signature and frame preview preserve equipment one-shot state")
	runtime.set_flag("next_move_bonus", false)
	view._ensure_movement_preview()
	_expect(bonus_cost == 3 and not view._move_preview_costs.has(Vector2i(5, 2)), "mutable equipment runtime bonus invalidates cache")
	view.view_zoom = 0.5
	view.view_offset = Vector2(180, 20)
	_expect(not view._ensure_movement_preview(), "camera change does not recompute path distribution")
	var started := Time.get_ticks_usec()
	for _i in range(100):
		view._movement_state_signature()
	print("MOVEMENT_CONTOURS_DIAG: signature %.2f us/check" % (float(Time.get_ticks_usec() - started) / 100.0))
	view.free()


func _test_cancel_pointer_motion_and_move_reentry() -> void:
	var scene := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	add_child(scene)
	var c := scene.controller
	var unit := c.player_units[0]
	_expect(c.deploy_player_unit_at_cell(unit, Vector2i(2, 4)), "hover lifecycle fixture deploys actual battle unit")
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = unit
	unit.current_ap = 4
	var view := scene.map_view
	# The same handler receives the movement button's keyboard activation.
	scene._on_move_pressed()
	var destinations := c.get_movement_costs(unit)
	_expect(not destinations.is_empty(), "hover lifecycle fixture has a legal destination")
	if destinations.is_empty():
		scene.free()
		return
	var destination: Vector2i = destinations.keys()[0]
	var motion := InputEventMouseMotion.new()
	motion.position = view.map_to_screen(c.map_data.cell_to_map(destination))
	view._gui_input(motion)
	_expect(view._move_hover_cell == destination and not view._move_hover_path.is_empty(), "legal hover exposes a route before cancel")
	# Cancellation refresh invalidates the cache before the next process tick.
	scene._clear_input()
	scene._refresh()
	view._process(0.0)
	motion.position = view.map_to_screen(c.map_data.cell_to_map(Vector2i(1, 1)))
	view._gui_input(motion)
	_expect(view._move_hover_cell == BattleHexGrid.INVALID_CELL and view._move_hover_path.is_empty() and view._move_preview_costs.is_empty(), "cancel then pointer movement in NONE leaves no hover, route or costs")
	# Reenter without a MOVE-mode pointer event: an old location must not revive.
	scene._on_move_pressed()
	view._ensure_movement_preview()
	_expect(view._move_hover_cell == BattleHexGrid.INVALID_CELL and view._move_hover_path.is_empty() and not view._move_preview_costs.has(view._move_hover_cell), "movement reentry cannot restore stale landing, route or hovered movement cost")
	scene.free()


func _fixture() -> BattleController:
	var c := BattleController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario)
	c.map_data = BattleMapData.new()
	c.map_data.grid_columns = 7
	c.map_data.grid_rows = 6
	c.surface_state.setup(c.map_data)
	c.config = c.config.duplicate() as BattleConfig
	c.config.base_movement = 3
	c.config.agility_per_move_cell = 1000
	for u in c.units:
		u.is_deployed = false
	var u := c.player_units[0]
	u.is_deployed = true
	u.set_hex_cell(Vector2i(2, 2), c.map_data)
	u.current_ap = 5
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = u
	return c


func _edge_count(layer: Dictionary) -> int:
	var count := 0
	for segment in layer.segments:
		count += segment.size() - 1
	return count


func _expect(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("MOVEMENT_CONTOURS_DIAG: " + description)
