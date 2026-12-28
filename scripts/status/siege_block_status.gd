extends StatusEffect
class_name SiegeBlockStatus

## 整次武器打击共享四点。双持主手未用完的部分可以抵消副手伤害。
const REDUCTION := 4
var spent_round := -1
var guarded_strike := -1
var remaining := 0


func _init() -> void:
	status_id = "siege_block"
	display_name = "格挡"


func modify_incoming_damage(_unit: BattleUnitState, damage: DamageContext) -> void:
	if not damage.metadata.get("strike", false):
		return
	var strike := int(damage.metadata.strike_id)
	if spent_round != damage.controller.battle_round:
		spent_round = damage.controller.battle_round
		guarded_strike = strike
		remaining = REDUCTION
	if strike == guarded_strike:
		remaining -= damage.reduce_amount(remaining)
