extends RefCounted
class_name BattleStandard

## 持旗者与落地旗共用范围查询。旗已落地后独立于持有者，毁旗不能恢复携带光环。
static func placed(c: BattleController, u: BattleUnitState) -> BattleObjectState:
	for flag in c.battle_objects:
		if flag.definition.kind == BattleObjectDefinition.Kind.BATTLE_STANDARD and flag.owner == u and flag.is_active():
			return flag
	return null


static func aura(u: BattleUnitState) -> int:
	var c := u.battle_controller
	if c == null or not u.is_deployed or u.enemy_state == null or u.enemy_state.enemy_data.chapter != 2:
		return 0
	for other in c.enemy_units:
		if other.enemy_state != null and other.enemy_state.enemy_data.archetype_id == &"standard_bearer" and other.enemy_state.active_weapon_index == 0 \
				and other.is_alive() and other.is_deployed and u.cell_distance_to(other) <= 3:
			return 1
	for flag in c.battle_objects:
		if flag.definition.kind == BattleObjectDefinition.Kind.BATTLE_STANDARD and flag.is_active() and flag.owner_faction == u.faction \
				and c.map_data.get_distance(flag.cell, u.cell) <= 3:
			return 1
	return 0


static func placement(c: BattleController, u: BattleUnitState) -> Vector2i:
	var best := BattleHexGrid.INVALID_CELL
	var value := -INF
	var t := victim(c, u)
	var approach: Array[Vector2i] = []
	if t != null:
		approach = BattleApproachPath.adjacent(c, u, u.cell, t.cell, 2)
	for cell in BattleHexGrid.neighbors(u.cell):
		if not c.map_data.is_valid_cell(cell) or c.get_unit_at_cell(cell) != null or c.get_battle_object_at_cell(cell) != null:
			continue
		var score := float(EnemyTendencyRules.nearest_distance(c, u, cell))
		if approach.has(cell):
			score -= 1000.0
		for ally in BastionInfantry.allies(c, u, cell, 3):
			score += 100.0 + (10.0 if BastionInfantry.adjacent_count(c, ally, ally.cell) > 0 else 0.0)
		if score > value:
			best = cell
			value = score
	return best


static func defenders(c: BattleController, u: BattleUnitState, cell: Vector2i) -> int:
	return mini(2, BastionInfantry.allies(c, u, cell, 1).size())


static func lethal(c: BattleController, u: BattleUnitState, t: BattleUnitState) -> bool:
	if t.has_status("block") or t.is_stealthed() or GuardStatus.receiver(c, u, t, true) != t:
		return false
	var sword := u.enemy_state.enemy_data.reserve_weapon_equipment
	var damage := sword.base_damage + u.get_damage_bonus({"controller": c, "resolved_damage_type": sword.damage_type, "target": t})
	damage += 2 * BastionCrossfire.stacks(c, u, t)
	return AdventureBattleDangerService.scale_damage(damage, u, {"target": t}) >= t.get_current_health() + t.get_armor_stacks() + t.get_damage_reduction({"controller": c, "source": u, "strike": true})


static func victim(c: BattleController, u: BattleUnitState) -> BattleUnitState:
	var legal := []
	var dying := []
	for t in c.get_opposing_units(u):
		if t.is_deployed and not c.is_unit_concealed(t) and not BattleApproachPath.adjacent(c, u, u.cell, t.cell, 2).is_empty():
			legal.append(t)
			if lethal(c, u, t):
				dying.append(t)
	return EnemyTargetSelectionService.select(c, u, dying if not dying.is_empty() else legal)


static func should_plant(c: BattleController, u: BattleUnitState) -> bool:
	if u.enemy_state.active_weapon_index != 0 or not u.can_start_voluntary_movement() or placement(c, u) == BattleHexGrid.INVALID_CELL:
		return false
	if u.enemy_state.runtime_state.has("lost_ally"):
		return true
	var t := victim(c, u)
	return t != null and lethal(c, u, t)


static func expire_mark(c: BattleController, u: BattleUnitState) -> void:
	var state := u.enemy_state.runtime_state
	if not state.has("marked"):
		return
	for t in c.units:
		if t.unit_id == state.marked and t.standard_mark_turn == state.mark_turn:
			t.standard_mark_turn = -1
	state.erase("marked")


static func on_death(c: BattleController, t: BattleUnitState) -> void:
	if t.enemy_state.enemy_data.archetype_id == &"standard_bearer":
		expire_mark(c, t)
	for u in c.enemy_units:
		if u != t and u.faction == t.faction and u.enemy_state != null and u.enemy_state.enemy_data.archetype_id == &"standard_bearer":
			u.enemy_state.runtime_state.lost_ally = true


static func path_back(c: BattleController, u: BattleUnitState) -> Array[Vector2i]:
	var flag := placed(c, u)
	if flag == null:
		return []
	return BattleApproachPath.adjacent(c, u, u.cell, flag.cell, 4)


static func weight(c: BattleController, u: BattleUnitState, id: StringName, targets: Array, base: int) -> int:
	var last := u.enemy_state.last_move_id
	var score := 10
	match id:
		&"banner_advance":
			if EnemyTendencyRules.nearest_distance(c, u, u.cell) > 4:
				score += 20
			var engaged := false
			for t in c.enemy_units:
				if t != u and t.is_alive() and t.is_deployed and BastionInfantry.adjacent_count(c, t, t.cell) > 0:
					engaged = true
			if not engaged:
				score += 10
		&"banner_signal":
			for t in targets:
				var count := 0
				for ally in c.enemy_units:
					if ally == u or not ally.is_alive() or not ally.is_deployed or ally.enemy_state == null:
						continue
					var ranged := ally.enemy_state.get_active_weapon().range_type == EquipmentData.WeaponRangeType.RANGED
					if ally.cell_distance_to(t) <= ally.get_attack_range() and (not ranged or c.targeting.has_line_of_sight(ally.cell, t.cell)):
						count += 1
				score = maxi(score, 10 + 10 * mini(count, 2))
		&"banner_lead":
			score += 10 if BastionInfantry.adjacent_count(c, u, u.cell) == 0 else 0
			for t in targets:
				if t is BattleUnitState and lethal(c, u, t):
					return score + 15
			return score
		&"banner_surround":
			var count := 0
			for t in targets:
				count = maxi(count, defenders(c, u, t.cell))
			return [0, 20, 35][count]
		&"banner_return":
			var flag := placed(c, u)
			if flag == null or last == id or u.enemy_state.runtime_state.get("plant_turn", -1) == u.turn_serial or path_back(c, u).is_empty():
				return 0
			score = 5 + 10 * int(c.map_data.get_distance(u.cell, flag.cell) > 3)
			score += 20 * int(BastionInfantry.adjacent_count(c, u, flag.cell) > 0)
			score += 5 * int(BastionInfantry.allies(c, u, flag.cell, 3).size() >= 2)
			return score + 5 * int(u.get_current_health() * 2 <= u.get_max_health())
		_:
			return base
	return score >> 1 if last == id else score
