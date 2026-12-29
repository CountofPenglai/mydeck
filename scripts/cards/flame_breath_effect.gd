extends CardEffect
class_name FlameBreathEffect

const DAMAGE := 12
const HIT := {"fixed_damage": true, "area": true, "damage_kind": CardEnums.DamageKind.FIRE}


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c != null and u != null:
		for direction in 6:
			cells.append_array(BattleHexLines.fan(c.map_data, u.cell, direction, 4))
	return cells


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	var u: BattleUnitState = context.user
	return BattleHexLines.fan(context.controller.map_data, u.cell, BattleHexGrid.direction_index(u.cell, cell), 4)


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _log := true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and get_area_target_cells(context).has(targets[0])


func preview_area_hits(context: Dictionary, center: Vector2i) -> Array[DamageContext]:
	var hits: Array[DamageContext] = []
	for t in victims(context.controller, preview_affected_cells(context, center)):
		var hit := DamageContext.create(context.controller, context.user, t, DAMAGE)
		hit.metadata = HIT.duplicate()
		hits.append(hit)
	return hits


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if not are_targets_valid(context, targets):
		return
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var area := preview_affected_cells(context, targets[0])
	for target in victims(c, area):
		c.apply_damage(u, target, DAMAGE, "烈焰吐息", HIT)
	BattleSurfaceService.apply_fire_area(c, area, {"source": u, "direction": BattleHexGrid.direction_index(u.cell, targets[0])})


## 友军也受波及，同一多格角色只受一次直接伤害。
func victims(c: BattleController, area: Array[Vector2i]) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	for target in c.units:
		if target.is_deployed and target.is_alive() and target.get_occupied_cells().any(area.has):
			result.append(target)
	return result
