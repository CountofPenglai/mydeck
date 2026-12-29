extends ItemData
class_name EquipmentData

enum EquipCategory {
	ONE_HAND,
	TWO_HAND,
	OFF_HAND,
}

enum EquipSlot {
	WEAPON,
	ARMOR,
	ACCESSORY,
}

enum WeaponRangeType {
	MELEE,
	RANGED,
}

enum FaceSwitchMode {
	NONE,
	MANUAL,
	TRIGGERED,
}

enum PairedAttackMode {
	COMBINED,
	SELECT_ONE,
}

@export_group("Combat")
@export var base_damage: int = 1
@export_range(0, 12, 1) var attack_range: int = 1
@export var range_type: int = WeaponRangeType.MELEE
@export_enum("不限", "近战", "远程") var default_attack_mode: int = CardEnums.AttackMode.MELEE
@export_enum("力量:0", "敏捷:1", "智力:2", "固定:4") var damage_type: int = CardEnums.DamageType.STRENGTH
@export_enum("自动:-1", "物理:0", "法术:1", "水:2", "火:3", "土:4", "气:5") var damage_kind: int = -1
@export var damage_bonus: int = 0
@export var damage_reduction: int = 0

@export_group("Presentation")
@export_enum("自动:-1", "斩击:0", "打击:1", "突刺:2") var strike_motion: int = -1

@export_group("Use Rules")
@export_enum("武器", "防具", "饰品") var equip_slot: int = EquipSlot.WEAPON
@export_enum("单手", "双手", "副手") var equip_category: int = EquipCategory.ONE_HAND
@export var allowed_classes: PackedInt32Array = []
@export_enum("普通", "稀有", "史诗", "传说") var rarity: int = CardEnums.Rarity.COMMON

@export_group("Tags")
@export var subcategories: PackedStringArray = []

@export_group("Double Face")
@export var back_face: EquipmentData
@export_enum("无", "手动", "触发") var face_switch_mode: int = FaceSwitchMode.NONE
@export var druid_form_linked: bool = false

@export_group("Paired Equipment")
@export var paired_component: EquipmentData
@export_enum("双段", "二选一") var paired_attack_mode: int = PairedAttackMode.COMBINED

@export_group("Effects")
@export var passive_effects: Array[Resource] = []
@export var trigger_effects: Array[Resource] = []
@export var activated_effects: Array[Resource] = []

func has_tag(tag: String) -> bool:
	if tag.is_empty():
		return false
	if is_weapon():
		if tag == "单手":
			return equip_category == EquipCategory.ONE_HAND
		if tag == "双手":
			return equip_category == EquipCategory.TWO_HAND
	return subcategories.has(tag)


func get_display_tags() -> PackedStringArray:
	if not is_weapon():
		return subcategories.duplicate()
	var tags := PackedStringArray()
	tags.append("远程" if range_type == WeaponRangeType.RANGED else "近战")
	if equip_category == EquipCategory.ONE_HAND:
		tags.append("单手")
	elif equip_category == EquipCategory.TWO_HAND:
		tags.append("双手")
	for rule_tag in ["双持", "盾牌"]:
		if subcategories.has(rule_tag):
			tags.append(rule_tag)
	return tags


func is_available_to_class(card_class: int) -> bool:
	return allowed_classes.is_empty() or allowed_classes.has(card_class)


func can_equip_main_hand() -> bool:
	return is_weapon()


func can_equip_off_hand() -> bool:
	return is_weapon()


func is_weapon() -> bool:
	return equip_slot == EquipSlot.WEAPON


func is_armor() -> bool:
	return equip_slot == EquipSlot.ARMOR


func is_accessory() -> bool:
	return equip_slot == EquipSlot.ACCESSORY


func is_two_handed() -> bool:
	return equip_category == EquipCategory.TWO_HAND


func has_back_face() -> bool:
	return back_face != null


func is_druid_form_linked_weapon() -> bool:
	return is_weapon() and druid_form_linked and back_face != null


func get_face(face_index: int) -> EquipmentData:
	if face_index == 1 and back_face != null:
		return back_face

	return self


func can_switch_face() -> bool:
	return back_face != null and face_switch_mode != FaceSwitchMode.NONE


func get_active_components(face_index: int = 0) -> Array[EquipmentData]:
	var face := get_face(face_index)
	var result: Array[EquipmentData] = []
	if face == null:
		return result
	result.append(face)
	if face.paired_component != null:
		result.append(face.paired_component)
	return result


func has_secondary_damage_segment(face_index: int = 0) -> bool:
	var face := get_face(face_index)
	return face != null \
		and face.paired_attack_mode == PairedAttackMode.COMBINED \
		and face.paired_component != null \
		and face.paired_component.is_weapon() \
		and face.paired_component.base_damage > 0


func get_effect_entries(face_index: int = 0) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var seen: Dictionary = {}
	for component in get_active_components(face_index):
		for effect in component.passive_effects + component.trigger_effects + component.activated_effects:
			if not (effect is EquipmentEffect) or seen.has(effect.get_instance_id()):
				continue
			seen[effect.get_instance_id()] = true
			entries.append({"effect": effect, "component": component})
	return entries


func get_range_type_label() -> String:
	match range_type:
		WeaponRangeType.MELEE:
			return "近战"
		WeaponRangeType.RANGED:
			return "远程"
		_:
			return "未知"


func get_damage_type_label() -> String:
	return CardEnums.damage_type_label(damage_type)


func get_equip_slot_label() -> String:
	match equip_slot:
		EquipSlot.WEAPON:
			return "武器"
		EquipSlot.ARMOR:
			return "防具"
		EquipSlot.ACCESSORY:
			return "饰品"
		_:
			return "未知"


func get_equip_category_label() -> String:
	match equip_category:
		EquipCategory.ONE_HAND:
			return "单手"
		EquipCategory.TWO_HAND:
			return "双手"
		EquipCategory.OFF_HAND:
			return "副手"
		_:
			return "未知"


func get_rarity_label() -> String:
	return CardEnums.rarity_label(rarity)


func get_passive_effects(_context: Dictionary = {}) -> Array[Resource]:
	return passive_effects


func queue_trigger_effects(_context: Dictionary = {}) -> void:
	pass


func activate_effect(_context: Dictionary = {}) -> bool:
	return false


## 冒险保存原始资源路径和实例记录。面板与战斗都从原件生成独立视图，副手不受打磨影响。
func with_adventure_modifiers(modifiers: Dictionary) -> EquipmentData:
	if not is_weapon() or not modifiers.get("polished", false):
		return self
	var result := duplicate(false) as EquipmentData
	result.base_damage = base_damage + 1
	if back_face != null:
		result.back_face = back_face.duplicate(false) as EquipmentData
		result.back_face.base_damage = back_face.base_damage + 1
	return result
