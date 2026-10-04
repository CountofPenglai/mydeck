extends Node

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("BATTLE_TEMPLATE_VISUAL_CHECK: requires a real renderer")
		get_tree().quit(1)
		return
	var directory := "res://docs/superpowers/reports/battle-map-templates"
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

func capture(viewport: SubViewport, filename: String) -> void:
	await settle()
	var result := viewport.get_texture().get_image().save_png(filename)
	if result != OK:
		printerr("BATTLE_TEMPLATE_VISUAL_CHECK: failed to save " + filename)
		get_tree().quit(1)
