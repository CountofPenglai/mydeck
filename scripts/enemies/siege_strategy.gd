extends RefCounted
class_name SiegeStrategy

## 按存活组合生成整套军令。只给存在实际配合路线的候选赋权，最后才应用声明惩罚。
const S := &"siege_shield"
const K := &"holy_bastion_commander"
const H := &"siege_hammer"


static func choose(c: BattleController, options: Array[SiegeOrder]) -> SiegeOrder:
	var root := EnemyDecisionNode.new()
	root.node_id = &"siege"
	for o in options:
		if o != null and o.weight > 0:
			root.children.append(EnemyDecisionNode.leaf(o.id, o.weight, {"order": o}))
	return EnemyDecisionTree.choose(root, {}, c.rng).payload.get("order")


static func coordinated(c: BattleController, team: Dictionary) -> Array[SiegeOrder]:
	var s := team.get(S) as BattleUnitState
	var k := team.get(K) as BattleUnitState
	var h := team.get(H) as BattleUnitState
	var last: StringName = k.enemy_state.runtime_state.get("last_order", &"")
	var flank := SiegeGeometry.breach(c, s, k, h)
	var result: Array[SiegeOrder] = []
	var players := SiegeGeometry.players(c, k)
	if players.is_empty():
		return result
	if h == null:
		var hold := SiegeOrder.new(&"hold", 10 if k.get_current_health() * 2 > k.get_max_health() else 25, {S: &"siege_cover", K: &"siege_press"})
		hold.gather = k.cell
		hold.target = players[0].unit_id
		if last != hold.id:
			result.append(hold)
		for t in players:
			if s.cell_distance_to(t) > 2:
				continue
			var cell := BattleForcedMovement.projected_pull(c, t, s.cell, 1, s)
			if c.map_data.get_distance(k.cell, cell) > 2:
				continue
			var pull := SiegeOrder.new(&"pull", 30 if k.cell_distance_to(t) > 2 else 15, {S: &"siege_flail", K: &"siege_press"})
			pull.target = t.unit_id
			pull.blocker = t.unit_id
			pull.pull_end = cell
			result.append(pull)
			break
		if flank != null:
			flank.weight = 30 if EnemyTendencyRules.nearest_distance(c, k, k.cell) > 3 else 10
			result.append(flank)
		return result
	var crowded := BattleHexLines.opponents(c, h, c.map_data.get_cells_in_range(h.cell, 2)).size() >= 2
	var push := SiegeOrder.new(&"clear", 15, {S: &"siege_brace", K: &"siege_press", H: &"siege_leap"})
	var recall := SiegeOrder.new(&"recall", 5, {S: &"siege_cover", K: &"siege_feint", H: &"siege_retreat"})
	var can_recall := SiegeGeometry.recall(c, recall, s, k, h)
	var best := -INF
	for t in players:
		var trial := SiegeOrder.new(push.id, push.weight, push.moves)
		if not SiegeGeometry.prepare_jump(c, trial, s, h, t):
			continue
		var priority := 10000.0 * int(trial.shield == t.cell) - 100.0 * k.cell_distance_to(t) + EnemyTargetSelectionService.score(c, k, t)
		if priority > best:
			push = trial
			best = priority
	if s == null:
		if flank != null:
			flank.weight = 35
		recall.weight += 20 * int(crowded) + 10 * int(k.cell_distance_to(h) > 4)
	else:
		var pressure := crowded and (flank == null or h.cell_distance_to(s) >= 3)
		var exposed := flank != null and h.cell_distance_to(SiegeGeometry.target(c, flank.target)) == 1
		var weights := [20, 15, 65] if pressure else ([25, 60, 15] if exposed else [60, 30, 10])
		push.weight = weights[0] * (0.5 if last == push.id else 1.0)
		if flank != null:
			flank.weight = weights[1] * (0.5 if last == flank.id else 1.0)
		recall.weight = weights[2]
	if push.target >= 0:
		result.append(push)
	if flank != null:
		result.append(flank)
	if can_recall and last != recall.id:
		result.append(recall)
	return result


static func independent(c: BattleController, u: BattleUnitState, team: Dictionary) -> Array[SiegeOrder]:
	var options: Array[SiegeOrder] = []
	var role := u.enemy_state.enemy_data.archetype_id
	var targets := SiegeGeometry.players(c, u)
	if targets.is_empty():
		return options
	targets.sort_custom(func(a, b): return u.cell_distance_to(a) < u.cell_distance_to(b) if u.cell_distance_to(a) != u.cell_distance_to(b) else EnemyTargetSelectionService.precedes(c, u, a, b))
	var t := targets[0]
	var d := u.cell_distance_to(t)
	var n := BastionInfantry.adjacent_count(c, u, u.cell)
	match role:
		K:
			var rush := SiegeGeometry.breach(c, null, u, null)
			if rush != null:
				rush.weight = 30 if d > 2 else 10
				options.append(rush)
			var victims := BattleHexLines.opponents(c, u, HolySpearEffect.aim(c, u, u.cell, false))
			if not victims.is_empty():
				options.append(SiegeOrder.new(&"sweep", 30 if victims.size() >= 2 else 10, {K: &"siege_sweep"}))
		S:
			if team.has(H):
				var hammer := team[H] as BattleUnitState
				if u.enemy_state.runtime_state.get("last_order") != &"protect":
					var protect := SiegeOrder.new(&"protect", 30 if EnemyTendencyRules.health_ratio(hammer) <= 0.5 else 15, {S: &"siege_cover"})
					protect.gather = hammer.cell
					options.append(protect)
				if d <= 2:
					var pull := SiegeOrder.new(&"intercept", 25 if BastionInfantry.adjacent_count(c, hammer, hammer.cell) >= 2 else 10, {S: &"siege_flail"})
					for x in targets:
						if u.cell_distance_to(x) <= 2 and (pull.blocker < 0 or x.cell_distance_to(hammer) < SiegeGeometry.target(c, pull.blocker).cell_distance_to(hammer)):
							pull.blocker = x.unit_id
					pull.pull_end = BattleForcedMovement.projected_pull(c, SiegeGeometry.target(c, pull.blocker), u.cell, 1, u)
					options.append(pull)
				options.append(SiegeOrder.new(&"watch", 10, {S: &"siege_watch"}))
			else:
				if d <= 2:
					var combo := SiegeOrder.new(&"pursue", 25 if d == 2 else 10, {S: &"siege_pursue"})
					combo.target = t.unit_id
					combo.blocker = t.unit_id
					options.append(combo)
				if d == 1:
					var bash := SiegeOrder.new(&"bash", 25 if n >= 2 else 10, {S: &"siege_bash"})
					bash.target = t.unit_id
					options.append(bash)
		H:
			var fury := SiegeOrder.new(&"fury", 10, {H: &"siege_fury"})
			if SiegeGeometry.prepare_jump(c, fury, null, u, t) and fury.landing != BattleHexGrid.INVALID_CELL:
				options.append(fury)
			if not BattleApproachPath.adjacent(c, u, u.cell, t.cell, 2).is_empty():
				var close := SiegeOrder.new(&"crush", 15, {H: &"siege_crush"})
				close.target = t.unit_id
				options.append(close)
			if n > 0:
				options.append(SiegeOrder.new(&"circle", 25 if n >= 2 else 5, {H: &"siege_circle"}))
	return options
