extends RefCounted
class_name BattleTriggerDispatcher

## 收集边界与正文依赖。它只构造触发树，不调用效果回调；runner负责执行和暂停。
var tree := BattleTriggerTree.new()
var current_entry_id := 0
var scopes: Array[Dictionary] = []
var _events: Dictionary = {}
var _step_tails: Dictionary = {}
var _event_serial := 0

func reset() -> void:
	tree.reset()
	current_entry_id = 0
	scopes.clear()
	_events.clear()
	_step_tails.clear()
	_event_serial = 0

func next_event_id() -> int:
	_event_serial += 1
	return _event_serial

func parent_entry_id() -> int:
	return int(scopes.back().anchor.entry_id) if not scopes.is_empty() else current_entry_id

func enqueue(entry: BattleResolutionEntry, trigger: bool, context: Variant = null) -> void:
	var parent := parent_entry_id()
	var event_id := int(context.get("trigger_event_id", 0)) if context is Dictionary else 0
	var key := "%d:%d" % [parent, event_id]
	var batch_id := 0
	if trigger and not scopes.is_empty() and bool(scopes.back().get("simultaneous", false)):
		batch_id = int(scopes.back().batch_id)
	elif trigger and _events.has(key):
		batch_id = int(_events[key])
	else:
		batch_id = tree.begin_batch(&"trigger" if trigger else &"step", parent)
		if trigger:
			_events[key] = batch_id
		else:
			(tree.batches[batch_id] as BattleTriggerBatch).blocked_by = int(_step_tails.get(parent, 0))
			_step_tails[parent] = batch_id
	if not trigger:
		entry.death_scope_id = batch_id
	tree.add_entry(batch_id, entry)
	if not trigger:
		tree.seal_batch(batch_id)

func seal_parent(parent: int) -> void:
	for key in _events.keys():
		var batch_id := int(_events[key])
		if (tree.batches[batch_id] as BattleTriggerBatch).parent_entry_id == parent:
			tree.seal_batch(batch_id)
			_events.erase(key)

func begin_scope(event_name: StringName, simultaneous: bool = false) -> int:
	var parent := parent_entry_id()
	var batch_id := tree.begin_batch(event_name, parent)
	# 正在执行的回调内建立的攻击属于当前步骤；先前排队的下一步必须等待它。
	for value in tree.batches.values():
		var pending: BattleTriggerBatch = value
		if pending.batch_id != batch_id and pending.parent_entry_id == parent and pending.event_name == &"step" and not tree.is_subtree_complete(pending.batch_id):
			pending.wait_for.append(batch_id)
	var anchor := BattleResolutionEntry.create(Callable())
	if event_name == &"attack":
		anchor.death_scope_id = batch_id
		# 后续正文必须等待本次攻击及死亡链；吸血等攻击内部收益仍放在scope内。
		_step_tails[parent] = batch_id
	tree.add_entry(batch_id, anchor)
	# The anchor is bookkeeping, not a game effect, and consumes no execution budget.
	tree.complete_entry(anchor)
	scopes.append({"batch_id": batch_id, "anchor": anchor, "simultaneous": simultaneous})
	return batch_id

func end_scope() -> int:
	if scopes.is_empty():
		return 0
	var scope: Dictionary = scopes.pop_back()
	seal_parent(scope.anchor.entry_id)
	tree.seal_batch(int(scope.batch_id))
	return int(scope.batch_id)

func after_subtree(batch_id: int, entry: BattleResolutionEntry) -> void:
	tree.add_continuation(batch_id, entry)

func cancel_after(entry_count: int) -> void:
	# Payment rollback only cancels entries created by that uncommitted operation.
	for entry in tree.entries.values():
		if entry.entry_id > entry_count:
			tree.complete_entry(entry)
