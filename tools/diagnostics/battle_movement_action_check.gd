extends Node
var failures: Array[String] = []
func _ready() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	add_child(viewport)
	var battle := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	viewport.add_child(battle)
	await settle()
	var c := battle.controller
	var u := c.player_units[0]
	for player in c.player_units:
		for cell in c.map_data.get_all_cells():
			if c.deploy_player_unit_at_cell(player, cell): break
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c._rebuild_turn_order()
	c.current_unit = u
	c.current_turn_index = c.turn_order.find(u)
	u.current_ap = 4
	var card := load("res://resources/cards/battle_slam.tres") as CardData
	u.hand.clear()
	for i in range(20): u.hand.append(card)
	battle._refresh()
	await settle()
	if OS.get_cmdline_user_args().has("--capture") and DisplayServer.get_name() != "headless":
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var path := DiagnosticArtifacts.path("screenshots/turn-movement-dash/hud.png")
		expect(viewport.get_texture().get_image().save_png(path) == OK, "capture movement HUD")
	var hud := battle.get_node("%BattleHudRoot")
	var bottom := hud.get_node("%BattleBottomHud")
	var action := bottom.find_child("MovementActionCard", true, false) as Button
	expect(action != null, "persistent movement action missing")
	if action != null:
		var fixed: Rect2 = action.get_global_rect()
		var scroll := bottom.get_node("%HandFrame") as ScrollContainer
		scroll.scroll_horizontal = int(scroll.get_h_scroll_bar().max_value)
		await settle()
		expect(action.get_global_rect() == fixed and fixed.size == Vector2(84,112), "movement action scrolls or changes size")
		expect(not (action.find_child("CostLabel",true,false) as Control).visible, "movement action displays cost")
		var before := snapshot(battle,u)
		action.pressed.emit()
		expect(battle.input_mode == BattleScene.InputMode.MOVE, "click does not enter MOVE")
		expect((action.find_child("StateLabel",true,false) as Label).text == "✓","selected movement lacks check mark")
		expect(action.face._border.border_color == BattleTheme.MOVE,"selected movement lacks blue edge")
		action.grab_focus()
		(hud.get_node("%MenuButton") as Control).grab_focus()
		expect(action.face._border.border_color == BattleTheme.MOVE,"selected movement loses blue edge after focus exits")
		expect(before == snapshot(battle,u), "entering MOVE mutates gameplay state")
		hud.call("inspect_movement")
		var cancel := InputEventAction.new()
		cancel.action = "ui_cancel"
		cancel.pressed = true
		battle._unhandled_input(cancel)
		expect(battle.input_mode == BattleScene.InputMode.MOVE and not battle.get_node("%BattleMenu").visible, "first cancel must dismiss detail only")
		battle._unhandled_input(cancel)
		expect(battle.input_mode == BattleScene.InputMode.NONE and not battle.get_node("%BattleMenu").visible, "second cancel must exit MOVE before menu")
		battle.get_node("%BattleMenu").hide()
		battle._clear_input()
		for key in [false,true]:
			var event: InputEvent
			if key:
				var k := InputEventKey.new(); k.keycode = KEY_F1; k.pressed = true; event = k
			else:
				var m := InputEventMouseButton.new(); m.button_index = MOUSE_BUTTON_RIGHT; m.pressed = true; event = m
			action._gui_input(event)
			expect(battle.input_mode == BattleScene.InputMode.NONE and before == snapshot(battle,u), "inspection changes gameplay or mode")
			expect(hud.get_node("%BattleDetailPanel").call("get_display_title") == "移动", "inspection missing movement detail")
		c.turn_flow_state = BattleController.TurnFlowState.START_PENDING
		battle._refresh()
		action.pressed.emit()
		expect(battle.input_mode == BattleScene.InputMode.NONE, "disabled movement enters MOVE")
		c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
		u.current_ap = 0
		# 仅剩一点移动距离时，0 AP 能走平地，不能走深渊。
		var speed := u.get_move_distance(c.config)
		u.movement_spent = speed - 1
		var initial := c.get_movement_costs(u)
		expect(not initial.is_empty() and u.movement_spent == speed - 1, "preview preserves remaining movement")
		if not initial.is_empty():
			var cell: Vector2i = initial.keys()[0]
			var original_terrain := c.surface_state.get_terrain(cell)
			c.surface_state.set_terrain(cell, BattleSurfaceState.Terrain.ABYSS)
			expect(not c.get_movement_costs(u).has(cell), "abyss still costs movement")
			c.surface_state.set_terrain(cell, original_terrain)
			expect(c.move_unit_to_cell(u, cell) and u.cell == cell and u.movement_spent == speed, "last point consumed")
			expect(c.get_movement_costs(u).is_empty(), "movement exhausted")
			u.start_turn(c.config)
			expect(u.movement_spent == 0 and u.dash_distance == 0, "movement refreshes on own turn")
			u.current_ap = 0
		var status := NextMoveApDiscountStatus.new()
		status.stacks = 1
		u.add_status(status)
		battle._refresh()
		await settle()
		var readonly := snapshot(battle,u)
		for i in range(3):
			action.preview_requested.emit()
			hud.call("inspect_movement")
			expect(status.stacks == 1 and readonly == snapshot(battle,u),"movement detail consumes one-shot discount or state")
		var free: Dictionary = c.get_movement_costs(u)
		expect(not free.is_empty(), "free destination fixture missing")
		if not free.is_empty():
			action.pressed.emit()
			expect(battle.input_mode == BattleScene.InputMode.MOVE, "0 AP free movement disabled")
			var destination: Vector2i = free.keys()[0]
			battle.handle_map_click(c.map_data.cell_to_map(destination))
			expect(u.cell == destination and u.current_ap == 0, "free destination fails real scene submission")
			expect(u.hand.size() == 20, "movement action enters card zones")
			expect(battle.input_mode == BattleScene.InputMode.NONE,"successful move does not clear selected mode")
		expect(battle.find_child("HudDashButton", true, false) == null, "duplicate dash control")
		expect(status.stacks == 1 and not action.is_dash, "ordinary walk preserves dash discount")
		u.movement_spent = speed
		battle._refresh()
		expect(action.is_dash and action.face.cost_label.text == "1AP", "exhausted walk shows discounted sprint")
		action.pressed.emit()
		expect(u.dash_distance == 0 and status.stacks == 1, "insufficient AP preserves sprint")
		u.current_ap = 4
		battle._refresh()
		hud.call("inspect_movement")
		expect(hud.get_node("%BattleDetailPanel").call("get_display_title") == "疾跑", "sprint inspection")
		expect(not battle.begin_hand_drag(null) and u.current_ap == 4, "dragging never buys a sprint")
		action.pressed.emit()
		await settle()
		expect(u.current_ap == 3 and u.dash_distance == floori(speed * 0.5) and not action.is_dash, "single click pays discounted cost and restores walk")
		expect(battle.input_mode == BattleScene.InputMode.MOVE and not action.face.cost_label.visible, "sprint immediately offers landing cells")
		action.pressed.emit()
		expect(u.current_ap == 3 and u.hand.size() == 20, "walk never repeats payment or changes the deck")
		u.movement_spent += speed
		battle._clear_input()
		battle._refresh()
		action.pressed.emit()
		expect(not action.is_dash and battle.input_mode == BattleScene.InputMode.NONE, "cannot sprint twice")
		u.start_turn(c.config)
		battle._refresh()
		action.pressed.emit()
		c.current_unit = c.player_units[1]
		battle._refresh()
		await settle()
		expect(battle.input_mode == BattleScene.InputMode.NONE,"changing active unit preserves stale MOVE")
	viewport.queue_free()
	await settle()
	for f in failures: push_error("BATTLE_MOVEMENT_ACTION_CHECK: " + f)
	if failures.is_empty(): print("BATTLE_MOVEMENT_ACTION_CHECK: PASS")
	get_tree().quit(0 if failures.is_empty() else 1)
func snapshot(b: BattleScene,u: BattleUnitState) -> Array:
	return [u.current_ap,u.movement_spent,u.dash_distance,u.cell,u.hand.duplicate(),u.draw_pile.duplicate(),u.discard_pile.duplicate(),b.controller.rng.state,b.pending_card]
func settle() -> void:
	for i in range(4): await get_tree().process_frame
func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
