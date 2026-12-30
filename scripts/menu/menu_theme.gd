extends RefCounted
class_name MenuTheme

const PAPER := preload("res://assets/art/adventure/hex_tiles/parchment_base.png")
const INK := Color("f5e6c8")
const MUTED := Color("c2b999")
const ACCENT := Color("edc276")
const DARK := Color("111e22")
const LINE := Color("866f4d")
const DEEP := Color("17262af7")
const HOVER := Color("39443e")
const PRESSED := Color("53422b")
const PORTRAITS := [
	preload("res://assets/art/portraits/warrior_alan_portrait.png"),
	preload("res://assets/art/ui/folio/lina.webp"),
	preload("res://assets/art/ui/folio/mira.webp"),
]
const PLATES := [
	preload("res://assets/art/ui/folio/threshold.webp"),
	preload("res://assets/art/ui/folio/crescent.webp"),
	preload("res://assets/art/ui/folio/bastion.webp"),
]
static var _titles: SystemFont
static var _body: Dictionary[int, SystemFont] = {}
static var _numbers: SystemFont


static func bust_for(hero: CharacterState) -> Texture2D:
	# Use the dated portraits for small tokens only. Character details retain
	# the original full painting, including Moonlight.
	var index := AdventureSessionService.HERO_PATHS.find(hero.adventure_source_path)
	if index < 0 and hero.character_data != null:
		match hero.character_data.portrait:
			preload("res://assets/art/portraits/ranger_lina_portrait.png"):
				index = 1
			preload("res://assets/art/portraits/druid_mira_moonlight.png"):
				index = 2
	return PORTRAITS[index] if index >= 0 else hero.character_data.portrait


static func titles() -> Font:
	if _titles == null:
		_titles = SystemFont.new()
		_titles.font_names = PackedStringArray(["Songti SC", "STSong", "Noto Serif CJK SC", "SimSun", "DejaVu Serif"])
		_titles.font_weight = 700
		_titles.fallbacks = [reading(600)]
	return _titles


## 界面正文和按钮共用黑体，较重的字重只用于短标签。
static func reading(weight := 400) -> Font:
	if not _body.has(weight):
		var face := SystemFont.new()
		face.font_names = PackedStringArray(["PingFang SC", "Microsoft YaHei", "Noto Sans CJK SC", "Source Han Sans SC", "Hiragino Sans GB", "DejaVu Sans"])
		face.font_weight = weight
		_body[weight] = face
	return _body[weight]


## 用同一字面量取和绘制价格、伤害、步数与 AP。中文单位由正文字体补齐。
static func numbers() -> Font:
	if _numbers == null:
		_numbers = SystemFont.new()
		_numbers.font_names = PackedStringArray(["Avenir Next", "Bahnschrift", "Noto Sans", "DejaVu Sans"])
		_numbers.font_weight = 700
		_numbers.fallbacks = [reading(600)]
	return _numbers


static func create_theme(compact := false) -> Theme:
	var result := Theme.new()
	result.default_font = reading()
	for type in ["Button", "CheckButton", "CheckBox", "OptionButton", "MenuButton", "TabBar"]:
		result.set_font("font", type, reading(600))
	result.default_font_size = 16 if compact else 18
	for type in ["Label", "RichTextLabel", "Button", "OptionButton", "LineEdit", "CheckButton", "PopupMenu", "CheckBox"]:
		result.set_color("font_color", type, INK)
		for state in ["hover", "focus", "pressed", "hover_pressed"]:
			result.set_color("font_" + state + "_color", type, Color("ffe6a8"))
		result.set_color("font_disabled_color", type, Color("8f9589"))
	for type in ["Button", "OptionButton", "LineEdit"]:
		var styles := {
			"normal": box(DARK if type == "LineEdit" else Color("233539"), LINE),
			"hover": box(HOVER, ACCENT),
			"pressed": box(PRESSED, ACCENT),
			"disabled": box(Color("1c292c"), Color("45504b")),
			"focus": box(Color.TRANSPARENT, ACCENT),
		}
		for state in styles:
			var style: StyleBoxFlat = styles[state]
			style.set_content_margin_all(4 if compact else 8)
			style.content_margin_left = 8 if compact else 16
			style.content_margin_right = style.content_margin_left
			if type == "OptionButton":
				style.content_margin_right += 16
			result.set_stylebox(state, type, style)
	result.set_color("caret_color", "LineEdit", INK)
	result.set_color("font_placeholder_color", "LineEdit", MUTED)
	result.set_color("default_color", "RichTextLabel", INK)
	for type in ["Panel", "PanelContainer", "PopupMenu", "AcceptDialog", "PopupPanel"]:
		var style := box(DEEP, LINE)
		if compact:
			style.set_content_margin_all(0)
		if type == "PopupMenu" or type == "AcceptDialog":
			style.bg_color.a = 1.0
			style.set_content_margin_all(10)
		result.set_stylebox("panel", type, style)
	result.set_stylebox("hover", "PopupMenu", box(HOVER, LINE))
	var line := StyleBoxLine.new()
	line.color = Color(LINE, 0.72)
	result.set_stylebox("separator", "HSeparator", line)
	for type in ["VScrollBar", "HScrollBar"]:
		for state in ["scroll","grabber","grabber_highlight","grabber_pressed"]:
			var color := DARK if state == "scroll" else (LINE if state == "grabber" else ACCENT)
			var track := box(color, DARK)
			track.set_content_margin_all(5)
			result.set_stylebox(state, type, track)
	result.set_constant("separation", "VBoxContainer", 6 if compact else 12)
	result.set_constant("separation", "HBoxContainer", 8 if compact else 16)
	return result


static func box(fill: Color, border: Color, width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(2)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style


static func background(parent: Control, chapter := 0) -> TextureRect:
	var texture := TextureRect.new()
	texture.texture = PLATES[clampi(chapter, 0, 2)]
	texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(texture)
	return texture


static func shade(parent: Control, opacity := 0.86) -> ColorRect:
	var veil := ColorRect.new()
	veil.color = Color(DARK, opacity)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(veil)
	return veil


static func margin(parent: Control, padding: int = 32) -> MarginContainer:
	var result := MarginContainer.new()
	result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		result.add_theme_constant_override("margin_" + edge, padding)
	parent.add_child(result)
	return result


static func label(text: String, font_size: int = 19) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", font_size)
	if font_size >= 23:
		result.add_theme_font_override("font", titles())
		result.add_theme_color_override("font_color", ACCENT)
	return result


static func button(text: String, node_name: String = "", audible := true) -> Button:
	var result := Button.new()
	result.text = text
	result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if audible:
		result.pressed.connect(FolioMotion.cue.bind(&"click"))
	if not node_name.is_empty():
		result.name = node_name
	result.custom_minimum_size.y = 46
	return result
