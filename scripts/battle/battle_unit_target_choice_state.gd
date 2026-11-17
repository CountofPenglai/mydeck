extends RefCounted
class_name BattleUnitTargetChoiceState

var owner: BattleUnitState
var source_card: CardData
var prompt := ""
var continuation: Callable
var candidates: Array = []
var target_filter: Callable
var resolution_is_trigger := false
var resolution_time := 0.25

func get_live_targets() -> Array:
	var result: Array = []
	for target in candidates:
		if target == null:
			continue
		if target is BattleObjectState and not target.can_be_damaged():
			continue
		if target is BattleUnitState and (not target.is_alive() or not target.is_deployed):
			continue
		if target_filter.is_valid() and not target_filter.call(target):
			continue
		result.append(target)
	return result
