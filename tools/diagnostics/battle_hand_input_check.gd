extends Node

# 通过真实的视口输入检查手势、复验和多阶段暂停，不直接调用按钮的按下回调。
var viewport := SubViewport.new()
var battle: BattleScene
var hud: BattleBottomHud
var unit: BattleUnitState
var enemy: BattleUnitState
var failures := PackedStringArray()
var pointer := Vector2.ZERO
var left_down := false
const BOARD := Vector2(705, 241)


func _ready() -> void:
	viewport.size = Vector2i(1280, 720)
	viewport.gui_embed_subwindows = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	viewport.notify_mouse_entered()
	battle = (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate()
	battle.animate_effects = false
	viewport.add_child(battle)
	await _frames()
	hud = battle.battle_hud_root.bottom_hud
	var controller := battle.controller
	for player in controller.player_units:
		for cell in controller.map_data.get_all_cells():
			if controller.deploy_player_unit_at_cell(player, cell):
				break
	unit = controller.player_units[0]
	enemy = controller.enemy_units[0]
	unit.set_hex_cell(Vector2i(3, 4), controller.map_data)
	enemy.set_hex_cell(Vector2i(4, 4), controller.map_data)
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller._rebuild_turn_order()
	controller.current_unit = unit
	controller.current_turn_index = controller.turn_order.find(unit)
	unit.current_ap = 10
	await _check_drag()
	await _check_targeting()
	await _check_movement()
	await _check_full_hand()
	await _check_faces()
	await _check_choice()
	await _check_timing()
	await _check_return()
	await _check_ranger_components()
	viewport.queue_free()
	await _frames()
	for message in failures:
		push_error("BATTLE_HAND_INPUT_CHECK: " + message)
	if failures.is_empty():
		print("BATTLE_HAND_INPUT_CHECK: PASS")
	get_tree().quit(0 if failures.is_empty() else 1)


func _card(id: String) -> CardData:
	return load("res://resources/cards/" + id + ".tres").duplicate(true)


func _hand(cards: Array[CardData]) -> void:
	battle._clear_input()
	battle.battle_hud_root.dismiss_detail()
	_move(BOARD)
	unit.hand.assign(cards)
	battle._refresh()
	await _frames()


func _slot(index: int) -> BattleHandCard:
	return hud.hand_list.get_child(index) as BattleHandCard


func _center(index: int) -> Vector2:
	return _slot(index).get_global_rect().get_center()


func _check_drag() -> void:
	var guard := _card("defensive_stance")
	var slam := _card("battle_slam")
	await _hand([guard, slam, _card("battle_charge"), _card("battle_slam"), _card("battle_charge")])
	var id := _slot(1).get_instance_id()
	var ap := unit.current_ap
	var rng := battle.controller.rng.state
	var first := _center(0)
	var other := _center(1)
	var original := _slot(1).get_global_rect()
	var anchor := battle.map_view.map_to_screen(enemy.position)
	_move(other)
	await _wait(0.34)
	_expect(_slot(1).paper.scale.x > 1.35 and _slot(1).paper.get_global_rect().position.y < original.position.y - 40, "paper did not lift beyond the scroll frame")
	_expect(_slot(1).get_global_rect() == original, "hover moved the hit area")
	_expect(anchor.is_equal_approx(battle.map_view.map_to_screen(enemy.position)), "hover shifted targets before dragging")
	await _capture("hover")
	_move(other + Vector2(0, -89))
	await _wait(0.4)
	_expect(_slot(1).lifted, "moving into raised artwork drops the lift")
	_expect(battle.battle_hud_root.detail_panel.visible, "moving into raised artwork closes the panel")
	_move(first)
	_button(true)
	_move(BOARD)
	_expect(battle.hand_input._dragging and unit.hand.has(guard) and unit.current_ap == ap, "drag paid before release or failed to start")
	_move(first)
	_button(false)
	_expect(unit.hand.has(guard) and unit.current_ap == ap, "drag back became a click")
	for right in [true, false]:
		_drag(first, BOARD)
		if right:
			_button(true, MOUSE_BUTTON_RIGHT)
			_button(false, MOUSE_BUTTON_RIGHT)
		else:
			var cancel := InputEventAction.new()
			cancel.action = "ui_cancel"
			cancel.pressed = true
			viewport.push_input(cancel, true)
		_button(false)
		_expect(not battle.hand_input._dragging and not battle.battle_menu.visible and unit.hand.has(guard), "cancel left a drag, menu or spent card")
	_drag(first, BOARD)
	battle._open_battle_menu()
	_button(false)
	_expect(not battle.hand_input._dragging and unit.hand.has(guard), "opening the menu kept a held card")
	battle._close_battle_menu()
	_expect(unit.current_ap == ap and battle.controller.rng.state == rng, "drag preview changed AP or RNG")
	_drag(first, BOARD)
	_button(false)
	await _frames()
	_expect(unit.current_ap == ap - 1 and unit.discard_pile.has(guard), "direct drag did not pay and discard once")
	_expect(_slot(0).get_instance_id() == id, "playing the left card replaced the next card's button")
	await _wait(0.25)
	_expect(battle.hand_input.get_child_count() == 0, "discard left a floating face")


func _check_targeting() -> void:
	var ap := unit.current_ap
	var slam := unit.hand[0]
	var view := battle.map_view
	var target := view.map_to_screen(enemy.position)
	var zoom := view.view_zoom
	var panel := battle.battle_hud_root.detail_panel as BattleDetailPanel
	_move(_center(0))
	_button(true, MOUSE_BUTTON_RIGHT)
	_button(false, MOUSE_BUTTON_RIGHT)
	await _frames()
	_expect(panel.is_locked() and view.map_to_screen(enemy.position) == target and view.view_zoom == zoom, "pinning a hand card moved the board")
	_click(_center(0))
	await _frames()
	_expect(not panel.visible and view.map_to_screen(enemy.position) == target and view.view_zoom == zoom, "click targeting obscured or moved the target")
	_expect(battle.pending_card == slam and unit.current_ap == ap, "click selection cost AP or did not select")
	_move(BOARD)
	_button(true, MOUSE_BUTTON_RIGHT)
	_button(false, MOUSE_BUTTON_RIGHT)
	_expect(battle.pending_card == null and unit.current_ap == ap, "right click did not leave map targeting")
	_expect(view.map_to_screen(enemy.position) == target and view.view_zoom == zoom, "cancel shifted the target")
	var self_point := battle.map_view.map_to_screen(unit.position)
	_drag(_center(0), self_point)
	_button(false)
	_expect(unit.current_ap == ap and unit.hand.has(slam) and battle.pending_card == null, "invalid drop spent resources or retained targeting")
	_drag(_center(0), target)
	_expect(view.map_to_screen(enemy.position) == target and view.view_zoom == zoom, "drag targeting shifted the target")
	_expect(battle.pending_card == slam and battle.hand_input._legal and battle.hand_input._show_arrow, "aiming does not share map target preview")
	_expect(not _slot(0).paper.get_global_rect().has_point(target), "dragged paper hid its target")
	await _capture("aim")
	unit.current_ap = 0
	_button(false)
	_expect(unit.current_ap == 0 and unit.hand.has(slam) and battle.pending_card == null, "stale AP bypassed execution recheck")
	unit.current_ap = ap
	battle._refresh()
	await _frames()
	_drag(_center(0), target)
	_button(false)
	await _frames()
	_expect(unit.current_ap == ap - 2 and unit.discard_pile.has(slam), "target drag did not submit exactly once")
	_expect(view.map_to_screen(enemy.position) == target and view.view_zoom == zoom, "playing a card shifted the board")
	var charge := _card("battle_charge")
	await _hand([charge])
	ap = unit.current_ap
	_drag(_center(0), target)
	_button(false)
	await _frames()
	_expect(battle.input_mode == BattleScene.InputMode.NONE and unit.current_ap == ap - 2 and not unit.hand.has(charge), "directional charge drag pays once without a landing click")
	var guard := _card("defensive_stance")
	await _hand([guard])
	ap = unit.current_ap
	_click(_center(0))
	await _frames()
	_expect(unit.current_ap == ap - 1 and unit.discard_pile.has(guard), "clicking a direct card did not play exactly once")


func _check_movement() -> void:
	var start := unit.cell
	var costs := battle.controller.get_movement_costs(unit)
	var ap := unit.current_ap
	var origin := hud.movement_card.get_global_rect().get_center()
	for cell in costs:
		var at := battle.map_view.map_to_screen(battle.controller.map_data.cell_to_map(cell))
		if at.y < 105 or at.y > 485 or at.x < 100:
			continue
		battle.battle_hud_root.inspect_movement()
		_click(origin)
		_expect(not battle.battle_hud_root.detail_panel.visible and at == battle.map_view.map_to_screen(battle.controller.map_data.cell_to_map(cell)), "movement details hid or moved the landing")
		_move(at)
		_expect(battle.map_view._move_hover_path == battle.controller.get_movement_path(unit, cell) and not battle.hand_input._show_arrow, "route must follow the ground instead of a card arrow")
		_button(true, MOUSE_BUTTON_RIGHT)
		_button(false, MOUSE_BUTTON_RIGHT)
		_expect(battle.input_mode == BattleScene.InputMode.NONE and unit.cell == start, "right-click cancels movement preview")
		_drag(origin, at)
		_expect(battle.input_mode == BattleScene.InputMode.MOVE and unit.cell == start, "move did not preview before release")
		await _capture("move")
		_button(false)
		_expect(unit.cell == cell and unit.current_ap == ap and unit.movement_spent == int(costs[cell]) and battle.input_mode == BattleScene.InputMode.NONE, "movement drag missed destination/cost")
		return
	_expect(false, "no reachable movement fixture")


func _check_full_hand() -> void:
	var cards: Array[CardData] = []
	for index in range(20):
		cards.append(_card(["defensive_stance", "battle_slam", "battle_charge"][index % 3]))
	await _hand(cards)
	await _wait(0.36)
	var scroll := hud.hand_scroll
	var pinned := hud.movement_card.get_global_rect()
	for i in range(cards.size()):
		var button := _slot(i)
		scroll.ensure_control_visible(button)
		await _frames()
		var left := button.get_global_rect().position + Vector2(14, 46)
		_move(left)
		_expect(button.lifted, "card %d unreachable in full hand" % i)
	await _wait(0.17)
	await _capture("full")
	_expect(pinned == hud.movement_card.get_global_rect(), "movement card scrolled")
	for extent in [Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(1280, 720)]:
		viewport.size = extent
		await _frames()
		scroll.ensure_control_visible(_slot(19))
		await _frames()
		_move(_center(19))
		await _wait(0.16)
		var last_rect := _slot(19).paper.get_global_rect()
		_expect(last_rect.has_point(_center(19)) and last_rect.size.x > 110, "lift missed after resize %s, slot %s, paper %s, lifted %s" % [extent, _slot(19).get_global_rect(), last_rect, _slot(19).lifted])
		if extent.x == 1920:
			await _capture("full-1080")
	var last := _slot(19)
	var ap := unit.current_ap
	_drag(last.get_global_rect().get_center(), BOARD)
	unit.move_card_to_exile(last.card)
	battle._refresh()
	_button(false)
	await _wait(0.3)
	_expect(not battle.hand_input._dragging and unit.current_ap == ap and battle.hand_input.get_child_count() == 0, "removed card left drag or ghost")


func _check_faces() -> void:
	var controller := battle.controller
	for player in controller.player_units:
		if not player.is_druid():
			continue
		controller.current_unit = player
		controller.current_turn_index = controller.turn_order.find(player)
		var dual := _card("druid_moonlit_mend")
		player.hand.assign([dual])
		player.set_druid_transformed(false)
		battle._refresh()
		await _frames()
		var slot := _slot(0)
		player.set_druid_transformed(true)
		battle._refresh()
		await _wait(0.28)
		_expect(slot == _slot(0) and slot.face.name_label.text == dual.inverted_name and slot.paper.get_child_count() == 1, "inverted face or old drawing incorrect")
		controller.current_unit = unit
		controller.current_turn_index = controller.turn_order.find(unit)
		return
	_expect(false, "no druid fixture")


func _check_choice() -> void:
	var choice := _card("curse_industry_devotion")
	choice.bound_curse_instance = unit.character_state.acquire_curse(CurseCatalog.find("devotion"))
	unit.current_ap = 10
	await _hand([choice])
	_drag(_center(0), BOARD)
	_expect(not battle._card_choice_popup.visible, "prompt grabbed drag")
	_button(false)
	await _frames()
	_expect(battle._card_choice_popup.visible and unit.current_ap == 10 and unit.hand.has(choice), "preplay choice bypassed or charged")
	battle._on_card_choice_selected("judgment")
	await _frames()
	_expect(battle.pending_card == choice and battle.input_mode == BattleScene.InputMode.CARD_TARGET, "confirmed choice did not enter targeting")
	var point := battle.map_view.map_to_screen(battle.controller.map_data.cell_to_map(unit.cell))
	_drag(_center(0), point)
	_button(false)
	await _frames()
	_expect(not unit.hand.has(choice) and unit.curse_zone.has(choice.bound_curse_instance), "resumed area drag lost its options")


func _check_timing() -> void:
	var runner := battle.controller.resolution_runner
	var first := _card("defensive_stance")
	var second := _card("defensive_stance")
	unit.current_ap = 10
	await _hand([first, second])
	runner.timing.enabled = true
	_drag(_center(0), BOARD)
	_button(false)
	_expect(is_equal_approx(runner.timing.remaining, 0.25) and unit.current_ap == 9 and _slot(0).playing, "play added a wait or missed presentation")
	_click(_center(1))
	_expect(unit.current_ap == 9 and unit.hand.has(second), "card paid during an active effect")
	runner.advance_presentation(0.25)
	await _frames()
	_expect(not battle.controller.is_resolving_actions() and unit.discard_pile.has(first), "visual tween delayed effect completion")
	runner.timing.enabled = false
	await _wait(0.25)
	var settings := get_node("/root/FolioMotion")
	var previous: int = settings.speed
	settings.speed = 2
	var third := _card("defensive_stance")
	await _hand([second, third])
	_move(_center(1))
	_expect(not _slot(0).paper.top_level and _slot(1).lifted, "instant hand left a deal tween")
	_drag(_center(1), BOARD)
	_button(false)
	await _frames()
	_click(_center(0))
	await _frames()
	_expect(unit.hand.is_empty() and unit.current_ap == 7 and battle.hand_input.get_child_count() == 0, "instant consecutive plays failed or left ghosts")
	settings.speed = previous


func _check_return() -> void:
	var card := _card("battle_slam")
	await _hand([card])
	await _wait(0.25)
	_click(_center(0))
	_expect(battle.pending_card == card, "missing click-selected card")
	_expect(unit.discard_card(card), "failed to remove selected card")
	battle._refresh()
	_expect(battle.pending_card == null and battle.hand_input.get_child_count() == 1, "removed selection retained target or skipped flight")
	_expect(unit.move_discard_card_to_hand(card), "return fixture failed")
	battle._refresh()
	await _frames()
	_expect(battle.hand_input.get_child_count() == 0 and _slot(0).card == card, "card still had a discard ghost after returning")
	await _wait(0.28)
	_expect(not _slot(0).paper.top_level and _slot(0).paper.modulate.a == 1, "returned card did not settle")


func _check_ranger_components() -> void:
	var c := battle.controller
	unit = c.player_units[1]
	c.current_unit = unit
	c.current_turn_index = c.turn_order.find(unit)
	unit.character_state.weapon_equipment = load("res://resources/items/ranger_dagger_crossbow.tres")
	unit.equipment_runtime_states.clear()
	unit.current_ap = 4
	unit.enter_stealth()
	for id in ["ranger_final_hunt_declaration", "ranger_hunt_moment"]:
		var card := _card(id)
		await _hand([card])
		_click(_center(0))
		await _frames()
		_expect(battle._weapon_choice_popup.visible and unit.current_ap == 4, id + " asks for a component before payment")
		if battle._weapon_choice_popup.visible:
			battle._on_weapon_choice_pressed("paired")
			await _frames()
			_expect(not battle._weapon_choice_popup.visible and battle.pending_equipment_slot == "paired" and battle.pending_card == card, id + " confirms paired component once")
	var shot := _card("ranger_followup_shot")
	await _hand([shot])
	_drag(_center(0), BOARD)
	_expect(battle.pending_card == shot and battle.pending_equipment_slot == "paired", "drag shows the ranged component of the crossbow")
	_button(false)
	await _frames()


func _move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = at - pointer
	event.position = at
	event.global_position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if left_down else 0
	pointer = at
	viewport.push_input(event, true)


func _button(pressed: bool, index := MOUSE_BUTTON_LEFT) -> void:
	if index == MOUSE_BUTTON_LEFT:
		left_down = pressed
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	event.position = pointer
	event.global_position = pointer
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if left_down else 0
	viewport.push_input(event, true)


func _drag(from: Vector2, to: Vector2) -> void:
	_move(from)
	_button(true)
	_move(to)


func _click(point: Vector2) -> void:
	_move(point)
	_button(true)
	_button(false)


func _capture(state: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture") or DisplayServer.get_name() == "headless":
		return
	await _frames()
	await RenderingServer.frame_post_draw
	var path := DiagnosticArtifacts.path("screenshots/battle-hand-input/" + state + ".png")
	_expect(viewport.get_texture().get_image().save_png(path) == OK, "capture failed")


func _frames() -> void:
	for i in range(4):
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
