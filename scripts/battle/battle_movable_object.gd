extends RefCounted
class_name BattleMovableObject

## 物件不占角色行动位、不触发借机或角色陷阱。只有配置为可移动的对象能进入此流程。
static func push(c: BattleController, obj: BattleObjectState, reference: Vector2i, distance: int, away: bool) -> int:
	if not obj.is_active() or not obj.definition.movable or obj.cell == reference:
		return 0
	var direction := BattleForcedMovement.direction_to(obj.cell, reference, away)
	var remaining := distance - int(c.surface_state.has_base(obj.cell, BattleSurfaceState.Element.EARTH))
	var moved := 0
	var slid := false
	while remaining > 0:
		var previous := obj.cell
		var cell := BattleForcedMovement.next_cell(previous, direction)
		if not away and BattleHexGrid.distance(previous, reference) <= 1:
			break
		var obstacle := c.get_battle_object_at_cell(cell)
		if not c.map_data.is_valid_cell(cell) or BattleElevation.blocks_push(c, previous, cell) \
				or c.get_unit_at_cell(cell) != null or (obstacle != null and obstacle.blocks_movement()):
			_destroy(c, obj, "碰撞")
			break
		var element := obj.definition.persistent_element
		if element != BattleSurfaceState.Element.NONE:
			var source := "object:%d" % obj.object_id
			c.surface_state.remove_persistent_source(previous, source)
			c.surface_state.add_persistent_source(cell, element, source, "battle_object")
		obj.cell = cell
		moved += 1
		remaining -= 1
		if BattleElevation.downhill(c, previous, cell):
			c.apply_object_damage(null, obj, 6, "坠落", DamageContext.fixed_metadata({"environmental": true}))
			if not obj.is_active():
				break
		if c.surface_state.has_base(cell, BattleSurfaceState.Element.FIRE):
			_destroy(c, obj, "引燃")
			break
		if not slid and c.surface_state.get_ground_effect(cell) == BattleSurfaceState.Element.ICE:
			remaining += BattleSurfaceState.SLIDE_STEPS
			slid = true
	if moved > 0:
		c.state_changed.emit()
	return moved


static func _destroy(c: BattleController, obj: BattleObjectState, reason: String) -> void:
	c.apply_object_damage(null, obj, obj.current_health, reason, {"environmental": true})


## 方向使用六向下标。同一次范围击退的所有目标使用同一个下标。
static func push_direction(c: BattleController, target: Variant, direction: int, steps: int, source: BattleUnitState) -> int:
	var behind := BattleForcedMovement.next_cell(target.cell, -BattleHexGrid.AXIAL_DIRECTIONS[direction])
	return c.force_move_away(target, behind, steps, source)


## 入口与其他第 0 层动作共用资格、支付与次数检查。
static func can_kick(c: BattleController, u: BattleUnitState, obj: BattleObjectState) -> bool:
	return BattleTactics.ready(c, u, "kick") and BattleTactics.valid_target(c, u, "kick", obj)


static func kick(c: BattleController, u: BattleUnitState, obj: BattleObjectState) -> bool:
	return BattleTactics.perform(c, u, "kick", obj)
