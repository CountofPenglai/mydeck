extends Control
class_name InspectionLeaf

## A non-interactive backing for the three inspection views. The owner places
## the seam between the stationary title/art and the scrolling rules.
const PAPER := preload("res://assets/art/ui/battle_hud/rag_paper.png")
const CLOTH := preload("res://assets/art/ui/battle_hud/bookcloth.png")
const GOLD := Color("d5ac6e")
const TITLE := Color("ffe4a8")
const INK := Color("2c221d")
const OXIDE := Color("753922")
const JADE := Color("1b514b")
const BRASS := Color("9a7142")
const WIDTH := BattleTheme.DETAIL_WIDTH
var seam := 96.0
var footer := 0.0


func _init() -> void:
	name = "FadedBackdrop"
	mouse_filter = MOUSE_FILTER_IGNORE
	var fade := ShaderMaterial.new()
	fade.shader = preload("res://scripts/folio/inspection_fade.gdshader")
	material = fade
	resized.connect(func() -> void:
		fade.set_shader_parameter("page_width", size.x)
		queue_redraw()
	)


func divide(at: float, foot := 0.0) -> void:
	seam = roundf(at)
	footer = foot
	queue_redraw()


func _draw() -> void:
	if size.x < 80 or size.y < 80:
		return
	var w := size.x
	var y := minf(size.y, seam)
	var end := size.y - footer
	var cloth := Rect2(0, 0, w, y)
	draw_rect(cloth, Color("0b1d21ed"))
	draw_texture_rect(CLOTH, cloth, true, Color(0.31,0.60,0.68,0.36))
	if end > y:
		var paper := Rect2(0, y, w, end - y)
		draw_texture_rect(PAPER, paper, false, Color(1.12,1.12,1.12,0.94))
		draw_rect(paper, Color("fff1cf32"))
		for edge in [13.0, w - 13.0]:
			draw_line(Vector2(edge,y+5), Vector2(edge,end-6), Color("87582682"))
		if footer > 0:
			draw_rect(Rect2(0, end, w, footer), Color("14272bf9"))
			draw_line(Vector2(6,end), Vector2(w-6,end), GOLD)
		for i in range(3):
			draw_line(Vector2(4,y+i), Vector2(w-4,y+i), [Color("704627"), GOLD, Color("694125")][i])
		_gem(Vector2(w/2,y+1), 7, Color("64422a"))
		_gem(Vector2(w/2,y+1), 4.5, TITLE)
	for side: int in [-1, 1]:
		var start := Vector2(11 if side == 1 else w-11, 5)
		var x := Vector2.RIGHT * side
		var down := Vector2.DOWN
		draw_line(start + x*8, start + x*(w/2-11), Color("b48c53"))
		draw_polyline([start + down*(y-8), start + down*8, start + x*8, start + x*28], GOLD, 1.0, true)
		_gem(start + x*2.5 + down*2.5, 2.5, GOLD)
		if end > y:
			var corner := Vector2(start.x + 2 * side, end-7)
			draw_polyline([corner-down*12,corner-down*6,corner+x*6,corner+x*26], BRASS, 1.0,true)
			draw_line(corner,corner+x*(w/2-13), Color("81522c80"))


func _gem(p: Vector2, r: float, tint: Color) -> void:
	draw_colored_polygon([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r], tint)


static func scrollbar(scroll: ScrollContainer) -> void:
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.mouse_force_pass_scroll_events = false
	scroll.mouse_filter = MOUSE_FILTER_STOP
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 10
	for style_name: String in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var track := style_name == "scroll"
		var fill := Color("7649293a") if track else (BRASS if style_name == "grabber" else OXIDE)
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.set_corner_radius_all(2)
		style.set_content_margin_all(5)
		style.expand_margin_left = -4 if track else -2
		style.expand_margin_right = style.expand_margin_left
		bar.add_theme_stylebox_override(style_name, style)


static func small_button(button: Button) -> void:
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", TITLE)
	for state in ["normal", "hover", "pressed"]:
		var style := MenuTheme.box(Color("203539") if state == "normal" else Color("63452e"), BRASS if state == "normal" else GOLD)
		style.set_content_margin_all(3)
		style.content_margin_left = 6
		style.content_margin_right = 6
		button.add_theme_stylebox_override(state, style)


static func disclosure(button: Button) -> void:
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", OXIDE)
	button.add_theme_color_override("font_hover_color", JADE)
	button.add_theme_color_override("font_pressed_color", INK)
	for key in ["normal", "hover", "pressed", "focus"]:
		var rule_style := StyleBoxFlat.new()
		rule_style.bg_color = Color("86542208") if key == "normal" else Color("91572221")
		rule_style.border_color = BRASS
		rule_style.border_width_bottom = 1
		rule_style.set_content_margin_all(3)
		rule_style.content_margin_left = 8
		rule_style.content_margin_right = 8
		button.add_theme_stylebox_override(key, rule_style)


static func paper_label(label: Label, font_size := 16, ink := INK) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_constant_override("line_spacing", 3)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = MOUSE_FILTER_IGNORE


static func rule() -> Control:
	var line := Control.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.custom_minimum_size.y = 5
	line.draw.connect(func() -> void:
		var mid := Vector2(0, 2)
		line.draw_line(mid,Vector2(line.size.x,2),Color("87582673"))
		line.draw_colored_polygon([Vector2(0,2),Vector2(3,-1),Vector2(6,2),Vector2(3,5)], OXIDE)
	)
	return line


## The phase mark is shared by the expedition journal, in-battle list and rewards.
static func curse_entry(curse: CurseInstance) -> PanelContainer:
	return curse_note(curse.get_state_label(), curse.get_summary(), curse.definition.get_description_for_state(curse.state))


static func curse_note(phase: String, caption: String, body: String) -> PanelContainer:
	var note := PanelContainer.new()
	var paper := StyleBoxTexture.new()
	paper.texture = PAPER
	paper.set_content_margin_all(13)
	paper.content_margin_left = 19
	paper.content_margin_right = 19
	note.add_theme_stylebox_override("panel", paper)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	note.add_child(row)
	var seal := MenuTheme.label(phase, 24)
	seal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal.size_flags_vertical = SIZE_SHRINK_CENTER
	seal.custom_minimum_size = Vector2(42, 42)
	seal.add_theme_color_override("font_color", Color("ffe7b0"))
	var stamp := StyleBoxFlat.new()
	stamp.bg_color = Color("813823") if phase == "业" else JADE
	stamp.border_color = BRASS
	stamp.set_border_width_all(2)
	stamp.set_corner_radius_all(4)
	seal.add_theme_stylebox_override("normal", stamp)
	row.add_child(seal)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(text)
	var heading := MenuTheme.label(caption, 18)
	paper_label(heading, 18, OXIDE)
	heading.add_theme_font_override("font", MenuTheme.titles())
	text.add_child(heading)
	var effect := MenuTheme.label(body, 16)
	paper_label(effect)
	text.add_child(effect)
	return note


## Presentation only. The original text stays accessible to tools, and labels,
## custom names or square brackets in game text cannot inject rich-text tags.
class Paragraph extends MarginContainer:
	static var _accent := RegEx.create_from_string(
		"【[^】\\n]+】|双手武器|持盾|余势|法力共鸣|连击|终势|架势|晨光指引|月影化形|[+×−-]?[0-9]+(?:[.][0-9]+)?(?: *AP| *[点格层张次%])?|护甲|眩晕")
	var _copy := RichTextLabel.new()
	var text := "":
		set(value):
			if value != text:
				text = value
				_typeset()


	func _init() -> void:
		size_flags_horizontal = SIZE_EXPAND_FILL
		mouse_filter = MOUSE_FILTER_IGNORE
		_copy.mouse_filter = MOUSE_FILTER_IGNORE
		_copy.fit_content = true
		_copy.scroll_active = false
		_copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_copy.add_theme_font_size_override("normal_font_size", 16)
		_copy.add_theme_constant_override("line_separation", 5)
		_copy.add_theme_color_override("default_color", INK)
		add_child(_copy)


	func _typeset() -> void:
		_copy.clear()
		var pos := 0
		for hit in _accent.search_all(text):
			_copy.add_text(text.substr(pos, hit.get_start() - pos))
			var token := hit.get_string()
			_copy.push_color(OXIDE if token.unicode_at(0) < 128 else JADE)
			_copy.add_text(token)
			_copy.pop()
			pos = hit.get_end()
		_copy.add_text(text.substr(pos))
