extends Node

var _exit_code := 0

func _ready() -> void:
	_test_reserve_from_both_zones()
	_test_reserve_empty_and_recall()
	_test_mana_damage()
	_test_root_guard()
	_test_root_strike()
	_test_wild_move()
	_test_pounce()
	_test_pounce_mana_changes()
	_test_flying_pounce()
	if _exit_code == 0:
		print("DRUID_COMMON_CARDS: PASS")
	get_tree().quit(_exit_code)

# Must move the chosen physical card, never copy a same-name card or draw.
func _test_reserve_from_both_zones() -> void:
	for zone in ["hand", "discard_pile"]:
		var f := DruidExpansionFixture.make("druid_spirit_reserve", false)
		var owner := f.u as BattleUnitState
		owner.clear_armor({})
		var selected := CardData.new()
		var twin := CardData.new()
		selected.card_name = "同名牌"
		twin.card_name = "同名牌"
		owner.get(zone).append(selected)
		owner.get(zone).append(twin)
		_expect(f.c.play_card(owner, f.card, []), "reserve plays")
		_expect(owner.get_armor_stacks() == 3, "reserve grants three armor before choice")
		var choice = f.c.resolution_runner.get_pending_hand_card_choice()
		_expect(choice != null, "reserve suspends for a zone choice")
		if choice == null:
			continue
		_expect(not choice.get_live_cards().has(f.card), "resolving card cannot select itself")
		var both: Array[CardData] = [selected, twin]
		_expect(not f.c.resolution_runner.submit_hand_card_choice(both), "combined maximum is one")
		var selection: Array[CardData] = [selected]
		_expect(f.c.resolution_runner.submit_hand_card_choice(selection), "selected card accepted")
		_expect(owner.mana_zone.has(selected) and not owner.get(zone).has(selected), "chosen entity moved")
		_expect(owner.get(zone).has(twin) and not owner.mana_zone.has(twin), "same-name sibling untouched")
		_expect(owner.get_available_mana() == 1, "entry immediately generates mana")
		_expect(owner.discard_pile.has(f.card), "reserve itself discards after selection")

func _test_reserve_empty_and_recall() -> void:
	var empty := DruidExpansionFixture.make("druid_spirit_reserve", false)
	empty.u.clear_armor({})
	_expect(empty.c.play_card(empty.u, empty.card, []), "empty reserve plays")
	_expect(empty.u.get_armor_stacks() == 3 and empty.u.discard_pile.has(empty.card), "no candidates still grants armor and completes")
	for count in [0, 1]:
		var f := DruidExpansionFixture.make("druid_spirit_reserve", true)
		var stored := CardData.new()
		f.u.mana_zone.append(stored)
		_expect(f.c.play_card(f.u, f.card, []), "recall plays")
		var selected: Array[CardData] = []
		if count == 1:
			selected.append(stored)
		_expect(f.c.resolution_runner.submit_hand_card_choice(selected), "recall accepts optional selection")
		_expect(f.u.get_available_mana() == count * 2, "recall pays only for actual movement")
		_expect(f.u.hand.has(stored) == (count == 1), "recall preserves entity")
		_expect(f.u.current_ap == 9 and f.u.discard_pile.has(f.card), "recall costs one AP and discards")
	var stale := DruidExpansionFixture.make("druid_spirit_reserve", true)
	var removed := CardData.new()
	stale.u.mana_zone.append(removed)
	stale.c.play_card(stale.u, stale.card, [])
	stale.u.mana_zone.erase(removed)
	var selection: Array[CardData] = [removed]
	_expect(not stale.c.resolution_runner.submit_hand_card_choice(selection), "stale candidate rejected")
	stale.c.resolution_runner.cancel_pending_hand_card_choice()
	_expect(stale.u.get_available_mana() == 0, "stale/cancel cannot generate mana")

func _test_mana_damage() -> void:
	for inverse in [false, true]:
		for mana in [0, 2]:
			var f := DruidExpansionFixture.make("druid_mana_claw", inverse)
			f.u.character_state.character_data.base_intelligence = 4
			f.u.character_state.flat_damage_bonus = 1
			for i in mana:
				f.u.mana_zone.append(CardRegistry.get_card(CardIds.DRUID_BARK))
			var profile: StrikeProfile = f.u.build_strike_profile_object("weapon")
			var expected: int = profile.primary_base_damage + profile.primary_damage_bonus + (2 if inverse else 1) * mana
			var before: int = f.u.get_available_mana()
			var hp: int = f.enemy.get_current_health()
			_expect(f.c.play_card(f.u, f.card, [f.enemy], {"equipment_slot": "weapon"}), "mana damage face plays")
			_expect(hp - f.enemy.get_current_health() == expected, "damage scales with mana zone size")
			_expect(f.u.get_available_mana() == before, "neither face spends mana")
			_expect(f.u.current_ap == (8 if inverse else 9) and f.u.discard_pile.has(f.card), "damage face cost and discard")

func _test_root_guard() -> void:
	var f := DruidExpansionFixture.make("druid_root_guard", false)
	var ally := f.c.player_units[0] as BattleUnitState
	ally.is_deployed = true
	ally.set_hex_cell(Vector2i(3, 4), f.c.map_data)
	ally.clear_armor({})
	f.u.clear_armor({})
	f.u.add_status(DruidRootStatus.new())
	_expect(not f.c.play_card(f.u, f.card, [f.u]), "root guard cannot self-target")
	_expect(f.u.current_ap == 10, "illegal self-target does not pay")
	_expect(f.c.play_card(f.u, f.card, [ally]), "root guard selects another ally")
	_expect(ally.has_status("druid_root") and ally.get_armor_stacks() == 2, "newly rooted ally immediately benefits")
	_expect(f.u.get_armor_stacks() == 2 and f.u.get_available_mana() == 0, "already rooted self benefits without gaining mana")
	var far := DruidExpansionFixture.make("druid_root_guard", false)
	var far_ally := far.c.player_units[0] as BattleUnitState
	far_ally.is_deployed = true
	far_ally.set_hex_cell(Vector2i(0, 0), far.c.map_data)
	far_ally.clear_armor({})
	far_ally.add_status(DruidRootStatus.new())
	_expect(far.c.play_card(far.u, far.card, [far.enemy]), "root guard selects an enemy")
	_expect(far.enemy.has_status("druid_root") and far_ally.get_armor_stacks() == 2, "global rooted allies benefit when target is hostile")

func _test_root_strike() -> void:
	for rooted in [false, true]:
		for mode in ["normal", "kill", "armor"]:
			var f := DruidExpansionFixture.make("druid_root_guard", true)
			if rooted:
				f.enemy.add_status(DruidRootStatus.new())
			if mode == "kill":
				f.enemy.set_current_health(1)
			elif mode == "armor":
				f.enemy.gain_armor(100, {})
			var hp: int = f.enemy.get_current_health()
			var profile: StrikeProfile = f.u.build_strike_profile_object("weapon")
			var expected := profile.primary_base_damage + profile.primary_damage_bonus + (7 if rooted else 0)
			var preview := BattleDamagePreview.single({"controller": f.c, "user": f.u, "card": f.card, "equipment_slot": "weapon"}, f.enemy)
			_expect(f.c.play_card(f.u, f.card, [f.enemy], {"equipment_slot": "weapon"}), "root strike plays")
			_expect(f.u.get_available_mana() == 0, "root strike never grants mana, including kill/absorb")
			_expect(preview != null and preview.health == f.enemy.get_current_health(), "root strike preview matches the hit")
			if mode == "normal":
				_expect(hp - f.enemy.get_current_health() == expected, "root snapshot determines damage")
				_expect(f.enemy.has_status("druid_root"), "living target retains or gains root")
			elif mode == "kill":
				_expect(not f.enemy.is_alive(), "strike kills low-health target")
			elif mode == "armor":
				_expect(f.enemy.get_current_health() == hp, "armor absorbs all health damage")
				_expect(f.enemy.has_status("druid_root"), "armor does not prevent applying root")

func _movement_fixture(inverse: bool) -> Dictionary:
	var f := DruidExpansionFixture.make("druid_wild_pounce", inverse)
	f.c.map_data = BattleMapData.new()
	f.c.battle_objects.clear()
	f.c.surface_state = BattleSurfaceState.new()
	f.c.surface_state.setup(f.c.map_data)
	for unit in f.c.units:
		unit.is_deployed = unit == f.u or unit == f.enemy
	f.enemy.set_hex_cell(Vector2i(7, 4), f.c.map_data)
	return f

func _test_wild_move() -> void:
	for landing in [Vector2i(4, 4), Vector2i(6, 4)]:
		var f := _movement_fixture(false)
		_expect(f.card.effect.get_area_target_cells({"controller": f.c, "user": f.u, "card": f.card}).has(landing), "wild move previews zero/two steps")
		_expect(f.c.play_card(f.u, f.card, [landing]), "wild move plays")
		_expect(f.u.cell == landing and f.u.druid_transformed, "wild move follows path then transforms")
		_expect(f.u.current_ap == 9 and f.u.get_available_mana() == 0, "wild move costs only card AP and grants no mana")
		_expect(f.u.discard_pile.has(f.card), "wild move discards")
	var blocked := _movement_fixture(false)
	_expect(not blocked.c.play_card(blocked.u, blocked.card, [Vector2i(7, 4)]), "occupied or beyond-two-step landing rejected")
	_expect(blocked.u.current_ap == 10 and not blocked.u.druid_transformed, "invalid move neither pays nor transforms")
	var lethal := _movement_fixture(false)
	lethal.u.clear_armor({})
	lethal.u.set_current_health(1)
	lethal.c.surface_state.create_advanced_surface(Vector2i(5, 4), BattleSurfaceState.Element.LAVA, 1)
	_expect(lethal.c.play_card(lethal.u, lethal.card, [Vector2i(6, 4)]), "wild move into lava submits")
	_expect(not lethal.u.is_alive() and not lethal.u.druid_transformed and lethal.u.cell == Vector2i(5, 4), "lethal path stops before transformation")

func _test_pounce() -> void:
	for mana in [0, 1]:
		var f := _movement_fixture(true)
		f.u.gain_mana(mana)
		var target_cell := Vector2i(7, 4) if mana == 0 else Vector2i(9, 4)
		var landing := target_cell + Vector2i.LEFT
		f.enemy.set_hex_cell(target_cell, f.c.map_data)
		var context := {"controller": f.c, "user": f.u, "card": f.card, "equipment_slot": "weapon", "pay_resonance":mana > 0}
		var line: Dictionary = f.card.effect.preview_charge(context, target_cell)
		_expect(line.path.back() == landing and line.cells.has(target_cell), "ordinary pounce stops at contact")
		_expect(f.u.get_available_mana() == mana and f.u.current_ap == 10 and f.u.cell == Vector2i(4, 4), "pounce preview is pure")
		var profile: StrikeProfile = f.u.build_strike_profile_object("weapon")
		var expected := profile.primary_base_damage + profile.primary_damage_bonus + (3 if mana == 1 else 0)
		var hp: int = f.enemy.get_current_health()
		_expect(f.c.play_card(f.u, f.card, [target_cell], {"equipment_slot": "weapon", "pay_resonance":mana > 0}), "pounce plays")
		_expect(f.u.cell == landing and f.u.current_ap == 8 and f.u.get_available_mana() == 0, "pounce payment and destination")
		_expect(hp - f.enemy.get_current_health() == expected, "pounce +3 only, no warrior long-charge bonus")
		_expect(f.u.discard_pile.has(f.card), "pounce discards")

func _test_pounce_mana_changes() -> void:
	var f := _movement_fixture(true)
	f.u.gain_mana(1)
	f.enemy.set_hex_cell(Vector2i(9, 4), f.c.map_data)
	var context := {"controller": f.c, "user": f.u, "card": f.card, "pay_resonance":true}
	_expect(f.card.effect.preview_charge(context, f.enemy.cell).cells.has(f.enemy.cell), "mana permits distant target before selection")
	f.u.clear_mana()
	_expect(not f.c.play_card(f.u, f.card, [f.enemy.cell], {"pay_resonance":true}), "lost mana revalidates distant target before AP payment")
	_expect(f.u.current_ap == 10 and f.u.hand.has(f.card), "invalidated pounce does not consume card or AP")

func _test_flying_pounce() -> void:
	var f := _movement_fixture(true)
	f.u.character_state.weapon_equipment = load("res://resources/items/druid_rise_eagle.tres") as EquipmentData
	f.u.equipment_runtime_states.clear()
	f.u.gain_mana(1)
	_expect(f.u.is_flying(), "real eagle fixture flies")
	var landing := Vector2i(6, 4)
	var context := {"controller": f.c, "user": f.u, "card": f.card, "equipment_slot": "weapon"}
	_expect(f.card.effect.preview_charge(context, f.enemy.cell).path.back() == landing, "flight still obeys ordinary charge")
	var hp: int = f.enemy.get_current_health()
	_expect(f.c.play_card(f.u, f.card, [f.enemy.cell], {"equipment_slot": "weapon", "pay_resonance":true}), "flying pounce submits")
	_expect(f.u.cell == landing, "flying pounce stops before enemy")
	_expect(f.enemy.get_current_health() < hp and f.u.current_ap == 8 and f.u.get_available_mana() == 0, "flying pounce pays once and strikes")
	var occupied := _movement_fixture(true)
	occupied.u.character_state.weapon_equipment = load("res://resources/items/druid_rise_eagle.tres") as EquipmentData
	occupied.u.equipment_runtime_states.clear()
	_expect(not occupied.c.play_card(occupied.u, occupied.card, [occupied.enemy], {"landing_cell": occupied.enemy.cell}), "flight still forbids occupied final landing")

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_exit_code = 1
		push_error("DRUID_COMMON_CARDS: FAIL " + message)
