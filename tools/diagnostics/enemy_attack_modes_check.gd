extends Node

var failures := 0

func _ready() -> void:
	var melee := CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE)
	var ranged := CardRegistry.get_card(CardIds.ENEMY_STRIKE_RANGED)
	_check(melee != ranged and melee.card_name == ranged.card_name and melee.card_id != ranged.card_id, "same name, distinct identity")
	_check(CardRegistry.get_card(melee.card_id) != melee, "independent card instances")
	var controller := BattleController.new()
	controller.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	var user: BattleUnitState = controller.enemy_units[0]
	var target: BattleUnitState = controller.player_units[0]
	target.is_deployed = true
	user.set_hex_cell(Vector2i(4, 3), controller.map_data)
	target.set_hex_cell(Vector2i(5, 3), controller.map_data)
	var weapon := EquipmentData.new()
	weapon.base_damage = 3
	weapon.attack_range = 1
	weapon.damage_type = CardEnums.DamageType.AGILITY
	user.enemy_state.enemy_data = user.enemy_state.enemy_data.duplicate(true)
	user.enemy_state.enemy_data.weapon_equipment = weapon
	user.enemy_state.enemy_data.base_agility = 5
	user.enemy_state.active_weapon_index = 0
	var context := {"controller": controller, "user": user}
	_check(AttackComponentRules.resolve(user, melee, context).ok, "melee on single weapon")
	_check(not ranged.can_play(context), "ranged cannot substitute melee")
	_check(user.build_strike_profile_object().primary_damage_type == CardEnums.DamageType.AGILITY, "melee independent of attribute")
	weapon.paired_component = EquipmentData.new()
	weapon.paired_component.range_type = EquipmentData.WeaponRangeType.RANGED
	weapon.paired_component.attack_range = 4
	weapon.paired_component.base_damage = 3
	weapon.paired_attack_mode = EquipmentData.PairedAttackMode.SELECT_ONE
	weapon.default_attack_mode = CardEnums.AttackMode.RANGED
	_check(AttackComponentRules.resolve(user, ranged, context).slot == "paired", "explicit ranged resolves paired")
	_check(AttackComponentRules.resolve(user, melee, context).slot == "weapon", "explicit melee overrides default")
	_check(AttackComponentRules.resolve(user, null, context).slot == "paired", "unrestricted uses weapon default")
	_check(melee.get_effective_range(user) == 1 and ranged.get_effective_range(user) == 4, "preview matches component range")
	_check(user.build_strike_profile_object("paired").primary_range_type == EquipmentData.WeaponRangeType.RANGED, "enemy paired profile")
	_check(user.enemy_state.build_strike_profile_object().primary_slot == "paired", "default profile records actual paired component")
	weapon.range_type = EquipmentData.WeaponRangeType.RANGED
	weapon.paired_component.range_type = EquipmentData.WeaponRangeType.MELEE
	weapon.default_attack_mode = CardEnums.AttackMode.MELEE
	_check(user.enemy_state.get_weapon_for_slot("") == weapon.paired_component and AttackComponentRules.resolve(user, null, context).slot == "paired", "reversed component order obeys melee default")
	weapon.range_type = EquipmentData.WeaponRangeType.MELEE
	weapon.paired_component.range_type = EquipmentData.WeaponRangeType.RANGED
	weapon.default_attack_mode = CardEnums.AttackMode.RANGED
	_check(not AttackComponentRules.resolve(user, ranged, context.merged({"equipment_slot": "weapon"})).ok, "mode conflict is unavailable")
	_check(CardRegistry.get_card(CardIds.BATTLE_SLAM).attack_mode == CardEnums.AttackMode.UNRESTRICTED, "warrior remains unrestricted")
	# A solid cell blocks a ranged weapon but not the close component's geometry.
	controller.map_data.layout_rows = PackedStringArray(["..........", "..........", "..........", "......#...", "..........", ".........."])
	target.set_hex_cell(Vector2i(7, 3), controller.map_data)
	_check(not controller._targets_are_valid(user, ranged, [target], false), "ranged respects solid line of sight")
	target.set_hex_cell(Vector2i(5, 3), controller.map_data)
	_check(controller._targets_are_valid(user, melee, [target], false), "melee legal next to wall")
	print("ENEMY_ATTACK_MODES: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("ENEMY_ATTACK_MODES: FAIL " + label)
