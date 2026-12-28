extends Resource
class_name EnemyData

## 阶级与危险倍率结算后加到生命上限，不参与等级成长。
@export var unscaled_health_bonus := 0

# 敌人静态定义：属性、牌组规则与 AI 配置；当前血量、战术状态和声明版本放在 EnemyState。
@export_group("Display")
@export var enemy_name: String = "未命名敌人"
@export_enum("爪牙", "普通", "精英", "首领", "强怪") var enemy_rank: int = EnemyEnums.EnemyRank.NORMAL
@export var portrait: Texture2D
@export var battle_sprite: Texture2D

@export_group("Base Stats")
@export var base_max_health: int = 20
@export var innate_base_damage: int = 3
@export_enum("力量", "敏捷", "智力") var innate_damage_type: int = CardEnums.DamageType.STRENGTH
@export var base_strength: int = 0
@export var base_agility: int = 4
@export var base_intelligence: int = 0
@export_range(0, 12, 1) var base_attack_range: int = 1
## 0 表示采用该敌人阶级的基础晕抗。
@export_range(0, 99, 1) var stun_resistance := 0
@export var voluntary_step_limit := -1
@export var aquatic := false
@export var battle_token_radius: float = 24.0

@export_group("Weapons")
@export var weapon_equipment: EquipmentData
@export var reserve_weapon_equipment: EquipmentData

@export_group("Chapter Profile")
@export var archetype_id: StringName = &"training_enemy"
@export_range(1, 99, 1) var chapter: int = 1
@export var unit_tags: PackedStringArray = []
@export var permanent_distortion_fields: PackedStringArray = []
@export_enum("无", "战士", "游侠", "德鲁伊") var class_profile: int = CardEnums.CardClass.NEUTRAL
@export_multiline var trait_summary: String = ""

@export_group("Deck and Behavior")
@export var deck_rule: EnemyDeckRule
@export var unique_card_ids: PackedStringArray = []
@export var behavior: EnemyBehavior
@export var ai_profile: EnemyAIProfile

@export_group("招式与行动权限")
@export var moves: Array[EnemyMoveDefinition] = []
@export var move_weights: Dictionary = {}
@export var repeat_weights: Dictionary = {}
## 缺失表示没有权限，-1 为不限次。每场使用次数放在 EnemyState 中。
@export var action_limits: Dictionary = {}

@export_group("Intent Configuration (provisional tuning)")
# 标签决定偏好，行为池决定可枚举的行动；选项按稳定卡牌 key 配置，状态表按顺序匹配。
@export var intent_tags: PackedStringArray = []
@export var behavior_pool: PackedStringArray = []
@export var behavior_options: Dictionary = {}
@export var behavior_states: Array[Dictionary] = []
@export var intent_scheme_ids: PackedStringArray = []
@export_enum("melee", "ranged") var distance_style: String = "melee"
@export var distance_style_by_weapon: PackedStringArray = []
@export var intent_category_modifiers: Dictionary = {}

func get_rank_label() -> String:
	return EnemyEnums.rank_label(enemy_rank)


func get_behavior_label() -> String:
	if behavior == null:
		return "未配置"

	return behavior.get_display_name()
