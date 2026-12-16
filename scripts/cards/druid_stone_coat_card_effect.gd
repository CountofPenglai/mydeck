extends CardEffect
class_name DruidStoneCoatCardEffect


func _init() -> void:
	uses_strike = true


func requires_weapon_choice(context: Dictionary = {}) -> bool:
	return context.get("druid_orientation", 0) == CardEnums.DruidOrientation.INVERTED


func uses_weapon_target_geometry(context: Dictionary = {}) -> bool:
	return requires_weapon_choice(context)


func is_object_target_allowed(_context: Dictionary = {}, _target: BattleObjectState = null) -> bool:
	return false


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	return target != null and target.faction != context.user.faction


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	if not requires_weapon_choice(context):
		c.apply_base_surface_element(u.cell, BattleSurfaceState.Element.EARTH, {"source":u, "source_cell":u.cell})
		c.resolution_runner.enqueue_after_current_effect_queue(_armor, [u, 2, context], "石衣护甲")
		return
	var earth := c.surface_state.get_element(u.cell) == BattleSurfaceState.Element.EARTH
	c.perform_unit_strike_with_options_and_after_effects(u, targets[0], context.card, 3 if earth else 0,
		1.0, "岩爪", context.get("equipment_slot", ""), {}, _armor.bind(u, 3, context) if earth else Callable())


func _armor(u: BattleUnitState, amount: int, context: Dictionary) -> void:
	if u.is_alive():
		u.gain_armor(amount, context)
