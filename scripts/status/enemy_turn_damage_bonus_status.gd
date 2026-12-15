extends StatusEffect
class_name EnemyTurnDamageBonusStatus


## 立即生效或指定自身回合，仅在生效回合结束时清除。
var active_turn := -1


func _init() -> void:
	status_id = "enemy_turn_damage_bonus"
	display_name = "本回合伤害加值"


func get_damage_bonus(unit: BattleUnitState, _context: Dictionary = {}) -> int:
	return stacks if active_turn < 0 or active_turn == unit.turn_serial else 0


func on_turn_end(unit: BattleUnitState, _context: Dictionary = {}) -> void:
	if active_turn <= unit.turn_serial:
		stacks = 0
