extends RefCounted
class_name BattleTriggerBatch

## 一个时点的完整收集结果。只保存依赖与完成状态，不执行游戏效果。
var batch_id := 0
var root_id := 0
var event_name: StringName
var parent_entry_id := 0
var blocked_by := 0
var wait_for: Array[int] = []
var sealed := false
var holds := 0
var continuations_started := false
var entries: Array[BattleResolutionEntry] = []
var continuations: Array[BattleResolutionEntry] = []
var children: Array[int] = []
var checkpoints: Array[BattleResolutionEntry] = []
var completed: Dictionary = {}
var next_direct := 0


## 封批后正文顺序不会再变。仅越过已完成的前缀，暂停中的条目仍留在原位。
func next_entry() -> BattleResolutionEntry:
	while next_direct < entries.size() and completed.has(entries[next_direct].entry_id):
		next_direct += 1
	return entries[next_direct] if next_direct < entries.size() else null
