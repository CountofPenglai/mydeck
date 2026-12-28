extends EnemyBasicStrikeEffect
class_name FishChampionThrustEffect

## 两张牌独立付费，只有第二张牌启动终势作用域。
func has_finisher(context: Dictionary = {}) -> bool:
	return context.get("card") != null and context.card.card_id == CardIds.ENEMY_CHAMPION_THRUST


func resolves_hostility_per_target() -> bool:
	return true


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	var u := context.user as BattleUnitState
	if has_finisher(context):
		return WarriorStanceService.has_stance(u)
	return targets.size() == 1 and targets[0] is BattleUnitState and targets[0].faction != u.faction


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	if has_finisher(context):
		var victims := BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(u.cell, 2))
		BattleHexCharge.area_strike(context, victims, 6, "回旋斩")
		return
	if u.enemy_state.active_weapon_index == 0 and not u.enemy_state.switch_weapon():
		return
	BattleHexCharge.resolve(context, FishChampionRules.route(c, u, targets[0]))
