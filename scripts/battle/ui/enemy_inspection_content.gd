extends VBoxContainer
class_name EnemyInspectionContent

## 生命、护甲和 AP 是同一组量表。意图只显示已经公开的行动，不从手牌推断。
const GUARDIAN_RULES := "友方召唤单位，初始具有【根系】。\n【护卫】每轮限一次，代替相邻友军承受一次敌方单体武器打击。"
const Page = preload("res://scripts/folio/inspection_leaf.gd")
const Marks = preload("res://scripts/battle/ui/battle_map_marks.gd")
var _traits_expanded := false
var _selected_status := ""
var _status_strip: HFlowContainer
var _status_title: Label
var _status_text: Label
var _model: Dictionary = {}


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)


func _reset() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


func configure(model: Dictionary, preserve_scroll: bool) -> void:
	if not preserve_scroll:
		_traits_expanded = false
		_selected_status = ""
	_model = model
	_reset()
	_vitals(model.stats)
	if not model.statuses.is_empty():
		_statuses(model.statuses)
	else:
		_selected_status = ""
	var target := HBoxContainer.new()
	target.add_theme_constant_override("separation", 6)
	if model.movement >= 0:
		var distance := int(model.movement)
		var walk := _label("%d 格" % distance)
		Page.strip(walk, BattleThreatOverlay.movement_color(distance), 30)
		walk.autowrap_mode = TextServer.AUTOWRAP_OFF
		walk.size_flags_horizontal = SIZE_FILL
		walk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		walk.draw.connect(func() -> void:
			Marks.footprints(walk, Vector2(15, walk.size.y * .5), BattleThreatOverlay.movement_color(distance)))
		target.add_child(walk)
	for stat in model.stats:
		if stat.get("band") == "immediate":
			var detail := _label("%s　%s" % [stat.label, stat.value], 14, Page.MUTED)
			if stat.get("id") == &"target":
				Page.strip(detail, Page.JADE, 32)
				detail.draw.connect(func() -> void: Marks.eye(detail, Vector2(16, detail.size.y * 0.5), Page.JADE))
				target.add_child(detail)
			else:
				add_child(detail)
	if target.get_child_count() > 0:
		add_child(target)
	else:
		target.free()
	if model.no_turn:
		_paragraph(model.style_text)
	elif model.hidden:
		_heading("潜行中")
	elif model.intent_rows.is_empty() and model.move_summary.is_empty():
		_heading("无主动意图")
	else:
		if model.intent_rows.is_empty() or model.intent_rows[0].label != model.scheme:
			_heading(model.scheme if not model.move_summary.is_empty() else "行动意图")
		for row in model.intent_rows:
			_step(row)
		_paragraph(model.move_summary)
	for special in model.specials:
		add_child(_label("追加行动　" + special, 15, Page.TITLE))
	for text in model.alerts:
		_paragraph(text)
	var toggle := Button.new()
	toggle.name = "ToggleTraits"
	toggle.text = "收起属性与特性" if _traits_expanded else "属性与特性"
	Page.disclosure(toggle)
	toggle.pressed.connect(func() -> void:
		_traits_expanded = not _traits_expanded
		configure(_model, true)
	)
	add_child(toggle)
	if _traits_expanded:
		_more()


## 每次只展开一条说明，避免多重诅咒把意图推到面板底部。
func _statuses(icons: Array[BattleStatusIcon]) -> void:
	_status_strip = HFlowContainer.new()
	_status_strip.add_theme_constant_override("h_separation", 3)
	_status_strip.add_theme_constant_override("v_separation", 3)
	add_child(_status_strip)
	for icon in icons:
		var button := BaseButton.new()
		button.custom_minimum_size = Vector2(34, 36)
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.tooltip_text = icon.title
		button.pressed.connect(select_status.bind(icon.key))
		button.draw.connect(func() -> void:
			var active := icon.key == _selected_status
			icon.draw(button, Rect2(1, 0, 32, 32), active or button.is_hovered() or button.has_focus())
			if active:
				button.draw_line(Vector2(6, 35), Vector2(28, 35), Page.BRASS, 2)
		)
		_status_strip.add_child(button)
	var caption := VBoxContainer.new()
	caption.add_theme_constant_override("separation", 1)
	_status_title = _label("", 16)
	_status_title.add_theme_font_override("font", Page.reading(600))
	_status_text = _label("", 15)
	caption.add_child(_status_title)
	caption.add_child(_status_text)
	add_child(caption)
	select_status(_selected_status)
	add_child(Page.rule())


func select_status(key: String) -> void:
	var icons: Array[BattleStatusIcon] = _model.statuses
	if icons.is_empty():
		return
	var selected := icons[0]
	for icon in icons:
		if icon.key == key:
			selected = icon
			break
	_selected_status = selected.key
	_status_title.text = selected.title
	_status_title.add_theme_color_override("font_color", selected.color)
	_status_text.text = selected.description
	_status_text.visible = not selected.description.is_empty()
	for button in _status_strip.get_children():
		button.queue_redraw()


func configure_ally(unit: BattleUnitState) -> void:
	_reset()
	_vitals(EnemyInspectionModel.vitals(unit, unit.battle_controller))
	if unit is DruidGuardian:
		_heading("护卫")
		_paragraph(GUARDIAN_RULES)
		return
	_heading("人物属性")
	_stat_pair("力量", str(unit.get_strength()))
	_stat_pair("敏捷", str(unit.get_agility()))
	_stat_pair("智力", str(unit.get_intelligence()))
	if unit.character_state != null and unit.battle_controller != null:
		_stat_pair("手牌", "%d / %d" % [unit.hand.size(), unit.get_hand_limit(unit.battle_controller.config)])


func configure_object(body: String) -> void:
	_reset()
	var lines := body.split("\n", true, 1)
	var caption := _label(lines[0].replace(" | ", "  ·  "))
	Page.strip(caption, Page.TITLE)
	add_child(caption)
	if lines.size() > 1:
		_paragraph(lines[1])


func _stat_pair(key: String, text: String) -> void:
	var line := HBoxContainer.new()
	add_child(line)
	line.add_child(_label(key, 15, Page.MUTED))
	var value := _label(text, 16, Page.TITLE)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(value)


func _vitals(stats: Array) -> void:
	var row := HBoxContainer.new()
	row.name = "Vitals"
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	for stat in stats:
		if stat.get("band") != "vital":
			continue
		var meter := Control.new()
		meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meter.custom_minimum_size.y = 53
		meter.mouse_filter = MOUSE_FILTER_IGNORE
		meter.draw.connect(_draw_meter.bind(meter, stat))
		row.add_child(meter)


func _draw_meter(meter: Control, stat: Dictionary) -> void:
	var w := meter.size.x
	var p := Vector2(roundf(w * .5) - 17, 10)
	var color := Page.GOLD
	match stat.id:
		&"hp":
			color = Color("ed9276")
			meter.draw_colored_polygon([p + Vector2(0, 8), p + Vector2(-8, -1), p + Vector2(-6, -6), p + Vector2(-3, -7), p + Vector2(0, -4), p + Vector2(3, -7), p + Vector2(6, -6), p + Vector2(8, -1)], color)
			meter.draw_line(p + Vector2(-5,-3), p + Vector2(-3,-4), Page.TITLE, 1.5, true)
		&"armor":
			color = Color("a0ccdc")
			Marks.shield(meter, p, 0.94)
		&"ap":
			color = Color("efc171")
			meter.draw_circle(p, 7, Color("9c6230"), true, -1, true)
			meter.draw_arc(p, 6, 0, TAU, 24, color, 1.4, true)
			meter.draw_circle(p + Vector2(-1,-2), 2.6, Page.TITLE, true, -1, true)
	meter.draw_string(Page.reading(500), p + Vector2(13, 5), stat.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)
	var digits: String = stat.value.replace(" ", "")
	var face := Page.reading(600)
	var px := 17 if face.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x <= w else 14
	meter.draw_string(face, Vector2(0, 39), digits, HORIZONTAL_ALIGNMENT_CENTER, w, px, Page.INK)
	var bar := Rect2(1, 46, w - 2, 4)
	meter.draw_rect(bar, Color(color, 0.19))
	var fill := bar
	fill.size.x *= clampf(float(stat.current) / maxi(1, stat.limit), 0.0, 1.0)
	meter.draw_rect(fill, color)
	if stat.id == &"ap" and stat.limit <= 12:
		for i in range(1, stat.limit):
			meter.draw_rect(Rect2(roundf(bar.position.x + bar.size.x * i / stat.limit), 46, 2, 4), Marks.INK)


func _step(row: Dictionary) -> void:
	var cost := "最多 %d AP" % row.cap
	if row.move:
		cost = "%d AP" % row.cap
	elif row.allocated:
		cost = "剩余 %d / %d AP" % [row.remaining, row.allocation]
	elif row.fallback:
		cost = "余下最多 %d AP" % row.cap
	var step := HBoxContainer.new()
	step.add_theme_constant_override("separation", 5)
	add_child(step)
	var mark := Control.new()
	mark.custom_minimum_size = Vector2(BattleThreatOverlay.step_width(row), 27)
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.draw.connect(_draw_mark.bind(mark, row))
	step.add_child(mark)
	var nameplate := _label(("备用 " if row.fallback else "") + row.label, 17, Page.TITLE)
	nameplate.add_theme_font_override("font", MenuTheme.titles())
	nameplate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	step.add_child(nameplate)
	var ap := _label(cost, 14, Page.GOLD)
	ap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ap.autowrap_mode = TextServer.AUTOWRAP_OFF
	ap.size_flags_horizontal = SIZE_SHRINK_END
	step.add_child(ap)
	if row.status != EnemyIntentPresentation.STATUS[&"pending"]:
		add_child(_label(row.status, 14, Page.JADE))
	if not row.reason.is_empty():
		add_child(_label(row.reason, 14, Page.EMBER))
	elif row.declaration != null:
		var d := row.declaration as EnemyIntentDeclaration
		if d.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT or d.target_source == EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL:
			add_child(_label(row.target, 14, Page.MUTED))


func _draw_mark(mark: Control, row: Dictionary) -> void:
	var y := roundf(mark.size.y * .5)
	BattleThreatOverlay.draw_inline(mark, Vector2(0, y), row, 1.2)


func _more() -> void:
	var grid := GridContainer.new()
	grid.name = "AttributeTable"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 5)
	add_child(grid)
	for stat in _model.stats:
		if stat.has("band"):
			continue
		grid.add_child(_label(stat.label, 14, Page.MUTED))
		var value := _label(stat.value, 15, Page.JADE)
		value.custom_minimum_size.x = 106
		value.size_flags_horizontal = Control.SIZE_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(value)
	add_child(Page.rule())
	if not _model.no_turn:
		_paragraph(_model.style_text)
	# 招式与被动分段留白，窄栏中也能在长说明里找到下一项。
	_paragraph(_model.traits_text, 10)


func _heading(text: String) -> void:
	var label := _label(text, 18, Page.TITLE)
	label.add_theme_font_override("font", MenuTheme.titles())
	add_child(label)
	add_child(Page.rule())


func _paragraph(text: String, spacing := 5) -> void:
	if text.is_empty():
		return
	var copy := Page.Paragraph.new(spacing)
	copy.text = text
	add_child(copy)


func _label(text: String, points := 16, ink := Page.INK) -> Label:
	var label := Label.new()
	Page.paper_label(label, points, ink)
	label.text = text
	return label
