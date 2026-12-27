extends Node

# 只推进局部表现时钟，验证等待前后的真实结算顺序及所有权，不依赖墙钟或渲染帧率。
var _exit_code := 0
var _events: Array[String] = []


func _ready() -> void:
	_test_primary_and_trigger()
	_test_atomic_scope_and_group()
	_test_choice_during_wait()
	_test_completion_and_reset()
	_test_resource_and_zero_time()
	_test_after_queue_order_and_trigger_frame()
	_test_enemy_decision_timing()
	_test_successive_choice_custom_duration()
	_test_inline_steps_preserve_effect_cap()
	print("BATTLE_EFFECT_TIMING: completed")
	get_tree().quit(_exit_code)


func _controller() -> BattleController:
	var controller := BattleController.new()
	controller.setup(null)
	controller.resolution_runner.timing.enabled = true
	_events.clear()
	return controller


func _record(value: String) -> void:
	_events.append(value)


func _primary(controller: BattleController) -> void:
	_record("first")
	controller.enqueue_trigger(func():
		_record("trigger")
		controller.enqueue_effect(_record, ["trigger child"], 100), [], 100)


func _test_primary_and_trigger() -> void:
	var controller := _controller()
	var runner := controller.resolution_runner
	controller.push_action_frame(BattleActionFrame.create(func():
		controller.enqueue_effect(_primary, [controller])
		controller.enqueue_effect(_record, ["second"]), [], 0, "timing", null, _record, ["finished"]))
	_expect(_events == ["first"] and controller.is_resolving_actions(), "first result applies immediately and holds action")
	var action_id := controller.get_current_action_id()
	runner.advance_presentation(0.249)
	_expect(_events == ["first"] and controller.get_current_action_id() == action_id, "next effect cannot run early")
	runner.advance_presentation(0.001)
	_expect(_events == ["first", "trigger", "trigger child", "second"], "trigger descendants cost zero and preserve priority")
	_expect(controller.is_resolving_actions(), "last effect still owns its wait")
	runner.advance_presentation(0.25)
	_expect(_events.back() == "finished" and not controller.is_resolving_actions(), "finish only after last wait")


func _test_atomic_scope_and_group() -> void:
	var controller := _controller()
	var runner := controller.resolution_runner
	controller.push_action_frame(BattleActionFrame.create(func():
		controller.enqueue_effect(func():
			runner.begin_attack_scope()
			controller.enqueue_trigger(func():
				controller.enqueue_effect(_record, ["nested trigger"]))
			runner.end_attack_scope()
			_record("attack returned")
		)
		controller.enqueue_effect(_record, ["following"])
	))
	_expect(_events == ["attack returned"] and runner.queue_scopes.size() == 2, "collection closes without synchronously executing descendants")
	runner.advance_presentation(0.25)
	runner.advance_presentation(0.25)
	_expect(_events.back() == "following" and not controller.is_resolving_actions(), "nested scope resumes cleanly")
	_events.clear()
	controller.push_action_frame(BattleActionFrame.create(func():
		runner.timing.begin_group()
		controller.enqueue_effect(_record, ["aoe a"])
		controller.enqueue_effect(_record, ["aoe b"])
		runner.timing.end_group()
		controller.enqueue_effect(_record, ["after aoe"])
	))
	_expect(_events == ["aoe a", "aoe b"], "AoE targets apply in one beat")
	runner.advance_presentation(0.25)
	_expect(_events.back() == "after aoe", "AoE waits once, not per target")
	runner.advance_presentation(0.25)


func _test_choice_during_wait() -> void:
	var controller := _controller()
	var runner := controller.resolution_runner
	var owner := BattleUnitState.new()
	var source := CardData.new()
	var candidate := CardData.new()
	owner.hand.assign([source, candidate])
	controller.push_action_frame(BattleActionFrame.create(func():
		controller.enqueue_effect(func():
			_record("choice")
			runner.request_hand_card_choice(owner, source, 1, 1, "选择", func(_cards: Array[CardData]): _record("selected"))
		)
	))
	_expect(runner.submit_hand_card_choice([candidate]), "choice can be confirmed while result remains visible")
	_expect(_events == ["choice"] and controller.is_resolving_actions(), "choice submission does not bypass wait")
	runner.timing.paused = true
	runner.advance_presentation(10.0)
	_expect(_events == ["choice"], "local menu pause freezes wait")
	runner.timing.paused = false
	runner.advance_presentation(0.25)
	_expect(_events == ["choice", "selected"] and controller.is_resolving_actions(), "selection continuation retains its own wait")
	runner.advance_presentation(0.25)
	_expect(not controller.is_resolving_actions(), "choice action finishes once")


func _test_completion_and_reset() -> void:
	var controller := _controller()
	var runner := controller.resolution_runner
	controller.push_action_frame(BattleActionFrame.create(_record, ["control"], 0, "completion", null, func():
		_record("after")
		controller.enqueue_effect(_record, ["after child"])
	))
	_expect(_events == ["control", "after", "after child"] and controller.is_resolving_actions(), "after callback descendants hold completion")
	runner.timing.speed = 2.0
	runner.advance_presentation(0.125)
	_expect(not controller.is_resolving_actions() and _events.count("after") == 1, "fast clock resumes completion without repeating after callback")
	controller.enqueue_effect(_record, ["root first"])
	controller.enqueue_effect(_record, ["root second"])
	controller.resolve_effect_queue()
	_expect(controller.is_resolving_actions() and _events.back() == "root first", "standalone effects also expose busy wait")
	runner.reset()
	runner.advance_presentation(100.0)
	_expect(_events.back() == "root first" and not runner.timing.is_waiting(), "reset discards stale continuation")


func _test_resource_and_zero_time() -> void:
	var controller := _controller()
	var runner := controller.resolution_runner
	var effect := CardEffect.new()
	effect.resolution_time = 0.4
	var rng_state := controller.rng.state
	controller.enqueue_trigger(func():
		runner.timing.configure_card(effect, {}, [])
		controller.enqueue_effect(_record, ["zero descendant"])
	)
	controller.resolve_effect_queue()
	_expect(_events == ["zero descendant"] and not runner.timing.is_waiting(), "zero trigger chain completes without a frame")
	_expect(effect.resolution_time == 0.4 and controller.rng.state == rng_state, "trigger override does not mutate resource or RNG")
	controller.enqueue_effect(_record, ["zero normal"], 0, "", null, 0.0)
	controller.resolve_effect_queue()
	_expect(_events.back() == "zero normal" and not runner.timing.is_waiting(), "explicit zero normal effect is immediate")


func _test_enemy_decision_timing() -> void:
	var controller := _controller()
	var runner := controller.resolution_runner
	# 选择行动在决策帧内提交。它的主效果仍有表现时间，命中后派生的触发保持即时。
	controller.push_action_frame(BattleActionFrame.create(func():
		controller.internal_action_submission_depth += 1
		controller.push_action_frame(BattleActionFrame.create(func():
			controller.enqueue_effect(_primary, [controller])
			controller.enqueue_effect(_record, ["second"], 0, "", null, 0.0)))
		controller.internal_action_submission_depth -= 1))
	_expect(_events == ["first"] and is_equal_approx(runner.timing.remaining, 0.25), "enemy decision must not collapse into a zero-time trigger")
	runner.advance_presentation(0.25)
	_expect(_events == ["first", "trigger", "trigger child", "second"] and not controller.is_resolving_actions(), "enemy trigger and explicit zero duration must be immediate")


func _test_after_queue_order_and_trigger_frame() -> void:
	var controller := _controller()
	var runner := controller.resolution_runner
	controller.push_action_frame(BattleActionFrame.create(func():
		runner.enqueue_after_current_effect_queue(func():
			_record("after a")
			runner.timing.mark_primary_effect()
			controller.enqueue_effect(_record, ["after child"])
		)
		runner.enqueue_after_current_effect_queue(_record, ["after b"])
	))
	_expect(_events == ["after a"], "after queue may suspend on a real result")
	runner.advance_presentation(0.25)
	_expect(_events == ["after a", "after b", "after child"], "resumed after queue preserves original sibling-before-child ordering")
	runner.advance_presentation(0.25)
	_events.clear()
	controller.push_action_frame(BattleActionFrame.create(func():
		runner.invoke_trigger(func():
			controller.push_action_frame(BattleActionFrame.create(func():
				controller.enqueue_effect(_record, ["trigger action"]), [], 0, "trigger action", null, func():
					controller.enqueue_effect(_record, ["trigger action after"])
			))
		)
	))
	_expect(_events == ["trigger action", "trigger action after"] and not controller.is_resolving_actions(), "queued equipment trigger provenance survives action frames and finalizers")


func _test_successive_choice_custom_duration() -> void:
	var controller := _controller()
	var runner := controller.resolution_runner
	var source := CardData.new()
	source.effect = CardEffect.new()
	source.effect.resolution_time = 0.4
	var owner := BattleUnitState.new()
	owner.is_curse_proxy = true
	owner.curse_proxy_health = 20
	owner.is_deployed = true
	controller.push_action_frame(BattleActionFrame.create(func():
		runner.timing.configure_card(source.effect, {}, [])
		runner.request_unit_target_choice(owner, source, "first", func(_target: BattleUnitState):
			runner.request_unit_target_choice(owner, source, "second", func(_next: BattleUnitState): _record("second selection"), [owner])
		, [owner])
	))
	runner.advance_presentation(0.4)
	runner.submit_unit_target_choice(owner)
	_expect(is_equal_approx(runner.pending_unit_target_choice.resolution_time, 0.4), "successor choice inherits configured default, not global default")
	runner.advance_presentation(0.4)
	runner.submit_unit_target_choice(owner)
	_expect(is_equal_approx(runner.timing.remaining, 0.4), "second selected effect retains custom interval")
	runner.advance_presentation(0.4)


func _test_inline_steps_preserve_effect_cap() -> void:
	var controller := _controller()
	var runner := controller.resolution_runner
	controller.push_action_frame(BattleActionFrame.create(func():
		runner.current_action_effect_count = runner.MAX_EFFECTS_PER_ACTION
		var steps: Array[Callable] = []
		for index in 3:
			steps.append(func():
				_record("inline hit")
				controller.enqueue_trigger(_record, ["capped trigger"])
			)
		runner.enqueue_inline_steps(steps, "already-counted callback")
	))
	for interval in 3:
		runner.advance_presentation(0.25)
	_expect(_events.is_empty() and runner.resolution_failed, "over-budget action suspends without pretending the remaining steps completed")
	_expect(controller.is_resolving_actions() and runner.trigger_dispatcher.tree.has_pending(), "pending work survives the failure for diagnostics")
	runner.reset()
	_expect(not runner.resolution_failed and not runner.trigger_dispatcher.tree.has_pending(), "explicit reset clears failed battle")


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		_exit_code = 1
		push_error("FAIL: " + label)
