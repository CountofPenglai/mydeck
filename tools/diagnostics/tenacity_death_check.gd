extends Node

class ObservedUnit extends BattleUnitState:
	var deaths := 0
	var kills := 0
	func notify_death(_context: Dictionary = {}) -> void:
		deaths += 1
	func notify_kill(_target: BattleUnitState, _context: Dictionary = {}) -> void:
		kills += 1

var failures := 0

func _ready() -> void:
	var c := BattleController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	var target := ObservedUnit.new()
	target.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_blade", 17)
	target.faction = BattleUnitState.Faction.ENEMY
	target.is_deployed = true
	target.battle_controller = c
	target.set_current_health(5)
	var source := ObservedUnit.new()
	source.character_state = c.player_units[0].character_state
	source.faction = BattleUnitState.Faction.PLAYER
	source.battle_controller = c
	var status := TenacityStatus.new()
	status.stacks = 10
	target.add_status(status)
	_check(status.stacks == 9, "initial stacks clamp to nine")
	status.add_stacks(10)
	_check(status.stacks == 9, "stacking cap")
	status.stacks = 2
	_act(c, Callable(c, "apply_damage"), [source, target, 100, "诊断", {"fixed_damage": true}])
	_check(target.get_current_health() == 1 and status.stacks == 1, "damage intercepted before death")
	_check(target.deaths == 0 and source.kills == 0 and not target.battle_action_flags.has("death_notified"), "no death/kill notifications")
	c._notify_unit_death(source, target)
	_check(status.stacks == 1, "duplicate notification on rescued unit consumes nothing")
	_act(c, Callable(c, "lose_life"), [source, target, 100, "诊断"])
	_check(target.get_current_health() == 1 and not target.has_status("tenacity"), "life loss consumes last stack")
	_act(c, Callable(c, "lose_life"), [source, target, 100, "诊断"])
	_check(not target.is_alive() and target.deaths == 1 and source.kills == 1, "final death occurs exactly once")
	c._notify_unit_death(source, target)
	_check(target.deaths == 1 and source.kills == 1, "duplicate final death suppressed")
	# Execute bypasses damage and armor, but never bypasses death protection.
	target.battle_action_flags.clear()
	target.set_current_health(2)
	status = TenacityStatus.new()
	target.add_status(status)
	_act(c, Callable(BattleDeathService, "request_execution"), [c, source, target])
	_check(target.get_current_health() == 1 and not target.is_death_confirmed(), "execution prevented")
	_act(c, Callable(BattleDeathService, "request_execution"), [c, source, target])
	_check(target.is_death_confirmed() and target.deaths == 2, "execution without protection notifies death")
	target.battle_action_flags.clear()
	target.set_current_health(2)
	status = TenacityStatus.new()
	status.stacks = 9
	target.add_status(status)
	status.on_turn_start(target)
	status.on_turn_end(target)
	_check(status.stacks == 9, "turns do not decay tenacity")
	BattleDeathService.clear_battle_statuses([target])
	_check(not target.has_status("tenacity"), "battle-end cleanup")
	print("TENACITY_DEATH: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("TENACITY_DEATH: FAIL " + label)

func _act(controller: BattleController, callback: Callable, args: Array) -> void:
	controller.push_action_frame(BattleActionFrame.create(callback, args))
