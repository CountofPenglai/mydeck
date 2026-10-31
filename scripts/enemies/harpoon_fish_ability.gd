extends RefCounted
class_name HarpoonFishAbility

## 水域条件只在自身回合开始快照；离水不撤销，途中入水不补发。
static func on_turn_started(controller: BattleController, unit: BattleUnitState) -> void:
	if not BattleCombatConditions.on_water(controller, unit.cell) or int(unit.enemy_state.runtime_state.get("harpoon_water_turn", -1)) == unit.turn_serial:
		return
	unit.enemy_state.runtime_state["harpoon_water_turn"] = unit.turn_serial
	unit.current_ap += 2
	var bonus := EnemyTurnAgilityBonusStatus.new()
	bonus.owner_turn_serial = unit.turn_serial
	unit.remove_status(bonus.status_id)
	unit.add_status(bonus)
