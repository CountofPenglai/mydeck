extends RefCounted
class_name ChapterOneEnemyCatalog

# 第一章敌人的数据工厂：组装属性、固定牌组配方、行为配置与资源，不在此实现通用 AI 规则。
const BASIC_CARDS := [
	CardIds.MONSTER_APPROACH_BITE,
	CardIds.MONSTER_DRAG_TEAR,
	CardIds.MONSTER_PACK_HUNT,
	CardIds.MONSTER_HUNKER_HIDE,
	CardIds.MONSTER_SEWAGE_SPIT,
	CardIds.MONSTER_SUBMERGE,
	CardIds.MONSTER_GUARD_HISS,
	CardIds.MONSTER_EMPTY_EYE,
]
const MUTATION_CARDS := [
	CardIds.MONSTER_LASHING_TENTACLE,
	CardIds.MONSTER_BLOOD_MOUTH,
	CardIds.MONSTER_EXTRA_LIMBS,
	CardIds.MONSTER_SCORCH_SAC,
	CardIds.MONSTER_ENLIGHTENED_TUMOR,
	CardIds.MONSTER_NIGHT_MEMBRANE,
	CardIds.MONSTER_IRRADIATED_GLAND,
	CardIds.MONSTER_STAMPEDING_FEET,
]
const MONSTER_CARD_ART := "res://assets/art/cards/monster_card_basic.svg"
const GENERIC_BEHAVIORS := ["attack", "defend", "utility", "curse", "harvest", "basic_attack"]
const RANGED_INTENTS := [&"bandit_bow", &"fish_priest", &"high_priest"]
const CATEGORY_BIASES := {&"fish_priest": {1: 3, 3: 3}, &"unclean_one": {4: 6}, &"high_priest": {1: 3, 3: 3, 4: 3}}
# 每项依次为倾向标签、可用行为池；当前为测试配置，切换行为状态不会重新生成牌组。
const INTENT_CONFIG := {
	&"hungry_fish": [["aggressive"], GENERIC_BEHAVIORS],
	&"harpoon_fish": [["balanced", "finisher"], GENERIC_BEHAVIORS],
	&"bandit_blade": [["aggressive", "finisher", "wounded_berserk"], GENERIC_BEHAVIORS],
	&"bandit_bow": [["balanced", "keep_distance", "finisher", "ranged_press"], GENERIC_BEHAVIORS],
	&"fish_priest": [["defensive", "keep_distance"], GENERIC_BEHAVIORS],
	&"unclean_one": [["balanced"], GENERIC_BEHAVIORS],
	&"fish_champion": [["aggressive", "wounded_berserk"], GENERIC_BEHAVIORS],
	&"kraken": [["aggressive"], GENERIC_BEHAVIORS],
	&"high_priest": [["defensive", "keep_distance"], GENERIC_BEHAVIORS],
	&"abyss_scale": [["aggressive", "finisher"], GENERIC_BEHAVIORS],
}
const ENEMY_ART := {
	&"hungry_fish": {"portrait": "res://assets/art/portraits/chapter_one/hungry_fish_portrait.png", "battle": "res://assets/art/battle_units/chapter_one/hungry_fish_battle.png"},
	&"harpoon_fish": {"portrait": "res://assets/art/portraits/chapter_one/harpoon_fish_portrait.png", "battle": "res://assets/art/battle_units/chapter_one/harpoon_fish_battle.png"},
	&"bandit_blade": {"portrait": "res://assets/art/portraits/chapter_one/bandit_blade_portrait.png", "battle": "res://assets/art/battle_units/chapter_one/bandit_blade_battle.png"},
	&"bandit_bow": {"portrait": "res://assets/art/portraits/chapter_one/bandit_bow_portrait.png", "battle": "res://assets/art/battle_units/chapter_one/bandit_bow_battle.png"},
	&"fish_priest": {"portrait": "res://assets/art/portraits/chapter_one/fish_priest_portrait.png", "battle": "res://assets/art/battle_units/chapter_one/fish_priest_battle.png"},
	&"unclean_one": {"portrait": "res://assets/art/portraits/chapter_one/unclean_one_portrait.png", "battle": "res://assets/art/battle_units/chapter_one/unclean_one_battle.png"},
	&"fish_champion": {"portrait": "res://assets/art/portraits/chapter_one/fish_champion_portrait.png", "battle": "res://assets/art/battle_units/chapter_one/fish_champion_battle.png"},
	&"kraken": {"portrait": "res://assets/art/portraits/chapter_one/kraken_portrait.png", "battle": "res://assets/art/battle_units/chapter_one/kraken_battle.png"},
	&"high_priest": {"portrait": "res://assets/art/portraits/chapter_one/high_priest_portrait.png", "battle": "res://assets/art/battle_units/chapter_one/high_priest_battle.png"},
	&"abyss_scale": {"portrait": "res://assets/art/portraits/chapter_one/abyss_scale_portrait.png", "battle": "res://assets/art/battle_units/chapter_one/abyss_scale_battle.png"},
}

const WEAK_ENCOUNTERS := [
	{"id": "double_hungry", "enemies": [&"hungry_fish", &"hungry_fish"]},
	{"id": "harpoon_patrol", "enemies": [&"hungry_fish", &"harpoon_fish"]},
	{"id": "bandit_pair", "enemies": [&"bandit_blade", &"bandit_bow"]},
]
const MIXED_ENCOUNTERS := [
	{"id": "priest_school", "enemies": [&"fish_priest", &"hungry_fish", &"hungry_fish"]},
	{"id": "unclean_feeder", "enemies": [&"unclean_one", &"hungry_fish"]},
	{"id": "champion_guard", "enemies": [&"fish_champion", &"hungry_fish"]},
	{"id": "bandit_school", "enemies": [&"bandit_blade", &"bandit_bow", &"hungry_fish"]},
]
const STRONG_ENCOUNTERS := [
	{"id": "flooded_rite", "enemies": [&"fish_priest", &"harpoon_fish", &"hungry_fish"]},
	{"id": "unclean_pack", "enemies": [&"unclean_one", &"hungry_fish", &"hungry_fish"]},
	{"id": "champion_spearhead", "enemies": [&"fish_champion", &"harpoon_fish"]},
	{"id": "bandit_corruption", "enemies": [&"bandit_blade", &"bandit_bow", &"unclean_one"]},
]


static func create_enemy(archetype: StringName, seed: int = -1, source_rng: RandomNumberGenerator = null, build_deck: bool = true) -> EnemyState:
	var spec := _get_spec(archetype)
	if spec.is_empty():
		return null
	var data := EnemyData.new()
	data.enemy_name = str(spec.name)
	data.enemy_rank = int(spec.get("rank", EnemyEnums.EnemyRank.NORMAL))
	data.base_max_health = int(spec.base_health)
	data.base_strength = int(spec.strength)
	data.base_agility = int(spec.agility)
	data.base_intelligence = int(spec.intelligence)
	data.archetype_id = archetype
	data.class_profile = int(spec.get("class_profile", CardEnums.CardClass.NEUTRAL))
	data.trait_summary = str(spec.get("trait", ""))
	data.weapon_equipment = _make_weapon(spec.weapon as Dictionary)
	if spec.has("reserve"):
		data.reserve_weapon_equipment = _make_weapon(spec.reserve as Dictionary)
	data.innate_base_damage = data.weapon_equipment.base_damage
	data.innate_damage_type = data.weapon_equipment.damage_type
	data.base_attack_range = data.weapon_equipment.attack_range
	data.deck_rule = _make_deck_rule(int(spec.get("basic", 8)), int(spec.get("mutation", 0)), spec.get("class_cards", []), spec.get("curse_cards", []))
	data.ai_profile = EnemyTacticalCardCatalog.create_profile(int(spec.get("ai_profile", EnemyAIProfile.Preset.BALANCED)))
	var intent_config: Array = INTENT_CONFIG.get(archetype, [["balanced"], GENERIC_BEHAVIORS])
	data.intent_tags = PackedStringArray(intent_config[0])
	data.behavior_pool = PackedStringArray(intent_config[1])
	data.intent_scheme_ids = PackedStringArray(EnemyIntentSchemeRules.IDS)
	data.distance_style = "ranged" if archetype in RANGED_INTENTS else "melee"
	data.intent_category_modifiers = CATEGORY_BIASES.get(archetype, {}).duplicate()
	data.behavior = TacticalEnemyBehavior.new()
	data.behavior.behavior_label = "公开意图战术"
	data.portrait = _load_enemy_art(archetype, "portrait")
	data.battle_sprite = _load_enemy_art(archetype, "battle")
	var state := EnemyState.new()
	state.enemy_data = data
	if build_deck:
		state.generate_deck(seed, source_rng)
	state.current_health = state.get_max_health()
	return state


## 仅构建规则资源，不创建单位或加载立绘，供冒险阶段冻结真实牌组。
static func create_deck_rule(archetype: StringName) -> EnemyDeckRule:
	var spec := _get_spec(archetype)
	return null if spec.is_empty() else _make_deck_rule(int(spec.get("basic", 8)), int(spec.get("mutation", 0)), spec.get("class_cards", []), spec.get("curse_cards", []))

static func get_art_texture(archetype: StringName, art_kind: String) -> Texture2D:
	return _load_enemy_art(archetype, art_kind)


static func pick_encounter(tier: int, seed: int, last_id: String = "") -> Dictionary:
	return (draw_encounter(tier, seed, [], last_id).get("encounter", {}) as Dictionary).duplicate(true)


static func draw_encounter(tier: int, seed: int, remaining_ids: Array, last_id: String = "", source_rng: RandomNumberGenerator = null) -> Dictionary:
	if tier == AdventureEnums.EncounterTier.ELITE:
		return {"encounter": {"id": "kraken_elite", "enemies": [&"kraken"]}, "remaining_ids": []}
	if tier == AdventureEnums.EncounterTier.BOSS:
		if (source_rng.randi_range(0, 1) if source_rng != null else absi(seed) % 2) == 0:
			return {"encounter": {"id": "high_priest_boss", "enemies": [&"high_priest", &"harpoon_fish", &"hungry_fish", &"hungry_fish"]}, "remaining_ids": []}
		return {"encounter": {"id": "abyss_scale_boss", "enemies": [&"abyss_scale"]}, "remaining_ids": []}
	var pool := _get_encounter_pool(tier)
	var available: Array = remaining_ids.duplicate()
	if available.is_empty():
		for entry in pool:
			available.append(str(entry.id))
	var rng := source_rng
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.seed = seed
	var chosen_index := rng.randi_range(0, available.size() - 1)
	if available.size() > 1 and str(available[chosen_index]) == last_id:
		chosen_index = (chosen_index + 1) % available.size()
	var chosen_id := str(available.pop_at(chosen_index))
	for entry in pool:
		if str(entry.id) == chosen_id:
			return {"encounter": (entry as Dictionary).duplicate(true), "remaining_ids": available}
	return {"encounter": (pool[0] as Dictionary).duplicate(true), "remaining_ids": available}


static func _get_encounter_pool(tier: int) -> Array:
	if tier in [AdventureEnums.EncounterTier.MIXED, AdventureEnums.EncounterTier.AMBUSH]:
		return MIXED_ENCOUNTERS
	if tier == AdventureEnums.EncounterTier.STRONG:
		return STRONG_ENCOUNTERS
	return WEAK_ENCOUNTERS


static func _make_deck_rule(basic_count: int, mutation_count: int, class_cards: Array, curse_cards: Array) -> EnemyDeckRule:
	var rule := EnemyDeckRule.new()
	if basic_count > 0:
		rule.category_slots.append(_make_slot("怪物基础牌", basic_count, BASIC_CARDS))
	if mutation_count > 0:
		rule.category_slots.append(_make_slot("畸变牌", mutation_count, MUTATION_CARDS))
	for card_id in class_cards:
		var card := _make_enemy_class_card(str(card_id))
		_append_fixed_card(rule, card)
	for card_path in curse_cards:
		var template := CardRegistry.get_card(StringName(card_path))
		var card := template.duplicate(true) as CardData if template != null else null
		if card != null:
			card.reward_eligible = false
		_append_fixed_card(rule, card)
	return rule


static func _append_fixed_card(rule: EnemyDeckRule, card: CardData) -> void:
	if card == null:
		return
	var stack := CardStack.new()
	stack.card_data = card
	stack.count = 1
	rule.fixed_cards.append(stack)
	rule.tactical_entries.append(EnemyTacticalCardCatalog.create_entry(card))


static func _make_enemy_class_card(card_id: String) -> CardData:
	return CardRegistry.get_card(StringName(card_id))


static func _make_slot(label: String, count: int, paths: Array) -> EnemyDeckSlot:
	var slot := EnemyDeckSlot.new()
	slot.slot_label = label
	slot.pick_count = mini(count, paths.size())
	for path in paths:
		var card := CardRegistry.get_card(StringName(path))
		if card == null:
			continue
		var entry := EnemyTacticalCardCatalog.create_entry(card)
		slot.entries.append(entry)
	return slot


static func _make_weapon(spec: Dictionary) -> EquipmentData:
	var weapon := EquipmentData.new()
	weapon.item_name = str(spec.name)
	weapon.description = str(spec.get("description", "怪物的真实武器。"))
	weapon.base_damage = int(spec.damage)
	weapon.attack_range = int(spec.range)
	weapon.damage_type = int(spec.get("damage_type", CardEnums.DamageType.STRENGTH))
	weapon.range_type = int(spec.get("range_type", EquipmentData.WeaponRangeType.MELEE))
	weapon.equip_slot = EquipmentData.EquipSlot.WEAPON
	weapon.equip_category = EquipmentData.EquipCategory.TWO_HAND
	return weapon


static func _load_enemy_art(archetype: StringName, art_kind: String) -> Texture2D:
	var entry := ENEMY_ART.get(archetype, {}) as Dictionary
	var path := str(entry.get(art_kind, ""))
	return load(path) as Texture2D if not path.is_empty() else null


static func _get_spec(id: StringName) -> Dictionary:
	var specs := {
		&"hungry_fish": {"name": "饥饿鱼人", "base_health": 9, "strength": 2, "agility": 4, "intelligence": 2, "weapon": {"name": "裂口爪", "damage": 3, "range": 2}, "basic": 8, "art_index": 0, "trait": "首次受到致命伤害时，饥饿鱼人不会死亡，而是在原地变为逆位鱼人：清除全部护甲和状态，将生命上限改为 7、力量改为 0、敏捷改为 2、武器基础伤害改为 3、攻击范围改为 1，并将当前生命恢复至上限。逆位鱼人最终死亡时，若最近的冒险者位于其当前攻击范围内，向该冒险者施加 2 层眩晕；否则不触发。"},
		&"harpoon_fish": {"name": "鱼叉鱼人", "base_health": 13, "strength": 2, "agility": 6, "intelligence": 2, "weapon": {"name": "潮锈鱼叉", "damage": 4, "range": 2}, "basic": 8, "art_index": 2, "trait": "鱼叉鱼人位于水元素格时，敏捷 +3。每个自身回合至多一次，完成非强制移动后，若起点和终点中恰有一处是水元素格，获得 2 AP。"},
		&"bandit_blade": {"name": "流寇刀手", "base_health": 9, "strength": 3, "agility": 7, "intelligence": 2, "weapon": {"name": "流寇弯刀", "damage": 3, "range": 1}, "basic": 6, "class_profile": CardEnums.CardClass.WARRIOR, "class_cards": [CardIds.ENEMY_CH1_SLAM, CardIds.ENEMY_CH1_CHARGE], "ai_profile": EnemyAIProfile.Preset.LOW_HEALTH_BERSERK, "art_index": 3, "trait": ""},
		&"bandit_bow": {"name": "流寇弩手", "base_health": 8, "strength": 2, "agility": 8, "intelligence": 2, "weapon": {"name": "流寇轻弩", "damage": 3, "range": 4, "range_type": EquipmentData.WeaponRangeType.RANGED}, "basic": 6, "class_profile": CardEnums.CardClass.RANGER, "class_cards": [CardIds.ENEMY_CH1_PERILOUS_ASSAULT, CardIds.ENEMY_CH1_CROSSBOW_TETHER], "ai_profile": EnemyAIProfile.Preset.RANGED_CONTROL, "art_index": 3, "trait": ""},
		&"fish_priest": {"name": "鱼人祭司", "base_health": 19, "strength": 2, "agility": 5, "intelligence": 4, "weapon": {"name": "引潮杖", "damage": 2, "range": 3, "damage_type": CardEnums.DamageType.INTELLIGENCE, "range_type": EquipmentData.WeaponRangeType.RANGED}, "basic": 8, "class_profile": CardEnums.CardClass.DRUID, "class_cards": [CardIds.ENEMY_CH1_VERDANT_STRIKE, CardIds.ENEMY_CH1_MOONLIGHT], "ai_profile": EnemyAIProfile.Preset.RANGED_CONTROL, "art_index": 4, "trait": "鱼人祭司的回合开始时，向其所在格施加水元素。只要战场上存在存活的鱼人祭司或大湖主祭，所有位于水元素格的敌方单位获得 +1 伤害加值，并在各自回合开始时回复 2 生命；多个祭司不会叠加该效果。"},
		&"unclean_one": {"name": "不洁者", "base_health": 15, "strength": 3, "agility": 4, "intelligence": 3, "weapon": {"name": "污化肢体", "damage": 2, "range": 1}, "basic": 8, "curse_cards": [CardIds.CURSE_INDUSTRY_BLOOD], "art_index": 5, "trait": "每当不洁者打出诅咒牌后，若污化少于 4 层，获得 1 层污化：本场战斗的生命上限提高 2，永久获得 +1 伤害加值，然后回复 2 生命。污化最多 4 层。"},
		&"fish_champion": {"name": "鱼人冠军", "base_health": 16, "strength": 4, "agility": 4, "intelligence": 2, "weapon": {"name": "潮痕大剑", "damage": 4, "range": 2}, "reserve": {"name": "浪脊长枪", "damage": 2, "range": 3}, "basic": 5, "class_profile": CardEnums.CardClass.WARRIOR, "class_cards": [CardIds.ENEMY_CH1_SLAM, CardIds.ENEMY_CH1_CHARGE, CardIds.ENEMY_CH1_DEFENSIVE_STANCE], "ai_profile": EnemyAIProfile.Preset.LOW_HEALTH_BERSERK, "art_index": 6, "trait": "回合开始时，若鱼人冠军当前使用潮痕大剑，获得 1 势，最多 5 势。锁定意图时若仍使用大剑，则下次行动开始先切换为浪脊长枪并消耗全部势；若存在锁定目标且消耗至少 1 势，向该目标移动至多等同于势的格数，并使下一次攻击获得每点势 +2 伤害加值。没有锁定目标时仍切换武器并清空势，但不移动且不获得伤害加值。"},
		&"kraken": {"name": "克拉肯", "rank": EnemyEnums.EnemyRank.ELITE, "base_health": 48, "strength": 3, "agility": 2, "intelligence": 3, "weapon": {"name": "群腕", "damage": 2, "range": 2}, "basic": 8, "mutation": 2, "art_index": 7, "trait": "回合开始时，若克拉肯当前生命高于生命上限的 66%，额外抽 2 张牌并将当前 AP 乘 3；否则若高于 33%，额外抽 1 张牌并将当前 AP 乘 2；否则当前 AP 不变。"},
		&"high_priest": {"name": "大湖主祭", "rank": EnemyEnums.EnemyRank.BOSS, "base_health": 66, "strength": 3, "agility": 5, "intelligence": 4, "weapon": {"name": "大湖权杖", "damage": 2, "range": 4, "damage_type": CardEnums.DamageType.INTELLIGENCE, "range_type": EquipmentData.WeaponRangeType.RANGED}, "basic": 5, "mutation": 1, "class_profile": CardEnums.CardClass.DRUID, "class_cards": [CardIds.ENEMY_CH1_VERDANT_STRIKE, CardIds.ENEMY_CH1_MOONLIGHT, CardIds.ENEMY_CH1_ROOTED_INSIGHT, CardIds.ENEMY_CH1_CANOPY_SHAPE, CardIds.ENEMY_CH1_WILD_SHAPE], "curse_cards": [CardIds.CURSE_INDUSTRY_BLOOD, CardIds.CURSE_INDUSTRY_UNIVERSAL_LOVE], "art_index": 8, "trait": "大湖主祭的回合开始时，向其所在格施加水元素。只要战场上存在存活的鱼人祭司或大湖主祭，所有位于水元素格的敌方单位获得 +1 伤害加值，并在各自回合开始时回复 2 生命。每当除大湖主祭外的敌方单位最终死亡时，大湖主祭清除全部状态、全部咒波和全部敌人运行时状态，然后失去 5 生命。"},
		&"abyss_scale": {"name": "渊鳞", "rank": EnemyEnums.EnemyRank.BOSS, "base_health": 85, "strength": 5, "agility": 11, "intelligence": 3, "weapon": {"name": "渊鳞长躯", "damage": 3, "range": 3}, "reserve": {"name": "深渊利齿", "damage": 4, "range": 1}, "basic": 6, "mutation": 4, "art_index": 9, "trait": "战斗开始时，为所有存活冒险者建立一个共享的 16 点共有护甲池。冒险者受到伤害时，抵挡、伤害减免和个人护甲先结算，共有护甲再吸收剩余伤害；忽略护甲的伤害不消耗该池。护甲池归零时，渊鳞进入第二阶段：切换为深渊利齿，并将战场所有地形改为深渊。渊鳞每个回合结束时先失去 3 生命；若仍存活且处于第二阶段，再获得 3 护甲。"},
	}
	return (specs.get(id, {}) as Dictionary).duplicate(true)
