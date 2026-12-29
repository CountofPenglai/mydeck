extends Node

var failures := 0

func _ready() -> void:
	_test_exotic_bottle()
	_test_consumable_bottle()
	_test_single_target_coverage()
	_test_warrior_throw()
	print("THROWN_ATTACK: %d failures" % failures)
	get_tree().quit(1 if failures > 0 else 0)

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
	_expect(hp - target.get_current_health() == 10 + bonus, "steam does not mitigate thrown attacks")
	_expect(owner.ranger_state.ranged_struck_this_turn, "thrown attack counts as a ranged attack")

func _test_consumable_bottle() -> void:
	var f := _fixture()
	var c: BattleController = f.c
	var owner: BattleUnitState = f.owner
	var target: BattleUnitState = f.target
	owner.character_state.consumable_slots[0] = load("res://resources/items/potion_blast.tres").duplicate(true)
	var hp := target.get_current_health()
	_expect(ConsumableBattleService.use(c, owner, 0, target.cell), "consumable bottle is accepted")
	_expect(hp - target.get_current_health() == 6, "steam does not mitigate consumables")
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


func _test_warrior_throw() -> void:
	var f := WarriorWeaponTestFixture.create("clockwork_gear_pair")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var t: BattleUnitState = f.e
	c.battle_objects.clear()
	c.surface_state.clear()
	var card := CardRegistry.get_card(CardIds.SENTINEL_STRIKE)
	u.hand.assign([card])
	var weapon := u.character_state.weapon_equipment
	var reach := u.get_attack_range() + 2
	_expect(card.get_effective_range(u) == reach, "throw uses current melee reach plus two")
	c.spawn_battle_object(BattleObjectDefinition.Kind.UNSTABLE_PILLAR, u.cell + Vector2i.RIGHT)
	t.set_hex_cell(u.cell + Vector2i.RIGHT * (reach + 1), c.map_data)
	_expect(not c.play_card(u, card, [t]) and u.current_ap == 10, "no payment beyond throw range")
	t.set_hex_cell(u.cell + Vector2i.RIGHT * reach, c.map_data)
	_expect(BattleAttackCoverage.contains_cell(c, u, t.cell, {"card": card}), "throw coverage includes bonus range")
	t.gain_armor(100)
	var hp := t.get_current_health()
	_expect(c.can_preview_card_targets(u, card, [t]) and c.play_card(u, card, [t]), "throw through wall")
	_expect(t.get_current_health() == hp and t.get_armor_stacks() < 100, "throw hits armor")
	_expect(t.has_status("slow") and t.get_status("slow").stacks == 3, "dual hit slows only once even through armor")
	_expect(u.character_state.weapon_equipment == weapon and u.current_ap == 8, "throw keeps weapon")
