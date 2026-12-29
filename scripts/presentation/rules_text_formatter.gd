extends RefCounted
class_name RulesTextFormatter


static func format_card(card: CardData, context: Dictionary = {}) -> String:
	if card == null:
		return ""
	if card.is_druid_dual_card and not context.has("druid_orientation") and context.get("user") == null:
		return _format_dual_card(card)
	return _format_card_orientation(card, context)


static func format_card_summary(card: CardData, context: Dictionary = {}) -> String:
	if card == null:
		return ""
	return _card_header(card, context)


static func card_sections(card: CardData, context: Dictionary = {}) -> Dictionary:
	if card == null:
		return {"facts": "", "body": "", "runtime": ""}
	var traits := card_traits(card, context)
	var both_faces := card.is_druid_dual_card and not context.has("druid_orientation") and context.get("user") == null
	if both_faces:
		var inverse := card_traits(card, {"druid_orientation": CardEnums.DruidOrientation.INVERTED})
		if traits.range != inverse.range:
			traits.range = "正位 %s／逆位 %s" % [
				traits.range if traits.range else "见牌面",
				inverse.range if inverse.range else "见牌面",
			]
	var facts := _header_text(traits)
	var tags := _card_tag_line(card, context)
	if not tags.is_empty():
		facts += "\n" + tags
	var body := card.get_description_for_context(context).strip_edges()
	if both_faces:
		body = "正位\n%s\n\n逆位\n%s" % [
			card.get_description_for_context({"druid_orientation": CardEnums.DruidOrientation.UPRIGHT}),
			card.get_description_for_context({"druid_orientation": CardEnums.DruidOrientation.INVERTED}),
		]
	var runtime := PackedStringArray()
	var base_cost := card.get_ap_cost_for_context(context)
	if int(traits.ap) != base_cost:
		runtime.append("费用  %d → %d AP" % [base_cost, int(traits.ap)])
	if not str(context.get("unavailable_reason", "")).is_empty():
		runtime.append(str(context.unavailable_reason))
	var focus := PackedStringArray([traits.target])
	if not traits.range.is_empty() and traits.range != "无需范围":
		focus.append(str(traits.range).replace("固定范围", "范围"))
	var categories := PackedStringArray()
	var face_tags := card.get_card_tags(context)
	if face_tags & CardEnums.CardTag.PHYSICAL:
		categories.append("物理")
	if face_tags & CardEnums.CardTag.MAGICAL:
		categories.append("魔法")
	if card.has_momentum:
		categories.append("余势")
	if card.has_combo:
		categories.append("连击")
	if card.upright_play_ignores_form and not card._is_inverted_context(context):
		focus.append("不限形态")
	return {"facts": facts, "body": body, "runtime": "\n".join(runtime),
		"traits": traits, "focus": "　·　".join(focus), "keywords": " · ".join(categories)}


static func format_equipment(equipment: EquipmentData) -> String:
	if equipment == null:
		return ""
	var header := PackedStringArray([equipment.get_rarity_label(), equipment.get_equip_slot_label()])
	var lines := PackedStringArray([" | ".join(header)])
	var visited := {}
	_append_equipment_face(lines, equipment, "正位" if equipment.back_face != null else "", visited)
	if equipment.back_face != null:
		_append_equipment_face(lines, equipment.back_face, "逆位", visited)
	_equipment_extras(lines, equipment)
	return "\n".join(lines)


## The inspected face owns its own stats. Flipping in the UI never equips it.
static func equipment_page(face: EquipmentData, modifiers: Dictionary = {}) -> String:
	var lines := PackedStringArray()
	if face.paired_component != null:
		var off := face.paired_component
		var shared := off.description.strip_edges() == face.description.strip_edges()
		if shared:
			lines.append(face.description.strip_edges())
		else:
			lines.append("【%s】%s" % [_primary_component_name(face), face.description.strip_edges()])
		var off_stats := "【%s】%s  %d 伤害  ·  %d 格  ·  %s" % [
			off.item_name, off.get_range_type_label(), off.base_damage, off.attack_range, off.get_damage_type_label()]
		if off.equip_category == EquipmentData.EquipCategory.OFF_HAND and off.base_damage == 0:
			if not shared:
				lines.append("【%s】%s" % [off.item_name, off.description.strip_edges()])
		else:
			lines.append(off_stats if shared else off_stats + "\n" + off.description.strip_edges())
	elif not face.description.strip_edges().is_empty():
		lines.append(face.description.strip_edges())
	if face.damage_bonus != 0:
		lines.append("伤害 %+d" % face.damage_bonus)
	if face.damage_reduction != 0:
		lines.append("伤害减免 %+d" % face.damage_reduction)
	if modifiers.get("polished", false):
		lines.append("已打磨　主手伤害 +1（已计入）")
	var reforge := str(modifiers.get("reforge", ""))
	if AdventureReforge.NAMES.has(reforge):
		lines.append(AdventureReforge.NAMES[reforge] + "  " + AdventureReforge.EFFECTS[reforge])
	return "\n\n".join(lines)


static func _equipment_extras(lines: PackedStringArray, equipment: EquipmentData) -> void:
	var bonuses := PackedStringArray()
	if equipment.damage_bonus != 0:
		bonuses.append("伤害加值 %+d" % equipment.damage_bonus)
	if equipment.damage_reduction != 0:
		bonuses.append("伤害减免 %+d" % equipment.damage_reduction)
	if not bonuses.is_empty():
		lines.append("固定加值：%s" % " | ".join(bonuses))
	var display_tags := equipment.get_display_tags()
	if not display_tags.is_empty():
		lines.append("标签：%s" % "、".join(display_tags))
	if "固定伤害" in equipment.description:
		lines.append("固定伤害：不受来源属性和增伤影响，仍受目标减伤、抵挡与护甲影响。")


static func format_equipment_summary(equipment: EquipmentData) -> String:
	if equipment == null:
		return ""
	var parts := PackedStringArray()
	if equipment.is_weapon():
		parts.append(equipment.get_equip_category_label() + "武器")
		parts.append("基础伤害 %d" % equipment.base_damage)
		parts.append("范围 %d" % equipment.attack_range)
		if equipment.subcategories.has("盾牌"):
			parts.append("盾牌")
		elif equipment.paired_component != null:
			parts.append("副手 %d 伤害 / %d 格" % [
				equipment.paired_component.base_damage,
				equipment.paired_component.attack_range,
			])
	else:
		parts.append(equipment.get_equip_slot_label())
		if equipment.damage_reduction != 0:
			parts.append("伤害减免 %+d" % equipment.damage_reduction)
	return "  ·  ".join(parts)


static func format_item(item: ItemData) -> String:
	if item == null:
		return ""
	if item is EquipmentData:
		return format_equipment(item as EquipmentData)
	return item.description.strip_edges()


static func format_curse(curse: CurseInstance) -> String:
	if curse == null or curse.definition == null:
		return ""
	var definition := curse.definition
	var lines := PackedStringArray([curse.get_summary()])
	var body := definition.get_description_for_state(curse.state).strip_edges()
	if not body.is_empty():
		lines.append("")
		lines.append(body)
	return "\n".join(lines)


static func format_enemy_data(data: EnemyData) -> String:
	if data == null:
		return ""
	var lines := PackedStringArray([
		"%s | 生命 %d | 力量 %d | 敏捷 %d | 智力 %d" % [
			data.get_rank_label(),
			data.base_max_health + data.base_strength * 3 + data.unscaled_health_bonus,
			data.base_strength,
			data.base_agility,
			data.base_intelligence,
		],
	])
	_append_enemy_weapon(lines, "武器", data.weapon_equipment)
	_append_enemy_weapon(lines, "备用武器", data.reserve_weapon_equipment)
	if not data.permanent_distortion_fields.is_empty():
		var fields := PackedStringArray()
		for field_id in data.permanent_distortion_fields:
			fields.append(str(CardData.MUTATION_FIELD_LABELS.get(field_id, field_id)))
		lines.append("永久畸变：%s" % "、".join(fields))
	_append_enemy_deck_summary(lines, data.deck_rule)
	_append_enemy_moves(lines, data)
	if not data.trait_summary.strip_edges().is_empty():
		lines.append("")
		lines.append(data.trait_summary.strip_edges())
	return "\n".join(lines)


static func format_enemy_unit(unit: BattleUnitState, include_vitals := true) -> String:
	if unit == null or unit.enemy_state == null or unit.enemy_state.enemy_data == null:
		return ""
	var data := unit.enemy_state.enemy_data
	var lines := PackedStringArray()
	if include_vitals:
		lines.append("%s | 生命 %d/%d | 力量 %d | 敏捷 %d | 智力 %d" % [
			data.get_rank_label(), unit.get_current_health(), unit.get_max_health(),
			unit.get_strength(), unit.get_agility(), unit.get_intelligence()
		])
	_append_enemy_weapon(lines, "当前武器", unit.get_active_weapon_equipment())
	var reserve := data.reserve_weapon_equipment
	if unit.get_active_weapon_equipment() == reserve:
		reserve = data.weapon_equipment
	_append_enemy_weapon(lines, "备用武器", reserve)
	if not data.permanent_distortion_fields.is_empty():
		var fields := PackedStringArray()
		for field_id in data.permanent_distortion_fields:
			fields.append(str(CardData.MUTATION_FIELD_LABELS.get(field_id, field_id)))
		lines.append("永久畸变：%s" % "、".join(fields))
	_append_enemy_deck_summary(lines, data.deck_rule)
	_append_enemy_moves(lines, data, unit.enemy_state.runtime_state.get("revealed_faults", {}))
	if not data.trait_summary.strip_edges().is_empty():
		lines.append("")
		lines.append(data.trait_summary.strip_edges())
	return "\n".join(lines)


## 故障部位在状态栏显示，故障招式在首次公开意图时才替换原招说明。
static func _append_enemy_moves(lines: PackedStringArray, data: EnemyData, revealed: Dictionary = {}) -> void:
	for move in data.moves:
		if data.archetype_id == &"phalanx":
			if move.move_id in PhalanxAttackEffect.BROKEN and not revealed.has(move.move_id):
				continue
			var slot := PhalanxAttackEffect.CYCLE.find(move.move_id)
			if slot >= 0 and revealed.has(PhalanxAttackEffect.BROKEN[slot]):
				continue
		lines.append(move.label + "　" + move.display_summary())


static func format_battle_object(object_state: BattleObjectState) -> String:
	if object_state == null or object_state.definition == null:
		return ""
	var definition := object_state.definition
	var lines := PackedStringArray([
		"生命 %d/%d | %s | %s" % [
			object_state.current_health,
			object_state.get_max_health(),
			"可破坏" if definition.destructible else "不可破坏",
			"可指定" if definition.targetable else "不可指定",
		],
	])
	var blocking := PackedStringArray()
	if definition.blocks_movement:
		blocking.append("阻挡移动")
	if definition.blocks_line_of_sight:
		blocking.append("阻挡视线")
	if blocking.is_empty():
		blocking.append("不阻挡移动或视线")
	lines.append("阻挡：%s" % "、".join(blocking))
	if not definition.description.strip_edges().is_empty():
		lines.append("")
		lines.append(definition.description.strip_edges())
	return "\n".join(lines)


static func _format_dual_card(card: CardData) -> String:
	var upright := {"druid_orientation": CardEnums.DruidOrientation.UPRIGHT}
	var inverted := {"druid_orientation": CardEnums.DruidOrientation.INVERTED}
	return "正位\n%s\n\n逆位\n%s" % [
		_format_card_orientation(card, upright),
		_format_card_orientation(card, inverted),
	]


static func _format_card_orientation(card: CardData, context: Dictionary) -> String:
	var lines := PackedStringArray([_card_header(card, context)])
	var tags := _card_tag_line(card, context)
	if not tags.is_empty():
		lines.append(tags)
	var body := card.get_description_for_context(context).strip_edges()
	if not body.is_empty():
		lines.append("")
		lines.append(body)
	return "\n".join(lines)


static func _card_header(card: CardData, context: Dictionary) -> String:
	return _header_text(card_traits(card, context))


static func card_traits(card: CardData, context: Dictionary) -> Dictionary:
	var target_type := card.get_target_type_for_mode(CardEnums.CardPlayMode.NORMAL, context)
	var ap_cost := card.get_ap_cost_for_context(context)
	if context.has("effective_ap_cost"):
		ap_cost = int(context["effective_ap_cost"])
	else:
		var user = context.get("user")
		if user != null and user.has_method("get_card_ap_cost"):
			ap_cost = user.get_card_ap_cost(card, context)
	return {
		"rarity": card.get_rarity_label(), "profession": card.get_class_label(),
		"kind": card.get_card_type_label(), "ap": ap_cost, "target": CardEnums.target_label(target_type),
		"range": _card_range_label(card, context, target_type), "damage": card.get_damage_type_label(),
		"damage_kind": card.inverted_damage_kind if card._is_inverted_context(context) else card.damage_kind,
	}


static func _header_text(traits: Dictionary) -> String:
	var fields := PackedStringArray([traits.rarity, traits.profession, traits.kind, "%d AP" % traits.ap, traits.target])
	if not traits.range.is_empty():
		fields.append(traits.range)
	fields.append("%s计算" % traits.damage)
	if traits.damage_kind >= 0:
		fields.append("%s属性" % ["物理", "法术", "水", "火", "土", "气"][traits.damage_kind])
	return " | ".join(fields)


static func _card_range_label(card: CardData, context: Dictionary, target_type: int) -> String:
	var inverted := card._is_inverted_context(context)
	var fixed := card.inverted_override_range if inverted else card.override_range
	var effect := card.effect
	# 多段牌标明每段的距离来源，避免将移动距离或友军射程写成本人的攻击范围。
	if card.card_id in [CardIds.SKY_STRIKE, CardIds.ENEMY_GUARD_COVER, CardIds.ENEMY_SIEGE_CHARGE]:
		return "移动 %d／攻击 武器范围" % card.card_range
	if card.card_id == CardIds.CURSE_INDUSTRY_POSSESSION or (card.card_id == CardIds.DRUID_SPIRIT_PACT and not inverted):
		return "目标 %d／攻击 目标的武器范围" % card.card_range
	if effect is RangerHuntMomentCardEffect:
		return "武器范围（远程 +%d）" % effect.crossbow_range_bonus
	if effect is BarbaricBrawlCardEffect:
		return "武器范围（余势 +%d）" % effect.momentum_range_bonus
	if effect is GatherMomentumWhirlwindCardEffect:
		return "余势 武器范围 +%d" % effect.attack_range_bonus
	if effect is DruidRampartEffect and inverted:
		return "武器范围 ·【半圆】"
	if effect is DruidElementInvocationCardEffect and not inverted:
		return "攻击 武器范围"
	if target_type in [CardEnums.TargetType.NONE, CardEnums.TargetType.SELF]:
		if card.has_momentum and card.get_target_type_for_mode(CardEnums.CardPlayMode.MOMENTUM, context) == CardEnums.TargetType.SINGLE:
			return "余势 武器范围"
		# 这两种攻击在结算中才确定受击者。
		if card.card_id == CardIds.ENEMY_HOLY_SWEEP or (card.card_id == CardIds.DRUID_WELLSPRING_RETURN and inverted):
			return "武器范围"
		return "无需范围"
	if not fixed and effect != null:
		# 陷阱等自选落点不使用武器距离。扇形攻击和落石按当前牌面计算。
		if target_type == CardEnums.TargetType.AREA and effect.provides_area_target_cells() and not effect is WeaponZoneEffect:
			return ""
		if context.get("user") == null and card.get_card_tags(context) & CardEnums.CardTag.CHARGE:
			return ""
	var user = context.get("user")
	if user == null and fixed:
		return "固定范围 %d" % (card.inverted_card_range if inverted else card.card_range)
	var slot := str(context.get("equipment_slot", ""))
	if slot.is_empty() and effect != null:
		slot = effect.get_fixed_equipment_slot(context)
	var reach := card.get_effective_range(user, slot, context) if user != null else 0
	if fixed or card.get_card_tags(context) & CardEnums.CardTag.CHARGE:
		return "范围 %d" % reach
	var modifier := card.inverted_range_modifier if inverted else card.range_modifier
	if modifier != 0:
		return "范围 %d（武器%+d）" % [reach, modifier] if user != null else "武器范围 %+d" % modifier
	var label := "远程配件射程" if effect is RangerExoticBottleCardEffect else "武器范围"
	if user != null:
		label += " %d" % reach
	if card.card_id in [CardIds.WARRIOR_TURNING_SLASH, CardIds.ATTACK_DEFENSE_DANCE]:
		label += "（切换后重算）"
	return label


static func _card_tag_line(card: CardData, context: Dictionary) -> String:
	var tags := PackedStringArray()
	var face_tags := card.get_card_tags(context)
	if face_tags & CardEnums.CardTag.MOVE:
		tags.append("移动")
	if face_tags & CardEnums.CardTag.TRANSFER:
		tags.append("转移")
	if face_tags & CardEnums.CardTag.CHARGE:
		tags.append("冲锋")
	if (face_tags & CardEnums.CardTag.PHYSICAL) != 0:
		tags.append("物理")
	if (face_tags & CardEnums.CardTag.MAGICAL) != 0:
		tags.append("魔法")
	if (card.element_tags & CardEnums.ElementTag.FIRE) != 0:
		tags.append("火")
	if (card.element_tags & CardEnums.ElementTag.WATER) != 0:
		tags.append("水")
	if (card.element_tags & CardEnums.ElementTag.EARTH) != 0:
		tags.append("土")
	if (card.element_tags & CardEnums.ElementTag.AIR) != 0:
		tags.append("气")
	if card.has_combo:
		tags.append("连击")
	if card.has_momentum:
		tags.append("余势")
	if card.is_choice_one_card:
		tags.append("选择一项")
	var kind := card.guidance(context)
	if kind != CardData.Guidance.NONE:
		tags.append("晨光指引" if kind == CardData.Guidance.DAWN else "月影化形")
	if card.upright_play_ignores_form:
		tags.append("正位不受形态影响")
	if not card.mutation_fields.is_empty():
		tags.append(card.get_mutation_label())
	return "标签：%s" % "、".join(tags) if not tags.is_empty() else ""


static func _append_equipment_face(lines: PackedStringArray, face: EquipmentData, face_label: String, visited: Dictionary) -> void:
	if face == null or visited.has(face.get_instance_id()):
		return
	visited[face.get_instance_id()] = true
	if face.paired_component != null:
		var face_prefix := "%s·" % face_label if not face_label.is_empty() else ""
		var primary_label := "%s%s组件" % [face_prefix, face.get_range_type_label()]
		var paired_label := "%s%s组件" % [face_prefix, face.paired_component.get_range_type_label()]
		lines.append("%s：%s | 基础伤害 %d | 范围 %d | %s类型" % [
			primary_label, _primary_component_name(face), face.base_damage, face.attack_range, face.get_damage_type_label(),
		])
		if not face.description.strip_edges().is_empty():
			lines.append("%s效果：%s" % [primary_label, face.description.strip_edges()])
		lines.append("%s：%s | 基础伤害 %d | 范围 %d | %s类型" % [
			paired_label,
			face.paired_component.item_name,
			face.paired_component.base_damage,
			face.paired_component.attack_range,
			face.paired_component.get_damage_type_label(),
		])
		if not face.paired_component.description.strip_edges().is_empty():
			lines.append("%s效果：%s" % [paired_label, face.paired_component.description.strip_edges()])
	elif face.is_weapon():
		var prefix := "%s：" % face_label if not face_label.is_empty() else ""
		lines.append("%s%s | 基础伤害 %d | 范围 %d | %s类型 | %s" % [
			prefix,
			face.item_name,
			face.base_damage,
			face.attack_range,
			face.get_damage_type_label(),
			face.get_range_type_label(),
		])
		if not face.description.strip_edges().is_empty():
			lines.append("%s%s" % ["%s效果：" % face_label if not face_label.is_empty() else "", face.description.strip_edges()])
	elif not face.description.strip_edges().is_empty():
		lines.append("%s%s" % ["%s效果：" % face_label if not face_label.is_empty() else "", face.description.strip_edges()])


static func _primary_component_name(face: EquipmentData) -> String:
	if face == null or face.paired_component == null:
		return face.item_name if face != null else ""
	var separator_index := face.item_name.find(" / ")
	return face.item_name.left(separator_index) if separator_index >= 0 else face.item_name


static func _append_enemy_weapon(lines: PackedStringArray, label: String, weapon: EquipmentData) -> void:
	if weapon == null:
		return
	lines.append("%s：%s，基础伤害 %d，范围 %d，%s类型，%s" % [
		label,
		weapon.item_name,
		weapon.base_damage,
		weapon.attack_range,
		weapon.get_damage_type_label(),
		weapon.get_range_type_label(),
	])


static func _append_enemy_deck_summary(lines: PackedStringArray, deck_rule: EnemyDeckRule) -> void:
	if deck_rule == null:
		return
	var parts := PackedStringArray()
	var recipe := deck_rule.get_recipe_summary()
	if not recipe.is_empty():
		parts.append(recipe)
	var fixed_count := deck_rule.get_fixed_card_count()
	if fixed_count > 0:
		parts.append("固定牌×%d" % fixed_count)
	if not parts.is_empty():
		lines.append("牌组配方：%s" % "、".join(parts))
