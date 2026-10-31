extends RefCounted
class_name HungryFishAbility

## 出场保护与最终死亡铺水；被坚韧截断的死亡不会进入on_death。
static func on_battle_started(_controller: BattleController, unit: BattleUnitState) -> void:
	unit.add_status(TenacityStatus.new())

static func on_death(controller: BattleController, unit: BattleUnitState, context: Dictionary) -> void:
	controller.enqueue_effect(Callable(HungryFishAbility, "_spread_water"), [controller, unit.cell], 0, "饥饿鱼人：死亡水域", context)

static func _spread_water(controller: BattleController, center: Vector2i) -> void:
	for cell in controller.map_data.get_cells_in_range(center, 1):
		controller.apply_base_surface_element(cell, BattleSurfaceState.Element.WATER)
