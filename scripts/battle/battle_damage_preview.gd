extends RefCounted
class_name BattleDamagePreview

static var _formula := RegEx.create_from_string("【([−-]?[0-9]+)】＋武器伤害|造成武器伤害|造成 3 次武器伤害")

## 只读攻击预测。用局部计数推进各段的抵挡、护甲、解剖和破绽，不调用真实结算再回滚。
class Result:
	var target: BattleUnitState
	var health: int
	var armor: int
	var blocks: int
	var extra_incoming := 0
	var consumed := {}
	var hits: Array[int] = []
	var condition := ""

	func _init(unit: BattleUnitState) -> void:
		target = unit
		health = unit.get_current_health()
		armor = unit.get_armor_stacks()
		var block := unit.get_status("block")
		blocks = block.stacks if block != null else 0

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
				if status is BreachStatus and not consumed.has(status) and status.applies_to(damage):
					damage.amount = status.adjusted_damage(damage.amount)
					consumed[status] = true
				elif status is RangerDissectionStatus:
					damage.amount += status.stacks
			damage.amount += extra_incoming
			damage.metadata.preview_armor = armor
			damage.apply_reduction()
		if damage.amount > 0 and blocks > 0:
			blocks -= 1
			damage.amount = 0
		hits.append(damage.amount)
		if not damage.metadata.get("ignore_armor", false):
			armor -= damage.reduce_amount(armor)
		health = maxi(0, health - damage.amount)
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
		bonus += CathedralBattle.sword_bonus(u)
		if not context.has("target_object"):
			bonus += 3 * (BattleReportRules.claim_judgment(context.controller, u, false, true) + BattleReportRules.claim_judgment(context.controller, u, true, true))
	profile.primary_damage_bonus += bonus
	if profile.add_offhand:
		profile.offhand_damage_bonus += bonus
	return profile


static func charge(context: Dictionary, t: BattleUnitState, line: Dictionary) -> Result:
	if not line.options.has("base"):
		var preview := Result.new(t)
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
	var result := Result.new(t)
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
	if effect is RangerTriPhaseDissectionCardEffect:
		count = effect.strike_count
	elif effect is DruidOvergrowthGraftCardEffect and context.get("pay_resonance", false):
		count = 3
	for i in count:
		if result.health <= 0:
			break
		var profile := profile_for(context, target, i)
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
	elif effect is SentinelStrikeCardEffect and u.cell_distance_to(target) <= maxi(0, profile.primary_range + effect.inner_range_modifier):
		multiplier *= effect.close_damage_multiplier
	return multiplier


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
	if effect is HiddenBladeAgainCardEffect and context.get("play_mode") == CardEnums.CardPlayMode.MOMENTUM:
		return effect.momentum_damage_bonus
	if effect is RangerFarthestArrowCardEffect and target != null:
		return clampi(u.get_range_distance_to(target, context) - 1, 0, 3)
	if effect is RangerSurfacePursuitCardEffect and u.ranger_state.ranged_struck_this_turn:
		return 2
	if effect is DruidVerdantStrikeCardEffect and card._is_inverted_context(context):
		return effect.inverted_damage_bonus
	if effect is DruidStoneCoatCardEffect and context.controller.surface_state.get_element(u.cell) == BattleSurfaceState.Element.EARTH:
		return 3
	if effect is DruidRootGuardCardEffect and target != null and target.has_status("druid_root"):
		return 2
	if effect is DruidManaClawCardEffect:
		return u.mana_zone.size() * 2
	if effect is DruidBloodwoodCovenantCardEffect:
		return effect._count_rooted_in_weapon_range(context.controller, u, slot) * 4
	return 0


## 逐人预览已知的直接伤害，不把投放后的地表、爆燃或桶爆合并进本段。
static func direct_area(context: Dictionary, center: Vector2i) -> Dictionary[BattleUnitState, Result]:
	var card := context.card as CardData
	var results: Dictionary[BattleUnitState, Result] = {}
	for hit in card.effect.preview_area_hits(context, center):
		var result := _direct(hit)
		result.condition = "直接" + result.condition
		results[hit.target] = result
	return results


static func _direct(hit: DamageContext) -> Result:
	var result := Result.new(hit.target)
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
	var inverse := card._is_inverted_context(context)
	if effect is DruidMoonlitMendCardEffect or effect is DruidForcedDrainCardEffect or ((effect is DruidManaClawCardEffect or effect is DruidBloodwoodCovenantCardEffect) and not inverse):
		var base := 3 if inverse else 6
		if effect is DruidManaClawCardEffect:
			base = 3 + u.mana_zone.size()
		if effect is DruidBloodwoodCovenantCardEffect:
			base = u.get_available_mana()
		var metadata := context.merged({"attack": true, "source_card": card, "target": target, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE})
		if effect is DruidMoonlitMendCardEffect:
			base = effect.amount_for(inverse, context.get("pay_resonance", false))
			metadata.range_type = EquipmentData.WeaponRangeType.RANGED
		var direct := DamageContext.create(c, u, target, base + u.get_damage_bonus(metadata) + pending(u, card))
		direct.metadata = metadata
		return _direct(direct)
	if not effect.uses_strike and not (effect is MercilessSlaughterCardEffect or effect is RangerTriPhaseDissectionCardEffect):
		return null
	var receiver := GuardStatus.receiver(c, u, target, true)
	var result := weapon(context, receiver, known_bonus(context, target))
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
	if effect is DruidForcedDrainCardEffect or (effect is DruidManaClawCardEffect and not card._is_inverted_context(context)):
		var amount := 3 if card._is_inverted_context(context) else 6
		if effect is DruidManaClawCardEffect:
			amount = 3 + u.mana_zone.size()
			body = "对武器范围内的目标敌人造成【%d】点智力伤害。" % amount
		var query := context.merged({"resolved_damage_type": CardEnums.DamageType.INTELLIGENCE, "source_card": card}, true)
		var value := maxi(0, amount + u.get_damage_bonus(query) + pending(u, card))
		return body.replace("【%d】点智力伤害" % amount, "【%d】点智力伤害" % value)
	if not body.contains("武器伤害") or card.card_id == CardIds.CURSE_INDUSTRY_POSSESSION:
		return body
	if card.resolve_equipment_slot(context) == "__invalid_component":
		return body
	var profile := profile_for(context)
	var bonus := known_bonus(context)
	if effect is WarriorAdvanceRetreatCardEffect:
		bonus = 0
	if effect is DruidManaClawCardEffect:
		body = "对武器范围内的目标敌人造成武器伤害。"
	if effect is DruidBloodwoodCovenantCardEffect or effect is WarriorDefensivePursuitCardEffect:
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
