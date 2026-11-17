extends RefCounted
class_name BattleResultResolutionService

## 战后通知仍走行动树；先完成诅咒等派生，再持久化、最后由控制器发布结果。
static func begin(c: BattleController, victory: bool) -> void:
	c.push_action_frame(BattleActionFrame.create(Callable(BattleResultResolutionService, "_collect"), [c, victory], 0,
		"战后结算", null, Callable(BattleResultResolutionService, "_persist"), [c, victory]).after_settlement())

static func _collect(c: BattleController, victory: bool) -> void:
	BattleDeathService.clear_battle_statuses(c.units)
	c.resolution_runner.begin_trigger_event(&"battle_finished")
	for unit in c.player_units:
		if unit != null and unit.character_state != null:
			unit.notify_curse_battle_finished(victory, {"controller": c, "phase": "battle_finished", "victory": victory})
	c.resolution_runner.end_trigger_event()

static func _persist(c: BattleController, victory: bool) -> void:
	for unit in c.player_units:
		if unit == null or unit.character_state == null: continue
		var transformed := unit.character_state.process_curse_battle_result(victory and unit.is_alive())
		for curse in transformed:
			c._emit_log("%s 的诅咒“%s”由报转化为果。" % [unit.get_display_name(), curse.get_display_name()])
	c._resolve_unrest_transfers()
	for unit in c.player_units:
		if unit == null or unit.character_state == null: continue
		var source := c.runtime_character_sources.get(unit.character_state) as CharacterState
		if source != null and c.battle_id.is_empty():
			unit.character_state.commit_curse_state_to(source)
			source.current_health = maxi(1, unit.get_current_health()) if victory else unit.get_current_health()
			source.ranger_element_inventory = unit.character_state.ranger_element_inventory.duplicate(true)
