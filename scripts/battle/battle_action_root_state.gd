extends RefCounted
class_name BattleActionRootState

## 外层行动及触发派生行动的共同完成边界。保留逐帧AP明细，直到整个根行动结算完。
var action_id := 0
var damaging_attacks: Dictionary = {}
var attack_bonuses: Dictionary = {}
var reductions: Dictionary = {}
var finishers: Dictionary = {}
var frames: Array[BattleActionFrame] = []
var completions: Dictionary = {}
var completed_keys: Dictionary = {}
var finalized_frames: Dictionary = {}
# 同一行动及其派生效果共用。桶爆按物件另开传播记录。
var surface_batches: Dictionary = {}
var poisoned_units: Dictionary = {}
var wind_targets: Dictionary = {}

func collect_completion(key: String, callback: Callable) -> void:
	if not completions.has(key):
		completions[key] = callback

func enqueue_completions(controller: BattleController) -> bool:
	var queued := false
	for key: String in completions:
		if completed_keys.has(key):
			continue
		completed_keys[key] = true
		controller.enqueue_effect(completions[key], [], 0, "攻击行动完成", null, 0.0)
		queued = true
	return queued
