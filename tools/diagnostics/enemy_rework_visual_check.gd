extends Node

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("ENEMY_REWORK_VISUAL: requires real renderer")
		get_tree().quit(1)
		return
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		await _capture(size)
	print("ENEMY_REWORK_VISUAL: PASS")
	get_tree().quit()

func _capture(extent: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = extent
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var battle := load("res://scenes/battle_scene.tscn").instantiate() as BattleScene
	var s := load("res://resources/battle/sample_battle_scenario.tres").duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.generate_battlefield_features = false
	s.enemies.assign([ChapterOneEnemyCatalog.create_enemy(&"kraken", 12), ChapterOneEnemyCatalog.create_enemy(&"drowned_hunter", 13), ChapterOneEnemyCatalog.create_enemy(&"sunken_anchor", 14)])
	battle.scenario = s
	viewport.add_child(battle)
	await get_tree().process_frame
	var c := battle.controller
	c.map_data = BattleMapData.new()
	c.battle_objects.clear()
	c.surface_state = BattleSurfaceState.new()
	c.surface_state.setup(c.map_data)
	for i in range(c.player_units.size()):
		c.player_units[i].is_deployed = true
		c.player_units[i].set_hex_cell(Vector2i(2, 3 + i), c.map_data)
	for i in range(c.enemy_units.size()):
		c.enemy_units[i].set_hex_cell(Vector2i(6 + i, 4), c.map_data)
	KrakenAbility.spawn_at(c, c.enemy_units[0], Vector2i(5, 3))
	KrakenAbility.spawn_at(c, c.enemy_units[0], Vector2i(5, 5))
	var anchor := c.enemy_units[2]
	var p := EnemyIntentPlan.new()
	p.configure_scheme([2, 3], [3, 1], 1, 1, &"anchor_slam_followup")
	p.declarations.clear()
	for step in ChapterOneIntentSchemeCatalog.find(&"anchor_slam_followup").steps:
		p.declarations.append(EnemySpecialSchemeProof.declaration(step))
	p.declarations[0].target_cells = [Vector2i(6, 5)]
	anchor.enemy_state.intent_plan = p
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = c.player_units[0]
	c.current_unit.current_ap = 4
	c._rebuild_turn_order()
	battle._refresh()
	var panel := battle.battle_hud_root.detail_panel as BattleDetailPanel
	panel.preview_unit(anchor)
	panel.lock_current()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png(DiagnosticArtifacts.path("screenshots/enemy-rework/%dx%d.png" % [extent.x, extent.y]))
	(panel.get_node("Margin/Stack/Scroll") as ScrollContainer).scroll_vertical = 600
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png(DiagnosticArtifacts.path("screenshots/enemy-rework/%dx%d-intents.png" % [extent.x, extent.y]))
	viewport.queue_free()
	await get_tree().process_frame
