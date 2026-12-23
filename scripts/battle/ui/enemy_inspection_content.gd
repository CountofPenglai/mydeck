extends VBoxContainer
class_name EnemyInspectionContent

## Only public intentions belong here. Planning, targeting and costs live in combat.
var _traits_expanded := false
var _model: Dictionary = {}


func configure(model: Dictionary, preserve_scroll: bool) -> void:
	if not preserve_scroll:
		_traits_expanded = false
	_model = model
	for child in get_children():
		remove_child(child)
		child.queue_free()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_vitals()
	add_child(InspectionLeaf.rule())
	for stat in model.stats:
		if stat.get("band") == "immediate":
			add_child(_label("%s　%s" % [stat.label, stat.value], 16, InspectionLeaf.JADE))
	if model.no_turn:
		_paragraph(model.style_text)
	elif model.hidden:
		_heading("潜行中")
	elif model.intent_rows.is_empty() and model.move_summary.is_empty():
		_heading("无主动意图")
	else:
		_heading(model.scheme if not model.move_summary.is_empty() else "行动意图")
		_paragraph(model.move_summary)
		for row in model.intent_rows:
			_step(row)
	for special in model.specials:
		add_child(_label("追加行动　" + special))
	for text in model.alerts:
		_paragraph(text)
	var toggle := Button.new()
	toggle.name = "ToggleTraits"
	toggle.text = "收起属性与特性" if _traits_expanded else "属性与特性"
	InspectionLeaf.disclosure(toggle)
	toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	toggle.pressed.connect(func() -> void:
		_traits_expanded = not _traits_expanded
		configure(_model, true)
	)
	add_child(toggle)
	if _traits_expanded:
		_more()


func _vitals() -> void:
	var row := HBoxContainer.new()
	row.name = "Vitals"
	add_child(row)
	for stat in _model.stats:
		if stat.get("band") != "vital":
			continue
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 0)
		row.add_child(column)
		var key := _label(stat.label, 14, InspectionLeaf.OXIDE)
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(key)
		var value := _label(stat.value, 17)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(value)


func _step(row: Dictionary) -> void:
	var cost := "最多 %d AP" % row.cap
	if row.move:
		cost = "%d AP" % row.cap
	elif row.allocated:
		cost = "剩余 %d / %d AP" % [row.remaining, row.allocation]
	elif row.fallback:
		cost = "余下最多 %d AP" % row.cap
	var parts := PackedStringArray([("备用　" if row.fallback else "") + row.label, cost])
	if row.status != EnemyIntentPresentation.STATUS[&"pending"]:
		parts.append(row.status)
	add_child(_label("  ·  ".join(parts), 15, InspectionLeaf.JADE))
	if not row.reason.is_empty():
		add_child(_label(row.reason, 15, InspectionLeaf.OXIDE))
	elif row.declaration != null:
		var declaration := row.declaration as EnemyIntentDeclaration
		if declaration.target_visibility == EnemyIntentDeclaration.TargetVisibility.EXPLICIT \
				or declaration.target_source == EnemyIntentDeclaration.TargetSource.PREVIOUS_ACTUAL:
			add_child(_label(row.target, 15))


func _more() -> void:
	var grid := GridContainer.new()
	grid.name = "AttributeTable"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 4)
	add_child(grid)
	for stat in _model.stats:
		if stat.has("band"):
			continue
		grid.add_child(_label(stat.label, 15))
		var value := _label(stat.value, 15, InspectionLeaf.JADE)
		value.custom_minimum_size.x = 110
		value.size_flags_horizontal = Control.SIZE_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(value)
	add_child(InspectionLeaf.rule())
	if not _model.no_turn:
		_paragraph(_model.style_text)
	_paragraph(_model.traits_text)


func _heading(text: String) -> void:
	var label := _label(text, 18, InspectionLeaf.OXIDE)
	label.add_theme_font_override("font", MenuTheme.titles())
	add_child(label)


func _paragraph(text: String) -> void:
	if text.is_empty():
		return
	var copy := InspectionLeaf.Paragraph.new()
	copy.text = text
	add_child(copy)


func _label(text: String, points := 16, ink := InspectionLeaf.INK) -> Label:
	var label := Label.new()
	InspectionLeaf.paper_label(label, points, ink)
	label.text = text
	return label
