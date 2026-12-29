extends Node

class Witness extends BattleUnitState:
	var deaths := 0
	var credited: Array = []
	var peer: BattleUnitState
	var peer_confirmed := false
	var death_followup: Callable
	func notify_death(_context: Dictionary = {}) -> void:
		deaths += 1
		peer_confirmed = peer != null and peer.is_death_confirmed()
		if death_followup.is_valid():
			death_followup.call()
	func notify_kill(target: BattleUnitState, _context: Dictionary = {}) -> void:
		credited.append(target)

var failures := 0

func _fixture() -> Dictionary:
	var c := BattleController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	var a := Witness.new()
	a.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_blade", 17)
	a.battle_controller = c
	a.set_current_health(5)
	var b := Witness.new()
	b.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"bandit_blade", 18)
	b.battle_controller = c
	b.set_current_health(5)
	var source := Witness.new()
	source.character_state = c.player_units[0].character_state
	source.battle_controller = c
	return {"c": c, "a": a, "b": b, "source": source}

func _ready() -> void:
	_test_derived_healing()
	_test_separate_step()
	_test_tenacity_batch()
	_test_simultaneous_and_chain()
	_test_credit()
	_test_nested_frame_healing()
	_test_trigger_primary_steps()
	_test_attack_checkpoint()
	_test_anomaly()
	_test_rollback()
	_test_battle_result_boundary()
	print("BATTLE_DEFERRED_DEATH: %d failures" % failures)
	get_tree().quit(failures)

func _test_derived_healing() -> void:
	var f := _fixture()
	var tenacity := TenacityStatus.new()
	tenacity.stacks = 2
	f.a.add_status(tenacity)
	f.c.push_action_frame(BattleActionFrame.create(func():
		f.c.resolution_runner.begin_trigger_event(&"same_time")
		f.c.enqueue_trigger(func(): f.c.lose_life(f.source, f.a, 99), [], 200, "Damage")
		f.c.enqueue_trigger(func():
			f.c.enqueue_trigger(func(): f.c.heal_unit(f.source, f.a, 3), [], 300, "Derived heal"), [], 300, "Create heal")
		f.c.resolution_runner.end_trigger_event()
	))
	_check(f.a.get_current_health() == 3 and f.a.deaths == 0, "derived healing rescues zero HP before checkpoint")
	_check(tenacity.stacks == 2 and f.c.death_service.pending.is_empty(), "healed candidate does not consume tenacity")

func _test_separate_step() -> void:
	var f := _fixture()
	f.c.push_action_frame(BattleActionFrame.create(func():
		f.c.enqueue_effect(func(): f.c.lose_life(f.source, f.a, 99))
		f.c.enqueue_effect(func(): f.c.heal_unit(f.source, f.a, 3))
	))
	_check(f.a.is_death_confirmed() and f.a.get_current_health() == 0, "ordinary later step cannot revive confirmed death")
	_check(f.source.credited.size() == 1, "kill emitted once")

func _test_tenacity_batch() -> void:
	for layers in [2, 3]:
		var f := _fixture()
		var tenacity := TenacityStatus.new()
		tenacity.stacks = layers
		f.a.add_status(tenacity)
		f.c.push_action_frame(BattleActionFrame.create(func():
			f.c.apply_damage(f.source, f.a, 99)
			f.c.apply_damage(f.source, f.a, 99)
			BattleDeathService.request_execution(f.c, f.b, f.a)
		))
		_check(tenacity.stacks == 0, "two lethal hits then execution use up to three layers")
		_check(f.a.get_current_health() == layers - 2 and f.a.deaths == 3 - layers, "only remaining protection can save the target")
		_check(f.source.credited.is_empty() and f.b.credited.size() == 3 - layers, "credit only the final lethal segment")


func _test_simultaneous_and_chain() -> void:
	var f := _fixture()
	f.a.peer = f.b
	f.b.peer = f.a
	f.a.death_followup = func(): f.c.heal_unit(f.source, f.b, 3)
	f.c.push_action_frame(BattleActionFrame.create(func():
		f.c.lose_life(f.source, f.a, 99)
		f.c.lose_life(f.source, f.b, 99)
	))
	_check(f.a.peer_confirmed and f.b.peer_confirmed, "whole death list confirmed before death callbacks")
	_check(f.b.get_current_health() == 0, "death-trigger healing cannot revive confirmed peer")
	f = _fixture()
	f.a.death_followup = func(): f.c.lose_life(f.source, f.b, 99)
	f.c.push_action_frame(BattleActionFrame.create(func(): f.c.lose_life(f.source, f.a, 99)))
	_check(f.a.deaths == 1 and f.b.deaths == 1 and f.c.death_service.pending.is_empty(), "death chain reaches next checkpoint and drains")

func _test_credit() -> void:
	var f := _fixture()
	f.c.push_action_frame(BattleActionFrame.create(func():
		f.c.lose_life(f.source, f.a, 99)
		f.c.heal_unit(f.source, f.a, 3)
		f.c.lose_life(f.b, f.a, 99)
	))
	_check(f.b.credited == [f.a] and f.source.credited.is_empty(), "new lethal source after healing gets credit")
	f = _fixture()
	f.c.push_action_frame(BattleActionFrame.create(func():
		f.c.lose_life(f.source, f.a, 99)
		f.c.lose_life(f.b, f.a, 99)
	))
	_check(f.source.credited == [f.a] and f.b.credited.is_empty(), "additional zero HP damage does not steal credit")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("BATTLE_DEFERRED_DEATH: FAIL " + message)

func _test_nested_frame_healing() -> void:
	var f := _fixture()
	f.c.push_action_frame(BattleActionFrame.create(func():
		f.c.lose_life(f.source, f.a, 99)
		f.c.push_action_frame(BattleActionFrame.create(func(): f.c.heal_unit(f.source, f.a, 3)))
	))
	_check(f.a.get_current_health() == 3 and f.a.deaths == 0, "derived ordinary action heals before ancestor death barrier")

func _test_trigger_primary_steps() -> void:
	var f := _fixture()
	f.c.push_action_frame(BattleActionFrame.create(func():
		f.c.enqueue_trigger(func():
			f.c.enqueue_effect(func(): f.c.lose_life(f.source, f.a, 99))
			f.c.enqueue_effect(func(): f.c.heal_unit(f.source, f.a, 3)))
	))
	_check(f.a.is_death_confirmed(), "trigger presentation does not merge distinct primary death boundaries")

func _test_attack_checkpoint() -> void:
	var f := _fixture()
	var tenacity := TenacityStatus.new()
	f.a.add_status(tenacity)
	var seen: Array[int] = []
	f.c.push_action_frame(BattleActionFrame.create(func():
		f.c.resolution_runner.begin_attack_scope()
		f.c.lose_life(f.source, f.a, 99)
		f.c.resolution_runner.end_attack_scope()
		f.c.enqueue_effect(func(): seen.append(f.a.get_current_health()))
	))
	_check(seen == [1] and not f.a.has_status("tenacity"), "next primary step sees completed tenacity death check")

func _test_anomaly() -> void:
	var f := _fixture()
	var anomaly := DruidDelayedDamageStatus.new()
	anomaly.stacks = 9
	f.a.add_status(TenacityStatus.new())
	f.c.push_action_frame(BattleActionFrame.create(func(): anomaly.on_turn_start(f.a, {"controller": f.c})))
	_check(f.a.get_current_health() == 1 and not f.a.has_status("tenacity"), "anomaly lethal loss uses unified death protection")

func _test_rollback() -> void:
	var f := _fixture()
	f.c.push_action_frame(BattleActionFrame.create(func():
		var checkpoint: int = f.c.resolution_runner.create_effect_checkpoint()
		f.c.lose_life(f.source, f.a, 99)
		f.a.set_current_health(5)
		f.c.resolution_runner.cancel_effects_after_checkpoint(checkpoint)
		_check(f.c.death_service.pending.is_empty(), "rolled back lethal payment clears pending death")
		f.c.lose_life(f.source, f.a, 99)
	))
	_check(f.a.is_death_confirmed(), "new lethal loss after rollback gets a live checkpoint")

class EndEffect extends CurseEffect:
	func on_battle_finished(owner: BattleUnitState, _curse: CurseInstance, _victory: bool, context: Dictionary = {}) -> void:
		var c: BattleController = context.controller
		c.enqueue_trigger(func(): owner.set_current_health(owner.get_current_health() - 1))

func _test_battle_result_boundary() -> void:
	var f := _fixture()
	var c: BattleController = f.c
	c.phase = BattleController.Phase.BATTLE
	var owner: BattleUnitState = c.player_units[0]
	var original := owner.get_current_health()
	var stored := CharacterState.new()
	c.runtime_character_sources[owner.character_state] = stored
	var definition := CurseDefinition.new()
	definition.curse_id = "end_observer"
	definition.effect = EndEffect.new()
	var curse := CurseInstance.new()
	curse.definition = definition
	curse.state = CurseInstance.State.REPORT
	curse.report_active = true
	owner.curse_zone.append(curse)
	var published: Array[int] = []
	c.battle_finished.connect(func(_result): published.append(stored.current_health))
	c.push_action_frame(BattleActionFrame.create(func():
		for enemy in c.enemy_units:
			c.lose_life(owner, enemy, 999)))
	_check(published == [original - 1], "battle-finished descendants persist before publishing result exactly once")
	_check(not c.resolution_runner.has_pending_effects() and not c.is_resolving_actions(), "battle result leaves no deferred callbacks")
