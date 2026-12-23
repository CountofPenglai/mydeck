extends PanelContainer
class_name BattleTurnOrderBar

signal unit_hovered(unit: BattleUnitState)
signal unit_unhovered(unit: BattleUnitState)
signal unit_pressed(unit: BattleUnitState)
signal observe_held(pressed: bool)

const ALLY_COLOR := BattleTheme.MOVE
const ENEMY_COLOR := BattleTheme.DANGER
const CURRENT_COLOR := BattleTheme.SELECTED
const ACTED_MODULATE := Color(0.78, 0.78, 0.78, 1.0)

@onready var order_scroll: ScrollContainer = %OrderScroll
@onready var order_list: HBoxContainer = %OrderList
@onready var round_label: Label = %RoundLabel
var _observe := Button.new()


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	round_label.add_theme_color_override("font_color", BattleMapMarks.GOLD)
	_observe.name = "Observe"
	_observe.custom_minimum_size = Vector2(60, 42)
	_observe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_observe.focus_mode = Control.FOCUS_NONE
	_observe.text = "Shift\n按住观察"
	_observe.tooltip_text = "按住 Shift 或此按钮，显示仇恨连线、点名和招式名称"
	_observe.add_theme_font_size_override("font_size", 12)
	_observe.add_theme_color_override("font_color", BattleMapMarks.PAPER)
	_observe.add_theme_stylebox_override("normal", BattleTheme.panel(Color("23383a"), BattleMapMarks.GOLD))
	_observe.add_theme_stylebox_override("hover", BattleTheme.panel(Color("30494a"), BattleMapMarks.PAPER))
	_observe.add_theme_stylebox_override("pressed", BattleTheme.panel(Color("325357"), BattleMapMarks.THREAT))
	_observe.button_down.connect(func() -> void: observe_held.emit(true))
	_observe.button_up.connect(func() -> void: observe_held.emit(false))
	order_scroll.add_sibling(_observe)


func _draw() -> void:
	BattleMapMarks.plaque(self, Rect2(Vector2.ONE, size - Vector2(2, 2)))
	for x in [5.0, size.x - 5.0]:
		for y in [6.0, size.y - 6.0]:
			draw_circle(Vector2(x, y), 1.7, BattleMapMarks.GOLD, true, -1, true)


func _draw_sun(icon: TextureRect) -> void:
	var p := Vector2(8, 8)
	icon.draw_circle(p, 8, BattleMapMarks.INK, true, -1.0, true)
	icon.draw_circle(p, 3.5, Color("ffcc6b"), true, -1.0, true)
	for i in 8:
		var direction := Vector2.from_angle(i * PI / 4)
		icon.draw_line(p + direction * 4.5, p + direction * 7, BattleMapMarks.GOLD, 1.6, true)


func bind_deployment(players: Array[BattleUnitState]) -> void:
	_observe.hide()
	_clear_children(order_list)
	var deployed := 0
	for unit in players:
		if unit.is_deployed:
			deployed += 1
	round_label.text = "布阵  %d / %d" % [deployed, players.size()]
	var hint := MenuTheme.label("全部就位，可以开始战斗" if deployed == players.size() else "选择左侧队员，放到蓝色格子", 16)
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	order_list.add_child(hint)


func bind_round(order: Array[BattleUnitState], current_index: int, round_number: int) -> void:
	_observe.visible = not order.is_empty()
	_clear_children(order_list)
	round_label.text = "第 %d 轮" % maxi(1, round_number)
	for index in range(order.size()):
		var unit := order[index]
		if unit == null:
			continue
		var button := _create_entry(unit, index, current_index)
		# 观察键常驻时仍留出队列横向滚动条的位置。
		if order.size() > 6:
			button.custom_minimum_size = Vector2(50, 40 if order.size() > 7 else 52)
		order_list.add_child(button)


func set_compact(_compact: bool) -> void:
	order_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO


func _create_entry(unit: BattleUnitState, index: int, current_index: int) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(56.0, 52.0)
	button.text = ""
	button.tooltip_text = "%s\n生命 %d/%d" % [unit.get_display_name(), unit.get_current_health(), unit.get_max_health()]
	button.set_meta("unit", unit)
	button.set_meta("faction", unit.faction)
	button.set_meta("acted", current_index >= 0 and index < current_index)
	button.set_meta("current", index == current_index)
	var faction_color := ALLY_COLOR if unit.faction == BattleUnitState.Faction.PLAYER else ENEMY_COLOR
	if current_index >= 0 and index < current_index:
		button.modulate = ACTED_MODULATE
	var portrait := BattleTheme.portrait_crop(UnitPortraitToken.portrait_for(unit))
	var portrait_rect := TextureRect.new()
	portrait_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait_rect.offset_left = 3.0
	portrait_rect.offset_top = 3.0
	portrait_rect.offset_right = -3.0
	portrait_rect.offset_bottom = -17.0
	portrait_rect.texture = portrait
	portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(portrait_rect)
	if index == current_index:
		portrait_rect.draw.connect(_draw_sun.bind(portrait_rect))

	var edge := CURRENT_COLOR if index == current_index else faction_color
	button.add_theme_stylebox_override("normal", BattleTheme.panel(BattleTheme.SLATE,edge,2 if index == current_index else 1))
	button.add_theme_stylebox_override("hover", BattleTheme.panel(BattleTheme.SLATE_LIGHT,edge,2))
	button.add_theme_stylebox_override("focus", BattleTheme.panel(Color.TRANSPARENT,BattleTheme.SELECTED,2))
	button.set_meta("frame_texture_bound", false)

	var name_label := Label.new()
	name_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	name_label.offset_top = -17.0
	name_label.offset_bottom = 0.0
	name_label.text = ("✓ " if index < current_index else "") + unit.get_display_name()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.add_theme_font_size_override("font_size", 10)
	name_label.add_theme_color_override("font_color", CURRENT_COLOR if index == current_index else faction_color)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(name_label)
	button.mouse_entered.connect(func() -> void: unit_hovered.emit(unit))
	button.mouse_exited.connect(func() -> void: unit_unhovered.emit(unit))
	button.pressed.connect(func() -> void: unit_pressed.emit(unit))
	return button


func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
