extends HBoxContainer

## Only the left panel has a wearer. The bag and its scroll position belong
## to the expedition, including when the player inspects or changes gear.
signal inspect(equipment: EquipmentData, modifiers: Dictionary)
signal wearer_changed(hero_id: String)

var bag_scroll := ScrollContainer.new()
var _session: AdventureSessionService
var _hero: CharacterState
var _gear := VBoxContainer.new()
var _bag := VBoxContainer.new()
var _message := MenuTheme.label("", 15)


func _init() -> void:
	name = "AdventureInventoryView"
	custom_minimum_size.y = 490
	add_theme_constant_override("separation", 14)
	bag_scroll.name = "SharedBagScroll"
	bag_scroll.follow_focus = true


func bind(session: AdventureSessionService, hero: CharacterState, offset := 0) -> void:
	_session = session
	_hero = hero
	var left := _column(365)
	var tabs := HBoxContainer.new()
	left.add_child(tabs)
	for member in session.current_run.party:
		if member == null:
			continue
		var tab := _button(tabs, member.get_character_name(), wearer_changed.emit.bind(member.adventure_character_id))
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.clip_text = true
		tab.tooltip_text = tab.text
		tab.toggle_mode = true
		tab.set_pressed_no_signal(member == hero)
	var equipment := ScrollContainer.new()
	equipment.name = "WornEquipmentScroll"
	_list(left, equipment, _gear)
	_slot("武器", CharacterEquipmentModel.SLOT_WEAPON, hero.weapon_equipment)
	if _warrior():
		_slot("备战武器", CharacterEquipmentModel.SLOT_RESERVE_WEAPON, hero.reserve_weapon_equipment)
	_slot("防具", CharacterEquipmentModel.SLOT_ARMOR, hero.armor_equipment)
	_slot("饰品 1", CharacterEquipmentModel.SLOT_ACCESSORY_1, hero.accessory_equipment_1)
	_slot("饰品 2", CharacterEquipmentModel.SLOT_ACCESSORY_2, hero.accessory_equipment_2)
	_gear.add_child(HSeparator.new())
	for index in hero.consumable_slots.size():
		var item := hero.consumable_slots[index]
		var row := HBoxContainer.new()
		_gear.add_child(row)
		row.add_child(_icon(null, "flask"))
		_info(row, "消耗品栏 %d" % (index + 1), item.item_name if item else "空")
		if item != null:
			_return_button(row, session.change_potion_slot.bind(hero.adventure_character_id, index, ""))
	_message.add_theme_color_override("font_color", MenuTheme.MUTED)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_message)
	_message.text = "左侧切换穿戴者，右侧选择要装备的物品。" if session.has_bag_space() else "背包已满。穿戴或丢弃物品可腾出空间。"
	var right := _column(0)
	var header := HBoxContainer.new()
	right.add_child(header)
	header.add_child(FolioTrim.seal("bag", 30))
	var heading := MenuTheme.label(session.bag_summary(), 23)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(heading)
	var sort_button := _button(header, "整理", _change.bind(session.sort_inventory))
	sort_button.tooltip_text = "按装备位、品质和名称排序"
	sort_button.disabled = hero.inventory.size() < 2
	_list(right, bag_scroll, _bag)
	for stack in hero.inventory:
		if stack != null and stack.item_data != null:
			_item(stack)
	if _bag.get_child_count() == 0:
		var empty := MenuTheme.label("背包为空。\n拾取的装备和药剂会收在这里。", 17)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.add_theme_color_override("font_color", MenuTheme.MUTED)
		empty.custom_minimum_size.y = 300
		_bag.add_child(empty)
	if offset > 0:
		bag_scroll.set_deferred("scroll_vertical", offset)


func _column(width: int) -> VBoxContainer:
	var plate := PanelContainer.new()
	FolioTrim.frame(plate, MenuTheme.DARK if width else MenuTheme.DEEP, MenuTheme.LINE, 13)
	if width > 0:
		plate.custom_minimum_size.x = width
	else:
		plate.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(plate)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 9)
	plate.add_child(content)
	return content


func _list(column: Control, scroll: ScrollContainer, rows: Control) -> void:
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_force_pass_scroll_events = false
	column.add_child(scroll)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 5 if rows == _gear else 8)
	scroll.add_child(rows)


func _info(row: Control, name_text: String, detail: String) -> void:
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = SIZE_EXPAND_FILL
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 0)
	row.add_child(stack)
	var title := MenuTheme.label(name_text, 16)
	title.add_theme_color_override("font_color", MenuTheme.ACCENT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(title)
	var sub := MenuTheme.label(detail, 14)
	sub.add_theme_color_override("font_color", MenuTheme.MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(sub)


func _icon(item: EquipmentData, fallback: String) -> Control:
	if item == null or item.icon == null or item.icon.resource_path == "res://icon.svg":
		var mark := FolioTrim.seal(fallback, 27)
		mark.custom_minimum_size.x = 60
		mark.modulate.a = 0.72 if fallback == "flask" else 0.38
		return mark
	var icon := TextureRect.new()
	icon.texture = item.icon
	RarityRim.frame_icon(icon, item.rarity)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(60, 40)
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	return icon


func _button(row: Control, caption: String, action: Callable) -> Button:
	var button := MenuTheme.button(caption)
	button.add_theme_font_size_override("font_size", 14)
	button.custom_minimum_size.y = 32
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	row.add_child(button)
	return button


func _slot(caption: String, slot: String, item: EquipmentData) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 41
	_gear.add_child(row)
	row.add_child(_icon(item, "weapon" if slot in [CharacterEquipmentModel.SLOT_WEAPON, CharacterEquipmentModel.SLOT_RESERVE_WEAPON] else "bag"))
	_info(row, caption, item.item_name if item != null else "空")
	if item == null:
		return
	var id := str(_hero.equipment_instance_ids.get(slot, ""))
	var mods := _hero.equipment_adventure_modifiers.get(id, {}) as Dictionary
	var button := _button(row, "详情", inspect.emit.bind(item, mods))
	button.tooltip_text = RulesTextFormatter.format_equipment_summary(item.with_adventure_modifiers(mods))
	_return_button(row, _session.unequip_item.bind(_hero.adventure_character_id, slot))


func _return_button(row: Control, action: Callable) -> void:
	var button := _button(row, "卸下", _change.bind(action))
	button.disabled = not _session.has_bag_space()
	button.tooltip_text = "共享背包已满" if button.disabled else "放回共享背包"


func _warrior() -> bool:
	return _hero.character_data != null and _hero.character_data.character_class == CardEnums.CardClass.WARRIOR


func _item(stack: InventoryStack) -> void:
	if _bag.get_child_count() > 0:
		_bag.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	_bag.add_child(row)
	row.add_theme_constant_override("separation", 12)
	var gear := stack.item_data as EquipmentData
	var icon := _icon(gear, "flask" if stack.item_data is ConsumableData else "bag")
	icon.custom_minimum_size = Vector2(87, 58)
	row.add_child(icon)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(body)
	var name_text := stack.item_data.item_name + (" ×%d" % stack.count if stack.count > 1 else "")
	if stack.item_data is CurioData:
		name_text = (stack.item_data as CurioData).caption()
	var mods := _hero.equipment_adventure_modifiers.get(stack.stack_id, {}) as Dictionary
	var summary := RulesTextFormatter.format_equipment_summary(gear.with_adventure_modifiers(mods)) if gear != null else RulesTextFormatter.format_item(stack.item_data)
	if mods.get("polished", false):
		summary += " · 已打磨"
	var label := MenuTheme.label(name_text + "\n" + summary, 15)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(label)
	var actions := HBoxContainer.new()
	body.add_child(actions)
	if gear != null:
		_button(actions, "详情", inspect.emit.bind(gear, mods))
		if _hero.character_data != null and not gear.is_available_to_class(_hero.character_data.character_class):
			var classes := PackedStringArray()
			for id in gear.allowed_classes:
				classes.append(CardEnums.class_label(id))
			var restriction := MenuTheme.label("适用　" + "、".join(classes), 14)
			restriction.add_theme_color_override("font_color", MenuTheme.MUTED)
			actions.add_child(restriction)
		elif gear.is_accessory():
			_equip(actions, stack, CharacterEquipmentModel.SLOT_ACCESSORY_1, "饰品 1")
			_equip(actions, stack, CharacterEquipmentModel.SLOT_ACCESSORY_2, "饰品 2")
		elif gear.is_weapon() and _warrior():
			_equip(actions, stack, CharacterEquipmentModel.SLOT_WEAPON, "装备为当前")
			_equip(actions, stack, CharacterEquipmentModel.SLOT_RESERVE_WEAPON, "装备为备战")
		else:
			_equip(actions, stack, CharacterEquipmentModel.SLOT_WEAPON if gear.is_weapon() else CharacterEquipmentModel.SLOT_ARMOR, "装备")
	elif stack.item_data is ConsumableData:
		for index in _hero.consumable_slots.size():
			_button(actions, "装入栏 %d" % (index + 1), _change.bind(
				_session.change_potion_slot.bind(_hero.adventure_character_id, index, stack.stack_id)))
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	actions.add_child(spacer)
	var discard := MenuTheme.button("丢弃 1 件")
	discard.custom_minimum_size.y = 32
	discard.add_theme_font_size_override("font_size", 14)
	discard.add_theme_color_override("font_color", Color("e9af91"))
	if stack.item_data is QuestItemData:
		discard.disabled = AdventureQuestDelivery.locks_item(_session.get_pending_event_reward(), stack.stack_id)
		discard.tooltip_text = "正在交付这件道具" if discard.disabled else "丢弃后无法用它换取装备"
	discard.toggle_mode = true
	discard.toggled.connect(_confirm_discard.bind(discard, stack.stack_id))
	actions.add_child(discard)


func _confirm_discard(armed: bool, button: Button, id: String) -> void:
	if not armed:
		_change(_session.discard_bag_item.bind(id))
		return
	button.text = "确认丢弃"
	button.focus_exited.connect(func() -> void:
		button.set_pressed_no_signal(false)
		button.text = "丢弃 1 件"
	, CONNECT_ONE_SHOT)
	button.grab_focus()


func _equip(actions: HBoxContainer, stack: InventoryStack, slot: String, caption: String) -> void:
	_button(actions, caption, _change.bind(_session.equip_inventory_item.bind(_hero.adventure_character_id, stack.stack_id, slot)))


func _change(action: Callable) -> void:
	var result: Variant = action.call()
	var ok := bool(result.get("ok", false)) if result is Dictionary else bool(result)
	if ok:
		wearer_changed.emit(_hero.adventure_character_id)
	else:
		_message.text = str(result.get("message", "操作失败。")) if result is Dictionary else "请检查物品与背包空间。"
