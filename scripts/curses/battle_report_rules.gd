extends RefCounted
class_name BattleReportRules

## 预览与实际结算共用有效份数。按拥有者和当前站位查询，不能把队友的加成永久写进面板。
static func count(u: BattleUnitState, key: String) -> int:
	var total := 0
	for curse in u.curse_zone:
		if curse.get_curse_id() == key and u.is_curse_effect_active(curse):
			total += 1
	return total


static func has_badge(curse: CurseInstance, badge: String) -> bool:
	return curse.get_curse_id() == "devotion" and curse.persistent_data.get("miracle") == badge


static func wings(u: BattleUnitState) -> int:
	var total := 0
	for curse in u.curse_zone:
		if has_badge(curse, "ascension") and u.is_curse_effect_active(curse):
			total += 1
	return total


static func _other_ally(u: BattleUnitState, ally: BattleUnitState) -> bool:
	return ally != u and ally.faction == u.faction and ally.is_alive() and ally.is_deployed


static func is_alone(u: BattleUnitState) -> bool:
	if u.battle_controller != null:
		for ally in u.battle_controller.units:
			if _other_ally(u, ally) and u.cell_distance_to(ally) <= 2:
				return false
	return true


static func aura(u: BattleUnitState, key: String, adjacent := false) -> int:
	var result := 0
	if u.battle_controller != null:
		for ally in u.battle_controller.units:
			if _other_ally(u, ally) and (not adjacent or u.cell_distance_to(ally) == 1):
				result += count(ally, key)
	return result


static func discounted(u: BattleUnitState, card: CardData) -> bool:
	for curse in u.curse_zone:
		if curse.get_curse_id() == "possession" and u.is_curse_effect_active(curse) and u.get_curse_runtime_state(curse, false).get("turn_discount") == card:
			return true
	return false


## 只在正式打击取得编号后调用，双持的主副手共享同一个名额。
static func claim_judgment(c: BattleController, u: BattleUnitState, blessing := false, preview := false) -> int:
	if c.current_unit != u or u.curse_zone.is_empty():
		return 0
	var copies := 0
	for curse in u.curse_zone:
		var eligible := has_badge(curse, "judgment") if blessing else curse.get_curse_id() == "judgment"
		if not eligible or not u.is_curse_effect_active(curse):
			continue
		var state := u.get_curse_runtime_state(curse, not preview)
		if not state.has("turn_struck"):
			if not preview:
				state.turn_struck = true
			copies += 1
	return copies


static func finish_judgment(c: BattleController, u: BattleUnitState, t: BattleUnitState, strike_id: int, copies: int) -> void:
	if copies == 0:
		return
	# 只认本击提交的致死候选。后续连击即使杀死同一目标也不能抢到奖励。
	var pending := t.pending_death_context
	var damage := pending.get("damage_context") as DamageContext
	var lethal: bool = damage != null and damage.metadata.get("strike_id") == strike_id
	var resolve := func():
		if not u.is_alive():
			return
		if lethal and t.is_death_confirmed():
			u.current_ap += copies
		else:
			c.lose_life(u, u, 2 * copies, "裁决之报", {"curse_source": true})
	if not c.resolution_runner.action_active:
		resolve.call()
		return
	var scope := int(pending.get("death_scope_id", 0))
	var tree := c.resolution_runner.trigger_dispatcher.tree
	if lethal and scope > 0 and tree.batches.has(scope):
		# 插在同一批次的统一死亡检查后，坚韧和同批治疗都有机会救回目标。
		var entry := BattleResolutionEntry.create(resolve, [], 0, 0, "裁决之报")
		entry.is_trigger = true
		tree.add_checkpoint(scope, entry)
	else:
		c.resolution_runner.enqueue_after_current_effect_queue(resolve, [], "裁决之报")
