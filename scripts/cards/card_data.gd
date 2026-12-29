extends Resource
class_name CardData

# 卡牌资源及规则查询入口；意图使用稳定种类标识引用卡牌，不以展示名称决定身份。
const MUTATION_FIELD_LABELS: Dictionary = {
	"lashing": "鞭笞",
	"empty_eye": "空目",
	"appendage": "附肢",
	"bloodseeking": "觅血",
	"mud_lung": "泥肺",
	"beast_heart": "兽心",
	"rock_scale": "岩鳞",
	"scorch_throat": "灼喉",
	"night_veil": "披夜",
	"enlightenment": "启明",
	"irradiation": "辐照",
	"stampede": "奔踏",
}

@export_group("Display")
@export var card_name: String = "未命名卡牌"
@export_multiline var description: String = ""
@export_multiline var card_text: String = ""
@export_multiline var resolution_rules: String = ""
@export var artwork: Texture2D

@export_group("Gameplay")
# 同种副本共享此标识，改名不改变身份；实际消耗仍针对运行时选中的实体牌。
@export var card_id: StringName
@export_enum("普通", "稀有", "史诗", "传说", "基础") var rarity: int = CardEnums.Rarity.COMMON
@export var reward_eligible: bool = true
@export_enum("中立", "战士", "法师", "游侠", "德鲁伊", "术士") var card_class: int = CardEnums.CardClass.NEUTRAL
@export var allowed_classes: PackedInt32Array = []
@export_enum("攻击", "技能", "附魔", "诅咒") var card_type: int = CardEnums.CardType.SKILL
@export_flags("Physical", "Magical", "移动", "转移", "冲锋") var card_tags: int = 0
@export_flags("Fire", "Water", "Earth", "Air") var element_tags: int = 0
@export_enum("力量", "敏捷", "智力", "武器", "固定") var damage_type: int = CardEnums.DamageType.STRENGTH
@export_enum("自动:-1", "物理:0", "法术:1", "水:2", "火:3", "土:4", "气:5") var damage_kind: int = -1
@export_enum("自动:-1", "物理:0", "法术:1", "水:2", "火:3", "土:4", "气:5") var inverted_damage_kind: int = -1
@export_enum("无需目标", "单体", "多目标", "指定范围", "自身", "全体") var target_type: int = CardEnums.TargetType.NONE
@export_range(0, 99, 1) var ap_cost: int = 2
@export_enum("标准", "附赠") var play_timing: int = CardEnums.PlayTiming.NORMAL
@export_range(-12, 12, 1) var range_modifier: int = 0
@export var override_range: bool = false
@export_range(0, 12, 1) var card_range: int = 2
@export var can_target_battle_objects: bool = false
@export var effect: CardEffect
@export_enum("不限", "近战", "远程", "投掷") var attack_mode: int = CardEnums.AttackMode.UNRESTRICTED

@export_group("Mutation")
@export var mutation_fields: PackedStringArray = []

var bound_curse_instance: CurseInstance

@export_group("Special Play")
@export var has_momentum: bool = false
@export var momentum_conditions: Array[Resource] = []
@export var has_combo: bool = false
@export var combo_conditions: Array[Resource] = []

@export_group("Druid")
@export var is_druid_dual_card: bool = false
@export var allow_upright_play: bool = true
@export var allow_inverted_play: bool = true
@export_flags("移动:4", "转移:8", "冲锋:16") var inverted_movement_tags: int = 0
@export var inverted_name: String = ""
@export_multiline var inverted_description: String = ""
@export_multiline var inverted_card_text: String = ""
@export_multiline var inverted_resolution_rules: String = ""
@export_range(0, 99, 1) var inverted_ap_cost: int = 2
@export_enum("无需目标", "单体", "多目标", "指定范围", "自身", "全体") var inverted_target_type: int = CardEnums.TargetType.NONE
@export var inverted_override_range: bool = false
@export_range(0, 12, 1) var inverted_card_range: int = 2
@export_range(-12, 12, 1) var inverted_range_modifier: int = 0
@export_range(0, 99, 1) var resonance_cost: int = 0
@export_range(0, 99, 1) var inverted_resonance_cost: int = 0
@export var delayed_resonance := false
enum Guidance { NONE, DAWN, MOON }
@export_enum("无", "晨光指引", "月影化形") var upright_guidance := 0
@export_enum("无", "晨光指引", "月影化形") var inverted_guidance := 0
@export var is_choice_one_card: bool = false
@export var upright_play_ignores_form: bool = false
@export var upright_is_transformation: bool = false
@export var inverted_is_transformation: bool = false


func guidance(context: Dictionary = {}) -> int:
	return inverted_guidance if _is_inverted_context(context) else upright_guidance


func has_guidance(kind: int) -> bool:
	return kind != Guidance.NONE and (upright_guidance == kind or inverted_guidance == kind)


func is_transformation_for_context(context: Dictionary = {}) -> bool:
	return guidance(context) != Guidance.NONE or (inverted_is_transformation if _is_inverted_context(context) else upright_is_transformation)


func get_printed_elements() -> Array[int]:
	var result: Array[int] = []
	if (element_tags & CardEnums.ElementTag.FIRE) != 0:
		result.append(BattleSurfaceState.Element.FIRE)
	if (element_tags & CardEnums.ElementTag.WATER) != 0:
		result.append(BattleSurfaceState.Element.WATER)
	if (element_tags & CardEnums.ElementTag.EARTH) != 0:
		result.append(BattleSurfaceState.Element.EARTH)
	if (element_tags & CardEnums.ElementTag.AIR) != 0:
		result.append(BattleSurfaceState.Element.AIR)
	return result

func can_play(context: Dictionary = {}) -> bool:
	var user := context.get("user") as BattleUnitState
	if is_movement_blocked_for(user, context):
		return false
	if user != null and AttackComponentRules.requires_usable_component(self) and not AttackComponentRules.resolve(user, self, context).ok:
		return false
	if effect == null:
		return true

	return effect.can_play(context)


func can_pay_play_cost(context: Dictionary = {}) -> bool:
	if context.get("pay_resonance", false) and is_druid_dual_card and not DruidResonance.affordable(context.get("user"), self, context):
		return false
	return effect == null or effect.can_pay_play_cost(context)


func pay_play_cost(context: Dictionary = {}) -> bool:
	return effect == null or effect.pay_play_cost(context)


func get_movement_kind(context: Dictionary = {}) -> StringName:
	var tags := get_card_tags(context)
	if tags & CardEnums.CardTag.CHARGE:
		return &"charge"
	if tags & CardEnums.CardTag.TRANSFER:
		return &"transfer"
	if tags & CardEnums.CardTag.MOVE:
		return &"path"
	return &""


func get_valid_targets(context: Dictionary = {}) -> Array:
	if effect == null:
		return []

	return effect.get_valid_targets(context)


func get_target_type_for_mode(play_mode: int = CardEnums.CardPlayMode.NORMAL, context: Dictionary = {}) -> int:
	if _is_inverted_context(context):
		return inverted_target_type
	if effect == null:
		return target_type

	return effect.get_target_type_for_mode(context, play_mode, target_type)


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	if effect != null:
		return effect.is_unit_target_allowed(context, target)
	var user: BattleUnitState = context.get("user") as BattleUnitState
	return user != null and target != null and target.faction != user.faction


func is_object_target_allowed(context: Dictionary = {}, target: BattleObjectState = null) -> bool:
	return can_target_objects() and target != null and target.can_be_damaged() \
		and effect != null and effect.is_object_target_allowed(context, target)


func can_target_objects() -> bool:
	return can_target_battle_objects \
		or (card_type == CardEnums.CardType.ATTACK and effect != null and effect.uses_strike)


func are_targets_valid(context: Dictionary = {}, targets: Array = [], write_log: bool = true) -> bool:
	if effect == null:
		return true

	return effect.are_targets_valid(context, targets, write_log)


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	return effect.get_target_declaration(context, targets) if effect != null else []


func play(context: Dictionary = {}, targets: Array = []) -> void:
	if effect == null:
		return
	var controller := context.get("controller") as BattleController
	if controller != null:
		controller.resolution_runner.timing.configure_card(effect, context, targets)

	var unit_targets: Array = []
	for target in targets:
		if target is BattleObjectState:
			effect.play_on_object(context, target as BattleObjectState)
		else:
			unit_targets.append(target)
	if not unit_targets.is_empty() or targets.is_empty():
		effect.play(context, unit_targets)


func requires_weapon_choice(context: Dictionary = {}) -> bool:
	if attack_mode != CardEnums.AttackMode.UNRESTRICTED:
		return false
	if effect == null:
		return false

	return effect.requires_weapon_choice(context)


func requires_inventory_weapon_choice(context: Dictionary = {}) -> bool:
	return effect != null and effect.requires_inventory_weapon_choice(context)


func get_inventory_weapon_choices(context: Dictionary = {}) -> Array[EquipmentData]:
	return effect.get_inventory_weapon_choices(context) if effect != null else []


func get_inventory_weapon_choice_prompt(context: Dictionary = {}) -> String:
	return effect.get_inventory_weapon_choice_prompt(context) if effect != null else "选择要切换的武器"


func requires_draw_pile_choice(context: Dictionary = {}) -> bool:
	if effect == null:
		return false

	return effect.requires_draw_pile_choice(context)


func requires_ordered_discard_choice(context: Dictionary = {}) -> bool:
	if effect == null:
		return false

	return effect.requires_ordered_discard_choice(context)


func requires_curse_choice(context: Dictionary = {}) -> bool:
	return effect != null and effect.requires_curse_choice(context)


func get_curse_choice_options(context: Dictionary = {}) -> Array[CurseInstance]:
	return effect.get_curse_choice_options(context) if effect != null else []


func get_curse_choice_prompt(context: Dictionary = {}) -> String:
	return effect.get_curse_choice_prompt(context) if effect != null else "选择一张诅咒"


func requires_ranger_recipe_choice(context: Dictionary = {}) -> bool:
	if effect == null:
		return false
	return effect.requires_ranger_recipe_choice(context)


func requires_card_choice(context: Dictionary = {}) -> bool:
	return effect != null and effect.requires_card_choice(context)


func get_card_choice_options(context: Dictionary = {}) -> Array[Dictionary]:
	return effect.get_card_choice_options(context) if effect != null else []


func get_card_choice_prompt(context: Dictionary = {}) -> String:
	return effect.get_card_choice_prompt(context) if effect != null else "选择卡牌效果"


func requires_preplay_configuration(context: Dictionary = {}) -> bool:
	if effect != null and effect.requires_preplay_configuration(context):
		return true
	return is_druid_dual_card and DruidResonance.affordable(context.get("user"), self, context)


func get_preplay_configuration(context: Dictionary = {}) -> Dictionary:
	var spec := effect.get_preplay_configuration(context) if effect != null else {}
	var u := context.get("user") as BattleUnitState
	if u != null and is_druid_dual_card:
		spec = spec.duplicate()
		spec["resonance_cost"] = u.get_card_resonance_cost(self, context)
		if not spec.has("title"):
			spec["title"] = get_display_name_for_context(context) + " · 选择是否强化"
	return spec


func requires_posttarget_configuration(context: Dictionary = {}, targets: Array = []) -> bool:
	return effect != null and effect.requires_posttarget_configuration(context, targets)


func get_posttarget_configuration(context: Dictionary = {}, targets: Array = []) -> Dictionary:
	return effect.get_posttarget_configuration(context, targets) if effect != null else {}


func requires_preplay_cell(context: Dictionary = {}) -> bool:
	return effect != null and effect.requires_preplay_cell(context)


func requires_enemy_intent_choice(context: Dictionary = {}) -> bool:
	return effect != null and effect.requires_enemy_intent_choice(context)


func get_enemy_intent_choice_options(context: Dictionary = {}) -> Array[Dictionary]:
	return effect.get_enemy_intent_choice_options(context) if effect != null else []


func get_enemy_intent_choice_prompt(context: Dictionary = {}) -> String:
	return effect.get_enemy_intent_choice_prompt(context) if effect != null else "选择一个敌人意图"


func get_ranger_recipe_options(context: Dictionary = {}) -> Array[Dictionary]:
	if effect == null:
		return []
	return effect.get_ranger_recipe_options(context)


func can_activate_from_discard(context: Dictionary = {}) -> bool:
	return effect != null and effect.can_activate_from_discard(context)


func get_discard_action_label(context: Dictionary = {}) -> String:
	return effect.get_discard_action_label(context) if effect != null else ""


func activate_from_discard(context: Dictionary = {}) -> bool:
	return effect != null and effect.activate_from_discard(context)


func get_ordered_discard_choice_cards(context: Dictionary = {}) -> Array[CardData]:
	if effect == null:
		return []

	return effect.get_ordered_discard_choice_cards(context)


func get_ordered_discard_choice_max_count(context: Dictionary = {}) -> int:
	if effect == null:
		return 0

	return effect.get_ordered_discard_choice_max_count(context)


func get_ordered_discard_choice_min_count(context: Dictionary = {}) -> int:
	if effect == null:
		return 0

	return effect.get_ordered_discard_choice_min_count(context)


func get_ordered_discard_choice_prompt(context: Dictionary = {}) -> String:
	if effect == null:
		return "选择弃牌堆牌"

	return effect.get_ordered_discard_choice_prompt(context)


func can_activate_from_exile(context: Dictionary = {}) -> bool:
	if effect == null:
		return false

	return effect.can_activate_from_exile(context)


func get_exile_action_label(context: Dictionary = {}) -> String:
	if effect == null:
		return ""

	return effect.get_exile_action_label(context)


func activate_from_exile(context: Dictionary = {}) -> void:
	if effect == null:
		return

	effect.activate_from_exile(context)


func can_activate_from_enchant(context: Dictionary = {}) -> bool:
	if effect == null:
		return false

	return effect.can_activate_from_enchant(context)


func get_enchant_action_label(context: Dictionary = {}) -> String:
	if effect == null:
		return ""

	return effect.get_enchant_action_label(context)


func activate_from_enchant(context: Dictionary = {}) -> void:
	if effect == null:
		return

	effect.activate_from_enchant(context)


func is_attack_card() -> bool:
	return card_type == CardEnums.CardType.ATTACK


func is_curse_card() -> bool:
	return card_type == CardEnums.CardType.CURSE


func can_appear_in_rewards() -> bool:
	return reward_eligible and rarity != CardEnums.Rarity.BASIC and not is_curse_card()


func has_mutation_fields() -> bool:
	return not mutation_fields.is_empty()


func get_mutation_field_label(field_id: String) -> String:
	return str(MUTATION_FIELD_LABELS.get(field_id, field_id))


func get_mutation_label() -> String:
	if mutation_fields.is_empty():
		return ""
	var labels := PackedStringArray()
	for field_id in mutation_fields:
		labels.append(get_mutation_field_label(field_id))
	return "畸变~%s" % "、".join(labels)


func get_card_tags(context: Dictionary = {}) -> int:
	if is_druid_dual_card and _is_inverted_context(context):
		return (card_tags & ~CardEnums.MOVEMENT_TAGS) | inverted_movement_tags
	return card_tags


func has_card_tag(tag: int, context: Dictionary = {}) -> bool:
	return (get_card_tags(context) & tag) != 0


## 定身限制打出整张带移动标签的当前牌面，包括零步落点和余势。
func is_movement_blocked_for(user: BattleUnitState, context: Dictionary = {}) -> bool:
	return user != null and has_card_tag(CardEnums.MOVEMENT_TAGS, context.merged({"user": user})) and not user.can_start_voluntary_movement()


func is_physical_attack() -> bool:
	return is_attack_card() and has_card_tag(CardEnums.CardTag.PHYSICAL)


func is_magical_attack() -> bool:
	return is_attack_card() and has_card_tag(CardEnums.CardTag.MAGICAL)


func supports_play_mode(play_mode: int) -> bool:
	match play_mode:
		CardEnums.CardPlayMode.NORMAL:
			return true
		CardEnums.CardPlayMode.MOMENTUM:
			return has_momentum
		CardEnums.CardPlayMode.COMBO:
			return has_combo
		_:
			return false


func can_pay_special_conditions(context: Dictionary = {}, play_mode: int = CardEnums.CardPlayMode.NORMAL) -> bool:
	for condition in get_special_conditions(play_mode):
		if condition != null and not condition.can_pay(context):
			return false

	return true


func pay_special_conditions(context: Dictionary = {}, play_mode: int = CardEnums.CardPlayMode.NORMAL) -> bool:
	for condition in get_special_conditions(play_mode):
		if condition != null and not condition.pay(context):
			return false

	return true


func get_special_conditions(play_mode: int) -> Array[CardPlayCondition]:
	var source: Array[Resource] = []
	match play_mode:
		CardEnums.CardPlayMode.MOMENTUM:
			source = momentum_conditions
		CardEnums.CardPlayMode.COMBO:
			source = combo_conditions

	var result: Array[CardPlayCondition] = []
	for condition in source:
		if condition is CardPlayCondition:
			result.append(condition)

	return result


func get_special_condition_text(play_mode: int) -> String:
	var parts := PackedStringArray()
	for condition in get_special_conditions(play_mode):
		if condition != null:
			parts.append(condition.get_description())

	if parts.is_empty():
		return "无条件"

	return "，".join(parts)


func get_rarity_label() -> String:
	return CardEnums.rarity_label(rarity)


func get_class_label() -> String:
	if not allowed_classes.is_empty():
		var labels := PackedStringArray()
		for allowed_class in allowed_classes:
			labels.append(CardEnums.class_label(allowed_class))
		return "/".join(labels)
	return CardEnums.class_label(card_class)


func is_available_to_class(character_class: int) -> bool:
	if not allowed_classes.is_empty():
		return allowed_classes.has(character_class)
	return card_class == CardEnums.CardClass.NEUTRAL or card_class == character_class


func get_card_type_label() -> String:
	return CardEnums.card_type_label(card_type)


func get_damage_type_label() -> String:
	return CardEnums.damage_type_label(damage_type)


func get_target_label() -> String:
	return CardEnums.target_label(target_type)


func get_action_label() -> String:
	return CardEnums.action_label(target_type)


func get_play_timing_label() -> String:
	return CardEnums.play_timing_label(play_timing)


func resolve_equipment_slot(context: Dictionary = {}) -> String:
	var user := context.get("user") as BattleUnitState
	if user != null and (AttackComponentRules.requires_usable_component(self) or (effect != null and effect.uses_weapon_target_geometry(context))):
		var resolved := AttackComponentRules.resolve(user, self, context)
		return resolved.slot if resolved.ok else "__invalid_component"
	var equipment_slot := str(context.get("equipment_slot", ""))
	if effect == null:
		return equipment_slot
	var resolved_context := context.duplicate()
	resolved_context["equipment_slot"] = equipment_slot
	var fixed_slot := effect.get_fixed_equipment_slot(resolved_context)
	return fixed_slot if not fixed_slot.is_empty() else equipment_slot


func get_effective_range(user = null, equipment_slot: String = "", context: Dictionary = {}) -> int:
	var range_context := context.merged({"user": user, "equipment_slot": equipment_slot}, true)
	equipment_slot = resolve_equipment_slot(range_context)
	var orientation := _resolve_druid_orientation(user, range_context)
	var result := 0
	if orientation == CardEnums.DruidOrientation.INVERTED:
		if inverted_override_range:
			result = inverted_card_range
		else:
			var inverted_base_range := 0
			if user != null and user.has_method("get_attack_range"):
				inverted_base_range = user.get_attack_range(equipment_slot)
			result = maxi(0, inverted_base_range + inverted_range_modifier)
	elif override_range:
		result = card_range
	else:
		var base_range := 0
		if user != null and user.has_method("get_attack_range"):
			base_range = user.get_attack_range(equipment_slot)
		result = maxi(0, base_range + range_modifier)

	return effect.effective_range_for_context(user, equipment_slot, result, range_context) if effect != null else result


func get_ap_cost_for_context(context: Dictionary = {}) -> int:
	if _is_inverted_context(context):
		return inverted_ap_cost

	return ap_cost


func get_display_name_for_context(context: Dictionary = {}) -> String:
	if _is_inverted_context(context) and not inverted_name.is_empty():
		return inverted_name

	return card_name


func get_description_for_context(context: Dictionary = {}) -> String:
	var user := context.get("user") as BattleUnitState
	var body := _face_description(context)
	if user != null and user.battle_controller != null and user.hand.has(self):
		body = BattleDamagePreview.hand_text(context.merged({"controller": user.battle_controller, "card": self}, true), body)
	if user != null and user.should_exile_card_after_play(self) and not body.contains("【临时】"):
		return "【临时】" + body
	return body


func _face_description(context: Dictionary) -> String:
	if _is_inverted_context(context):
		if not inverted_card_text.strip_edges().is_empty():
			return inverted_card_text
		if not inverted_description.is_empty():
			return inverted_description
	if not card_text.strip_edges().is_empty():
		return card_text

	return description


func get_resolution_rules_for_context(context: Dictionary = {}) -> String:
	var rules := resolution_rules
	if _is_inverted_context(context) and not inverted_resolution_rules.strip_edges().is_empty():
		rules = inverted_resolution_rules
	var owner := context.get("user") as BattleUnitState
	if card_id == CardIds.DRUID_TWIN_TREES and owner != null and owner.enchant_zone.has(self) and not _is_inverted_context(context):
		rules += "\n当前 X = %d。" % owner.get_card_runtime_state(self, false).growth
	var kind := guidance(context)
	if kind != Guidance.NONE:
		var user := context.get("user") as BattleUnitState
		rules += "\n晨光指引与月影化形%s各可成功检索1次。换形不受次数限制。" % DruidGuidance.search_period_label(user)
		if user != null and DruidGuidance.search_cost(user, kind) > 0:
			rules += "免费次数已用完，可支付2点法力检索。"
		elif user != null and not DruidGuidance.can_retrieve(user, kind):
			rules += "本牌面的检索次数已用完。"
	return rules


func get_druid_orientation_label(context: Dictionary = {}) -> String:
	return CardEnums.druid_orientation_label(_resolve_druid_orientation(context.get("user"), context))


func _is_inverted_context(context: Dictionary = {}) -> bool:
	return _resolve_druid_orientation(context.get("user"), context) == CardEnums.DruidOrientation.INVERTED


func _resolve_druid_orientation(user = null, context: Dictionary = {}) -> int:
	if context.has("druid_orientation"):
		return int(context.get("druid_orientation"))
	if is_druid_dual_card and user != null and user.has_method("get_druid_card_orientation"):
		return int(user.get_druid_card_orientation(self))

	return CardEnums.DruidOrientation.UPRIGHT
