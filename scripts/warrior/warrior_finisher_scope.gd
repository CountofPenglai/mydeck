extends RefCounted
class_name WarriorFinisherScope

## 同角色、同根行动共用一次终势；追加与结束奖励在取得资格时捕获来源。
var owner: BattleUnitState
var action_id := 0
var context: Dictionary = {}
var additions: Array[Callable] = []
var rewards: Array[Callable] = []
var additions_started := false
var ended := false
