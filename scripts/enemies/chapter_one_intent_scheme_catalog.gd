extends RefCounted
class_name ChapterOneIntentSchemeCatalog

## 第一章的个性化方案表；其他敌人继续使用自己的通用方案配置。
static func for_archetype(id: StringName) -> Array[EnemySchemeDefinition]:
	var s := EnemySchemeStep
	match id:
		&"bandit_blade":
			return [_make("blade_charge", "突进追杀", [s.create(CardIds.ENEMY_CH1_CHARGE), s.create(&"", 2, 2, 0)], ["charge_reach"]),
				_make("blade_pursuit", "贴身追斩", [s.create(CardIds.ENEMY_PURSUING_SLASH), s.create(&"", 2, 2, 0)], ["wounded_target"])]
		&"bandit_bow":
			return [_make("bow_retreat", "射击撤离", [s.create(&""), s.create(CardIds.ENEMY_RETREAT_SHOT)], ["near_threat"]),
				_make("bow_cover", "协同压制", [s.create(CardIds.ENEMY_COVERING_SHOT), s.create(&"")], ["ally_adjacent"])]
		&"hungry_fish":
			return [_make("fish_wet", "浸湿猎物", [s.create(CardIds.MONSTER_SEWAGE_SPIT), s.create(CardIds.ENEMY_HUNGRY_BITE, 2, 2, 0)], ["dry_target"]),
				_make("fish_pounce", "扑食", [s.create(CardIds.MONSTER_APPROACH_BITE), s.create(&"", 2, 2, 0)], ["pounce_same_target"])]
		&"harpoon_fish":
			return [_make("harpoon_hide", "攻后潜伏", [s.create(&""), s.create(CardIds.ENEMY_STILL_WATER_HIDE, 1)], ["hide_water"]),
				_make("harpoon_pursuit", "钩拽追击", [s.create(CardIds.ENEMY_HOOK_THRUST), s.create(&"", 2, 2, 0)], ["wounded_target"])]
		&"kraken":
			return [_make("kraken_area", "腕潮拍落", [s.create(CardIds.ENEMY_KRAKEN_AREA, 2, 2, -1, true), s.create(&"")]),
				_make("kraken_strangle", "绞杀追击", [s.create(CardIds.ENEMY_KRAKEN_STRANGLE), s.create(&"")])]
		&"drowned_hunter":
			return [_make("hunter_pull_followup", "牵引应变", [s.create(CardIds.ENEMY_HUNTER_PULL), s.create(&"", -2, 2)])]
		&"sunken_anchor":
			# 特定牌先出，后步不限类别但必须真实可支付；区域牌依然提前声明中心。
			return [_make("anchor_slam_followup", "轰落应变", [s.create(CardIds.ENEMY_ANCHOR_SLAM, 2, 3, -1, true), s.create(&"", -2, 1)])]
	return []

static func _make(id: StringName, label: String, steps: Array[EnemySchemeStep], rules: PackedStringArray = []) -> EnemySchemeDefinition:
	var result := EnemySchemeDefinition.new()
	result.scheme_id = id
	result.label = label
	result.steps = steps
	result.weight_rule_ids = rules
	return result

static func find(id: StringName) -> EnemySchemeDefinition:
	for archetype in [&"bandit_blade", &"bandit_bow", &"hungry_fish", &"harpoon_fish", &"kraken", &"drowned_hunter", &"sunken_anchor"]:
		for definition in for_archetype(archetype):
			if definition.scheme_id == id:
				return definition
	return null
