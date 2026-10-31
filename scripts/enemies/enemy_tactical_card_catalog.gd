extends RefCounted
class_name EnemyTacticalCardCatalog

# 为敌人牌建立类别评分、连携条件及旧 AI 预设；提供战术元数据，不生成实际行动。
# 战术评分只按固定 ID 分派；显示名称不参与规则匹配。

static func create_entry(card: CardData, max_copies: int = 1) -> EnemyCardPoolEntry:
	var entry := EnemyCardPoolEntry.new()
	entry.card = card
	entry.card_id = card.card_id if card != null else StringName()
	entry.max_copies = max_copies
	entry.intent_ratings = _ratings_for(card)
	entry.base_score = entry.intent_ratings[0].base_score if not entry.intent_ratings.is_empty() else 0
	return entry


static func create_profile(preset: int) -> EnemyAIProfile:
	return EnemyAIProfile.create_preset(preset)


static func _ratings_for(card: CardData) -> Array[EnemyCardIntentRating]:
	if card == null:
		return []
	match card.card_id:
		CardIds.ENEMY_OMEN_MELEE, CardIds.ENEMY_OMEN_RANGED: return [_rating(EnemyIntentCategory.Type.ATTACK, 12, 4, 0, 0, 1)]
		CardIds.ENEMY_HUNTER_PULL, CardIds.ENEMY_HUNTER_CUT, CardIds.ENEMY_KRAKEN_STRANGLE: return [_rating(EnemyIntentCategory.Type.ATTACK, 12, 5), _rating(EnemyIntentCategory.Type.HARVEST, 12, 5)]
		CardIds.ENEMY_KRAKEN_AREA, CardIds.ENEMY_ANCHOR_SLAM: return [_rating(EnemyIntentCategory.Type.ATTACK, 12, 5)]
		CardIds.ENEMY_ANCHOR_GUARD: return [_rating(EnemyIntentCategory.Type.DEFEND, 10, 0, 5)]
		CardIds.ENEMY_PURSUING_SLASH: return [_rating(EnemyIntentCategory.Type.ATTACK, 10, 4), _rating(EnemyIntentCategory.Type.HARVEST, 12, 8)]
		CardIds.ENEMY_COVERING_SHOT, CardIds.ENEMY_HUNGRY_BITE, CardIds.ENEMY_HOOK_THRUST: return [_rating(EnemyIntentCategory.Type.ATTACK, 11, 4), _rating(EnemyIntentCategory.Type.HARVEST, 10, 4)]
		CardIds.ENEMY_RETREAT_SHOT: return [_rating(EnemyIntentCategory.Type.ATTACK, 10, 4), _rating(EnemyIntentCategory.Type.RETREAT, 10, 4, 0, 0, 0, 2)]
		CardIds.ENEMY_STILL_WATER_HIDE: return [_rating(EnemyIntentCategory.Type.DEFEND, 10, 0, 3), _rating(EnemyIntentCategory.Type.RETREAT, 10, 0, 3, 0, 0, 4)]
		CardIds.ENEMY_STRIKE_MELEE, CardIds.ENEMY_STRIKE_RANGED: return [_rating(EnemyIntentCategory.Type.ATTACK, 10, 4), _rating(EnemyIntentCategory.Type.HARVEST, 9, 4)]
		CardIds.ENEMY_PARRY: return [_rating(EnemyIntentCategory.Type.DEFEND, 10, 0, 5)]
		CardIds.MONSTER_APPROACH_BITE: return [_rating(EnemyIntentCategory.Type.APPROACH, 12, 3, 0, 0, 0, 1), _rating(EnemyIntentCategory.Type.ATTACK, 9, 3), _rating(EnemyIntentCategory.Type.HARVEST, 10, 3)]
		CardIds.MONSTER_DRAG_TEAR: return [_rating(EnemyIntentCategory.Type.ATTACK, 10, 4, 0, 0, 0, 0, 1), _rating(EnemyIntentCategory.Type.UTILITY, 8, 2, 0, 0, 0, 1), _rating(EnemyIntentCategory.Type.HARVEST, 8, 4)]
		CardIds.MONSTER_PACK_HUNT: return [_rating(EnemyIntentCategory.Type.ATTACK, 11, 5), _rating(EnemyIntentCategory.Type.HARVEST, 10, 5)]
		CardIds.MONSTER_HUNKER_HIDE: return [_rating(EnemyIntentCategory.Type.DEFEND, 10, 0, 5)]
		CardIds.MONSTER_SEWAGE_SPIT: return [_rating(EnemyIntentCategory.Type.ATTACK, 8, 3), _rating(EnemyIntentCategory.Type.UTILITY, 9, 2, 0, 0, 0, 0, 0, 0, 2)]
		CardIds.MONSTER_SUBMERGE: return [_rating(EnemyIntentCategory.Type.RETREAT, 12, 0, 3, 0, 0, 4), _rating(EnemyIntentCategory.Type.DEFEND, 8, 0, 3), _rating(EnemyIntentCategory.Type.APPROACH, 7, 0, 0, 0, 0, 4), _rating(EnemyIntentCategory.Type.UTILITY, 6, 0, 2, 0, 0, 3)]
		CardIds.MONSTER_GUARD_HISS: return [_rating(EnemyIntentCategory.Type.DEFEND, 11, 0, 4, 0, 1), _rating(EnemyIntentCategory.Type.UTILITY, 9, 0, 3, 0, 1, 0, 0, 0, 2)]
		CardIds.MONSTER_EMPTY_EYE: return [_rating(EnemyIntentCategory.Type.UTILITY, 12, 0, 0, 0, 1, 0, 0, 0, 4)]
		CardIds.MONSTER_LASHING_TENTACLE: return [_rating(EnemyIntentCategory.Type.ATTACK, 10, 4, 0, 0, 0, 0, 2), _rating(EnemyIntentCategory.Type.UTILITY, 10, 2, 0, 0, 0, 0, 2), _rating(EnemyIntentCategory.Type.HARVEST, 8, 4)]
		CardIds.MONSTER_BLOOD_MOUTH: return [_rating(EnemyIntentCategory.Type.ATTACK, 10, 4, 0, 4), _rating(EnemyIntentCategory.Type.DEFEND, 9, 2, 0, 4), _rating(EnemyIntentCategory.Type.HARVEST, 11, 4, 0, 4)]
		CardIds.MONSTER_EXTRA_LIMBS: return [_rating(EnemyIntentCategory.Type.ATTACK, 10, 3), _rating(EnemyIntentCategory.Type.HARVEST, 8, 3)]
		CardIds.MONSTER_SCORCH_SAC: return [_rating(EnemyIntentCategory.Type.ATTACK, 9, 4), _rating(EnemyIntentCategory.Type.UTILITY, 8, 2, 0, 0, 0, 0, 0, 0, 2)]
		CardIds.MONSTER_ENLIGHTENED_TUMOR: return [_rating(EnemyIntentCategory.Type.UTILITY, 12, 0, 0, 0, 1, 0, 0, 0, 5)]
		CardIds.MONSTER_NIGHT_MEMBRANE: return [_rating(EnemyIntentCategory.Type.HARVEST, 11, 6), _rating(EnemyIntentCategory.Type.ATTACK, 8, 5), _rating(EnemyIntentCategory.Type.UTILITY, 6, 2, 0, 0, 0, 0, 0, 0, 3)]
		CardIds.MONSTER_IRRADIATED_GLAND: return [_rating(EnemyIntentCategory.Type.CURSE, 12, 0, 0, 0, 0, 0, 1, 4), _rating(EnemyIntentCategory.Type.UTILITY, 8, 0, 0, 0, 0, 0, 0, 2, 3)]
		CardIds.MONSTER_STAMPEDING_FEET: return [_rating(EnemyIntentCategory.Type.ATTACK, 12, 6), _rating(EnemyIntentCategory.Type.HARVEST, 10, 6)]
		CardIds.ENEMY_CH2_FORMATION_ADVANCE: return [_rating(EnemyIntentCategory.Type.APPROACH, 12, 4, 0, 0, 0, 2, 0, 0, 0, [], ["movement_buff"], [], 4), _rating(EnemyIntentCategory.Type.ATTACK, 9, 4), _rating(EnemyIntentCategory.Type.HARVEST, 10, 4)]
		CardIds.ENEMY_CH2_SHIELD_WALL: return [_rating(EnemyIntentCategory.Type.DEFEND, 11, 0, 6)]
		CardIds.ENEMY_CH2_COORDINATED_THRUST: return [_rating(EnemyIntentCategory.Type.ATTACK, 12, 6), _rating(EnemyIntentCategory.Type.HARVEST, 11, 6)]
		CardIds.ENEMY_CH2_FORTRESS_VOLLEY: return [_rating(EnemyIntentCategory.Type.CURSE, 10, 3, 0, 0, 0, 0, 0, 2), _rating(EnemyIntentCategory.Type.ATTACK, 9, 4), _rating(EnemyIntentCategory.Type.UTILITY, 7, 2, 0, 0, 0, 0, 0, 2)]
		CardIds.ENEMY_CH2_RALLY_LINE: return [_rating(EnemyIntentCategory.Type.DEFEND, 11, 0, 5, 0, 1), _rating(EnemyIntentCategory.Type.UTILITY, 10, 0, 3, 0, 1, 0, 0, 0, 3)]
		CardIds.ENEMY_CH2_FORCED_MARCH: return [_rating(EnemyIntentCategory.Type.UTILITY, 11, 0, 0, 0, 0, 2, 0, 0, 4, [], [], ["movement_buff"]), _rating(EnemyIntentCategory.Type.APPROACH, 10, 0, 0, 0, 0, 2, 0, 0, 2, [], [], ["movement_buff"]), _rating(EnemyIntentCategory.Type.RETREAT, 6, 0, 0, 0, 0, 2, 0, 0, 1, [], [], ["movement_buff"])]
		CardIds.ENEMY_CH2_PUNITIVE_ORDER: return [_rating(EnemyIntentCategory.Type.HARVEST, 12, 6), _rating(EnemyIntentCategory.Type.ATTACK, 11, 5)]
		CardIds.ENEMY_CH2_WATCHFUL_STANCE: return [_rating(EnemyIntentCategory.Type.UTILITY, 12, 0, 2, 0, 0, 0, 0, 0, 5), _rating(EnemyIntentCategory.Type.DEFEND, 8, 0, 2)]
		CardIds.ENEMY_CH2_ARC_BOLT: return [_rating(EnemyIntentCategory.Type.ATTACK, 10, 4), _rating(EnemyIntentCategory.Type.HARVEST, 8, 4)]
		CardIds.ENEMY_CH2_ARCANE_WARD: return [_rating(EnemyIntentCategory.Type.DEFEND, 11, 0, 5)]
		CardIds.ENEMY_CH2_BLOOD_HEX: return [_rating(EnemyIntentCategory.Type.CURSE, 12, 3, 0, 0, 0, 0, 0, 2), _rating(EnemyIntentCategory.Type.ATTACK, 8, 3), _rating(EnemyIntentCategory.Type.UTILITY, 7, 2, 0, 0, 0, 0, 0, 2)]
		CardIds.ENEMY_CH2_DARK_BARGAIN: return [_rating(EnemyIntentCategory.Type.UTILITY, 12, 0, 0, 0, 2, 0, 0, 0, 4)]
		CardIds.ENEMY_CH2_EVASIVE_STEP: return [_rating(EnemyIntentCategory.Type.RETREAT, 12, 0, 2, 0, 0, 2), _rating(EnemyIntentCategory.Type.DEFEND, 8, 0, 2)]
		CardIds.ENEMY_CH2_AIMED_SHOT: return [_rating(EnemyIntentCategory.Type.ATTACK, 11, 5), _rating(EnemyIntentCategory.Type.HARVEST, 11, 5)]
		CardIds.BATTLE_SLAM, CardIds.ENEMY_CH1_SLAM: return [_rating(EnemyIntentCategory.Type.ATTACK, 10, 5, 0, 0, 0, 0, 1), _rating(EnemyIntentCategory.Type.HARVEST, 9, 5)]
		CardIds.BATTLE_CHARGE, CardIds.ENEMY_CH1_CHARGE: return [_rating(EnemyIntentCategory.Type.APPROACH, 12, 4, 0, 0, 0, 3), _rating(EnemyIntentCategory.Type.ATTACK, 8, 4), _rating(EnemyIntentCategory.Type.HARVEST, 9, 4)]
		CardIds.DEFENSIVE_STANCE, CardIds.ENEMY_CH1_DEFENSIVE_STANCE: return [_rating(EnemyIntentCategory.Type.DEFEND, 12, 0, 6), _rating(EnemyIntentCategory.Type.UTILITY, 7, 0, 3, 0, 0, 0, 0, 0, 2)]
		CardIds.RANGER_PERILOUS_ASSAULT, CardIds.ENEMY_CH1_PERILOUS_ASSAULT: return [_rating(EnemyIntentCategory.Type.ATTACK, 10, 4), _rating(EnemyIntentCategory.Type.HARVEST, 9, 4)]
		CardIds.RANGER_CROSSBOW_TETHER, CardIds.ENEMY_CH1_CROSSBOW_TETHER: return [_rating(EnemyIntentCategory.Type.ATTACK, 9, 4), _rating(EnemyIntentCategory.Type.UTILITY, 10, 2, 0, 0, 0, 1, 1), _rating(EnemyIntentCategory.Type.HARVEST, 8, 4)]
		CardIds.ENEMY_CH1_VERDANT_STRIKE: return [_rating(EnemyIntentCategory.Type.ATTACK, 9, 4, 3), _rating(EnemyIntentCategory.Type.DEFEND, 8, 2, 4), _rating(EnemyIntentCategory.Type.HARVEST, 8, 4)]
		CardIds.DRUID_MOONLIT_MEND, CardIds.ENEMY_CH1_MOONLIGHT:
			var defend := _rating(EnemyIntentCategory.Type.DEFEND, 10, 0, 0, 5)
			defend.target_preference = EnemyCardPoolEntry.TargetPreference.ALLY
			var utility := _rating(EnemyIntentCategory.Type.UTILITY, 9, 2, 0, 3)
			utility.target_preference = EnemyCardPoolEntry.TargetPreference.ALLY
			var attack := _rating(EnemyIntentCategory.Type.ATTACK, 8, 4)
			attack.target_preference = EnemyCardPoolEntry.TargetPreference.OPPONENT
			return [defend, utility, attack]
		CardIds.DRUID_ROOTED_INSIGHT, CardIds.ENEMY_CH1_ROOTED_INSIGHT: return [_rating(EnemyIntentCategory.Type.UTILITY, 12, 0, 0, 0, 2, 0, 0, 0, 4)]
		CardIds.DRUID_CANOPY_CYCLE, CardIds.ENEMY_CH1_CANOPY_SHAPE: return [_rating(EnemyIntentCategory.Type.UTILITY, 11, 0, 0, 0, 2, 0, 0, 0, 5), _rating(EnemyIntentCategory.Type.DEFEND, 10, 0, 6)]
		CardIds.DRUID_WILD_SHAPE, CardIds.ENEMY_CH1_WILD_SHAPE: return [_rating(EnemyIntentCategory.Type.UTILITY, 11, 0, 0, 0, 1, 0, 0, 0, 5, [], [], ["damage_buff"]), _rating(EnemyIntentCategory.Type.DEFEND, 9, 0, 4)]
		CardIds.CURSE_INDUSTRY_BLOOD: return [_rating(EnemyIntentCategory.Type.CURSE, 12, 8, 0, 4, 0, 0, 0, 3), _rating(EnemyIntentCategory.Type.ATTACK, 12, 8), _rating(EnemyIntentCategory.Type.HARVEST, 12, 8), _rating(EnemyIntentCategory.Type.DEFEND, 9, 3, 0, 4)]
		CardIds.CURSE_INDUSTRY_UNIVERSAL_LOVE: return [_rating(EnemyIntentCategory.Type.CURSE, 9, 0, 4, 0, 2, 0, 0, 2), _rating(EnemyIntentCategory.Type.UTILITY, 12, 0, 4, 0, 2, 0, 0, 0, 4), _rating(EnemyIntentCategory.Type.DEFEND, 11, 0, 5)]
		CardIds.CURSE_INDUSTRY_GREED: return [_rating(EnemyIntentCategory.Type.CURSE, 10, 0, 0, 0, 3, 0, 0, 2), _rating(EnemyIntentCategory.Type.UTILITY, 12, 0, 0, 0, 3, 0, 0, 0, 5)]
		CardIds.CURSE_INDUSTRY_CRIPPLE: return [_rating(EnemyIntentCategory.Type.CURSE, 9, 0, 0, 0, 0, 4, 1, 2), _rating(EnemyIntentCategory.Type.UTILITY, 10, 0, 0, 0, 0, 4, 1), _rating(EnemyIntentCategory.Type.RETREAT, 9, 0, 0, 0, 0, 4), _rating(EnemyIntentCategory.Type.APPROACH, 8, 0, 0, 0, 0, 4)]
		CardIds.CURSE_INDUSTRY_DISEASE: return [_rating(EnemyIntentCategory.Type.CURSE, 12, 0, 0, 0, 0, 0, 1, 5), _rating(EnemyIntentCategory.Type.UTILITY, 8, 0, 0, 0, 0, 0, 1, 2)]
		_:
			return [_rating(EnemyIntentCategory.Type.UTILITY, 5, 0, 0, 0, 0, 0, 0, 0, 1)]


static func _rating(
	category: int,
	base_score: int,
	damage: int = 0,
	defense: int = 0,
	healing: int = 0,
	draw: int = 0,
	movement: int = 0,
	control: int = 0,
	curse: int = 0,
	utility: int = 0,
	required: Array = [],
	preferred: Array = [],
	provided: Array = [],
	combo_bonus: int = 0
) -> EnemyCardIntentRating:
	var rating := EnemyCardIntentRating.new()
	rating.category = category
	rating.base_score = base_score
	rating.damage_value = damage
	rating.defense_value = defense
	rating.healing_value = healing
	rating.draw_value = draw
	rating.movement_value = movement
	rating.control_value = control
	rating.curse_value = curse
	rating.utility_value = utility
	rating.required_tags = PackedStringArray(required)
	rating.preferred_tags = PackedStringArray(preferred)
	rating.provided_tags = PackedStringArray(provided)
	rating.combo_bonus = combo_bonus
	return rating
