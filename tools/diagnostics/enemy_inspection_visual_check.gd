extends Node

# 真实渲染的敌人详情：三档视口和首领长规则。截图不能由无头几何诊断替代。
func _ready() -> void:
	var s := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	s.scene_prototype = null
	s.enemies = [ChapterTwoEnemyCatalog.create_enemy(&"corrupt_heart_veil", 911)]
	var c := BattleController.new()
	c.setup(s)
	var u: BattleUnitState = c.enemy_units[0]
	u.current_ap = 3
	var p := u.enemy_state.intent_plan
	p.configure_scheme(PackedInt32Array([2, 1]), PackedInt32Array([3, 1]), 4, 1, &"heavy_guard")
	p.reduce_public_intent_budget(0, false, 1, 4)
	p.prepare_execution(4)
	p.declarations[0].status = &"executing"
	var background := ColorRect.new()
	background.color = BattleTheme.SLATE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var panel := (load("res://scenes/ui/battle/battle_detail_panel.tscn") as PackedScene).instantiate() as BattleDetailPanel
	add_child(panel)
	DirAccess.make_dir_recursive_absolute(DiagnosticArtifacts.path("screenshots/enemy_inspection"))
	for extent in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		get_window().content_scale_size = extent
		get_window().size = extent
		panel.position = Vector2(extent.x - BattleTheme.DETAIL_WIDTH - 16, 60)
		panel.size = Vector2(BattleTheme.DETAIL_WIDTH, extent.y - 170)
		panel.preview_unit(u)
		panel.lock_current()
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var grid := panel.enemy_content.get_child(1) as GridContainer
		if grid.get_child(1).size.x < 100 or grid.get_child(1).size.y > 50:
			push_error("ENEMY_INSPECTION_VISUAL_DIAG: stat value column collapsed")
			get_tree().quit(1)
			return
		get_viewport().get_texture().get_image().save_png(DiagnosticArtifacts.path("screenshots/enemy_inspection/%dx%d.png" % [extent.x, extent.y]))
		var scroll := panel.get_node("Margin/Stack/Scroll") as ScrollContainer
		scroll.scroll_vertical = 180
		var before := scroll.scroll_vertical
		u.current_ap = 1
		panel.refresh_unit_inspection(c)
		await get_tree().process_frame
		await get_tree().process_frame
		if scroll.scroll_vertical != before:
			push_error("ENEMY_INSPECTION_VISUAL_DIAG: refresh moved reading position")
			get_tree().quit(1)
			return
		var toggle := panel.enemy_content.get_child(panel.enemy_content.get_child_count() - 1) as Button
		toggle.pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(DiagnosticArtifacts.path("screenshots/enemy_inspection/%dx%d-bottom.png" % [extent.x, extent.y]))
		var last := panel.enemy_content.get_child(panel.enemy_content.get_child_count() - 1) as Control
		if last.get_global_rect().end.y > scroll.get_global_rect().end.y + 1:
			push_error("ENEMY_INSPECTION_VISUAL_DIAG: last rule line cannot scroll into view")
			get_tree().quit(1)
			return
		# 下个尺寸从折叠首页开始；普通刷新保留滚动的契约已在上方验证。
		panel.enemy_content._traits_expanded = false
		scroll.scroll_vertical = 0
		panel.clear_lock()
		panel.dismiss()
	print("ENEMY_INSPECTION_VISUAL_DIAG: completed")
	get_tree().quit()
