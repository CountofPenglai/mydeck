extends RefCounted
class_name EnemyMovePlanner

## 只读评估与正式声明分离。只有 declare 推进随机序列并登记间隔，不依赖招式是否最终发动。
static func candidates(c: BattleController, u: BattleUnitState) -> EnemyDecisionNode:
	return BattlePlanningQueries.evaluate(c, func() -> EnemyDecisionNode:
		var root := EnemyDecisionNode.new()
		root.node_id = &"moves"
		var state := u.enemy_state
		var data := state.enemy_data
		var costs := EnemyMovementCosts.new(c, u, true, true)
		if data.archetype_id == &"phalanx":
			var next := PhalanxAttackEffect.candidate(c, u)
			if next != null:
				root.children.append(next)
			return root
		if data.archetype_id in [SunkenHuntCoordination.ANCHOR, SunkenHuntCoordination.HUNTER]:
			var next := SunkenHuntCoordination.candidate(c, u, costs)
			if next != null:
				root.children.append(next)
			return root
		var plant := data.archetype_id == &"standard_bearer" and BattleStandard.should_plant(c, u)
		for move in data.moves:
			if data.archetype_id == CathedralBattle.REMAINS and not CathedralMoves.permits(u, move.move_id):
				continue
			if data.archetype_id == &"spectral_knight" and not SpectralKnightRules.permits(u, move):
				continue
			if data.archetype_id == &"standard_bearer" and plant != (move.move_id == &"banner_plant"):
				continue
			if data.archetype_id == &"punishment_knight" and not PenitentRules.permits(u, move.move_id):
				continue
			if data.chapter == 2 and not BastionInfantry.permits(u, move):
				continue
			if data.archetype_id == &"high_priest" and not HighPriestRules.scheduled(u, move.move_id):
				continue
			var weight := int(data.move_weights.get(move.move_id, 0))
			if state.last_move_id == move.move_id:
				weight = int(data.repeat_weights.get(move.move_id, weight))
			if weight <= 0 or not move.permits_weapon(state) or not FishMoveRules.permits(state, move) or not _can_declare(c, u, move):
				continue
			var reach := {}
			var targets := reachable(c, u, move, costs, reach)
			var sprint := u.turn_serial == 0 and data.enemy_rank == EnemyEnums.EnemyRank.NORMAL and bool(reach.get("needs_dash", false))
			if sprint and not move.sprint_followup:
				continue
			if not targets.is_empty():
				weight += _bonus(c, u, move.move_id, targets)
				weight = FishFormationRules.adjust_weight(c, u, move, targets, weight, costs, reach)
				if data.archetype_id == &"high_priest":
					weight = HighPriestRules.weight(c, u, move.move_id, targets, weight)
				var final_weight := float(weight)
				if data.chapter == 2:
					match data.archetype_id:
						&"punishment_knight":
							final_weight = PenitentRules.weight(c, u, move.move_id, reach)
						&"standard_bearer":
							final_weight = BattleStandard.weight(c, u, move.move_id, targets, weight)
						_:
							final_weight = BastionInfantry.weight(c, u, move, targets, costs, weight)
				if data.archetype_id == &"spectral_knight":
					final_weight = SpectralKnightRules.weight(c, u, move.move_id, targets)
				if data.archetype_id == &"abyss_scale":
					final_weight = AbyssScaleRules.weight(c, u, move.move_id, targets, final_weight)
				if data.archetype_id in [CathedralBattle.PALADIN, CathedralBattle.REMAINS]:
					final_weight = CathedralMoves.weight(c, u, move.move_id, final_weight)
				if final_weight > 0:
					root.children.append(EnemyDecisionNode.leaf(move.move_id, final_weight, {"move": move, "targets": targets, "sprint": sprint}))
		return root)


static func _can_declare(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition) -> bool:
	var cost := 0
	var uses := {}
	for key in move.action_ids:
		var id := StringName(key)
		var card := CardRegistry.get_card(id)
		if not EnemyMoveAuthority.available(u, id) or card == null or card.is_movement_blocked_for(u):
			return false
		var limit := int(u.enemy_state.enemy_data.action_limits[id])
		uses[id] = int(uses.get(id, 0)) + 1
		if limit >= 0 and int(u.enemy_state.action_uses.get(id, 0)) + int(uses[id]) > limit:
			return false
		cost += card.ap_cost
	return cost <= u.get_max_ap(c.config)


static func reachable(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, costs: EnemyMovementCosts, report := {}) -> Array:
	var total := u.get_max_ap(c.config)
	var card := CardRegistry.get_card(StringName(move.action_ids[0]))
	var targets: Array = []
	var can_walk := false
	for cell in EnemyMovePosition.origins(c, u, move, total, costs, true):
		for option in EnemyMovePosition.opening_options(c, u, move, card, cell):
			# 无需选目标的动作只需要证明存在一个可行起点，实际走位仍在执行时评分。
			if option.targets.is_empty():
				return [u]
			if cell == u.cell or costs.get_ap_cost(cell) == 0:
				can_walk = true
			var target: Variant = option.targets[0]
			if move.move_id == &"champion_double" and c.map_data.get_distance(cell, target.cell) == 3:
				report.spear_edge = true
			if move.move_id == &"penitent_ride" and not report.has("hazard"):
				var lane := PenitentRoutes.route(c, u, cell, target, u.enemy_state.runtime_state.has("broken"))
				if lane.get("damage", 0) > 0:
					report.hazard = true
			if move.move_id in [&"penitent_verdict", &"penitent_sentence"]:
				var wild := move.move_id == &"penitent_sentence"
				var landing := PenitentAttacks.landing(c, u, target, cell, wild)
				if landing.cell == BattleHexGrid.INVALID_CELL:
					continue
				if landing.count >= (2 if wild else 1):
					report.throw_bonus = true
			if not targets.has(target):
				targets.append(target)
	report.needs_dash = not targets.is_empty() and not can_walk
	return targets


static func _bonus(c: BattleController, u: BattleUnitState, id: StringName, targets: Array) -> int:
	var bonus := FishMoveRules.bonus(c, u, id, targets)
	for target in targets:
		match id:
			&"blade_pursuit":
				var ratio := EnemyTendencyRules.health_ratio(target)
				bonus = maxi(bonus, 20 if ratio <= 0.25 else (10 if ratio <= 0.5 else 0))
			&"blade_charge":
				if c.map_data.get_distance(u.cell, target.cell) > u.get_attack_range():
					return 10
			&"bow_cover":
				if BattleCombatConditions.has_adjacent_ally(c, u, target):
					return 10
			&"bow_retreat":
				if EnemyTendencyRules.nearest_distance(c, u, u.cell) <= 2:
					return 10
	return bonus


static func declare(c: BattleController, u: BattleUnitState, round_number: int) -> EnemyIntentPlan:
	var chosen := EnemyDecisionTree.choose(candidates(c, u), {}, c.rng)
	var plan := commit(c, u, chosen.payload.get("move") as EnemyMoveDefinition, round_number, chosen.payload.get("targets", []))
	plan.sprint_followup = chosen.payload.get("sprint", false)
	return plan


## 随机选招、协同军令和召唤物指定招式统一登记公开承诺。
static func commit(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, round_number: int, targets: Array = []) -> EnemyIntentPlan:
	if move == null:
		move = EnemyMoveDefinition.new()
		move.move_id = &"sprint_close"
		move.label = "疾跑贴近"
		move.description = "以剩余移动距离和疾跑接近目标，本回合不攻击。"
	var state := u.enemy_state
	state.intent_serial += 1
	if move.move_id == &"champion_charge":
		state.runtime_state.breakout = state.last_move_id != &"champion_parry"
	if move.move_id != &"sprint_close" and state.enemy_data.archetype_id in [SunkenHuntCoordination.ANCHOR, SunkenHuntCoordination.HUNTER] and SunkenHuntCoordination.partner(c, u) == null:
		state.runtime_state.solo_last = move.move_id
	PhalanxAttackEffect.record(u, move.move_id)
	if state.enemy_data.archetype_id == &"punishment_knight":
		state.runtime_state.erase("first_frenzy")
	state.last_move_id = move.move_id
	CathedralMoves.record(u, move.move_id)
	BastionInfantry.record(state, move.move_id)
	FishMoveRules.record(state, move.move_id)
	var plan := EnemyIntentPlan.new()
	var actions := move.action_ids.duplicate()
	var caps := move.base_caps.duplicate()
	var inherit := move.inherit_from.duplicate()
	if move.move_id == &"abyss_charge" and AbyssScaleRules.frenzy(u):
		actions.append(String(CardIds.ENEMY_ABYSS_RETURN))
		caps.append(1)
		inherit.append(-1)
	var funeral := move.move_id in [&"phalanx_echo", &"phalanx_crack"] and state.curse_move != null and EnemyMoveAuthority.available(u, StringName(state.curse_move.action_ids[0]))
	if funeral:
		actions.append(state.curse_move.action_ids[0])
		caps.append(0)
		inherit.append(-1)
	var types := PackedInt32Array()
	types.resize(actions.size())
	types.fill(EnemyIntentCategory.Type.ATTACK)
	plan.configure_scheme(types, caps, EnemyIntentCategory.Type.DEFEND, round_number, move.move_id)
	plan.move = move
	plan.fallback_declaration = null
	for i in actions.size():
		var step := plan.declarations[i]
		step.mode = EnemyIntentDeclaration.Mode.CORE
		step.planned_action_count = 1
		step.declaration_serial = state.intent_serial
		step.card_id = StringName(actions[i])
		if step.card_id == CardIds.ENEMY_PENITENT_RIDE:
			step.berserk = state.runtime_state.has("broken")
		step.card_label = CardRegistry.get_card(step.card_id).card_name
		if step.card_id in [CardIds.ENEMY_ABYSS_GLUTTONY, CardIds.ENEMY_GOD_ORACLE] or (move == state.curse_move and i == 0) or (funeral and i == 1):
			step.category = EnemyIntentCategory.Type.CURSE
			plan.primary_intents[i] = step.category
		elif step.card_id in [CardIds.ENEMY_SPECTRAL_DANCE, CardIds.ENEMY_RELIC_SWORD, CardIds.ENEMY_PALADIN_GUARD, CardIds.ENEMY_GOD_SHIELD, CardIds.ENEMY_GOD_STRIP, CardIds.ENEMY_SIEGE_DEFENSE, CardIds.ENEMY_BANNER_RETURN, CardIds.ENEMY_ABYSS_HIDE, CardIds.ENEMY_STILL_WATER_HIDE, CardIds.ENEMY_ANCHOR_GUARD, CardIds.ENEMY_PARRY, CardIds.ENEMY_GUARD_BRACE, CardIds.ENEMY_GUARD_COVER]:
			step.category = EnemyIntentCategory.Type.DEFEND
			plan.primary_intents[i] = step.category
		elif step.card_id in [CardIds.ENEMY_SPECTRAL_ORDER, CardIds.ENEMY_BANNER_ADVANCE, CardIds.ENEMY_MARTIN_BANDAGE, CardIds.ENEMY_PRIEST_TIDE, CardIds.ENEMY_PRIEST_HEAL, CardIds.ENEMY_LAKE_HEAL, CardIds.ENEMY_HUNTER_NET]:
			step.category = EnemyIntentCategory.Type.UTILITY
			plan.primary_intents[i] = step.category
		step.inherit_slot = inherit[i]
		if step.inherit_slot >= 0:
			step.target_source = EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL
			step.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
	EnemyMoveWarning.publish(c, u, plan, targets)
	if funeral:
		var curse := plan.declarations[1]
		curse.card_label = "送葬钟声·" + curse.card_label
		if state.curse_move.warning_kind == EnemyIntentDeclaration.TargetKind.AREA:
			curse.target_kind = EnemyIntentDeclaration.TargetKind.AREA
			curse.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
			curse.target_source = EnemyIntentDeclaration.TargetSource.DECLARATION
			EnemyCurseRules.publish(c, u, curse, state.curse_move)
	if state.enemy_data.archetype_id == &"spectral_knight":
		SpectralRelics.wake(c, u, plan)
	return plan
