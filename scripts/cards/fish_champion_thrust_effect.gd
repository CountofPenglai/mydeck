extends CardEffect
class_name FishChampionThrustEffect

## 声明时预计大剑回合开始进入架势。正式付款时只读取当前架势和实际可走路径。
func validates_target_geometry(_context: Dictionary = {}) -> bool:
	return true


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	if targets.size() != 1 or not targets[0] is BattleUnitState or u.enemy_state.active_weapon_index != 0:
		return false
	var preview := FishChampionRules.preview_switch(c, u, targets[0], context.get("planning_move", false), context.get("targeting_origin", u.cell))
	return c.map_data.get_distance(preview.destination, targets[0].cell) <= u.get_attack_range("reserve")


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var target := targets[0] as BattleUnitState
	if not FishChampionRules.switch_weapon(c, u, target):
		return
	c.enqueue_effect(func():
		if u.is_alive() and target.is_alive() and u.cell_distance_to(target) <= u.get_attack_range():
			c.perform_strike(u, target, context.card, "破浪突刺", "weapon"), [], 0, "长枪打击", context)
