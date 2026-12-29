extends Node

var failures := 0

func _ready() -> void:
	_test_transfer_traps()
	_test_shadow_passage()
	_test_shadow_secondary_body()
	_test_movement_metadata()
	_test_rooted_card_submission()
	_test_rooted_card_tags()
	print("TRANSFER_RULES: %d failures" % failures)
	get_tree().quit(1 if failures else 0)

func _test_transfer_traps() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var mover: BattleUnitState = f.u
	var owner: BattleUnitState = f.e
	c.battle_objects.clear()
	mover.set_hex_cell(Vector2i(2, 4), c.map_data)
	owner.set_hex_cell(Vector2i(4, 3), c.map_data)
	owner.trap_limit_modifier = 3
	var snare := c.trap_controller.place_movement_trap(owner, Vector2i(4, 4), BattleObjectDefinition.Kind.SNARE_TRAP)
	_expect(snare != null and c.apply_transfer_to_cell(mover, Vector2i(6, 4), "测试转移"), "transfer crosses trigger area")
	_expect(snare.is_active() and not mover.has_status("ranger_rooted"), "only transfer destination triggers")
	_expect(c.apply_transfer_to_cell(mover, Vector2i(5, 4), "测试转移"), "transfer enters trigger area")
	_expect(not snare.is_active() and mover.cell == Vector2i(4, 4) and mover.has_status("ranger_rooted"), "snare pulls on arrival")
	var g := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	c = g.c
	mover = g.u
	owner = g.e
	c.battle_objects.clear()
	mover.set_hex_cell(Vector2i(2, 4), c.map_data)
	owner.set_hex_cell(Vector2i(4, 3), c.map_data)
	owner.trap_limit_modifier = 3
	var wall := c.spawn_battle_object(BattleObjectDefinition.Kind.UNSTABLE_PILLAR, Vector2i(3, 4))
	var shock := c.trap_controller.place_movement_trap(owner, Vector2i(4, 4), BattleObjectDefinition.Kind.SHOCK_TRAP)
	_expect(wall != null and shock != null, "transfer fixture places obstacle and landing trap")
	_expect(c.apply_transfer_to_cell(mover, Vector2i(4, 4), "测试转移"), "transfer crosses obstacle")
	_expect(mover.cell == Vector2i(4, 4) and not shock.is_active() and mover.has_status("stun"), "transfer triggers landing shock trap")

func _test_shadow_passage() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var ranger: BattleUnitState = c.player_units[1]
	var enemy: BattleUnitState = f.e
	c.battle_objects.clear()
	ranger.set_hex_cell(Vector2i(2, 4), c.map_data)
	ranger.is_deployed = true
	ranger.current_ap = 10
	ranger.ranger_state.combo_points = 5
	c.current_unit = ranger
	enemy.set_hex_cell(Vector2i(4, 3), c.map_data)
	var wall := c.spawn_battle_object(BattleObjectDefinition.Kind.UNSTABLE_PILLAR, Vector2i(3, 4))
	enemy.trap_limit_modifier = 3
	var shock := c.trap_controller.place_movement_trap(enemy, Vector2i(4, 4), BattleObjectDefinition.Kind.SHOCK_TRAP)
	var card := CardRegistry.get_card(CardIds.RANGER_SHADOW_PASSAGE)
	ranger.hand.assign([card])
	_expect(wall != null and c.play_card(ranger, card, [Vector2i(4, 4)]), "shadow passage plays over obstacle")
	_expect(ranger.cell == Vector2i(4, 4) and ranger.is_stealthed(), "shadow passage reaches target and enters stealth")
	_expect(shock != null and not shock.is_active() and ranger.has_status("stun"), "shadow passage triggers landing shock trap")

func _expect(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)


func _test_movement_metadata() -> void:
	var shadow := CardRegistry.get_card(CardIds.RANGER_SHADOW_PASSAGE)
	var wander := load("res://resources/cards/druid_wild_wander.tres") as CardData
	var submerge := load("res://resources/cards/monster_cards/submerge.tres") as CardData
	_expect(shadow.get_movement_kind() == &"transfer", "shadow passage exposes transfer kind")
	_expect(wander.get_movement_kind({"druid_orientation": CardEnums.DruidOrientation.UPRIGHT}) == &"transfer", "upright wander exposes transfer kind")
	_expect(wander.get_movement_kind({"druid_orientation": CardEnums.DruidOrientation.INVERTED}) == &"", "inverted wander is not classified as transfer")
	_expect(submerge.get_movement_kind() == &"transfer", "submerge exposes transfer kind")


func _test_shadow_secondary_body() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var ranger: BattleUnitState = c.player_units[1]
	var foe: BattleUnitState = f.u
	c.battle_objects.clear()
	c.player_units.erase(foe)
	c.enemy_units.append(foe)
	foe.faction = BattleUnitState.Faction.ENEMY
	foe.is_deployed = true
	foe.set_hex_cell(Vector2i(6, 3), c.map_data)
	var slime := load("res://resources/items/druid_double_slime.tres") as EquipmentData
	foe.character_state.weapon_equipment = slime
	foe.equipment_runtime_states.clear()
	var runtime := foe.get_equipment_runtime_state(slime)
	DruidGuardian.deploy(foe, runtime)
	var guard := runtime.get_data("guardian") as DruidGuardian
	guard.set_hex_cell(Vector2i(4, 3), c.map_data)
	c.enemy_units.append(guard)
	f.e.set_hex_cell(Vector2i(7, 4), c.map_data)
	ranger.set_hex_cell(Vector2i(2, 4), c.map_data)
	ranger.is_deployed = true
	ranger.current_ap = 10
	ranger.ranger_state.combo_points = 0
	c.current_unit = ranger
	var landing := Vector2i(4, 4)
	var card := CardRegistry.get_card(CardIds.RANGER_SHADOW_PASSAGE)
	ranger.hand.assign([card])
	_expect(BattleHexGrid.distance(foe.cell, landing) > 1 and BattleHexGrid.distance(Vector2i(4, 3), landing) == 1, "fixture uses adjacent independent guardian only")
	_expect(c.can_preview_card_targets(ranger, card, [landing], "", CardEnums.CardPlayMode.NORMAL, {}), "independent guardian makes low-combo landing legal in preview")
	_expect(c.play_card(ranger, card, [landing]) and ranger.cell == landing, "low-combo passage transfers adjacent to independent guardian")


func _test_rooted_card_submission() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var ranger: BattleUnitState = c.player_units[1]
	var shadow := CardRegistry.get_card(CardIds.RANGER_SHADOW_PASSAGE)
	var destination := Vector2i(4, 3)
	c.battle_objects.clear()
	c.current_unit = ranger
	ranger.set_hex_cell(Vector2i(2, 4), c.map_data)
	ranger.is_deployed = true
	ranger.current_ap = 10
	ranger.hand.assign([shadow])
	ranger.ranger_state.combo_points = 5
	_expect(c.can_preview_card_targets(ranger, shadow, [destination]), "transfer available before root")
	# 卡牌已经选好目标，等待所属行动帧时才被定身。
	c.push_action_frame(BattleActionFrame.create(func():
		c.internal_action_submission_depth += 1
		_expect(c.play_card(ranger, shadow, [destination]), "transfer queued before root")
		c.internal_action_submission_depth -= 1
		ranger.add_status(RangerRootedStatus.new())
	))
	_expect(not c.can_play_card_with_mode(ranger, shadow, CardEnums.CardPlayMode.NORMAL), "root disables hand card")
	_expect(not c.can_preview_card_targets(ranger, shadow, [destination]), "root rejects target preview")
	_expect(not c.play_card(ranger, shadow, [destination]), "root rejects direct submission")
	_expect(ranger.hand.has(shadow) and ranger.current_ap == 10 and ranger.ranger_state.combo_points == 5 and ranger.cell == Vector2i(2, 4), "rejected transfer preserves hand, AP, combo and cell")
	ranger.remove_status("ranger_rooted")
	_expect(c.play_card(ranger, shadow, [destination]) and ranger.cell == destination, "transfer available again after root expires")


func _test_rooted_card_tags() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var unit: BattleUnitState = f.u
	unit.add_status(RangerRootedStatus.new())
	var groups := {
		CardEnums.CardTag.MOVE: [CardIds.DRUID_WILD_POUNCE, CardIds.ENEMY_RETREAT_SHOT, CardIds.ENEMY_STILL_WATER_HIDE, CardIds.MONSTER_APPROACH_BITE, CardIds.ENEMY_CH1_PERILOUS_ASSAULT, CardIds.ENEMY_CH2_EVASIVE_STEP, CardIds.ENEMY_CH2_FORMATION_ADVANCE],
		CardEnums.CardTag.TRANSFER: [CardIds.RANGER_SHADOW_PASSAGE, CardIds.RANGER_CROSS_HUNT_STEP, CardIds.DRUID_WILD_WANDER, CardIds.MONSTER_SUBMERGE],
		CardEnums.CardTag.CHARGE: [CardIds.BATTLE_CHARGE, CardIds.ENEMY_CH1_CHARGE],
	}
	for tag in groups:
		for id in groups[tag]:
			var card := CardRegistry.get_card(id)
			_expect(card.has_card_tag(tag) and card.is_movement_blocked_for(unit), "root restricts printed movement tag: " + str(id))
	for id in [CardIds.CURSE_INDUSTRY_CRIPPLE, CardIds.RANGER_CROSSBOW_TETHER, CardIds.RANGER_FOLLOWUP_SHOT, CardIds.ENEMY_CH2_FORCED_MARCH]:
		_expect(not CardRegistry.get_card(id).is_movement_blocked_for(unit), "moving only others or improving later movement stays legal: " + str(id))
	var charge := CardRegistry.get_card(CardIds.BATTLE_CHARGE)
	var enemy: BattleUnitState = f.e
	var hide := CardRegistry.get_card(CardIds.ENEMY_STILL_WATER_HIDE)
	c.surface_state.set_base_element(enemy.cell, BattleSurfaceState.Element.WATER)
	_expect(not EnemyIntentPlanner.get_target_configurations(c, enemy, hide).is_empty(), "enemy can plan to remain on its current water tile")
	enemy.add_status(RangerRootedStatus.new())
	_expect(EnemyIntentPlanner.get_target_configurations(c, enemy, hide).is_empty(), "root excludes stationary movement cards from enemy plans")
	unit.hand.assign([charge])
	_expect(not c.play_card(unit, charge, [enemy.cell]), "even stationary charge is blocked")
	unit.discard_pile.append(charge)
	_expect(not charge.can_play({"user": unit, "play_mode": CardEnums.CardPlayMode.MOMENTUM}), "charge has no momentum mode")
	var druid: BattleUnitState
	for ally in c.player_units:
		if ally.is_druid():
			druid = ally
			break
	_expect(druid != null, "fixture includes druid")
	if druid == null:
		return
	druid.add_status(RangerRootedStatus.new())
	var pounce := CardRegistry.get_card(CardIds.DRUID_WILD_POUNCE)
	druid.druid_transformed = true
	_expect(pounce.get_movement_kind({"user": druid}) == &"charge" and pounce.is_movement_blocked_for(druid), "inverted charge face")
	var example := CardData.new()
	example.is_druid_dual_card = true
	example.card_tags = CardEnums.CardTag.MOVE
	_expect(example.can_play({"user": druid}), "untagged inverted face is usable")
	druid.druid_transformed = false
	_expect(not example.can_play({"user": druid}), "tagged upright face is disabled")
	var wander := CardRegistry.get_card(CardIds.DRUID_WILD_WANDER)
	c.current_unit = druid
	druid.hand.assign([wander])
	_expect(not c.can_play_card_with_mode(druid, wander, CardEnums.CardPlayMode.NORMAL), "root disables the transfer face")
	druid.remove_status("ranger_rooted")
	_expect(not wander.is_movement_blocked_for(druid), "transfer available again once the root expires")
