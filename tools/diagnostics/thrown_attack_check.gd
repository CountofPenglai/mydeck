extends SceneTree

var failures := 0

func _initialize() -> void:
	_test_exotic_bottle()
	_test_consumable_bottle()
	_test_single_target_coverage()
	print("THROWN_ATTACK: %d failures" % failures)
	quit(1 if failures > 0 else 0)

func _fixture() -> Dictionary:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var owner: BattleUnitState = c.player_units[1]
	var target: BattleUnitState = f.e
	c.battle_objects.clear()
	c.surface_state.clear()
	owner.set_hex_cell(Vector2i(2, 4), c.map_data)
	owner.is_deployed = true
	owner.current_ap = 10
	c.current_unit = owner
	target.set_hex_cell(Vector2i(4, 4), c.map_data)
	c.surface_state.create_advanced_surface(target.cell, BattleSurfaceState.Element.STEAM, c.battle_round)
	return {"c": c, "owner": owner, "target": target}

func _expect(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _test_exotic_bottle() -> void:
	var f := _fixture()
	var c: BattleController = f.c
	var owner: BattleUnitState = f.owner
	var target: BattleUnitState = f.target
	var card := CardRegistry.get_card(CardIds.RANGER_EXOTIC_BOTTLE)
	owner.hand.assign([card])
	var hp := target.get_current_health()
	var bonus := owner.get_damage_bonus({"controller": c, "source": card, "card": card, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE})
	_expect(c.play_card(owner, card, [target.cell], {"bottle_payload": []}), "exotic bottle is accepted")
	_expect(hp - target.get_current_health() == 10 + bonus - 1, "steam reduces thrown exotic bottle damage by one")
	_expect(not owner.ranger_state.ranged_struck_this_turn, "exotic bottle is not a weapon strike")

func _test_consumable_bottle() -> void:
	var f := _fixture()
	var c: BattleController = f.c
	var owner: BattleUnitState = f.owner
	var target: BattleUnitState = f.target
	owner.character_state.consumable_slots[0] = load("res://resources/items/potion_blast.tres").duplicate(true)
	var hp := target.get_current_health()
	_expect(ConsumableBattleService.use(c, owner, 0, target.cell), "consumable bottle is accepted")
	_expect(hp - target.get_current_health() == 5, "steam reduces fixed thrown consumable damage by one")
	_expect(not owner.ranger_state.ranged_struck_this_turn, "consumable bottle is not a weapon strike")


func _test_single_target_coverage() -> void:
	var f := _fixture()
	var c: BattleController = f.c
	var ranger: BattleUnitState = f.owner
	var enemy: BattleUnitState = f.target
	c.surface_state.clear() # 此处只检验障碍，单体攻击仍须遵守隐蔽。
	var card := CardRegistry.get_card(CardIds.RANGER_FOLLOWUP_SHOT)
	ranger.hand.assign([card])
	c.spawn_battle_object(BattleObjectDefinition.Kind.UNSTABLE_PILLAR, Vector2i(3, 4))
	var context := {"card": card, "equipment_slot": "paired"}
	_expect(not BattleAttackCoverage.contains_cell(c, ranger, enemy.cell, context) and not c.can_preview_card_targets(ranger, card, [enemy]), "ordinary ranged shot blocked in both queries")
	card.attack_mode = CardEnums.AttackMode.THROWN
	_expect(BattleAttackCoverage.contains_cell(c, ranger, enemy.cell, context) and c.can_preview_card_targets(ranger, card, [enemy]), "thrown shot highlighted and selectable behind wall")
	_expect(c.play_card(ranger, card, [enemy]), "thrown shot can actually be played through wall")
