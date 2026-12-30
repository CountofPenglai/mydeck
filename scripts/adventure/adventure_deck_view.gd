extends VBoxContainer
class_name AdventureDeckView

const CARD_CONTENT := preload("res://scripts/battle/ui/card_inspection_content.gd")

var card_list := ItemList.new()
var detail := CARD_CONTENT.new()
var summary := Label.new()
var empty_label := Label.new()
var _hero: CharacterState
var _stacks: Array[CardStack] = []


func _init() -> void:
	name = "AdventureDeckView"
	theme = MenuTheme.create_theme(true)
	custom_minimum_size = Vector2(820, 456)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	card_list.icon_mode = ItemList.ICON_MODE_TOP
	card_list.fixed_column_width = 122
	card_list.max_columns = 0
	card_list.fixed_icon_size = Vector2i(108, 108)
	card_list.same_column_width = true
	card_list.max_text_lines = 2
	card_list.add_theme_constant_override("h_separation", 12)
	card_list.add_theme_constant_override("v_separation", 12)
	card_list.add_theme_stylebox_override("panel", MenuTheme.box(MenuTheme.DARK, MenuTheme.LINE))
	for state in ["selected", "selected_focus"]:
		card_list.add_theme_stylebox_override(state, MenuTheme.box(MenuTheme.PRESSED, MenuTheme.ACCENT))
	card_list.item_selected.connect(_select_card)
	columns.add_child(card_list)
	RarityRim.frame_grid(card_list)
	detail.custom_minimum_size = Vector2(BattleTheme.DETAIL_WIDTH, 424)
	detail.size_flags_horizontal = Control.SIZE_SHRINK_END
	detail.enable_reading()
	columns.add_child(detail)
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
		var card: CardData = card_stack.card_data
		var caption: String = card.card_name + ("  ×%d" % card_stack.count if card_stack.count > 1 else "")
		var index := card_list.add_item(caption, RarityRim.thumbnail(card.artwork))
		card_list.set_item_metadata(index, card.rarity)
		card_list.set_item_tooltip(index, card.get_rarity_label())
	summary.text = "共 %d 张　·　基础费用" % count
	detail.visible = not _stacks.is_empty()
	empty_label.visible = _stacks.is_empty()
	if not _stacks.is_empty():
		card_list.select(0)
		_select_card(0)


func _select_card(index: int) -> void:
	var card_stack := _stacks[index]
	detail.read_card(card_stack.card_data, {}, infusion_note(_hero, card_stack))


static func infusion_note(hero: CharacterState, card_stack: CardStack) -> String:
	var modifier := hero.card_adventure_modifiers.get(card_stack.stack_id, {}) as Dictionary
	var element := int(modifier.get("element", BattleSurfaceState.Element.NONE))
	var infusion := ""
	if BattleSurfaceState.BASE_ELEMENTS.has(element):
		infusion = "灌注　%s元素" % BattleSurfaceState.label(element)
	return infusion
