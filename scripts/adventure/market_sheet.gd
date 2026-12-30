extends Control

## 悬停的书页穿透鼠标。只有主动翻阅、受咒和删牌时才挡住后面的货架。
signal dismissed
const Folio := preload("res://scripts/adventure/adventure_folio.gd")
const Reading := preload("res://scripts/adventure/market_inspection.gd")

var pinned := false
var reading := Reading.new()
var actions := VBoxContainer.new()
var _panel := PanelContainer.new()
var _column := VBoxContainer.new()
var _foot := Folio.label("", 15)
var _heading := Folio.label("", 19, Folio.GOLD)
var _anchor: Control
var _height := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	add_child(_panel)
	FolioTrim.frame(_panel, Color("0e191cfa"), Color("b18c56"), 6)
	_panel.add_child(_column)
	_column.add_theme_constant_override("separation", 7)
	_column.add_child(_heading)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.add_theme_font_override("font", MenuTheme.titles())
	_heading.custom_minimum_size.y = 32
	_heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_column.add_child(reading)
	_column.add_child(_foot)
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_foot.add_theme_font_override("font", InspectionLeaf.reading(500))
	_foot.custom_minimum_size.y = 26
	_foot.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_column.add_child(actions)
	actions.add_theme_constant_override("separation", 7)
	resized.connect(_place)
	_panel.resized.connect(_place)


func prepare() -> void:
	for child in actions.get_children():
		actions.remove_child(child)
		child.queue_free()


func present(anchor: Control, height: float, modal: bool, note := "", title := "", warning := false) -> void:
	_anchor = anchor
	_height = height
	pinned = modal
	_heading.text = title
	_heading.visible = not title.is_empty()
	_foot.visible = not note.is_empty()
	_foot.text = note
	_foot.add_theme_color_override("font_color", Folio.CORAL if warning else Folio.GOLD)
	actions.visible = actions.get_child_count() > 0
	mouse_behavior_recursive = MOUSE_BEHAVIOR_ENABLED if modal else MOUSE_BEHAVIOR_DISABLED
	show()
	_place()
	queue_redraw()


func _place() -> void:
	if not visible or not is_instance_valid(_anchor):
		return
	var width := 398 if pinned else 338
	var shape := Vector2(width, minf(_height, size.y - 32))
	if _panel.size != shape:
		_panel.size = shape
	var pos := (size - _panel.size) * 0.5
	if not pinned:
		var rect := _anchor.get_global_rect()
		rect.position -= global_position
		pos.x = rect.end.x + 6 if rect.get_center().x < size.x * 0.5 else rect.position.x - _panel.size.x - 6
		pos.y = rect.get_center().y - _panel.size.y * 0.5
	_panel.position = pos.clamp(Vector2(8, 8), (size - _panel.size - Vector2(8, 8)).max(Vector2(8, 8))).round()


func _draw() -> void:
	if pinned:
		draw_rect(Rect2(Vector2.ZERO, size), Color("060912a3"))


func _gui_input(event: InputEvent) -> void:
	if pinned and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT or (event.button_index == MOUSE_BUTTON_LEFT and not _panel.get_rect().has_point(event.position)):
			accept_event()
			dismissed.emit()


func close() -> void:
	pinned = false
	hide()
	_anchor = null
