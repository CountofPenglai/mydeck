extends RefCounted
class_name BattleTriggerTree

## 树保存因果关系，批次调度保证先完成同级，再按产生顺序处理后代。
## 有序正文步骤通过blocked_by等待前一步整棵子树；不会被触发优先级重排。
var batches: Dictionary = {}
var entries: Dictionary = {}
var roots: Array[int] = []
var _next_batch_id := 1
var _next_entry_id := 1
var _in_flight: BattleResolutionEntry

func reset() -> void:
	batches.clear()
	entries.clear()
	roots.clear()
	_next_batch_id = 1
	_next_entry_id = 1
	_in_flight = null

func begin_batch(event_name: StringName, parent_entry_id: int = 0) -> int:
	var batch := BattleTriggerBatch.new()
	batch.batch_id = _next_batch_id
	_next_batch_id += 1
	batch.event_name = event_name
	batch.parent_entry_id = parent_entry_id
	batch.root_id = batch.batch_id
	if entries.has(parent_entry_id):
		var parent: BattleResolutionEntry = entries[parent_entry_id]
		var parent_batch: BattleTriggerBatch = batches[parent.batch_id]
		parent_batch.children.append(batch.batch_id)
		batch.root_id = parent_batch.root_id
	else:
		roots.append(batch.batch_id)
	batches[batch.batch_id] = batch
	return batch.batch_id

func add_entry(batch_id: int, entry: BattleResolutionEntry) -> void:
	var batch: BattleTriggerBatch = batches[batch_id]
	assert(not batch.sealed, "Cannot append to a sealed trigger batch")
	_register(batch, entry)
	batch.entries.append(entry)

func add_continuation(batch_id: int, entry: BattleResolutionEntry) -> void:
	var batch: BattleTriggerBatch = batches[batch_id]
	_register(batch, entry)
	batch.continuations.append(entry)

func add_checkpoint(batch_id: int, entry: BattleResolutionEntry) -> void:
	var batch: BattleTriggerBatch = batches[batch_id]
	_register(batch, entry)
	entry.death_scope_id = batch_id
	batch.checkpoints.append(entry)

func _register(batch: BattleTriggerBatch, entry: BattleResolutionEntry) -> void:
	entry.entry_id = _next_entry_id
	_next_entry_id += 1
	entry.order = entry.entry_id
	entry.batch_id = batch.batch_id
	entry.parent_entry_id = batch.parent_entry_id
	if entry.execution_frame == null and entries.has(batch.parent_entry_id):
		entry.execution_frame = entries[batch.parent_entry_id].execution_frame
	if entry.death_scope_id == 0:
		entry.death_scope_id = int(entries[batch.parent_entry_id].death_scope_id) if entries.has(batch.parent_entry_id) else batch.batch_id
	if entry.sort_name.is_empty():
		entry.sort_name = StringName(entry.callback.get_method())
	entries[entry.entry_id] = entry

func seal_batch(batch_id: int) -> void:
	var batch: BattleTriggerBatch = batches[batch_id]
	batch.entries.sort_custom(BattleEffectPriority.before)
	batch.sealed = true

func hold(batch_id: int) -> void:
	(batches[batch_id] as BattleTriggerBatch).holds += 1

func release(batch_id: int) -> void:
	if batches.has(batch_id):
		var batch: BattleTriggerBatch = batches[batch_id]
		batch.holds = maxi(0, batch.holds - 1)

func take_next_entry() -> BattleResolutionEntry:
	if _in_flight != null:
		return null
	var root_id := 0
	for candidate in roots:
		if not is_subtree_complete(candidate):
			root_id = candidate
			break
	if root_id == 0:
		return null
	for value in batches.values():
		var batch: BattleTriggerBatch = value
		if batch.root_id != root_id or not _is_eligible(batch):
			continue
		for entry in batch.entries:
			if not batch.completed.has(entry.entry_id):
				_in_flight = entry
				return entry
	# Completion callbacks cannot run while any ordinary descendant is pending.
	for value in batches.values():
		var batch: BattleTriggerBatch = value
		if batch.root_id != root_id or (not batch.continuations_started and not _content_complete(batch)):
			continue
		for entry in batch.continuations:
			if not batch.completed.has(entry.entry_id):
				batch.continuations_started = true
				_in_flight = entry
				return entry
	for value in batches.values():
		var batch: BattleTriggerBatch = value
		if batch.root_id != root_id or not _content_complete(batch) or not _continuations_complete(batch):
			continue
		for entry in batch.checkpoints:
			if not batch.completed.has(entry.entry_id):
				_in_flight = entry
				return entry
	return null

func complete_entry(entry: BattleResolutionEntry) -> void:
	if entry == null or not batches.has(entry.batch_id):
		return
	(batches[entry.batch_id] as BattleTriggerBatch).completed[entry.entry_id] = true
	if _in_flight == entry:
		_in_flight = null

func _direct_complete(batch: BattleTriggerBatch) -> bool:
	if not batch.sealed:
		return false
	for entry in batch.entries:
		if not batch.completed.has(entry.entry_id):
			return false
	return true

func _is_eligible(batch: BattleTriggerBatch) -> bool:
	if not batch.sealed or batch.holds > 0:
		return false
	if batch.blocked_by > 0 and not is_subtree_complete(batch.blocked_by):
		return false
	for dependency in batch.wait_for:
		if not is_subtree_complete(dependency):
			return false
	var parent_id := batch.parent_entry_id
	while entries.has(parent_id):
		var parent: BattleResolutionEntry = entries[parent_id]
		var parent_batch: BattleTriggerBatch = batches[parent.batch_id]
		if not _direct_complete(parent_batch):
			return false
		if parent_batch.continuations.has(parent):
			for sibling in parent_batch.continuations:
				if not parent_batch.completed.has(sibling.entry_id):
					return false
		parent_id = parent_batch.parent_entry_id
	return true

func _content_complete(batch: BattleTriggerBatch) -> bool:
	if not _direct_complete(batch) or batch.holds > 0:
		return false
	for child in batch.children:
		if not is_subtree_complete(child):
			return false
	return true

func is_subtree_complete(batch_id: int) -> bool:
	# 深层派生链同样受512项预算约束；查询不用递归，避免先触及脚本调用栈上限。
	var pending: Array[int] = [batch_id]
	while not pending.is_empty():
		var current := pending.pop_back() as int
		if not batches.has(current):
			continue
		var batch: BattleTriggerBatch = batches[current]
		if not _direct_complete(batch) or batch.holds > 0 or not _continuations_complete(batch):
			return false
		for entry in batch.checkpoints:
			if not batch.completed.has(entry.entry_id):
				return false
		pending.append_array(batch.children)
	return true

func _continuations_complete(batch: BattleTriggerBatch) -> bool:
	for entry in batch.continuations:
		if not batch.completed.has(entry.entry_id):
			return false
	return true

func has_pending() -> bool:
	for root in roots:
		if not is_subtree_complete(root):
			return true
	return false

func checkpoint() -> int:
	return _next_entry_id - 1

func prune_completed_roots() -> void:
	# 完成后释放回调捕获的角色／控制器，防止战斗结束仍被历史树持有。
	var finished: Array[int] = []
	for root in roots:
		if is_subtree_complete(root):
			finished.append(root)
	for batch_id in batches.keys():
		var batch: BattleTriggerBatch = batches[batch_id]
		if finished.has(batch.root_id):
			for entry in batch.entries + batch.continuations + batch.checkpoints:
				entries.erase(entry.entry_id)
			batches.erase(batch_id)
	for root in finished:
		roots.erase(root)
