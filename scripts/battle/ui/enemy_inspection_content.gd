extends VBoxContainer
class_name EnemyInspectionContent

# 敌人详情的原生排版：数值网格、短风格、逐条意图。滚动由外层现有详情容器负责。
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
	add_theme_constant_override("separation", 8)
	_heading("基础数值")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 5)
	add_child(grid)
	for stat in model.stats:
		var left := _label(stat.label)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(left)
		var right := _label(stat.value)
		right.autowrap_mode = TextServer.AUTOWRAP_OFF
		right.custom_minimum_size.x = 110
		right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(right)
	_heading("战斗风格")
	add_child(_label(model.style_text))
	_heading("实时意图 · " + model.scheme)
	if not model.get("move_summary", "").is_empty():
		add_child(_label(model.move_summary))
	elif model.intent_rows.is_empty():
		add_child(_label("无主动意图"))
	elif model.unallocated:
		add_child(_label("所示为预算上限；开场移动结算后分配。"))
	for row in model.intent_rows:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 3)
		add_child(box)
		box.add_child(_label(("备用" if row.fallback else "主意图 %d" % (row.index + 1)) + " · " + row.label))
		var budget := "%d / %d AP 剩余" % [row.remaining, row.allocation] if row.allocated else "上限 %d AP" % row.cap
		if row.get("move", false):
			budget = "基础 %d AP" % row.cap
		if row.fallback and not row.allocated:
			budget = "最多 %d AP，取主意图剩余" % row.cap
		box.add_child(_label(budget + " · " + row.status))
		box.add_child(_label(row.reason if not row.reason.is_empty() else row.target))
		add_child(HSeparator.new())
	for special in model.specials:
		add_child(_label("特性行动 · " + special))
	var toggle := Button.new()
	toggle.text = ("收起" if _traits_expanded else "查看") + ("特性" if model.get("uses_moves", false) else "特性与牌区")
	toggle.pressed.connect(func():
		_traits_expanded = not _traits_expanded
		configure(_model, true))
	add_child(toggle)
	if _traits_expanded:
		add_child(_label(model.traits_text))

func _heading(text: String) -> void:
	var label := _label(text)
	label.add_theme_font_size_override("font_size", 17)
	add_child(label)

func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", BattleTheme.INK)
	label.add_theme_font_size_override("font_size", 16)
	return label
