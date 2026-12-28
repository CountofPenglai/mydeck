extends CardEffect
class_name FishChampionCleaveEffect

## 红区和换剑分别锁在声明与实际发动时。落空也换剑。
func play(context: Dictionary = {}, _targets: Array = []) -> void:
	var u := context.user as BattleUnitState
	var d := u.enemy_state.intent_plan.pending_declaration
	if d != null and u.enemy_state.active_weapon_index == 1 and u.enemy_state.switch_weapon():
		BattleHexCharge.area_strike(context, BattleHexLines.opponents(context.controller, u, d.warning_cells), 6, "断潮重劈")
