extends Control
class_name BattleWarningPicker

## 顶栏三个按钮直接查看全场。点敌人时下行改为其名字，仍可一键切回任一全场分类。
signal category_pressed(mode: BattleWarningZones.Filter)
const Filter = BattleWarningZones.Filter
const Marks = preload("res://scripts/battle/ui/battle_map_marks.gd")
const TITLES := ["全部", BattleWarningZones.FIXED_LABEL, BattleWarningZones.TRACKING_LABEL]
const COLORS := [Marks.GOLD, Marks.LOCK, Marks.TRACKING]
var zones: BattleWarningZones
var buttons: Array[Button] = []


func setup(view: BattleMapView) -> void:
	name = "WarningPicker"
	zones = view.warning_zones
	zones.changed.connect(_refresh)
	for category in [Filter.ALL, Filter.RED, Filter.BLUE]:
		var button := Button.new()
		buttons.append(button)
		add_child(button)
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.accessibility_name = TITLES[category]
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		button.mouse_entered.connect(queue_redraw)
		button.mouse_exited.connect(queue_redraw)
		button.pressed.connect(category_pressed.emit.bind(category))
	buttons[Filter.ALL].tooltip_text = "查看全部预警。点敌人单独查看，再点一次退出。\n红蓝交叠时合计伤害，蓝色折线表示有追踪攻击。"
	buttons[Filter.RED].tooltip_text = "只看红区 · 位置固定\n按住 Shift 查看伤害，悬停地格查看来源。"
	buttons[Filter.BLUE].tooltip_text = "只看蓝区 · 点名招式跟随目标，注意避开队友\n按住 Shift 查看伤害，悬停地格查看来源。"
	resized.connect(_layout)
	_layout()
	_refresh()


func _layout() -> void:
	var width := size.x / 3.0
	for i in buttons.size():
		buttons[i].position = Vector2(i * width, 0)
		buttons[i].size = Vector2(width, size.y)


func _refresh() -> void:
	visible = zones.has_areas()
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var owner := zones.selected_owner
	var tint: Color = COLORS[zones.mode]
	Marks.plaque(self, Rect2(Vector2.ZERO, size), tint)
	for i in buttons.size():
		var rect := buttons[i].get_rect()
		var active := owner == null and zones.mode == i
		var color: Color = COLORS[i]
		var hot := buttons[i].is_hovered()
		var tab := Rect2(rect.position + Vector2(3, 3), Vector2(rect.size.x - 6, 26))
		if hot or active:
			draw_rect(tab, Color(color, 0.22 if hot else 0.15))
		if active:
			draw_line(Vector2(tab.position.x, 29), Vector2(tab.end.x, 29), color, 2)
		if i != 0:
			draw_line(Vector2(rect.position.x, 6), Vector2(rect.position.x, 26), Color(Marks.GOLD, 0.48))
		var x := rect.get_center().x
		if i == Filter.RED:
			Marks.fixed_area(self, Vector2(x - 18, 16))
		elif i == Filter.BLUE:
			for segment in 6:
				var angle := segment * TAU / 6.0
				draw_arc(Vector2(x - 18, 16), 7, angle, angle + 0.76, 5, color, 1.8, true)
			draw_circle(Vector2(x - 18, 16), 2.0, color)
		draw_string(font, Vector2(rect.position.x + (0 if i == 0 else 9), 22), TITLES[i],
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15, Marks.PAPER if active or hot else color)
	if owner != null or zones.total.is_empty():
		var caption: String = "只看  " + owner.get_display_name() if owner != null else "暂无" + TITLES[zones.mode]
		draw_string(font, Vector2(5, 47), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x - 10, 13, Marks.GOLD)
		return
	var step := minf(47, (size.x - 12) / 4)
	for i in 4:
		var x := roundf(size.x * 0.5 + (i - 2) * step + 4)
		var alpha := 0.46 + i * 0.18
		var red := Color(BattleWarningZones.RED_FILLS[i + 1], alpha)
		var blue := Color(BattleWarningZones.BLUE_FILLS[i + 1], alpha)
		draw_rect(Rect2(x, 36, 10, 5), blue if zones.mode == Filter.BLUE else red)
		draw_rect(Rect2(x, 41, 10, 5), red if zones.mode == Filter.RED else blue)
		draw_string(font, Vector2(x + 13, 46), str(BattleStrikeFeedback.DAMAGE_THRESHOLDS[i]) + "+",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Marks.PAPER)
