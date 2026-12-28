extends Control
class_name InspectionLeaf

## 详情共用的装帧。纹样只占边缘，正文和滚动条保留固定的安全区。
const MURAL := preload("res://assets/art/ui/folio/threshold.webp")
const CLOTH := preload("res://assets/art/ui/battle_hud/bookcloth.png")
const GOLD := Color("d4ad70")
const TITLE := Color("ffe2a4")
const INK := Color("f4ead5")
const MUTED := Color("c7c4af")
const JADE := Color("9edaca")
const BRASS := Color("a38054")
const OXIDE := Color("753922")
const EMBER := Color("ffa58a")
const WIDTH := BattleTheme.DETAIL_WIDTH
const MARGIN := 22
const BAR := 10
static var _reading_fonts: Dictionary[int, SystemFont] = {}
var seam := 96.0
var footer := 0.0


## 正文与数值使用同一黑体家族，宋体留给专名和小标题。
static func reading(weight := 400) -> Font:
	if not _reading_fonts.has(weight):
		var face := SystemFont.new()
		face.font_names = PackedStringArray(["PingFang SC", "Microsoft YaHei", "Noto Sans CJK SC", "Source Han Sans SC", "Hiragino Sans GB", "DejaVu Sans"])
		face.font_weight = weight
		_reading_fonts[weight] = face
	return _reading_fonts[weight]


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
	var bottom := size.y - footer
	var field := Rect2(Vector2.ZERO, size)
	draw_rect(field, Color("0d1d20f2"))
	draw_texture_rect(CLOTH, field, true, Color(0.38, 0.63, 0.72, 0.19))
	# 日轮和云纹只在页眉露出。标题一侧压暗，避免图形与小字争夺对比度。
	var sky := Rect2(0, 0, w, y)
	var src := MURAL.get_size()
	var region := Rect2(Vector2(0.18, 0.0) * src, Vector2(0.82, 0.82) * src)
	draw_texture_rect_region(MURAL, sky, region, Color(1, 0.92, 0.82, 0.36))
	var shade := Color("0f1e22d5")
	draw_polygon([Vector2.ZERO, Vector2(w, 0), sky.end, Vector2(0, y)],
		[Color("13232736"), Color("17191d59"), shade, Color("101d228e")])
	if bottom - y > 76:
		_draw_horizon(w, bottom)
	if footer > 0:
		draw_rect(Rect2(0, bottom, w, footer), Color("0c191de8"))
		draw_line(Vector2(12, bottom), Vector2(w - 12, bottom), BRASS)
	for dx: int in [-1, 1]:
		var across := Vector2.RIGHT * dx
		var start := Vector2(9 if dx == 1 else w - 9, 0)
		draw_line(start + Vector2.DOWN * 17, start + Vector2.DOWN * (size.y - 17), BRASS)
		draw_line(start + across * 3 + Vector2.DOWN * 23, start + across * 3 + Vector2.DOWN * (size.y - 23), Color("c9a26547"))
		for dy: int in [-1, 1]:
			var p := start + Vector2.DOWN * (5.0 if dy == 1 else size.y - 5)
			var along := Vector2.DOWN * dy
			draw_polyline([p + along * 24, p + along * 12, p + across * 12, p + across * (w / 2 - 9)], GOLD, 1.0, true)
			draw_polyline([p + along * 18 + across * 3, p + along * 13 + across * 3, p + across * 13 + along * 3, p + across * 40 + along * 3], Color("b4915896"), 1, true)
			_gem(p + across * 4 + along * 4, 3, GOLD)
			_gem(p + across * 21 + along * 3, 2, GOLD)
		var pin := Vector2(w * 0.5, y)
		draw_line(pin + across * 7, pin + across * (w * 0.5 - 9), Color("0b1216"), 5.0)
		draw_line(pin + across * 6, pin + across * (w * 0.5 - 9), GOLD, 1.4)
		draw_colored_polygon([pin + across * 6, pin + across * 19 + Vector2.UP * 3, pin + across * 56, pin + across * 19 + Vector2.DOWN * 3], BRASS)
		_gem(pin + across * 19, 2.2, TITLE)
		_gem(start + Vector2.DOWN * y, 4, GOLD)
	var middle := Vector2(w * 0.5, y)
	_gem(middle, 9, Color("101a1c"))
	_gem(middle, 7.5, GOLD)
	_gem(middle, 5.5, Color("873e2a"))
	_gem(middle, 2.8, TITLE)


## 页脚的黄昏印记在短页上可见，长文从它上方滚过。
func _draw_horizon(w: float, bottom: float) -> void:
	var p := Vector2(w * 0.5, bottom - 21)
	var tint := Color("e6b56818")
	for i in 10:
		var dir := Vector2.UP.rotated((i - 4.5) * PI / 10)
		draw_line(p + dir * 28, p + dir * (48 if i in [2, 4, 5, 7] else 38), tint, 1.2, true)
	draw_arc(p, 24, PI, TAU, 42, tint, 3, true)
	draw_arc(p, 17, PI, TAU, 38, tint, 1, true)
	for side: int in [-1, 1]:
		var h := Vector2.RIGHT * side
		draw_polyline([p, p + h * 42, p + h * 56 + Vector2.UP * 4, p + h * 76 + Vector2.UP * 4, p + h * 92], tint, 1.3, true)
		draw_line(p + h * 6 + Vector2.DOWN * 4, p + h * 52 + Vector2.DOWN * 4, tint)
		draw_line(p + h * 2 + Vector2.DOWN * 8, p + h * 22 + Vector2.DOWN * 8, tint)


func _gem(p: Vector2, r: float, tint: Color) -> void:
	draw_colored_polygon([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r], tint)


static func scrollbar(scroll: ScrollContainer) -> void:
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.mouse_force_pass_scroll_events = false
	scroll.mouse_filter = MOUSE_FILTER_STOP
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = BAR
	for style_name: String in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var track := style_name == "scroll"
		var fill := Color("cead7033") if track else (BRASS if style_name == "grabber" else TITLE)
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.set_corner_radius_all(2)
		style.set_content_margin_all(5)
		style.expand_margin_left = -4 if track else -2
		style.expand_margin_right = style.expand_margin_left
		bar.add_theme_stylebox_override(style_name, style)


static func small_button(button: Button) -> void:
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_override("font", reading(500))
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
	button.size_flags_horizontal = Control.SIZE_FILL
	button.add_theme_font_override("font", MenuTheme.titles())
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", GOLD)
	button.add_theme_color_override("font_hover_color", TITLE)
	button.add_theme_color_override("font_pressed_color", INK)
	for key in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("c7a6760d") if key == "normal" else Color("be904a36")
		style.border_color = Color("c397575c")
		style.border_width_bottom = 1
		style.border_width_top = 1
		style.set_content_margin_all(4)
		button.add_theme_stylebox_override(key, style)
	button.draw.connect(func() -> void:
		for edge in [13.0, button.size.x - 13]:
			var p := Vector2(edge, roundf(button.size.y * 0.5))
			button.draw_colored_polygon([p + Vector2.UP * 4, p + Vector2.RIGHT * 3, p + Vector2.DOWN * 4, p + Vector2.LEFT * 3], BRASS)
	)


## 目标、射程与战斗中的临时变化分开，边上的图标不占用正文字宽。
static func strip(label: Label, accent: Color, left := 10) -> void:
	paper_label(label, 15, accent)
	var band := StyleBoxFlat.new()
	band.bg_color = Color(accent, 0.075)
	band.border_color = Color(accent, 0.7)
	band.border_width_left = 2
	band.set_content_margin_all(5)
	band.content_margin_left = left
	band.content_margin_right = 7
	label.add_theme_stylebox_override("normal", band)


static func target_mark(canvas: CanvasItem, p: Vector2) -> void:
	canvas.draw_arc(p, 6.5, 0, TAU, 24, GOLD, 1.2, true)
	canvas.draw_circle(p, 2.3, TITLE, true, -1, true)
	for axis in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		canvas.draw_line(p + axis * 5, p + axis * 9, GOLD, 1.5, true)


static func paper_label(label: Label, font_size := 16, ink := INK) -> void:
	label.add_theme_font_override("font", reading())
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
		line.draw_line(mid,Vector2(line.size.x,2),Color("c9a36872"))
		line.draw_colored_polygon([Vector2(0,2),Vector2(3,-1),Vector2(6,2),Vector2(3,5)], GOLD)
	)
	return line


## The phase mark is shared by the expedition journal, in-battle list and rewards.
static func curse_entry(curse: CurseInstance) -> PanelContainer:
	return curse_note(curse.get_state_label(), curse.get_summary(), curse.definition.get_description_for_state(curse.state))


static func curse_note(phase: String, caption: String, body: String) -> PanelContainer:
	var note := PanelContainer.new()
	var paper := BattleTheme.panel(Color("17292b"), BRASS)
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
	stamp.bg_color = Color("813823") if phase == "业" else Color("24564d")
	stamp.border_color = BRASS
	stamp.set_border_width_all(2)
	stamp.set_corner_radius_all(4)
	seal.add_theme_stylebox_override("normal", stamp)
	row.add_child(seal)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(text)
	var heading := MenuTheme.label(caption, 18)
	paper_label(heading, 18, TITLE)
	heading.add_theme_font_override("font", MenuTheme.titles())
	text.add_child(heading)
	var effect := MenuTheme.label(body, 16)
	paper_label(effect)
	text.add_child(effect)
	return note


## Presentation only. The original text stays accessible to tools, and labels,
## custom names or square brackets in game text cannot inject rich-text tags.
class Paragraph extends MarginContainer:
	static var _line_break := RegEx.create_from_string("。(?:[ 　]*)(?=(?:终势|持盾|双手武器|法力共鸣|连击|余势|架势)[　：])")
	static var _number_gap := RegEx.create_from_string("(?<=\\p{Han})(?=[+×−-]?[0-9])|(?<=[0-9])(?=\\p{Han})")
	static var _numeric_mark := RegEx.create_from_string("【([+×−-]?[0-9]+)】")
	static var _accent := RegEx.create_from_string(
		"(?m)(^[\\p{Han}]{1,9}(?=　|：))|【[^】\\n]+】|双手武器|持盾|余势|法力共鸣|连击|终势|架势|晨光指引|月影化形|([+×−-]?[0-9]+(?:[.][0-9]+)?(?: *AP|[ \u2009]*[点格层张次%])?)|护甲|眩晕|([＋+]?(?:武器|力量|敏捷|智力|固定|神圣)伤害|武器(?:打击|攻击)?)")
	var _copy := RichTextLabel.new()
	var text := "":
		set(value):
			if value != text:
				text = value
				_typeset()


	func _init(spacing := 5) -> void:
		size_flags_horizontal = SIZE_EXPAND_FILL
		mouse_filter = MOUSE_FILTER_IGNORE
		_copy.mouse_filter = MOUSE_FILTER_IGNORE
		_copy.fit_content = true
		_copy.scroll_active = false
		_copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_copy.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		_copy.add_theme_font_override("normal_font", InspectionLeaf.reading())
		_copy.add_theme_font_size_override("normal_font_size", 16)
		_copy.add_theme_constant_override("paragraph_separation", spacing)
		_copy.add_theme_constant_override("line_separation", 3)
		_copy.add_theme_color_override("default_color", INK)
		add_child(_copy)


	func _typeset() -> void:
		_copy.clear()
		var pos := 0
		# 只调整字排，正文、裁定和关键词仍来自原始数据。显式换段使用段距。
		var copy := _line_break.sub(text.replace("\n\n", "\n"), "。\n", true)
		copy = _numeric_mark.sub(copy, "$1", true)
		copy = _number_gap.sub(copy, "\u2009", true)
		for hit in _accent.search_all(copy):
			_copy.add_text(copy.substr(pos, hit.get_start() - pos))
			var token := hit.get_string()
			pos = hit.get_end()
			if hit.get_start(3) >= 0:
				# 普通名词只处理断行，避免「武器打击」的末字单独占一行。
				var before := "\u2060" if token.left(1) in ["＋", "+"] else ""
				_copy.add_text(before + "\u2060".join(token.split("")))
				continue
			var heading := hit.get_start(1) >= 0
			var number := hit.get_start(2) >= 0
			_copy.push_font(InspectionLeaf.reading(600 if number else 500))
			_copy.push_color(TITLE if number else JADE)
			if heading:
				_copy.push_bgcolor(Color("467e724f"))
			if number:
				# 不让 CJK 断行把「12 点」的量词挤到下一行。
				if token.right(1) in ["点", "格", "层", "张", "次", "%"]:
					token = token.left(-1).strip_edges().trim_suffix("\u2009") + "\u2060" + token.right(1)
				token = token.replace(" ", "\u00a0")
			elif token.length() <= 9:
				# 短关键词和条件名完整换行，例如「【冲锋】」。
				token = "\u2060".join(token.split(""))
			_copy.add_text(token)
			if heading:
				_copy.pop()
			_copy.pop()
			_copy.pop()
		_copy.add_text(copy.substr(pos))
