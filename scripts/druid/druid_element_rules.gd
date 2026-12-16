extends RefCounted
class_name DruidElementRules

var _controller: BattleController

func setup(controller: BattleController) -> void:
	_controller = controller


func is_surface_protected(unit: BattleUnitState) -> bool:
	return unit != null and unit.has_status("surface_immunity")


func has_creation(element: int) -> bool:
	return element in [BattleSurfaceState.Element.LAVA, BattleSurfaceState.Element.BLAZE,
		BattleSurfaceState.Element.ICE, BattleSurfaceState.Element.SANDSTORM, BattleSurfaceState.Element.STEAM]


## 地表变更和唤灵共用生成效果。唤灵只影响命中的单位，不复制地表或伤害物件。
func apply_creation(unit: BattleUnitState, reaction: int, context: Dictionary) -> void:
	if unit == null or unit.is_flying() or is_surface_protected(unit):
		return
	match reaction:
		BattleSurfaceState.Element.STEAM:
			_controller.force_move_away(
				unit,
				context.get("source_cell", unit.cell) as Vector2i,
				1,
				context.get("source") as BattleUnitState
			)
		BattleSurfaceState.Element.LAVA:
			_controller.apply_environment_damage(unit, 3, "\u7194\u5ca9\u751f\u6210", {"surface_origin": true})
		BattleSurfaceState.Element.BLAZE:
			_controller.apply_environment_damage(unit, 2, "\u70c8\u7130\u751f\u6210")
		BattleSurfaceState.Element.ICE:
			var surcharge := RangerMoveSurchargeStatus.new()
			surcharge.stacks = 1
			surcharge.surcharge = 1
			unit.remove_status(surcharge.status_id)
			unit.add_status(surcharge)
		BattleSurfaceState.Element.SANDSTORM:
			var blind := RangerBlindStatus.new()
			blind.stacks = 1
			blind.maximum_range = 2
			blind.remaining_turn_ends = 1
			unit.remove_status(blind.status_id)
			unit.add_status(blind)
