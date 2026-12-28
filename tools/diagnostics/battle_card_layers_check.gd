extends Node

var _failures: Array[String] = []
const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]


func _ready() -> void:
	for target in SIZES:
		await _check(target)
		if not _failures.is_empty():
			break
	if _failures.is_empty():
		print("BATTLE_CARD_LAYERS_CHECK: PASS")
	else:
		for failure in _failures:
			push_error("BATTLE_CARD_LAYERS_CHECK: " + failure)
	get_tree().quit(0 if _failures.is_empty() else 1)


func _check(target: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = target
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var battle := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	viewport.add_child(battle)
	await _settle()
	var controller := battle.controller
	var unit: BattleUnitState = controller.player_units[0]
	var first := load("res://resources/cards/battle_slam.tres") as CardData
	var second := load("res://resources/cards/gather_momentum_whirlwind.tres") as CardData
	for player in controller.player_units:
		for cell in controller.map_data.get_all_cells():
			if controller.deploy_player_unit_at_cell(player, cell):
				break
	controller.phase = BattleController.Phase.BATTLE
	controller._rebuild_turn_order()
	controller.battle_round = 1
	controller.current_turn_index = controller.turn_order.find(unit)
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.current_unit = unit
	unit.current_ap = 0
	unit.hand.assign([first, second])
	battle._refresh()
	await _settle()
	var hud := battle.get_node("%BattleHudRoot")
	hud.get_node("%BattleMessagePanel").visible = false
	var bottom := hud.get_node("%BattleBottomHud")
	var hand := bottom.get_node("%HandList") as Control
	var slot := hand.get_child(0) as Control
	var safe := slot.find_child("ContentSafeArea", true, false) as Control
	_expect(safe != null, "hand has no shared text safe area at %s" % target)
	_expect(hud.has_method("inspect_card"), "read-only card inspection is missing")
	if safe == null or not hud.has_method("inspect_card"):
		viewport.queue_free()
		await _settle()
		return
	_expect(slot.size.is_equal_approx(Vector2(84,112)), "small card not 84x112: %s" % slot.size)
	for text_name in ["NameLabel", "CostLabel"]:
		var label := slot.find_child(text_name, true, false) as Control
		_expect(label != null and safe.get_global_rect().encloses(label.get_global_rect()), text_name + " escapes safe area")
	var slot_id := slot.get_instance_id()
	battle._refresh()
	await _settle()
	_expect(hand.get_child(0).get_instance_id() == slot_id, "unchanged hand refresh destroys focused card")
	battle.pending_card = first
	battle._refresh()
	await _settle()
	_expect("✓" in (slot.find_child("StateLabel", true, false) as Label).text, "selected card lacks a non-color state mark")
	battle.pending_card = null
	battle._refresh()
	var before_rng := controller.rng.state
	var before_pending := battle.pending_card
	var before_hand := unit.hand.duplicate()
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = slot.get_global_rect().get_center()
	event.global_position = event.position
	viewport.push_input(event, true)
	await _settle()
	var panel := hud.get_node("%BattleDetailPanel") as Control
	_expect(panel.size.x == 308, "card detail must stay 308 px wide: %s" % panel.size.x)
	_expect(panel.visible and panel.call("is_locked"), "right-click does not pin an unavailable card")
	_expect(unit.current_ap == 0 and unit.hand == before_hand and battle.pending_card == before_pending and controller.rng.state == before_rng, "inspection mutates battle state")
	_expect(panel.call("get_display_title") == first.card_name, "wrong inspected card")
	await _capture(viewport, target, "unavailable")
	panel.call("preview_card", second, {"user":unit})
	_expect(panel.call("get_display_title") == first.card_name, "hover replaces pinned reading")
	controller.turn_flow_state = BattleController.TurnFlowState.END_PENDING
	battle._refresh()
	await _settle()
	_expect(panel.visible and hand.get_child(0).has_meta("card"), "temporary action lock clears hand inspection")
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	battle._refresh()
	hud.call("inspect_card", first)
	var content := panel.find_child("CardInspectionContent", true, false) as Control
	_expect(content != null, "card-specific reading layout missing")
	if content != null:
		var face := content.find_child("CardFace", true, false) as Control
		var rules := content.find_child("RulesScroll", true, false) as ScrollContainer
		_expect(face != null and rules != null, "card face/rules scroll missing")
		if face != null and rules != null:
			var page := content as CardInspectionContent
			await _settle()
			_expect(page.title.get_visible_line_count() > 0 and page.title.get_rect().end.y <= page._divider.position.y, "title crosses its divider")
			_expect(page.face.rarity == first.rarity and not page.meta.text.contains(CardEnums.rarity_label(first.rarity)), "rarity is carried by the frame")
			_expect(absf(face.size.x / face.size.y - 0.75) < 0.005, "detail face is distorted")
			_expect(rules.size.y >= 144, "rules viewport too short: %s" % rules.size)
			_expect(content.get_global_rect().encloses(rules.get_global_rect()), "narrow detail clips rules horizontally")
			_expect(face.get_global_rect().end.y + 11 <= rules.get_global_rect().position.y, "card and rules overlap")
			var long_card := first.duplicate() as CardData
			long_card.card_name = "长标题与长效果的阅读边界检查"
			long_card.card_text = "你对 1 名敌人进行 1 次武器打击，然后获得 3 点势。\n\n".repeat(25)
			long_card.resolution_rules = "每次武器打击分别结算伤害。".repeat(15)
			unit.hand.append(long_card)
			hud.call("inspect_card", long_card)
			await _settle()
			await _capture(viewport, target, "long_top")
			_expect(rules.size.y >= 144, "long title consumes rules viewport")
			var scrollbar := rules.get_v_scroll_bar()
			_expect(scrollbar.max_value > scrollbar.page, "long rules cannot scroll")
			rules.scroll_vertical = int(scrollbar.max_value)
			await _settle()
			var scroll_position := rules.scroll_vertical
			_expect(scroll_position > 0, "cannot reach long rules")
			await _capture(viewport, target, "long_bottom")
			battle._refresh()
			await _settle()
			_expect(rules.scroll_vertical == scroll_position, "same-card refresh resets reading position")
			_expect(page.rules_button.visible and not page.detailed_rules.visible, "ruling must start folded")
			page.rules_button.pressed.emit()
			await _settle()
			_expect(page.detailed_rules.visible and page.detailed_rules.get_global_rect().position.y <= rules.get_global_rect().end.y - 40,
				"opening a ruling leaves the first lines below the viewport")
			_expect(rules.get_global_rect().encloses(page.rules_button.get_global_rect()), "collapse control is out of reach")
			page.rules_button.pressed.emit()
			await _settle()
			_expect(not page.detailed_rules.visible, "ruling still visible after collapse")
			panel.call("dismiss")
			hud.call("preview_unit", unit, true)
			await _settle()
			var moonlight := load("res://resources/cards/druid_moonlit_mend.tres") as CardData
			unit.hand.append(moonlight)
			hud.call("inspect_card", moonlight)
			battle._refresh()
			await _settle()
			_expect(rules.scroll_vertical == 0,"unit-to-Moonlight inspection retains long-card bottom scroll")
			var facts_label := content.find_child("BasicFacts",true,false) as Control
			_expect(facts_label.get_global_rect().position.y >= rules.get_global_rect().position.y,
				"newly inspected Moonlight metadata is clipped above rules viewport")
			hud.call("inspect_card", long_card)
			await _settle()
			var original_title := long_card.card_name
			long_card.card_name = "超长卡牌名称的完整阅读检查".repeat(10)
			hud.call("inspect_card", long_card)
			await _settle()
			var overflow_title := content.find_child("FullTitleOverflow", true, false) as Label
			_expect(overflow_title.visible and overflow_title.text == long_card.card_name, "extreme title has no complete scrollable fallback")
			_expect(rules.size.y >= 144, "extreme title collapses rules")
			long_card.card_name = original_title
			hud.call("inspect_card", second)
			await _settle()
			_expect(rules.scroll_vertical == 0, "new card keeps previous scroll position")
			unit.hand.erase(second)
			battle._refresh()
			await _settle()
			_expect(not panel.visible, "removed hand card leaves stale pinned details")
			var dual := first.duplicate() as CardData
			dual.is_druid_dual_card = true
			dual.card_name = "正位样例"
			dual.card_text = "你获得 3 点势。"
			dual.inverted_name = "逆位样例"
			dual.inverted_card_text = "你获得 4 点护甲。"
			dual.inverted_override_range = true
			dual.inverted_card_range = 7
			dual.inverted_target_type = CardEnums.TargetType.SINGLE
			unit.get_card_runtime_state(dual)["ap_delta"] = 2
			unit.hand.append(dual)
			hud.call("inspect_card", dual)
			await _settle()
			var flip := content.find_child("InspectOtherFace", true, false) as Button
			_expect(flip != null and flip.visible, "dual card has no read-only face switch")
			if flip != null:
				flip.pressed.emit()
				await _settle()
				_expect(panel.call("get_display_title") == "逆位样例", "face switch does not display inverted name")
				_expect("4 点护甲" in str(panel.call("get_display_body")), "inverted body missing")
				_expect("范围 7" in str(content.find_child("BasicFacts", true, false).text), "inverted range uses current face")
				_expect(page.title.get_visible_line_count() > 0 and page.meta.get_rect().end.y <= flip.position.y, "reverse card title or traits clipped")
				await _capture(viewport, target, "dual")
				battle._refresh()
				await _settle()
				_expect(panel.call("get_display_title") == "逆位样例", "refresh resets inspected face")
				_expect(unit.current_ap == 0 and controller.rng.state == before_rng, "face inspection mutates AP or RNG")
				flip.pressed.emit()
				await _settle()
				var cost := face.find_child("CostLabel", true, false) as Label
				_expect(cost.text == "%d AP" % controller.get_card_ap_cost(unit, dual), "returning to current face loses modified AP cost")
				_expect("无法打出" in str(content.find_child("RuntimeChanges", true, false).text), "returning to current face loses availability")
			panel.call("dismiss")
			var key := InputEventKey.new()
			key.keycode = KEY_F1
			key.pressed = true
			slot.grab_focus()
			viewport.push_input(key, true)
			await _settle()
			_expect(panel.visible and panel.call("is_locked"), "F1 does not inspect focused card")
			var cancel := InputEventAction.new()
			cancel.action = "ui_cancel"
			cancel.pressed = true
			viewport.push_input(cancel, true)
			_expect(not panel.visible and not battle.get_node("%BattleMenu").visible, "Esc closes details and opens battle menu")
			hud.call("inspect_card", first)
			await _settle()
			panel.call("dismiss")
			hud.call("_on_card_hovered", first)
			_expect(not panel.visible, "hover bypasses preview delay")
			await get_tree().create_timer(0.18).timeout
			_expect(panel.visible, "hover preview does not appear")
			hud.call("_on_card_unhovered", first)
			var map_hover := InputEventMouseMotion.new()
			map_hover.position = battle.map_view.map_to_screen(controller.map_data.cell_to_map(Vector2i(4,4)))
			battle.map_view._gui_input(map_hover)
			battle.map_view.mouse_exited.emit()
			_expect(panel.visible and panel.call("get_display_title") == first.card_name, "map hover destroys card reading grace")
			var pointer := InputEventMouseMotion.new()
			pointer.position = panel.get_global_rect().get_center()
			pointer.global_position = pointer.position
			viewport.push_input(pointer, true)
			await get_tree().create_timer(0.3).timeout
			_expect(panel.visible and panel.call("get_display_title") == first.card_name, "entering detail fails to keep reading")
	_expect(Rect2(Vector2.ZERO, target).encloses(panel.get_global_rect()), "detail leaves viewport")
	_expect(panel.get_global_rect().end.y + 12 <= (bottom as Control).get_global_rect().position.y + 1, "detail invades bottom HUD")
	# Keep card size fixed while allowing a large hand to scroll to its last card.
	unit.current_ap = 8
	unit.hand.assign([first, second])
	for index in range(18):
		unit.hand.append(first if index % 2 == 0 else second)
	battle._refresh()
	hud.call("inspect_card", first)
	await _settle()
	var hand_scroll := bottom.get_node("%HandFrame") as ScrollContainer
	hand_scroll.scroll_horizontal = int(hand_scroll.get_h_scroll_bar().max_value)
	await _settle()
	var last_slot := hand.get_child(hand.get_child_count() - 1) as Control
	_expect(last_slot.size.is_equal_approx(Vector2(84,112)), "large hand shrinks cards")
	_expect(last_slot.get_global_rect().end.x <= hand_scroll.get_global_rect().end.x, "last hand card cannot be reached")
	hand_scroll.scroll_horizontal = 0
	if target == SIZES[0]:
		for width in range(1280, 1921, 64):
			viewport.size = Vector2i(width, 720 + (width - 1280) * 9 / 16)
			await _settle()
			_expect(panel.size.x == BattleTheme.DETAIL_WIDTH, "resizing the viewport changes detail width: %s" % panel.size.x)
			_expect(panel.get_global_rect().end.y + 12 <= (bottom as Control).get_global_rect().position.y + 1, "intermediate resize overlaps bottom HUD")
			_expect((content.find_child("RulesScroll", true, false) as Control).size.y >= 144, "intermediate resize collapses rules")
		viewport.size = target
		await _settle()
	if OS.get_cmdline_user_args().has("--capture"):
		if DisplayServer.get_name() == "headless":
			_expect(false, "capture requires real renderer")
		else:
			hud.get_node("%BattleMessagePanel").visible = false
			hud.call("inspect_card", first)
			await _settle()
			await _capture(viewport, target, "normal")
	await _check_detail_switching(viewport, hud, controller, first, target)
	# Unavailable-to-play is still selectable for the druid preparation action.
	for druid in controller.player_units:
		if not druid.is_druid():
			continue
		var offering := load("res://resources/cards/druid_channeling_claws.tres") as CardData
		druid.hand.assign([offering])
		druid.current_ap = 0
		druid.set_druid_transformed(false)
		druid.druid_prepare_used = false
		controller.current_unit = druid
		controller.current_turn_index = controller.turn_order.find(druid)
		battle._refresh()
		battle._on_druid_prepare_transform_pressed(druid)
		await _settle()
		(hand.get_child(0) as Button).pressed.emit()
		await _settle()
		_expect(druid.druid_transformed and not druid.hand.has(offering), "unplayable card cannot be selected for druid preparation")
		break
	viewport.queue_free()
	await _settle()


func _check_detail_switching(viewport: SubViewport, hud: BattleHudRoot, controller: BattleController, card: CardData, target: Vector2i) -> void:
	var panel := hud.detail_panel
	var unit := controller.player_units[0]
	var enemy: BattleUnitState = controller.enemy_units[0]
	var previous_plan := enemy.enemy_state.intent_plan
	if not enemy.enemy_state.enemy_data.moves.is_empty():
		enemy.enemy_state.intent_plan = EnemyMovePlanner.commit(controller, enemy, enemy.enemy_state.enemy_data.moves[0], 1)
	var previews := {
		"enemy_detail": hud.preview_unit.bind(controller.enemy_units[0], true),
		"hero_detail": hud.preview_unit.bind(unit, true),
		"equipment_detail": panel.preview_equipment.bind(unit.character_state.weapon_equipment, unit),
		"movement_detail": hud.inspect_movement,
		"card_return": hud.inspect_card.bind(card),
	}
	for state in previews:
		panel.dismiss()
		previews[state].call()
		hud._apply_responsive_layout()
		for frame in range(6):
			_expect(panel.size.x == BattleTheme.DETAIL_WIDTH and panel.position.x == target.x - BattleTheme.DETAIL_WIDTH - 16,
				"%s shifts detail boundaries on frame %d: %s" % [state, frame, panel.get_rect()])
			await get_tree().process_frame
		await _capture(viewport, target, state)
		if state == "enemy_detail":
			var reading := panel.get_node("Margin/Stack/Scroll") as ScrollContainer
			panel.enemy_content.get_node("ToggleTraits").pressed.emit()
			await _settle()
			reading.scroll_vertical = int(reading.get_v_scroll_bar().max_value)
			_expect(reading.scroll_vertical > 0, "trait scroll fixture too short")
			panel.dismiss()
			hud.preview_unit(controller.enemy_units[1], true)
			await _settle()
			_expect(reading.scroll_vertical == 0 and not panel.enemy_content.has_node("AttributeTable"),
				"changing enemies carries the previous reading position or expanded stats")
	enemy.enemy_state.intent_plan = previous_plan
	panel.dismiss()


func _capture(viewport: SubViewport, target: Vector2i, state: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture") or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var output := DiagnosticArtifacts.path("screenshots/card_layers/card_layers_%dx%d_%s.png" % [target.x,target.y,state])
	DirAccess.make_dir_recursive_absolute(DiagnosticArtifacts.path("screenshots/card_layers"))
	_expect(viewport.get_texture().get_image().save_png(ProjectSettings.globalize_path(output)) == OK, "screenshot failed")
	print("BATTLE_CARD_LAYERS_CAPTURE: " + output)


func _settle() -> void:
	for i in range(4):
		await get_tree().process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
