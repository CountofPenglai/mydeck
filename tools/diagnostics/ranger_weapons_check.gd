extends Node

var failures := 0

func _ready() -> void:
	var controller := BattleController.new()
	controller.setup(load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario)
	var ranger: BattleUnitState
	for unit in controller.player_units:
		if unit.is_ranger():
			ranger = unit
			break
	if ranger == null or controller.enemy_units.is_empty():
		_fail("missing test units")
		get_tree().quit(1)
		return
	var enemy := controller.enemy_units[0]
	controller.phase = BattleController.Phase.BATTLE
	controller.current_unit = ranger
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	ranger.turn_serial = 1
	ranger.set_hex_cell(Vector2i(2, 4), controller.map_data)
	enemy.set_hex_cell(Vector2i(3, 4), controller.map_data)
	_test_resource_profiles(ranger)
	_test_runtime_snapshot(ranger)
	_test_bonus(ranger)
	_test_single_bow_melee_bonus()
	_test_wolf(controller, ranger)
	_test_leaf_and_heavy(controller, ranger, enemy)
	_test_ammo(controller, ranger, enemy)
	_test_sacred(controller, ranger)
	print("RANGER_WEAPON_REWORK: %d failures" % failures)
	get_tree().quit(1 if failures else 0)

func _test_bonus(ranger: BattleUnitState) -> void:
	ranger.add_next_weapon_action_damage_bonus(2)
	ranger.add_next_weapon_action_damage_bonus(3, true)
	var ranged := {"attack_action_id": 110, "equipment_slot": "paired"}
	ranger.reserve_weapon_strike(ranged, EquipmentData.WeaponRangeType.RANGED)
	_check(int(ranged.weapon_action_damage_bonus) == 2, "ranged reserves general bonus")
	var melee := {"attack_action_id": 110, "equipment_slot": "weapon"}
	ranger.reserve_weapon_strike(melee, EquipmentData.WeaponRangeType.MELEE)
	_check(int(melee.weapon_action_damage_bonus) == 5, "melee adds its reserved bonus")
	var next := {"attack_action_id": 111, "equipment_slot": "weapon"}
	ranger.reserve_weapon_strike(next, EquipmentData.WeaponRangeType.MELEE)
	_check(int(next.weapon_action_damage_bonus) == 0, "nested action cannot reuse reserved bonus")
	var repeat := {"attack_action_id": 110, "equipment_slot": "weapon"}
	ranger.reserve_weapon_strike(repeat, EquipmentData.WeaponRangeType.MELEE)
	_check(int(repeat.weapon_action_damage_bonus) == 5, "multiple hits share action bonus")
	ranger.finish_weapon_action_bonus(110)
	ranger.finish_weapon_action_bonus(111)

func _test_wolf(controller: BattleController, ranger: BattleUnitState) -> void:
	var weapon := load("res://resources/items/ranger_dagger_crossbow.tres") as EquipmentData
	ranger.character_state.weapon_equipment = weapon
	ranger.equipment_runtime_states.clear()
	ranger.notify_movement_completed({"controller": controller, "forced": false})
	controller.resolve_effect_queue()
	_check(ranger.pending_wolf_action_bonus == 1, "movement grants wolf bonus")
	ranger.notify_equipment_turn_end({"controller": controller})
	controller.resolve_effect_queue()
	_check(ranger.pending_wolf_action_bonus == 0, "wolf bonus expires at turn end")

func _test_ammo(controller: BattleController, ranger: BattleUnitState, enemy: BattleUnitState) -> void:
	var weapon := load("res://resources/items/ranger_beloved_pair.tres") as EquipmentData
	ranger.character_state.weapon_equipment = weapon
	ranger.equipment_runtime_states.clear()
	ranger.notify_equipment_battle_started({"controller": controller})
	controller.resolve_effect_queue()
	var runtime := ranger.get_equipment_runtime_state(weapon)
	var ammo := runtime.get_data("preloaded_ammo", []) as Array
	_check(ammo.size() == 3 and not bool(ammo[0].get("final", false)) and not bool(ammo[1].get("final", false)) and bool(ammo[2].get("final", false)), "two ordinary rounds and final last")
	_check(weapon.paired_component.base_damage == 6, "crossbow base damage")
	var effect := weapon.trigger_effects[0] as RangerPairedWeaponEffect
	var melee := StrikeProfile.new()
	melee.primary_range_type = EquipmentData.WeaponRangeType.MELEE
	var copy_context := {"strike_profile_object": melee, "actual_damage": 1, "attack_action_id": 220, "target": enemy}
	effect.on_after_strike(ranger, weapon, weapon, runtime, copy_context)
	effect.on_after_strike(ranger, weapon, weapon, runtime, copy_context)
	ammo = runtime.get_data("preloaded_ammo", []) as Array
	_check(ammo.size() == 4 and bool(ammo.back().get("final", false)), "multi-hit action adds one ordinary round before final")
	copy_context["attack_action_id"] = 221
	effect.on_after_strike(ranger, weapon, weapon, runtime, copy_context)
	copy_context["attack_action_id"] = 222
	effect.on_after_strike(ranger, weapon, weapon, runtime, copy_context)
	ammo = runtime.get_data("preloaded_ammo", []) as Array
	_check(ammo.size() == 5 and bool(ammo.back().get("final", false)) and runtime.get_counter("ammo_copy_count") == 2, "two-round combat limit preserves final last")
	enemy.set_current_health(maxi(1, (enemy.get_max_health() - 1) / 2))
	runtime.set_data("preloaded_ammo", [{"final": true}])
	var context := {"equipment_slot": "paired", "target": enemy}
	effect.reserve_strike(ranger, weapon, weapon, runtime, context)
	var shot := ranger.build_strike_profile_object("paired", context)
	_check(is_equal_approx(shot.target_multiplier, 1.5), "final round below half multiplier")

func _test_sacred(controller: BattleController, ranger: BattleUnitState) -> void:
	var weapon := load("res://resources/items/ranger_sacred_tree_pair.tres") as EquipmentData
	ranger.character_state.weapon_equipment = weapon
	ranger.equipment_runtime_states.clear()
	ranger.statuses.clear()
	ranger.set_current_health(maxi(1, ranger.get_max_health() - 5))
	var before := ranger.get_current_health()
	ranger.notify_equipment_event("on_consumable_drunk", {"controller": controller})
	controller.resolve_effect_queue()
	_check(ranger.get_current_health() == mini(ranger.get_max_health(), before + 2), "potion heals two")
	_check(ranger.has_status("block"), "potion grants block")

func _check(condition: bool, label: String) -> void:
	if not condition:
		_fail(label)

func _fail(label: String) -> void:
	failures += 1
	push_error("RANGER_WEAPON_REWORK: " + label)


func _test_resource_profiles(ranger: BattleUnitState) -> void:
	var expected := {
		"ranger_dagger_crossbow": [4, 1, 3, 4], "ranger_marrow_origin_pair": [3, 1, 3, 4],
		"ranger_blood_volley_pair": [4, 1, 3, 4], "ranger_sea_dragon_pair": [2, 1, 7, 5],
		"ranger_leaf_hunter_pair": [3, 1, 4, 4], "ranger_sacred_tree_pair": [4, 2, 4, 5],
		"ranger_beloved_pair": [2, 1, 6, 5], "ranger_wind_hunter_pair": [4, 1, 4, 4],
	}
	for name in expected:
		var weapon := load("res://resources/items/%s.tres" % name) as EquipmentData
		_check(weapon != null and weapon.paired_component != null, "paired resource %s" % name)
		if weapon == null or weapon.paired_component == null:
			continue
		_check([weapon.base_damage, weapon.attack_range, weapon.paired_component.base_damage, weapon.paired_component.attack_range] == expected[name], "weapon values %s" % name)
		ranger.character_state.weapon_equipment = weapon
		ranger.equipment_runtime_states.clear()
		var melee := ranger.build_strike_profile_object("weapon")
		var ranged := ranger.build_strike_profile_object("paired")
		_check(not melee.add_offhand and melee.primary_range_type == EquipmentData.WeaponRangeType.MELEE and ranged.primary_range_type == EquipmentData.WeaponRangeType.RANGED, "paired profiles %s" % name)

func _test_runtime_snapshot(ranger: BattleUnitState) -> void:
	var weapon := load("res://resources/items/ranger_blood_volley_pair.tres") as EquipmentData
	ranger.character_state.weapon_equipment = weapon
	ranger.equipment_runtime_states.clear()
	var runtime := ranger.get_equipment_runtime_state(weapon)
	var other := ranger.get_equipment_runtime_state(weapon.duplicate(true) as EquipmentData)
	_check(runtime != other, "weapon instances have independent state")
	runtime.set_data("diagnostic", {3: [1, 2, 3]})
	var snapshot := ranger.snapshot_equipment_runtime_states()
	ranger.equipment_runtime_states.clear()
	ranger.restore_equipment_runtime_states(snapshot)
	var restored := ranger.get_equipment_runtime_state(weapon, false)
	_check(restored != null and restored.get_data("diagnostic", {}) == {3: [1, 2, 3]}, "weapon state snapshot restores")


func _test_leaf_and_heavy(controller: BattleController, ranger: BattleUnitState, enemy: BattleUnitState) -> void:
	var leaf := load("res://resources/items/ranger_leaf_hunter_pair.tres") as EquipmentData
	ranger.character_state.weapon_equipment = leaf
	ranger.equipment_runtime_states.clear()
	ranger.leave_stealth()
	controller.enter_ranger_stealth(ranger, "diagnostic")
	controller.resolve_effect_queue()
	_check(is_equal_approx(controller.consume_ranger_stealth_for_attack(ranger, 0.0, {"equipment_slot": "weapon"}), 2.0), "leaf ambush doubles damage")
	controller.enter_ranger_stealth(ranger, "diagnostic")
	controller.resolve_effect_queue()
	_check(is_equal_approx(controller.consume_ranger_stealth_for_attack(ranger, 3.0, {"equipment_slot": "weapon"}), 3.0), "stronger card ambush wins")
	var heavy := load("res://resources/items/ranger_sea_dragon_pair.tres") as EquipmentData
	ranger.character_state.weapon_equipment = heavy
	ranger.equipment_runtime_states.clear()
	controller.perform_strike(ranger, enemy, null, "diagnostic", "paired")
	controller.resolve_effect_queue()
	_check(not ranger.can_use_attack_mode("paired"), "heavy crossbow enters cooldown")
	controller.enter_ranger_stealth(ranger, "diagnostic")
	controller.resolve_effect_queue()
	_check(ranger.can_use_attack_mode("paired"), "entering stealth clears cooldown")


func _test_single_bow_melee_bonus() -> void:
	var f := WarriorWeaponTestFixture.create("training_bow")
	var c: BattleController = f.c
	var unit: BattleUnitState = f.u
	var enemy: BattleUnitState = f.e
	var baseline := c.perform_strike(unit, enemy, null, "基准")
	unit.add_next_weapon_action_damage_bonus(2, true)
	var preview := unit.build_strike_profile_object("weapon")
	var actual := c.perform_strike(unit, enemy, null, "短弓", "weapon")
	_check(actual == baseline and actual == preview.primary_base_damage + preview.primary_damage_bonus and unit.pending_melee_action_bonus == 2, "single ranged main hand preserves melee bonus")
	unit.character_state.weapon_equipment = load("res://resources/items/training_sword.tres")
	preview = unit.build_strike_profile_object("weapon")
	actual = c.perform_strike(unit, enemy, null, "短剑", "weapon")
	_check(actual == preview.primary_base_damage + preview.primary_damage_bonus and unit.pending_melee_action_bonus == 0, "next actual melee strike consumes the bonus")
