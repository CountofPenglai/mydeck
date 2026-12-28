extends RefCounted
class_name CardRegistry

# 只对外返回副本。缓存模板不暴露给玩法，ID 与对象实体的职责保持分离。
static var _templates: Dictionary = {}

static func get_card(card_id: StringName) -> CardData:
	var template := _template(card_id)
	if template == null:
		return null
	var result := _copy_value(template, {}) as CardData
	result.bound_curse_instance = null
	return result


## 只读公开牌的位移类型，避免每帧为每个图标复制整张牌和效果资源。
static func movement_kind(card_id: StringName) -> StringName:
	var template := _template(card_id)
	return template.get_movement_kind() if template != null else &""


static func _template(card_id: StringName) -> CardData:
	if not CardDefinitionIndex.PATHS.has(card_id) and not CardDefinitionIndex.DYNAMIC_IDS.has(card_id):
		push_warning("CardRegistry: unknown card_id '%s'" % card_id)
		return null
	if not _templates.has(card_id):
		var template: CardData
		if CardDefinitionIndex.PATHS.has(card_id):
			template = load(CardDefinitionIndex.PATHS[card_id]) as CardData
		else:
			template = DynamicCardFactory.create_card(card_id)
		if template == null or template.card_id != card_id:
			push_error("CardRegistry: definition mismatch for %s" % card_id)
			return null
		_templates[card_id] = _copy_value(template, {})
	return _templates[card_id]


static func get_all_ids() -> PackedStringArray:
	var result := PackedStringArray(CardDefinitionIndex.PATHS.keys())
	for id in CardDefinitionIndex.DYNAMIC_IDS:
		result.append(str(id))
	return result

static func validate_definitions() -> PackedStringArray:
	var errors := PackedStringArray()
	var seen := {}
	var pattern := RegEx.create_from_string("^(warrior|mage|ranger|druid|warlock|neutral|enemy)_[0-9]{3,}$")
	for id in get_all_ids():
		if seen.has(id) or pattern.search(id) == null or CardDefinitionIndex.RETIRED_IDS.has(id):
			errors.append("Invalid/duplicate ID: " + id)
		seen[id] = true
		var card := get_card(StringName(id))
		if card == null:
			errors.append("Missing definition: " + id)
	return errors


# duplicate(true) 在容器中的资源隔离不足；显式递归复制可变子资源，保留纹理/脚本。
static func _copy_value(value: Variant, copies: Dictionary) -> Variant:
	if value is Resource:
		if value is Texture2D or value is Script:
			return value
		if copies.has(value):
			return copies[value]
		var copy: Resource = value.duplicate(false)
		copies[value] = copy
		for property in value.get_property_list():
			if (int(property.usage) & PROPERTY_USAGE_STORAGE) != 0 and property.name != "script":
				copy.set(property.name, _copy_value(value.get(property.name), copies))
		return copy
	if value is Array:
		var copy: Array = value.duplicate()
		for i in range(copy.size()):
			copy[i] = _copy_value(value[i], copies)
		return copy
	if value is Dictionary:
		var copy: Dictionary = value.duplicate()
		for key in copy:
			copy[key] = _copy_value(value[key], copies)
		return copy
	return value
