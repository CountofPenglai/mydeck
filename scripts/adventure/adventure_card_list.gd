extends HBoxContainer

## An action remains tied to the stack in its original deck. Previewing
## another face or browsing another hero does not commit that action.
var _rows := VBoxContainer.new()
var _page := CardInspectionContent.new()
var _first := true


func _init() -> void:
	name = "AdventureCardList"
	custom_minimum_size.y = 394
	add_theme_constant_override("separation", 18)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	add_child(scroll)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	_page.enable_reading()
	_page.hide()
	add_child(_page)


func explain(text: String) -> void:
	if text.is_empty():
		return
	var reminder := MenuTheme.label(text, 16)
	reminder.add_theme_color_override("font_color", MenuTheme.MUTED)
	reminder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(reminder)


func heading(text: String) -> void:
	var title := MenuTheme.label(text, 19)
	title.add_theme_color_override("font_color", MenuTheme.ACCENT)
	_rows.add_child(title)


func add_entry(button: BaseButton, card: CardData, extra: String = "") -> void:
	_rows.add_child(button)
	button.custom_minimum_size.y = 56
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	button.add_child(row)
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 5)
	if button is CheckBox:
		row.offset_left = 34
	var art := TextureRect.new()
	art.texture = card.artwork
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.custom_minimum_size.x = 56
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(art)
	RarityRim.frame_icon(art, card.rarity)
	var card_name := MenuTheme.label(card.card_name, 17)
	card_name.size_flags_horizontal = SIZE_EXPAND_FILL
	card_name.clip_text = true
	card_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(card_name)
	var cost := MenuTheme.label("%d AP" % card.ap_cost, 15)
	cost.add_theme_color_override("font_color", MenuTheme.MUTED)
	cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(cost)
	button.accessibility_name = card.card_name
	var preview := _page.read_card.bind(card, {}, extra)
	button.mouse_entered.connect(preview)
	button.focus_entered.connect(preview)
	if _first:
		_first = false
		_page.show()
		preview.call()


func finish() -> void:
	if _first:
		_rows.add_child(MenuTheme.label("当前没有符合条件的牌。", 17))
