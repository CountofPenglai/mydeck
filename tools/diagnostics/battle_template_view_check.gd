extends Node
var failures := 0
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
func _ready() -> void:
	for id in [&"reef_pass", &"bastion_gate", &"abyss_ship"]:
		for extent in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
			var viewport := SubViewport.new()
			viewport.size = extent
			add_child(viewport)
			var battle := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
			var s := battle.scenario.duplicate(true) as BattleScenario
			s.scene_prototype = null
			if id == &"abyss_ship":
				s.enemies.assign([ChapterOneEnemyCatalog.create_enemy(&"abyss_scale", 44)])
			s.map_data = BattleMapTemplateService.build(BattleMapTemplateService.get_template(id), 34, false)
			s.authored_enemy_spawn_cells.assign(BattleMapTemplateService.plan_spawns(s.map_data, s.get_enemy_states(), 4).cells)
			battle.scenario = s
			viewport.add_child(battle)
			await get_tree().process_frame
			await get_tree().process_frame
			var c := battle.controller
			var view := battle.map_view
			var wall := Vector2i(3, 2) if id == &"abyss_ship" else Vector2i(4, 2)
			var gap := Vector2i(8, 3) if id == &"reef_pass" else Vector2i(8, 7)
			check(c.get_cell_detail_text(wall).contains("永久掩体"), "wall can be inspected")
			check(not c.get_cell_detail_text(wall).contains("生命"), "permanent cover has no health bar")
			if id == &"bastion_gate":
				check(c.get_cell_detail_text(Vector2i(3, 3)).contains("高台"), "high ground detail")
				check(c.get_cell_detail_text(Vector2i(4, 3)).contains("矮墙"), "low wall detail")
				check(c.get_cell_detail_text(c.map_data.element_cells[0].cell).contains("魔血焦土"), "scorched earth detail")
				var renderer := view.terrain_renderer
				var raised := 0
				for cell in c.map_data.get_all_cells():
					if renderer.cell_to_world(cell).y > 0.0:
						raised += 1
				check(raised == c.map_data.high_ground.size(), "tile and object coordinates follow authored heights")
			if id == &"abyss_ship":
				var deck := Vector2i(4, 4)
				check(c.get_cell_detail_text(deck).contains("甲板"), "deck before sinking")
				var terrain := view.terrain_renderer
				var planks := _instances(terrain, "hex_ship_deck")
				var waves := _instances(terrain, "hex_shallow_water")
				check(planks == c.map_data.player_deployment_cells.size(), "all available deck tiles have planks")
				check(waves > 0 and _instances(terrain, "ship_gunwale") > 0, "sea and rail geometry")
				c.surface_state.set_terrain(deck, BattleSurfaceState.Terrain.ABYSS)
				view.invalidate_preview_cache()
				check(_instances(terrain, "hex_ship_deck") == planks - 1, "sinking removes exactly one deck tile")
				check(_instances(terrain, "hex_shallow_water") == waves + 1, "water fills the hole")
				check(c.surface_state.is_water(deck) and c.get_cell_detail_text(deck).contains("水（消耗后不恢复）"),
					"sunken deck shows consumable water")
				var revision := terrain.static_revision
				c.apply_base_surface_element(deck, BattleSurfaceState.Element.AIR)
				await get_tree().process_frame
				await get_tree().process_frame
				var layer := view.surface_layer
				var slot: int = layer._slots.get(deck, -1)
				check(slot >= 0 and int(layer._tiles[slot].paint.g) == BattleSurfaceState.Element.ICE,
					"ice replaces exposed sea in the live surface layer")
				check(terrain.static_revision == revision, "freezing a sunken tile does not rebuild the ship")
			else:
				check(c.get_cell_detail_text(gap).contains("不能停留"), "gap explains traversal")
			check(c.get_cell_detail_text(Vector2i(-1, -1)).is_empty(), "outside has no tooltip")
			if id != &"abyss_ship":
				check(not c.deploy_player_unit_at_cell(c.player_units[0], gap), "gap cannot be deployed on")
			for cell in c.map_data.get_layout_cells():
				var screen := view.map_to_screen(c.map_data.cell_to_map(cell))
				check(c.map_data.map_to_cell(view.screen_to_map(screen)) == cell, "scaled click roundtrip")
			battle.battle_hud_root.inspect_card(load("res://resources/cards/battle_slam.tres") as CardData)
			await get_tree().process_frame
			await get_tree().process_frame
			view._user_adjusted_view = false
			view._reset_view_to_fit()
			for cell in c.map_data.get_layout_cells():
				check(view._get_fit_safe_rect().has_point(view.map_to_screen(c.map_data.cell_to_map(cell))), "new layout fits safe rectangle with details")
			viewport.queue_free()
			await get_tree().process_frame
	print("BATTLE_TEMPLATE_VIEW_CHECK: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)


func _instances(renderer: BattleTerrainRenderer3D, model: String) -> int:
	var batch := renderer.static_root.get_node_or_null(model) as MultiMeshInstance3D
	return batch.multimesh.instance_count if batch != null else 0
