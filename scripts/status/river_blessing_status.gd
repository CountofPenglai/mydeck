extends StatusEffect
class_name RiverBlessingStatus

## 收尾全部完成后锁定下个自身回合的收益。记录在单位身上，攻击前不重新查地表。
var active_turn := -1


func _init() -> void:
	status_id = "river_blessing"
	display_name = "得水"


static func settle(c: BattleController, unit: BattleUnitState) -> void:
	if c.scenario == null or c.scenario.feature_chapter != 1 or unit.faction != BattleUnitState.Faction.ENEMY:
		return
	unit.remove_status("river_blessing")
	if unit.is_alive() and BattleCombatConditions.on_water(c, unit.cell):
		var status := RiverBlessingStatus.new()
		status.active_turn = unit.turn_serial + 1
		unit.add_status(status)


func get_damage_bonus(unit: BattleUnitState, _context: Dictionary = {}) -> int:
	return 2 if unit.turn_serial == active_turn else 0


func modify_move_distance_per_ap(unit: BattleUnitState, distance: int, context: Dictionary = {}) -> int:
	var serial := unit.turn_serial + int(context.get("next_turn", false))
	return distance + int(serial == active_turn)
