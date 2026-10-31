extends StatusEffect
class_name EnemyTurnAgilityBonusStatus

## 独立来源的临时敏捷；只在所属自身回合结束清理，不改永久基础值。
var owner_turn_serial: int = -1

func _init() -> void:
	status_id = "enemy_turn_agility_bonus"
	display_name = "踏水敏捷"
	stacks = 3

func on_turn_end(unit: BattleUnitState, _context: Dictionary = {}) -> void:
	if unit.turn_serial == owner_turn_serial:
		stacks = 0
