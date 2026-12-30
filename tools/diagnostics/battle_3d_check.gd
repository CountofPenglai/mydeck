extends Node
## Presentation/integration checks only; real capture is enabled by --capture-battle-3d.
var failures: Array[String] = []
var checks := 0
var captures := 0

func _ready() -> void:
	for id in [&"reef_pass", &"bastion_gate"]:
		for extent in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
			await _check_battle(id, extent)
	for failure in failures:
		printerr("BATTLE_3D_CHECK: " + failure)
	print("BATTLE_3D_CHECK: %d checks, %d failures, %d real captures" % [checks, failures.size(), captures])
	get_tree().quit(0 if failures.is_empty() else 1)

func _check_battle(id: StringName, extent: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = extent
	viewport.gui_embed_subwindows = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var battle := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	var scenario := battle.scenario.duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.map_data = BattleMapTemplateService.build(BattleMapTemplateService.get_template(id), 34, false)
	scenario.authored_enemy_spawn_cells.assign(BattleMapTemplateService.plan_spawns(scenario.map_data, scenario.get_enemy_states(), 4).cells)
	battle.scenario = scenario
	viewport.add_child(battle)
	await _settle()
	var c := battle.controller
	var view := battle.map_view
	var renderer := view.terrain_renderer
	var revision := renderer.static_revision
	_check_projection(view, "initial")
	var exposed := 0
	for high in c.map_data.high_ground:
		for neighbor in BattleHexGrid.neighbors(high):
			if not c.map_data.is_high_ground(neighbor):
				exposed += 1
	if exposed > 0:
		var model := "reef_platform" if id == &"reef_pass" else "keep_platform"
		var sides := renderer.static_root.get_node_or_null(model) as MultiMeshInstance3D
		_expect(sides != null and sides.multimesh.instance_count == exposed, "one riser per exposed edge")
	await _capture(viewport, "%s-%dx%d-deployment" % [id, extent.x, extent.y])
	for unit in c.player_units:
		for cell in c.map_data.player_deployment_cells:
			if c.get_unit_at_cell(cell) == null and c.get_battle_object_at_cell(cell) == null:
				battle.selected_deploy_unit = unit
				_click(view, view.map_to_screen(c.map_data.cell_to_map(cell)))
				if unit.is_deployed:
					break
		_expect(unit.is_deployed, "pointer deploys party on projected cells")
	for unit in c.units:
		unit.ensure_initialized(c.config, c.rng)
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c._rebuild_turn_order()
	c.current_unit = c.player_units[0]
	c.current_unit.current_ap = 20
	c._lock_all_enemy_intents()
	battle._refresh()
	battle._on_move_pressed()
	await _settle()
	view._ensure_movement_preview()
	var landed := false
	for cell: Vector2i in view._move_preview_costs:
		var point := view.map_to_screen(c.map_data.cell_to_map(cell))
		if cell != c.current_unit.cell and view._get_fit_safe_rect().grow(-30).has_point(point):
			view._update_movement_hover(point)
			_expect(view._move_hover_cell == cell and not view._move_hover_path.is_empty(), "hover resolves actual grid path")
			_click(view, point)
			_expect(c.current_unit.cell == cell, "pointer movement executes through existing controller")
			landed = true
			break
	_expect(landed, "fixture contains reachable move")
	var camera_rng := c.rng.state
	view._zoom_at(view._get_fit_safe_rect().get_center(), 1.25)
	view._start_pointer(Vector2(400, 300))
	view._update_pointer_drag(Vector2(440, 330), Vector2(40, 30))
	view._finish_pointer(Vector2(440, 330))
	await _settle()
	_check_projection(view, "pan/zoom")
	_expect(c.rng.state == camera_rng, "camera never advances battle RNG")
	_expect(renderer.static_revision == revision, "deployment/movement/camera do not rebuild terrain")
	view._user_adjusted_view = false
	view._reset_view_to_fit()
	battle._on_move_pressed()
	await _settle()
	await _capture(viewport, "%s-%dx%d-move" % [id, extent.x, extent.y])
	# Compare independent engine camera projection against the input/draw transform.
	var enemy := c.enemy_units[0]
	var token_edge := view.map_to_screen(enemy.position) + Vector2(0, -view._display_token_radius(enemy) * view.view_zoom + 1)
	battle.input_mode = BattleScene.InputMode.BASIC_ATTACK_TARGET
	_expect(c.map_data.map_to_cell(view._pick_map_position(token_edge)) == enemy.cell, "round portrait edge selects its unit")
	battle.input_mode = BattleScene.InputMode.MOVE
	_expect(view._pick_map_position(token_edge).is_equal_approx(view.screen_to_map(token_edge)), "move picks ground, not portrait body")
	# Every current object kind must have a visual, including transient summons.
	var fixtures: Dictionary[int, BattleObjectState] = {}
	var free_cells: Array[Vector2i] = []
	for cell in c.map_data.get_all_cells():
		if c.get_unit_at_cell(cell) == null and c.get_battle_object_at_cell(cell) == null and c.surface_state.get_terrain(cell) == BattleSurfaceState.Terrain.NONE:
			free_cells.append(cell)
	for kind in BattleObjectDefinition.Kind.values():
		var object := BattleObjectState.create(9000 + kind, kind, free_cells[fixtures.size()])
		fixtures[kind] = object
		c.battle_objects.append(object)
	view.invalidate_preview_cache()
	await _settle()
	var distinct := {}
	for object: BattleObjectState in fixtures.values():
		var bounds := renderer.object_screen_bounds(object)
		_expect(bounds.has_area(), "object kind %d has projected body bounds" % object.definition.kind)
		var is_sprite := object.definition.kind in [BattleObjectDefinition.Kind.LAKE_ANCHOR,
			BattleObjectDefinition.Kind.KRAKEN_ARM, BattleObjectDefinition.Kind.BATTLE_STANDARD]
		_expect(renderer.object_visuals.has(object.get_instance_id()) != is_sprite, "only scenery uses a model %d" % object.definition.kind)
		if is_sprite:
			var sprite := BattleSummonArt.for_object(object)
			_expect(sprite != null and not distinct.has(sprite.texture), "unique summon sprite %d" % object.definition.kind)
			var pitch := c.map_data.hex_size * BattleHexGrid.SQRT_THREE * view.view_zoom
			var foot := view.map_to_screen(c.map_data.cell_to_map(object.cell))
			_expect(bounds.get_center().distance_to(sprite.bounds(foot, pitch).get_center()) < 1.5, "summon bounds follow camera")
			distinct[sprite.texture] = true
			continue
		var model := renderer.object_visuals[object.get_instance_id()] as MeshInstance3D
		_expect(model.mesh != null and not distinct.has(model.mesh), "distinct silhouette for object kind %d" % object.definition.kind)
		distinct[model.mesh] = true
	var pillar := fixtures[BattleObjectDefinition.Kind.UNSTABLE_PILLAR]
	# At 1280px a foreground portrait can legitimately cover the top of a rear
	# prop. Isolate this body-picking fixture; portrait priority is tested above.
	for cell in free_cells:
		if c.get_battle_object_at_cell(cell) != null:
			continue
		var away_from_units := true
		for unit in c.units:
			if unit.is_deployed and c.map_data.get_distance(cell, unit.cell) < 3:
				away_from_units = false
		if away_from_units:
			pillar.cell = cell
			break
	view.invalidate_preview_cache()
	var body := renderer.object_screen_bounds(pillar)
	var raised := Vector2(body.get_center().x, body.position.y + 3.0)
	battle.input_mode = BattleScene.InputMode.BASIC_ATTACK_TARGET
	_expect(c.map_data.map_to_cell(view._pick_map_position(raised)) == pillar.cell,
		"raised object body selects its logical cell: %s %s expected %s picked %s at %s" % [id, extent, pillar.cell, c.map_data.map_to_cell(view._pick_map_position(raised)), raised])
	# 共鸣引灵分两步选目标。先按地面拾取，确认铺设范围后才允许吸附到角色。
	var invocation := CardRegistry.get_card(CardIds.DRUID_ELEMENT_INVOCATION)
	battle._continue_card_with_extra_context(invocation, CardEnums.CardPlayMode.NORMAL, {
		"preplay_configured": true, "choice_indices": [0, 1], "equipment_slot": "weapon",
		"pay_resonance": true, "selected_element": BattleSurfaceState.Element.WATER})
	_expect(battle.get_map_preview_context().pending_target_type == CardEnums.TargetType.AREA,
		"invocation picks ground before choosing a strike target")
	var preplay_point := Vector2(body.get_center().x, body.position.y + 0.1)
	_expect(view._pick_map_position(preplay_point).is_equal_approx(view.screen_to_map(preplay_point)),
		"invocation preplay ground selection never snaps to a raised object")
	_expect(view._pick_map_position(token_edge).is_equal_approx(view.screen_to_map(token_edge)),
		"invocation preplay ground selection never snaps to a portrait")
	var ground := c.current_unit.cell
	battle._handle_card_target(ground, c.current_unit)
	_expect(battle.get_map_preview_context().pending_target_type == CardEnums.TargetType.AREA
		and battle.pending_extra_context.get("selected_cell") == ground, "second ground choice is still an area")
	battle._handle_card_target(ground, c.current_unit)
	_expect(battle.get_map_preview_context().pending_target_type == CardEnums.TargetType.SINGLE
		and battle.pending_extra_context.get("surface_cells") == [ground], "confirming one cell enables a separate strike")
	_expect(c.map_data.map_to_cell(view._pick_map_position(token_edge)) == enemy.cell, "strike picks the portrait again")
	battle._clear_input()
	battle.input_mode = BattleScene.InputMode.CARD_LANDING
	_expect(view._pick_map_position(raised).is_equal_approx(view.screen_to_map(raised)), "landing never snaps to raised obstacle")
	var source := c.player_units[0]
	var water := fixtures[BattleObjectDefinition.Kind.WATER_CISTERN]
	c.apply_object_damage(source, water, 999, "3D lifecycle check")
	view.invalidate_preview_cache()
	_expect(water.destroyed and not renderer.object_visuals.has(water.get_instance_id()), "actual destruction removes the model")
	_expect(renderer.static_revision == revision, "object destruction does not rebuild static terrain")
	var surface_cell := free_cells[8]
	c.surface_state.set_terrain(surface_cell, BattleSurfaceState.Terrain.ABYSS)
	view.invalidate_preview_cache()
	_expect(renderer.static_revision == revision + 1, "terrain change refreshes static model batches")
	var stable_rng := c.rng.state
	for i in range(3):
		view.invalidate_preview_cache()
	_expect(c.rng.state == stable_rng, "repeated visual refresh is read-only")
	battle.input_mode = BattleScene.InputMode.NONE
	battle.battle_hud_root.inspect_card(c.current_unit.hand[0])
	await _settle()
	view._user_adjusted_view = false
	view._reset_view_to_fit()
	await _settle()
	_expect(battle.battle_hud_root.detail_panel.visible, "actual hand card detail remains visible")
	_check_projection(view, "detail panel")
	for cell in c.map_data.get_layout_cells():
		_expect(view._get_fit_safe_rect().has_point(view.map_to_screen(c.map_data.cell_to_map(cell))), "projected board fits detail-panel safe area")
	await _capture(viewport, "%s-%dx%d-details" % [id, extent.x, extent.y])
	var renderer_ref: WeakRef = weakref(renderer)
	viewport.queue_free()
	await get_tree().process_frame
	_expect(renderer_ref.get_ref() == null, "battle teardown releases its 3D world")

func _check_projection(view: BattleMapView, context: String) -> void:
	var renderer := view.terrain_renderer
	renderer.set_view(view.size, view.view_offset, view.view_zoom)
	for cell in view.controller.map_data.get_layout_cells():
		var map_point := view.controller.map_data.cell_to_map(cell)
		var screen := view.map_to_screen(map_point)
		var actual := renderer.project_world(renderer.cell_to_world(cell))
		_expect(actual.distance_to(screen) < 0.75, "3D/2D projections agree: " + context)
		_expect(view.controller.map_data.map_to_cell(view.screen_to_map(actual)) == cell, "rendered cell picks back correctly: " + context)
		if view.controller.map_data.is_high_ground(cell):
			var flat := BattleTerrainRenderer3D.ground_transform(view.view_offset, view.view_zoom) * map_point
			_expect(actual.y < flat.y, "platform is above the grid")
			var rear := actual + Vector2.UP * view.controller.map_data.hex_size * view.view_zoom * 0.72
			_expect(view.controller.map_data.map_to_cell(view.screen_to_map(rear)) == cell, "back lip selects the visible platform")

func _click(view: BattleMapView, point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		view._gui_input(event)

func _settle() -> void:
	for frame in range(5):
		await get_tree().process_frame

func _capture(viewport: SubViewport, name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-battle-3d") or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := DiagnosticArtifacts.path("screenshots/battle-3d-integration/" + name + ".png")
	_expect(viewport.get_texture().get_image().save_png(path) == OK, "save actual rendering")
	captures += 1

func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
