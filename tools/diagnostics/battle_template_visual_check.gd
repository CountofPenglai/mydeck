extends Node

var playtest: BattleScene
var playtest_id: StringName = &"reef_pass"
var playtest_capture := 20

func _ready() -> void:
	if OS.get_cmdline_user_args().has("--template-playtest"):
		await _open_playtest()
		return
	if DisplayServer.get_name() == "headless":
		printerr("BATTLE_TEMPLATE_VISUAL_CHECK: requires a real renderer")
		get_tree().quit(1)
		return
	var directory := DiagnosticArtifacts.path("screenshots/battle-map-templates")
	DirAccess.make_dir_recursive_absolute(directory)
	for id in [&"reef_pass", &"bastion_gate"]:
		for extent in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
			var viewport := SubViewport.new()
			viewport.size = extent
			viewport.gui_embed_subwindows = true
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			add_child(viewport)
			var battle := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
			var s := battle.scenario.duplicate(true) as BattleScenario
			s.scene_prototype = null
			s.map_data = BattleMapTemplateService.build(BattleMapTemplateService.get_template(id), 34, false)
			s.authored_enemy_spawn_cells.assign(BattleMapTemplateService.plan_spawns(s.map_data, s.get_enemy_states(), 4).cells)
			battle.scenario = s
			viewport.add_child(battle)
			await settle()
			var c := battle.controller
			var view := battle.map_view
			await capture(viewport, "%s/%s-%dx%d-deploy.png" % [directory, id, extent.x, extent.y])
			var motion := InputEventMouseMotion.new()
			motion.position = view.map_to_screen(c.map_data.cell_to_map(Vector2i(4, 2)))
			viewport.notify_mouse_entered()
			motion.global_position = motion.position
			viewport.push_input(motion, true)
			await get_tree().create_timer(0.8).timeout
			await capture(viewport, "%s/%s-%dx%d-wall.png" % [directory, id, extent.x, extent.y])
			for unit in c.player_units:
				for cell in c.map_data.player_deployment_cells:
					if c.deploy_player_unit_at_cell(unit, cell):
						break
			var u: BattleUnitState = c.player_units[0]
			BattleTemplateFixtures.set_flying(u, true)
			var start := Vector2i(7, 3) if id == &"reef_pass" else Vector2i(7, 7)
			var finish := Vector2i(10, 3) if id == &"reef_pass" else Vector2i(10, 7)
			for object in c.battle_objects:
				if object.cell == start or object.cell == finish:
					object.destroyed = true
			for enemy in c.enemy_units:
				if enemy.cell == finish:
					enemy.set_hex_cell(Vector2i(10, 5), c.map_data)
			u.set_hex_cell(start, c.map_data)
			c.phase = BattleController.Phase.BATTLE
			c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
			c.current_unit = u
			c._rebuild_turn_order()
			u.current_ap = 4
			battle._movement_action_unit = u
			battle.input_mode = BattleScene.InputMode.MOVE
			battle._refresh()
			await settle()
			view._user_adjusted_view = false
			view._reset_view_to_fit()
			motion.position = view.map_to_screen(c.map_data.cell_to_map(finish))
			motion.global_position = motion.position
			viewport.push_input(motion, true)
			view._update_movement_hover(motion.position)
			assert(not view._move_hover_path.is_empty(), "flight preview has an actual path")
			view.queue_redraw()
			await capture(viewport, "%s/%s-%dx%d-flight.png" % [directory, id, extent.x, extent.y])
			battle.battle_hud_root.inspect_card(load("res://resources/cards/battle_slam.tres") as CardData)
			await settle()
			await capture(viewport, "%s/%s-%dx%d-detail.png" % [directory, id, extent.x, extent.y])
			viewport.queue_free()
			await settle()
	print("BATTLE_TEMPLATE_VISUAL_CHECK: PASS (24 real-rendered images)")
	get_tree().quit()

func settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

func capture(viewport: Viewport, filename: String) -> void:
	await settle()
	var result := viewport.get_texture().get_image().save_png(filename)
	if result != OK:
		printerr("BATTLE_TEMPLATE_VISUAL_CHECK: failed to save " + filename)
		get_tree().quit(1)

# Keyboard fixtures only arrange deterministic situations. Mouse clicks still
# traverse the production UI and controller. This mode is excluded headlessly.
func _open_playtest() -> void:
	get_window().size = Vector2i(1280, 720)
	if playtest != null:
		playtest.queue_free()
		await get_tree().process_frame
	playtest = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	var s := playtest.scenario.duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.map_data = BattleMapTemplateService.build(BattleMapTemplateService.get_template(playtest_id), 34, false)
	s.enemies = [ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 1), ChapterTwoEnemyCatalog.create_enemy(&"fortress_crossbow", 2)]
	s.authored_enemy_spawn_cells.assign(BattleMapTemplateService.plan_spawns(s.map_data, s.get_enemy_states(), 4).cells)
	playtest.scenario = s
	add_child(playtest)
	await settle()
	print("PLAYTEST: ", playtest_id, " 1=other map 2=wall shot 3=walk mode 4=gap flight 5=object shot 6=fallbacks 7=detail 8=capture 9=attack mode")

func _unhandled_key_input(event: InputEvent) -> void:
	if playtest == null or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.keycode
	if key == KEY_1:
		playtest_id = &"bastion_gate" if playtest_id == &"reef_pass" else &"reef_pass"
		await _open_playtest()
		return
	var c := playtest.controller
	var u: BattleUnitState = c.player_units[0]
	if key == KEY_8:
		playtest_capture += 1
		await capture(get_viewport(), DiagnosticArtifacts.path("screenshots/battle-map-templates/manual-%s-%d.png" % [playtest_id, playtest_capture]))
		return
	if key == KEY_7:
		playtest.battle_hud_root.inspect_card(load("res://resources/cards/battle_slam.tres") as CardData)
		return
	if key == KEY_9:
		u.character_state.weapon_equipment = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 1).get_active_weapon()
		u.druid_transformed = false
		u.equipment_runtime_states.clear()
		playtest._on_attack_pressed()
		return
	if key == KEY_3:
		playtest._on_move_pressed()
		return
	if key not in [KEY_2, KEY_4, KEY_5, KEY_6]:
		return
	playtest._clear_input()
	playtest.battle_hud_root.clear_detail_inspection()
	for other in c.units:
		other.is_deployed = other == u or other in c.enemy_units
	for object in c.battle_objects:
		object.destroyed = true
	c.surface_state.clear()
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = u
	u.current_ap = 20
	u.character_state.weapon_equipment = ChapterOneEnemyCatalog.create_enemy(&"bandit_bow", 1).get_active_weapon()
	u.druid_transformed = false
	u.equipment_runtime_states.clear()
	c.enemy_units[0].set_hex_cell(Vector2i(6, 2), c.map_data)
	c.enemy_units[1].set_hex_cell(Vector2i(10, 5), c.map_data)
	u.set_hex_cell(Vector2i(3, 2), c.map_data)
	if key == KEY_4:
		var row := 3 if playtest_id == &"reef_pass" else 7
		BattleTemplateFixtures.set_flying(u, true)
		u.set_hex_cell(Vector2i(7, row), c.map_data)
		c.enemy_units[0].set_hex_cell(Vector2i(10, row), c.map_data)
		c.enemy_units[1].set_hex_cell(Vector2i(11, 4), c.map_data)
	elif key == KEY_5:
		u.set_hex_cell(Vector2i(5, 4), c.map_data)
		var object := c.spawn_battle_object(BattleObjectDefinition.Kind.EXPLOSIVE_BARREL, Vector2i(6, 4))
		object.current_health = 1
	elif key == KEY_6:
		u.set_hex_cell(Vector2i(2, 4), c.map_data)
		c.enemy_units[0].set_hex_cell(Vector2i(7, 5), c.map_data)
		c.enemy_units[1].set_hex_cell(Vector2i(7, 4), c.map_data)
		for enemy in c.enemy_units:
			enemy.current_ap = 4
			var profile := EnemyAIProfile.new()
			profile.max_legality_checks = 0
			profile.max_path_expansions = 8
			enemy.enemy_state.enemy_data.ai_profile = profile
			var plan := EnemyIntentPlan.new()
			plan.configure(PackedInt32Array([2, 2]), 1, 1)
			enemy.enemy_state.intent_plan = plan
			var trace := {}
			var move := EnemyOpeningMovementPlanner.choose(c, enemy, plan, trace)
			c.current_unit = enemy
			if move != null:
				c.move_unit_along_path(enemy, move.path)
			print("PLAYTEST FALLBACK ", enemy.get_display_name(), ": ", trace, " at ", enemy.cell)
		c.current_unit = u
	playtest._refresh()
	await settle()
	playtest.map_view._user_adjusted_view = false
	playtest.map_view._reset_view_to_fit()
	if key in [KEY_2, KEY_5]:
		playtest._on_attack_pressed()
	elif key == KEY_4:
		playtest._on_move_pressed()
	print("PLAYTEST positions ", playtest_id, " stage ", key, " player ", u.cell, " map coordinates: ", playtest.map_view.map_to_screen(c.map_data.cell_to_map(Vector2i(6, 4))))
