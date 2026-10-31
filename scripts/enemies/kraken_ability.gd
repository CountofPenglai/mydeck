extends RefCounted
class_name KrakenAbility

## 腕足的所有权、随机生成与回收生命周期；物件伤害仍交给通用物件结算。
static func can_spawn(c: BattleController, cell: Vector2i) -> bool:
	return c.map_data.is_valid_cell(cell) and c.map_data.get_cell_kind(cell) == BattleMapData.CellKind.FLOOR \
		and c.get_unit_at_cell(cell) == null and c.get_battle_object_at_cell(cell) == null

static func spawn_at(c: BattleController, owner: BattleUnitState, cell: Vector2i) -> BattleObjectState:
	if not owner.is_alive() or not can_spawn(c, cell):
		return null
	var arm := c.spawn_battle_object(BattleObjectDefinition.Kind.KRAKEN_ARM, cell)
	if arm == null:
		return null
	arm.owner = owner
	arm.owner_faction = owner.faction
	arm.combat_tags = ["enemy", "minion"]
	arm.threat_level = 1
	arm.current_health = c.rng.randi_range(7, 9)
	arm.definition.max_health = arm.current_health
	return arm

static func spawn_arms(c: BattleController, owner: BattleUnitState, count: int, center: Vector2i, radius: int) -> Array[BattleObjectState]:
	var result: Array[BattleObjectState] = []
	var candidates: Array[Vector2i] = []
	for cell in c.map_data.get_cells_in_range(center, radius):
		if can_spawn(c, cell):
			candidates.append(cell)
	for i in range(mini(count, candidates.size())):
		var index := c.rng.randi_range(0, candidates.size() - 1)
		var cell: Vector2i = candidates.pop_at(index)
		var arm := spawn_at(c, owner, cell)
		if arm != null:
			result.append(arm)
	return result

static func recycle_excess(c: BattleController, owner: BattleUnitState) -> int:
	var owned := BattleAttackCoverage.arms(c, owner)
	owned.sort_custom(func(a: BattleObjectState, b: BattleObjectState) -> bool:
		var left := _player_distance(c, a.cell)
		var right := _player_distance(c, b.cell)
		return left > right or (left == right and a.object_id < b.object_id))
	var count := 0
	for i in range(maxi(0, owned.size() - 4)):
		if owned[i].is_active():
			_remove(owned[i])
			count += 1
	if count > 0:
		owner.enemy_state.flat_damage_bonus += count
		owner.gain_armor(count * 3, {"controller": c, "reason": "kraken_recycle"})
		c.state_changed.emit()
	return count

static func clear_owned(c: BattleController, owner: BattleUnitState) -> void:
	# 死亡所有者不再提供覆盖，故清理直接检查对象所有权，不借存活覆盖查询。
	for object in c.battle_objects:
		if object.owner == owner and object.definition.kind == BattleObjectDefinition.Kind.KRAKEN_ARM:
			_remove(object)
	c.state_changed.emit()

static func _remove(arm: BattleObjectState) -> void:
	arm.current_health = 0
	arm.destroyed = true
	arm.destruction_queued = false

static func _player_distance(c: BattleController, cell: Vector2i) -> int:
	var distance := 999
	for player in c.player_units:
		if player.is_alive() and player.is_deployed:
			distance = mini(distance, c.map_data.get_distance(cell, player.cell))
	return distance
