extends Node

const BOTTLE_PATH := "res://resources/cards/ranger_exotic_bottle.tres"

var _exit_code := 0

func _ready() -> void:
	await _test_live_scene_choice_cancel_and_submit()
	_test_inventory_and_damage()
	_test_actual_range()
	print("RANGER_BOTTLE_DIAG: completed")
	get_tree().quit(_exit_code)

func _test_live_scene_choice_cancel_and_submit() -> void:
	var packed := load("res://scenes/battle_scene.tscn") as PackedScene
	if packed == null:
		_fail("live UI: battle scene missing")
		return
	var scene := packed.instantiate() as BattleScene
	scene.animate_effects = false
	add_child(scene)
	for _frame in range(5):
		await get_tree().process_frame
	var c := scene.controller
	var r := _find_ranger(c)
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = r
	r.current_ap = 9
	r.is_deployed = true
	r.set_hex_cell(Vector2i(1, 3), c.map_data)
	_seed_residue(c, r.cell, BattleSurfaceState.Element.FIRE)
	var cancel_card := _hand_card(r)
	scene._select_card(cancel_card)
	await get_tree().process_frame
	if not scene._ranger_blend_popup.visible or scene._ranger_blend_popup.title != "异域爆瓶：选择载荷":
		_fail("live UI: bottle load popup did not open")
	else:
		var cancel := _popup_button(scene._ranger_blend_list, "取消")
		if cancel == null:
			_fail("live UI: recipe cancel button was not displayed")
		else:
			cancel.emit_signal("pressed")
			await get_tree().process_frame
		if scene._ranger_blend_popup.visible or scene._ranger_recipe_card != null or scene.pending_card != null or r.current_ap != 9:
			_fail("live UI: cancel mutated pending state, collection, or AP")
	var submit_card := _hand_card(r)
	scene._select_card(submit_card)
	await get_tree().process_frame
	var option := _first_popup_option(scene._ranger_blend_list)
	if option == null:
		_fail("live UI: no clickable payload option")
	else:
		option.emit_signal("pressed")
		await get_tree().process_frame
		if scene.input_mode != BattleScene.InputMode.CARD_TARGET:
			_fail("live UI: payload confirmation did not continue to AREA targeting")
		else:
			scene._handle_card_target(Vector2i(4, 3), null)
			if submit_card in r.hand or r.current_ap != 7:
				_fail("live UI: AREA submission did not execute exactly once")
	var hidden_card := _hand_card(r)
	scene._select_card(hidden_card)
	await get_tree().process_frame
	scene._ranger_blend_popup.hide()
	await get_tree().process_frame
	if scene._ranger_recipe_card != null or scene.pending_card != null:
		_fail("live UI: popup hide left a pending bottle recipe")
	scene.queue_free()


func _popup_button(list: VBoxContainer, text: String) -> Button:
	for child in list.get_children():
		var button := child as Button
		if button != null and button.text == text:
			return button
	return null


func _first_popup_option(list: VBoxContainer) -> Button:
	for child in list.get_children():
		var button := child as Button
		if button != null and button.text != "取消":
			return button
	return null

func _test_inventory_and_damage() -> void:
	for count in range(3):
		var f := _fixture(Vector2i(1, 3), Vector2i(4, 3))
		# 隔离样例地图的水格减伤，单独核对载荷直伤和火焰生成伤害。
		f.c.surface_state.clear()
		var adjacent: BattleUnitState = f.c.enemy_units[1]
		adjacent.is_deployed = true
		adjacent.set_hex_cell(Vector2i(5, 3), f.c.map_data)
		var payload: Array = []
		if count >= 1:
			payload.append(BattleSurfaceState.Element.FIRE)
			f.r.ranger_state.add_element(BattleSurfaceState.Element.FIRE)
		if count >= 2:
			payload.append(BattleSurfaceState.Element.WATER)
			f.r.ranger_state.add_element(BattleSurfaceState.Element.WATER)
		var bonus: int = f.r.get_damage_bonus({"controller": f.c, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE})
		var center_hp: int = f.e.get_current_health()
		var adjacent_hp: int = adjacent.get_current_health()
		var card := _hand_card(f.r)
		if not f.c.play_card(f.r, card, [f.e.cell], {"bottle_payload": payload}):
			_fail("inventory %d: valid play rejected" % count)
			continue
		# 先火后水会在中心生成蒸汽，周围不再铺火。
		var center_damage := 10 + count * 2 + bonus + (2 if count >= 1 else 0)
		var adjacent_damage := 6 + count * 2 + bonus + (2 if count == 1 else 0)
		if center_hp - f.e.get_current_health() != center_damage or adjacent_hp - adjacent.get_current_health() != adjacent_damage:
			_fail("inventory %d: center %d/%d adjacent %d/%d" % [count, center_hp - f.e.get_current_health(), center_damage, adjacent_hp - adjacent.get_current_health(), adjacent_damage])
		if f.r.ranger_state.get_element_total() != 0:
			_fail("inventory %d: selected elements not consumed" % count)
		if count == 0 and f.c.surface_state.get_element(f.e.cell) != BattleSurfaceState.Element.NONE:
			_fail("zero elements unexpectedly changed surface")

func _test_actual_range() -> void:
	var f := _fixture(Vector2i(1, 3), Vector2i(6, 3))
	var card := _hand_card(f.r)
	var extra := {"bottle_payload": [], "equipment_slot": "paired"}
	var ap: int = f.r.current_ap
	if f.c.can_preview_card_targets(f.r, card, [f.e.cell], "paired", CardEnums.CardPlayMode.NORMAL, extra) or f.c.play_card(f.r, card, [f.e.cell], extra):
		_fail("range: out-of-range target accepted")
	if f.r.current_ap != ap or not f.r.hand.has(card):
		_fail("range: rejected selection consumed card or AP")
	var boundary := Vector2i(5, 3)
	if not f.c.can_preview_card_targets(f.r, card, [boundary], "paired", CardEnums.CardPlayMode.NORMAL, extra) or not f.c.play_card(f.r, card, [boundary], extra):
		_fail("range: boundary target rejected")

func _fixture(ranger_cell: Vector2i, enemy_cell: Vector2i) -> Dictionary:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true) as BattleScenario
	var c := BattleController.new()
	c.setup(scenario)
	var r := _find_ranger(c)
	var e: BattleUnitState = c.enemy_units[0]
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = r
	r.current_ap = 9
	r.turn_serial = 1
	r.is_deployed = true
	e.is_deployed = true
	r.set_hex_cell(ranger_cell, c.map_data)
	e.set_hex_cell(enemy_cell, c.map_data)
	_set_weapon(r, "ranger_dagger_crossbow")
	return {"c": c, "r": r, "e": e}

func _find_ranger(c: BattleController) -> BattleUnitState:
	for unit in c.player_units:
		if unit.is_ranger():
			return unit
	return null

func _hand_card(r: BattleUnitState) -> CardData:
	var card := (load(BOTTLE_PATH) as CardData).duplicate(true) as CardData
	r.hand.append(card)
	return card

func _seed_residue(c: BattleController, cell: Vector2i, element: int) -> void:
	c.surface_state.add_residue(cell, element, c.battle_round)

func _set_weapon(r: BattleUnitState, name: String) -> void:
	r.character_state.weapon_equipment = load("res://resources/items/%s.tres" % name) as EquipmentData
	r.character_state.weapon_face = 0
	r.equipment_runtime_states.clear()

func _wind_action(c: BattleController, r: BattleUnitState, direction: int) -> bool:
	var action_id := "wind_%d" % direction
	for action in r.get_equipment_actions({"controller": c, "unit": r, "phase": "battle"}):
		if str(action.get("action_id", "")) == action_id:
			var effect := action.get("effect") as EquipmentEffect
			return effect != null and effect.activate(r, action.get("root") as EquipmentData, action.get("component") as EquipmentData, action.get("runtime") as EquipmentRuntimeState, {"controller": c, "unit": r, "equipment_action_id": action_id, "phase": "battle"})
	return false

func _fail(message: String) -> void:
	_exit_code = 1
	push_error("RANGER_BOTTLE_DIAG: " + message)
	print("ERROR: " + message)
