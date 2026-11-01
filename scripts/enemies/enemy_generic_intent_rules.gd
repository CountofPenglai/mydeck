extends RefCounted
class_name EnemyGenericIntentRules

# 通用行为只承诺类别。制定时返回可用证据，执行时重新枚举真实手牌；证据不是预留牌。
const CATEGORIES := {"attack": 2, "defend": 1, "utility": 3, "curse": 4, "harvest": 6}

static func candidates(_controller: BattleController, unit: BattleUnitState) -> Array[EnemyIntentDeclaration]:
	var result: Array[EnemyIntentDeclaration] = []
	var pool := unit.enemy_state.enemy_data.behavior_pool
	for id in CATEGORIES:
		if not pool.has(id) and not pool.has("cards") and not (id == "attack" and pool.has("basic_attack")):
			continue
		var d := EnemyIntentDeclaration.new()
		d.mode = EnemyIntentDeclaration.Mode.NORMAL
		d.category = CATEGORIES[id]
		d.behavior_id = StringName(id)
		d.planned_action_count = 8
		result.append(d)
	return result

static func evaluate(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, context: Dictionary) -> Dictionary:
	var total := maxi(0, int(context.get("projected_ap", u.get_max_ap(c.config))))
	var cap := mini(total, int(context.get("budget", 2)))
	var origins: Array[Vector2i] = [u.cell]
	var movement_costs := context.get("movement_costs") as EnemyMovementCosts
	if context.has("origin"):
		origins = [context.origin]
	elif u.can_start_voluntary_movement() and u.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": c}):
		# 可达格不承诺为将来落点；移动消耗和行动费用使用同一个预计资源池。
		if movement_costs == null:
			movement_costs = EnemyMovementCosts.new(c, u)
		for cell in movement_costs.reachable_cells(total):
			if cell != u.cell:
				origins.append(cell)
	for origin in origins:
		var move_cost := 0
		if origin != u.cell and not context.get("move_paid", false):
			if movement_costs == null:
				movement_costs = EnemyMovementCosts.new(c, u)
			move_cost = movement_costs.get_ap_cost(origin)
			if move_cost < 0:
				continue
		var budget := mini(cap, total - move_cost)
		if budget < 0:
			continue
		var options := actions(c, u, d, budget, origin, context)
		# 最便宜的真实行动用于虚拟记账；执行不受这个选择约束。
		options.sort_custom(func(a: EnemyIntentAction, b: EnemyIntentAction) -> bool: return a.ap_cost < b.ap_cost)
		if not options.is_empty():
			var a := options[0]
			return {"available": true, "cost": a.ap_cost, "card": a.card, "action": a, "origin": origin, "move_cost": move_cost, "reason": &""}
	return {"available": false, "cost": 0, "card": null, "reason": &"unavailable"}

static func resolve(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, budget: int) -> Dictionary:
	var options := actions(c, u, d, mini(u.current_ap, budget), u.cell, {"combo_tags": u.enemy_state.intent_plan.settled_combo_tags})
	var action := EnemyTargetSelectionService.select_action(c, u, options)
	return {"action": action, "failure_reason": &"no_legal_action" if action == null else &""}

# 仅记录确定会离开手牌的实体；不假设抽牌或弃牌触发能补回资源，也不修改真实牌区。
static func reserve_hand_cost(u: BattleUnitState, card: CardData, used: Dictionary) -> void:
	used[card.get_instance_id()] = true
	var effect := card.effect as CurseIndustryCardEffect
	if effect != null and effect.curse_id in ["passing", "universal_love"]:
		for other in u.hand:
			if other != null:
				used[other.get_instance_id()] = true

static func actions(c: BattleController, u: BattleUnitState, d: EnemyIntentDeclaration, budget: int, origin: Vector2i, context: Dictionary = {}) -> Array[EnemyIntentAction]:
	var result: Array[EnemyIntentAction] = []
	if budget < 0 or d.mode == EnemyIntentDeclaration.Mode.WAIT or not EnemyBehaviorStateService.allows(u, d.category):
		return result
	var used: Dictionary = context.get("virtual_used_entities", {})
	var tags: PackedStringArray = context.get("combo_tags", PackedStringArray())
	var pool := u.enemy_state.enemy_data.behavior_pool
	for card in u.hand:
		if card == null or used.has(card.get_instance_id()) or (pool.has("basic_attack") and pool.size() == 1):
			continue
		if EnemyCardRetentionRules.reserved_for_later(u, card, d, context):
			continue
		# 重型区域牌必须有本次显式中心；不能借自由攻击/备用偷放未预警范围伤害。
		if card.card_id in [CardIds.ENEMY_ANCHOR_SLAM, CardIds.ENEMY_KRAKEN_AREA] and not (d.card_id == card.card_id and (d.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT or context.get("planning_scheme", false))):
			continue
		if d.mode == EnemyIntentDeclaration.Mode.CORE and card.card_id != d.card_id:
			continue
		var ctx := context.merged({"controller": c, "user": u, "card": card, "targeting_origin": origin}, true)
		if d.attack_mode != CardEnums.AttackMode.UNRESTRICTED:
			var component := AttackComponentRules.resolve(u, card, ctx)
			if not component.ok or int(component.range_type) != (EquipmentData.WeaponRangeType.RANGED if d.attack_mode == CardEnums.AttackMode.RANGED else EquipmentData.WeaponRangeType.MELEE):
				continue
		var cost := c.get_card_ap_cost(u, card)
		if cost > budget or not u.can_use_action_category(CardEnums.action_category_for_card(card.card_type), ctx) or not card.can_play(ctx):
			continue
		var entry := EnemyIntentPlanner._find_pool_entry(u, card)
		if entry == null:
			entry = EnemyTacticalCardCatalog.create_entry(card)
		var rating := entry.get_intent_rating(d.category)
		if d.any_card and not entry.intent_ratings.is_empty():
			rating = entry.intent_ratings[0]
		if rating == null or not EnemyIntentPlanner._has_required_tags(rating.required_tags, tags):
			continue
		for choice in EnemyIntentPlanner.get_target_configurations(c, u, card, ctx.merged({"declaration": d}, true)):
			var targets: Array = choice.targets
			if not EnemyIntentTargetRules.matches(d, targets, u.enemy_state.intent_plan) or (not d.any_card and not _matches_role(u, d.category, entry, rating, targets)):
				continue
			var a := EnemyIntentAction.new()
			a.kind = EnemyIntentAction.Kind.CARD
			a.card = card
			a.label = card.card_name
			a.targets = targets
			a.play_context = choice.context
			a.evaluation_origin = origin
			a.ap_cost = cost
			a.provided_tags = rating.provided_tags.duplicate()
			a.score = EnemyIntentPlanner._score_card_action(c, u, entry, rating, targets, d.category, tags)
			a.score += EnemyCardRetentionRules.score_modifier(u, card, {"committed_step": d.mode == EnemyIntentDeclaration.Mode.CORE})
			a.score += EnemyCardPositionRules.score(c, u, card, targets, choice.context, origin)
			a.score += SunkenHuntCoordination.action_score(c, u, a, origin)
			result.append(a)
	if d.mode == EnemyIntentDeclaration.Mode.NORMAL and d.category in [2, 6] and pool.has("basic_attack") and c.config.basic_attack_ap_cost <= budget:
		for target in c.get_hostile_target_candidates(u):
			if not EnemyIntentTargetRules.matches(d, [target], u.enemy_state.intent_plan):
				continue
			var search := context.get("position_search") as EnemyPositionSearch
			var legal := search.check_basic(target, origin) if search != null else {"checked": true, "legal": c.can_basic_attack_target(u, target, origin)}
			if not legal.checked or not legal.legal:
				continue
			if d.category == 6 and EnemyTendencyRules.health_ratio(target) > 0.5:
				continue
			var a := EnemyIntentAction.new()
			a.kind = EnemyIntentAction.Kind.BASIC_ATTACK
			a.evaluation_origin = origin
			a.label = "武器打击"
			a.targets = [target]
			a.ap_cost = c.config.basic_attack_ap_cost
			a.score = 8.0 + u.get_attack()
			a.score += SunkenHuntCoordination.action_score(c, u, a, origin)
			result.append(a)
	return result

static func _matches_role(u: BattleUnitState, category: int, entry: EnemyCardPoolEntry, rating: EnemyCardIntentRating, targets: Array) -> bool:
	if category == EnemyIntentCategory.Type.HARVEST:
		if targets.size() != 1 or not EnemyTargetSelectionService.is_hostile(u, targets[0]) or EnemyTendencyRules.health_ratio(targets[0]) > 0.5:
			return false
	if targets.size() == 1 and targets[0] is BattleUnitState:
		var friendly: bool = targets[0].faction == u.faction
		var preference := rating.target_preference if rating.target_preference >= 0 else entry.target_preference
		if (preference == EnemyCardPoolEntry.TargetPreference.ALLY and not friendly) or (preference == EnemyCardPoolEntry.TargetPreference.OPPONENT and friendly):
			return false
	return true
