extends Control
class_name BattleCardFace

const INK := Color(0.18, 0.12, 0.065)
const PAPER := Color(0.90, 0.84, 0.69)
const EDGE := Color(0.43, 0.32, 0.19)

var background := Panel.new()
var frame := Panel.new()
var artwork := TextureRect.new()
var safe_area := Control.new()
var name_label := Label.new()
var cost_label := Label.new()
var state_label := Label.new()
var _compact := true
var _border := StyleBoxFlat.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.name = "Background"
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.set_corner_radius_all(5)
	background.add_theme_stylebox_override("panel", paper)
	add_child(background)
	artwork.name = "ArtworkViewport"
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	artwork.clip_contents = true
	add_child(artwork)
	frame.name = "Frame"
	_border.bg_color = Color.TRANSPARENT
	_border.border_color = EDGE
	_border.set_border_width_all(3)
	_border.set_corner_radius_all(5)
	frame.add_theme_stylebox_override("panel", _border)
	add_child(frame)
	safe_area.name = "ContentSafeArea"
	add_child(safe_area)
	for entry in [[name_label, "NameLabel"], [cost_label, "CostLabel"], [state_label, "StateLabel"]]:
		var label: Label = entry[0]
		label.name = entry[1]
		label.add_theme_color_override("font_color", INK)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		safe_area.add_child(label)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.max_lines_visible = 2
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var badge := StyleBoxFlat.new()
	badge.bg_color = PAPER
	badge.set_corner_radius_all(3)
	cost_label.add_theme_stylebox_override("normal", badge)
	state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
	name_label.text = card.get_display_name_for_context(context)
	artwork.texture = card.artwork
	cost_label.text = "%d AP" % int(context.get("effective_ap_cost", card.get_ap_cost_for_context(context)))
	var playable := bool(context.get("playable", true))
	state_label.text = "✓" if context.get("selected", false) else ("×" if not playable else "")
	state_label.add_theme_color_override("font_color", Color(0.55,0.12,0.07))
	_border.border_color = Color(0.92,0.64,0.18) if context.get("selected", false) else EDGE
	artwork.modulate = Color.WHITE if playable else Color(0.65,0.65,0.65)
	_layout()


func set_highlighted(highlighted: bool) -> void:
	_border.border_color = Color(0.92,0.64,0.18) if highlighted else EDGE


func _layout() -> void:
	background.size = size
	frame.size = size
	var inset := 6.0 if _compact else 12.0
	safe_area.position = Vector2.ONE * inset
	safe_area.size = (size - Vector2.ONE * inset * 2.0).max(Vector2.ZERO)
	var title_height := 36.0 if _compact else 48.0
	name_label.add_theme_font_size_override("font_size", 14 if _compact else 18)
	cost_label.add_theme_font_size_override("font_size", 14)
	state_label.add_theme_font_size_override("font_size", 16)
	name_label.position = Vector2(0, maxf(0, safe_area.size.y - title_height))
	name_label.size = Vector2(safe_area.size.x, title_height)
	cost_label.position = Vector2.ZERO
	cost_label.size = Vector2(40, 24)
	state_label.position = Vector2(maxf(0, safe_area.size.x - 20), 0)
	state_label.size = Vector2(20, 24)
	artwork.position = safe_area.position
	artwork.size = Vector2(safe_area.size.x, maxf(0, name_label.position.y - 4))
