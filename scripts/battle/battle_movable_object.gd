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


## 推踢的动作入口，解锁由天赋提供。未配置此能力时不会开放。
static func can_kick(c: BattleController, u: BattleUnitState, obj: BattleObjectState) -> bool:
	return u.battle_action_flags.get("kick_unlocked", false) and u.current_ap >= 1 \
		and obj.is_active() and obj.definition.movable and c.battle_objects.has(obj) \
		and c.map_data.get_distance(u.cell, obj.cell) == 1


static func kick(c: BattleController, u: BattleUnitState, obj: BattleObjectState) -> bool:
	if not c._can_submit_turn_action(u, "推踢", false) or not can_kick(c, u, obj):
		return false
	return c.push_action_frame(BattleActionFrame.create(_resolve_kick, [c, u, obj], 0, "推踢", {"unit": u, "ap_cost": 1}))


static func _resolve_kick(c: BattleController, u: BattleUnitState, obj: BattleObjectState) -> void:
	if not c._is_turn_action_execution_valid(u) or not can_kick(c, u, obj):
		return
	u.current_ap -= 1
	c._record_action_ap_spent(u, 1)
	c._close_ranger_combo_window(u)
	push(c, obj, u.cell, 3, true)
