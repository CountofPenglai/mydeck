extends RefCounted
class_name DynamicCardFactory

# 无状态定义工厂，不依赖敌人目录或 CardRegistry，避免循环初始化。
const CHAPTER_ONE := {
	CardIds.ENEMY_CH1_SLAM: ["猛击", "使用者对目标进行一次武器打击。结算后，若目标仍存活且使用者有护甲，向目标施加 1 层眩晕。", 2, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.WEAPON, ChapterOneEnemyClassCardEffect.Kind.SLAM, 0],
	CardIds.ENEMY_CH1_CHARGE: ["冲锋", "近战。向范围 3 内的点名敌人方向【冲锋】3 格，对撞到的敌人造成武器伤害。", 2, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.WEAPON, ChapterOneEnemyClassCardEffect.Kind.CHARGE, 4],
	CardIds.ENEMY_CH1_DEFENSIVE_STANCE: ["防御架势", "使用者获得 6 护甲。", 2, CardEnums.TargetType.NONE, CardEnums.CardType.SKILL, CardEnums.DamageType.STRENGTH, ChapterOneEnemyClassCardEffect.Kind.DEFENSIVE_STANCE, 0],
	CardIds.ENEMY_CH1_PERILOUS_ASSAULT: ["险步突袭", "使用者对目标进行一次武器打击。结算后，若使用者与目标相邻，使用者远离目标移动 1 格；该移动不要求打击命中或造成伤害。", 1, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.WEAPON, ChapterOneEnemyClassCardEffect.Kind.PERILOUS_ASSAULT, 0],
	CardIds.ENEMY_CH1_CROSSBOW_TETHER: ["弩索牵引", "使用者对目标进行一次武器打击。若该打击造成正数伤害且目标仍存活，将目标向使用者拉近 1 格。", 2, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.WEAPON, ChapterOneEnemyClassCardEffect.Kind.CROSSBOW_TETHER, 4],
	CardIds.ENEMY_CH1_VERDANT_STRIKE: ["苍翠打击", "使用者对目标进行一次武器打击，然后按结算时的手牌数获得等量护甲，至多 5 护甲；手牌数包括本牌。", 2, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.WEAPON, ChapterOneEnemyClassCardEffect.Kind.VERDANT_STRIKE, 0],
	CardIds.ENEMY_CH1_MOONLIGHT: ["月光", "若目标是友方单位，使其回复 4 生命；否则对目标造成 4 点智力伤害。", 1, CardEnums.TargetType.SINGLE, CardEnums.CardType.SKILL, CardEnums.DamageType.INTELLIGENCE, ChapterOneEnemyClassCardEffect.Kind.MOONLIGHT, 3],
	CardIds.ENEMY_CH1_ROOTED_INSIGHT: ["根系洞察", "使用者抽 2 张牌。", 1, CardEnums.TargetType.NONE, CardEnums.CardType.SKILL, CardEnums.DamageType.INTELLIGENCE, ChapterOneEnemyClassCardEffect.Kind.ROOTED_INSIGHT, 0],
	CardIds.ENEMY_CH1_CANOPY_SHAPE: ["蓄翠化形", "使用者获得 6 护甲，然后抽 1 张牌。", 2, CardEnums.TargetType.NONE, CardEnums.CardType.SKILL, CardEnums.DamageType.INTELLIGENCE, ChapterOneEnemyClassCardEffect.Kind.CANOPY_SHAPE, 0],
	CardIds.ENEMY_CH1_WILD_SHAPE: ["野性变形", "使用者本回合获得 +2 伤害加值，然后抽 1 张牌。", 1, CardEnums.TargetType.NONE, CardEnums.CardType.SKILL, CardEnums.DamageType.INTELLIGENCE, ChapterOneEnemyClassCardEffect.Kind.WILD_SHAPE, 0],
}
# 第一章与角色同招的牌沿用同一幅画；独有敌牌的草图按稳定 ID 命名。
const CHAPTER_ONE_ART := {
	CardIds.ENEMY_CH1_SLAM: "tactical/battle_slam.png",
	CardIds.ENEMY_CH1_CHARGE: "tactical/battle_charge.png",
	CardIds.ENEMY_CH1_DEFENSIVE_STANCE: "tactical/defensive_stance.png",
	CardIds.ENEMY_CH1_PERILOUS_ASSAULT: "sketches/ranger_perilous_assault.webp",
	CardIds.ENEMY_CH1_CROSSBOW_TETHER: "sketches/ranger_crossbow_tether.webp",
	CardIds.ENEMY_CH1_VERDANT_STRIKE: "sketches/druid_verdant_strike.webp",
	CardIds.ENEMY_CH1_MOONLIGHT: "tactical/druid_moonlit_mend_card.png",
	CardIds.ENEMY_CH1_ROOTED_INSIGHT: "sketches/druid_rooted_insight.webp",
	CardIds.ENEMY_CH1_CANOPY_SHAPE: "sketches/druid_canopy_cycle.webp",
	CardIds.ENEMY_CH1_WILD_SHAPE: "sketches/druid_wild_shape.webp",
}
const CHAPTER_TWO := {
	CardIds.ENEMY_CH2_GOSPEL: ["福音", "使用者对所有其他存活单位分别造成基础伤害 6 的智力伤害。每名实际受到正数伤害的单位获得 1 点咒波，并将 1 张辐照咒害洗入其牌库。然后使用者进入第二阶段：力量改为 6、敏捷改为 3、智力改为 1、生命上限改为 169、武器基础伤害改为 5、攻击范围改为 2，并将当前 AP 改为 0；当前生命不会因生命上限变化而回复。", 0, CardEnums.TargetType.NONE, CardEnums.CardType.CURSE, CardEnums.DamageType.INTELLIGENCE, ChapterTwoEnemyCardEffect.Kind.GOSPEL, 6],
	CardIds.ENEMY_CH2_AIMED_SHOT: ["裂片·瞄准射击", "使用者对目标造成 4 点敏捷伤害。", 2, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.AGILITY, ChapterTwoEnemyCardEffect.Kind.AIMED_SHOT, 5],
	CardIds.ENEMY_CH2_ARCANE_WARD: ["裂片·秘法护盾", "使用者获得 5 护甲。", 1, CardEnums.TargetType.SELF, CardEnums.CardType.SKILL, CardEnums.DamageType.INTELLIGENCE, ChapterTwoEnemyCardEffect.Kind.ARCANE_WARD],
	CardIds.ENEMY_CH2_ARC_BOLT: ["裂片·秘法弹", "使用者对目标造成 3 点智力伤害。", 1, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.INTELLIGENCE, ChapterTwoEnemyCardEffect.Kind.ARC_BOLT, 4],
	CardIds.ENEMY_CH2_BLOOD_HEX: ["裂片·血咒", "使用者对目标造成 2 点智力伤害；若造成正数伤害，向目标施加 2 点咒波。", 1, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.INTELLIGENCE, ChapterTwoEnemyCardEffect.Kind.BLOOD_HEX, 4],
	CardIds.ENEMY_CH2_COORDINATED_THRUST: ["协同突刺", "使用者对目标进行一次武器打击；若处于军阵，该打击获得 +2 伤害加值。", 2, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.STRENGTH, ChapterTwoEnemyCardEffect.Kind.COORDINATED_THRUST, 4],
	CardIds.ENEMY_CH2_DARK_BARGAIN: ["裂片·黑暗交易", "使用者先失去 2 生命，然后抽 2 张牌。", 0, CardEnums.TargetType.SELF, CardEnums.CardType.SKILL, CardEnums.DamageType.INTELLIGENCE, ChapterTwoEnemyCardEffect.Kind.DARK_BARGAIN],
	CardIds.ENEMY_CH2_EVASIVE_STEP: ["裂片·闪避步", "使用者向远离最近敌人的方向移动至多 2 格，然后获得 2 护甲。没有存活敌人或没有更远的可用格时不移动，但仍获得护甲。", 1, CardEnums.TargetType.SELF, CardEnums.CardType.SKILL, CardEnums.DamageType.AGILITY, ChapterTwoEnemyCardEffect.Kind.EVASIVE_STEP],
	CardIds.ENEMY_CH2_FORCED_MARCH: ["强行军", "使使用者下一次非强制移动的移动距离 +1；若处于军阵，改为 +2。该加值在完成该次移动后移除，未移动时不会到期。", 1, CardEnums.TargetType.SELF, CardEnums.CardType.SKILL, CardEnums.DamageType.AGILITY, ChapterTwoEnemyCardEffect.Kind.FORCED_MARCH],
	CardIds.ENEMY_CH2_FORMATION_ADVANCE: ["列阵推进", "使用者向目标移动至多 1 格；若处于军阵，改为至多 2 格。移动后若目标仍存活且位于当前武器范围内，对其进行一次武器打击。", 1, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.STRENGTH, ChapterTwoEnemyCardEffect.Kind.FORMATION_ADVANCE, 4],
	CardIds.ENEMY_CH2_FORTRESS_VOLLEY: ["要塞齐射", "使用者对目标造成 3 点敏捷伤害。若造成正数伤害，向目标施加 1 点咒波；若使用者处于军阵，改为 2 点咒波。", 2, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.AGILITY, ChapterTwoEnemyCardEffect.Kind.FORTRESS_VOLLEY, 4],
	CardIds.ENEMY_CH2_PUNITIVE_ORDER: ["刑罚令", "使用者对目标进行一次武器打击；若目标当前拥有咒波，该打击获得 +2 伤害加值。", 2, CardEnums.TargetType.SINGLE, CardEnums.CardType.ATTACK, CardEnums.DamageType.STRENGTH, ChapterTwoEnemyCardEffect.Kind.PUNITIVE_ORDER, 4],
	CardIds.ENEMY_CH2_RALLY_LINE: ["整队号令", "目标友方单位获得 3 护甲并抽 1 张牌；若使用者处于军阵，改为获得 5 护甲。", 1, CardEnums.TargetType.SINGLE, CardEnums.CardType.SKILL, CardEnums.DamageType.INTELLIGENCE, ChapterTwoEnemyCardEffect.Kind.RALLY_LINE, 3],
	CardIds.ENEMY_CH2_SHIELD_WALL: ["盾墙", "使用者获得 4 护甲；若处于军阵，改为获得 6 护甲。", 1, CardEnums.TargetType.SELF, CardEnums.CardType.SKILL, CardEnums.DamageType.STRENGTH, ChapterTwoEnemyCardEffect.Kind.SHIELD_WALL],
	CardIds.ENEMY_CH2_WATCHFUL_STANCE: ["公开戒备", "使用者获得 2 护甲，然后将本牌从手牌移入附魔区。", 1, CardEnums.TargetType.SELF, CardEnums.CardType.ENCHANTMENT, CardEnums.DamageType.STRENGTH, ChapterTwoEnemyCardEffect.Kind.WATCHFUL_STANCE],
}

static func create_card(card_id: StringName) -> CardData:
	var card := CardData.new()
	card.card_id = card_id
	card.reward_eligible = false
	if card_id == CardIds.CORROSION_HARM:
		card.card_name = "咒害·蛊蚀"
		card.description = "本牌不能打出。持有者的回合结束时，若本牌仍在其手牌中，将本牌移入放逐区，然后持有者失去 1 点生命并获得 1 点咒波。"
		card.card_type = CardEnums.CardType.CURSE
		card.ap_cost = 99
		card.effect = DruidCorrosionCurseEffect.new()
		card.artwork = _get_artwork(card_id)
		return card
	var first := CHAPTER_ONE.has(card_id)
	var spec: Array = CHAPTER_ONE.get(card_id, []) if first else CHAPTER_TWO.get(card_id, [])
	if spec.is_empty():
		return null
	card.artwork = _get_artwork(card_id)
	card.card_name = spec[0]
	card.description = spec[1]
	card.resolution_rules = card.description
	card.card_text = card.description.replace("使用者对目标进行一次武器打击", "对武器范围内的目标敌人造成武器伤害") \
		.replace("对其进行一次武器打击", "对其造成武器伤害").replace("该打击", "该攻击").replace("打击命中", "攻击命中")
	card.ap_cost = spec[2]
	card.target_type = spec[3]
	card.card_type = spec[4]
	card.damage_type = spec[5]
	var range_value := int(spec[7]) if spec.size() > 7 else 0
	card.override_range = range_value > 0
	card.card_range = range_value if first and range_value > 0 else (card.card_range if first else range_value)
	if first:
		card.rarity = CardEnums.Rarity.BASIC
		card.effect = ChapterOneEnemyClassCardEffect.new()
	else:
		card.effect = ChapterTwoEnemyCardEffect.new()
	card.effect.set("kind", spec[6])
	if card_id in [CardIds.ENEMY_CH1_PERILOUS_ASSAULT, CardIds.ENEMY_CH2_EVASIVE_STEP, CardIds.ENEMY_CH2_FORMATION_ADVANCE]:
		card.card_tags |= CardEnums.CardTag.MOVE
	if card_id == CardIds.ENEMY_CH1_CHARGE:
		card.card_tags |= CardEnums.CardTag.CHARGE
		# 流寇以点名目标决定朝向，使用固定距离的普通冲锋。
		var charge := ChargeCardEffect.new()
		charge.fixed_target_radius = 3
		charge.long_charge_damage_bonus = 0
		card.effect = charge
		card.attack_mode = CardEnums.AttackMode.MELEE
		card.card_range = 3
		card.card_text = card.description
		card.resolution_rules = "指定目标只决定朝向。按接触顺序结算，撞到角色或未摧毁的物件即停止。"
	return card


static func _get_artwork(card_id: StringName) -> Texture2D:
	var file: String = CHAPTER_ONE_ART.get(card_id, "sketches/%s.webp" % card_id)
	return load("res://assets/art/cards/" + file) as Texture2D
