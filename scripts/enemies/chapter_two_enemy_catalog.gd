extends RefCounted
class_name ChapterTwoEnemyCatalog

# 常规类别共享规则；敌人文件只记录偏好和配方，不复制决策算法。
const GENERIC_BEHAVIORS := ["attack", "defend", "utility", "curse", "harvest", "basic_attack"]
const RANGED_INTENTS := [&"fortress_crossbow", &"field_priest", &"creation_shard", &"blood_construct", &"corrupt_heart_veil"]
const CATEGORY_BIASES := {&"field_priest": {1: 3, 3: 3}, &"standard_bearer": {1: 3, 3: 3}, &"blood_construct": {4: 4, 3: 2}, &"corrupt_heart_veil": {4: 4}}

# 第二章敌人的数据工厂：组装属性、牌组与专属内容，并接入共用意图模块，不复制决策算法。
# INTENT_CONFIG 每项依次为倾向标签、可用行为池；不改变已有固定配方数量。
const INTENT_CONFIG := {
	&"gray_shield_guard": [["defensive", "wounded_guard"], GENERIC_BEHAVIORS],
	&"holy_spearman": [["aggressive"], GENERIC_BEHAVIORS],
	&"fortress_crossbow": [["balanced", "keep_distance", "ranged_hold"], GENERIC_BEHAVIORS],
	&"field_priest": [["defensive", "keep_distance"], GENERIC_BEHAVIORS],
	&"punishment_knight": [["aggressive", "finisher", "wounded_berserk"], GENERIC_BEHAVIORS],
	&"standard_bearer": [["defensive"], GENERIC_BEHAVIORS],
	&"holy_bastion_commander": [["balanced"], GENERIC_BEHAVIORS],
	&"creation_shard": [["balanced"], GENERIC_BEHAVIORS],
	&"blood_construct": [["aggressive"], GENERIC_BEHAVIORS],
	&"corrupt_heart_veil": [["balanced", "keep_distance"], GENERIC_BEHAVIORS],
	&"gray_bastion_paladin": [["balanced"], GENERIC_BEHAVIORS],
	&"triumph_statue": [["defensive"], ["defend"]],
	&"military_god_remains": [["aggressive", "finisher"], GENERIC_BEHAVIORS],
	&"flesh_spawn": [["aggressive"], GENERIC_BEHAVIORS],
}

const MUTATION_CARDS := ChapterOneEnemyCatalog.MUTATION_CARDS
const REUSED_MONSTER_CARDS := [
	CardIds.MONSTER_HUNKER_HIDE,
]
const ENEMY_ART := {
	&"gray_shield_guard": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/mural/gray_shield_guard_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/mural/gray_shield_guard_battle.png"}},
	&"holy_spearman": {
		&"base": {"portrait": "res://assets/art/portraits/chapter_two/holy_spearman_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/holy_spearman_battle.png"},
		&"bloom": {"portrait": "res://assets/art/portraits/chapter_two/holy_spearman_bloom_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/holy_spearman_bloom_battle.png"},
	},
	&"fortress_crossbow": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/fortress_crossbow_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/fortress_crossbow_battle.png"}},
	&"siege_bomber": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/fortress_crossbow_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/fortress_crossbow_battle.png"}},
	&"field_priest": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/field_priest_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/field_priest_battle.png"}},
	&"punishment_knight": {
		&"base": {"portrait": "res://assets/art/portraits/chapter_two/mural/punishment_knight_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/mural/punishment_knight_battle.png"},
		&"broken": {"portrait": "res://assets/art/portraits/chapter_two/mural/punishment_knight_broken_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/mural/punishment_knight_broken_battle.png"},
	},
	&"spectral_knight": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/spectral_knight_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/spectral_knight_battle.png"}},
	&"standard_bearer": {
		&"base": {"portrait": "res://assets/art/portraits/chapter_two/standard_bearer_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/standard_bearer_battle.png"},
		&"sword": {"portrait": "res://assets/art/portraits/chapter_two/standard_bearer_sword_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/standard_bearer_sword_battle.png"},
	},
	&"holy_bastion_commander": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/holy_bastion_commander_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/holy_bastion_commander_battle.png"}},
	# 随员暂用同类士兵立绘。
	&"siege_shield": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/gray_shield_guard_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/gray_shield_guard_battle.png"}},
	&"siege_hammer": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/punishment_knight_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/punishment_knight_battle.png"}},
	&"creation_shard": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/creation_shard_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/creation_shard_battle.png"}},
	&"blood_construct": {
		&"base": {"portrait": "res://assets/art/portraits/chapter_two/blood_construct_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/blood_construct_battle.png"},
		&"inverted": {"portrait": "res://assets/art/portraits/chapter_two/blood_construct_inverted_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/blood_construct_inverted_battle.png"},
	},
	&"flesh_spawn": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/flesh_spawn_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/flesh_spawn_battle.png"}},
	&"corrupt_heart_veil": {
		&"base": {"portrait": "res://assets/art/portraits/chapter_two/corrupt_heart_veil_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/corrupt_heart_veil_battle.png"},
		&"phase_two": {"portrait": "res://assets/art/portraits/chapter_two/corrupt_heart_veil_phase_two_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/corrupt_heart_veil_phase_two_battle.png"},
	},
	&"gray_bastion_paladin": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/gray_bastion_paladin_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/gray_bastion_paladin_battle.png"}},
	&"triumph_statue": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/triumph_statue_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/triumph_statue_battle.png"}},
	&"military_god_remains": {&"base": {"portrait": "res://assets/art/portraits/chapter_two/military_god_remains_portrait.png", "battle": "res://assets/art/battle_units/chapter_two/military_god_remains_battle.png"}},
}

const WEAK_ENCOUNTERS := [
	{"id": "shield_spear", "empowered_slot": 1, "enemies": [&"gray_shield_guard", &"holy_spearman"]},
	{"id": "shield_crossbow", "empowered_slot": 1, "enemies": [&"gray_shield_guard", &"fortress_crossbow"]},
	{"id": "spear_crossbow", "empowered_slot": 0, "enemies": [&"holy_spearman", &"fortress_crossbow"]},
	{"id": "shield_priest", "empowered_slot": 1, "enemies": [&"gray_shield_guard", &"field_priest"]},
]
const MIXED_ENCOUNTERS := [
	{"id": "formation_trio", "empowered_slot": 1, "enemies": [&"gray_shield_guard", &"holy_spearman", &"fortress_crossbow"]},
	{"id": "chaplain_line", "empowered_slot": 1, "enemies": [&"gray_shield_guard", &"field_priest", &"holy_spearman"]},
	{"id": "punishment_wall", "empowered_slot": 0, "enemies": [&"punishment_knight", &"gray_shield_guard"]},
	{"id": "banner_fireteam", "empowered_slot": 0, "enemies": [&"standard_bearer", &"holy_spearman", &"fortress_crossbow"]},
]
const STRONG_ENCOUNTERS := [
	{"id": "banner_spearhead", "empowered_slot": 0, "enemies": [&"standard_bearer", &"gray_shield_guard", &"holy_spearman"]},
	{"id": "penitent_wall", "empowered_slot": 0, "enemies": [&"punishment_knight", &"field_priest", &"gray_shield_guard"]},
	{"id": "crossbow_square", "empowered_slot": 0, "enemies": [&"standard_bearer", &"gray_shield_guard", &"fortress_crossbow", &"fortress_crossbow"]},
	{"id": "punishment_banner", "empowered_slot": 0, "enemies": [&"punishment_knight", &"standard_bearer", &"fortress_crossbow"]},
]
const ELITE_ENCOUNTERS := [
	{"id": "holy_bastion_commander_elite", "empowered_slot": 0, "enemies": [&"holy_bastion_commander", &"siege_hammer", &"siege_shield", &"siege_bomber"]},
	{"id": "spectral_knight_elite", "empowered_slot": 0, "enemies": [&"spectral_knight"]},
]


static func create_enemy(archetype: StringName, seed: int = -1, source_rng: RandomNumberGenerator = null, build_deck: bool = true) -> EnemyState:
	var spec := _get_spec(archetype)
	if spec.is_empty():
		return null
	var data := EnemyData.new()
	data.enemy_name = str(spec.name)
	data.enemy_rank = int(spec.get("rank", EnemyEnums.EnemyRank.NORMAL))
	data.base_max_health = int(spec.base_health)
	data.stun_resistance = int(spec.get("stun_resistance", 0))
	data.base_strength = int(spec.strength)
	data.base_agility = int(spec.agility)
	data.base_intelligence = int(spec.intelligence)
	data.archetype_id = archetype
	data.chapter = 2
	data.unit_tags = PackedStringArray(spec.get("tags", []))
	data.permanent_distortion_fields = PackedStringArray(spec.get("fields", []))
	data.class_profile = int(spec.get("class_profile", CardEnums.CardClass.NEUTRAL))
	data.trait_summary = str(spec.get("trait", ""))
	data.weapon_equipment = _make_weapon(spec.weapon as Dictionary)
	if spec.has("reserve"):
		data.reserve_weapon_equipment = _make_weapon(spec.reserve as Dictionary)
	if archetype == &"spectral_knight":
		data.weapon_equipment.paired_attack_mode = EquipmentData.PairedAttackMode.SELECT_ONE
		data.weapon_equipment.default_attack_mode = CardEnums.AttackMode.MELEE
		data.weapon_equipment.paired_component = _make_weapon({"name": "投掷骑枪", "damage": 4, "range": 6,
			"damage_type": CardEnums.DamageType.STRENGTH, "range_type": EquipmentData.WeaponRangeType.RANGED})
	data.innate_base_damage = data.weapon_equipment.base_damage
	data.innate_damage_type = data.weapon_equipment.damage_type
	data.base_attack_range = data.weapon_equipment.attack_range
	EnemyMoveCatalog.configure(data, 2)
	if data.moves.is_empty():
		data.deck_rule = _make_deck_rule(spec)
	data.ai_profile = EnemyTacticalCardCatalog.create_profile(int(spec.get("ai_profile", EnemyAIProfile.Preset.BALANCED)))
	var intent_config: Array = INTENT_CONFIG.get(archetype, [["balanced"], GENERIC_BEHAVIORS])
	data.intent_tags = PackedStringArray(intent_config[0])
	data.behavior_pool = PackedStringArray(intent_config[1])
	data.intent_scheme_ids = PackedStringArray(EnemyIntentSchemeRules.IDS) if archetype != &"triumph_statue" else PackedStringArray()
	data.distance_style = "ranged" if archetype == &"siege_bomber" or archetype in RANGED_INTENTS else "melee"
	data.intent_category_modifiers = CATEGORY_BIASES.get(archetype, {}).duplicate()
	if archetype == &"blood_construct":
		data.distance_style_by_weapon = PackedStringArray(["ranged", "melee"])
		data.intent_category_modifiers.clear()
		# 距离实时跟随武器；这里只锁定下次制定时的类别加权，不能覆盖回合内倒转。
		data.behavior_states = [
			{"id": "blood_ranged", "weapon_index": 0, "modifiers": {4: 4, 3: 2}},
			{"id": "blood_melee", "weapon_index": 1, "modifiers": {2: 4, 6: 2}},
		]
	if not data.moves.is_empty():
		data.behavior_pool.clear()
		data.intent_scheme_ids.clear()
		data.intent_category_modifiers.clear()
	data.behavior = TacticalEnemyBehavior.new()
	data.behavior.behavior_label = "第二章公开意图"
	data.portrait = get_art_texture(archetype, "portrait")
	data.battle_sprite = get_art_texture(archetype, "battle")
	var state := EnemyState.new()
	state.enemy_data = data
	if spec.has("fixed_max_health"):
		state.fixed_max_health_override = int(spec.fixed_max_health)
	if build_deck and data.moves.is_empty():
		state.generate_deck(seed, source_rng)
	state.current_health = state.get_max_health()
	return state


## 与实际敌人共用配方；生成快照时不加载角色美术和战斗状态。
static func create_deck_rule(archetype: StringName) -> EnemyDeckRule:
	var spec := _get_spec(archetype)
	return null if spec.is_empty() or not EnemyMoveCatalog.ids(2, archetype).is_empty() else _make_deck_rule(spec)

static func get_art_texture(
		archetype: StringName,
		art_kind: String,
		variant: StringName = &"base"
) -> Texture2D:
	if art_kind != "portrait" and art_kind != "battle":
		return null
	var variants := ENEMY_ART.get(archetype, {}) as Dictionary
	if variants.is_empty():
		return null
	var selected := variants.get(variant, variants.get(&"base", {})) as Dictionary
	var path := str(selected.get(art_kind, ""))
	if path.is_empty():
		return null
	var resource := ResourceLoader.load(path)
	return resource as Texture2D if resource is Texture2D else null


static func apply_art_variant(state: EnemyState, variant: StringName) -> bool:
	if state == null or state.enemy_data == null:
		return false
	var variants := ENEMY_ART.get(state.enemy_data.archetype_id, {}) as Dictionary
	if not variants.has(variant):
		return false
	var portrait := get_art_texture(state.enemy_data.archetype_id, "portrait", variant)
	var battle := get_art_texture(state.enemy_data.archetype_id, "battle", variant)
	if portrait == null or battle == null:
		return false
	state.enemy_data.portrait = portrait
	state.enemy_data.battle_sprite = battle
	state.runtime_state["art_variant"] = variant
	return true


static func pick_encounter(tier: int, seed: int, last_id: String = "") -> Dictionary:
	return (draw_encounter(tier, seed, [], last_id).get("encounter", {}) as Dictionary).duplicate(true)


static func draw_encounter(tier: int, seed: int, remaining_ids: Array, last_id: String = "", source_rng: RandomNumberGenerator = null) -> Dictionary:
	var rng := source_rng
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.seed = seed
	if tier == AdventureEnums.EncounterTier.BOSS:
		return {"encounter": {"id": "gray_bastion_paladin_boss", "enemies": [&"gray_bastion_paladin"]}, "remaining_ids": []}
	var pool := _get_encounter_pool(tier)
	if pool.is_empty():
		return {"encounter": {}, "remaining_ids": []}
	var available: Array = remaining_ids.duplicate()
	if available.is_empty():
		for entry in pool:
			available.append(str(entry.id))
	var chosen_index := rng.randi_range(0, available.size() - 1)
	if available.size() > 1 and str(available[chosen_index]) == last_id:
		chosen_index = (chosen_index + 1) % available.size()
	var chosen_id := str(available.pop_at(chosen_index))
	for entry in pool:
		if str(entry.id) == chosen_id:
			return {"encounter": (entry as Dictionary).duplicate(true), "remaining_ids": available}
	return {"encounter": (pool[0] as Dictionary).duplicate(true), "remaining_ids": available}


static func create_gospel_card() -> CardData:
	return CardRegistry.get_card(CardIds.ENEMY_CH2_GOSPEL)


static func create_variant_card(pool_id: String, seed: int) -> CardData:
	var variants := _variant_cards()
	var pool: Array = variants.get(pool_id, variants.get("monster", []))
	if pool.is_empty():
		return null
	return (pool[absi(seed) % pool.size()] as CardData).duplicate(true) as CardData


static func _get_encounter_pool(tier: int) -> Array:
	if tier in [AdventureEnums.EncounterTier.MIXED, AdventureEnums.EncounterTier.AMBUSH]:
		return MIXED_ENCOUNTERS
	if tier == AdventureEnums.EncounterTier.ELITE:
		return ELITE_ENCOUNTERS
	if tier == AdventureEnums.EncounterTier.STRONG:
		return STRONG_ENCOUNTERS
	return WEAK_ENCOUNTERS


static func _make_deck_rule(spec: Dictionary) -> EnemyDeckRule:
	var rule := EnemyDeckRule.new()
	var military_count := int(spec.get("military", 0))
	if military_count > 0:
		rule.category_slots.append(_make_card_slot("军事公共牌", military_count, _military_cards()))
	var mutation_count := int(spec.get("mutation", 0))
	if mutation_count > 0:
		rule.category_slots.append(_make_path_slot("畸变牌", mutation_count, MUTATION_CARDS))
	var reused_count := int(spec.get("reused", 0))
	if reused_count > 0:
		rule.category_slots.append(_make_path_slot("怪物基础牌", reused_count, REUSED_MONSTER_CARDS))
	for card in spec.get("fixed_cards", []):
		_append_fixed_card(rule, card as CardData)
	var variant_counts := spec.get("variant_counts", {}) as Dictionary
	for pool_id in spec.get("variant_pools", []):
		var pool: Array = _variant_cards().get(str(pool_id), [])
		var pick_count := mini(int(variant_counts.get(str(pool_id), pool.size())), pool.size())
		for index in range(pick_count):
			_append_fixed_card(rule, pool[index] as CardData)
	for pool_id in spec.get("variant_extra", []):
		var pool: Array = _variant_cards().get(str(pool_id), [])
		if not pool.is_empty():
			_append_fixed_card(rule, pool[0] as CardData)
	for path in spec.get("curse_cards", []):
		_append_fixed_card(rule, CardRegistry.get_card(StringName(path)))
	return rule


static func _append_fixed_card(rule: EnemyDeckRule, card: CardData) -> void:
	if card == null:
		return
	var runtime_card := card.duplicate(true) as CardData
	runtime_card.reward_eligible = false
	var stack := CardStack.new()
	stack.card_data = runtime_card
	stack.count = 1
	rule.fixed_cards.append(stack)
	rule.tactical_entries.append(EnemyTacticalCardCatalog.create_entry(runtime_card))


static func _make_card_slot(label: String, count: int, cards: Array) -> EnemyDeckSlot:
	var slot := EnemyDeckSlot.new()
	slot.slot_label = label
	slot.pick_count = mini(count, cards.size())
	for card in cards:
		var entry := EnemyTacticalCardCatalog.create_entry(card)
		slot.entries.append(entry)
	return slot


static func _make_path_slot(label: String, count: int, paths: Array) -> EnemyDeckSlot:
	var cards: Array[CardData] = []
	for path in paths:
		var card := CardRegistry.get_card(StringName(path))
		if card != null:
			cards.append(card)
	return _make_card_slot(label, count, cards)


static func _military_cards() -> Array[CardData]:
	return [
		CardRegistry.get_card(CardIds.ENEMY_CH2_FORMATION_ADVANCE),
		CardRegistry.get_card(CardIds.ENEMY_CH2_SHIELD_WALL),
		CardRegistry.get_card(CardIds.ENEMY_CH2_COORDINATED_THRUST),
		CardRegistry.get_card(CardIds.ENEMY_CH2_FORTRESS_VOLLEY),
		CardRegistry.get_card(CardIds.ENEMY_CH2_FORCED_MARCH),
		CardRegistry.get_card(CardIds.ENEMY_CH2_PUNITIVE_ORDER),
	]


static func _variant_cards() -> Dictionary:
	return {
		"mage": [
			CardRegistry.get_card(CardIds.ENEMY_CH2_ARC_BOLT),
			CardRegistry.get_card(CardIds.ENEMY_CH2_ARCANE_WARD),
		],
		"warlock": [
			CardRegistry.get_card(CardIds.ENEMY_CH2_BLOOD_HEX),
			CardRegistry.get_card(CardIds.ENEMY_CH2_DARK_BARGAIN),
		],
		"ranger": [
			CardRegistry.get_card(CardIds.ENEMY_CH2_EVASIVE_STEP),
			CardRegistry.get_card(CardIds.ENEMY_CH2_AIMED_SHOT),
		],
		"monster": _military_cards(),
	}


static func _make_weapon(spec: Dictionary) -> EquipmentData:
	var weapon := EquipmentData.new()
	weapon.item_name = str(spec.name)
	weapon.description = "第二章敌人的真实武器。"
	weapon.strike_motion = int(spec.get("strike_motion", BattleStrikeFeedback.Motion.AUTO))
	weapon.base_damage = int(spec.damage)
	weapon.attack_range = int(spec.range)
	weapon.damage_type = int(spec.get("damage_type", CardEnums.DamageType.STRENGTH))
	weapon.range_type = int(spec.get("range_type", EquipmentData.WeaponRangeType.MELEE))
	weapon.equip_slot = EquipmentData.EquipSlot.WEAPON
	weapon.equip_category = EquipmentData.EquipCategory.TWO_HAND
	return weapon


static func _get_spec(id: StringName) -> Dictionary:
	var military := ["military"]
	var specs := {
		&"siege_bomber": {
			"name": "爆破手", "base_health": 14, "strength": 2, "agility": 5, "intelligence": 4, "stun_resistance": 2,
			"weapon": {"name": "投弹器", "damage": 3, "range": 5, "damage_type": CardEnums.DamageType.INTELLIGENCE, "range_type": EquipmentData.WeaponRangeType.RANGED},
			"trait": "投掷破片弹，贴身时会爆破脱身。受令时向焦土齐投。", "rank": EnemyEnums.EnemyRank.ELITE,
		},
		&"siege_shield": {
			"name": "精英卫士", "base_health": 22, "strength": 4, "agility": 6, "intelligence": 3,
			"weapon": {"name": "骑士剑与盾", "damage": 3, "range": 1, "damage_type": CardEnums.DamageType.STRENGTH, "range_type": EquipmentData.WeaponRangeType.MELEE},
			"trait": "【格挡】每轮首次受到武器打击时，该次伤害减免4点。", "rank": EnemyEnums.EnemyRank.ELITE,
		},
		&"siege_hammer": {
			"name": "重锤兵", "base_health": 14, "strength": 6, "agility": 2, "intelligence": 2,
			"weapon": {"name": "破城重锤", "damage": 6, "range": 1, "damage_type": CardEnums.DamageType.STRENGTH, "range_type": EquipmentData.WeaponRangeType.MELEE},
			"trait": "交替使用肩撞和震地重砸。受令时沿预告路线碾压。", "rank": EnemyEnums.EnemyRank.ELITE,
		},
		&"spectral_knight": {
			"name": "鬼灵骑士", "base_health": 128, "strength": 4, "agility": 9, "intelligence": 4,
			"weapon": {"name": "幽魂长剑", "damage": 4, "range": 1, "damage_type": CardEnums.DamageType.STRENGTH, "range_type": EquipmentData.WeaponRangeType.MELEE},
			"trait": "声明时免费唤醒遗兵，执行时每道命令花费 1 AP。遗兵拥有 4 生命，攻击一次或被击破后在落点沉睡。", "rank": EnemyEnums.EnemyRank.ELITE,
		},
		&"gray_shield_guard": {
			"name": "灰垒盾卫", "base_health": 21, "strength": 4, "agility": 3, "intelligence": 2,
			"weapon": {"name": "灰垒大盾与连枷", "strike_motion": BattleStrikeFeedback.Motion.IMPACT, "damage": 3, "range": 1, "damage_type": CardEnums.DamageType.STRENGTH, "range_type": EquipmentData.WeaponRangeType.MELEE},
			"trait": "【据守】开战获得4点护甲。有护甲时具有借机攻击。",
		},
		&"holy_spearman": {
			"name": "圣枪兵", "base_health": 36, "strength": 4, "agility": 5, "intelligence": 2,
			"weapon": {"name": "圣垒长枪", "strike_motion": BattleStrikeFeedback.Motion.THRUST, "damage": 4, "range": 2, "damage_type": CardEnums.DamageType.STRENGTH, "range_type": EquipmentData.WeaponRangeType.MELEE},
			"trait": "与相邻近战友军共同打击。第3回合发动殉圣，血绽后持续失去生命。", "reserve": {"name": "猩红花冠", "strike_motion": BattleStrikeFeedback.Motion.THRUST, "damage": 6, "range": 3},
		},
		&"fortress_crossbow": {
			"name": "要塞弩手", "base_health": 17, "strength": 2, "agility": 4, "intelligence": 3,
			"weapon": {"name": "要塞重弩", "damage": 6, "range": 5, "damage_type": CardEnums.DamageType.AGILITY, "range_type": EquipmentData.WeaponRangeType.RANGED},
			"trait": "【引火者】交替发射燃烧矢和鼓风矢。优先瞄准能炸到对手的桶，直接引爆时伤害+4。",
		},
		&"field_priest": {
			"name": "马丁弟兄", "base_health": 19, "strength": 2, "agility": 4, "intelligence": 5,
			"weapon": {"name": "圣杖", "damage": 3, "range": 3, "damage_type": CardEnums.DamageType.INTELLIGENCE, "range_type": EquipmentData.WeaponRangeType.RANGED},
			"trait": "三个马丁可分头包扎并协攻。【一哄而散】每轮首次受到近战打击后远离攻击者至多2格，护甲完全吸收也触发。",
		},
		&"punishment_knight": {
			"name": "刑罚骑士", "rank": EnemyEnums.EnemyRank.STRONG, "base_health": 27, "strength": 5, "agility": 5, "intelligence": 2,
			"weapon": {"name": "刑罚巨刃", "damage": 5, "range": 1, "damage_type": CardEnums.DamageType.STRENGTH, "range_type": EquipmentData.WeaponRangeType.MELEE},
			"trait": "生命首次降至一半或以下后失控。下次起招式扩大范围，可能伤及友军。",
		},
		&"standard_bearer": {
			"name": "执旗官", "rank": EnemyEnums.EnemyRank.STRONG, "base_health": 20, "strength": 3, "agility": 7, "intelligence": 4,
			"weapon": {"name": "军旗", "damage": 3, "range": 2, "damage_type": CardEnums.DamageType.INTELLIGENCE, "range_type": EquipmentData.WeaponRangeType.MELEE},
			"trait": "战旗范围3内友军伤害与减伤各+1。友军阵亡或出现斩杀机会时插旗，拔剑参战。", "reserve": {"name": "军官佩剑", "damage": 5, "range": 1, "damage_type": CardEnums.DamageType.AGILITY},
		},
		&"holy_bastion_commander": {
			"name": "军士长", "base_health": 34, "strength": 6, "agility": 7, "stun_resistance": 4, "intelligence": 4,
			"weapon": {"name": "军士长战戟", "damage": 4, "range": 2, "damage_type": CardEnums.DamageType.STRENGTH, "range_type": EquipmentData.WeaponRangeType.MELEE},
			"trait": "每轮亲自出招，号令一名随员紧随其后合击。随员阵亡后仍会独自出招。", "rank": EnemyEnums.EnemyRank.ELITE,
		},
		&"creation_shard": {"name": "造物裂片", "base_health": 13, "strength": 4, "agility": 4, "intelligence": 6, "weapon": {"name": "造物射线", "damage": 3, "range": 3, "damage_type": CardEnums.DamageType.INTELLIGENCE, "range_type": EquipmentData.WeaponRangeType.RANGED}, "variant_pools": ["mage", "warlock", "ranger", "monster"], "variant_counts": {"monster": 2}, "tags": ["aberration"], "art_index": 7, "trait": "每次行动开始时，造物裂片随机放逐 1 张手牌，然后随机生成 1 张怪物化职业牌并加入手牌；没有手牌时不执行换牌。锁定意图时若当前生命不高于生命上限的一半，先进入过载：本回合获得 +3 伤害加值，并在回合结束时失去等同于当前生命的生命。"},
		&"blood_construct": {"name": "魔血构造体", "rank": EnemyEnums.EnemyRank.ELITE, "base_health": 16, "strength": 3, "agility": 4, "intelligence": 4, "weapon": {"strike_motion": 1, "name": "魔血脉冲", "damage": 3, "range": 2, "damage_type": CardEnums.DamageType.INTELLIGENCE}, "reserve": {"name": "血肉巨爪", "damage": 5, "range": 1}, "military": 4, "variant_pools": ["warlock"], "variant_extra": ["warlock"], "curse_cards": [CardIds.CURSE_INDUSTRY_BLOOD], "tags": ["aberration"], "art_index": 8, "trait": "魔血构造体每打出一张诅咒牌，获得 2 点咒波。正位且拥有咒波时，优先消耗全部咒波并倒转：切换为血肉巨爪，将力量改为 4、敏捷改为 1、智力改为 4，并按消耗前咒波显化至多 4 张临时畸变牌。正位、生命高于 5 且战场上没有存活血肉衍生物时，尝试在相邻空格召唤血肉衍生物；成功时失去 5 生命，没有空格时不失去生命且不召唤。逆位时，若有相邻存活非首领友军，优先吞噬单位列表中的第一名：目标死亡，构造体的生命上限和当前生命各提高目标原当前生命，并永久获得等同于目标当前武器基础伤害的伤害加值。逆位、咒波为 0、没有吞噬目标且本场尚未发动往生时，回复 10 生命，将 1 张血之业洗入牌库；往生每场战斗限一次。"},
		&"corrupt_heart_veil": {"name": "腐心帷幕", "rank": EnemyEnums.EnemyRank.BOSS, "base_health": 157, "strength": 4, "agility": 1, "intelligence": 2, "weapon": {"name": "腐心福音", "damage": 3, "range": 6, "damage_type": CardEnums.DamageType.INTELLIGENCE, "range_type": EquipmentData.WeaponRangeType.RANGED}, "military": 4, "variant_pools": ["warlock"], "variant_counts": {"warlock": 2}, "variant_extra": ["warlock", "warlock"], "curse_cards": [CardIds.CURSE_INDUSTRY_BLOOD, CardIds.CURSE_INDUSTRY_GREED, CardIds.CURSE_INDUSTRY_CRIPPLE, CardIds.CURSE_INDUSTRY_DISEASE], "tags": ["boss", "aberration"], "art_index": 9, "trait": "第一阶段中，腐心帷幕由第二章怪物牌直接造成的属性伤害改为攻击距离自身超过 1 格的所有其他存活单位；每名实际受到正数伤害的单位额外获得 2 点咒波。第一阶段回合结束时，将所有相邻冒险者推开至多 3 格；从第 3 轮起标记福音，并在下次行动开始时先结算福音。福音结算后进入第二阶段。第二阶段回合开始时，将最远的冒险者拉近至多 3 格；并列时优先当前生命较低、行动顺序较早者。腐心帷幕每次造成正数伤害后，对该行动中的每个目标至多触发一次额外固定伤害，数值等于目标当前咒波且不消耗咒波。第二阶段回合结束时，对距离 2 内每名冒险者造成等同于其诅咒区牌数的固定伤害。"},
		&"gray_bastion_paladin": {
			"name": "灰垒圣骑", "base_health": 57, "strength": 6, "agility": 5, "intelligence": 3,
			"weapon": {"name": "圣骑重剑", "damage": 5, "range": 1, "damage_type": CardEnums.DamageType.STRENGTH, "range_type": EquipmentData.WeaponRangeType.MELEE},
			"trait": "圣徽提供加护。首次破柱或生命降至半数时预告神谕，死亡后军神圣骸复起。", "rank": EnemyEnums.EnemyRank.BOSS, "tags": military + ["boss"], "art_index": 10,
		},
		&"triumph_statue": {"name": "凯旋圣像", "rank": EnemyEnums.EnemyRank.BOSS, "base_health": 47, "strength": 1, "agility": 1, "intelligence": 1, "weapon": {"strike_motion": 1, "name": "静默圣徽", "damage": 1, "range": 0}, "tags": ["support", "statue", "boss"], "art_index": 11, "trait": "凯旋圣像可以成为攻击目标，但不进入行动顺序。每次受到伤害后，生命降至 38、25、13、0 时分别熄灭灰垒圣骑的杯、盾、翼、剑圣徽；一次伤害跨越多个阈值时，依次熄灭所有被跨越的圣徽。"},
		&"military_god_remains": {
			"name": "军神圣骸", "base_health": 77, "strength": 7, "agility": 6, "intelligence": 4,
			"weapon": {"name": "军神巨刃", "damage": 6, "range": 2, "damage_type": CardEnums.DamageType.STRENGTH, "range_type": EquipmentData.WeaponRangeType.MELEE},
			"trait": "破碎的圣徽会使对应的奇迹扭曲。已经公开的奇迹不改变。", "rank": EnemyEnums.EnemyRank.BOSS, "tags": military + ["boss"], "art_index": 10,
		},
		&"flesh_spawn": {"name": "血肉衍生物", "base_health": 2, "fixed_max_health": 2, "strength": 3, "agility": 4, "intelligence": 3, "weapon": {"name": "血肉齿爪", "damage": 2, "range": 1}, "tags": ["summon"], "art_index": 8, "trait": "由魔血构造体召唤时，血肉衍生物拥有固定 2 点生命上限，与召唤者共享牌库和弃牌堆，但拥有独立手牌；召唤后从共享牌库抽 2 张牌。"},
	}
	return (specs.get(id, {}) as Dictionary).duplicate(true)
