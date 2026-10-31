extends RefCounted
class_name BattleDeathService

## 只负责角色真正进入死亡结算前的保命；不是治疗、复活或物件销毁。
static func try_prevent_death(target: BattleUnitState, _context: Dictionary = {}) -> bool:
	if target == null or target.is_alive():
		return false
	var status := target.get_status("tenacity") as TenacityStatus
	if status == null or status.stacks <= 0:
		return false
	status.add_stacks(-1)
	target.set_current_health(1)
	target.remove_expired_statuses()
	return true

## 斩杀同样经过死亡入口；若被坚韧拦截，返回false供文案区别存活结果。
static func execute(controller: BattleController, source: BattleUnitState, target: BattleUnitState, context: Dictionary = {}) -> bool:
	if controller == null or target == null or not target.is_alive():
		return false
	target.set_current_health(0)
	controller._notify_unit_death(source, target, context)
	return not target.is_alive()

static func clear_battle_statuses(units: Array[BattleUnitState]) -> void:
	for unit in units:
		if unit != null:
			unit.remove_status("tenacity")
