extends Node


var _exit_code := 0


func _ready() -> void:
	await _test_mana_recovery_hand_picker()
	await _test_overflow_zone_picker_is_scrollable()
	await _test_continuous_strike_target_picker()
	await _test_guidance_card_detail_rulings()
	await _test_resonance_selection()
	await _test_surface_and_equipment_input()
	if _exit_code == 0:
		print("DRUID_EXPANSION_UI: PASS")
	get_tree().quit(_exit_code)


# This mounts the actual battle scene. It catches a wiring regression where
# Wellspring's runner choice exists but no usable picker is ever presented.
func _test_mana_recovery_hand_picker() -> void:
	var scene := await _new_battle_scene()
	if scene == null:
		return
	var owner := _active_druid(scene)
	if owner == null:
		_fail("mana recovery fixture has an active druid")
		await _free_scene(scene)
		return
	var card := _card_copy("druid_wellspring_return")
	var mana_card := _card_copy("druid_wild_wander")
	owner.hand.append(card)
	owner.add_card_to_mana_zone(mana_card)
	_expect(scene.controller.play_card(owner, card, []), "Wellspring starts its paid recovery action")
	scene.call("_refresh")
	await _frames(3)
	var popup := scene.get("_zone_card_picker") as PopupPanel
	_expect(popup != null and popup.visible, "mana recovery presents the mounted hand picker")
	_expect(_fits_compact_picker(popup), "mana recovery's short picker stays below 80% of the viewport height")
	var picker_list := popup.get("_list") as VBoxContainer if popup != null else null
	# 选牌按钮的文字由牌面绘制，右侧详情和按钮的可访问名称应指向同一张牌。
	var plate: Button
	if picker_list != null:
		for candidate in picker_list.find_children("*", "Button", true, false):
			if candidate.get_meta("card", null) == mana_card:
				plate = candidate
				break
	var caption := plate.find_child("NameLabel", true, false) as Label if plate != null else null
	var detail := popup.find_child("CardInspectionContent", true, false) as CardInspectionContent if popup != null else null
	_expect(plate != null and plate.accessibility_name == "随风入野", "mana recovery button names the wrong instance")
	_expect(caption != null and caption.is_visible_in_tree() and caption.text == "随风入野", "mana recovery picker names the live shuffle card")
	_expect(detail != null and detail.is_visible_in_tree() and detail.title.text == "随风入野", "mana recovery inspection differs from card face")
	if popup != null and picker_list != null:
		popup.call("_on_card_toggled", true, mana_card)
		popup.call("_submit_selection")
		await _frames(3)
		_expect(not popup.visible and owner.hand.has(mana_card) and owner.get_available_mana() == 3, "confirmed recovery returns the selected entity and grants three mana")
	await _free_scene(scene)


func _test_overflow_zone_picker_is_scrollable() -> void:
	var scene := await _new_battle_scene()
	if scene == null:
		return
	var owner := _active_druid(scene)
	if owner == null:
		_fail("overflow picker fixture has an active druid")
		await _free_scene(scene)
		return
	var card := _card_copy("druid_wellspring_return")
	owner.hand.append(card)
	for index in range(20):
		owner.add_card_to_mana_zone(_card_copy("druid_wild_wander"))
	_expect(scene.controller.play_card(owner, card, []), "overflow fixture starts the paid recovery action")
	scene.call("_refresh")
	await _frames(3)
	var popup := scene.get("_zone_card_picker") as PopupPanel
	var scroll := popup.get("_scroll") as ScrollContainer if popup != null else null
	_expect(popup != null and popup.visible and _fits_compact_picker(popup), "overflow picker stays inside its compact viewport budget")
	_expect(scroll != null and scroll.get_v_scroll_bar().max_value > 0.0, "overflow picker exposes a vertical scroll range")
	if scroll != null:
		scroll.scroll_vertical = scroll.get_v_scroll_bar().max_value
		await _frames(2)
		var confirm := _find_button(popup, "确认")
		var scroll_rect := scroll.get_global_rect()
		var popup_rect := Rect2(Vector2.ZERO, Vector2(popup.size))
		_expect(confirm != null and popup_rect.encloses(confirm.get_global_rect()) and confirm.get_global_rect().position.y >= scroll_rect.end.y, "overflow picker keeps its confirmation control visible below the scroll area")
	if popup != null:
		popup.call("_skip_selection")
	await _frames(2)
	await _free_scene(scene)


# This uses the real unit picker and its successor refresh path, so a first
# target cannot accidentally close the second optional strike choice.
func _test_continuous_strike_target_picker() -> void:
	var scene := await _new_battle_scene()
	if scene == null:
		return
	var owner := _active_druid(scene)
	if owner == null:
		_fail("continuous strike fixture has an active druid")
		await _free_scene(scene)
		return
	# 怒潮奔涌按法力与手牌差抽牌，排除场景开局手牌和随机牌序。
	owner.hand.clear()
	owner.draw_pile.clear()
	owner.set_druid_transformed(true)
	owner.gain_temporary_mana(2, {"controller": scene.controller})
	owner.draw_pile.append_array([CardData.new(), CardData.new()])
	var card := _card_copy("druid_wellspring_return")
	owner.hand.append(card)
	var target := scene.controller.enemy_units[0] as BattleUnitState
	if target != null:
		target.is_deployed = true
		target.set_hex_cell(Vector2i(5, 4), scene.controller.map_data)
	_expect(target != null and scene.controller.play_card(owner, card, []), "inverted Wellspring opens its first optional strike")
	scene.call("_refresh")
	await _frames(3)
	var picker := scene.get("_unit_target_picker") as PopupPanel
	_expect(picker != null and picker.visible, "continuous strike presents the mounted target picker")
	_expect(_fits_compact_picker(picker), "continuous strike's three-row picker stays below 80% of the viewport height")
	_expect(picker != null and _has_button(picker, "结束"), "continuous strike picker offers early finish")
	if picker != null and target != null:
		scene.call("_submit_unit_target_choice", target)
		await _frames(3)
		_expect(picker.visible and scene.controller.resolution_runner.has_pending_unit_target_choice(), "after the first strike the successor target picker remains available")
		scene.call("_submit_unit_target_choice", null)
		await _frames(3)
		_expect(not picker.visible and not scene.controller.resolution_runner.has_pending_unit_target_choice(), "ending the sequence dismisses the target picker cleanly")
	await _free_scene(scene)


func _test_guidance_card_detail_rulings() -> void:
	var encyclopedia := CardEncyclopedia.new()
	add_child(encyclopedia)
	await _frames(2)
	var whisper := load("res://resources/cards/druid_spirit_whisper.tres") as CardData
	var wander := load("res://resources/cards/druid_wild_wander.tres") as CardData
	_expect(whisper != null and wander != null, "guidance resources load for the detail panel")
	if whisper != null:
		encyclopedia.show_card(whisper, false)
		_expect(encyclopedia.detail_title.text == "万灵低语" and encyclopedia.detail_rules.text.contains("双词条"), "Whisper upright displays its active-play detailed ruling")
		encyclopedia.show_card(whisper, true)
		_expect(encyclopedia.detail_title.text == "盘根守望" and encyclopedia.detail_rules.text.contains("只洗回一次"), "Whisper inverted displays its shuffle detailed ruling")
	if wander != null:
		encyclopedia.show_card(wander, false)
		_expect(encyclopedia.detail_rules.text.contains("转移"), "Wander upright detail exposes its immunity ruling")
		_expect(encyclopedia.detail_rules.text.contains("每场战斗各可成功检索1次"), "guidance shows both search limits")
		encyclopedia.show_card(wander, true)
		_expect(encyclopedia.detail_rules.text.contains("各列独立"), "Wander inverted detail exposes its lane blocking")
		_expect(encyclopedia.detail_rules.text.contains("检索1次"), "dawn face also explains its search limit")
	encyclopedia.queue_free()
	await _frames(1)


func _test_resonance_selection() -> void:
	var panel := BattlePreplayPanel.new()
	add_child(panel)
	var submissions: Array[Dictionary] = []
	panel.configuration_confirmed.connect(func(config: Dictionary): submissions.append(config))
	for id in [CardIds.DRUID_ELEMENT_INVOCATION, CardIds.DRUID_SPIRIT_PACT]:
		var card := CardRegistry.get_card(id)
		var spec := card.get_preplay_configuration({})
		panel.show_configuration(spec)
		var box := _find_button(panel, "法力共鸣")
		var last := _find_button(panel, spec.options.back())
		_expect(box != null and last != null, "resonance and manual choices visible")
		if box == null or last == null:
			panel._cancel()
			continue
		last.button_pressed = true
		box.button_pressed = true
		for label in spec.options:
			var option := _find_button(panel, label)
			_expect(option != null and option.disabled and option.button_pressed, "resonance marks and locks all options")
		box.button_pressed = false
		_expect(not last.disabled and not last.button_pressed and panel._indices.is_empty(), "cancel clears automatic selection")
		last.button_pressed = true
		box.button_pressed = true
		submissions.clear()
		panel._submit()
		_expect(submissions.size() == 1 and submissions[0].pay_resonance and submissions[0].choice_indices == range(spec.options.size()), "submit all options in card order")
		await _frames(1)
	panel.queue_free()
	await _frames(1)


func _test_surface_and_equipment_input() -> void:
	var scene := await _new_battle_scene()
	var c := scene.controller
	var u := c.current_unit
	var enemy := c.enemy_units[0]
	enemy.set_hex_cell(Vector2i(5, 4), c.map_data)
	enemy.is_deployed = true
	var card := CardRegistry.get_card(CardIds.DRUID_ELEMENT_INVOCATION)
	u.hand.assign([card])
	u.gain_temporary_mana(1)
	scene._select_card(card)
	var panel := scene._preplay_panel
	var box := _find_button(panel, "法力共鸣")
	_expect(box != null, "invocation offers resonance")
	if box != null:
		box.button_pressed = true
		panel._submit()
		scene._handle_card_target(u.cell, u)
		scene._handle_card_target(enemy.cell, enemy)
		_expect(u.current_ap == 10 and scene._get_pending_card_target_type() == CardEnums.TargetType.SINGLE, "two tiles then independent strike")
		scene._handle_card_target(enemy.cell, enemy)
		_expect(u.current_ap == 8 and u.get_available_mana() == 0 and u.discard_pile.has(card), "pay after all targets")
	u.character_state.weapon_equipment = load("res://resources/items/druid_star_firefly.tres")
	var point := Vector2i(3, 4)
	var state := u.get_equipment_runtime_state(u.character_state.weapon_equipment)
	DruidFirefly.place(state, point)
	var action := u.get_equipment_actions({"controller":c})[0]
	scene._on_equipment_action_pressed(u, action.effect, action.action_id)
	_expect(scene.get_map_preview_context().equipment_cells.has(point) and u.cell != point, "show legal swap cells")
	scene._clear_input()
	_expect(state.get_counter("activated", -1) != u.turn_serial, "cancel swap")
	scene._on_equipment_action_pressed(u, action.effect, action.action_id)
	scene.handle_map_click(c.map_data.cell_to_map(point))
	_expect(u.cell == point and scene.input_mode == BattleScene.InputMode.NONE, "click swap cell")
	await _free_scene(scene)


func _new_battle_scene() -> BattleScene:
	var scene := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	add_child(scene)
	await _frames(3)
	# 此处验证选择窗口与后续选择，跳过每段效果的演出等待。
	scene.controller.resolution_runner.timing.enabled = false
	scene.controller.phase = BattleController.Phase.BATTLE
	scene.controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	var owner := _active_druid(scene)
	if owner != null:
		owner.is_deployed = true
		owner.set_hex_cell(Vector2i(4, 4), scene.controller.map_data)
		owner.current_ap = 10
		scene.controller.current_unit = owner
	return scene


func _active_druid(scene: BattleScene) -> BattleUnitState:
	for unit_value in scene.controller.player_units:
		var unit := unit_value as BattleUnitState
		if unit != null and unit.is_druid():
			return unit
	return null


func _card_copy(card_id: String) -> CardData:
	var template := load("res://resources/cards/%s.tres" % card_id) as CardData
	return template.duplicate(true) as CardData if template != null else null


func _has_button(root: Node, fragment: String) -> bool:
	return _find_button(root, fragment) != null


func _find_button(root: Node, fragment: String) -> Button:
	if root is Button and (root as Button).text.contains(fragment):
		return root as Button
	for child in root.get_children():
		var found := _find_button(child, fragment)
		if found != null:
			return found
	return null


func _fits_compact_picker(picker: PopupPanel) -> bool:
	if picker == null:
		return false
	var viewport_height := get_viewport().get_visible_rect().size.y
	return viewport_height > 0.0 and float(picker.size.y) <= viewport_height * 0.8


func _frames(count: int) -> void:
	for _frame in range(count):
		await get_tree().process_frame


func _free_scene(scene: BattleScene) -> void:
	scene.queue_free()
	await _frames(2)


func _expect(condition: bool, label: String) -> void:
	if condition:
		return
	_fail(label)


func _fail(label: String) -> void:
	_exit_code = 1
	push_error("DRUID_EXPANSION_UI: " + label)
