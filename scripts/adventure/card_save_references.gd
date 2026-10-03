extends RefCounted
class_name CardSaveReferences

# 检查保存结构中的种类引用，不转换旧路径，不改动实体/选项 ID。
static func validate(value: Variant, field: String = "") -> bool:
	if value is Dictionary:
		if value.has("card_id"):
			if not (value.card_id is String or value.card_id is StringName) or CardRegistry.get_card(StringName(value.card_id)) == null:
				return false
		for key in value:
			if not validate(value[key], str(key)):
				return false
	elif value is Array:
		for item in value:
			if field in ["deck", "cards"] and (not (item is Dictionary) or not item.has("card_id")):
				return false
			if not validate(item):
				return false
	return true

static func refresh_labels(value: Variant) -> void:
	if value is Dictionary:
		if value.has("card_id") and value.has("name"):
			var card := CardRegistry.get_card(StringName(value.card_id))
			if card != null: value.name = card.card_name
		for item in value.values(): refresh_labels(item)
	elif value is Array:
		for item in value: refresh_labels(item)
