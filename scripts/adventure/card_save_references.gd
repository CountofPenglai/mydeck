extends RefCounted
class_name CardSaveReferences

# 检查保存结构中的种类引用，不转换旧路径，不改动实体/选项 ID。
static func validate(value: Variant, field: String = "") -> bool:
	return _validate(value, field, {})

static func _validate(value: Variant, field: String, checked: Dictionary) -> bool:
	if value is Dictionary:
		if value.has("card_id"):
			if not (value.card_id is String or value.card_id is StringName):
				return false
			var id := StringName(value.card_id)
			# 全图快照中同类牌可能出现数百次；一次验证只实例化同一 ID 一次。
			if not checked.has(id):
				if CardRegistry.get_card(id) == null:
					return false
				checked[id] = true
		for key in value:
			if not _validate(value[key], str(key), checked):
				return false
	elif value is Array:
		for item in value:
			if field in ["deck", "cards"] and (not (item is Dictionary) or not item.has("card_id")):
				return false
			if not _validate(item, "", checked):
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


## 永久实例只允许出现一次。比较签发者的序号，避免转交或读档后重发已有 ID。
static func validate_instances(payload: Dictionary) -> bool:
	if not payload.get("party") is Array or not payload.get("shared_inventory") is Array:
		return false
	var issued := {}
	var seen := {}
	for hero in payload.party:
		if not hero is Dictionary or not hero.get("id") is String or hero.id.is_empty() or issued.has(hero.id):
			return false
		var serial: Variant = hero.get("next_instance_serial")
		if not (serial is int or serial is float) or int(serial) != serial or serial < 1:
			return false
		issued[hero.id] = int(serial)
	for hero in payload.party:
		if not hero.get("deck") is Array or not hero.get("equipment_ids") is Dictionary:
			return false
		if not hero.get("curses") is Array:
			return false
		if not hero.get("learned_talents") is Array or not hero.get("pending_talent_routes") is Array:
			return false
		for key in ["curse_progress", "blessing_progress", "next_battle_ap_penalty", "ritual_choices"]:
			var amount: Variant = hero.get(key)
			if not (amount is int or amount is float) or int(amount) != amount or amount < 0:
				return false
		var unlocked: int = hero.learned_talents.size() + hero.pending_talent_routes.size()
		if unlocked > TalentCatalog.COSTS.size():
			return false
		for route in hero.pending_talent_routes:
			if not route is String or route not in ["curse", "blessing"]:
				return false
		if unlocked < TalentCatalog.COSTS.size() and maxi(int(hero.curse_progress), int(hero.blessing_progress)) >= TalentCatalog.COSTS[unlocked]:
			return false
		for curse in hero.curses:
			if not curse is Dictionary or not _claim_id(curse.get("id"), seen, issued):
				return false
			if not curse.id.begins_with(hero.id + "_owned_") or not curse.get("curse_id") is String or CurseCatalog.find(curse.curse_id) == null:
				return false
			if not curse.get("report_active") is bool or not curse.get("persistent_data") is Dictionary:
				return false
			var state: Variant = curse.get("state")
			if not (state is int or state is float) or int(state) != state or int(state) not in [CurseInstance.State.INDUSTRY, CurseInstance.State.REPORT]:
				return false
			if curse.report_active and int(state) != CurseInstance.State.REPORT:
				return false
		for record in hero.deck:
			if not record is Dictionary or record.get("count") != 1 or not _claim_id(record.get("id"), seen, issued):
				return false
		for slot in CharacterEquipmentModel.VALID_SLOTS:
			var occupied := not str(hero.get(slot, "")).is_empty()
			if occupied != hero.equipment_ids.has(slot):
				return false
			if occupied and not _claim_id(hero.equipment_ids[slot], seen, issued):
				return false
		for slot in hero.equipment_ids:
			if not CharacterEquipmentModel.VALID_SLOTS.has(slot):
				return false
	for record in payload.shared_inventory:
		if not record is Dictionary or not _claim_id(record.get("id"), seen, issued):
			return false
		if not record.get("item") is String or not ResourceLoader.exists(record.item):
			return false
		var item := load(record.item) as ItemData
		if item == null or (item is EquipmentData and record.get("count") != 1):
			return false
	return true


static func _claim_id(value: Variant, seen: Dictionary, issued: Dictionary) -> bool:
	if not value is String or value.is_empty() or seen.has(value):
		return false
	var parts: PackedStringArray = value.rsplit("_owned_", true, 1)
	if parts.size() == 2:
		if not issued.has(parts[0]) or not parts[1].is_valid_int():
			return false
		var serial := int(parts[1])
		if serial <= 0 or serial >= int(issued[parts[0]]):
			return false
	seen[value] = true
	return true
