extends VBoxContainer
class_name AdventureDeckView

const CARD_CONTENT := preload("res://scripts/battle/ui/card_inspection_content.gd")

var card_list := ItemList.new()
var detail := CARD_CONTENT.new()
var summary := Label.new()
var rules_button := Button.new()
var empty_label := Label.new()
var _hero: CharacterState
var _stacks: Array[CardStack] = []
var _selected := -1
var _inverted := false
var _rules_expanded := false


func _init() -> void:
	name = "AdventureDeckView"
	theme = BattleTheme.create()
	custom_minimum_size = Vector2(820, 456)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	summary.add_theme_font_size_override("font_size", 16)
	add_child(summary)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(columns)
	card_list.custom_minimum_size = Vector2(300, 424)
	card_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_list.add_theme_font_size_override("font_size", 16)
	card_list.item_selected.connect(_select_card)
	columns.add_child(card_list)
	detail.custom_minimum_size = Vector2(BattleTheme.DETAIL_WIDTH, 424)
	detail.size_flags_horizontal = Control.SIZE_SHRINK_END
	detail.pin_button.hide()
	detail.close_button.hide()
	detail.face_requested.connect(_toggle_face)
	columns.add_child(detail)
	add_child(rules_button)
	detail.attach_rules_button(rules_button)
	rules_button.pressed.connect(_toggle_rules)
	empty_label.text = "当前卡组为空。"
	empty_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	columns.add_child(empty_label)


func bind_hero(hero: CharacterState) -> void:
	_hero = hero
	_stacks.clear()
	card_list.clear()
	var count := 0
	# 只在查看时组装牌库投影，业不能通过普通删牌或改牌服务操作。
	var displayed := hero.deck.duplicate()
	for card in hero.create_industry_cards():
		var entry := CardStack.new()
		entry.card_data = card
		entry.stack_id = card.bound_curse_instance.instance_id
		displayed.append(entry)
	for card_stack in displayed:
		if card_stack == null or card_stack.card_data == null or card_stack.count <= 0:
			continue
		_stacks.append(card_stack)
		count += card_stack.count
		card_list.add_item("%s  ×%d" % [card_stack.card_data.card_name, card_stack.count])
	summary.text = "共 %d 张 · 点击卡牌查看详情 · 显示基础费用" % count
	detail.visible = not _stacks.is_empty()
	empty_label.visible = _stacks.is_empty()
	_selected = -1
	if not _stacks.is_empty():
		card_list.select(0)
		_select_card(0)


func _select_card(index: int) -> void:
	_selected = index
	_inverted = false
	_rules_expanded = false
	_refresh_detail()


func _toggle_face() -> void:
	_inverted = not _inverted
	_rules_expanded = false
	_refresh_detail()


func _toggle_rules() -> void:
	_rules_expanded = not _rules_expanded
	_refresh_detail()


func _refresh_detail() -> void:
	if _selected < 0 or _selected >= _stacks.size():
		return
	var card_stack := _stacks[_selected]
	var card := card_stack.card_data
	var context := {"druid_orientation": CardEnums.DruidOrientation.INVERTED if _inverted else CardEnums.DruidOrientation.UPRIGHT}
	if _inverted:
		context["inspection_orientation"] = CardEnums.DruidOrientation.INVERTED
	detail.configure(card, context, _rules_expanded)
	detail.face_button.text = "查看正位" if _inverted else "查看逆位"
	rules_button.visible = not card.get_resolution_rules_for_context(context).strip_edges().is_empty()
	rules_button.text = "收起详细裁定" if _rules_expanded else "详细裁定"
	var modifier := _hero.card_adventure_modifiers.get(card_stack.stack_id, {}) as Dictionary
	var element := int(modifier.get("element", BattleSurfaceState.Element.NONE))
	if BattleSurfaceState.BASE_ELEMENTS.has(element):
		detail.runtime.text += ("\n" if not detail.runtime.text.is_empty() else "") + "本次冒险灌注：%s元素" % BattleSurfaceState.label(element)
		detail.runtime.visible = true
