extends RefCounted
class_name EnemySpecialSchemeProof

## 两步有限回溯证明：真实牌实体不复用，目标／落点参与证明但隐式目标不被承诺。
## 使用假想起点和确定的位移投影，绝不搬动单位或调用真实结算来“试走”。
static func prove(c: BattleController, u: BattleUnitState, definition: EnemySchemeDefinition, total: int, movement: EnemyMovementCosts = null, fixed_origin: Variant = null, locked: Array[EnemyIntentDeclaration] = []) -> Dictionary:
	var origins: Array[Vector2i] = [u.cell]
	if fixed_origin is Vector2i:
		origins = [fixed_origin]
	elif u.can_start_voluntary_movement() and u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c}):
		if movement == null:
			movement = EnemyMovementCosts.new(c, u)
		origins.append_array(movement.reachable_cells(total))
	var best: Dictionary = {}
	var minimum_ap := _minimum_ap(c, u, definition)
	for origin in origins:
		var cost := 0 if origin == u.cell or fixed_origin is Vector2i else movement.get_ap_cost(origin)
		if total - cost < minimum_ap:
			continue
		var ctx := {"origin": origin, "projected_ap": maxi(0, total - cost), "virtual_used_entities": {}, "combo_tags": PackedStringArray(), "move_paid": true, "planning_scheme": true}
		ctx["locked_declarations"] = locked
		var proof := _steps(c, u, definition, ctx, 0, [], [])
		if proof.is_empty():
			continue
		proof["opening_origin"] = origin
		proof["move_cost"] = cost
		var quality := EnemySchemeWeightRules.modifier(c, u, definition, proof) * 100.0 + float(proof.get("quality", 0)) - cost
		if best.is_empty() or quality > float(best.quality):
			proof.quality = quality
			best = proof
	return best

static func declaration(step: EnemySchemeStep) -> EnemyIntentDeclaration:
	var d := EnemyIntentDeclaration.new()
	if step.category == -1:
		return d
	d.mode = EnemyIntentDeclaration.Mode.CORE if not step.card_id.is_empty() else EnemyIntentDeclaration.Mode.NORMAL
	d.category = EnemyIntentCategory.Type.UTILITY if step.category == -2 else step.category
	d.any_card = step.category == -2
	d.card_id = step.card_id
	d.planned_action_count = 1
	if not step.card_id.is_empty():
		var card := CardRegistry.get_card(step.card_id)
		d.card_label = card.card_name if card != null else String(step.card_id)
	if step.explicit_area:
		d.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
		d.target_kind = EnemyIntentDeclaration.TargetKind.AREA
		d.target_source = EnemyIntentDeclaration.TargetSource.DECLARATION
	elif step.inherit_slot >= 0:
		d.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
		d.target_source = EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL
		d.inherit_slot = step.inherit_slot
	return d

## 仅用于执行期开场移动：整链失效后，保留可完成的独立步骤或前缀的收益。
## 制定阶段仍严格要求整套真实手牌证明；这里不重写声明、不假设未来抽牌。
static func partial_score(c: BattleController, u: BattleUnitState, plan: EnemyIntentPlan, total: int, origin: Vector2i) -> float:
	var ctx := {"origin": origin, "virtual_used_entities": {}, "combo_tags": PackedStringArray()}
	var previous: Array[EnemyIntentAction] = []
	var remaining := maxi(0, total)
	var score := 0.0
	var completed := 0
	for index in range(plan.declarations.size()):
		var d := plan.declarations[index]
		var reduction := plan.primary_ap_reductions[index] if index < plan.primary_ap_reductions.size() else 0
		var budget := mini(remaining, maxi(0, plan.get_slot_cap(index) - reduction))
		remaining -= budget
		var query := d
		if d.target_source == EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL:
			if d.inherit_slot >= previous.size() or previous[d.inherit_slot] == null or previous[d.inherit_slot].targets.size() != 1 or not previous[d.inherit_slot].targets[0] is BattleUnitState:
				previous.append(null)
				continue
			query = d.duplicate(true)
			query.target_source = EnemyIntentDeclaration.TargetSource.EXECUTION
			query.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
			query.target_ids = PackedInt64Array([previous[d.inherit_slot].targets[0].unit_id])
		var options := EnemyGenericIntentRules.actions(c, u, query, budget, ctx.origin, ctx)
		var action := EnemyTargetSelectionService.select_action(c, u, options)
		previous.append(action)
		if action == null:
			continue
		completed += 1
		score += 100.0 + minf(50.0, action.score)
		if action.card != null:
			EnemyGenericIntentRules.reserve_hand_cost(u, action.card, ctx.virtual_used_entities)
		EnemySchemeProjection.advance(c, u, action, ctx)
	return score if completed > 0 else -INF

## 独立预算的必要AP下界，可提前排除移动后必然无力完成的起点。
## 不代替真实实体／目标证明，也不假设抽牌会产生需要的牌。
static func _minimum_ap(c: BattleController, u: BattleUnitState, definition: EnemySchemeDefinition) -> int:
	var allocated := 0
	var required := 0
	for step in definition.steps:
		if step.category == -1:
			continue
		var minimum := 999
		for card in u.hand:
			if card == null or (not step.card_id.is_empty() and card.card_id != step.card_id):
				continue
			var entry := EnemyTacticalCardCatalog.create_entry(card)
			if step.category != -2 and entry.get_intent_rating(step.category) == null:
				continue
			minimum = mini(minimum, c.get_card_ap_cost(u, card))
		if minimum > step.budget:
			return 999
		required = maxi(required, allocated + minimum)
		allocated += step.budget
	return required

static func _steps(c: BattleController, u: BattleUnitState, definition: EnemySchemeDefinition, ctx: Dictionary, index: int, declarations: Array[EnemyIntentDeclaration], actions: Array[EnemyIntentAction]) -> Dictionary:
	if index >= definition.steps.size():
		return {"declarations": declarations, "context": ctx, "actions": actions, "quality": 0.0}
	var step := definition.steps[index]
	var d := declaration(step)
	if index < ctx.get("locked_declarations", []).size():
		d = ctx.locked_declarations[index].duplicate(true)
	if d.mode == EnemyIntentDeclaration.Mode.WAIT:
		var ds := declarations.duplicate()
		ds.append(d)
		return _steps(c, u, definition, ctx, index + 1, ds, actions)
	# 证明阶段用前步真实候选作为临时过滤，公开声明仍记录“继承实际目标”。
	var query := d.duplicate(true) as EnemyIntentDeclaration
	query.target_source = EnemyIntentDeclaration.TargetSource.EXECUTION
	query.target_visibility = EnemyIntentDeclaration.TargetVisibility.IMPLICIT
	if step.explicit_area and not d.target_cells.is_empty():
		query.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
	if step.inherit_slot >= 0:
		if step.inherit_slot >= actions.size() or actions[step.inherit_slot].targets.size() != 1:
			return {}
		var target: Variant = actions[step.inherit_slot].targets[0]
		if not target is BattleUnitState:
			return {}
		query.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
		query.target_ids = PackedInt64Array([target.unit_id])
	var candidates := EnemyGenericIntentRules.actions(c, u, query, mini(step.budget, ctx.projected_ap), ctx.origin, ctx)
	var best: Dictionary = {}
	for action in candidates:
		if action.card == null:
			continue # 方案必须由真实手牌证明，基本攻击只在自由／备用中使用。
		var next := ctx.duplicate(true)
		EnemyGenericIntentRules.reserve_hand_cost(u, action.card, next.virtual_used_entities)
		next.projected_ap = maxi(0, int(next.projected_ap) - step.budget)
		EnemySchemeProjection.advance(c, u, action, next)
		var ds := declarations.duplicate()
		var committed := d.duplicate(true) as EnemyIntentDeclaration
		if step.explicit_area:
			if action.targets.size() != 1 or not action.targets[0] is Vector2i:
				continue
			committed.target_cells.assign(action.targets)
		ds.append(committed)
		var chain := actions.duplicate()
		chain.append(action)
		var proof := _steps(c, u, definition, next, index + 1, ds, chain)
		if proof.is_empty():
			continue
		var quality := EnemySchemeWeightRules.modifier(c, u, definition, proof) * 100.0 + action.score
		if best.is_empty() or quality > float(best.quality):
			proof.quality = quality
			best = proof
	return best
