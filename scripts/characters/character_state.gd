extends Resource
class_name CharacterState

@export var character_data: CharacterData
@export var current_health: int = -1
@export_range(1, 99, 1) var level: int = 1
@export var deck: Array[CardStack] = []
@export_group("Adventure Identity")
@export var adventure_character_id: String = ""
@export var next_instance_serial: int = 1
@export var travel_name := ""
@export var adventure_source_path: String = ""
@export var equipment_instance_ids: Dictionary = {}
@export var equipment_adventure_modifiers: Dictionary = {}
@export var card_adventure_modifiers: Dictionary = {}
@export_group("Equipment")
@export var weapon_equipment: EquipmentData
@export_range(0, 1, 1) var weapon_face: int = 0
@export var reserve_weapon_equipment: EquipmentData
@export_range(0, 1, 1) var reserve_weapon_face: int = 0
@export var armor_equipment: EquipmentData
@export var accessory_equipment_1: EquipmentData
@export var accessory_equipment_2: EquipmentData
@export_group("Legacy Equipment")
@export var main_hand_equipment: EquipmentData
@export var off_hand_equipment: EquipmentData
@export_range(0, 1, 1) var main_hand_face: int = 0
@export_range(0, 1, 1) var off_hand_face: int = 0
## 冒险中所有角色引用同一个队伍背包；战斗消耗品只读自己的两个栏位。
@export var inventory: Array[InventoryStack] = []
@export var inventory_capacity := 4
@export var consumable_slots: Array[ConsumableData] = [null, null]
@export var class_resources: Array[ResourcePoolState] = []
@export var ranger_element_inventory: Dictionary = {}
@export var extra_ap_bonus: int = 0
@export_group("Curses")
@export var curse_progress := 0
@export var blessing_progress := 0
## 已达标但尚未加点的层，按解锁先后记录 curse / blessing。
@export var pending_talent_routes := PackedStringArray()
@export var learned_talents := PackedStringArray()
@export var next_battle_ap_penalty := 0
@export var ritual_choices := 0
@export var curse_instances: Array[CurseInstance] = []
@export var distortion_progress: int = 0
@export var selected_distortion_fields: PackedStringArray = []
@export var claimed_distortion_milestones: PackedInt32Array = []
@export_range(0, 4, 1) var distortion_grace_count: int = 0
@export var persistent_max_health_modifier: int = 0
@export var adventure_damage_bonus: int = 0
@export_group("Attribute Bonuses")
@export var strength_bonus: int = 0
@export var agility_bonus: int = 0
@export var intelligence_bonus: int = 0
@export_group("Combat Bonuses")
@export var flat_damage_bonus: int = 0
@export var damage_reduction: int = 0
const UNARMED_BASE_DAMAGE := 1
const UNARMED_ATTACK_RANGE := 1
const MAX_HEALTH_PER_STRENGTH := 3
const HEALTH_GROWTH_PER_STRENGTH_LEVEL := 1

func ensure_initialized() -> void:
	if character_data == null:
		return

	_migrate_legacy_equipment()
	_normalize_curses()

	if current_health < 0:
		current_health = get_max_health()

	if _class_resources_need_reset():
		reset_class_resources()


## 角色 ID 标识签发者，装备转交后随原件保留，不消耗游戏随机序列。
func allocate_instance_id() -> String:
	var serial := next_instance_serial
	next_instance_serial += 1
	return "%s_owned_%d" % [adventure_character_id, serial]


func ensure_adventure_instance_ids(character_index: int = 0) -> void:
	if adventure_character_id.is_empty():
		adventure_character_id = "hero_%02d" % character_index
	for slot in CharacterEquipmentModel.VALID_SLOTS:
		if CharacterEquipmentModel.get_slot_equipment(self, slot) == null:
			equipment_instance_ids.erase(slot)
		elif str(equipment_instance_ids.get(slot, "")).is_empty():
			equipment_instance_ids[slot] = allocate_instance_id()
	for curse in curse_instances:
		if curse.instance_id.is_empty():
			curse.instance_id = allocate_instance_id()
	# 开局模板可以按数量配牌。每张持有牌独立保存，不能把编号写回模板。
	var cards: Array[CardStack] = []
	for stack in deck:
		if stack == null:
			continue
		if stack.count == 1 and not stack.stack_id.is_empty():
			cards.append(stack)
			continue
		for index in range(stack.count):
			var card := CardStack.new()
			card.card_data = stack.card_data
			card.stack_id = stack.stack_id if index == 0 and not stack.stack_id.is_empty() else allocate_instance_id()
			cards.append(card)
	deck = cards
	var items: Array[InventoryStack] = []
	for stack in inventory:
		if stack == null:
			continue
		var copies := stack.count if stack.item_data is EquipmentData else 1
		if copies == 1 and not stack.stack_id.is_empty():
			items.append(stack)
			continue
		for index in range(copies):
			var item := InventoryStack.new()
			item.item_data = stack.item_data
			item.count = 1 if stack.item_data is EquipmentData else stack.count
			item.stack_id = stack.stack_id if index == 0 and not stack.stack_id.is_empty() else allocate_instance_id()
			items.append(item)
	inventory.assign(items)


func remove_permanent_card(stack: CardStack) -> void:
	if stack == null or not deck.has(stack):
		return
	card_adventure_modifiers.erase(stack.stack_id)
	deck.erase(stack)


func reset_class_resources() -> void:
	class_resources.clear()

	if character_data == null:
		return

	for pool_data in character_data.get_resource_pool_definitions():
		var pool_state := ResourcePoolState.new()
		pool_state.setup(pool_data)
		class_resources.append(pool_state)


func get_class_resource(resource_name: String) -> ResourcePoolState:
	for pool_state in class_resources:
		if pool_state != null and pool_state.get_resource_name() == resource_name:
			return pool_state

	return null


func get_class_resource_value(resource_name: String) -> int:
	var pool_state := get_class_resource(resource_name)
	if pool_state == null:
		return 0

	return pool_state.current_value


func gain_class_resource(resource_name: String, amount: int) -> int:
	var pool_state := get_class_resource(resource_name)
	if pool_state == null:
		return 0

	return pool_state.gain(amount)


func consume_class_resource(resource_name: String, amount: int) -> bool:
	var pool_state := get_class_resource(resource_name)
	if pool_state == null:
		return false

	return pool_state.consume(amount)


func get_character_name() -> String:
	if character_data == null:
		return "未绑定角色"

	return character_data.character_name if travel_name.is_empty() else travel_name


func get_class_label() -> String:
	if character_data == null:
		return "-"

	return character_data.get_class_label()


func get_max_health() -> int:
	if character_data == null:
		return 0

	var level_growth := maxi(0, level - 1) * get_strength() * HEALTH_GROWTH_PER_STRENGTH_LEVEL
	return maxi(1, character_data.base_max_health + get_strength() * MAX_HEALTH_PER_STRENGTH + level_growth + persistent_max_health_modifier - 12 * count_active_reports("unrest") - 6 * count_active_reports("devotion"))


func get_attack() -> int:
	var profile := build_strike_profile_object()
	var total := profile.primary_base_damage + profile.primary_damage_bonus
	if profile.add_offhand:
		total += profile.offhand_base_damage + profile.offhand_damage_bonus
	return total


func get_strength() -> int:
	if character_data == null:
		return 0

	return character_data.base_strength + strength_bonus


func get_damage_bonus(context: Dictionary = {}) -> int:
	if context.get("resolved_damage_type") == CardEnums.DamageType.FIXED:
		return 0
	var bonus := _get_attribute_damage_bonus(context)
	# 武器打击主副手与直接伤害都从这里取值，避免只给技能加伤。
	bonus += BattleTalentRules.damage_bonus(context.get("unit") as BattleUnitState)
	bonus += DruidTwinTreesEffect.damage_bonus(context.get("unit") as BattleUnitState)
	bonus += flat_damage_bonus + adventure_damage_bonus + _get_equipment_damage_bonus()
	var unit = context.get("unit")
	if unit != null and unit.has_method("get_status_damage_bonus"):
		bonus += unit.get_status_damage_bonus(context)
	if unit != null and unit.has_method("get_zone_damage_bonus"):
		bonus += unit.get_zone_damage_bonus(context)
	if unit != null and unit.has_method("get_next_card_damage_bonus"):
		bonus += unit.get_next_card_damage_bonus(context)
	if unit != null and unit.has_method("get_equipment_effect_damage_bonus"):
		bonus += unit.get_equipment_effect_damage_bonus(context)

	return bonus


func get_equipment_instance_id(equipment: EquipmentData) -> String:
	if equipment == null:
		return ""
	if weapon_equipment != null and equipment in weapon_equipment.get_active_components(weapon_face):
		return str(equipment_instance_ids.get("weapon", ""))
	if equipment == armor_equipment:
		return str(equipment_instance_ids.get("armor", ""))
	if equipment == accessory_equipment_1:
		return str(equipment_instance_ids.get("accessory_1", ""))
	if equipment == accessory_equipment_2:
		return str(equipment_instance_ids.get("accessory_2", ""))
	return ""


## 仅在创建战斗副本时应用。每件同名武器独立复制，切换或换形时不再叠加。
func prepare_battle_weapons() -> void:
	weapon_equipment = _battle_weapon(str(equipment_instance_ids.get("weapon", "")), weapon_equipment)
	reserve_weapon_equipment = _battle_weapon(str(equipment_instance_ids.get("reserve_weapon", "")), reserve_weapon_equipment)
	for stack in inventory:
		if stack.item_data is EquipmentData and (stack.item_data as EquipmentData).is_weapon():
			var item := stack.item_data as EquipmentData
			stack.item_data = _battle_weapon(stack.stack_id, item)


func _battle_weapon(id: String, item: EquipmentData) -> EquipmentData:
	if item == null:
		return null
	var panel := item.with_adventure_modifiers(equipment_adventure_modifiers.get(id, {}))
	return item.duplicate(false) as EquipmentData if panel == item else panel


func get_agility() -> int:
	if character_data == null:
		return 0

	return character_data.base_agility + agility_bonus - 2 * count_active_reports("scale")


func get_intelligence() -> int:
	if character_data == null:
		return 0

	return character_data.base_intelligence + intelligence_bonus


func get_strength_damage_bonus() -> int:
	return CharacterAttributeRules.get_damage_bonus(get_strength())


func get_agility_damage_bonus() -> int:
	return CharacterAttributeRules.get_damage_bonus(get_agility())


func get_intelligence_damage_bonus() -> int:
	return CharacterAttributeRules.get_damage_bonus(get_intelligence())


func get_damage_reduction(context: Dictionary = {}) -> int:
	var result := damage_reduction + _get_equipment_damage_reduction()
	var unit = context.get("unit")
	if unit != null and unit.has_method("get_equipment_effect_damage_reduction"):
		result += unit.get_equipment_effect_damage_reduction(context)
	return maxi(0, result)


func get_battle_token_radius() -> float:
	if character_data == null:
		return 0.0

	return character_data.battle_token_radius


func get_attack_range(equipment_slot: String = "", face_index: int = -1) -> int:
	var equipment := get_equipment_for_attack_slot(_resolve_primary_attack_slot(equipment_slot), face_index)
	if equipment != null:
		return equipment.attack_range

	return UNARMED_ATTACK_RANGE


func has_equipment_subcategory(subcategory: String) -> bool:
	for equipment in get_equipped_items():
		if equipment != null and equipment.has_tag(subcategory):
			return true

	return false


func needs_weapon_choice(face_index: int = -1) -> bool:
	var weapon := get_weapon_face(_resolve_weapon_face_index(face_index))
	return weapon != null \
		and weapon.paired_component != null \
		and weapon.paired_attack_mode == EquipmentData.PairedAttackMode.SELECT_ONE


func get_attack_weapon_options(face_index: int = -1) -> Array:
	var options := []
	var resolved_face := _resolve_weapon_face_index(face_index)
	var primary_weapon := get_weapon_face(resolved_face)
	if primary_weapon != null:
		options.append(_make_equipment_option("weapon", primary_weapon, resolved_face))
		if primary_weapon.paired_component != null \
				and primary_weapon.paired_attack_mode == EquipmentData.PairedAttackMode.SELECT_ONE:
			options.append(_make_equipment_option("paired", primary_weapon.paired_component, 0))
	if options.is_empty():
		options.append({
			"slot": "unarmed",
			"label": "空手",
			"weapon": null,
			"equipment": null,
			"base_damage": UNARMED_BASE_DAMAGE,
			"range": UNARMED_ATTACK_RANGE,
			"range_type": EquipmentData.WeaponRangeType.MELEE,
		})

	return options


func build_strike_profile_object(equipment_slot: String = "", context: Dictionary = {}) -> StrikeProfile:
	var resolved_face := _resolve_weapon_face_index(int(context.get("weapon_face_override", -1)))
	var primary_slot := _resolve_primary_attack_slot(equipment_slot)
	var primary_equipment := get_equipment_for_attack_slot(primary_slot, resolved_face)
	var profile := StrikeProfile.new()
	profile.primary_slot = primary_slot
	profile.primary_base_damage = UNARMED_BASE_DAMAGE
	profile.primary_range = UNARMED_ATTACK_RANGE
	profile.primary_range_type = EquipmentData.WeaponRangeType.MELEE
	profile.primary_damage_type = primary_equipment.damage_type if primary_equipment != null else CardEnums.DamageType.STRENGTH
	var damage_context := context.duplicate()
	damage_context["resolved_damage_type"] = profile.primary_damage_type
	damage_context["equipment"] = primary_equipment
	profile.primary_damage_bonus = get_damage_bonus(damage_context)
	if primary_equipment != null:
		profile.primary_equipment = primary_equipment
		profile.primary_base_damage = primary_equipment.base_damage
		profile.primary_range = primary_equipment.attack_range
		profile.primary_range_type = primary_equipment.range_type

	var secondary := get_off_hand_equipment_for_face(resolved_face)
	if primary_slot != "paired" \
			and weapon_equipment != null \
			and weapon_equipment.has_secondary_damage_segment(resolved_face) \
			and secondary != null:
		profile.add_offhand = true
		profile.offhand_equipment = secondary
		profile.offhand_base_damage = secondary.base_damage
		profile.offhand_damage_type = secondary.damage_type
		var secondary_context := context.duplicate()
		secondary_context["resolved_damage_type"] = secondary.damage_type
		secondary_context["equipment"] = secondary
		profile.offhand_damage_bonus = get_damage_bonus(secondary_context)

	return profile


func get_equipment_for_attack_slot(slot: String, face_index: int = -1) -> EquipmentData:
	if slot == "paired":
		return get_off_hand_equipment_for_face(_resolve_weapon_face_index(face_index))
	if slot in ["weapon", "weapon_alt", "main", "off"]:
		return get_weapon_face(_resolve_weapon_face_index(face_index))

	return null


func get_active_main_hand_equipment() -> EquipmentData:
	return get_active_weapon_equipment()


func get_active_off_hand_equipment() -> EquipmentData:
	return get_off_hand_equipment_for_face(weapon_face)


func get_off_hand_equipment_for_face(face_index: int) -> EquipmentData:
	var weapon := get_weapon_face(face_index)
	return weapon.paired_component if weapon != null else null


func get_active_weapon_equipment() -> EquipmentData:
	return get_weapon_face(weapon_face)


func _resolve_weapon_face_index(face_index: int) -> int:
	return weapon_face if face_index < 0 else clampi(face_index, 0, 1)


func get_weapon_face(face_index: int) -> EquipmentData:
	if weapon_equipment == null:
		return null
	if face_index == 1 and weapon_equipment.back_face == null:
		return null

	return weapon_equipment.get_face(face_index)


func get_equipped_items() -> Array[EquipmentData]:
	var result: Array[EquipmentData] = []
	if weapon_equipment != null:
		result.append_array(weapon_equipment.get_active_components(weapon_face))
	if learned_talents.has("master_arms") and reserve_weapon_equipment != null:
		result.append_array(reserve_weapon_equipment.get_active_components(reserve_weapon_face))
	if armor_equipment != null:
		result.append(armor_equipment)
	if accessory_equipment_1 != null:
		result.append(accessory_equipment_1)
	if accessory_equipment_2 != null:
		result.append(accessory_equipment_2)

	return result


func get_max_ap(config = null) -> int:
	var base_ap := 4
	if config != null:
		base_ap = int(config.get("base_ap"))

	return base_ap + extra_ap_bonus


func get_deck_card_count() -> int:
	var total := 0
	for stack in deck:
		if stack != null:
			total += stack.count

	return total


func get_inventory_item_count() -> int:
	var total := 0
	for stack in inventory:
		if stack != null:
			total += stack.count

	return total


func equip_main_hand(equipment: EquipmentData) -> bool:
	return equip_weapon(equipment)


func equip_off_hand(equipment: EquipmentData) -> bool:
	return equip_armor(equipment)


func equip_weapon(equipment: EquipmentData) -> bool:
	if equipment == null:
		weapon_equipment = null
		weapon_face = 0
		return true
	if not equipment.is_weapon():
		return false

	weapon_equipment = equipment
	weapon_face = 0
	return true


func equip_armor(equipment: EquipmentData) -> bool:
	if equipment == null:
		armor_equipment = null
		return true
	if not equipment.is_armor():
		return false

	armor_equipment = equipment
	return true


func equip_accessory(equipment: EquipmentData, slot_index: int) -> bool:
	if equipment == null:
		if slot_index == 1:
			accessory_equipment_1 = null
		elif slot_index == 2:
			accessory_equipment_2 = null
		else:
			return false
		return true
	if not equipment.is_accessory():
		return false

	if slot_index == 1:
		accessory_equipment_1 = equipment
	elif slot_index == 2:
		accessory_equipment_2 = equipment
	else:
		return false

	return true


func switch_equipment_from_inventory(preferred_equipment: EquipmentData = null) -> Dictionary:
	return CharacterEquipmentModel.switch_equipment_from_inventory(self, preferred_equipment)


func switch_equipment_face(slot: String) -> bool:
	if (slot == "weapon" or slot == "main" or slot == "off") and weapon_equipment != null and weapon_equipment.can_switch_face():
		weapon_face = 1 - weapon_face
		return true
	return false


func get_main_hand_label() -> String:
	var equipment := get_active_weapon_equipment()
	if equipment == null:
		return "武器：无"

	return "武器：%s 基础伤害%d 范围%d %s" % [equipment.item_name, equipment.base_damage, equipment.attack_range, equipment.get_damage_type_label()]


func get_off_hand_label() -> String:
	var parts := PackedStringArray()
	parts.append("防具：%s" % (armor_equipment.item_name if armor_equipment != null else "无"))
	parts.append("饰品1：%s" % (accessory_equipment_1.item_name if accessory_equipment_1 != null else "无"))
	parts.append("饰品2：%s" % (accessory_equipment_2.item_name if accessory_equipment_2 != null else "无"))

	return " / ".join(parts)


func _make_equipment_option(slot: String, equipment: EquipmentData, face_index: int = 0) -> Dictionary:
	var slot_label := "远程模式" if equipment.range_type == EquipmentData.WeaponRangeType.RANGED else "近战模式"
	if face_index == 1:
		slot_label = "武器形态2"
	return {
		"slot": slot,
		"label": "%s：%s 基础伤害%d 范围%d %s" % [slot_label, equipment.item_name, equipment.base_damage, equipment.attack_range, equipment.get_damage_type_label()],
		"equipment": equipment,
		"base_damage": equipment.base_damage,
		"range": equipment.attack_range,
		"range_type": equipment.range_type,
		"damage_type": equipment.damage_type,
	}


func _resolve_primary_attack_slot(equipment_slot: String = "") -> String:
	if equipment_slot == "paired" and get_active_off_hand_equipment() != null:
		return "paired"
	if equipment_slot in ["weapon", "weapon_alt", "main", "off"]:
		return "weapon" if get_active_weapon_equipment() != null else "unarmed"
	if get_active_weapon_equipment() != null:
		return "weapon"

	return "unarmed"


func _get_attribute_damage_bonus(context: Dictionary = {}) -> int:
	var equipment: EquipmentData = null
	var equipment_value = context.get("equipment")
	if equipment_value is EquipmentData:
		equipment = equipment_value as EquipmentData
	var unit = context.get("unit")
	if unit != null and unit.has_method("get_strength") and unit.has_method("get_agility") and unit.has_method("get_intelligence"):
		match _resolve_damage_type(context, equipment):
			CardEnums.DamageType.AGILITY:
				return _attribute_to_damage_bonus(int(unit.get_agility()))
			CardEnums.DamageType.INTELLIGENCE:
				return _attribute_to_damage_bonus(int(unit.get_intelligence()))
			_:
				return _attribute_to_damage_bonus(int(unit.get_strength()))
	match _resolve_damage_type(context, equipment):
		CardEnums.DamageType.AGILITY:
			return get_agility_damage_bonus()
		CardEnums.DamageType.INTELLIGENCE:
			return get_intelligence_damage_bonus()
		_:
			return get_strength_damage_bonus()


func _resolve_damage_type(context: Dictionary = {}, equipment: EquipmentData = null) -> int:
	if context.has("resolved_damage_type"):
		return int(context.get("resolved_damage_type"))

	var card := _get_context_card(context)
	var card_damage_type := CardEnums.DamageType.WEAPON
	if card != null:
		card_damage_type = card.damage_type

	if card_damage_type == CardEnums.DamageType.WEAPON:
		if equipment != null:
			return equipment.damage_type
		return CardEnums.DamageType.STRENGTH

	return card_damage_type


func _attribute_to_damage_bonus(attribute_value: int) -> int:
	return CharacterAttributeRules.get_damage_bonus(attribute_value)


func _get_equipment_damage_bonus() -> int:
	var bonus := 0
	for equipment in get_equipped_items():
		if equipment != null:
			bonus += equipment.damage_bonus

	return bonus


func _get_equipment_damage_reduction() -> int:
	var reduction := 0
	for equipment in get_equipped_items():
		if equipment != null:
			reduction += equipment.damage_reduction

	return reduction


func _migrate_legacy_equipment() -> void:
	if weapon_equipment == null and main_hand_equipment != null:
		weapon_equipment = main_hand_equipment
		weapon_face = main_hand_face
	if armor_equipment == null and off_hand_equipment != null and off_hand_equipment.is_armor():
		armor_equipment = off_hand_equipment
	elif off_hand_equipment != null and off_hand_equipment != weapon_equipment:
		CharacterEquipmentModel.add_inventory_item(self, off_hand_equipment)

	main_hand_equipment = null
	off_hand_equipment = null
	main_hand_face = 0
	off_hand_face = 0


func _get_context_card(context: Dictionary = {}) -> CardData:
	var card = context.get("card")
	if card is CardData:
		return card as CardData

	var source = context.get("source")
	if source is CardData:
		return source as CardData

	return null


func _class_resources_need_reset() -> bool:
	if character_data == null:
		return false

	var definitions := character_data.get_resource_pool_definitions()
	if class_resources.size() != definitions.size():
		return true

	for definition in definitions:
		if definition == null:
			continue
		if get_class_resource(definition.pool_name) == null:
			return true

	return false


func get_curse(curse_id: String) -> CurseInstance:
	for curse in curse_instances:
		if curse != null and curse.get_curse_id() == curse_id:
			return curse
	return null


func acquire_curse(definition: CurseDefinition) -> CurseInstance:
	if definition == null or not definition.is_valid_definition():
		return null
	var instance := CurseInstance.new()
	if not adventure_character_id.is_empty():
		instance.instance_id = allocate_instance_id()
	instance.definition = definition
	curse_instances.append(instance)
	return instance


func count_active_reports(id: String) -> int:
	var count := 0
	for curse in curse_instances:
		if curse.is_active_in_curse_zone() and curse.get_curse_id() == id:
			count += 1
	return count


func get_active_curses() -> Array[CurseInstance]:
	var result: Array[CurseInstance] = []
	for curse in curse_instances:
		if curse != null and curse.is_active_in_curse_zone():
			result.append(curse)
	return result


func create_industry_cards() -> Array[CardData]:
	var result: Array[CardData] = []
	for curse in curse_instances:
		if curse == null or curse.state != CurseInstance.State.INDUSTRY or curse.definition == null:
			continue
		var template := curse.definition.industry_card
		if template == null:
			continue
		var card := template.duplicate(true) as CardData
		if card == null:
			continue
		card.bound_curse_instance = curse
		result.append(card)
	return result


func get_next_distortion_threshold() -> int:
	var milestone_index := get_next_unclaimed_distortion_milestone()
	if milestone_index < 0:
		return int(DistortionCatalog.MILESTONES[DistortionCatalog.MILESTONES.size() - 1]) + 3
	return get_effective_distortion_threshold(milestone_index)


func get_next_unclaimed_distortion_milestone() -> int:
	for milestone_index in range(DistortionCatalog.MILESTONES.size()):
		if not claimed_distortion_milestones.has(milestone_index):
			return milestone_index
	return -1


func get_effective_distortion_threshold(milestone_index: int) -> int:
	if milestone_index < 0 or milestone_index >= DistortionCatalog.MILESTONES.size():
		return -1
	var threshold := int(DistortionCatalog.MILESTONES[milestone_index])
	if milestone_index != get_next_unclaimed_distortion_milestone():
		return threshold
	var counterfeit := get_curse("counterfeit")
	if counterfeit != null and counterfeit.state == CurseInstance.State.REPORT and not counterfeit.sealed:
		threshold += counterfeit.depth
	return threshold


func get_pending_distortion_milestone() -> int:
	var milestone_index := get_next_unclaimed_distortion_milestone()
	if milestone_index < 0:
		return -1
	return milestone_index if distortion_progress >= get_effective_distortion_threshold(milestone_index) else -1


func has_pending_distortion_reward() -> bool:
	return get_pending_distortion_milestone() >= 0


func apply_distortion_reward(reward_id: String) -> bool:
	var milestone_index := get_pending_distortion_milestone()
	if milestone_index < 0:
		return false
	if reward_id == DistortionCatalog.GRACE_ID:
		if distortion_grace_count >= DistortionCatalog.MILESTONES.size():
			return false
		var previous_max_health := get_max_health()
		strength_bonus += 1
		agility_bonus += 1
		intelligence_bonus += 1
		distortion_grace_count += 1
		current_health += maxi(0, get_max_health() - previous_max_health)
	else:
		var available_for_tier := (
			milestone_index < 2 and reward_id in DistortionCatalog.LOW_FIELDS
		) or (
			milestone_index >= 2 and reward_id in DistortionCatalog.HIGH_FIELDS
		)
		if selected_distortion_fields.has(reward_id) or not available_for_tier:
			return false
		selected_distortion_fields.append(reward_id)
	claimed_distortion_milestones.append(milestone_index)
	_normalize_distortion_state()
	return true


func find_curse_instance(id: String) -> CurseInstance:
	for curse in curse_instances:
		if curse.instance_id == id:
			return curse
	return null


func end_map_reports() -> void:
	for curse in curse_instances:
		curse.report_active = false


## 只扣达标一侧的本层费用。多张业在战后一起提交时，逐层扣除，余量归下一层。
func gain_talent_progress(route: String, amount := 1) -> void:
	if amount <= 0:
		return
	if route not in ["curse", "blessing"]:
		push_error("未知天赋路线 " + route)
		return
	var points := (curse_progress if route == "curse" else blessing_progress) + amount
	var cost := TalentCatalog.next_cost(self)
	while cost > 0 and points >= cost:
		points -= cost
		pending_talent_routes.append(route)
		cost = TalentCatalog.next_cost(self)
	if route == "curse":
		curse_progress = points
	else:
		blessing_progress = points


## 只提交已持有原牌的单向变化。复制品、其他角色的牌及上一张地图的报不会被重新启用。
func commit_curse_state_to(target: CharacterState) -> int:
	if target == null:
		return -1
	var used: Array[CurseInstance] = []
	var seen := {}
	for curse in curse_instances:
		var original := target.find_curse_instance(curse.instance_id)
		if original == null or seen.has(curse.instance_id) or original.get_curse_id() != curse.get_curse_id():
			return -1
		seen[curse.instance_id] = true
		if original.state == curse.state:
			continue
		if original.state != CurseInstance.State.INDUSTRY or curse.state != CurseInstance.State.REPORT:
			return -1
		used.append(curse)
	if seen.size() != target.curse_instances.size():
		return -1
	for curse in used:
		var original := target.find_curse_instance(curse.instance_id)
		original.transform_to_report()
		original.report_active = true
		original.persistent_data = curse.persistent_data.duplicate(true)
	target.gain_talent_progress("curse", used.size())
	return used.size()


func _normalize_curses() -> void:
	# 同名份数不合并，缺失的冒险 ID 统一在签发步骤补齐。
	curse_instances.assign(curse_instances.filter(func(curse): return curse != null and curse.definition != null))
	_normalize_distortion_state()


func _normalize_distortion_state() -> void:
	var normalized_fields := PackedStringArray()
	for field_id in selected_distortion_fields:
		if (field_id in DistortionCatalog.LOW_FIELDS or field_id in DistortionCatalog.HIGH_FIELDS) \
			and not normalized_fields.has(field_id):
			normalized_fields.append(field_id)
	selected_distortion_fields = normalized_fields
	var normalized_milestones := PackedInt32Array()
	for milestone_index in claimed_distortion_milestones:
		if milestone_index >= 0 and milestone_index < DistortionCatalog.MILESTONES.size() \
			and not normalized_milestones.has(milestone_index):
			normalized_milestones.append(milestone_index)
	normalized_milestones.sort()
	claimed_distortion_milestones = normalized_milestones
	distortion_grace_count = clampi(distortion_grace_count, 0, DistortionCatalog.MILESTONES.size())
