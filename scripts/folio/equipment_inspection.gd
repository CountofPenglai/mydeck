extends Control
class_name EquipmentInspection

signal face_changed(gear: EquipmentData)

## Same notebook page for loot, shop, bag and combat. A face switch is local.
var title := Label.new()
var scroll := ScrollContainer.new()
var rules := InspectionLeaf.Paragraph.new()
var flip := Button.new()
var close := Button.new()
var footer := HBoxContainer.new()
var _page := InspectionLeaf.new()
var _art := TextureRect.new()
var _stats := Label.new()
var _who := Label.new()
var _source: EquipmentData
var _modifiers := {}
var _runtime := ""
var _inverted := false


func _init() -> void:
	custom_minimum_size.x = InspectionLeaf.WIDTH
	theme = BattleTheme.create()
	add_child(_page)
	_page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	title.add_theme_font_override("font", MenuTheme.titles())
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", InspectionLeaf.TITLE)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible = 2
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.mouse_filter = MOUSE_FILTER_PASS
	add_child(title)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_art)
	_art.draw.connect(_frame)
	for label in [_stats, _who]:
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", MenuTheme.INK)
		label.add_theme_constant_override("line_spacing", 4)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
		add_child(label)
	_who.add_theme_color_override("font_color", Color("a3d3c1"))
	_who.add_theme_font_size_override("font_size", 14)
	for button in [close, flip]:
		InspectionLeaf.small_button(button)
		add_child(button)
	close.text = "×"
	close.tooltip_text = "关闭详情"
	close.hide()
	flip.tooltip_text = "仅切换查看的装备面"
	flip.pressed.connect(func() -> void:
		_inverted = not _inverted
		_refresh()
	)
	InspectionLeaf.scrollbar(scroll)
	add_child(scroll)
	scroll.add_child(rules)
	footer.visible = false
	add_child(footer)
	resized.connect(_layout)


func _frame() -> void:
	if _source != null:
		RarityRim.draw(_art, Rect2(Vector2.ZERO, _art.size).grow(2), _source.rarity)


func configure(item: EquipmentData, modifiers: Dictionary = {}, runtime := "") -> void:
	_source = item
	_modifiers = modifiers
	_runtime = runtime
	_inverted = false
	_refresh()


func _refresh() -> void:
	var gear := _source.with_adventure_modifiers(_modifiers).get_face(1 if _inverted else 0)
	title.text = gear.item_name
	title.tooltip_text = gear.item_name
	_art.texture = gear.icon if gear.icon and gear.icon.resource_path != "res://icon.svg" else null
	flip.visible = _source.has_back_face()
	flip.text = "查看正面" if _inverted else "查看另一面"
	var kind := gear.get_equip_slot_label()
	if gear.is_weapon():
		kind = gear.get_equip_category_label() + kind
		if gear.subcategories.has("盾牌"):
			kind = gear.get_equip_category_label() + " · 盾牌"
		elif gear.subcategories.has("双持"):
			kind = gear.get_equip_category_label() + " · 双持"
	_stats.text = kind
	if gear.is_weapon():
		_stats.text += "\n基础伤害  %d\n%s  ·  %d 格\n%s" % [
			gear.base_damage, gear.get_range_type_label(), gear.attack_range, gear.get_damage_type_label()]
	var classes := PackedStringArray()
	for id in _source.allowed_classes:
		classes.append(CardEnums.class_label(id))
	_who.text = "全职业可用" if classes.is_empty() else "适用　" + "、".join(classes)
	_who.tooltip_text = _who.text
	_who.mouse_filter = MOUSE_FILTER_PASS
	_who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rules.text = RulesTextFormatter.equipment_page(gear, _modifiers)
	if not _runtime.is_empty():
		rules.text += "\n\n" + _runtime
	scroll.scroll_vertical = 0
	_layout()
	face_changed.emit(gear)


func _layout() -> void:
	if size.y < 250 or size.x < 250:
		return
	var foot := 62 if footer.visible else 0
	var w := size.x - 48
	var close_w := 36 if close.visible else 0
	close.position = Vector2(size.x - 52, 15)
	close.size = Vector2(28, 28)
	title.position = Vector2(23, 11)
	title.size = Vector2(w - close_w, 34)
	var title_h := clampf(title.get_minimum_size().y, 34, 60)
	title.size.y = title_h
	var top := title_h + 20
	_art.size = Vector2(150, 100)
	_art.position = Vector2(26, top + 2)
	_stats.position = Vector2(191, top - 3)
	_stats.size = Vector2(size.x - 209, 110)
	_who.position = Vector2(24, top + 112)
	_who.size = Vector2(w - (94 if flip.visible else 0), 30)
	flip.position = Vector2(size.x - 114, top + 112)
	flip.size = Vector2(90, 28)
	var seam := top + 152
	_page.divide(seam, foot)
	scroll.position = Vector2(26, seam + 14)
	scroll.size = Vector2(size.x - 44, maxf(1, size.y - seam - foot - 28))
	footer.position = Vector2(21, size.y - foot + 10)
	footer.size = Vector2(size.x - 42, 40)
