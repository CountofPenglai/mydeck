extends HBoxContainer

## The offer list is a projection of the current room. Price, sold state and
## recipient are re-read before dispatching the original shop command.
var _session: AdventureSessionService
var _room_id := ""
var _stock: Array[Dictionary]
var _index := 0
var _catalog := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _preview := MarginContainer.new()
var _caption := MenuTheme.label("", 20)
var _feedback := MenuTheme.label("", 16)
var _purchase := MenuTheme.button("购买")
var _buttons: Array[Button] = []


func open(service: AdventureSessionService, offer: int) -> void:
	_session = service
	_room_id = service.current_run.floor_state.current_room_id
	custom_minimum_size.y = 490
	add_theme_constant_override("separation", 24)
	var shelf := VBoxContainer.new()
	shelf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(shelf)
	_caption.add_theme_color_override("font_color", MenuTheme.ACCENT)
	_caption.add_theme_font_override("font", MenuTheme.titles())
	shelf.add_child(_caption)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shelf.add_child(_scroll)
	_catalog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_catalog)
	var detail := VBoxContainer.new()
	detail.custom_minimum_size.x = BattleTheme.DETAIL_WIDTH
	detail.add_theme_constant_override("separation", 8)
	add_child(detail)
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_child(_preview)
	_feedback.add_theme_color_override("font_color", MenuTheme.MUTED)
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.add_child(_feedback)
	_purchase.pressed.connect(_buy)
	FolioTrim.emphasize(_purchase)
	detail.add_child(_purchase)
	_rebuild(offer)
	if offer >= 0 and offer < _buttons.size():
		_scroll.ensure_control_visible.call_deferred(_buttons[offer])


func _rebuild(offer: int) -> void:
	_stock = _session.get_shop_stock()
	_buttons.clear()
	for child in _catalog.get_children():
		_catalog.remove_child(child)
		child.queue_free()
	for i in _stock.size():
		var entry := _stock[i]
		var item := Button.new()
		item.custom_minimum_size.y = 52
		item.toggle_mode = true
		var row := HBoxContainer.new()
		item.add_child(row)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 10
		row.offset_right = -10
		if entry.kind in ["card", "equipment"]:
			var icon := TextureRect.new()
			if entry.kind == "card":
				var card := CardRegistry.get_card(StringName(entry.card_id))
				if card != null:
					icon.texture = card.artwork
					RarityRim.frame_icon(icon, card.rarity)
			else:
				var item_data := load(entry.path) as EquipmentData
				if item_data != null:
					icon.texture = item_data.icon
					RarityRim.frame_icon(icon, item_data.rarity)
			icon.custom_minimum_size.x = 66
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(icon)
		else:
			row.add_child(FolioTrim.seal("flask" if entry.kind == "consumable" else "camp", 38))
		var caption := MenuTheme.label(entry.name, 16)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.clip_text = true
		row.add_child(caption)
		var price := MenuTheme.label("售罄" if entry.sold else "%d 金" % entry.price, 16)
		price.add_theme_color_override("font_color", MenuTheme.ACCENT)
		row.add_child(price)
		item.modulate.a = 0.56 if entry.sold else 1.0
		item.pressed.connect(_select.bind(i))
		_buttons.append(item)
		_catalog.add_child(item)
	if not _stock.is_empty():
		_select(clampi(offer, 0, _stock.size() - 1))
	else:
		_purchase.disabled = true
		_feedback.text = "暂无货物。"


func _select(index: int) -> void:
	_index = index
	for i in _buttons.size():
		_buttons[i].set_pressed_no_signal(i == index)
	for child in _preview.get_children():
		_preview.remove_child(child)
		child.queue_free()
	var entry := _stock[index]
	_caption.text = "货架　　%d 金　·　%s" % [_session.current_run.gold, _session.bag_summary()]
	_feedback.text = "购买后放入共享背包"
	var bag_full: bool = entry.kind in ["equipment", "consumable", "relic"] and not _session.has_bag_space()
	if entry.kind == "card":
		var card := CardRegistry.get_card(StringName(entry.card_id))
		if card != null:
			var page := CardInspectionContent.new()
			page.enable_reading()
			_preview.add_child(page)
			page.read_card(card)
			var hero := _session._get_hero(entry.hero_id)
			if hero != null:
				_feedback.text = "加入 %s 的卡组" % hero.get_character_name()
	elif entry.kind == "equipment":
		var page := EquipmentInspection.new()
		_preview.add_child(page)
		page.configure(load(entry.path) as EquipmentData)
	else:
		var box := PanelContainer.new()
		FolioTrim.frame(box, MenuTheme.DARK, MenuTheme.LINE, 22)
		var stack := VBoxContainer.new()
		box.add_child(stack)
		stack.alignment = BoxContainer.ALIGNMENT_CENTER
		stack.add_theme_constant_override("separation", 18)
		_preview.add_child(box)
		stack.add_child(FolioTrim.seal("flask" if entry.kind == "consumable" else "camp", 78))
		var label := MenuTheme.label(entry.name, 23)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stack.add_child(label)
		var text := MenuTheme.label((load(entry.path) as ItemData).description, 16)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if entry.kind == "consumable":
			text.text = (load(entry.path) as ConsumableData).description
		else:
			_feedback.text = "队伍共用"
		stack.add_child(text)
	_purchase.disabled = entry.sold or bag_full or _session.current_run.gold < int(entry.price)
	_purchase.text = "购买    %d 金" % entry.price
	if entry.sold:
		_purchase.text = "售罄"
	elif bag_full:
		_purchase.text = "共享背包已满"
		_feedback.text = "整理出一个空位后再购买"
	elif _purchase.disabled:
		_purchase.text = "金币不足"


func _buy() -> void:
	var fresh := _session.get_shop_stock()
	if _room_id != _session.current_run.floor_state.current_room_id or _index >= fresh.size() or fresh[_index] != _stock[_index]:
		_purchase.disabled = true
		_feedback.text = "货物已变动，请重新打开商店。"
		return
	var item_name := str(_stock[_index].name)
	if not _session.buy_shop_entry(_index):
		_feedback.text = "购买失败，请检查余额与背包空间。"
		return
	FolioMotion.cue(&"coin")
	_rebuild(_index)
	_feedback.text = "已购买 %s。" % item_name
