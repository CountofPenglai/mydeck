extends RefCounted
class_name BattleResolutionRunner

# 驱动行动帧、派生效果和选择暂停／恢复，集中处理结算次序及防循环上限，不参与 AI 评分。
const CARD_CHOICE_STATE := preload("res://scripts/battle/battle_card_choice_state.gd")
const SELECTION_SERVICE := preload("res://scripts/battle/battle_selection_service.gd")
const UNIT_TARGET_CHOICE_STATE := preload("res://scripts/battle/battle_unit_target_choice_state.gd")

signal hand_card_choice_requested(choice)
signal hand_card_choice_cleared
signal unit_target_choice_requested(choice)
signal unit_target_choice_cleared
signal effect_settled
signal resolution_error(message: String)

const MAX_EFFECTS_PER_ACTION := 512
const MAX_EFFECTS_PER_CARD := MAX_EFFECTS_PER_ACTION
const MAX_PENDING_ACTIONS := 64
const MAX_ACTIONS_PER_PUMP := 512

var controller: BattleController
var queue_scopes: Array = [] # 外层行动标记；效果内容由trigger_dispatcher.tree持有。
var trigger_dispatcher := BattleTriggerDispatcher.new()
var resolution_failed := false
var _choice_parent_entry_id := 0
var _choice_batch_id := 0
var _last_closed_scope := 0
var queue_sequence: int = 0
var queue_depth: int = 0
var action_queue: Array[BattleActionFrame] = []
var is_draining_actions: bool = false
var action_active: bool = false
var current_action_effect_count: int = 0
var effect_limit_reached: bool = false
var next_action_id: int = 1
var current_action_id: int = 0
var current_action_frame: BattleActionFrame
var after_current_effect_queue: Array = []
var attack_after_scopes: Array = []
var descendant_after_scopes: Array = []
var pending_hand_card_choice
var pending_unit_target_choice
var selection_service = SELECTION_SERVICE.new()
var resolved_actions_in_pump: int = 0
var current_frame_after_callback_started: bool = false
var current_frame_ap_finalization_started: bool = false
var current_frame_completion_notified: bool = false
var timing := BattleEffectTiming.new()
var action_roots: Dictionary = {}
var _closing_scene := false
var _resume_after_queue_first := false


func setup(new_controller: BattleController) -> void:
	controller = new_controller
	reset()


func reset() -> void:
	if controller != null:
		controller._end_action_resolution()
	timing.reset()
	trigger_dispatcher.reset()
	action_roots.clear()
	resolution_failed = false
	_choice_parent_entry_id = 0
	_choice_batch_id = 0
	_resume_after_queue_first = false
	queue_scopes = [[]]
	queue_sequence = 0
	queue_depth = 0
	action_queue.clear()
	is_draining_actions = false
	action_active = false
	current_action_effect_count = 0
	effect_limit_reached = false
	next_action_id = 1
	current_action_id = 0
	current_action_frame = null
	after_current_effect_queue.clear()
	attack_after_scopes.clear()
	descendant_after_scopes.clear()
	pending_hand_card_choice = null
	pending_unit_target_choice = null
	resolved_actions_in_pump = 0
	current_frame_after_callback_started = false
	current_frame_ap_finalization_started = false
	current_frame_completion_notified = false
	hand_card_choice_cleared.emit()
	unit_target_choice_cleared.emit()


func close_scene() -> void:
	# 保留已支付可选选择的“空选保证效果”契约，但关闭等待、拒绝后续行动并清理旧队列。
	_closing_scene = true
	timing.enabled = false
	timing.remaining = 0.0
	action_queue.clear()
	for attempt in MAX_EFFECTS_PER_ACTION:
		if pending_hand_card_choice != null:
			cancel_pending_hand_card_choice()
		elif pending_unit_target_choice != null:
			cancel_pending_unit_target_choice()
		else:
			break
	reset()
	_closing_scene = false


func get_current_action_id() -> int:
	return current_action_id


func record_current_action_ap_spent(unit: BattleUnitState, amount: int) -> void:
	if current_action_frame == null or amount <= 0:
		return
	current_action_frame.record_ap_spent(unit, amount)


func request_hand_card_choice(
	owner: BattleUnitState,
	source_card: CardData,
	min_count: int,
	max_count: int,
	prompt: String,
	continuation: Callable,
	card_filter: Callable = Callable()
) -> bool:
	return request_zone_card_choice(
		owner,
		source_card,
		PackedStringArray(["hand"]),
		min_count,
		max_count,
		prompt,
		continuation,
		card_filter
	)


func request_zone_card_choice(
	owner: BattleUnitState,
	source_card: CardData,
	zones: PackedStringArray,
	min_count: int,
	max_count: int,
	prompt: String,
	continuation: Callable,
	card_filter: Callable = Callable(),
	cancel_submits_empty: bool = false
) -> bool:
	if owner == null or source_card == null or not continuation.is_valid() \
			or min_count < 0 or max_count < min_count or not selection_service.are_zones_valid(zones):
		return false
	# A suspended selection can only safely resume a normal action's open effect
	# scope. Attack scopes have their own deferred callback contract.
	if not action_active or current_action_frame == null or _has_pending_choice() \
			or queue_scopes.size() != 2:
		if controller != null:
			controller._emit_log("当前结算阶段不支持手牌选择。")
		return false
	var choice: Variant = CARD_CHOICE_STATE.create(owner, source_card, min_count, max_count, prompt, continuation)
	choice.zones = zones
	choice.card_filter = card_filter
	choice.cancel_submits_empty = cancel_submits_empty
	choice.resolution_is_trigger = timing.is_trigger()
	choice.resolution_time = timing.default_effect_time()
	if choice.get_live_cards().is_empty():
		# There is no player decision to make. Continue with an empty result rather
		# than silently selecting a card or leaving the action permanently locked.
		var empty_selection: Array[CardData] = []
		enqueue_effect(continuation, [empty_selection], 0, "手牌选择：无可选牌")
		return true
	_hold_choice_scope()
	pending_hand_card_choice = choice
	hand_card_choice_requested.emit(choice)
	return true


func submit_hand_card_choice(selected: Array[CardData]) -> bool:
	var choice: Variant = pending_hand_card_choice
	if choice == null:
		return false
	if not selection_service.validate(choice.owner, selected, choice.zones, choice.min_count, choice.max_count, choice.source_card):
		return false
	for card in selected:
		if choice.card_filter.is_valid() and not choice.card_filter.call(card):
			return false
	var continuation: Callable = choice.continuation
	pending_hand_card_choice = null
	hand_card_choice_cleared.emit()
	var entry := _enqueue_choice_continuation(continuation, [selected.duplicate()], 0, "手牌选择：已确认", null, choice.resolution_time, choice.resolution_is_trigger)
	if entry != null:
		entry.default_effect_time = choice.resolution_time
	_resume_suspended_action()
	return true


func has_pending_hand_card_choice() -> bool:
	return pending_hand_card_choice != null


func get_pending_hand_card_choice():
	return pending_hand_card_choice


func cancel_pending_hand_card_choice() -> void:
	var choice = pending_hand_card_choice
	if choice == null:
		return
	# Opt-in choices have an already-paid guaranteed continuation. Cancellation is
	# an empty selection, not abandonment of that continuation; legacy choices
	# retain their existing cancellation behavior.
	if bool(choice.cancel_submits_empty):
		submit_hand_card_choice([])
		return
	pending_hand_card_choice = null
	hand_card_choice_cleared.emit()
	_release_choice_scope()
	_resume_suspended_action()


func request_unit_target_choice(owner: BattleUnitState, source_card: CardData, prompt: String, continuation: Callable, candidates: Array, target_filter: Callable = Callable()) -> bool:
	if owner == null or source_card == null or not continuation.is_valid() or not action_active \
			or current_action_frame == null or _has_pending_choice() or queue_scopes.size() != 2:
		return false
	var choice = UNIT_TARGET_CHOICE_STATE.new()
	choice.owner = owner
	choice.source_card = source_card
	choice.prompt = prompt
	choice.continuation = continuation
	choice.candidates.assign(candidates)
	choice.target_filter = target_filter
	choice.resolution_is_trigger = timing.is_trigger()
	choice.resolution_time = timing.default_effect_time()
	if choice.get_live_targets().is_empty():
		enqueue_effect(continuation, [null], 0, "单位选择：无合法目标", null, 0.0)
		return true
	_hold_choice_scope()
	pending_unit_target_choice = choice
	unit_target_choice_requested.emit(choice)
	return true


func submit_unit_target_choice(target: Variant = null) -> bool:
	var choice = pending_unit_target_choice
	if choice == null or (target != null and not choice.get_live_targets().has(target)):
		return false
	var continuation: Callable = choice.continuation
	pending_unit_target_choice = null
	unit_target_choice_cleared.emit()
	var entry := _enqueue_choice_continuation(continuation, [target], 0, "单位选择：已确认" if target != null else "单位选择：跳过", null, choice.resolution_time if target != null else 0.0, choice.resolution_is_trigger)
	if entry != null:
		entry.default_effect_time = choice.resolution_time
	_resume_suspended_action()
	return true


func has_pending_unit_target_choice() -> bool:
	return pending_unit_target_choice != null


func get_pending_unit_target_choice():
	return pending_unit_target_choice


func cancel_pending_unit_target_choice() -> void:
	if pending_unit_target_choice != null:
		submit_unit_target_choice(null)


func _has_pending_choice() -> bool:
	return pending_hand_card_choice != null or pending_unit_target_choice != null


func enqueue_effect(callback: Callable, args: Array = [], priority: int = 0, label: String = "", context = null, resolution_time: float = -1.0) -> void:
	_enqueue(callback, args, priority, label, context, resolution_time)


func enqueue_trigger(callback: Callable, args: Array = [], priority: int = 0, label: String = "", context = null) -> void:
	_enqueue(callback, args, priority, label, context, 0.0, true)


func enqueue_inline_steps(steps: Array[Callable], label: String, context: Dictionary = {}) -> void:
	for step in steps:
		if step.is_valid():
			var entry := _enqueue(step, [], 0, label, context)
			if entry != null:
				entry.inline_step = true

func invoke_trigger(callback: Callable, args: Array = []) -> Variant:
	# 通知只登记，不能在收集同一时点的其他监听之前同步执行。
	enqueue_trigger(callback, args, BattleEffectPriority.BENEFIT, str(callback.get_method()))
	return null

func advance_presentation(delta: float) -> void:
	if not timing.advance(delta):
		return
	if action_active:
		_resume_suspended_action()
	else:
		resolve_effect_queue()


func _is_suspended() -> bool:
	return resolution_failed or _has_pending_choice() or timing.is_waiting()

func _atomic_scope_active() -> bool:
	return is_attack_scope_active() or not descendant_after_scopes.is_empty()


func enqueue_after_current_effect_queue(callback: Callable, args: Array = [], label: String = "") -> void:
	if not callback.is_valid():
		return
	var parent := trigger_dispatcher.parent_entry_id()
	var batch_id := 0
	if not trigger_dispatcher.scopes.is_empty():
		batch_id = int(trigger_dispatcher.scopes.back().batch_id)
	elif trigger_dispatcher.tree.entries.has(parent):
		batch_id = int(trigger_dispatcher.tree.entries[parent].batch_id)
	if batch_id > 0:
		after_trigger_subtree(batch_id, callback, args, label)
	else:
		after_current_effect_queue.append(timing.make_entry(callback, args, 0, queue_sequence, label, null, 0.0))
		queue_sequence += 1

func after_trigger_subtree(batch_id: int, callback: Callable, args: Array = [], label: String = "") -> void:
	if not callback.is_valid():
		return
	var entry := timing.make_entry(callback, args, 0, queue_sequence, label, null, 0.0, timing.is_trigger())
	queue_sequence += 1
	entry.execution_frame = current_action_frame
	trigger_dispatcher.after_subtree(batch_id, entry)

func begin_attack_scope() -> void:
	attack_after_scopes.append(trigger_dispatcher.begin_scope(&"attack"))

func is_attack_scope_active() -> bool:
	return not attack_after_scopes.is_empty()


func end_attack_scope() -> void:
	if attack_after_scopes.is_empty():
		return
	_last_closed_scope = trigger_dispatcher.end_scope()
	attack_after_scopes.pop_back()

func begin_descendant_scope() -> void:
	descendant_after_scopes.append(trigger_dispatcher.begin_scope(&"descendants"))

func end_descendant_scope() -> void:
	if descendant_after_scopes.is_empty():
		return
	_last_closed_scope = trigger_dispatcher.end_scope()
	descendant_after_scopes.pop_back()

func drain_active_attack_effects() -> void:
	push_error("同步排空已移除：请用after_trigger_subtree继续后续步骤")

func push_action_frame(frame: BattleActionFrame) -> bool:
	if _closing_scene or frame == null or not frame.callback.is_valid():
		return false
	# A hand-card choice suspends one specific action frame. Effects already
	# queued by that frame remain resumable, but accepting a fresh action here
	# would let it run after the player's selection and interleave two turns.
	if _has_pending_choice():
		if controller != null:
			controller._emit_log("请先完成当前选择。")
		return false
	if action_queue.size() >= MAX_PENDING_ACTIONS:
		if controller != null:
			controller._emit_log("待结算行动达到 %d 个，新行动未加入队列。" % MAX_PENDING_ACTIONS)
		return false

	frame.is_trigger = frame.is_trigger or timing.is_trigger()
	if action_active and current_action_frame != null and not frame.wait_for_settlement:
		return _enqueue_nested_frame(frame)
	action_queue.append(frame)
	if not is_draining_actions and queue_depth <= 0 and not is_attack_scope_active():
		_drain_action_queue()
	return true


func resolve_effect_queue() -> void:
	if queue_depth > 0 or is_attack_scope_active() or _is_suspended():
		return
	if queue_scopes.is_empty():
		queue_scopes.append([])
	if _resume_after_queue_first:
		_resume_after_queue_first = false
		_drain_after_current_effect_queue()
		if _is_suspended():
			return
	_drain_current_effect_queue()
	if _is_suspended():
		return
	_drain_after_current_effect_queue()
	if _is_suspended():
		return
	if not is_draining_actions and not action_queue.is_empty():
		_drain_action_queue()


func clear_pending_actions() -> void:
	action_queue.clear()


func has_pending_effects() -> bool:
	return trigger_dispatcher.tree.has_pending()

func create_effect_checkpoint() -> int:
	return trigger_dispatcher.tree.checkpoint()

func cancel_effects_after_checkpoint(checkpoint: int) -> void:
	trigger_dispatcher.cancel_after(checkpoint)
	controller.death_service.discard_cancelled_checkpoints(trigger_dispatcher.tree)

func _drain_action_queue() -> void:
	if is_draining_actions or action_queue.is_empty() or _is_suspended():
		return

	is_draining_actions = true
	resolved_actions_in_pump = 0
	if controller != null:
		controller._begin_action_resolution()
	_continue_action_drain()


func _continue_action_drain() -> void:
	if not is_draining_actions or _is_suspended():
		return
	while not action_queue.is_empty():
		if resolved_actions_in_pump >= MAX_ACTIONS_PER_PUMP:
			resolution_failed = true
			var message := "行动批次超过%d项，结算暂停，剩余行动保留。" % MAX_ACTIONS_PER_PUMP
			if controller != null:
				controller._emit_log(message)
			resolution_error.emit(message)
			return
		resolved_actions_in_pump += 1
		var next_index := 0
		# 屏障前先处理队列中最早的普通帧；普通帧追加的后代也须先于流程续接结算。
		# 普通帧之间以及屏障之间保持原顺序，避免下一次决策读到尚未结算的手牌／位置。
		if action_queue[0].wait_for_settlement:
			for index in range(1, action_queue.size()):
				if not action_queue[index].wait_for_settlement:
					next_index = index
					break
		# 已打开的根行动优先接续自己的派生帧，不能夹入其他自由行动。
		for index in action_queue.size():
			if action_queue[index].root_action_id > 0 and action_roots.has(action_queue[index].root_action_id):
				next_index = index
				break
		var frame: BattleActionFrame = action_queue[next_index]
		action_queue.remove_at(next_index)
		current_action_id = next_action_id
		frame.action_id = current_action_id
		if frame.root_action_id == 0:
			frame.root_action_id = current_action_id
		if not action_roots.has(frame.root_action_id):
			var root := BattleActionRootState.new()
			root.action_id = frame.root_action_id
			action_roots[frame.root_action_id] = root
		action_roots[frame.root_action_id].frames.append(frame)
		next_action_id += 1
		action_active = true
		current_action_effect_count = 0
		effect_limit_reached = false
		if not _resolve_action_frame(frame):
			return
		action_active = false
		current_action_effect_count = 0
		effect_limit_reached = false
		current_action_id = 0
		if controller != null:
			controller._check_battle_end()
	if _is_suspended():
		return
	if controller != null:
		controller._end_action_resolution()
	is_draining_actions = false
	resolved_actions_in_pump = 0
	if controller != null:
		controller._notify_action_resolution_finished()


func _enqueue(callback: Callable, args: Array, priority: int, label: String, context,
		duration: float = -1.0, trigger: bool = false, nested_action: bool = false) -> BattleResolutionEntry:
	if not callback.is_valid() or not _can_enqueue_resolution_item():
		return null
	var entry := timing.make_entry(callback, args, priority, queue_sequence, label, context, duration, trigger)
	entry.execution_frame = current_action_frame
	entry.sort_name = StringName(context.get("effect_name", label)) if context is Dictionary else StringName(label)
	trigger_dispatcher.enqueue(entry, trigger or nested_action, context)
	queue_sequence += 1
	return entry

func _resolve_action_frame(frame: BattleActionFrame) -> bool:
	current_action_frame = null
	if frame == null or not frame.callback.is_valid():
		return true

	current_action_frame = frame
	current_frame_after_callback_started = false
	current_frame_ap_finalization_started = false
	current_frame_completion_notified = false
	after_current_effect_queue.clear()
	_push_effect_queue_scope()
	_enqueue(
		frame.callback,
		frame.args,
		frame.priority,
		frame.label,
		frame.context,
		0.0,
		frame.is_trigger
	)
	_drain_current_effect_queue()
	if _is_suspended():
		return false
	return _finish_current_action_frame(frame)


func _resume_suspended_action() -> void:
	if not is_draining_actions or not action_active or current_action_frame == null or _is_suspended():
		return
	if _resume_after_queue_first:
		_resume_after_queue_first = false
		_drain_after_current_effect_queue()
	else:
		_drain_current_effect_queue()
	if _is_suspended():
		return
	if not _finish_current_action_frame(current_action_frame):
		return
	action_active = false
	current_action_effect_count = 0
	effect_limit_reached = false
	current_action_id = 0
	if controller != null:
		controller._check_battle_end()
	_continue_action_drain()


func _finish_current_action_frame(frame: BattleActionFrame) -> bool:
	_drain_after_current_effect_queue()
	if _is_suspended():
		return false
	if not current_frame_after_callback_started and frame.after_callback.is_valid():
		current_frame_after_callback_started = true
		_enqueue(frame.after_callback, frame.after_args, 0, frame.label, frame.context, 0.0, frame.is_trigger)
		_drain_current_effect_queue()
		if _is_suspended():
			return false
		_drain_after_current_effect_queue()
		if _is_suspended():
			return false
	var root := get_action_root()
	if not _has_root_descendants(root.action_id):
		while true:
			var queued := root.enqueue_completions(controller)
			if not queued:
				queued = WarriorStanceService.finish_action(controller, root)
			if not queued:
				break
			_drain_current_effect_queue()
			if _is_suspended():
				return false
			if _has_root_descendants(root.action_id):
				break
		if not _has_root_descendants(root.action_id):
			for completed_frame in root.frames:
				if root.finalized_frames.has(completed_frame.action_id):
					continue
				root.finalized_frames[completed_frame.action_id] = true
				controller._finalize_ap_action(completed_frame, completed_frame.action_id)
				_drain_current_effect_queue()
				if _is_suspended():
					return false
			if not _has_root_descendants(root.action_id):
				for completed_frame in root.frames:
					controller._on_action_resolution_completed(completed_frame.action_id)
				action_roots.erase(root.action_id)
	_pop_effect_queue_scope()
	current_action_frame = null
	current_frame_after_callback_started = false
	current_frame_ap_finalization_started = false
	current_frame_completion_notified = false
	return true


func _drain_after_current_effect_queue() -> void:
	if _is_suspended():
		return
	while not after_current_effect_queue.is_empty():
		var entry: BattleResolutionEntry = after_current_effect_queue.pop_front() as BattleResolutionEntry
		trigger_dispatcher.enqueue(entry, false)
		_drain_current_effect_queue()
		if timing.is_waiting() and not _has_pending_choice():
			_resume_after_queue_first = true
		if _is_suspended():
			return
	_drain_current_effect_queue()
	if _is_suspended():
		return


func _drain_current_effect_queue() -> void:
	trigger_dispatcher.seal_parent(0)
	queue_depth += 1
	while not _is_suspended():
		var entry := trigger_dispatcher.tree.take_next_entry()
		if entry == null:
			break
		_execute_effect_queue_entry(entry)
	queue_depth -= 1
	if queue_depth == 0:
		trigger_dispatcher.tree.prune_completed_roots()

func _execute_effect_queue_entry(entry: BattleResolutionEntry) -> void:
	if entry == null or not _record_effect_resolution(entry):
		return
	var previous := trigger_dispatcher.current_entry_id
	var previous_frame := current_action_frame
	var previous_action_id := current_action_id
	if entry.execution_frame != null:
		current_action_frame = entry.execution_frame
		current_action_id = entry.execution_frame.action_id
	trigger_dispatcher.current_entry_id = entry.entry_id
	if entry.callback.is_valid():
		timing.enter(entry)
		entry.callback.callv(entry.args)
		timing.wait_after_effect(timing.leave(entry, _atomic_scope_active()))
	trigger_dispatcher.seal_parent(entry.entry_id)
	trigger_dispatcher.tree.complete_entry(entry)
	trigger_dispatcher.current_entry_id = previous
	current_action_frame = previous_frame
	current_action_id = previous_action_id
	effect_settled.emit()

func _compare_effect_queue_entries(a: BattleResolutionEntry, b: BattleResolutionEntry) -> bool:
	return BattleEffectPriority.before(a, b)

func _get_current_effect_queue() -> Array:
	if queue_scopes.is_empty():
		queue_scopes.append([])
	return queue_scopes[queue_scopes.size() - 1] as Array


func _push_effect_queue_scope() -> void:
	queue_scopes.append([])


func _pop_effect_queue_scope() -> void:
	if queue_scopes.size() <= 1:
		_get_current_effect_queue().clear()
		return
	queue_scopes.remove_at(queue_scopes.size() - 1)


func _can_enqueue_resolution_item() -> bool:
	return not resolution_failed

func _record_effect_resolution(entry: BattleResolutionEntry) -> bool:
	if not action_active:
		return true
	current_action_effect_count += 1
	if current_action_effect_count <= MAX_EFFECTS_PER_ACTION:
		return true
	resolution_failed = true
	effect_limit_reached = true
	var message := "行动%d／批次%d／条目%d（%s）触发超过%d项；结算已暂停，未丢弃待处理效果。" % [current_action_id, entry.batch_id, entry.entry_id, entry.label, MAX_EFFECTS_PER_ACTION]
	if controller != null:
		controller._emit_log(message)
	resolution_error.emit(message)
	return false


func _hold_choice_scope() -> void:
	_choice_parent_entry_id = trigger_dispatcher.current_entry_id
	if trigger_dispatcher.tree.entries.has(_choice_parent_entry_id):
		_choice_batch_id = int(trigger_dispatcher.tree.entries[_choice_parent_entry_id].batch_id)
		trigger_dispatcher.tree.hold(_choice_batch_id)

func _release_choice_scope() -> void:
	trigger_dispatcher.tree.release(_choice_batch_id)
	_choice_batch_id = 0
	_choice_parent_entry_id = 0

func _enqueue_choice_continuation(callback: Callable, args: Array, priority: int, label: String, context, duration: float, trigger: bool) -> BattleResolutionEntry:
	var previous := trigger_dispatcher.current_entry_id
	trigger_dispatcher.current_entry_id = _choice_parent_entry_id
	var entry := _enqueue(callback, args, priority, label, context, duration, trigger)
	if entry != null and trigger_dispatcher.tree.entries.has(_choice_parent_entry_id):
		entry.execution_frame = trigger_dispatcher.tree.entries[_choice_parent_entry_id].execution_frame
	trigger_dispatcher.seal_parent(_choice_parent_entry_id)
	trigger_dispatcher.current_entry_id = previous
	_release_choice_scope()
	return entry

func begin_trigger_event(event_name: StringName) -> int:
	return trigger_dispatcher.begin_scope(event_name, true)

func end_trigger_event() -> int:
	return trigger_dispatcher.end_scope()


func get_action_root() -> BattleActionRootState:
	return action_roots.get(current_action_frame.root_action_id) if current_action_frame != null else null

func _has_root_descendants(root_id: int) -> bool:
	for frame in action_queue:
		if frame.root_action_id == root_id:
			return true
	return false


## 派生行动保留独立行动ID/AP账目，但作为当前树的后代执行，不能越过死亡屏障。
func _enqueue_nested_frame(frame: BattleActionFrame) -> bool:
	var root := get_action_root()
	frame.root_action_id = root.action_id
	frame.action_id = next_action_id
	next_action_id += 1
	# 敌人主动提交的行动也挂在决策树下。保留原批次和死亡屏障，主效果按自己的时长播放。
	var submitted_by_enemy := controller != null and controller.internal_action_submission_depth > 0
	frame.is_trigger = frame.is_trigger or not submitted_by_enemy
	root.frames.append(frame)
	var entry := _enqueue(frame.callback, frame.args, frame.priority, frame.label, frame.context, 0.0, frame.is_trigger, true)
	if entry == null:
		return false
	entry.execution_frame = frame
	if frame.after_callback.is_valid():
		var after := timing.make_entry(frame.after_callback, frame.after_args, 0, queue_sequence, frame.label, frame.context, 0.0, frame.is_trigger)
		after.execution_frame = frame
		trigger_dispatcher.after_subtree(entry.batch_id, after)
	return true
