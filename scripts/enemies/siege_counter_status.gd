extends StatusEffect
class_name SiegeCounterStatus


func _init() -> void:
	status_id = "siege_counter"
	display_name = "铁壁还击"


func on_turn_start(unit: BattleUnitState, _context: Dictionary = {}) -> void:
	unit.remove_status(status_id)


func on_attacked(unit: BattleUnitState, context: Dictionary = {}) -> void:
	var c := context.controller as BattleController
	var source := context.get("source") as BattleUnitState
	if source != null and not context.get("counterattack", false):
		c.resolution_runner.enqueue_after_current_effect_queue(BattleReaction.counter, [c, unit, source, "铁壁反击"], "铁壁反击")
