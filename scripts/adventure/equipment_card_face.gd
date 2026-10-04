extends Control
class_name EquipmentCardFace

# Card background, frame, artwork and editable text have independent bounds.
const FACE_SIZE := Vector2(180, 240)
var background := Panel.new()
var frame := Panel.new()
var artwork := TextureRect.new()
var safe_area := Control.new()
var name_label := Label.new()
var range_label := Label.new()
var category_label := Label.new()
var level_label := Label.new()
var _equipment: EquipmentData
var _border: StyleBoxFlat
var _art_rect := Rect2()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = FACE_SIZE
	background.add_theme_stylebox_override("panel", BattleTheme.panel(BattleTheme.PAPER, Color.TRANSPARENT, 0))
	background.show_behind_parent = true
	add_child(background)
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(artwork)
	_border = BattleTheme.panel(Color.TRANSPARENT)
	frame.add_theme_stylebox_override("panel", _border)
	add_child(frame)
	add_child(safe_area)
	safe_area.name = "ContentSafeArea"
	for label in [name_label, range_label, category_label, level_label]:
		label.add_theme_color_override("font_color", BattleTheme.INK)
		label.add_theme_font_size_override("font_size", 14)
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		safe_area.add_child(label)
	name_label.add_theme_font_size_override("font_size", 18)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.max_lines_visible = 2
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for child in [background, frame, artwork, safe_area]:
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	size = FACE_SIZE
	_layout()


func bind_equipment(equipment: EquipmentData) -> void:
	_equipment = equipment
	name_label.text = equipment.item_name
	range_label.text = "范围  %s" % ("%s · %d格" % [equipment.get_range_type_label(), equipment.attack_range] if equipment.is_weapon() else "—")
	category_label.text = "类别  %s" % (equipment.get_equip_category_label() + "武器" if equipment.is_weapon() else equipment.get_equip_slot_label())
	level_label.text = "等级  %s" % equipment.get_rarity_label()
	# Engine branding is not item art. A native category emblem is the fallback.
	artwork.texture = equipment.icon if equipment.icon != null and equipment.icon.resource_path != "res://icon.svg" else null
	_layout()


func set_highlighted(value: bool) -> void:
	_border.border_color = BattleTheme.SELECTED if value else BattleTheme.EDGE
	_border.set_border_width_all(2 if value else 1)


func _layout() -> void:
	background.size = size
	frame.size = size
	safe_area.position = Vector2(10, 10)
	safe_area.size = size - Vector2(20, 20)
	# Reserve real font metrics first; CJK fallback fonts can exceed a 20 px row.
	var row_height := 24.0
	for label in [range_label, category_label, level_label]:
		row_height = maxf(row_height, label.get_minimum_size().y)
	var facts_top := safe_area.size.y - row_height * 3
	name_label.position = Vector2(0, facts_top - 60)
	name_label.size = Vector2(safe_area.size.x, 56)
	_art_rect = Rect2(Vector2(10, 10), Vector2(safe_area.size.x, maxf(0, name_label.position.y - 4)))
	artwork.position = _art_rect.position
	artwork.size = _art_rect.size
	for index in range(3):
		var label: Label = [range_label, category_label, level_label][index]
		label.position = Vector2(0, facts_top + index * row_height)
		label.size = Vector2(safe_area.size.x, row_height)
	queue_redraw()


func _draw() -> void:
	if _equipment == null or artwork.texture != null:
		return
	# Simple tactical emblems remain sharp at runtime size; no raster drafts needed.
	draw_rect(_art_rect, BattleTheme.SLATE_LIGHT)
	var c := _art_rect.get_center()
	var ink := BattleTheme.PAPER
	var accent := BattleTheme.SELECTED
	draw_arc(c, minf(42, _art_rect.size.y * 0.46), 0, TAU, 48, Color(BattleTheme.EDGE, 0.25), 1, true)
	if _equipment.is_armor() or _equipment.has_tag("盾牌"):
		var points := PackedVector2Array([c+Vector2(-25,-29), c+Vector2(25,-29), c+Vector2(22,11), c+Vector2(0,34), c+Vector2(-22,11), c+Vector2(-25,-29)])
		draw_polyline(points, ink, 3, true)
		draw_line(c+Vector2(0,-23), c+Vector2(0,24), accent, 2, true)
	elif _equipment.is_accessory():
		draw_arc(c+Vector2(0,-19), 19, 0, PI, 24, ink, 2, true)
		draw_colored_polygon(PackedVector2Array([c+Vector2(0,-6), c+Vector2(15,12), c+Vector2(0,33), c+Vector2(-15,12)]), accent)
		draw_line(c+Vector2(0,0), c+Vector2(0,24), BattleTheme.SLATE, 2, true)
	else:
		draw_colored_polygon(PackedVector2Array([c+Vector2(18,-37), c+Vector2(17,-16), c+Vector2(-11,15), c+Vector2(-19,7), c+Vector2(10,-24)]), ink)
		draw_line(c+Vector2(-26,2), c+Vector2(-5,23), accent, 4, true)
		draw_line(c+Vector2(-15,13), c+Vector2(-29,29), ink, 5, true)
