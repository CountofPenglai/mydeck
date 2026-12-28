extends Node

var _failures: Array[String] = []


func _ready() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.gui_embed_subwindows = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var battle := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	viewport.add_child(battle)
	await get_tree().process_frame
	await get_tree().process_frame
	var controller := battle.controller
	controller.surface_state.clear()
	for player in controller.player_units:
		for cell in controller.map_data.get_all_cells():
			if controller.deploy_player_unit_at_cell(player, cell):
				break
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller._rebuild_turn_order()
	controller.current_unit = controller.player_units[0]
	controller.current_turn_index = controller.turn_order.find(controller.current_unit)
	controller.battle_round = 2
	battle._refresh()
	await get_tree().process_frame
	var empty_cells: Array[Vector2i] = []
	for cell in controller.map_data.get_all_cells():
		if cell.y < 3 or cell.y > 5 or cell.x < 3 or cell.x > 7:
			continue
		if controller.get_unit_at_cell(cell) == null and controller.get_battle_object_at_cell(cell) == null:
			empty_cells.append(cell)
	var plain := empty_cells[0]
	var special := empty_cells[1]
	var temporary := empty_cells[2]
	var object_state := controller.spawn_battle_object(BattleObjectDefinition.Kind.WATER_CISTERN, empty_cells[3])
	controller.surface_state.set_terrain(special, BattleSurfaceState.Terrain.MAGMA_FISSURE)
	controller.surface_state.add_persistent_source(special, BattleSurfaceState.Element.FIRE, "duplicate", "internal-test-kind")
	controller.surface_state.add_residue(temporary, BattleSurfaceState.Element.WATER, 1)
	controller.surface_state.create_advanced_surface(temporary, BattleSurfaceState.Element.ICE, 1)
	controller.surface_state.create_advanced_surface(temporary, BattleSurfaceState.Element.STEAM, 2)
	var panel := battle.battle_hud_root.get_node("%BattleDetailPanel") as BattleDetailPanel
	var map := battle.map_view
	await _capture_hover(viewport, map, plain, "plain")
	await _capture_hover(viewport, map, temporary, "elements")
	var before_ap := controller.current_unit.current_ap
	var before_rng := controller.rng.state
	var before_surface := controller.surface_state.get_cell_snapshot(temporary)
	for cell in [plain, special, temporary, object_state.cell, controller.current_unit.cell, controller.enemy_units[0].cell]:
		panel.dismiss()
		_hover(map, cell)
		_expect(not panel.visible, "map hover opened detail panel at %s" % cell)
		map.mouse_exited.emit()
	_expect(_tooltip(map, plain).is_empty(), "ordinary ground still shows information")
	_expect(map._make_custom_tooltip(_tooltip(map, plain)) == null, "ordinary ground created an empty tooltip frame")
	_expect(_tooltip(map, Vector2i(-1, -1)).is_empty(), "outside map still shows information")
	var permanent_text := _tooltip(map, special)
	_expect(permanent_text.contains("岩浆裂隙") and permanent_text.contains("永久") and permanent_text.contains("3 点环境伤害"), "permanent terrain lost its name, duration or effect")
	_expect(permanent_text.contains("火"), "permanent terrain lost its element")
	_expect(permanent_text.count("火（永久）") == 1, "duplicate sources repeat the same element")
	var temporary_text := _tooltip(map, temporary)
	_expect(temporary_text.contains("冰面（剩余 2 轮）") and temporary_text.contains("水（剩余 2 轮）") and temporary_text.contains("蒸汽（剩余 2 轮）"), "independent element durations are missing or incorrect")
	_expect(temporary_text.contains("免费滑行 2 格") and temporary_text.contains("相邻和投掷"), "temporary effects lost their gameplay rules")
	var object_text := _tooltip(map, object_state.cell)
	_expect(object_text.contains("储水罐") and object_text.contains("5/5") and object_text.contains("被摧毁时"), "object summary lost health or destruction effect")
	for cell in [special, temporary, object_state.cell]:
		var text := _tooltip(map, cell)
		_expect(not text.contains("(%d, %d)" % [cell.x, cell.y]), "cell coordinates leaked into terrain information")
		for technical_label in ["可读元素", "永久元素源", "临时元素残留", "地面效果：", "空气效果：", "条件读取", "internal-test-kind", "[terrain]", "普通地面"]:
			_expect(not text.contains(technical_label), "technical label leaked: " + technical_label)
	_expect(controller.current_unit.current_ap == before_ap and controller.rng.state == before_rng and controller.surface_state.get_cell_snapshot(temporary) == before_surface, "hover/tooltip changed gameplay state")
	# Explicit inspection must survive map hover and exit, without queuing a hidden replacement.
	var enemy: BattleUnitState = controller.enemy_units[0]
	battle.handle_map_click(controller.map_data.cell_to_map(enemy.cell))
	_expect(panel.visible and panel.is_locked() and panel.get_display_title() == enemy.get_display_name(), "click no longer inspects enemies")
	_hover(map, special)
	map.mouse_exited.emit()
	_expect(panel.visible and panel.get_display_title() == enemy.get_display_name(), "map hover/exit replaced pinned detail")
	panel.clear_lock()
	_expect(panel.visible and panel.get_display_title() == enemy.get_display_name(), "map hover/exit changed the underlying preview")
	controller.battle_round = 5
	controller.surface_state.advance_round(5)
	_expect(_tooltip(map, temporary).is_empty(), "expired effects left an empty-ground tooltip")
	viewport.queue_free()
	await get_tree().process_frame
	if _failures.is_empty():
		print("BATTLE_MAP_INFO_CHECK: PASS")
	else:
		for failure in _failures:
			push_error("BATTLE_MAP_INFO_CHECK: " + failure)
	get_tree().quit(0 if _failures.is_empty() else 1)


func _hover(map: BattleMapView, cell: Vector2i) -> void:
	var event := InputEventMouseMotion.new()
	event.position = map.map_to_screen(map.controller.map_data.cell_to_map(cell))
	map._gui_input(event)


func _tooltip(map: BattleMapView, cell: Vector2i) -> String:
	return map._get_tooltip(map.map_to_screen(map.controller.map_data.cell_to_map(cell)))


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _capture_hover(viewport: SubViewport, map: BattleMapView, cell: Vector2i, state: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture") or DisplayServer.get_name() == "headless":
		return
	var event := InputEventMouseMotion.new()
	event.position = map.map_to_screen(map.controller.map_data.cell_to_map(cell))
	event.global_position = event.position
	viewport.push_input(event, true)
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	var directory := DiagnosticArtifacts.path("screenshots/map_info")
	DirAccess.make_dir_recursive_absolute(directory)
	_expect(viewport.get_texture().get_image().save_png(directory.path_join(state + ".png")) == OK, "screenshot failed")
