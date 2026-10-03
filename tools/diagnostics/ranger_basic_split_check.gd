extends Node

class StrikePositionObserver extends StatusEffect:
	var target: BattleUnitState
	var observed_cell := BattleHexGrid.INVALID_CELL
	func on_after_strike(_unit: BattleUnitState, _context: Dictionary = {}) -> void:
		observed_cell = target.cell

var _exit_code := 0


func _ready() -> void:
	_test_melee_cost_and_range()
	_test_ranged_followup()
	_test_starter()
	_test_blocked_push_and_catalog()
	await _test_live_discard_cancel()
	print("RANGER_BASIC_SPLIT: completed")
	get_tree().quit(_exit_code)


func _test_melee_cost_and_range() -> void:
	var f := _fixture()
	var card := _hand(f.r, &"ranger_015")
	var filler := _hand(f.r, &"ranger_014")
	f.r.ranger_state.combo_window_open = true
	_expect(not f.c.play_card(f.r, card, [f.e], {"ordered_discard_cards": []}, CardEnums.CardPlayMode.COMBO), "empty discard must not buy melee combo with AP")
	_expect(f.r.current_ap == 9 and f.r.hand.has(card), "rejected combo leaves AP and source card unchanged")
	_expect(not f.c.play_card(f.r, card, [f.e], {"ordered_discard_cards": [card]}, CardEnums.CardPlayMode.COMBO), "source card cannot pay its own discard cost")
	_expect(f.c.play_card(f.r, card, [f.e], {"ordered_discard_cards": [filler]}, CardEnums.CardPlayMode.COMBO), "selected discard enables melee combo")
	_expect(f.r.current_ap == 9 and f.r.discard_pile.has(filler) and f.r.ranger_state.combo_points == 1, "melee combo pays one card, not AP, and increments combo")
	var paid := _fixture()
	var normal := _hand(paid.r, &"ranger_015")
	_expect(paid.c.play_card(paid.r, normal, [paid.e]), "melee can decline combo and pay normally without other cards")
	_expect(paid.r.current_ap == 7, "normal melee costs two AP")
	var distant := _fixture()
	distant.e.set_hex_cell(Vector2i(4, 3), distant.c.map_data)
	var restricted := _hand(distant.r, &"ranger_015")
	_expect(not distant.c.play_card(distant.r, restricted, [distant.e], {"equipment_slot": "paired"}), "melee card cannot use crossbow to reach a distant target")


func _test_ranged_followup() -> void:
	var card := CardRegistry.get_card(&"ranger_024")
	_expect(card != null, "new ranged basic resolves through stable ID")
	if card == null:
		return
	for free in [false, true]:
		var f := _fixture()
		var shot := _hand(f.r, &"ranger_024")
		f.r.ranger_state.combo_window_open = true
		_expect(not shot.combo_conditions[0].can_pay({"user": f.r}), "fresh turn has no melee prerequisite")
		if free:
			f.e.gain_armor(99)
			var health: int = f.e.get_current_health()
			f.c.perform_strike(f.r, f.e, null, "setup melee", "weapon")
			f.c.resolve_effect_queue()
			_expect(f.e.get_current_health() == health, "setup strike is absorbed by armor")
			_expect(shot.combo_conditions[0].can_pay({"user": f.r}), "zero-damage melee still enables ranged combo")
		# Different enemy is legal: the prerequisite records a strike, not its target.
		var target: BattleUnitState = f.c.enemy_units[1]
		target.is_deployed = true
		target.set_hex_cell(Vector2i(3, 3), f.c.map_data)
		target.gain_armor(99)
		var start: Vector2i = target.cell
		var observer := StrikePositionObserver.new()
		observer.status_id = "split_strike_observer"
		observer.stacks = 1
		observer.target = target
		f.r.add_status(observer)
		var mode := CardEnums.CardPlayMode.COMBO if free else CardEnums.CardPlayMode.NORMAL
		_expect(f.c.play_card(f.r, shot, [target], {}, mode), "ranged shot plays in mode %d" % mode)
		_expect(f.r.current_ap == (9 if free else 7), "ranged mode pays correct AP")
		_expect(observer.observed_cell == start, "after-strike listeners finish before knockback")
		_expect(f.c.map_data.get_distance(start, target.cell) == 1 and f.c.map_data.get_distance(f.r.cell, target.cell) > f.c.map_data.get_distance(f.r.cell, start), "shot pushes surviving target away one hex even through armor")
		_expect(f.r.ranger_state.combo_points == (1 if free else 0), "only combo shot increases counter")
		f.r.ranger_state.start_turn(2)
		_expect(not shot.combo_conditions[0].can_pay({"user": f.r}), "melee prerequisite resets next own turn")
		f.c.perform_strike(f.r, f.e, null, "setup next battle", "weapon")
		f.c.resolve_effect_queue()
		f.r.ranger_state.reset_for_battle()
		_expect(not shot.combo_conditions[0].can_pay({"user": f.r}), "melee prerequisite cannot carry into another battle")
	var ranged_only := _fixture()
	ranged_only.c.perform_strike(ranged_only.r, ranged_only.e, null, "setup ranged", "paired")
	ranged_only.c.resolve_effect_queue()
	_expect(not card.combo_conditions[0].can_pay({"user": ranged_only.r}), "ranged strikes cannot enable their own combo")
	var lethal := _fixture()
	lethal.e.set_current_health(1)
	var old_cell: Vector2i = lethal.e.cell
	_expect(lethal.c.play_card(lethal.r, _hand(lethal.r, &"ranger_024"), [lethal.e]), "lethal ranged shot plays")
	_expect(not lethal.e.is_alive() and lethal.e.cell == old_cell, "dead target is not pushed")
	var closed := _fixture()
	var gated := _hand(closed.r, &"ranger_024")
	closed.r.ranger_state.combo_window_open = true
	_expect(not closed.c.play_card(closed.r, gated, [closed.e], {}, CardEnums.CardPlayMode.COMBO) and closed.r.current_ap == 9, "no melee means actual combo play rejects before payment")


func _test_blocked_push_and_catalog() -> void:
	var f := _fixture()
	var shot := _hand(f.r, &"ranger_024")
	if shot == null:
		return
	# A one-row corridor has one farther cell, occupied by a living blocker.
	f.c.map_data.grid_rows = 1
	f.c.map_data.grid_columns = 3
	f.r.set_hex_cell(Vector2i(0, 0), f.c.map_data)
	f.e.set_hex_cell(Vector2i(1, 0), f.c.map_data)
	var blocker: BattleUnitState = f.c.enemy_units[1]
	blocker.is_deployed = true
	blocker.set_hex_cell(Vector2i(2, 0), f.c.map_data)
	var health: int = f.e.get_current_health()
	_expect(f.c.play_card(f.r, shot, [f.e]), "blocked knockback does not prevent shot")
	_expect(f.e.get_current_health() < health and f.e.cell == Vector2i(1, 0), "blocked target takes damage without moving through a unit")
	var catalog := load("res://resources/card_catalog.tres") as CardCatalog
	var matches := catalog.query(CardEnums.CardClass.RANGER, CardEnums.Rarity.BASIC, "衔尾射击")
	_expect(matches.size() == 1 and matches[0].card_id == &"ranger_024", "new ranged basic is discoverable in encyclopedia")


func _test_live_discard_cancel() -> void:
	var scene := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	add_child(scene)
	for _frame in range(3):
		await get_tree().process_frame
	var controller := scene.controller
	var ranger: BattleUnitState
	for unit in controller.player_units:
		if unit.is_ranger():
			ranger = unit
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.current_unit = ranger
	ranger.is_deployed = true
	ranger.current_ap = 9
	ranger.hand.clear()
	ranger.ranger_state.combo_window_open = true
	var card := _hand(ranger, &"ranger_015")
	var filler := _hand(ranger, &"ranger_014")
	scene._select_card_with_mode(card, CardEnums.CardPlayMode.COMBO)
	_expect(scene._ordered_discard_popup.visible, "melee combo opens real discard selection")
	var confirm := _find_button(scene._ordered_discard_popup, "确认")
	var cancel := _find_button(scene._ordered_discard_popup, "取消")
	_expect(confirm != null and confirm.disabled, "cannot confirm combo with no discard selected")
	_expect(cancel != null, "discard UI provides cancellation")
	if cancel != null:
		cancel.emit_signal("pressed")
	await get_tree().process_frame
	_expect(ranger.current_ap == 9 and ranger.hand.has(card) and ranger.hand.has(filler) and ranger.ranger_state.combo_points == 0, "cancel preserves AP, hand and combo count")
	scene.queue_free()
	await get_tree().process_frame


func _find_button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text.begins_with(text):
		return root as Button
	for child in root.get_children():
		var button := _find_button(child, text)
		if button != null:
			return button
	return null


func _test_starter() -> void:
	var starter := (load("res://resources/characters/battle_ranger_state.tres") as CharacterState).duplicate(true) as CharacterState
	var counts := {}
	var unit := BattleUnitState.new()
	unit.setup_player(1, starter, 16)
	unit._prepare_deck(starter.deck, RandomNumberGenerator.new(), 0)
	for card in unit.draw_pile:
		counts[card.card_id] = int(counts.get(card.card_id, 0)) + 1
	_expect(counts == {&"ranger_015": 3, &"ranger_024": 2, &"ranger_018": 2, &"ranger_014": 1}, "starter expands to 3 melee, 2 ranged, 2 shadow, 1 inspiration")


func _fixture() -> Dictionary:
	var controller := BattleController.new()
	controller.setup((load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true))
	var ranger: BattleUnitState
	for unit in controller.player_units:
		if unit.is_ranger():
			ranger = unit
	var enemy: BattleUnitState = controller.enemy_units[0]
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.current_unit = ranger
	ranger.current_ap = 9
	ranger.turn_serial = 1
	ranger.is_deployed = true
	ranger.hand.clear()
	enemy.is_deployed = true
	ranger.set_hex_cell(Vector2i(1, 3), controller.map_data)
	enemy.set_hex_cell(Vector2i(2, 3), controller.map_data)
	return {"c": controller, "r": ranger, "e": enemy}


func _hand(unit: BattleUnitState, id: StringName) -> CardData:
	var card := CardRegistry.get_card(id)
	unit.hand.append(card)
	return card


func _expect(value: bool, message: String) -> void:
	if not value:
		_exit_code = 1
		push_error("RANGER_BASIC_SPLIT: " + message)
