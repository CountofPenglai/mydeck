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
const DETAIL_WIDTH := 308.0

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

## 立绘原图全幅用于详情。小窗用同一方形取景，依次是焦点横纵比例和相对于短边的取景宽度。
const PORTRAIT_FOCUS := {
	"abyss_scale": Vector3(.44, .31, .84),
	"bandit_blade": Vector3(.54, .245, .68),
	"bandit_bow": Vector3(.49, .25, .69),
	"fish_champion": Vector3(.56, .338, .82),
	"fish_guard": Vector3(.51, .333, .80),
	"fish_hunter": Vector3(.443, .32, .81),
	"fish_priest": Vector3(.59, .27, .72),
	"harpoon_fish": Vector3(.55, .265, .79),
	"hungry_fish": Vector3(.505, .357, .81),
	"phalanx": Vector3(.54, .368, .78),
	"sunken_anchor": Vector3(.565, .298, .80),
	"fortress_crossbow": Vector3(.61, .36, .71),
	"mural/holy_bastion_commander": Vector3(.5, .282, .59),
	"mural/siege_hammer": Vector3(.516, .313, .66),
	"mural/siege_shield": Vector3(.49, .278, .69),
	"mural/siege_bomber": Vector3(.435, .273, .73),
	"mural/gray_shield_guard": Vector3(.4, .283, .67),
	"mural/punishment_knight": Vector3(.39, .348, .68),
	"mural/punishment_knight_broken": Vector3(.39, .348, .68),
	"holy_spearman": Vector3(.545, .27, .69),
	"holy_spearman_bloom": Vector3(.545, .27, .69),
	"spectral_knight": Vector3(.376, .24, .72),
	"standard_bearer": Vector3(.45, .297, .68),
	"standard_bearer_sword": Vector3(.405, .33, .68),
	"gray_bastion_paladin": Vector3(.51, .206, .61),
	"military_god_remains": Vector3(.50, .292, .64),
	"field_priest": Vector3(.47, .255, .72),
}


static func portrait_frame(texture: Texture2D) -> Rect2:
	var extent := texture.get_size()
	var key := texture.resource_path.get_file().trim_suffix("_portrait.png")
	if texture.resource_path.contains("/mural/"):
		key = "mural/" + key
	var focus: Vector3 = PORTRAIT_FOCUS.get(key, Vector3(.5, 0, .85))
	var size := Vector2.ONE * minf(extent.x, extent.y) * focus.z
	var origin := Vector2(focus.x, focus.y) * extent - size * .5
	if focus.y == 0:
		origin.y = extent.y * .025
	return Rect2(origin.clamp(Vector2.ZERO, extent - size), size)


static func portrait_crop(texture: Texture2D) -> Texture2D:
	if texture == null: return null
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = portrait_frame(texture)
	return atlas
