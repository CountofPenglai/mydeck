extends Control
class_name BattleCardFace

const INK := BattleTheme.INK
const PAPER := BattleTheme.PAPER
const EDGE := BattleTheme.EDGE
const FOLIO_PAPER := preload("res://scenes/ui/battle/folio_paper.tres")

var background := Panel.new()
var frame := Panel.new()
var artwork := TextureRect.new()
var safe_area := Control.new()
var name_label := Label.new()
var cost_label := Label.new()
var state_label := Label.new()
var name_band := Panel.new()
var _compact := true
var _border := StyleBoxFlat.new()
var _resting_edge := EDGE
var _hand_paper := false
var _engraving: Control
var rarity := -1


func _init(hand_paper: bool = false) -> void:
	cost_label.add_theme_font_override("font", MenuTheme.numbers())
	_hand_paper = hand_paper
	if hand_paper:
		_resting_edge = Color.TRANSPARENT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.name = "Background"
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.set_corner_radius_all(5)
	background.add_theme_stylebox_override("panel", FOLIO_PAPER if hand_paper else paper)
	add_child(background)
	artwork.name = "ArtworkViewport"
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if hand_paper else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	artwork.clip_contents = true
	if hand_paper:
		artwork.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(artwork)
	frame.name = "Frame"
	_border.bg_color = Color.TRANSPARENT
	_border.border_color = _resting_edge
	_border.set_border_width_all(2 if hand_paper else 1)
	_border.set_corner_radius_all(5)
	frame.add_theme_stylebox_override("panel", _border)
	add_child(frame)
	name_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_band.add_theme_stylebox_override("panel", BattleTheme.panel(PAPER, Color.TRANSPARENT, 0))
	add_child(name_band)
	if hand_paper:
		_engraving = Control.new()
		_engraving.name = "EngravedRim"
		_engraving.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_engraving)
		_engraving.draw.connect(_draw_hand_engraving)
	safe_area.name = "ContentSafeArea"
	add_child(safe_area)
	for entry in [[name_label, "NameLabel"], [cost_label, "CostLabel"], [state_label, "StateLabel"]]:
		var label: Label = entry[0]
		label.name = entry[1]
		label.add_theme_color_override("font_color", INK)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		safe_area.add_child(label)
	if hand_paper:
		name_label.theme_type_variation = &"FolioHeading"
		name_label.add_theme_font_override("font", MenuTheme.titles())
		name_label.add_theme_constant_override("line_spacing", -3)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.max_lines_visible = 2
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var badge := StyleBoxFlat.new()
	badge.bg_color = Color.TRANSPARENT if hand_paper else PAPER
	if hand_paper:
		cost_label.add_theme_color_override("font_color", Color("f6ecda"))
	badge.set_corner_radius_all(3)
	cost_label.add_theme_stylebox_override("normal", badge)
	state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	state_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for node in [background, artwork, frame, safe_area]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	set_face_size(Vector2(84, 112), true)


func set_face_size(face_size: Vector2, compact: bool) -> void:
	_compact = compact
	size = face_size
	_layout()


func bind_card(card: CardData, context: Dictionary = {}) -> void:
	if card == null:
		return
	cost_label.visible = true
	name_band.visible = not _hand_paper
	name_label.add_theme_color_override("font_color", INK)
	name_band.add_theme_stylebox_override("panel", BattleTheme.panel(PAPER, Color.TRANSPARENT, 0))
	rarity = card.rarity
	name_label.text = str(context.get("face_caption", card.get_display_name_for_context(context)))
	artwork.texture = card.artwork
	var ap_cost := int(context.get("effective_ap_cost", card.get_ap_cost_for_context(context)))
	cost_label.text = ("%dAP" if _hand_paper and _compact else "%d AP") % ap_cost
	var playable := bool(context.get("playable", true))
	state_label.text = "✓" if context.get("selected", false) else ("×" if not playable else "")
	state_label.add_theme_color_override("font_color", Color("ffe8a9") if playable or context.get("selected", false) else Color("ffcab3"))
	_border.border_color = BattleTheme.SELECTED if context.get("selected", false) else _resting_edge
	artwork.modulate = Color.WHITE if playable else Color(0.65,0.65,0.65)
	_layout()


func bind_action(title: String, texture: Texture2D, selected: bool, available: bool, ap_cost := -1) -> void:
	rarity = -1
	name_label.text = title
	name_band.visible = true
	var accent := Color("ffda87") if ap_cost >= 0 else BattleTheme.MOVE
	name_label.add_theme_color_override("font_color", accent)
	name_band.add_theme_stylebox_override("panel", BattleTheme.panel((Color("672e1c") if ap_cost >= 0 else Color("133943")) if _hand_paper else BattleTheme.SLATE_LIGHT, Color.TRANSPARENT, 0))
	artwork.texture = texture
	cost_label.visible = ap_cost >= 0
	cost_label.text = "%dAP" % ap_cost if ap_cost >= 0 else ""
	state_label.text = "✓" if selected else ("×" if not available else "")
	state_label.add_theme_color_override("font_color", accent)
	_border.border_color = accent if selected or ap_cost >= 0 else _resting_edge
	artwork.modulate = Color.WHITE if available else Color(0.65,0.65,0.65)
	_layout()


func set_highlighted(highlighted: bool) -> void:
	_border.border_color = BattleTheme.SELECTED if highlighted else _resting_edge
	if _engraving != null:
		_engraving.queue_redraw()


func _layout() -> void:
	background.size = size
	frame.size = size
	var inset := 6.0 if _compact or _hand_paper else 12.0
	safe_area.position = Vector2.ONE * inset
	safe_area.size = (size - Vector2.ONE * inset * 2.0).max(Vector2.ZERO)
	var title_height := 36.0 if _compact else 48.0
	name_label.add_theme_font_size_override("font_size", 14 if _compact else 18)
	if _hand_paper:
		var font := name_label.get_theme_font("font")
		var heading_size := 14 if _compact else 17
		var text_width := font.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, heading_size).x
		if text_width > safe_area.size.x:
			heading_size -= 2
			text_width = font.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, heading_size).x
		name_label.add_theme_font_size_override("font_size", heading_size)
		title_height = 22.0 if _compact else 30.0
		if text_width > safe_area.size.x:
			title_height = 40.0 if _compact else 46.0
	cost_label.add_theme_font_size_override("font_size", 14)
	state_label.add_theme_font_size_override("font_size", 16)
	name_label.position = Vector2(0, maxf(0, safe_area.size.y - title_height - (1.0 if _hand_paper else 0.0)))
	name_label.size = Vector2(safe_area.size.x, title_height)
	name_band.position = safe_area.position + name_label.position
	name_band.size = name_label.size
	cost_label.position = Vector2.ZERO
	cost_label.size = Vector2(33, 18) if _hand_paper else Vector2(40, 24)
	state_label.position = Vector2(maxf(0, safe_area.size.x - 20), 0)
	state_label.size = Vector2(20, 24)
	if _hand_paper:
		artwork.position = Vector2(4, 4)
		artwork.size = Vector2(size.x - 8, name_band.position.y - 6)
		name_band.position.x = 4
		name_band.size.x = size.x - 8
		_engraving.size = size
		_engraving.queue_redraw()
		return
	artwork.position = safe_area.position
	artwork.size = Vector2(safe_area.size.x, maxf(0, name_label.position.y - 4))

# The inset lines, diagonal cost tab and selection share the same card geometry.
func _draw_hand_engraving() -> void:
	var edge := _border.border_color if _border.border_color.a > 0 else Color("5b4730")
	for inset: float in [1.0, 3.0]:
		var cut := 5.0 if inset == 1.0 else 3.0
		var right := size.x - inset
		var bottom := size.y - inset
		var rim := PackedVector2Array([
			Vector2(inset + cut, inset), Vector2(right - cut, inset), Vector2(right, inset + cut),
			Vector2(right, bottom - cut), Vector2(right - cut, bottom), Vector2(inset + cut, bottom),
			Vector2(inset, bottom - cut), Vector2(inset, inset + cut), Vector2(inset + cut, inset)
		])
		_engraving.draw_polyline(rim, edge if inset == 1.0 else Color("b69c70"), 1.0, true)
	var title_top := name_band.position.y - 2
	_engraving.draw_line(Vector2(4, title_top), Vector2(size.x - 4, title_top), Color("564331"))
	_engraving.draw_line(Vector2(5, title_top + 1), Vector2(size.x - 5, title_top + 1), Color("dbc79e"))
	if cost_label.visible:
		var tab := PackedVector2Array([
			Vector2(4, 8), Vector2(8, 4), Vector2(46, 4), Vector2(39, 24), Vector2(4, 24)
		])
		_engraving.draw_colored_polygon(tab, Color("362b22"))
		var trim := PackedVector2Array([Vector2(4, 24), Vector2(39, 24), Vector2(46, 4)])
		_engraving.draw_polyline(trim, Color("c3a273"), 1.0, true)
		if rarity >= 0:
			RarityRim.draw(_engraving, Rect2(3, 3, size.x - 6, title_top - 2), rarity)
	if not state_label.text.is_empty():
		var center := safe_area.position + state_label.get_rect().get_center()
		var picked := state_label.text == "✓"
		_engraving.draw_circle(center, 11, Color("f1d58c") if picked else Color("af7856"), true, -1, true)
		_engraving.draw_circle(center, 9.5, Color("16574a") if picked else Color("58241e"), true, -1, true)
