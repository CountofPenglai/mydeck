extends Control

signal back_requested
signal depart(party: Array[ExpeditionMember], seed_value: int)

const DESCRIPTIONS := [
	"剑盾守住前线。进入架势，以终势收招。",
	"借地形与机关周旋。连击满十点，迎来猎杀时刻。",
	"人兽两形，卡牌的正逆两面各有用途。",
]
var members: Array[ExpeditionMember] = []
var fields: Array[LineEdit] = []
var seed_input := LineEdit.new()
var start := MenuTheme.button("启程", "DepartButton")
var note := MenuTheme.label("", 16)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	MenuTheme.shade(self, 0.87)
	var root := VBoxContainer.new()
	MenuTheme.margin(self, 28).add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := MenuTheme.label("远征名册", 32)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var back := MenuTheme.button("返回主菜单")
	header.add_child(back)
	back.pressed.connect(func() -> void: back_requested.emit())
	var party := HBoxContainer.new()
	party.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(party)
	for i in AdventureSessionService.HERO_PATHS.size():
		var template := load(AdventureSessionService.HERO_PATHS[i]) as CharacterState
		var entry := ExpeditionMember.new(template)
		members.append(entry)
		party.add_child(_member(entry, i))
	var footer := HBoxContainer.new()
	root.add_child(footer)
	seed_input.placeholder_text = "地图种子 · 留空随机"
	seed_input.max_length = 10
	seed_input.custom_minimum_size.x = 246
	footer.add_child(seed_input)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_points_changed()
	footer.add_child(note)
	FolioTrim.emphasize(start)
	start.custom_minimum_size.x = 196
	start.pressed.connect(_go)
	footer.add_child(start)
	start.grab_focus()


func _member(entry: ExpeditionMember, index: int) -> PanelContainer:
	var hero := entry.preview
	var panel := PanelContainer.new()
	FolioTrim.frame(panel, MenuTheme.DEEP, MenuTheme.LINE, 13)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	panel.add_child(col)
	var painting := TextureRect.new()
	var bust := AtlasTexture.new()
	bust.atlas = MenuTheme.PORTRAITS[index]
	var extent := bust.atlas.get_size()
	bust.region = Rect2(0, 0, extent.x, extent.y * 0.54)
	painting.texture = bust
	painting.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	painting.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	painting.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(painting)
	col.add_theme_constant_override("separation", 7)
	var row := HBoxContainer.new()
	row.add_child(MenuTheme.label(hero.get_class_label(), 23))
	var field := LineEdit.new()
	field.placeholder_text = hero.get_character_name()
	field.text = field.placeholder_text
	field.max_length = ExpeditionMember.NAME_LENGTH
	field.select_all_on_focus = true
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.append(field)
	row.add_child(field)
	col.add_child(row)
	var stats := preload("res://scripts/menu/register_attributes.gd").new(entry)
	stats.points_changed.connect(_points_changed)
	col.add_child(stats)
	var desc := MenuTheme.label(DESCRIPTIONS[index], 16)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.y = 51
	desc.add_theme_color_override("font_color", MenuTheme.MUTED)
	col.add_child(desc)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 5)
	col.add_child(cards)
	for stack in hero.deck:
		if stack == null or stack.card_data == null:
			continue
		var button := MenuTheme.button("")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 60
		button.tooltip_text = stack.get_display_name() + " · 点击查看详情"
		button.pressed.connect(_inspect.bind(stack.card_data))
		cards.add_child(button)
		var thumbnail := TextureRect.new()
		thumbnail.texture = stack.card_data.artwork
		thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumbnail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(thumbnail)
		RarityRim.frame_icon(thumbnail, stack.card_data.rarity)
		thumbnail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
		var count := MenuTheme.label("×%d" % stack.count, 15)
		count.add_theme_color_override("font_outline_color", Color.BLACK)
		count.add_theme_constant_override("outline_size", 5)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumbnail.add_child(count)
		count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	return panel


func _inspect(card: CardData) -> void:
	var popup := PopupPanel.new()
	var dim := ColorRect.new()
	dim.color = Color("020b10a0")
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	popup.name = "StartingCard"
	popup.add_theme_stylebox_override("panel", MenuTheme.box(MenuTheme.DARK, MenuTheme.LINE))
	add_child(popup)
	var page := CardInspectionContent.new()
	popup.add_child(page)
	page.enable_reading()
	page.close_button.show()
	page.close_requested.connect(popup.hide)
	popup.popup_hide.connect(dim.queue_free)
	popup.popup_hide.connect(popup.queue_free)
	popup.popup_centered(Vector2i(InspectionLeaf.WIDTH + 16, 552))
	page.read_card(card)


func _points_changed() -> void:
	var left := 0
	for entry in members:
		left += entry.remaining()
	start.disabled = left != 0
	note.text = "点击名字可改名。每人独立购点，每项 3 至 7 点，先减后加。" if left == 0 else "还有 %d 点待分配。每位队员的点数独立使用。" % left


func _go() -> void:
	if start.disabled:
		return
	var digits := seed_input.text.strip_edges()
	if not digits.is_empty() and (not digits.is_valid_int() or digits.to_int() < 1 or digits.to_int() > 4294967295):
		note.text = "种子应为 1 至 4294967295 的整数。"
		return
	var names: Array[String] = []
	for field in fields:
		var entry := field.text.strip_edges()
		if entry.contains("[") or entry.contains("]"):
			note.text = "名字中不能含有方括号。"
			return
		if entry.is_empty():
			entry = field.placeholder_text
		if names.has(entry):
			note.text = "请为队员取不同的名字，方便辨认。"
			return
		names.append(entry)
	for i in names.size():
		members[i].travel_name = names[i]
	depart.emit(members, digits.to_int())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_requested.emit()
