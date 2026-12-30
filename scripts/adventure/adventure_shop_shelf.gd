extends Control

## 整页商铺。读房间里已经生成的商品和受咒交易，确认前再核验售卖目标。
signal leave
signal open_bag(index: int)

const Folio := preload("res://scripts/adventure/adventure_folio.gd")
const Counter := preload("res://scripts/adventure/market_counter.gd")
const Offer := preload("res://scripts/adventure/market_offer.gd")
const Sheet := preload("res://scripts/adventure/market_sheet.gd")

var _session: AdventureSessionService
var _room_id := ""
var _black := false
var _stock: Array[Dictionary]
var _index := -1
var _buttons: Array[Offer] = []
var _buyer_id := ""
var _scroll := ScrollContainer.new()
var _counter := Counter.new()
var _sheet := Sheet.new()
var _pause := Timer.new()
var _hovered: Offer
var _terms := false
var _discount: Button
var _notice := Folio.label("", 17)
var _fade: Tween
var _gold := Folio.label("", 22, Folio.GOLD)
var _bag := MenuTheme.button("", "Bag")
var _remove := MenuTheme.button("", "Remove")
var _restock := MenuTheme.button("补货 · 危险 +1", "Restock")
var _banner := HBoxContainer.new()
var _portrait: TextureRect
var _root := MarginContainer.new()
var _removing := false
var _removal_tabs := HBoxContainer.new()
var _removal_buttons: Array[Offer] = []
var _removal_hero: CharacterState
var _removal_id := ""
var _remove_confirm: Button
var _removal_price := 0


func open(service: AdventureSessionService, offer: int) -> void:
	_session = service
	var room := service.current_run.floor_state.get_current_room()
	_room_id = room.room_id
	_black = room.is_black_market()
	name = "BlackMarket" if _black else "Shop"
	mouse_filter = MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_root)
	_root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_root.add_theme_constant_override("margin_bottom", 12)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	_root.add_child(page)
	page.add_child(_banner)
	_build_header()
	_removal_tabs.add_theme_constant_override("separation", 10)
	page.add_child(_removal_tabs)
	_scroll.name = "Shelves"
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	InspectionLeaf.scrollbar(_scroll)
	page.add_child(_scroll)
	_scroll.add_child(_counter)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: _depart(_hovered))
	_pause.one_shot = true
	_pause.wait_time = 0.18
	_pause.timeout.connect(_read_hover)
	add_child(_pause)
	add_child(_notice)
	_notice.hide()
	_notice.add_theme_font_override("font", InspectionLeaf.reading(600))
	_notice.add_theme_stylebox_override("normal", Folio.plate(Color("111519f6"), Folio.GOLD, 11))
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.resized.connect(_place_notice)
	add_child(_sheet)
	_sheet.dismissed.connect(_close_sheet)
	resized.connect(_fit)
	_rebuild(offer)
	FolioMotion.reveal(self, 0.14)


func _build_header() -> void:
	_portrait = Counter.illustration(Counter.TRADERS, _black)
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.size_flags_horizontal = SIZE_FILL
	_banner.add_child(_portrait)
	var title := Folio.label("黑市" if _black else "商店", 31, Folio.CORAL if _black else Folio.GOLD)
	_banner.add_child(title)
	_banner.add_child(Folio.rule())
	_banner.add_child(FolioTrim.seal("gold", 30))
	_gold.add_theme_font_override("font", MenuTheme.numbers())
	_gold.custom_minimum_size.x = 56
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_gold)
	_bag.icon = Folio.tile(Folio.SEALS, Folio.Seal.BAG)
	_bag.expand_icon = true
	_bag.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_bag.add_theme_constant_override("icon_max_width", 30)
	_bag.custom_minimum_size.x = 107
	_bag.tooltip_text = "整理共享背包"
	_bag.pressed.connect(func() -> void: open_bag.emit(_index))
	_remove.pressed.connect(_toggle_removal)
	_restock.pressed.connect(_request_restock)
	var back := Folio.command("离开", leave.emit, 1)
	back.name = "Leave"
	for btn in [_bag, _remove, _restock, back]:
		btn.size_flags_vertical = SIZE_SHRINK_CENTER
		btn.custom_minimum_size.y = 40
		Folio.style(btn)
		btn.add_theme_font_override("font", InspectionLeaf.reading(600))
		btn.add_theme_font_size_override("font_size", 16 if btn != back else 18)
		btn.add_theme_stylebox_override("normal", Folio.plate(Color("ffffff06"),Color("b598625e"),5))
		_banner.add_child(btn)


func _fit() -> void:
	_place_notice()
	var narrow := size.x < 1100
	var pad := maxi(10 if narrow else 18, roundi((size.x - 2.0 * size.y) * 0.5))
	for side in ["left","right"]:
		_root.add_theme_constant_override("margin_" + side, pad)
	_banner.custom_minimum_size.y = clampf(size.y * 0.14, 88, 150)
	var gap := 8 if narrow else 18
	_banner.add_theme_constant_override("separation", gap)
	var remaining := size.x - 2 * pad
	for child: Control in _banner.get_children():
		if child != _portrait and child.visible:
			remaining -= child.get_combined_minimum_size().x + gap
	_portrait.custom_minimum_size.x = clampf(remaining - 24, 0.0, _banner.custom_minimum_size.y * 4.15)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("1d121c") if _black else Color("0d191c"))
	draw_texture_rect(InspectionLeaf.CLOTH, Rect2(Vector2.ZERO, size), true, Color(0.65,0.38,0.48,0.22) if _black else Color(0.4,0.7,0.65,0.21))
	var y := _banner.custom_minimum_size.y
	draw_rect(Rect2(0, 0, size.x, y), Color("120e16c0") if _black else Color("060f13b0"))
	draw_line(Vector2(0, y),Vector2(size.x, y), Color("b08450"), 2)
	draw_line(Vector2(0, y+3),Vector2(size.x, y+3), Color("7f5334"), 1)


func _rebuild(offer: int) -> void:
	_close_sheet()
	_removing = false
	_removal_tabs.hide()
	_clear(_removal_tabs)
	_removal_buttons.clear()
	_removal_hero = null
	_removal_id = ""
	_stock = _session.get_shop_stock()
	var room := _session.current_run.floor_state.get_current_room()
	_gold.text = str(_session.current_run.gold)
	var bag := _session.shared_bag()
	_bag.text = "%d / %d" % [bag.get_inventory_item_count(), bag.inventory_capacity]
	_removal_price = _session.definition.get_economy().get_card_removal_price(_session.current_run.card_removals_used)
	_remove.disabled = room.runtime_data.get("card_removal_used", false)
	_remove.text = "已删牌" if _remove.disabled else "删牌  %d 金" % _removal_price
	_restock.visible = room.shop_restock_count < 2 and room.runtime_data.get("shop_revisit_available", false)
	_fit()
	_clear(_counter)
	_buttons.clear()
	var gold := _session.current_run.gold
	var full := not _session.has_bag_space()
	for i in _stock.size():
		var tile := Offer.new()
		tile.name = "Offer%d" % i
		var curse := AdventureShopService.bargain_curse(room, i) if _black else null
		tile.configure(_stock[i], _black, curse, gold, full and _stock[i].kind != "card")
		_bind(tile)
		tile.pressed.connect(_take_offer.bind(i))
		if curse:
			tile.bargain.connect(_ask_bargain.bind(i))
		_buttons.append(tile)
	_counter.display(_black, _session.current_run.party, _stock, _buttons)
	_index = -1
	if not _buttons.is_empty():
		_select(clampi(offer, 0, _buttons.size() - 1))
		_reveal_selected()
	else:
		_note("暂无货物")


func _bind(tile: Offer) -> void:
	tile.hover.connect(_hover.bind(tile))
	tile.departed.connect(_depart.bind(tile))
	tile.inspect.connect(_pin.bind(tile))


func _reveal_selected() -> void:
	# 货架可能已被购买或删牌刷新。排版完成后只定位当前选择。
	await get_tree().process_frame
	if not _removing and _index >= 0 and not is_queued_for_deletion():
		_scroll.ensure_control_visible(_buttons[_index])


func _select(index: int) -> void:
	if index == _index:
		return
	if _index >= 0:
		_buttons[_index].highlight(false)
	_index = index
	_buttons[index].highlight(true)


func _hover(terms: bool, tile: Offer) -> void:
	if _sheet.pinned:
		return
	if not _removing:
		_select(_buttons.find(tile))
	_hovered = tile
	_terms = terms
	_pause.start()


func _depart(tile: Offer) -> void:
	if _hovered != tile:
		return
	_pause.stop()
	_hovered = null
	if not _sheet.pinned:
		_sheet.close()


func _read_hover() -> void:
	if _hovered and not _sheet.pinned:
		_preview(_hovered, _terms, false)


func _pin(tile: Offer) -> void:
	if not _sheet.pinned:
		_pause.stop()
		_preview(tile, false, true)


func _preview(tile: Offer, terms: bool, pin: bool) -> void:
	_sheet.prepare()
	var h := 476 if tile.card or tile.item is EquipmentData else 320
	var note := ""
	var blocked := false
	if terms:
		_sheet.reading.inspect_curse(tile.deal_curse)
		h = 394
	elif tile.card:
		_sheet.reading.inspect_card(tile.card)
		if not pin:
			var page := _sheet.reading.get_child(0) as CardInspectionContent
			page.rules_button.hide()
			page.face_button.hide()
	else:
		_sheet.reading.inspect_item(tile.item, tile._icon.texture)
	if pin:
		_sheet.actions.add_child(Folio.action("返回", _close_sheet, 39))
		h = 570 if h > 400 else 410
	elif _removing:
		note = "移除    %d 金" % _removal_price
	else:
		var id := _buttons.find(tile)
		note = _block_reason(id, terms)
		blocked = not note.is_empty()
		if not blocked:
			if terms:
				note = "选择受咒者    ·    %d 金" % tile._half
			elif tile._deal:
				note = "原价购入    %d 金" % tile.price
			elif tile.card:
				note = "购入    %d 金    ·    右键详阅" % tile.price
			else:
				note = "购入    %d 金" % tile.price
	_sheet.present(tile, h, pin, note, "", blocked)


func _block_reason(index: int, half: bool) -> String:
	var entry := _stock[index]
	if entry.sold:
		return "售罄"
	if entry.kind != "card" and not _session.has_bag_space():
		return "共享背包已满"
	var price := AdventureShopService.half_price(entry.price) if half else int(entry.price)
	return "金币不足" if _session.current_run.gold < price else ""


func _take_offer(index: int) -> void:
	if _sheet.pinned:
		return
	_select(index)
	_buy()


func _ask_bargain(index: int) -> void:
	var tile := _buttons[index]
	if _sheet.pinned or not tile.deal_curse:
		return
	_select(index)
	_pause.stop()
	_sheet.prepare()
	_sheet.reading.inspect_curse(tile.deal_curse)
	_buyer_id = ""
	var cost := tile._half
	var reason := _block_reason(index, true)
	if reason.is_empty():
		var members := HBoxContainer.new()
		members.name = "Buyers"
		Folio.member_tabs(members, _session.current_run.party, null, _choose_buyer)
		_sheet.actions.add_child(members)
	_discount = Folio.action(reason if not reason.is_empty() else "选择受咒者", _buy.bind(true), 44)
	_discount.name = "Bargain"
	_discount.clip_text = true
	_discount.add_theme_font_size_override("font_size", 17)
	_discount.add_theme_stylebox_override("normal", Folio.plate(Color("762637"), Color("e47369"), 6))
	_discount.add_theme_stylebox_override("hover", Folio.plate(Color("913546"), Color("ffc483"), 6))
	_discount.disabled = true
	_sheet.actions.add_child(_discount)
	_sheet.actions.add_child(Folio.action("取消", _close_sheet, 35))
	_sheet.present(tile, 558, true, "受咒半价  ·  仅限此件", "%s    ·    %d 金" % [tile.item.item_name, cost])


func _choose_buyer(hero_id: String) -> void:
	var hero := _session._get_hero(hero_id)
	if hero == null:
		return
	_buyer_id = hero_id
	var who := hero.get_character_name()
	var cost := "受咒  ·  %d 金购买" % _buttons[_index]._half
	_discount.text = (who if who.length() <= 9 else who.left(8) + "…") + cost
	_discount.tooltip_text = who + cost
	_discount.disabled = false


func _close_sheet() -> void:
	_pause.stop()
	_sheet.close()
	_sheet.prepare()
	_hovered = null
	_buyer_id = ""
	_discount = null
	_remove_confirm = null


func _buy(half := false) -> void:
	var reason := _block_reason(_index, half)
	if not reason.is_empty():
		_note(reason)
		return
	var fresh := _session.get_shop_stock()
	var room := _session.current_run.floor_state.get_current_room()
	var buyer := _session._get_hero(_buyer_id) if half else null
	var curse := _buttons[_index].deal_curse
	if room == null or _room_id != room.room_id or _index >= fresh.size() or fresh[_index] != _stock[_index] \
			or (half and (buyer == null or curse == null or curse != AdventureShopService.bargain_curse(room, _index))):
		_close_sheet()
		_note("货物已变动，请重新打开商店。")
		return
	var confirmation := "已购买 " + _buttons[_index].item.item_name if _buttons[_index].item else "已购买 " + _buttons[_index].card.card_name
	if half:
		confirmation += "，%s 获得%s之业" % [buyer.get_character_name(), curse.display_name]
	if not _session.buy_shop_entry(_index, _buyer_id if half else ""):
		_note("交易未完成，金币和货物保持不变。")
		return
	FolioMotion.cue(&"coin")
	_rebuild(_index)
	_note(confirmation)


func _place_notice() -> void:
	var center := _portrait.global_position.x - global_position.x + _portrait.size.x * 0.5
	_notice.position = Vector2(maxf(10, center - _notice.size.x * 0.5), maxf(4, _banner.size.y - _notice.size.y - 8)).round()


func _note(message: String) -> void:
	if _fade and _fade.is_valid():
		_fade.kill()
	_notice.text = message
	_notice.reset_size()
	_place_notice()
	_notice.modulate.a = 1
	_notice.show()
	_fade = create_tween()
	_fade.tween_interval(1.55)
	_fade.tween_property(_notice, "modulate:a", 0.0, FolioMotion.duration(0.23))
	_fade.tween_callback(_notice.hide)


func _clear(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _request_restock() -> void:
	if _session.current_run.floor_state.current_room_id != _room_id:
		return
	var result := _session.request_shop_restock()
	if not result.ok:
		_note(result.message)
		return
	_rebuild(_stock.size())
	_note("已补货  ·  危险 +1")


func back() -> void:
	if _sheet.pinned:
		_close_sheet()
	elif _removing:
		_rebuild(_index)
	else:
		leave.emit()


func _toggle_removal() -> void:
	if _removing:
		_rebuild(_index)
		return
	_close_sheet()
	_removing = true
	_remove.text = "返回货架"
	_restock.hide()
	_fit()
	_buttons.clear()
	_removal_tabs.show()
	_show_deck(_session.current_run.party[0].adventure_character_id)


func _show_deck(id: String) -> void:
	_close_sheet()
	_removal_hero = _session._get_hero(id)
	_removal_id = ""
	_clear(_removal_tabs)
	Folio.member_tabs(_removal_tabs, _session.current_run.party, _removal_hero, _show_deck)
	_scroll.scroll_vertical = 0
	_clear(_counter)
	_removal_buttons.clear()
	if _removal_hero.deck.size() > 1:
		for stack in _removal_hero.deck:
			if stack == null or stack.card_data == null or stack.card_data.is_curse_card():
				continue
			var tile := Offer.new()
			tile.show_card(stack.card_data)
			_bind(tile)
			tile.pressed.connect(_select_removal.bind(tile, stack))
			_removal_buttons.append(tile)
	_counter.removal_cards(_black, _removal_buttons)
	if _removal_buttons.is_empty():
		_note("没有可移除的牌")


func _select_removal(tile: Offer, stack: CardStack) -> void:
	_removal_id = stack.stack_id
	_pause.stop()
	_sheet.prepare()
	_sheet.reading.inspect_card(tile.card, AdventureDeckView.infusion_note(_removal_hero, stack))
	var poor := _session.current_run.gold < _removal_price
	_remove_confirm = Folio.action(("金币不足  ·  %d 金" if poor else "确认移除  ·  %d 金") % _removal_price, _confirm_removal, 43, true)
	_remove_confirm.disabled = poor
	_sheet.actions.add_child(_remove_confirm)
	_sheet.actions.add_child(Folio.action("取消", _close_sheet, 36))
	_sheet.present(tile, 576, true, "从 %s 的卡组永久移除" % _removal_hero.get_character_name(), "", true)


func _confirm_removal() -> void:
	if _session.current_run.floor_state.current_room_id != _room_id or _removal_id.is_empty():
		return
	if not _session.remove_shop_card(_removal_hero.adventure_character_id, _removal_id):
		_note("移除失败，请重新选择。")
		return
	_rebuild(_index)
	_note("已移除一张牌")
