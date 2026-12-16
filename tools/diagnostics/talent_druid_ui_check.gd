extends Node

var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("TALENT_DRUID_UI: FAIL " + label)


func _ready() -> void:
	var scene := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	add_child(scene)
	for i in 3:
		await get_tree().process_frame
	var c := scene.controller
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.resolution_runner.timing.enabled = false
	for member in c.player_units:
		if member.is_druid():
			c.current_unit = member
	var u := c.current_unit
	u.is_deployed = true
	u.set_hex_cell(Vector2i(4, 4), c.map_data)
	u.hand.clear()
	u.draw_pile.clear()
	u.discard_pile.clear()
	u.current_ap = 2
	u.turn_serial = 1
	u.character_state.learned_talents = PackedStringArray(["unity"])
	var card := CardRegistry.get_card(CardIds.DRUID_MOONLIT_MEND)
	u.hand.append(card)
	u.gain_temporary_mana(1)
	scene._select_card(card)
	var popup := scene._play_choice_popup
	var choices := scene._play_choice_list
	_check(popup.visible and choices.get_child_count() == 2, "two faces")
	var inverse := choices.get_child(1) as Button
	_check(inverse.text.contains("暗月") and inverse.text.contains("2 AP"), "inverse price")
	inverse.pressed.emit()
	await get_tree().process_frame
	var panel := scene._preplay_panel
	_check(panel.visible and panel._list.get_child(1).text.contains("临时法力 1"), "resonance forecast")
	panel._list.get_child(1).button_pressed = true
	panel._submit()
	_check(scene.pending_extra_context.get("pay_resonance", false) and scene.pending_extra_context.get("druid_orientation", -1) == 1, "choice persists to targeting")
	scene._clear_input()
	_check(u.current_ap == 2 and u.get_available_mana() == 1 and not u.is_druid_transformed(), "cancel is pure")
	u.character_state.learned_talents = PackedStringArray(["burn_forest"])
	u.current_ap = 0
	for i in 20:
		u.add_card_to_mana_zone(CardData.new())
	scene._select_card(card)
	var picker := choices.get_child(0) as OptionButton
	_check(picker != null and picker.item_count == 21 and popup.visible, "all fuel choices on zero AP")
	if picker != null:
		picker.select(20)
		picker.item_selected.emit(20)
		var confirm := choices.get_child(1) as Button
		_check(not confirm.disabled, "confirm enabled")
		confirm.pressed.emit()
		panel._submit()
		_check(u.mana_zone.size() == 20 and scene.pending_extra_context.get("burn_card") == u.mana_zone.back(), "selecting fuel does not spend")
		scene._clear_input()
	u.character_state.learned_talents = PackedStringArray(["orbit"])
	u.current_ap = 3
	var moon := CardRegistry.get_card(CardIds.DRUID_VERDANT_STRIKE)
	var dawn := CardRegistry.get_card(CardIds.DRUID_ROOTED_INSIGHT)
	u.hand.append(moon)
	u.draw_pile.append(dawn)
	scene._select_card(moon)
	scene._refresh()
	for i in 3:
		await get_tree().process_frame
	var zone = scene._zone_card_picker
	_check(zone.visible and u.is_druid_transformed(), "mandatory change before optional picker")
	if zone.visible:
		zone._browse_zone("draw")
		var choice := c.resolution_runner.get_pending_hand_card_choice() as BattleCardChoiceState
		_check(choice != null and choice.get_meta("guidance_search", {}).get("viewed", false), "deck search registered")
		zone._cancel_selection()
		_check(not c.is_resolving_actions() and u.is_druid_transformed() and not u.hand.has(dawn), "skip cannot reverse paid action")
	scene.queue_free()
	await get_tree().process_frame
	print("TALENT_DRUID_UI: %d failures" % failures)
	get_tree().quit(failures)
