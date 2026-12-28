extends VBoxContainer

signal points_changed

var member: ExpeditionMember
var _minus: Array[Button] = []
var _plus: Array[Button] = []
var _scores: Array[Label] = []
var _health := MenuTheme.label("", 16)
var _derived := MenuTheme.label("", 15)
var _left := MenuTheme.label("", 16)


func _init(entry: ExpeditionMember) -> void:
	member = entry
	add_theme_constant_override("separation", 6)
	var line := HBoxContainer.new()
	add_child(line)
	_health.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_health)
	line.add_child(_left)
	var reset := MenuTheme.button("重置")
	reset.custom_minimum_size.y = 30
	reset.add_theme_font_size_override("font_size", 15)
	reset.pressed.connect(func() -> void:
		member.reset()
		_refresh()
	)
	line.add_child(reset)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 8)
	add_child(stats)
	for i in 3:
		var attribute := VBoxContainer.new()
		attribute.add_theme_constant_override("separation", 1)
		attribute.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stats.add_child(attribute)
		var name_label := MenuTheme.label(ExpeditionMember.ATTRIBUTES[i], 16)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		attribute.add_child(name_label)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 1)
		attribute.add_child(row)
		_minus.append(_step(row, i, -1))
		var score := MenuTheme.label("", 21)
		score.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		score.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(score)
		_scores.append(score)
		_plus.append(_step(row, i, 1))
	add_child(_derived)
	_refresh()


func _step(row: HBoxContainer, index: int, amount: int) -> Button:
	var button := MenuTheme.button("−" if amount < 0 else "+")
	button.custom_minimum_size = Vector2(31, 35)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := MenuTheme.box(MenuTheme.DARK, MenuTheme.LINE)
		if state == "disabled":
			style.border_color = Color("354442")
		elif state == "hover" or state == "focus":
			style.bg_color = MenuTheme.HOVER if state == "hover" else Color.TRANSPARENT
			style.border_color = MenuTheme.ACCENT
		style.set_content_margin_all(2)
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(func() -> void:
		member.adjust(index, amount)
		_refresh()
	)
	row.add_child(button)
	return button


func _refresh() -> void:
	var hero := member.preview
	# 购点预览与战斗共用职业、装备和取整规则，不触发开战收益。
	var unit := BattleUnitState.new()
	unit.setup_player(1, hero, 24.0)
	var config := preload("res://resources/battle/sample_battle_config.tres") as BattleConfig
	_derived.text = "移动 %d 格　疾跑 +%d　护甲上限 %d\n起手 %d 张　手牌上限 %d 张" % [
		unit.get_move_distance(config), unit.dash_gain(config), unit.get_armor_limit(),
		unit.get_starting_hand_size(config), unit.get_hand_limit(config)]
	_health.text = "生命 %d" % hero.get_max_health()
	_left.text = "余 %d 点" % member.remaining()
	_left.add_theme_color_override("font_color", MenuTheme.ACCENT if member.remaining() else MenuTheme.MUTED)
	for i in 3:
		var score := member.values[i]
		_scores[i].text = str(score)
		_scores[i].tooltip_text = "%s伤害加值 +%d" % [ExpeditionMember.ATTRIBUTES[i], CharacterAttributeRules.get_damage_bonus(score)]
		_scores[i].add_theme_color_override("font_color", MenuTheme.ACCENT if score != member.base[i] else MenuTheme.INK)
		_minus[i].disabled = not member.can_adjust(i, -1)
		_plus[i].disabled = not member.can_adjust(i, 1)
	points_changed.emit()
