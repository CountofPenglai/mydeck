extends Node

var failures := 0
var events: Array[String] = []

func _ready() -> void:
	var tree := BattleTriggerTree.new()
	var root := tree.begin_batch(&"turn_start")
	for item in [[100, "Surface"], [300, "B"], [300, "A"], [200, "Negative"], [300, "A"]]:
		var entry := BattleResolutionEntry.create(_record, [item[1]], item[0], events.size())
		entry.sort_name = StringName(item[1])
		tree.add_entry(root, entry)
	_expect(tree.take_next_entry() == null, "Unsealed collection must not execute")
	tree.seal_batch(root)
	var first := tree.take_next_entry()
	_expect(str(first.sort_name) == "A", "Priority then name ordering")
	first.callback.callv(first.args)
	var child := tree.begin_batch(&"derived", first.entry_id)
	var child_entry := BattleResolutionEntry.create(_record, ["Child"], 999)
	tree.add_entry(child, child_entry)
	tree.seal_batch(child)
	tree.complete_entry(first)
	while tree.has_pending():
		var entry := tree.take_next_entry()
		if entry == null:
			_expect(false, "Tree must make progress")
			break
		entry.callback.callv(entry.args)
		tree.complete_entry(entry)
	_expect(events == ["A", "A", "B", "Negative", "Surface", "Child"], "Children cannot overtake their parent batch")
	var held := tree.begin_batch(&"choice")
	tree.seal_batch(held)
	tree.hold(held)
	_expect(not tree.is_subtree_complete(held), "Choice keeps completion pending")
	tree.release(held)
	_expect(tree.is_subtree_complete(held), "Choice release allows completion")
	tree.reset()
	_expect(not tree.has_pending() and tree.entries.is_empty(), "Reset removes prior battle")
	_test_ordered_steps()
	print("BATTLE_TRIGGER_TREE: %d failures" % failures)
	get_tree().quit(failures)

func _test_ordered_steps() -> void:
	var tree := BattleTriggerTree.new()
	var root := tree.begin_batch(&"action")
	var entry := BattleResolutionEntry.create(_record, ["Start"])
	tree.add_entry(root, entry)
	tree.seal_batch(root)
	tree.take_next_entry()
	var first := tree.begin_batch(&"step1", entry.entry_id)
	var e1 := BattleResolutionEntry.create(_record, ["Strike"])
	tree.add_entry(first, e1)
	tree.seal_batch(first)
	var second := tree.begin_batch(&"step2", entry.entry_id)
	var e2 := BattleResolutionEntry.create(_record, ["Move"], 999)
	tree.add_entry(second, e2)
	(tree.batches[second] as BattleTriggerBatch).blocked_by = first
	tree.seal_batch(second)
	tree.complete_entry(entry)
	_expect(tree.take_next_entry() == e1, "Ordered steps ignore later priority")
	var child := tree.begin_batch(&"after_strike", e1.entry_id)
	var e3 := BattleResolutionEntry.create(_record, ["Heal"])
	tree.add_entry(child, e3)
	tree.seal_batch(child)
	tree.complete_entry(e1)
	_expect(tree.take_next_entry() == e3, "Step2 waits for Step1 descendants")
	tree.complete_entry(e3)
	_expect(tree.take_next_entry() == e2, "Step2 follows settled strike")
	tree.complete_entry(e2)
	_expect(tree.is_subtree_complete(root), "Parent completion includes all steps")

func _record(value: String) -> void:
	events.append(value)

func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
