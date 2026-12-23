extends RefCounted
class_name BattleTheme

const SLATE := Color("17262a")
const SLATE_LIGHT := Color("34433e")
const PAPER := Color("ece5d3")
const INK := Color("252828")
const TEXT := Color("f0e9d8")
const EDGE := Color("a18d65")
const MOVE := Color("a2d0e5")
const DANGER := Color("d18470")
const SELECTED := Color("edc276")
const DETAIL_WIDTH := 346.0

static func panel(fill: Color = SLATE, edge: Color = EDGE, width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(3)
	return style

static func create() -> Theme:
	var result := MenuTheme.create_theme(true)
	result.set_stylebox("panel", "PanelContainer", panel())
	result.set_stylebox("panel", "PopupPanel", panel())
	result.set_stylebox("panel", "Panel", panel())
	return result

static func portrait_crop(texture: Texture2D) -> Texture2D:
	if texture == null: return null
	var extent := texture.get_size()
	var crop := minf(extent.x,extent.y) * 0.85
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(Vector2((extent.x-crop)*0.5,minf(extent.y-crop,extent.y*0.025)),Vector2(crop,crop))
	return atlas
