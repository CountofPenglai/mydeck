extends Node
var failures := 0
func _ready() -> void:
	var f := WarriorWeaponTestFixture.create("mountain_cleaver")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var e: BattleUnitState = f.e
	var action: Dictionary = u.get_equipment_actions({"controller": c})[0]
	var effect: EquipmentEffect = action.effect
	_expect(not c.can_activate_equipment_action(u, effect), "no stance cannot activate")
	WarriorStanceService.enter_stance(c, u)
	_expect(c.activate_equipment_action(u, effect), "activation opens choice")
	_expect(c.resolution_runner.has_pending_unit_target_choice(), "choice pending")
	c.resolution_runner.cancel_pending_unit_target_choice()
	_expect(WarriorStanceService.has_stance(u) and u.current_ap == 10 and not action.runtime.get_flag(MountainCleaverEffect.STARTUP_USED), "cancel preserves AP stance use")
	c.activate_equipment_action(u, effect)
	var expected := u.build_strike_profile_object().primary_base_damage + u.build_strike_profile_object().primary_damage_bonus
	c.resolution_runner.submit_unit_target_choice(e)
	_expect(1000 - e.get_current_health() == expected, "startup strike includes stance bonus")
	_expect(not WarriorStanceService.has_stance(u) and action.runtime.get_flag(MountainCleaverEffect.STARTUP_USED), "successful startup finishes stance and consumes use")
	_expect(not c.can_activate_equipment_action(u, effect), "used until next entry")
	# 选择期间状态变化：提交时重新校验，不借旧列表消费启动次数。
	c.push_action_frame(BattleActionFrame.create(func():
		c.switch_prepared_weapon(u)))
	c.push_action_frame(BattleActionFrame.create(func():
		c.switch_prepared_weapon(u)))
	WarriorStanceService.enter_stance(c, u)
	c.activate_equipment_action(u, effect)
	WarriorStanceService.end_stance(c, u)
	c.resolution_runner.submit_unit_target_choice(e)
	_expect(not action.runtime.get_flag(MountainCleaverEffect.STARTUP_USED), "stale stance rejects before use")
	print("EQUIPMENT_TARGETED: %d failures" % failures)
	get_tree().quit(failures)
func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("EQUIPMENT_TARGETED: FAIL " + message)
