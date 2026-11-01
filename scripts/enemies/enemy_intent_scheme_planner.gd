extends RefCounted
class_name EnemyIntentSchemePlanner

# 只有此入口消费意图随机数。可用性查询和虚拟资源记账不修改真实牌区或公开计划。
static func pick_weighted(weights: PackedFloat32Array, roll: float) -> int:
	var total := 0.0
	for w in weights:
		total += maxf(0.0, w)
	if total <= 0.0:
		return -1
	var point := clampf(roll, 0.0, 0.999999999) * total
	for i in range(weights.size()):
		point -= maxf(0.0, weights[i])
		if weights[i] > 0 and point < 0.0:
			return i
	return -1

static func build(c: BattleController, u: BattleUnitState, round_number: int) -> EnemyIntentPlan:
	return BattlePlanningQueries.evaluate(c, func() -> EnemyIntentPlan: return _build(c, u, round_number))


static func _build(c: BattleController, u: BattleUnitState, round_number: int) -> EnemyIntentPlan:
	u.enemy_state.behavior_state_id = EnemyBehaviorStateService.choose_state(c, u)
	u.enemy_state.runtime_state["retain_core_cards"] = EnemyTendencyRules.health_ratio(u) > 0.5
	u.enemy_state.intent_serial += 1
	var count := clampi(EnemyIntentPlanner._get_profile(u).primary_intent_count, 1, 6)
	var candidates := EnemyBehaviorRules.candidates(c, u)
	var errors := EnemyTendencyRules.validate(EnemyTendencyRules.tags(u))
	if u.enemy_state.enemy_data.behavior_pool.is_empty():
		errors.append("未配置通用行为池")
	for id in u.enemy_state.enemy_data.behavior_pool:
		if id not in ["cards", "basic_attack"] and not EnemyGenericIntentRules.CATEGORIES.has(id) and not id.begins_with("card:"):
			errors.append("未知行为：" + id)
	for id in u.enemy_state.enemy_data.intent_scheme_ids:
		if not EnemyIntentSchemeRules.IDS.has(id) and ChapterOneIntentSchemeCatalog.find(StringName(id)) == null:
			errors.append("未知方案：" + id)
	if not errors.is_empty():
		c._emit_log("%s 意图配置无效：%s" % [u.get_display_name(), "；".join(errors)])
		candidates.clear()
	u.enemy_state.runtime_state["intent_configuration_errors"] = errors
	var total := u.get_max_ap(c.config)
	var movement_costs: EnemyMovementCosts
	if not candidates.is_empty() and u.can_start_voluntary_movement() and u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c}):
		movement_costs = EnemyMovementCosts.new(c, u)
	var spatial_summary := {"has_attack_evidence": false}
	var schemes: Array[Dictionary] = []
	var scheme_weights := PackedFloat32Array()
	var definitions := EnemyIntentSchemeRules.definitions()
	var special := ChapterOneIntentSchemeCatalog.for_archetype(u.enemy_state.enemy_data.archetype_id)
	# 只有数据配置显式启用专属方案时替换通用池，未重做敌人不受影响。
	if not special.is_empty() and u.enemy_state.enemy_data.intent_scheme_ids.has(String(special[0].scheme_id)):
		definitions.clear()
		for definition in special:
			definitions.append(definition.to_dict())
	if count >= 2:
		for scheme in definitions:
			if not u.enemy_state.enemy_data.intent_scheme_ids.has(String(scheme.id)):
				continue
			var proof := EnemySpecialSchemeProof.prove(c, u, scheme.definition, total, movement_costs) if scheme.has("definition") else _scheme_proof(c, u, candidates, scheme, total, movement_costs, spatial_summary)
			if proof.is_empty():
				continue
			schemes.append({"scheme": scheme, "proof": proof})
	var ctx := {"projected_ap": total, "virtual_used_entities": {}, "combo_tags": PackedStringArray(), "movement_costs": movement_costs}
	var choices := _choices(c, u, candidates, 2, ctx, {})
	for choice in choices:
		if choice.declaration.category in [2, 6]:
			spatial_summary.has_attack_evidence = true
	# Freeze after existing proofs have been collected; later slots reuse this
	# evidence without a second spatial search or changing public declarations.
	ctx["spatial_summary"] = spatial_summary.duplicate()
	for entry in schemes:
		var weight := float(entry.scheme.weight)
		if entry.scheme.has("definition"):
			weight += EnemySchemeWeightRules.modifier(c, u, entry.scheme.definition, entry.proof)
		else:
			for d in entry.proof.declarations:
				if d.mode != EnemyIntentDeclaration.Mode.WAIT:
					weight += EnemyIntentSchemeRules.category_modifier(c, u, d.category, spatial_summary)
		scheme_weights.append(maxf(0.0, weight))
	var weights := EnemyTendencyRules.scheme_mode_weights(u)
	var positive_scheme := false
	for w in scheme_weights:
		positive_scheme = positive_scheme or w > 0
	var mode_weights := PackedFloat32Array([weights.x if positive_scheme else 0.0, weights.y if not choices.is_empty() else 0.0])
	var root := EnemyDecisionNode.leaf(&"intent_mode", 1.0, {})
	var scheme_node := EnemyDecisionNode.leaf(&"scheme", mode_weights[0], {})
	for i in range(schemes.size()):
		scheme_node.children.append(EnemyDecisionNode.leaf(schemes[i].scheme.id, scheme_weights[i], {"mode": 0, "index": i}))
	root.children.append(scheme_node)
	root.children.append(EnemyDecisionNode.leaf(&"free", mode_weights[1], {"mode": 1}))
	var decision := EnemyDecisionTree.choose(root, {}, c.rng)
	u.enemy_state.runtime_state["intent_decision"] = {"path": decision.path, "weights": decision.weights}
	var mode := int(decision.payload.get("mode", -1))
	var declarations: Array[EnemyIntentDeclaration] = []
	var caps := PackedInt32Array()
	var id: StringName = &""
	var occurrences := {}
	if mode == 0:
		var selected := schemes[int(decision.payload.index)]
		id = selected.scheme.id
		caps = selected.scheme.caps.duplicate()
		declarations.assign(selected.proof.declarations)
		ctx = selected.proof.context
		ctx["spatial_summary"] = spatial_summary.duplicate()
		for d in declarations:
			occurrences[d.category] = int(occurrences.get(d.category, 0)) + 1
	while declarations.size() < count:
		var options: Array[Dictionary] = []
		if mode >= 0:
			options = _choices(c, u, candidates, 2, ctx, occurrences)
		var selected := _select(c, options)
		var d: EnemyIntentDeclaration = selected.get("declaration", EnemyIntentDeclaration.new())
		declarations.append(d.duplicate(true))
		caps.append(2)
		occurrences[d.category] = int(occurrences.get(d.category, 0)) + 1
		if not selected.is_empty():
			_account(ctx, selected.proof, 2, u)
	# 备用可接收退回的 AP，但不会重复预占主意图已经作为证据使用的牌。
	var fallback_ctx := ctx.duplicate(true)
	fallback_ctx.projected_ap = mini(2, total)
	var fallback_candidates := candidates.duplicate()
	if u.enemy_state.enemy_data.archetype_id == &"drowned_hunter":
		fallback_candidates.clear()
		var ranged := EnemyIntentDeclaration.new()
		ranged.mode = EnemyIntentDeclaration.Mode.NORMAL
		ranged.category = EnemyIntentCategory.Type.ATTACK
		ranged.attack_mode = CardEnums.AttackMode.RANGED
		ranged.planned_action_count = 8
		fallback_candidates.append(ranged)
	var fallback_choices := _choices(c, u, fallback_candidates, 2, fallback_ctx, occurrences)
	if u.enemy_state.enemy_data.archetype_id == &"sunken_anchor":
		for choice in fallback_choices:
			if choice.declaration.category == EnemyIntentCategory.Type.DEFEND:
				fallback_choices = [choice]
				break
	var fallback := _select(c, fallback_choices)
	var fallback_d: EnemyIntentDeclaration = fallback.get("declaration", EnemyIntentDeclaration.new())
	var primary := PackedInt32Array()
	for d in declarations:
		primary.append(d.category)
		d.declaration_serial = u.enemy_state.intent_serial
	var plan := EnemyIntentPlan.new()
	plan.configure_scheme(primary, caps, fallback_d.category, round_number, id)
	plan.declarations = declarations
	plan.fallback_declaration = fallback_d.duplicate(true)
	plan.fallback_declaration.declaration_serial = u.enemy_state.intent_serial
	return plan

static func _draw(c: BattleController, weights: PackedFloat32Array) -> int:
	var node := EnemyDecisionNode.leaf(&"free_intent", 1.0, {})
	for i in range(weights.size()):
		node.children.append(EnemyDecisionNode.leaf(StringName(str(i)), weights[i], {"index": i}))
	if weights.is_empty():
		return -1
	var result := EnemyDecisionTree.choose(node, {}, c.rng)
	return int(result.payload.index) if result.available else -1

static func _choices(c: BattleController, u: BattleUnitState, candidates: Array[EnemyIntentDeclaration], cap: int, ctx: Dictionary, occurrences: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for d in candidates:
		var weight := EnemyIntentSchemeRules.category_weight(c, u, d, occurrences, ctx.get("spatial_summary", {}))
		if weight <= 0:
			continue
		var context := ctx.duplicate()
		context.budget = cap
		var proof := EnemyIntentCandidateFilter.evaluate(c, u, d, context)
		if proof.available:
			result.append({"declaration": d, "proof": proof, "weight": weight})
	return result

static func _select(c: BattleController, choices: Array) -> Dictionary:
	var weights := PackedFloat32Array()
	for option in choices:
		weights.append(option.weight)
	var index := _draw(c, weights)
	return choices[index] if index >= 0 else {}

static func _account(ctx: Dictionary, proof: Dictionary, cap: int, u: BattleUnitState) -> void:
	if proof.get("card") != null:
		EnemyGenericIntentRules.reserve_hand_cost(u, proof.card, ctx.virtual_used_entities)
	var action := proof.get("action") as EnemyIntentAction
	if action != null:
		for tag in action.provided_tags:
			if not ctx.combo_tags.has(tag):
				ctx.combo_tags.append(tag)
	if proof.has("origin"):
		ctx.origin = proof.origin
	ctx.projected_ap = maxi(0, int(ctx.projected_ap) - int(proof.get("move_cost", 0)) - cap)
	ctx.move_paid = true

static func _scheme_proof(c: BattleController, u: BattleUnitState, candidates: Array[EnemyIntentDeclaration], scheme: Dictionary, total: int, movement_costs: EnemyMovementCosts = null, evidence: Dictionary = {}) -> Dictionary:
	for category in scheme.categories:
		if category < 0:
			continue
		var exists := false
		for d in candidates:
			exists = exists or d.category == category
		if not exists:
			return {}
	var origins: Array[Vector2i] = [u.cell]
	if u.can_start_voluntary_movement() and u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c}):
		if movement_costs == null:
			movement_costs = EnemyMovementCosts.new(c, u)
		origins.append_array(movement_costs.reachable_cells(total))
	for origin in origins:
		var move_cost := 0 if origin == u.cell else movement_costs.get_ap_cost(origin)
		var ctx := {"projected_ap": maxi(0, total - move_cost), "virtual_used_entities": {}, "combo_tags": PackedStringArray(), "origin": origin, "move_paid": true, "movement_costs": movement_costs}
		var proof := _prove_steps(c, u, candidates, scheme, ctx, 0, [], evidence)
		if not proof.is_empty():
			return proof
	return {}

# 模板只有两个槽：有限回溯真实行动证据，避免第一步贪心占用第二步唯一可用牌。
# 同一实体不同目标不会改变这里的手牌/AP记账，因此每步只验证一次该实体。
static func _prove_steps(c: BattleController, u: BattleUnitState, candidates: Array[EnemyIntentDeclaration], scheme: Dictionary, ctx: Dictionary, index: int, ds: Array[EnemyIntentDeclaration], evidence: Dictionary = {}) -> Dictionary:
	if index == scheme.categories.size():
		return {"declarations": ds, "context": ctx}
	var category: int = scheme.categories[index]
	if category < 0:
		var waiting := ds.duplicate()
		waiting.append(EnemyIntentDeclaration.new())
		return _prove_steps(c, u, candidates, scheme, ctx, index + 1, waiting, evidence)
	var cap: int = scheme.caps[index]
	for d in candidates:
		if d.category != category or EnemyIntentSchemeRules.category_weight(c, u, d, {}) <= 0:
			continue
		var actions := EnemyGenericIntentRules.actions(c, u, d, mini(cap, ctx.projected_ap), ctx.origin, ctx)
		if d.category in [2, 6] and not actions.is_empty():
			evidence["has_attack_evidence"] = true
		var seen := {}
		for action in actions:
			if d.mode == EnemyIntentDeclaration.Mode.CORE and (action.card == null or action.card.card_id != d.card_id):
				continue
			var key := action.card.get_instance_id() if action.card != null else 0
			if seen.has(key):
				continue
			seen[key] = true
			var next := ctx.duplicate(true)
			_account(next, {"card": action.card, "action": action}, cap, u)
			var declarations := ds.duplicate()
			declarations.append(d.duplicate(true))
			var result := _prove_steps(c, u, candidates, scheme, next, index + 1, declarations, evidence)
			if not result.is_empty():
				return result
	return {}
