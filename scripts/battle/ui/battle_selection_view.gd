extends VBoxContainer

## Shared presentation for a pending hand or zone choice. Ownership, eligible
## instances, cancel behaviour and continuation stay with the suspended effect.
var heading := MenuTheme.label("", 21)
var sections := HBoxContainer.new()
var scroll := ScrollContainer.new()
var list := VBoxContainer.new()
var grid := GridContainer.new()
var footer := HBoxContainer.new()
var counter := MenuTheme.label("", 16)
var _popup: PopupPanel
var _page := CardInspectionContent.new()
var _previewed: CardData
var _columns := 1
var _rows := 1


func attach(popup: PopupPanel) -> void:
	_popup = popup
	_popup.theme = MenuTheme.create_theme(true)
	_popup.add_theme_stylebox_override("panel", MenuTheme.box(Color("122226fe"), MenuTheme.LINE))
	_popup.add_child(self)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_theme_color_override("font_color", MenuTheme.ACCENT)
	add_child(heading)
	add_child(sections)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(columns)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(scroll)
	_page.enable_reading()
	columns.add_child(_page)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	list.add_child(grid)
	add_child(HSeparator.new())
	add_child(footer)
	counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(counter)


func display(choice, cards: Array[CardData], picked: Array[CardData], toggle: Callable) -> void:
	for row in [sections, grid, footer]:
		for node in row.get_children():
			row.remove_child(node)
			if node != counter:
				node.queue_free()
	heading.text = str(choice.prompt)
	_columns = clampi(cards.size(), 1, 5)
	_page.visible = not cards.is_empty()
	if not _popup.visible or not cards.has(_previewed):
		_previewed = cards.front() if not cards.is_empty() else null
	_rows = maxi(1, ceili(cards.size() / float(_columns)))
	grid.columns = _columns
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	var owner_unit := choice.owner as BattleUnitState
	for card in cards:
		_add_card(card, owner_unit, picked.has(card), picked.size() >= int(choice.max_count), toggle)
	if cards.is_empty():
		grid.add_child(MenuTheme.label("此处没有可选卡牌。", 16))
	counter.text = "已选 %d / %d" % [picked.size(), choice.max_count]
	footer.add_child(counter)


func _add_card(card: CardData, unit: BattleUnitState, picked: bool, full: bool, toggle: Callable) -> void:
	var column := VBoxContainer.new()
	grid.add_child(column)
	column.add_theme_constant_override("separation", 1)
	var plate := Button.new()
	plate.custom_minimum_size = Vector2(133, 174)
	plate.disabled = full and not picked
	plate.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	column.add_child(plate)
	var context := {"user": unit, "card": card, "selected": picked}
	if unit != null:
		context["druid_orientation"] = unit.get_druid_card_orientation(card)
	var face := BattleCardFace.new(true)
	face.set_face_size(Vector2(123, 164), true)
	face.position = Vector2(5, 5)
	face.bind_card(card, context)
	plate.add_child(face)
	plate.mouse_entered.connect(face.set_highlighted.bind(true))
	plate.mouse_exited.connect(face.set_highlighted.bind(picked))
	var preview := func() -> void:
		_previewed = card
		_page.read_card(card, context)
	plate.mouse_entered.connect(preview)
	plate.focus_entered.connect(preview)
	if card == _previewed:
		preview.call()
	plate.toggle_mode = true
	plate.button_pressed = picked
	plate.accessibility_name = card.get_display_name_for_context(context)
	plate.toggled.connect(func(active: bool) -> void:
		_previewed = card
		var keep_focus := plate.has_focus()
		toggle.call(active, card)
		if keep_focus:
			_restore_focus(card)
	)
	if picked:
		FolioTrim.emphasize(plate)
	elif plate.disabled:
		plate.modulate.a = 0.53
	plate.set_meta("card", card)
	if card.has_mutation_fields():
		var mutation := MenuTheme.label(card.get_mutation_label(), 14)
		mutation.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mutation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(mutation)
	if unit != null and unit.mana_zone.has(card):
		var state := unit.druid_state
		var amount := MenuTheme.label("法力  %d / %d" % [state.remaining(card), state.production(card)], 14)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(amount)


func _restore_focus(card: CardData) -> void:
	for column in grid.get_children():
		var button := column.get_child(0) as Button
		if button != null and button.get_meta("card", null) == card:
			button.grab_focus()
			return


func present() -> void:
	sections.visible = sections.get_child_count() > 0
	var screen := _popup.get_parent().get_viewport().get_visible_rect().size
	var width := clampi(145 * _columns + 398, 830, int(screen.x - 48))
	var height := mini(int(screen.y - 60), maxi(584, 142 + (46 if sections.visible else 0) + _rows * 215))
	var bounds := Vector2i(width, height)
	if not _popup.visible:
		scroll.scroll_vertical = 0
		_popup.popup_centered(bounds)
	else:
		BattleChoicePopupLayout.resize_and_center(_popup, bounds)
