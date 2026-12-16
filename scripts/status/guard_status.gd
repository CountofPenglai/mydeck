extends StatusEffect
class_name GuardStatus

## 代受按独立武器打击消耗。只选一次承受者，两段双持共用同一承受者。
var used_round := -1


func _init() -> void:
	status_id = "guard"
	display_name = "护卫"


static func receiver(c: BattleController, attacker: BattleUnitState, target: BattleUnitState, preview := false) -> BattleUnitState:
	if attacker.faction == target.faction or not target.is_alive():
		return target
	var order := c.turn_order.duplicate() if not c.turn_order.is_empty() else c.units.duplicate()
	for unit in c.units:
		if unit is DruidGuardian and not order.has(unit):
			order.append(unit)
	for ally in order:
		if ally == target or ally.faction != target.faction or not ally.is_deployed or not ally.is_alive():
			continue
		var guard := ally.get_status("guard") as GuardStatus
		if guard == null or guard.used_round == c.battle_round or ally.cell_distance_to(target) != 1:
			continue
		if preview:
			return ally
		guard.used_round = c.battle_round
		c._emit_log("%s 替 %s 承受本次打击。" % [ally.get_display_name(), target.get_display_name()])
		return ally
	return target
