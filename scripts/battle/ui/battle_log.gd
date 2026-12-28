extends Control

## 只保留本场已经发生的事件。使用纯文本追加，角色的自定名字不会被解析为富文本。
signal expanded_changed(expanded: bool)

const Marks := preload("res://scripts/battle/ui/battle_map_marks.gd")
var toggle := Button.new()
var page := PanelContainer.new()
var entries := RichTextLabel.new()
var _controller: BattleController
var _round := -1
var _amounts := RegEx.create_from_string("[0-9]+ (?:点伤害|点护甲|点生命|层抵挡|AP)")


func setup(controller: BattleController) -> void:
	_controller = controller
	name = "BattleLog"
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 32
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	toggle.name = "LogButton"
	toggle.text = "战斗日志"
	toggle.toggle_mode = true
	toggle.focus_mode = FOCUS_NONE
	toggle.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	toggle.size = Vector2(146, 40)
	toggle.add_theme_font_override("font", MenuTheme.titles())
	toggle.add_theme_font_size_override("font_size", 18)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var fill := Color("142428ee") if state == "normal" else Color("32413c")
		toggle.add_theme_stylebox_override(state, BattleTheme.panel(fill, Marks.GOLD))
		toggle.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", Marks.PAPER)
	toggle.toggled.connect(_expand)
	toggle.draw.connect(_draw_mark)
	add_child(toggle)
	page.name = "LogPage"
	page.hide()
	page.mouse_force_pass_scroll_events = false
	FolioTrim.frame(page, Color("101f23f7"), Marks.GOLD, 15)
	add_child(page)
	entries.name = "Events"
	entries.scroll_following = true
	entries.mouse_force_pass_scroll_events = false
	entries.add_theme_font_size_override("normal_font_size", 15)
	entries.add_theme_color_override("default_color", BattleTheme.TEXT)
	entries.add_theme_constant_override("line_separation", 1)
	entries.add_theme_constant_override("paragraph_separation", 6)
	entries.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	page.add_child(entries)
	controller.log_message.connect(_record)
	controller.effect_presented.connect(_defense)
	controller.battle_finished.connect(_finish)
	refresh()


func refresh() -> void:
	visible = _controller.phase == BattleController.Phase.BATTLE
	if not visible and _round != -1:
		clear()


func place(hud_size: Vector2, bottom: float) -> void:
	toggle.position = Vector2(hud_size.x - toggle.size.x - 14, 14)
	var width := clampf(roundf(hud_size.x * .275), 384, 426)
	page.position = Vector2(hud_size.x - width - 14, 88)
	page.size = Vector2(width, minf(640, bottom - page.position.y - 14))


func dismiss() -> bool:
	if not page.visible:
		return false
	toggle.button_pressed = false
	return true


func clear() -> void:
	dismiss()
	entries.clear()
	_round = -1


func _finish(_result: BattleResult) -> void:
	clear()
	hide()


func _expand(value: bool) -> void:
	page.visible = value
	toggle.queue_redraw()
	expanded_changed.emit(value)
	if value:
		var bar := entries.get_v_scroll_bar()
		bar.value = bar.max_value
		entries.scroll_following = true


func _record(message: String) -> void:
	if _controller.phase != BattleController.Phase.BATTLE or message.is_empty():
		return
	if _round != _controller.battle_round:
		if _round >= 0:
			entries.newline()
		_round = _controller.battle_round
		entries.push_color(Marks.GOLD)
		entries.add_text("开战" if _round == 0 else "第 %d 轮" % _round)
		entries.pop()
	entries.newline()
	entries.push_color(Color("bea474"))
	entries.add_text("·  ")
	entries.pop()
	var start := 0
	for hit in _amounts.search_all(message):
		entries.add_text(message.substr(start, hit.get_start() - start))
		var value := hit.get_string()
		var color := Marks.GOLD
		if value.ends_with("点伤害"):
			color = Color("ffa28b") if not message.contains("抵挡") else Marks.THREAT
		elif value.ends_with("点生命"):
			color = Color("a1dbad") if message.contains("恢复") else Color("ffa28b")
		elif not value.ends_with("AP"):
			color = Marks.THREAT
		entries.push_color(color)
		entries.add_text(value)
		entries.pop()
		start = hit.get_end()
	entries.add_text(message.substr(start))


func _defense(event: BattleEffectEvent) -> void:
	# 抵挡消耗与护甲吸收由各自的状态记录，避免一次命中写两次。
	if event.kind != BattleEffectEvent.Kind.SHIELD:
		return
	var target := event.target_ref.get_ref() as BattleUnitState
	if target == null:
		return
	var defense := "层抵挡" if event.shield_status == &"block" else "点护甲"
	_record("%s获得 %d %s。" % [target.get_display_name(), event.amount, defense])


func _draw_mark() -> void:
	var ink := Marks.GOLD
	var c := Vector2(19, 20)
	for side in [-1, 1]:
		var x := Vector2(side * 9, 0)
		toggle.draw_polyline([c + Vector2.UP * 6, c + x + Vector2.UP * 8, c + x + Vector2.DOWN * 5, c + Vector2.DOWN * 7, c + Vector2.UP * 6], ink, 1.4, true)
	var p := Vector2(toggle.size.x - 18, 20)
	var y := Vector2.DOWN * (2.5 if page.visible else -2.5)
	toggle.draw_polyline([p + Vector2.LEFT * 5 + y, p - y, p + Vector2.RIGHT * 5 + y], ink, 1.8, true)
