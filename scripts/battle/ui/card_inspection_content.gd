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
var _traits := ""
var _extra_tags := Label.new()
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
	meta.add_theme_font_override("font", LEAF.reading(500))
	meta.add_theme_font_size_override("font_size", 15)
	meta.add_theme_constant_override("line_spacing", 5)
	meta.add_theme_color_override("font_color", LEAF.INK)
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
	stack.add_theme_constant_override("separation", 10)
	scroll.add_child(stack)
	for entry in [[full_title,"FullTitleOverflow"], [facts,"BasicFacts"], [_extra_tags,"AdditionalTags"], [main_rules,"MainRules"], [runtime,"RuntimeChanges"], [detailed_rules,"DetailedRulings"]]:
		var label: Control = entry[0]
		label.name = entry[1]
		if label is Label:
			LEAF.paper_label(label)
		stack.add_child(label)
	LEAF.strip(facts, LEAF.TITLE, 35)
	facts.add_theme_font_override("font", LEAF.reading(500))
	facts.draw.connect(_draw_target)
	LEAF.paper_label(_extra_tags, 14, LEAF.JADE)
	_extra_tags.hide()
	LEAF.strip(runtime, LEAF.JADE)
	LEAF.strip(detailed_rules, LEAF.MUTED, 11)
	detailed_rules.add_theme_constant_override("line_spacing", 4)
	LEAF.paper_label(full_title, 19, LEAF.TITLE)
	full_title.add_theme_font_override("font", MenuTheme.titles())
	resized.connect(_layout)


func attach_rules_button(button: Button) -> void:
	rules_button = button
	button.reparent(stack)
	stack.move_child(button, stack.get_child_count() - 2)
	LEAF.disclosure(button)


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
	var show_ruling := expanded and not detailed_rules.visible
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
	_traits = sections.keywords
	meta.add_theme_color_override("font_color", LEAF.INK)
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
	_restore_scroll.call_deferred(0 if changed else previous, _serial, show_ruling)


func configure_action(model: Dictionary) -> void:
	_card = null
	_context.clear()
	title.tooltip_text = ""
	_heading = model.get("title", "移动")
	face.bind_action(_heading, model.get("art"), false, model.get("available", false))
	face.name_label.text = "基础行动"
	_traits = ""
	meta.text = model.get("subtitle", "基础行动")
	meta.add_theme_color_override("font_color", BattleTheme.MOVE)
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


func _restore_scroll(value: int, serial: int, show_ruling := false) -> void:
	if not is_inside_tree() or serial != _serial:
		return
	# An action and its follow-up preview can be bound in the same frame.
	var frame := get_tree().process_frame
	if frame.is_connected(_apply_scroll):
		frame.disconnect(_apply_scroll)
	frame.connect(_apply_scroll.bind(value, serial, show_ruling), CONNECT_ONE_SHOT)


func _apply_scroll(value: int, serial: int, show_ruling: bool) -> void:
	if not is_inside_tree() or serial != _serial:
		return
	# 展开时让裁定首段进入视野，仍能看到收起按钮。普通刷新不干预阅读位置。
	if show_ruling and detailed_rules.visible:
		var end := detailed_rules.position.y + minf(82, detailed_rules.size.y)
		value = maxi(value, ceili(end - scroll.size.y))
	scroll.scroll_vertical = value


func _layout() -> void:
	if size.x < 260 or size.y < 260:
		return
	# 固定的卡面及标题栏，至少留 144 px 给效果。双面牌留出一行翻面入口。
	var controls := pin_button.visible or close_button.visible
	var compact := controls and face_button.visible
	var seam := clampf(roundf(size.y * 0.47), 211 if compact else 190, 224)
	seam = minf(seam, size.y - 172)
	_page.divide(seam)
	var h := floorf(minf(184, seam - 30) / 4.0) * 4
	face.set_face_size(Vector2(h * 0.75, h), false)
	face.position = Vector2(LEAF.MARGIN, floorf((seam - h) * 0.5))
	var x := face.position.x + face.size.x + 12
	var w := size.x - x - LEAF.MARGIN
	var center := floorf(x + w * 0.5)
	pin_button.position = Vector2(center - 49, 15)
	pin_button.size = Vector2(60, 27)
	close_button.position = Vector2(center + 19 if pin_button.visible else size.x - 52, 15)
	close_button.size = Vector2(30, 27)
	var top := 47 if controls else 15
	var end := seam - (47 if face_button.visible else 15)
	face_button.position = Vector2(center - 49, seam - 42)
	face_button.size = Vector2(98, 28)

	var font := title.get_theme_font("font")
	var heading_size := 26
	for points in [26, 23, 20, 18]:
		heading_size = points
		if font.get_string_size(_heading, HORIZONTAL_ALIGNMENT_LEFT, -1, heading_size).x <= w:
			break
	var length := font.get_string_size(_heading, HORIZONTAL_ALIGNMENT_LEFT, -1, heading_size).x
	var line_h := ceili(font.get_height(heading_size))
	var overflow := length > w * 1.85 or (length > w and end - top < line_h * 2 + 39)
	var wrapped := length > w and not overflow
	full_title.text = _heading
	full_title.visible = overflow
	title.text = "卡牌详情" if overflow else _heading
	title.add_theme_font_size_override("font_size", heading_size)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrapped else TextServer.AUTOWRAP_OFF
	var heading_h := line_h * 2 + 4 if wrapped else line_h + 3
	var profession := meta.text.get_slice("\n", 0)
	var secondary := LEAF.reading(500)
	var secondary_size := 14 if secondary.get_string_size(profession, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x > w else 15
	meta.add_theme_font_size_override("font_size", secondary_size)
	meta.add_theme_constant_override("line_spacing", 3)
	var extra := secondary.get_string_size(_traits, HORIZONTAL_ALIGNMENT_LEFT, -1, secondary_size).x > w \
		or end - top < heading_h + secondary.get_height(secondary_size) * 2 + 15
	_extra_tags.text = _traits
	_extra_tags.visible = extra and not _traits.is_empty()
	meta.text = profession if extra or _traits.is_empty() else profession + "\n" + _traits
	var meta_h := meta.get_minimum_size().y
	var gap := clampf(end - top - heading_h - meta_h, 10, 17)
	var start := floorf(top + maxf(0.0, (end - top - heading_h - meta_h - gap) / 2))
	title.position = Vector2(x, start)
	title.size = Vector2(w, heading_h)
	_divider.position = Vector2(x + 7, start + heading_h + floorf(gap * 0.5) - 3)
	_divider.size = Vector2(w - 14, 6)
	_divider.queue_redraw()
	meta.position = Vector2(x, start + heading_h + gap)
	meta.size = Vector2(w, meta_h)
	scroll.position = Vector2(LEAF.MARGIN, seam + 14)
	scroll.size = Vector2(size.x - LEAF.MARGIN * 2 + LEAF.BAR - 2, size.y - seam - 28)


func _draw_target() -> void:
	var p := Vector2(17, roundf(facts.size.y * .5))
	if _card == null:
		BattleMapMarks.step(facts, p, EnemyIntentCategory.Type.APPROACH)
		return
	LEAF.target_mark(facts, p)


func _draw_rule() -> void:
	var mid := _divider.size * 0.5
	for direction: int in [1,-1]:
		var edge := Vector2.RIGHT * direction
		_divider.draw_line(mid + edge*8, mid + edge*mid.x, LEAF.BRASS, 1.0, true)
	_divider.draw_colored_polygon([mid+Vector2.UP*5,mid+Vector2.RIGHT*4,mid+Vector2.DOWN*5,mid+Vector2.LEFT*4],LEAF.GOLD)
