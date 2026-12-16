extends CurseEffect
class_name OrdinaryReportEffect

## 每张有效的报各自监听。跨角色光环与一次武器打击共用的判定交给 BattleReportRules。
@export var curse_id := ""


func get_trigger_priority(method_name: String, owner: BattleUnitState, curse: CurseInstance) -> int:
	if method_name == "on_turn_end":
		if curse_id in ["possession", "gluttony"] or (curse_id == "drowning" and not BattleCombatConditions.on_water(owner.battle_controller, owner.cell)):
			return BattleEffectPriority.PENALTY
	if method_name == "on_movement_completed" and curse_id == "cripple":
		return BattleEffectPriority.PENALTY
	return super.get_trigger_priority(method_name, owner, curse)


func on_battle_started(owner: BattleUnitState, _curse: CurseInstance, _context: Dictionary = {}) -> void:
	if curse_id == "unrest":
		var status := TenacityStatus.new()
		status.stacks = 1
		owner.add_status(status)


func modify_healing_received(owner: BattleUnitState, _curse: CurseInstance, amount: int, context: Dictionary = {}) -> int:
	if curse_id != "blood" or amount <= 0:
		return amount
	var converted := mini(3, amount)
	owner.gain_armor(converted, context)
	return amount - converted


func modify_damage_bonus(owner: BattleUnitState, curse: CurseInstance, _context: Dictionary = {}) -> int:
	match curse_id:
		"cripple":
			if owner.battle_controller != null and owner.battle_controller.current_unit == owner and not owner.get_curse_runtime_state(curse, false).has("turn_moved"):
				return 2
		"isolation":
			return 1 if BattleReportRules.is_alone(owner) else 0
	return 0


func modify_damage_reduction(owner: BattleUnitState, _curse: CurseInstance, _context: Dictionary = {}) -> int:
	if BattleReportRules.has_badge(_curse, "martyrdom"):
		return 2
	if curse_id == "scale":
		return 1
	if curse_id == "isolation" and not BattleReportRules.is_alone(owner):
		return -2
	return 0


func on_movement_completed(owner: BattleUnitState, curse: CurseInstance, context: Dictionary = {}) -> void:
	if curse_id != "cripple" or context.get("forced", false) or int(context.get("distance", 0)) <= 0:
		return
	var c := owner.battle_controller
	if c == null or c.current_unit != owner:
		return
	var state := owner.get_curse_runtime_state(curse)
	if state.has("turn_moved"):
		return
	state.turn_moved = true
	c.lose_life(owner, owner, 2, "跛行之报", {"curse_source": true})


func on_action_phase_started(owner: BattleUnitState, curse: CurseInstance, _context: Dictionary = {}) -> void:
	if curse_id != "possession":
		return
	var state := owner.get_curse_runtime_state(curse)
	if state.has("turn_discount"):
		return
	var c := owner.battle_controller
	var pool: Array[CardData] = []
	for card in owner.hand:
		if not card.is_curse_card() and not BattleReportRules.discounted(owner, card) and c.get_card_ap_cost(owner, card) > 0:
			pool.append(card)
	if not pool.is_empty():
		state.turn_discount = pool[c.rng.randi_range(0, pool.size() - 1)]


func on_turn_start(owner: BattleUnitState, curse: CurseInstance, _context: Dictionary = {}) -> void:
	if BattleReportRules.has_badge(curse, "alms"):
		owner.battle_controller.heal_unit(owner, owner, 4, "圣杯加护")


func on_kill(owner: BattleUnitState, _curse: CurseInstance, _target: BattleUnitState, _context: Dictionary = {}) -> void:
	if curse_id == "gluttony":
		owner.battle_controller.heal_unit(owner, owner, 6, "饕餮之报")
		owner.current_ap += 1


func on_turn_end(owner: BattleUnitState, curse: CurseInstance, _context: Dictionary = {}) -> void:
	var c := owner.battle_controller
	match curse_id:
		"gluttony":
			c.lose_life(owner, owner, 2, "饕餮之报", {"curse_source": true})
		"possession":
			var state := owner.get_curse_runtime_state(curse)
			var selected := state.get("turn_discount") as CardData
			state.erase("turn_discount")
			if selected != null and owner.hand.has(selected):
				c.lose_life(owner, owner, 3, "凭依之报", {"curse_source": true})
		"drowning":
			if BattleCombatConditions.on_water(c, owner.cell):
				c.heal_unit(owner, owner, 4, "溺亡之报")
			else:
				c.lose_life(owner, owner, 2, "溺亡之报", {"curse_source": true})
