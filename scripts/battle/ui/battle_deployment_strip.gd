extends HBoxContainer
## 布阵和手牌共用同一行。保留原按钮，方便用键盘调整已经放过的队员。
signal unit_selected(unit: BattleUnitState)

const Marks := preload("res://scripts/battle/ui/battle_map_marks.gd")

@onready var progress: Control = %FormationProgress
@onready var start: Button = %StartBattleButton
var _deployed := 0
var _selected: BattleUnitState


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	progress.draw.connect(_draw_progress)


func refresh(controller: BattleController, selected: BattleUnitState) -> void:
	visible = controller != null and controller.phase == BattleController.Phase.DEPLOYMENT
	progress.visible = visible
	start.visible = visible
	if not visible:
		return
	_deployed = 0
	_selected = selected
	var party := controller.player_units
	while get_child_count() > party.size():
		var obsolete := get_child(-1)
		remove_child(obsolete)
		obsolete.queue_free()
	for index in party.size():
		var unit := party[index]
		_deployed += int(unit.is_deployed)
		if index == get_child_count():
			_add_slot()
		var slot := get_child(index) as Button
		slot.set_meta("unit", unit)
		slot.disabled = controller.is_resolving_actions()
		slot.set_pressed_no_signal(unit == selected)
		slot.accessibility_name = unit.get_display_name() + ("，已就位" if unit.is_deployed else "，待布阵")
		slot.tooltip_text = unit.get_display_name() + ("　点击重新布阵" if unit.is_deployed else "　点击选择")
		slot.queue_redraw()
	start.disabled = controller.is_resolving_actions() or not controller.can_start_battle()
	progress.queue_redraw()


func _add_slot() -> void:
	var slot := Button.new()
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slot.toggle_mode = true
	for state in ["normal", "disabled", "pressed", "hover", "hover_pressed", "focus"]:
		slot.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	slot.draw.connect(_draw_slot.bind(slot))
	slot.pressed.connect(func() -> void: unit_selected.emit(slot.get_meta("unit")))
	add_child(slot)


func _draw_slot(slot: Button) -> void:
	var unit := slot.get_meta("unit") as BattleUnitState
	var selected := unit == _selected
	var accent := Color("88b6d5")
	if unit.is_ranger():
		accent = Color("e5a253")
	elif unit.is_druid():
		accent = Color("97c8a1")
	var edge := BattleTheme.SELECTED if selected else accent
	var hot := slot.is_hovered() or slot.has_focus()
	var rect := Rect2(Vector2(2, 4), slot.size - Vector2(4, 8))
	Marks.plaque(slot, rect, Marks.PAPER if hot else edge)
	if selected or hot:
		slot.draw_rect(rect.grow(-4), Color(edge, .14 if selected else .07))
		slot.draw_line(rect.position + Vector2(6, 3), Vector2(rect.end.x - 6, 7), edge, 2)
	var center := Vector2(57, rect.get_center().y)
	slot.draw_circle(center, 40, Color(accent, .19), true, -1, true)
	slot.draw_arc(center, 40, 0, TAU, 60, Color(accent, .75), 1, true)
	var art := BattleFigureArt.for_unit(unit)
	if art != null:
		var extent := 94.0 * art.scale
		var origin := center + Vector2.DOWN * 43 - art.foot * extent
		slot.draw_texture_rect(unit.get_battle_texture(), Rect2(origin, Vector2.ONE * extent), false)
	else:
		UnitPortraitToken.draw_token(slot, unit, center, 38, accent, selected, false)
	var left := 110.0
	var width := slot.size.x - left - 14
	var font := slot.get_theme_default_font()
	slot.draw_string(MenuTheme.titles(), Vector2(left, 35), unit.get_display_name(), HORIZONTAL_ALIGNMENT_LEFT, width, 20, Marks.PAPER)
	slot.draw_string(font, Vector2(left, 59), CardEnums.class_label(unit.get_character_class()), HORIZONTAL_ALIGNMENT_LEFT, width, 14, accent)
	var p := Vector2(left + 7, 83)
	var ink := Marks.THREAT if unit.is_deployed else Marks.GOLD
	var status := "已就位" if unit.is_deployed else ("选择落点" if selected else "待布阵")
	slot.draw_arc(p, 7, 0, TAU, 20, ink, 1.5, true)
	if unit.is_deployed:
		slot.draw_polyline([p + Vector2(-4, 0), p + Vector2(-1, 3), p + Vector2(4, -3)], ink, 1.9, true)
	elif selected:
		slot.draw_circle(p, 3.5, ink, true, -1, true)
	slot.draw_string(font, p + Vector2(15, 6), status, HORIZONTAL_ALIGNMENT_LEFT, width - 22, 15, ink)


func _draw_progress() -> void:
	var center := Vector2(progress.size.x * .5, 51)
	var flag := PackedVector2Array()
	for offset in [Vector2(-42,-41), Vector2(42,-41), Vector2(42,31), Vector2(0,51), Vector2(-42,31)]:
		flag.append(center + offset)
	progress.draw_colored_polygon(flag, Color("773426") if not start.disabled else Color("27424a"))
	flag.append(flag[0])
	progress.draw_polyline(flag, Marks.GOLD, 1.6, true)
	progress.draw_line(center + Vector2(-50,-42), center + Vector2(50,-42), Marks.GOLD, 3, true)
	progress.draw_string(MenuTheme.titles(), center + Vector2(-42,-11), "就 位", HORIZONTAL_ALIGNMENT_CENTER, 84, 16, Marks.GOLD)
	progress.draw_string(MenuTheme.titles(), center + Vector2(-42,20), "%d / %d" % [_deployed, get_child_count()], HORIZONTAL_ALIGNMENT_CENTER, 84, 23, Marks.PAPER)
