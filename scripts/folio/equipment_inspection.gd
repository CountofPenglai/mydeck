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
var _stats := VBoxContainer.new()
var _kind := Label.new()
var _values := GridContainer.new()
var _power := Label.new()
var _reach := Label.new()
var _distance := Label.new()
var _attribute := Label.new()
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
	title.add_theme_constant_override("line_spacing", 1)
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
	_build_stats()
	_who.mouse_filter = MOUSE_FILTER_PASS
	_who.add_theme_font_override("font", InspectionLeaf.reading(500))
	_who.add_theme_color_override("font_color", InspectionLeaf.JADE)
	_who.add_theme_font_size_override("font_size", 14)
	_who.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_who.clip_text = true
	add_child(_who)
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
	if _source == null:
		return
	if _art.texture == null:
		_art.draw_rect(Rect2(Vector2.ZERO, _art.size), BattleMapMarks.INK)
		FolioTrim._draw_seal(_art, "weapon" if _source.is_weapon() else "equipment")
	RarityRim.draw(_art, Rect2(Vector2.ZERO, _art.size).grow(2), _source.rarity)


func _build_stats() -> void:
	_stats.mouse_filter = MOUSE_FILTER_IGNORE
	_stats.add_theme_constant_override("separation", 1)
	_stats.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_stats)
	_kind.add_theme_font_override("font", MenuTheme.titles())
	_kind.add_theme_color_override("font_color", InspectionLeaf.TITLE)
	_kind.mouse_filter = MOUSE_FILTER_IGNORE
	_kind.draw.connect(func() -> void:
		var y := _kind.size.y + 1
		var inset := 0 if _values.visible else 17
		_kind.draw_line(Vector2(inset, y), Vector2(_kind.size.x - inset, y), Color("b8955d8e"))
	)
	_stats.add_child(_kind)
	_values.columns = 2
	_values.add_theme_constant_override("h_separation", 4)
	_values.add_theme_constant_override("v_separation", 0)
	_stats.add_child(_values)
	var damage := Label.new()
	damage.text = "基础伤害"
	var attribute := Label.new()
	attribute.text = "属性"
	_stat(damage, _power, 19, InspectionLeaf.TITLE)
	_stat(_reach, _distance, 16, InspectionLeaf.TITLE)
	_stat(attribute, _attribute, 15, InspectionLeaf.JADE)
	damage.draw.connect(func() -> void:
		BattleMapMarks.step(damage, Vector2(9, roundf(damage.size.y / 2)), EnemyIntentCategory.Type.ATTACK)
	)
	_reach.draw.connect(func() -> void:
		InspectionLeaf.target_mark(_reach, Vector2(9, roundf(_reach.size.y / 2)))
	)
	attribute.draw.connect(func() -> void:
		var center := Vector2(9, roundf(attribute.size.y / 2))
		attribute.draw_colored_polygon([center + Vector2.UP * 8, center + Vector2.RIGHT * 6,
			center + Vector2.DOWN * 8, center + Vector2.LEFT * 6], InspectionLeaf.JADE)
		attribute.draw_circle(center, 2, BattleMapMarks.INK)
	)


func _stat(label: Label, value: Label, points: int, color: Color) -> void:
	for field in [label, value]:
		field.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		field.size_flags_vertical = SIZE_FILL
		field.mouse_filter = MOUSE_FILTER_IGNORE
		_values.add_child(field)
	label.add_theme_font_override("font", InspectionLeaf.reading())
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", InspectionLeaf.INK)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	var inset := StyleBoxEmpty.new()
	inset.content_margin_left = 23
	label.add_theme_stylebox_override("normal", inset)
	value.add_theme_font_override("font", InspectionLeaf.reading(600))
	value.add_theme_font_size_override("font_size", points)
	value.add_theme_color_override("font_color", color)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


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
	_kind.text = kind
	_kind.add_theme_font_size_override("font_size", 17 if gear.is_weapon() else 21)
	_kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if gear.is_weapon() else HORIZONTAL_ALIGNMENT_CENTER
	_values.visible = gear.is_weapon()
	if gear.is_weapon():
		_power.text = str(gear.base_damage)
		_reach.text = gear.get_range_type_label()
		_distance.text = "%d 格" % gear.attack_range
		_attribute.text = gear.get_damage_type_label()
	_art.queue_redraw()
	var classes := PackedStringArray()
	for id in _source.allowed_classes:
		classes.append(CardEnums.class_label(id))
	_who.text = "全职业可用" if classes.is_empty() else "适用　" + "、".join(classes)
	_who.tooltip_text = _who.text
	var description := RulesTextFormatter.equipment_page(gear, _modifiers)
	if not _runtime.is_empty():
		description += "\n\n战斗状态　" + _runtime
	rules.text = description.strip_edges()
	scroll.scroll_vertical = 0
	_layout()
	face_changed.emit(gear)


func _layout() -> void:
	if size.y < 250 or size.x < 250:
		return
	var foot := maxf(40, footer.get_combined_minimum_size().y) + 24 if footer.visible else 0.0
	var edge := InspectionLeaf.MARGIN
	var w := size.x - edge * 2
	var heading_width := w - (38 if close.visible else 0)
	close.position = Vector2(size.x - edge - 30, 15)
	close.size = Vector2(30, 28)
	var font := title.get_theme_font("font")
	for points in [23, 21, 19, 18]:
		title.add_theme_font_size_override("font_size", points)
		if font.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x <= heading_width:
			break
	title.position = Vector2(edge, 11)
	title.size = Vector2(heading_width, 34)
	var title_h := clampf(title.get_minimum_size().y, 34, 56)
	title.size.y = title_h
	var top := title_h + 20
	_art.size = Vector2(132, 88)
	_art.position = Vector2(edge + 3, top)
	_stats.position = Vector2(_art.position.x + _art.size.x + 14, top - 3)
	_stats.size = Vector2(size.x - _stats.position.x - edge, 94)
	_who.position = Vector2(edge + 2, top + 98)
	_who.size = Vector2(w - (100 if flip.visible else 2), 28)
	flip.position = Vector2(size.x - edge - 92, top + 98)
	flip.size = Vector2(92, 28)
	var seam := top + 136
	_page.divide(seam, foot)
	scroll.position = Vector2(edge, seam + 14)
	scroll.size = Vector2(w + InspectionLeaf.BAR - 2, maxf(1, size.y - seam - foot - 28))
	footer.position = Vector2(edge, size.y - foot + 10)
	footer.size = Vector2(w, maxf(0, foot - 24))
