extends EnemyBasicStrikeEffect
class_name FortressSnipeEffect

## 重新检查实际射界。只有弩手主动以桶为目标，误伤与连爆不继承引火加值。
func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log := true) -> bool:
	if targets.size() != 1:
		return false
	var origin: Vector2i = context.get("targeting_origin", context.user.cell)
	return BattleHexGrid.distance(origin, targets[0].cell) >= 2


func is_object_target_allowed(_context: Dictionary = {}, target: BattleObjectState = null) -> bool:
	return target != null and target.can_be_damaged() and target.definition.kind == BattleObjectDefinition.Kind.EXPLOSIVE_BARREL


static func barrel(c: BattleController, u: BattleUnitState, origin: Vector2i, card: CardData) -> BattleObjectState:
	var best: BattleObjectState
	var best_threat := -INF
	var best_count := 0
	for obj in c.battle_objects:
		if not obj.is_active() or not obj.definition.military_barrel or c.map_data.get_distance(origin, obj.cell) <= 2:
			continue
		if not c._targets_are_valid(u, card, [obj], false, "", CardEnums.CardPlayMode.NORMAL, {"targeting_origin": origin}):
			continue
		var hits := BattleHexLines.opponents(c, u, c.map_data.get_cells_in_range(obj.cell, 2))
		if hits.is_empty():
			continue
		var highest := -INF
		for t in hits:
			highest = maxf(highest, EnemyTargetSelectionService.score(c, u, t, origin))
		if highest > best_threat or (highest == best_threat and hits.size() > best_count):
			best_threat = highest
			best_count = hits.size()
			best = obj
	return best


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c: BattleController = context.controller
	var target: Variant = targets[0]
	var cell: Vector2i = target.cell
	var element := BattleSurfaceState.Element.FIRE if context.card.card_id == CardIds.ENEMY_FORTRESS_SNIPE else BattleSurfaceState.Element.AIR
	if target is BattleObjectState:
		target.explosion_bonus = 4
	strike_target(context, target)
	if target is BattleObjectState and target.is_active():
		target.explosion_bonus = 0
	c.enqueue_effect(c.apply_base_surface_element.bind(cell, element, {"source": context.user, "source_cell": context.user.cell}), [], 0, "元素弩箭", context)
