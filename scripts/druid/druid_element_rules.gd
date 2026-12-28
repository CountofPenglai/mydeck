extends RefCounted
class_name DruidElementRules

var _controller: BattleController

func setup(controller: BattleController) -> void:
	_controller = controller


func is_surface_protected(unit: BattleUnitState) -> bool:
	return unit != null and unit.has_status("surface_immunity")


func has_creation(element: int) -> bool:
	return element in [BattleSurfaceState.Element.LAVA, BattleSurfaceState.Element.FIRE,
		BattleSurfaceState.Element.AIR, BattleSurfaceState.Element.POISON_BOG, BattleSurfaceState.Element.SANDSTORM]


## 地表变更和唤灵共用生成效果。唤灵只影响命中的单位，不复制地表或伤害物件。
func apply_creation(unit: BattleUnitState, reaction: int, _context: Dictionary) -> void:
	if unit == null or not unit.can_receive_pending_effects():
		return
	if reaction == BattleSurfaceState.Element.AIR:
		if unit == _controller.current_unit:
			unit.wind_movement = 2
		return
	if is_surface_protected(unit):
		return
	if reaction == BattleSurfaceState.Element.SANDSTORM:
		var blind := RangerBlindStatus.new()
		blind.remaining_turn_ends = 1 + int(_controller.current_unit == unit)
		unit.remove_status(blind.status_id)
		unit.add_status(blind)
		return
	if unit.is_flying():
		return
	match reaction:
		BattleSurfaceState.Element.LAVA:
			_controller.apply_environment_damage(unit, 3, "熔岩", {"surface_origin": true})
		BattleSurfaceState.Element.FIRE:
			_controller.apply_environment_damage(unit, 2, "火焰", {"surface_origin": true, "fire": true})
		BattleSurfaceState.Element.POISON_BOG:
			var root := _controller.resolution_runner.get_action_root()
			if root != null:
				if root.poisoned_units.has(unit):
					return
				root.poisoned_units[unit] = true
			var poison := preload("res://scripts/status/poison_status.gd").new()
			poison.stacks = 2
			unit.add_status(poison)
