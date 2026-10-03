extends Control
class_name CardInspectionContent

signal pin_requested
signal close_requested
signal face_requested

const FACE := preload("res://scripts/battle/ui/card_face.gd")
const INK := BattleTheme.INK
var face := FACE.new()
var title := Label.new()
var pin_button := Button.new()
var close_button := Button.new()
var scroll := ScrollContainer.new()
var rules_background := Panel.new()
var stack := VBoxContainer.new()
var facts := Label.new()
var main_rules := Label.new()
var runtime := Label.new()
var full_title := Label.new()
var face_button := Button.new()
var rules_button: Button
var detailed_rules := Label.new()
var _card: CardData
var _context: Dictionary = {}
var _serial := 0


func _init() -> void:
	name = "CardInspectionContent"
	theme = BattleTheme.create()
	mouse_filter = Control.MOUSE_FILTER_PASS
	var backdrop := Panel.new()
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = BattleTheme.PAPER
	panel_style.border_color = BattleTheme.EDGE
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(5)
	backdrop.add_theme_stylebox_override("panel", panel_style)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.name = "FullCardTitle"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", INK)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)
	pin_button.text = "固定"
	pin_button.tooltip_text = "固定详情后可移动鼠标阅读；再次点击取消固定"
	pin_button.pressed.connect(func() -> void: pin_requested.emit())
	close_button.text = "×"
	close_button.tooltip_text = "关闭详情（Esc）"
	close_button.pressed.connect(func() -> void: close_requested.emit())
	for button in [pin_button, close_button]:
		button.add_theme_font_size_override("font_size", 14)
		add_child(button)
	face.name = "CardFace"
	add_child(face)
	rules_background.name = "RulesBackground"
	rules_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := StyleBoxFlat.new()
	paper.bg_color = BattleTheme.PAPER
	paper.border_color = BattleTheme.EDGE
	paper.set_border_width_all(1)
	rules_background.add_theme_stylebox_override("panel", paper)
	add_child(rules_background)
	scroll.name = "RulesScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.mouse_force_pass_scroll_events = false
	add_child(scroll)
	# A permanently allocated gutter prevents reflow when the text starts scrolling.
	var scrollbar := scroll.get_v_scroll_bar()
	scrollbar.custom_minimum_size.x = 12
	for style_name in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("c7c5b7") if style_name == "scroll" else Color("627075")
		style.content_margin_left = 6
		style.content_margin_right = 6
		scrollbar.add_theme_stylebox_override(style_name, style)
	stack.name = "RulesContent"
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 8)
	scroll.add_child(stack)
	for entry in [[full_title,"FullTitleOverflow"], [facts,"BasicFacts"], [main_rules,"MainRules"], [runtime,"RuntimeChanges"], [detailed_rules,"DetailedRulings"]]:
		var label: Label = entry[0]
		label.name = entry[1]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", INK)
		label.add_theme_constant_override("line_spacing", 2)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(label)
	facts.add_theme_font_size_override("font_size", 14)
	face_button.name = "InspectOtherFace"
	face_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	face_button.pressed.connect(func() -> void: face_requested.emit())
	stack.add_child(face_button)
	stack.move_child(face_button, 1)
	resized.connect(_layout)


func attach_rules_button(button: Button) -> void:
	rules_button = button
	button.reparent(stack)
	stack.move_child(button, stack.get_child_count() - 2)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func configure(card: CardData, context: Dictionary, expanded: bool) -> void:
	var changed: bool = _card != card or _context.get("druid_orientation", -1) != context.get("druid_orientation", -1)
	var previous_scroll := scroll.scroll_vertical
	# A regular refresh may configure the same card again before deferred layout
	# restoration. Clear the old reading position now so it cannot supersede reset.
	if changed:
		scroll.scroll_vertical = 0
	_card = card
	_context = context.duplicate()
	title.text = card.get_display_name_for_context(context)
	face.bind_card(card, context)
	var sections := RulesTextFormatter.card_sections(card, context)
	facts.text = sections.facts
	main_rules.text = sections.body
	runtime.text = sections.runtime
	runtime.visible = not runtime.text.is_empty()
	face_button.visible = card.is_druid_dual_card
	face_button.text = "返回当前牌面" if context.has("inspection_orientation") else "查看另一牌面（只读）"
	detailed_rules.text = card.get_resolution_rules_for_context(context) if expanded else ""
	detailed_rules.visible = expanded and not detailed_rules.text.is_empty()
	_layout()
	_serial += 1
	_restore_scroll.call_deferred(0 if changed else previous_scroll, _serial)


func configure_action(model: Dictionary) -> void:
	_card = null
	_context.clear()
	title.text = model.get("title", "移动")
	face.bind_action(title.text, model.get("art"), false, model.get("available", false))
	facts.text = model.get("subtitle", "基础操作 · 选择落点后支付实际 AP")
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


func _restore_scroll(value: int, serial: int) -> void:
	if not is_inside_tree() or serial != _serial:
		return
	await get_tree().process_frame
	if is_inside_tree() and serial == _serial:
		scroll.scroll_vertical = value


func _layout() -> void:
	if size.x < 100 or size.y < 100:
		return
	var width := size.x - 32
	title.position = Vector2(16,12)
	title.size.x = maxf(40, width - 96)
	if _card != null:
		title.text = _card.get_display_name_for_context(_context)
	var title_height := maxf(36, title.get_minimum_size().y)
	full_title.text = title.text
	full_title.visible = title_height > 76
	if full_title.visible:
		title.text = "卡牌详情"
		title_height = 36
	title.size.y = title_height
	pin_button.position = Vector2(size.x - 106,12)
	pin_button.size = Vector2(54,32)
	close_button.position = Vector2(size.x - 48,12)
	close_button.size = Vector2(32,32)
	var preferred_height := clampf((size.y - 424) * 48.0 / 256.0 + 192, 192, 240)
	var card_height := floorf(minf(preferred_height, size.y - 24 - title_height - 20 - 144) / 4) * 4
	card_height = maxf(160, card_height)
	face.set_face_size(Vector2(card_height * 0.75, card_height), false)
	face.position = Vector2((size.x - face.size.x) / 2, 12 + title_height + 8)
	var rules_top := face.position.y + face.size.y + 12
	rules_background.position = Vector2(16,rules_top)
	rules_background.size = Vector2(width,maxf(1,size.y - 12 - rules_top))
	scroll.position = Vector2(28,rules_top)
	scroll.size = Vector2(width - 24,rules_background.size.y)
