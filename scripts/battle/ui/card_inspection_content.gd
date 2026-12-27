extends Control
class_name CardInspectionContent

signal pin_requested
signal close_requested
signal face_requested

const LEAF := preload("res://scripts/folio/inspection_leaf.gd")
var face := BattleCardFace.new(true)
var title := Label.new()
var meta := Label.new()
var pin_button := Button.new()
var close_button := Button.new()
var scroll := ScrollContainer.new()
var stack := VBoxContainer.new()
var facts := Label.new()
var main_rules := LEAF.Paragraph.new()
var runtime := Label.new()
var full_title := Label.new()
var face_button := Button.new()
var rules_button: Button
var detailed_rules := Label.new()
var _page := LEAF.new()
var _card: CardData
var _context: Dictionary = {}
var _serial := 0
var _heading := ""
var _divider := Control.new()


func _init() -> void:
	name = "CardInspectionContent"
	custom_minimum_size.x = LEAF.WIDTH
	theme = BattleTheme.create()
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_page)
	_page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	face.name = "CardFace"
	add_child(face)
	title.name = "FullCardTitle"
	title.add_theme_font_override("font", MenuTheme.titles())
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", LEAF.TITLE)
	title.add_theme_constant_override("line_spacing", 1)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.max_lines_visible = 2
	meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meta.add_theme_font_size_override("font_size", 15)
	meta.add_theme_constant_override("line_spacing", 5)
	meta.add_theme_color_override("font_color", Color("ecdfc4"))
	for label in [title, meta]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.clip_text = true
		add_child(label)
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_divider)
	_divider.draw.connect(_draw_rule)
	pin_button.text = "固定"
	pin_button.tooltip_text = "固定详情，移开鼠标后仍可阅读"
	pin_button.pressed.connect(func() -> void: pin_requested.emit())
	close_button.text = "×"
	close_button.tooltip_text = "关闭详情"
	close_button.pressed.connect(func() -> void: close_requested.emit())
	face_button.name = "InspectOtherFace"
	face_button.pressed.connect(func() -> void: face_requested.emit())
	for button in [pin_button, close_button, face_button]:
		LEAF.small_button(button)
		add_child(button)
	scroll.name = "RulesScroll"
	LEAF.scrollbar(scroll)
	add_child(scroll)
	stack.name = "RulesContent"
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 7)
	scroll.add_child(stack)
	for entry in [[full_title,"FullTitleOverflow"], [facts,"BasicFacts"], [main_rules,"MainRules"], [runtime,"RuntimeChanges"], [detailed_rules,"DetailedRulings"]]:
		var label: Control = entry[0]
		label.name = entry[1]
		if label is Label:
			LEAF.paper_label(label)
		stack.add_child(label)
		if label == facts:
			stack.add_child(LEAF.rule())
	LEAF.paper_label(facts, 15, LEAF.OXIDE)
	facts.add_theme_font_override("font", MenuTheme.titles())
	LEAF.paper_label(runtime, 15, LEAF.JADE)
	LEAF.paper_label(detailed_rules, 15, Color("493423"))
	full_title.add_theme_font_override("font", MenuTheme.titles())
	resized.connect(_layout)


func attach_rules_button(button: Button) -> void:
	rules_button = button
	button.reparent(stack)
	stack.move_child(button, stack.get_child_count() - 2)
	LEAF.disclosure(button)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


## Self-contained read-only controls used by the catalog, shops and card piles.
## The battle hand keeps its own binding so changing live costs refresh in place.
var _original := {}
var _extra := ""
var _expanded := false
var _catalog := false


func enable_reading(catalog := false) -> void:
	_catalog = catalog
	pin_button.hide()
	close_button.hide()
	var toggle := Button.new()
	add_child(toggle)
	attach_rules_button(toggle)
	toggle.pressed.connect(func() -> void:
		_expanded = not _expanded
		_render_reading(_context.has("inspection_orientation"))
	)
	face_requested.connect(func() -> void:
		_expanded = false
		_render_reading(not _context.has("inspection_orientation"))
	)


func read_card(card: CardData, context: Dictionary = {}, extra := "", other_side := false) -> void:
	_original = context.duplicate()
	_extra = extra
	_expanded = false
	_card = card
	scroll.scroll_vertical = 0
	_render_reading(other_side)


func _render_reading(other_side: bool) -> void:
	if _card == null:
		return
	var context := _original.duplicate()
	if _card.is_druid_dual_card:
		var base := _card._resolve_druid_orientation(context.get("user"), context)
		context.druid_orientation = 1 - base if other_side else base
		if other_side:
			context.inspection_orientation = context.druid_orientation
			context.erase("effective_ap_cost")
			context.erase("unavailable_reason")
	configure(_card, context, _expanded)
	if not _extra.is_empty():
		runtime.text = _extra + ("\n" + runtime.text if not runtime.text.is_empty() else "")
		runtime.show()
	var has_rules := not _card.get_resolution_rules_for_context(context).strip_edges().is_empty()
	rules_button.visible = has_rules
	rules_button.text = "收起裁定" if _expanded else "详细裁定"
	# The catalog exposes the ruling for search and accessibility even when collapsed.
	if _catalog and not _expanded:
		detailed_rules.text = _card.get_resolution_rules_for_context(context)


func configure(card: CardData, context: Dictionary, expanded: bool) -> void:
	var changed: bool = _card != card or _context.get("druid_orientation", -1) != context.get("druid_orientation", -1)
	var previous := scroll.scroll_vertical
	if changed:
		scroll.scroll_vertical = 0
	_card = card
	_context = context.duplicate()
	var sections := RulesTextFormatter.card_sections(card, context)
	var data: Dictionary = sections.traits
	_heading = card.get_display_name_for_context(context)
	title.text = _heading
	var visual := context.duplicate()
	visual.effective_ap_cost = data.ap
	visual.face_caption = data.kind
	face.bind_card(card, visual)
	title.tooltip_text = str(data.rarity)
	title.mouse_filter = MOUSE_FILTER_PASS
	meta.text = data.profession
	if card.is_druid_dual_card:
		meta.text += "  ·  " + card.get_druid_orientation_label(context)
	if not sections.keywords.is_empty():
		meta.text += "\n" + sections.keywords
	facts.text = sections.focus
	main_rules.text = sections.body
	runtime.text = sections.runtime
	runtime.visible = not runtime.text.is_empty()
	face_button.visible = card.is_druid_dual_card
	face_button.text = "查看正位" if card._resolve_druid_orientation(context.get("user"), context) == CardEnums.DruidOrientation.INVERTED else "查看逆位"
	face_button.tooltip_text = "仅切换查看的牌面，不改变卡牌朝向"
	detailed_rules.text = card.get_resolution_rules_for_context(context) if expanded else ""
	detailed_rules.visible = not detailed_rules.text.is_empty()
	_layout()
	_serial += 1
	_restore_scroll.call_deferred(0 if changed else previous, _serial)


func configure_action(model: Dictionary) -> void:
	_card = null
	_context.clear()
	title.tooltip_text = ""
	_heading = model.get("title", "移动")
	face.bind_action(_heading, model.get("art"), false, model.get("available", false))
	face.name_label.text = "基础行动"
	meta.text = model.get("subtitle", "基础行动")
	facts.text = model.get("facts", "移动范围")
	main_rules.text = model.get("body", "")
	runtime.visible = false
	face_button.visible = false
	detailed_rules.visible = false
	if rules_button != null: rules_button.visible = false
	_layout()
	_serial += 1
	_restore_scroll.call_deferred(0, _serial)


func set_pinned(pinned: bool) -> void:
	pin_button.text = "已固定" if pinned else "固定"
	pin_button.tooltip_text = "取消固定" if pinned else "固定详情，移开鼠标后仍可阅读"


func _restore_scroll(value: int, serial: int) -> void:
	if not is_inside_tree() or serial != _serial:
		return
	# An action and its follow-up preview can be bound in the same frame.
	var frame := get_tree().process_frame
	if frame.is_connected(_apply_scroll):
		frame.disconnect(_apply_scroll)
	frame.connect(_apply_scroll.bind(value, serial), CONNECT_ONE_SHOT)


func _apply_scroll(value: int, serial: int) -> void:
	if is_inside_tree() and serial == _serial:
		scroll.scroll_vertical = value


func _layout() -> void:
	if size.x < 260 or size.y < 260:
		return
	var short_header := (pin_button.visible or close_button.visible) and face_button.visible
	var seam := clampf(roundf(size.y * 0.49), 222 if short_header else 197, 262)
	seam = minf(seam, size.y - 171)
	_page.divide(seam)
	var h := floorf(minf(204, seam - 28) / 4.0) * 4
	face.set_face_size(Vector2(h * 0.75, h), false)
	face.position = Vector2(23, floorf((seam - h) * 0.5))
	var x := face.position.x + face.size.x + 10
	var w := size.x - x - 21
	var center := floorf(x + w * 0.5)
	pin_button.position = Vector2(center - 48, 13)
	pin_button.size = Vector2(60, 27)
	close_button.position = Vector2(center + 18 if pin_button.visible else size.x - 52, 13)
	close_button.size = Vector2(30, 27)
	var top := 45 if pin_button.visible or close_button.visible else 13
	var end := seam - (45 if face_button.visible else 14)
	face_button.position = Vector2(center - 54, seam - 39)
	face_button.size = Vector2(108, 28)
	var font := title.get_theme_font("font")
	var heading_size := 24
	var length := font.get_string_size(_heading, HORIZONTAL_ALIGNMENT_LEFT, -1, heading_size).x
	if length > w:
		heading_size = 18
		length = font.get_string_size(_heading, HORIZONTAL_ALIGNMENT_LEFT, -1, heading_size).x
	title.add_theme_font_size_override("font_size", heading_size)
	full_title.text = _heading
	full_title.visible = length > w * 1.86 or (length > w and end - top < 146)
	title.text = "卡牌详情" if full_title.visible else _heading
	var wrapped := length > w and not full_title.visible
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrapped else TextServer.AUTOWRAP_OFF
	var line_h := ceili(font.get_height(heading_size))
	var heading_h := line_h * 2 + 4 if wrapped else line_h + 3
	meta.add_theme_constant_override("line_spacing", 1 if end - top < 122 else 5)
	var meta_h := meta.get_minimum_size().y
	var gap := clampf(end - top - heading_h - meta_h, 6, 16)
	var start := floorf(top + maxf(0.0, (end - top - heading_h - meta_h - gap) / 2))
	title.position = Vector2(x, start)
	title.size = Vector2(w, heading_h)
	_divider.position = Vector2(x + 8, start + heading_h + gap * 0.5 - 4)
	_divider.size = Vector2(w - 16, 6)
	_divider.queue_redraw()
	meta.position = Vector2(x, start + heading_h + gap)
	meta.size = Vector2(w, meta_h)
	scroll.position = Vector2(26,seam + 13)
	scroll.size = Vector2(size.x - 44, size.y - seam - 26)


func _draw_rule() -> void:
	var mid := _divider.size * 0.5
	for direction: int in [1,-1]:
		var edge := Vector2.RIGHT * direction
		_divider.draw_line(mid + edge*8, mid + edge*mid.x, LEAF.BRASS, 1.0, true)
	_divider.draw_colored_polygon([mid+Vector2.UP*5,mid+Vector2.RIGHT*4,mid+Vector2.DOWN*5,mid+Vector2.LEFT*4],LEAF.GOLD)
