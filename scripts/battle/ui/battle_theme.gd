extends RefCounted
class_name BattleTheme

const SLATE := Color("252c30")
const SLATE_LIGHT := Color("35434a")
const PAPER := Color("ece5d3")
const INK := Color("252828")
const TEXT := Color("f0e9d8")
const EDGE := Color("809194")
const MOVE := Color("a2d0e5")
const DANGER := Color("d18470")
const SELECTED := Color("d9c080")
const DETAIL_WIDTH := 346.0

static func panel(fill: Color = SLATE, edge: Color = EDGE, width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(3)
	return style

static func inspection_background() -> StyleBoxTexture:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.025, 0.055, 0.945, 0.975, 1.0])
	gradient.colors = PackedColorArray([
		Color(PAPER, 0.0), Color(PAPER, 0.5),
		Color(PAPER, 0.86), Color(PAPER, 0.86),
		Color(PAPER, 0.5), Color(PAPER, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.width = 256
	texture.height = 1
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2.RIGHT
	texture.gradient = gradient
	var style := StyleBoxTexture.new()
	style.texture = texture
	return style

static func create() -> Theme:
	var result := Theme.new()
	result.default_font_size = 16
	result.set_color("font_color", "Label", TEXT)
	result.set_color("default_color", "RichTextLabel", TEXT)
	result.set_stylebox("panel", "PanelContainer", panel())
	result.set_stylebox("panel", "PopupPanel", panel())
	result.set_stylebox("panel", "Panel", panel())
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := panel(SLATE_LIGHT if state in ["hover", "pressed"] else SLATE,
			SELECTED if state == "focus" else EDGE)
		style.content_margin_left = 8
		style.content_margin_right = 8
		style.content_margin_top = 4
		style.content_margin_bottom = 4
		result.set_stylebox(state, "Button", style)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		result.set_color(state, "Button", TEXT)
	result.set_color("font_disabled_color", "Button", Color("aab0ae"))
	return result

static func portrait_crop(texture: Texture2D) -> Texture2D:
	if texture == null: return null
	var extent := texture.get_size()
	var crop := minf(extent.x,extent.y) * 0.85
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(Vector2((extent.x-crop)*0.5,minf(extent.y-crop,extent.y*0.025)),Vector2(crop,crop))
	return atlas
