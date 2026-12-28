extends StatusEffect
class_name StunStatus

## 达标时锁定下一个自身回合，不撤销当前正在结算的行动。
var skip_turn := -1


func _init() -> void:
	status_id = "stun"
	is_corruptible_counter = true
	display_name = "眩晕"


static func resistance(unit: BattleUnitState) -> int:
	if unit.enemy_state == null:
		return 4
	var data := unit.enemy_state.enemy_data
	if data.stun_resistance > 0:
		return data.stun_resistance
	match data.enemy_rank:
		EnemyEnums.EnemyRank.STRONG:
			return 2
		EnemyEnums.EnemyRank.ELITE:
			return 3
		EnemyEnums.EnemyRank.BOSS:
			return 4
	return 1


func check_threshold(unit: BattleUnitState) -> void:
	if stacks >= resistance(unit):
		stacks = 0
		skip_turn = unit.turn_serial + 1


func should_remove() -> bool:
	return skip_turn < 0 and stacks <= 0


static func progress(unit: BattleUnitState) -> String:
	var stun := unit.get_status("stun") as StunStatus
	if stun != null and stun.skip_turn >= 0:
		return "跳过下次行动"
	return "%d/%d" % [stun.stacks if stun != null else 0, resistance(unit)]


static func consume_skip(unit: BattleUnitState) -> bool:
	var stun := unit.get_status("stun") as StunStatus
	if stun == null or stun.skip_turn != unit.turn_serial:
		return false
	unit.remove_status("stun")
	return true
