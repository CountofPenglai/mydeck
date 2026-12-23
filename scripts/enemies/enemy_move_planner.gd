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
		var plant := data.archetype_id == &"standard_bearer" and BattleStandard.should_plant(c, u)
		for move in data.moves:
			if data.archetype_id == CathedralBattle.REMAINS and not CathedralMoves.permits(u, move.move_id):
				continue
			if data.archetype_id == &"spectral_knight" and not SpectralKnightRules.permits(u, move):
				continue
			if data.archetype_id == &"standard_bearer" and plant != (move.move_id == &"banner_plant"):
				continue
			if data.archetype_id == &"punishment_knight" and move != state.curse_move and not PenitentRules.permits(u, move.move_id):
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
			var targets := reachable(c, u, move, costs)
			if not targets.is_empty():
				weight += _bonus(c, u, move.move_id, targets)
				weight = SunkenHuntCoordination.adjust_weight(c, u, move.move_id, targets, weight)
				weight = FishFormationRules.adjust_weight(c, u, move.move_id, targets, weight)
				if data.archetype_id == &"high_priest":
					weight = HighPriestRules.weight(c, u, move.move_id, targets, weight)
				if data.chapter == 2:
					match data.archetype_id:
						&"punishment_knight":
							if move != state.curse_move:
								weight = PenitentRules.weight(c, u, move.move_id, targets)
						&"standard_bearer":
							weight = BattleStandard.weight(c, u, move.move_id, targets, weight)
						_:
							weight = BastionInfantry.weight(c, u, move, targets, costs, weight)
				var final_weight := float(EnemyCurseRules.weight(u)) if move == state.curse_move else float(weight)
				if data.archetype_id == &"spectral_knight" and move != state.curse_move:
					final_weight = SpectralKnightRules.weight(c, u, move.move_id)
				if data.archetype_id == &"abyss_scale":
					final_weight = AbyssScaleRules.weight(c, u, move.move_id, targets, final_weight)
				if data.archetype_id in [CathedralBattle.PALADIN, CathedralBattle.REMAINS]:
					final_weight = CathedralMoves.weight(c, u, move.move_id, final_weight)
				if final_weight > 0:
					root.children.append(EnemyDecisionNode.leaf(move.move_id, final_weight, {"move": move, "targets": targets}))
		return root)


static func _can_declare(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition) -> bool:
	if move.move_id == &"phalanx_echo" and BattleHexLines.opponents(c, u, PhalanxAttackEffect.rings(c.map_data, u.cell)).is_empty():
		return false
	var cost := 0
	var uses := {}
	for key in move.action_ids:
		var id := StringName(key)
		if id == CardIds.ENEMY_ABYSS_RETURN and not AbyssScaleRules.can_pair(c, u):
			continue
		var card := CardRegistry.get_card(id)
		if not EnemyMoveAuthority.available(u, id) or card == null or card.is_movement_blocked_for(u):
			return false
		var limit := int(u.enemy_state.enemy_data.action_limits[id])
		uses[id] = int(uses.get(id, 0)) + 1
		if limit >= 0 and int(u.enemy_state.action_uses.get(id, 0)) + int(uses[id]) > limit:
			return false
		cost += card.ap_cost
	return cost <= u.get_max_ap(c.config)


static func reachable(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, costs: EnemyMovementCosts) -> Array:
	var total := u.get_max_ap(c.config)
	var budget := total - EnemyMovePosition.reserve(c, u, move, total)
	var card := CardRegistry.get_card(StringName(move.action_ids[0]))
	var targets: Array = []
	for cell in EnemyMovePosition.origins(c, u, move, budget, costs):
		for option in EnemyMovePosition.opening_options(c, u, move, card, cell):
			if move.move_id == &"champion_cleave":
				# 横斩采用同一落点同一朝向下可同时命中的角色，不能合并不同朝向的人数。
				var victims := FishChampionCleaveEffect.victims(c, u, cell, option.targets[0])
				if victims.size() >= 2:
					return victims
				if targets.is_empty():
					targets.assign(victims)
				continue
			# 无需选目标的动作只需要证明存在一个可行起点，实际走位仍在执行时评分。
			if option.targets.is_empty():
				return [u]
			var target: Variant = option.targets[0]
			if not targets.has(target):
				targets.append(target)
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
	return commit(c, u, chosen.payload.get("move") as EnemyMoveDefinition, round_number, chosen.payload.get("targets", []))


## 随机选招、协同军令和召唤物指定招式统一登记公开承诺。
static func commit(c: BattleController, u: BattleUnitState, move: EnemyMoveDefinition, round_number: int, targets: Array = []) -> EnemyIntentPlan:
	if move == null:
		move = EnemyMoveDefinition.new()
		move.move_id = &"wander"
		move.label = "游荡"
		move.description = "本回合仅按战斗风格调整位置。"
	var state := u.enemy_state
	state.intent_serial += 1
	state.last_move_id = move.move_id
	if move.move_id == &"fortress_snipe":
		state.runtime_state.unloaded = true
	FishMoveRules.record(state, move.move_id)
	EnemyCurseRules.record(u, move)
	var plan := EnemyIntentPlan.new()
	var types := PackedInt32Array()
	types.resize(move.action_ids.size())
	types.fill(EnemyIntentCategory.Type.ATTACK)
	plan.configure_scheme(types, move.base_caps, EnemyIntentCategory.Type.DEFEND, round_number, move.move_id)
	plan.move = move
	plan.fallback_declaration = null
	for i in move.action_ids.size():
		var step := plan.declarations[i]
		step.mode = EnemyIntentDeclaration.Mode.CORE
		step.planned_action_count = 1
		step.declaration_serial = state.intent_serial
		step.card_id = StringName(move.action_ids[i])
		step.card_label = CardRegistry.get_card(step.card_id).card_name
		if step.card_id in [CardIds.ENEMY_ABYSS_GLUTTONY, CardIds.ENEMY_GOD_ORACLE] or (move == state.curse_move and i == 0):
			step.category = EnemyIntentCategory.Type.CURSE
			plan.primary_intents[i] = step.category
		elif step.card_id in [CardIds.ENEMY_PALADIN_GUARD, CardIds.ENEMY_GOD_SHIELD, CardIds.ENEMY_GOD_STRIP, CardIds.ENEMY_SIEGE_BRACE, CardIds.ENEMY_SIEGE_COVER, CardIds.ENEMY_SIEGE_WATCH, CardIds.ENEMY_PENITENT_MARCH, CardIds.ENEMY_BANNER_RETURN, CardIds.ENEMY_WALL_WATCH, CardIds.ENEMY_FORTRESS_LOAD, CardIds.ENEMY_ABYSS_HIDE, CardIds.ENEMY_STILL_WATER_HIDE, CardIds.ENEMY_ANCHOR_GUARD, CardIds.ENEMY_PARRY, CardIds.ENEMY_CHAMPION_PARRY, CardIds.ENEMY_GUARD_COVER]:
			step.category = EnemyIntentCategory.Type.DEFEND
			plan.primary_intents[i] = step.category
		elif step.card_id in [CardIds.ENEMY_SPECTRAL_ORDER, CardIds.ENEMY_BANNER_ADVANCE, CardIds.ENEMY_BANNER_PLANT, CardIds.ENEMY_MARTIN_BANDAGE, CardIds.ENEMY_PRIEST_TIDE, CardIds.ENEMY_PRIEST_HEAL, CardIds.ENEMY_LAKE_HEAL, CardIds.ENEMY_LAKE_BLESS]:
			step.category = EnemyIntentCategory.Type.UTILITY
			plan.primary_intents[i] = step.category
		step.inherit_slot = move.inherit_from[i]
		if step.inherit_slot >= 0:
			step.target_source = EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL
			step.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
	EnemyMoveWarning.publish(c, u, plan, targets)
	if state.enemy_data.archetype_id == &"spectral_knight":
		SpectralRelics.wake(c, u, plan)
	return plan
