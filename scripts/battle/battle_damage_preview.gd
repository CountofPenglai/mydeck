extends RefCounted
class_name BattleDamagePreview

static var _formula := RegEx.create_from_string("【([−-]?[0-9]+)】＋武器伤害|造成武器伤害|造成 3 次武器伤害|造成2次武器伤害")

## 只读攻击预测。用局部计数推进各段的抵挡、护甲、解剖和破绽，不调用真实结算再回滚。
class Result:
	var target: BattleUnitState
	var health: int
	var armor: int
	var private_blocks: int
	var shares_block: bool
	var spent_shared: Dictionary
	var blocks: int:
		get: return private_blocks + int(shares_block and not spent_shared.has(target))
	var tenacity := 0
	var extra_incoming := 0
	var consumed := {}
	var hits: Array[int] = []
	var condition := ""

	func _init(unit: BattleUnitState, shared: Dictionary = {}) -> void:
		target = unit
		spent_shared = shared
		health = unit.get_current_health()
		armor = unit.get_armor_stacks()
		var block := unit.get_status("block") as BlockStatus
		shares_block = block != null and block.shared
		private_blocks = block.stacks - int(shares_block) if block != null else 0
		var protection := unit.get_status("tenacity")
		tenacity = protection.stacks if protection != null else 0

	func lose_health(amount: int) -> void:
		health = maxi(0, health - amount)
		if health == 0 and tenacity > 0:
			tenacity -= 1
			health = 1

	func text() -> String:
		var amounts := PackedStringArray()
		for value in hits:
			amounts.append(str(value))
		return "%s伤害 %s　甲 %d→%d　生命 %d→%d" % [condition, "＋".join(amounts), target.get_armor_stacks(), armor, target.get_current_health(), health]

	func apply(damage: DamageContext, guard := 0) -> int:
		if health <= 0 or damage.amount <= 0:
			hits.append(0)
			return 0
		if damage.source != null and not damage.metadata.get("fixed_damage", false):
			damage.apply_position_bonuses()
			if AttackDefenseStatus.is_attack(damage.metadata) and not damage.metadata.get("strike", false):
				damage.amount += AttackDefenseStatus.amount(damage.source, AttackDefenseStatus.BONUS)
		damage.apply_battle_modifiers()
		var blocked := damage.reduce_amount(guard)
		if damage.amount > 0:
			for status in target.statuses:
				if status is BreachStatus:
					status.modify_incoming_damage(target, damage)
				elif status is RangerDissectionStatus:
					damage.amount += status.stacks
			damage.amount += extra_incoming
			damage.metadata.preview_armor = armor
			damage.apply_reduction()
		if damage.amount > 0:
			if blocks > 0:
				if shares_block and not spent_shared.has(target):
					spent_shared[target] = true
				else:
					private_blocks -= 1
				damage.amount = 0
			else:
				var owner := BlockStatus.adjacent_owner(target, spent_shared)
				if owner != null:
					spent_shared[owner] = true
					damage.amount = 0
		hits.append(damage.amount)
		if not damage.metadata.get("ignore_armor", false):
			armor -= damage.reduce_amount(armor)
		lose_health(damage.amount)
		return blocked


static func intercepts(c: BattleController, guard: BattleUnitState, mover: BattleUnitState, injuries: Dictionary) -> bool:
	if GuardStatus.receiver(c, guard, mover, true) != mover:
		return false
	if not injuries.has(mover):
		injuries[mover] = Result.new(mover)
	var result: Result = injuries[mover]
	var before := result.health
	weapon({"controller": c, "user": guard}, mover, 0, result)
	return result.health < before


static func entry_lethal(c: BattleController, u: BattleUnitState, cell: Vector2i, injuries: Dictionary) -> bool:
	var amount := c.surface_state.entry_damage(cell, u)
	var cup := c.cathedral.hostile_chalice(u, cell) if c.cathedral != null else null
	if amount <= 0 and cup == null:
		return false
	if not injuries.has(u):
		injuries[u] = Result.new(u)
	var result: Result = injuries[u]
	if amount > 0:
		var hit := DamageContext.create(c, null, u, amount)
		hit.metadata = DamageContext.fixed_metadata({"environmental": true})
		result.apply(hit)
	if cup != null:
		var impact := DamageContext.create(c, cup.owner, u, CathedralBattle.CUP_DAMAGE, "踩碎小圣杯")
		impact.metadata = {"attack": true}
		result.apply(impact)
	return result.health <= 0


static func pending(u: BattleUnitState, card: CardData) -> int:
	if card == null or u.active_card_damage_bonuses.has(card.get_instance_id()):
		return 0
	return u.pending_next_card_damage_bonus + (u.pending_next_attack_damage_bonus if card.is_attack_card() else 0)


static func profile_for(context: Dictionary, target: BattleUnitState = null, index := 0) -> StrikeProfile:
	var u := context.user as BattleUnitState
	var card := context.get("card") as CardData
	var query := context.merged({"target": target, "source": card, "preview_strike_index": index}, true)
	var slot := card.resolve_equipment_slot(query) if card != null else str(query.get("equipment_slot", ""))
	var profile := u.build_strike_profile_object(slot, query)
	var bonus := pending(u, card)
	if index == 0 and not context.get("followup_strike", false):
		bonus += CathedralBattle.sword_bonus(u) + EnemyCurseRules.preview_strike_bonus(u, target)
		if not context.has("target_object"):
			bonus += 3 * (BattleReportRules.claim_judgment(context.controller, u, false, true) + BattleReportRules.claim_judgment(context.controller, u, true, true))
	profile.primary_damage_bonus += bonus
	if profile.add_offhand:
		profile.offhand_damage_bonus += bonus
	return profile


static func charge(context: Dictionary, t: BattleUnitState, line: Dictionary, shared: Dictionary = {}) -> Result:
	if not line.options.has("base"):
		var preview := Result.new(t, shared)
		var along := false
		var sweep := false
		for cell in t.get_occupied_cells():
			along = along or line.progress.has(cell)
			sweep = sweep or line.get("sweep", []).has(line.shifted.get(cell, cell))
		if along:
			weapon(context, t, int(line.options.get("bonus", 0)), preview)
		if sweep:
			weapon(context.merged({"followup_strike": along}), t, line.sweep_bonus, preview)
		return preview
	var amount := BattleHexCharge.direct_damage(context.controller, context.user, t, line.options, line.route.has(t.cell))
	var hit := DamageContext.create(context.controller, context.user, t, amount)
	hit.metadata = {"attack": true, "source_card": context.card, "fixed_damage": line.options.get("fixed", false)}
	var result := Result.new(t, shared)
	result.apply(hit)
	return result


static func weapon(context: Dictionary, target: BattleUnitState, modifier := 0, result: Result = null) -> Result:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.get("card") as CardData
	var effect := card.effect if card != null else null
	if result == null:
		result = Result.new(target)
	if target.is_stealthed() and u.faction != target.faction:
		result.condition = "闪避　"
		result.hits.append(0)
		return result
	var count := 1
	if card != null and card.card_id == CardIds.WARRIOR_BLOOD_FLURRY:
		count = 2
	elif effect is RangerTriPhaseDissectionCardEffect:
		count = effect.strike_count
	elif effect is DruidOvergrowthGraftCardEffect and context.get("pay_resonance", false):
		count = 3
	for i in count:
		if result.health <= 0:
			break
		var profile := profile_for(context, target, i)
		if effect != null and AttackComponentRules.is_ranged(effect.spell_mode(context)):
			profile.primary_range_type = EquipmentData.WeaponRangeType.RANGED
		var base := profile.primary_base_damage
		if effect is RangerTriPhaseDissectionCardEffect:
			base = effect.replacement_base_damage
		var multiplier := multiplier_for(context, target, profile)
		var primary := maxi(0, base + profile.primary_damage_bonus + modifier)
		var amounts := [floori(primary * multiplier)]
		if profile.add_offhand:
			amounts.append(floori(maxi(0, profile.offhand_base_damage + profile.offhand_damage_bonus + modifier) * multiplier))
		var guard := target.get_status("siege_block") as SiegeBlockStatus
		var budget := 0
		if guard != null and guard.spent_round != c.battle_round and not result.consumed.has(guard):
			budget = SiegeBlockStatus.REDUCTION
			result.consumed[guard] = true
		for j in amounts.size():
			var hit := DamageContext.create(c, u, target, amounts[j])
			var kind := profile.primary_damage_type if j == 0 else profile.offhand_damage_type
			hit.metadata = {"source_card": card, "strike": true, "strike_id": i + 1, "range_type": profile.primary_range_type,
				"damage_weapon": profile.primary_equipment if j == 0 else profile.offhand_equipment,
				"inverted": card != null and card._is_inverted_context(context),
				"fixed_damage": kind == CardEnums.DamageType.FIXED, "resolved_damage_type": kind,
				"ignore_ranged_surface_reduction": effect is RangerHuntMomentCardEffect}
			budget -= result.apply(hit, budget)
		if effect is RangerTriPhaseDissectionCardEffect:
			result.extra_incoming += 1
	return result


static func multiplier_for(context: Dictionary, target: BattleUnitState, profile: StrikeProfile) -> float:
	var u := context.user as BattleUnitState
	var card := context.get("card") as CardData
	var effect := card.effect if card != null else null
	var multiplier := 1.0
	if u.is_stealthed():
		multiplier = u.modify_ranger_ambush_multiplier(1.5, context) if u.is_ranger() else 1.5
	if effect is RangerWeaponCardEffect and profile.primary_range_type == EquipmentData.WeaponRangeType.MELEE:
		var boost := u.get_status(RangerWeaponCardEffect.NEXT_DAGGER_STATUS_ID)
		if boost != null:
			multiplier = maxf(multiplier, boost.get("damage_multiplier"))
	if effect is RangerHuntMomentCardEffect and effect._is_below_health_threshold(target):
		multiplier *= effect.threshold_damage_multiplier
	return multiplier * profile.target_multiplier * float(context.get("zone_multiplier", 1.0))


static func known_bonus(context: Dictionary, target: BattleUnitState = null) -> int:
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	var effect := card.effect
	var slot := card.resolve_equipment_slot(context)
	if effect is SlamCardEffect:
		return effect._two_handed_bonus(u, slot)
	if effect is RangerPerilousAssaultCardEffect:
		return effect._damage_bonus(u, context)
	if effect is WarriorAdvanceRetreatCardEffect and WarriorStanceService.has_stance(u):
		return effect.assault_damage_bonus
	if effect is WarriorDefensivePursuitCardEffect:
		return maxi(0, u.get_armor_stacks() - u.get_armor_limit()) * effect.damage_per_armor
	if effect is SentinelStrikeCardEffect or effect is WarriorFieldRefitCardEffect:
		return effect.damage_bonus
	if effect is HiddenBladeAgainCardEffect:
		return effect.bonus_for_mode(context.get("play_mode", CardEnums.CardPlayMode.NORMAL))
	if effect is RangerFarthestArrowCardEffect and target != null:
		return maxi(0, u.cell_distance_to(target) - 1)
	if effect is RangerSurfacePursuitCardEffect and u.ranger_state.ranged_struck_this_turn:
		return 2
	if effect is DruidVerdantStrikeCardEffect and card._is_inverted_context(context):
		return effect.inverted_damage_bonus
	if effect is DruidStoneCoatCardEffect and context.controller.surface_state.get_element(u.cell) == BattleSurfaceState.Element.EARTH:
		return 3
	if effect is DruidRootGuardCardEffect and target != null and effect.performs_weapon_strike(context):
		return effect.rooted_bonus(target)
	return effect.weapon_bonus(context) if effect != null else 0


## 逐人预览已知的直接伤害，不把投放后的地表、爆燃或桶爆合并进本段。
static func direct_area(context: Dictionary, center: Vector2i) -> Dictionary[BattleUnitState, Result]:
	var card := context.card as CardData
	var results: Dictionary[BattleUnitState, Result] = {}
	var shared := {}
	var weapon_hits := card.effect.area_weapon_hits(context, center)
	for t in weapon_hits:
		var modifiers: Dictionary = weapon_hits[t]
		results[t] = weapon(context.merged({"zone_multiplier": modifiers.multiplier}), t, modifiers.bonus, Result.new(t, shared))
	if card.effect is DruidRampartEffect and not weapon_hits.is_empty():
		_preview_rampart(context, center, weapon_hits.keys(), results)
	for hit in card.effect.preview_area_hits(context, center):
		if results.has(hit.target):
			results[hit.target].apply(hit)
			continue
		var result := _direct(hit, shared)
		result.condition = "直接" + result.condition
		results[hit.target] = result
	return results


static func _preview_rampart(context: Dictionary, aim: Vector2i, victims: Array, results: Dictionary) -> void:
	var c: BattleController = context.controller
	var axis := BattleForcedMovement.direction_to(context.user.cell, aim, false)
	var occupied := {}
	var broken := {}
	for unit in c.units:
		if unit.is_deployed and unit.is_alive():
			for cell in unit.get_occupied_cells():
				occupied[cell] = unit
	for target in victims:
		var result: Result = results[target]
		if result.health <= 0 or target.is_stealthed():
			continue
		var preview := {"occupied": occupied, "broken": broken, "impacts": 0}
		for cell in target.get_occupied_cells():
			occupied.erase(cell)
		var end := BattleForcedMovement.project_direction(c, target, axis, DruidRampartEffect.DISTANCE, preview)
		occupied[end] = target
		for i in preview.impacts:
			_collision(result, context, 4)
		if preview.has("other") and results.has(preview.other):
			_collision(results[preview.other], context, 4)
		if preview.get("wall", false):
			var enhanced: bool = context.get("pay_resonance", false) and not preview.sliding
			_collision(result, context, 6 + (DruidRampartEffect.WALL_BONUS if enhanced else 0))


static func _collision(result: Result, context: Dictionary, amount: int) -> void:
	var hit := DamageContext.create(context.controller, context.user, result.target, amount, "碰撞")
	hit.metadata = DamageContext.fixed_metadata({"collision_damage": true})
	result.apply(hit)


static func _direct(hit: DamageContext, shared: Dictionary = {}) -> Result:
	var result := Result.new(hit.target, shared)
	if hit.source.faction != hit.target.faction and hit.target.is_stealthed():
		result.condition = "闪避　"
		result.hits.append(0)
	else:
		result.apply(hit)
	return result


static func single(context: Dictionary, target: BattleUnitState) -> Result:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	var effect := card.effect
	if target.faction == u.faction or effect == null:
		return null
	if effect is ArrowVolleyEffect:
		var volley := Result.new(target)
		if target.is_stealthed():
			volley.condition = "闪避　"
			volley.hits.append(0)
			return volley
		for i in ArrowVolleyEffect.COUNT:
			var hit := DamageContext.create(c, u, target, ArrowVolleyEffect.DAMAGE)
			hit.metadata = AttackComponentRules.thrown_attack_metadata({"fixed_damage": true, "source_card": card})
			volley.apply(hit)
		return volley
	if not effect.performs_weapon_strike(context) and not (effect is MercilessSlaughterCardEffect or effect is RangerTriPhaseDissectionCardEffect):
		return null
	var receiver := GuardStatus.receiver(c, u, target, true)
	var result := weapon(context, receiver, known_bonus(context, target))
	if effect is MercilessSlaughterCardEffect and receiver == target and result.health > 0:
		var threshold := profile_for(context, target).primary_base_damage * MercilessSlaughterCardEffect.THRESHOLD_MULTIPLIER
		if result.health <= threshold:
			result.lose_health(result.health)
			result.condition = "斩杀　" if result.health == 0 else "坚韧　"
	if receiver != target:
		result.condition = "护卫代受　" + result.condition
	return result


## 只格式化手牌上的伤害原式，不从展示字符串反推游戏数值。条件分支各自展示，
## 未定的武器切换、额外抽牌和目标位置保持条件描述，瞄准后再投影。
static func hand_text(context: Dictionary, body: String) -> String:
	var card := context.card as CardData
	var u := context.user as BattleUnitState
	var effect := card.effect
	if effect == null:
		return body
	if not body.contains("武器伤害") or card.card_id == CardIds.CURSE_INDUSTRY_POSSESSION:
		return body
	if card.resolve_equipment_slot(context) == "__invalid_component":
		return body
	var profile := profile_for(context)
	var bonus := known_bonus(context)
	if effect is WarriorAdvanceRetreatCardEffect:
		bonus = 0
	if effect is DruidManaClawCardEffect or effect is DruidBloodwoodCovenantCardEffect or effect is WarriorDefensivePursuitCardEffect:
		body = body.replace("【X】＋武器伤害", "武器伤害")
	# 在普通武器伤害前先替换各个有明确加值的分支，防止把加值作为独立伤害。
	var text := ""
	var start := 0
	for found in _formula.search_all(body):
		text += body.substr(start, found.get_start() - start)
		start = found.get_end()
		var modifier := bonus
		var prefix := "造成"
		if not found.get_string(1).is_empty():
			modifier = int(found.get_string(1).replace("−", "-"))
			prefix = ""
		elif found.get_string().contains("2次"):
			prefix = "造成2次"
		elif found.get_string().contains("3 次"):
			prefix = "造成 3 次"
		var base := profile.primary_base_damage
		if effect is RangerTriPhaseDissectionCardEffect:
			base = effect.replacement_base_damage
		var value := str(maxi(0, base + profile.primary_damage_bonus + modifier))
		if profile.add_offhand:
			value += "＋%d" % maxi(0, profile.offhand_base_damage + profile.offhand_damage_bonus + modifier)
		text += prefix + "【%s】点武器伤害" % value
	return text + body.substr(start)
