extends PanelContainer
class_name BattleTurnOrderBar

signal unit_hovered(unit: BattleUnitState)
signal unit_unhovered(unit: BattleUnitState)
signal unit_pressed(unit: BattleUnitState)
signal observe_held(pressed: bool)

const ALLY_COLOR := BattleTheme.MOVE
const ENEMY_COLOR := BattleTheme.DANGER
const CURRENT_COLOR := BattleTheme.SELECTED
const ACTED_MODULATE := Color(0.66, 0.67, 0.68, 1.0)

@onready var order_scroll: ScrollContainer = %OrderScroll
@onready var order_list: HBoxContainer = %OrderList
@onready var round_label: Label = %RoundLabel
var _observe := Button.new()
var _active: BattleUnitState


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	round_label.add_theme_color_override("font_color", BattleMapMarks.GOLD)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	round_label.custom_minimum_size.x = 67.0
	round_label.add_theme_font_override("font", MenuTheme.titles())
	round_label.add_theme_font_size_override("font_size", 17)
	round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_observe.name = "Observe"
	_observe.custom_minimum_size = Vector2(60, 42)
	_observe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_observe.focus_mode = Control.FOCUS_NONE
	_observe.text = "观察\nShift"
	_observe.tooltip_text = "按住 Shift 或此按钮，显示仇恨连线、点名和招式名称"
	_observe.add_theme_font_size_override("font_size", 12)
	_observe.add_theme_color_override("font_color", BattleMapMarks.PAPER)
	_observe.add_theme_stylebox_override("normal", BattleTheme.panel(Color("23383a"), BattleMapMarks.GOLD))
	_observe.add_theme_stylebox_override("hover", BattleTheme.panel(Color("30494a"), BattleMapMarks.PAPER))
	_observe.add_theme_stylebox_override("pressed", BattleTheme.panel(Color("325357"), BattleMapMarks.THREAT))
	_observe.button_down.connect(func() -> void: observe_held.emit(true))
	_observe.button_up.connect(func() -> void: observe_held.emit(false))
	order_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	order_scroll.add_sibling(_observe)


func _draw() -> void:
	var panel := Rect2(Vector2(1, 5), size - Vector2(2, 10))
	BattleMapMarks.plaque(self, panel, Color("b99155"))
	var edge := round_label.global_position.x - global_position.x + round_label.size.x + 3.0
	draw_line(Vector2(edge, 15), Vector2(edge, size.y - 15), Color("bd9259"))
	for y in [15.0, size.y - 15.0]:
		var p := Vector2(edge, y)
		draw_colored_polygon([p + Vector2.UP*4, p + Vector2.RIGHT*2, p + Vector2.DOWN*4, p + Vector2.LEFT*2], BattleMapMarks.GOLD)


func _draw_entry(button: Button) -> void:
	var unit := button.get_meta("unit") as BattleUnitState
	var current := bool(button.get_meta("current"))
	var acted := bool(button.get_meta("acted"))
	var center := (button.size * .5).round()
	var radius := minf(center.y - 6, 21) - (0 if current else 3)
	var accent := ALLY_COLOR if unit.faction == BattleUnitState.Faction.PLAYER else ENEMY_COLOR
	if current:
		button.draw_circle(center, radius+4, Color("562d1d"), true, -1, true)
		for ray in 12:
			var axis := Vector2.from_angle(TAU * ray / 12)
			var base := center + axis * (radius + 2)
			var peak := center + axis * (radius + (9 if ray%3==0 else 6))
			button.draw_colored_polygon([peak, base + axis.orthogonal()*3.5, base - axis.orthogonal()*3.5], CURRENT_COLOR)
	var lit := button.is_hovered() or button.has_focus()
	UnitPortraitToken.draw_token(button, unit, center, radius, CURRENT_COLOR if current else accent, current, false)
	if lit:
		button.draw_arc(center, radius+2, 0, TAU, 48, Color("fff7cf"), 2, true)
	if current:
		button.draw_arc(center, radius-2, PI, TAU, 40, Color("fff3b9"), 1.1, true)
	if acted:
		var p := center + Vector2(radius*.6, radius*.67)
		button.draw_circle(p, 7.2, BattleMapMarks.INK, true, -1, true)
		button.draw_polyline([p+Vector2(-4,-1),p+Vector2(-1,3),p+Vector2(5,-4)], BattleMapMarks.PAPER, 1.8, true)


func bind_deployment(selected: BattleUnitState, ready_to_start: bool) -> void:
	_active = null
	_observe.hide()
	_clear_children(order_list)
	round_label.text = "布阵"
	var text := "队伍已就位，点击下方队员可调整站位" if ready_to_start else "请先确认队员装备"
	if selected != null:
		text = "为 %s 选择蓝色格子" % selected.get_display_name()
	var hint := MenuTheme.label(text, 17)
	hint.custom_minimum_size.y = 60
	hint.clip_text = true
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	order_list.add_child(hint)
	queue_redraw()


func bind_round(order: Array[BattleUnitState], current_index: int, round_number: int) -> void:
	_observe.visible = not order.is_empty()
	round_label.text = "第 %d 轮" % maxi(1, round_number)
	var current: BattleUnitState = order[current_index] if current_index >= 0 and current_index < order.size() else null
	# 同一行动者的手牌或状态刷新不重建整条队列，保留鼠标焦点和滚动位置。
	var entries := order_list.get_children()
	if _active == current and entries.size() == order.size():
		var same := true
		for i in entries.size():
			if not entries[i] is Button or entries[i].get_meta("unit") != order[i]:
				same = false
				break
		if same:
			for i in entries.size():
				_refresh_entry(entries[i], order[i])
			return
	_active = current
	_clear_children(order_list)
	for index in range(order.size()):
		var unit := order[index]
		if unit == null:
			continue
		var button := _create_entry(unit, index, current_index)
		# 观察键常驻时仍留出队列横向滚动条的位置。
		if order.size() > 6:
			button.custom_minimum_size = Vector2(46, 44)
		order_list.add_child(button)
		if unit == current:
			_show_current.call_deferred(button)
	queue_redraw()


func _show_current(button: Button) -> void:
	if is_instance_valid(button) and button.get_parent() == order_list:
		order_scroll.ensure_control_visible(button)


func set_compact(_compact: bool) -> void:
	order_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO


func _create_entry(unit: BattleUnitState, index: int, current_index: int) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(56 if index == current_index else 49, 59)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.set_meta("unit", unit)
	button.set_meta("faction", unit.faction)
	button.set_meta("acted", current_index >= 0 and index < current_index)
	button.set_meta("current", index == current_index)
	if current_index >= 0 and index < current_index:
		button.modulate = ACTED_MODULATE
	button.draw.connect(_draw_entry.bind(button))
	_refresh_entry(button, unit)
	button.mouse_entered.connect(func() -> void: unit_hovered.emit(unit))
	button.mouse_exited.connect(func() -> void: unit_unhovered.emit(unit))
	button.pressed.connect(func() -> void: unit_pressed.emit(unit))
	return button


func _refresh_entry(button: Button, unit: BattleUnitState) -> void:
	button.accessibility_name = unit.get_display_name()
	button.tooltip_text = "%s　%d/%d" % [unit.get_display_name(), unit.get_current_health(), unit.get_max_health()]
	button.queue_redraw()


func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
