extends HBoxContainer

## 左栏随穿戴者切换，右栏始终展示同一个背包。翻看详情和换人都保留筛选及卷动位置。
signal inspect(equipment: EquipmentData, modifiers: Dictionary)
signal wearer_changed(hero_id: String)

const Folio := preload("res://scripts/adventure/adventure_folio.gd")
const EMPTY_ART := preload("res://assets/art/ui/folio/empty_knapsack.webp")
enum Category { ALL, WEAPON, CONSUMABLE, OTHER }
enum SlotArt { WEAPON, BOTTLE, POTION, PARCEL }

var bag_scroll := ScrollContainer.new()
var category := Category.ALL
var _session: AdventureSessionService
var _hero: CharacterState
var _gear := VBoxContainer.new()
var _bag := VBoxContainer.new()
var _message := MenuTheme.label("", 15)


func _init() -> void:
	name = "AdventureInventoryView"
	size_flags_vertical = SIZE_EXPAND_FILL
	custom_minimum_size.y = 460
	add_theme_constant_override("separation", 14)
	bag_scroll.name = "SharedBagScroll"
	bag_scroll.follow_focus = true


func bind(session: AdventureSessionService, hero: CharacterState, offset := 0, filter_index := Category.ALL) -> void:
	_session = session
	_hero = hero
	category = filter_index
	var left := _column(338)
	var tabs := HBoxContainer.new()
	left.add_child(tabs)
	Folio.member_tabs(tabs, session.current_run.party, hero, wearer_changed.emit)
	var equipment := ScrollContainer.new()
	equipment.name = "WornEquipmentScroll"
	_list(left, equipment, _gear)
	_slot("武器", CharacterEquipmentModel.SLOT_WEAPON, hero.weapon_equipment)
	if _warrior():
		_slot("备战武器", CharacterEquipmentModel.SLOT_RESERVE_WEAPON, hero.reserve_weapon_equipment)
	# 不保留闲置防具和饰品格，已有穿戴物仍可查看、取下。
	for slot in [CharacterEquipmentModel.SLOT_ARMOR, CharacterEquipmentModel.SLOT_ACCESSORY_1, CharacterEquipmentModel.SLOT_ACCESSORY_2]:
		var worn := CharacterEquipmentModel.get_slot_equipment(hero, slot)
		if worn:
			_slot(worn.get_equip_slot_label(), slot, worn)
	var divider := HBoxContainer.new()
	_gear.add_child(divider)
	divider.add_child(Folio.rule())
	divider.add_child(Folio.label("消耗品", 16, Folio.JADE))
	divider.add_child(Folio.rule())
	for index in hero.consumable_slots.size():
		var item := hero.consumable_slots[index]
		var body := _worn_row(item, "栏位 %d" % (index + 1), SlotArt.BOTTLE)
		if item:
			_return_button(body, session.change_potion_slot.bind(hero.adventure_character_id, index, ""))
	_message.add_theme_color_override("font_color", Folio.CORAL)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.hide()
	left.add_child(_message)
	var right := _column(0)
	_header(right)
	_list(right, bag_scroll, _bag)
	_show_category(category)
	if offset > 0:
		bag_scroll.set_deferred("scroll_vertical", offset)


func _header(right: Control) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 5)
	header.custom_minimum_size.y = 39
	right.add_child(header)
	var heading := Folio.label("共享背包", 19, Folio.GOLD)
	heading.add_theme_font_override("font", MenuTheme.titles())
	header.add_child(heading)
	var used := _hero.get_inventory_item_count()
	var count := Folio.label("%d / %d" % [used, _hero.inventory_capacity], 16, MenuTheme.INK if _session.has_bag_space() else Folio.CORAL)
	count.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(count)
	var group := ButtonGroup.new()
	var names := ["全部", "武器", "消耗品", "其他"]
	for i in names.size():
		var tab := _button(header, names[i], _show_category.bind(i))
		tab.name = ["AllItems", "Weapons", "Consumables", "OtherItems"][i]
		tab.toggle_mode = true
		tab.button_group = group
		tab.add_theme_stylebox_override("normal", Folio.plate(Color.TRANSPARENT, Color.TRANSPARENT, 5))
		var active := Folio.plate(Color("3a3527"), Color("bd9955"), 5)
		active.set_border_width_all(0)
		active.border_width_bottom = 2
		tab.add_theme_stylebox_override("pressed", active)
		tab.add_theme_stylebox_override("hover_pressed", active)
		tab.add_theme_color_override("font_color", MenuTheme.MUTED)
		tab.set_pressed_no_signal(i == category)
	var divider := VSeparator.new()
	header.add_child(divider)
	var sort_button := _button(header, "整理", _change.bind(_session.sort_inventory))
	sort_button.tooltip_text = "按装备位、品质和名称排序"
	sort_button.disabled = _hero.inventory.size() < 2
	sort_button.add_theme_color_override("font_color", Folio.GOLD)


func _show_category(index: int) -> void:
	category = index
	bag_scroll.scroll_vertical = 0
	for child in _bag.get_children():
		_bag.remove_child(child)
		child.queue_free()
	for stack in _hero.inventory:
		if stack == null or stack.item_data == null:
			continue
		var item := stack.item_data
		var kind := Category.OTHER
		if item is EquipmentData and item.is_weapon():
			kind = Category.WEAPON
		elif item is ConsumableData:
			kind = Category.CONSUMABLE
		if category == Category.ALL or category == kind:
			_item(stack)
	if _bag.get_child_count() > 0:
		return
	var art := TextureRect.new()
	art.name = "EmptyBag"
	art.texture = EMPTY_ART
	art.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.size_flags_vertical = SIZE_EXPAND_FILL
	art.custom_minimum_size.y = 250
	_bag.add_child(art)
	if category != Category.ALL:
		var empty := Folio.label("暂无此类物品", 16, MenuTheme.MUTED)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_bag.add_child(empty)


func _column(width: int) -> VBoxContainer:
	var plate := PanelContainer.new()
	FolioTrim.frame(plate, Color("0f1c20") if width else Color("122328"), MenuTheme.LINE, 12)
	if width > 0:
		plate.custom_minimum_size.x = width
	else:
		plate.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(plate)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 11)
	plate.add_child(content)
	return content


func _list(column: Control, scroll: ScrollContainer, rows: Control) -> void:
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_force_pass_scroll_events = false
	column.add_child(scroll)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 9)
	scroll.add_child(rows)
	if rows == _bag:
		rows.size_flags_vertical = SIZE_EXPAND_FILL


func _row(list: VBoxContainer, empty := false) -> HBoxContainer:
	var plate := PanelContainer.new()
	var edge := Color("344340") if empty else Color("4c5246")
	var style := Folio.plate(Color("0c191c") if empty else Color("1b2d30"), edge, 8)
	plate.add_theme_stylebox_override("panel", style)
	list.add_child(plate)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 11)
	plate.add_child(row)
	return row


func _icon(item: ItemData, fallback: int) -> TextureRect:
	var icon := TextureRect.new()
	if item and item.icon and item.icon.resource_path != "res://icon.svg":
		icon.texture = item.icon
	else:
		if item != null:
			fallback = SlotArt.POTION if item is ConsumableData else SlotArt.PARCEL
		icon.texture = Folio.tile(Folio.SLOTS, fallback)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	icon.custom_minimum_size = Vector2(90, 60)
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	if item is EquipmentData:
		RarityRim.frame_icon(icon, item.rarity)
	elif item == null:
		icon.self_modulate = Color(1.48, 1.51, 1.42)
		icon.draw.connect(func() -> void:
			icon.draw_rect(Rect2(Vector2.ZERO, icon.size), Color("66785c"), false, 1)
		)
	return icon


func _button(row: Control, caption: String, action: Callable) -> Button:
	var button := Folio.action(caption, action)
	button.add_theme_font_size_override("font_size", 14)
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(button)
	return button


func _worn_row(item: ItemData, caption: String, fallback: int) -> HBoxContainer:
	var row := _row(_gear, item == null)
	row.add_child(_icon(item, fallback))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 3)
	row.add_child(info)
	info.add_child(Folio.label(caption, 14, Folio.GOLD if fallback == SlotArt.WEAPON else Folio.JADE))
	if item != null:
		var title := Folio.label(item.item_name, 16)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(title)
		row.tooltip_text = RulesTextFormatter.format_item(item)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	info.add_child(actions)
	return actions


func _slot(caption: String, slot: String, item: EquipmentData) -> void:
	var actions := _worn_row(item, caption, SlotArt.WEAPON)
	if item == null:
		return
	var id := str(_hero.equipment_instance_ids.get(slot, ""))
	var mods := _hero.equipment_adventure_modifiers.get(id, {}) as Dictionary
	var button := _button(actions, "详情", inspect.emit.bind(item, mods))
	button.tooltip_text = RulesTextFormatter.format_equipment_summary(item.with_adventure_modifiers(mods))
	_return_button(actions, _session.unequip_item.bind(_hero.adventure_character_id, slot))


func _return_button(row: Control, action: Callable) -> void:
	var button := _button(row, "卸下", _change.bind(action))
	button.disabled = not _session.has_bag_space()
	button.tooltip_text = "共享背包已满" if button.disabled else "放回共享背包"


func _warrior() -> bool:
	return _hero.character_data != null and _hero.character_data.character_class == CardEnums.CardClass.WARRIOR


func _item(stack: InventoryStack) -> void:
	var row := _row(_bag)
	var gear := stack.item_data as EquipmentData
	var icon := _icon(stack.item_data, SlotArt.PARCEL)
	icon.custom_minimum_size = Vector2(105, 70)
	row.add_child(icon)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 3)
	row.add_child(body)
	var caption := stack.item_data.item_name + (" ×%d" % stack.count if stack.count > 1 else "")
	if stack.item_data is CurioData:
		caption = (stack.item_data as CurioData).caption()
	var mods := _hero.equipment_adventure_modifiers.get(stack.stack_id, {}) as Dictionary
	var summary := RulesTextFormatter.format_equipment_summary(gear.with_adventure_modifiers(mods)) if gear != null else RulesTextFormatter.format_item(stack.item_data)
	if mods.get("polished", false):
		summary += " · 已打磨"
	var title := Folio.label(caption, 17, Folio.GOLD)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(title)
	if not summary.is_empty():
		var stats := Folio.label(summary, 14, Color("d3ccb5"))
		stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(stats)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 5)
	body.add_child(actions)
	if gear != null:
		_button(actions, "详情", inspect.emit.bind(gear, mods))
		if _hero.character_data != null and not gear.is_available_to_class(_hero.character_data.character_class):
			var classes := PackedStringArray()
			for id in gear.allowed_classes:
				classes.append(CardEnums.class_label(id))
			var restriction := MenuTheme.label("、".join(classes) + "专用", 14)
			restriction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			restriction.size_flags_horizontal = SIZE_EXPAND_FILL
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
	Folio.style(discard)
	discard.custom_minimum_size.x = 74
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
	var button := _button(actions, caption, _change.bind(_session.equip_inventory_item.bind(_hero.adventure_character_id, stack.stack_id, slot)))
	button.add_theme_color_override("font_color", Folio.GOLD)


func _change(action: Callable) -> void:
	var result: Variant = action.call()
	var ok := bool(result.get("ok", false)) if result is Dictionary else bool(result)
	if ok:
		wearer_changed.emit(_hero.adventure_character_id)
	else:
		_message.show()
		_message.text = str(result.get("message", "操作失败。")) if result is Dictionary else "请检查物品与背包空间。"
