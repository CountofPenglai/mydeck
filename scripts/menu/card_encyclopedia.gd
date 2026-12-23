extends Control
class_name CardEncyclopedia

signal back_requested

const DEFAULT_CATALOG := preload("res://resources/card_catalog.tres")

var catalog: CardCatalog
var search_edit: LineEdit
var class_tabs: TabBar
var rarity_filter: OptionButton
var card_list: ItemList
var count_label: Label
var detail_title: Label
var detail_meta: Label
var detail_body: InspectionLeaf.Paragraph
var detail_rules: Label
var artwork: TextureRect
var orientation_button: Button
var filtered: Array[CardData] = []
var selected_card: CardData
var inverted := false
var _page := CardInspectionContent.new()
var _empty := MenuTheme.label("没有符合条件的卡牌。请调整筛选条件。", 17)


func _ready() -> void:
	theme = MenuTheme.create_theme()
	MenuTheme.shade(self, 0.91)
	if catalog == null:
		catalog = DEFAULT_CATALOG
	var root := VBoxContainer.new()
	MenuTheme.margin(self, 24).add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := MenuTheme.label("卡牌图鉴", 32)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var back := MenuTheme.button("返回主菜单")
	back.pressed.connect(func() -> void: back_requested.emit())
	header.add_child(back)
	class_tabs = TabBar.new()
	class_tabs.name = "ClassTabs"
	class_tabs.custom_minimum_size.x = 510
	class_tabs.clip_tabs = false
	class_tabs.tab_alignment = TabBar.ALIGNMENT_LEFT
	class_tabs.add_theme_color_override("font_selected_color", Color("#fff2cd"))
	class_tabs.add_theme_color_override("font_unselected_color", MenuTheme.INK)
	class_tabs.add_theme_color_override("font_hovered_color", MenuTheme.INK)
	class_tabs.add_theme_stylebox_override("tab_selected", MenuTheme.box(MenuTheme.PRESSED, MenuTheme.ACCENT, 2))
	class_tabs.add_theme_stylebox_override("tab_unselected", MenuTheme.box(MenuTheme.DARK, MenuTheme.LINE))
	class_tabs.add_theme_stylebox_override("tab_hovered", MenuTheme.box(MenuTheme.HOVER, MenuTheme.ACCENT))
	class_tabs.add_theme_stylebox_override("tab_focus", MenuTheme.box(Color.TRANSPARENT, MenuTheme.ACCENT, 2))
	for value in CardEnums.CardClass.values():
		if value != CardEnums.CardClass.NEUTRAL:
			class_tabs.add_tab(CardEnums.class_label(value))
			class_tabs.set_tab_metadata(class_tabs.tab_count - 1, value)
	class_tabs.add_tab(CardEnums.class_label(CardEnums.CardClass.NEUTRAL))
	class_tabs.set_tab_metadata(class_tabs.tab_count - 1, CardEnums.CardClass.NEUTRAL)
	class_tabs.add_tab("全部")
	class_tabs.set_tab_metadata(class_tabs.tab_count - 1, -1)

	var filters := HBoxContainer.new()
	root.add_child(filters)
	filters.add_child(class_tabs)
	search_edit = LineEdit.new()
	search_edit.placeholder_text = "搜索卡名 / 逆位名称"
	search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filters.add_child(search_edit)
	rarity_filter = OptionButton.new()
	rarity_filter.add_item("全部稀有度")
	rarity_filter.set_item_metadata(0, -1)
	for value in CardCatalog.RARITY_ORDER:
		rarity_filter.add_item(CardEnums.rarity_label(value))
		rarity_filter.set_item_metadata(rarity_filter.item_count - 1, value)
	filters.add_child(rarity_filter)
	count_label = MenuTheme.label("")
	header.add_child(count_label)
	header.move_child(back, -1)
	count_label.add_theme_color_override("font_color", MenuTheme.MUTED)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(columns)
	card_list = ItemList.new()
	card_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_list.icon_mode = ItemList.ICON_MODE_TOP
	card_list.fixed_column_width = 136
	card_list.max_columns = 0
	card_list.max_text_lines = 2
	card_list.same_column_width = true
	card_list.add_theme_font_size_override("font_size", 16)
	card_list.add_theme_constant_override("h_separation", 12)
	card_list.add_theme_constant_override("v_separation", 12)
	card_list.add_theme_constant_override("icon_margin", 7)
	card_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_list.add_theme_color_override("font_color", MenuTheme.INK)
	card_list.add_theme_stylebox_override("panel", MenuTheme.box(Color("10191ddd"), MenuTheme.LINE))
	card_list.add_theme_color_override("font_selected_color", Color("#fff2cd"))
	card_list.add_theme_stylebox_override("selected", MenuTheme.box(MenuTheme.PRESSED, MenuTheme.INK))
	card_list.add_theme_stylebox_override("selected_focus", MenuTheme.box(MenuTheme.PRESSED, MenuTheme.ACCENT, 2))
	card_list.fixed_icon_size = Vector2i(119, 119)
	columns.add_child(card_list)
	RarityRim.frame_grid(card_list)
	_page.enable_reading(true)
	columns.add_child(_page)
	detail_title = _page.title
	detail_meta = _page.meta
	detail_body = _page.main_rules
	detail_rules = _page.detailed_rules
	orientation_button = _page.face_button
	artwork = _page.face.artwork
	_page.face_requested.connect(func() -> void: inverted = not inverted)
	_empty.custom_minimum_size.x = BattleTheme.DETAIL_WIDTH
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	columns.add_child(_empty)
	search_edit.text_changed.connect(func(_text: String) -> void: refresh_cards())
	class_tabs.tab_changed.connect(func(_index: int) -> void: refresh_cards())
	rarity_filter.item_selected.connect(func(_index: int) -> void: refresh_cards())
	card_list.item_selected.connect(func(index: int) -> void: show_card(filtered[index]))
	refresh_cards()
	search_edit.grab_focus()


func refresh_cards() -> void:
	filtered = catalog.query(int(class_tabs.get_tab_metadata(class_tabs.current_tab)), int(rarity_filter.get_selected_metadata()), search_edit.text)
	card_list.clear()
	card_list.get_v_scroll_bar().value = 0.0
	for card in filtered:
		var index := card_list.add_item("%s\n%d AP" % [card.card_name, card.ap_cost], RarityRim.thumbnail(card.artwork if card.artwork != null else MenuTheme.PAPER))
		card_list.set_item_metadata(index, card.rarity)
		card_list.set_item_tooltip(index, card.get_rarity_label() + " · " + card.get_class_label())
	count_label.text = "%s · %s · %d 张卡牌" % [
		class_tabs.get_tab_title(class_tabs.current_tab),
		rarity_filter.get_item_text(rarity_filter.selected),
		filtered.size()
	]
	if filtered.is_empty():
		show_card(null)
	else:
		card_list.select(0)
		show_card(filtered[0])


func show_card(card: CardData, show_inverted: bool = false) -> void:
	selected_card = card
	inverted = show_inverted and card != null and card.is_druid_dual_card
	_empty.visible = card == null
	_page.visible = card != null
	if card == null:
		artwork.texture = null
		for field in [detail_title, detail_meta, detail_body, detail_rules]:
			field.text = ""
		return
	_page.read_card(card, {}, "", inverted)
	if card.artwork == null:
		artwork.texture = MenuTheme.PAPER
	artwork.tooltip_text = "" if card.artwork != null else "暂无插画"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_requested.emit()
