extends MarginContainer

## 同一阅读栏展示商品、诅咒代价或即将删去的牌。文字过长只滚动正文。
const Folio := preload("res://scripts/adventure/adventure_folio.gd")


func _init() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	custom_minimum_size.x = InspectionLeaf.WIDTH


func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


func inspect_card(data: CardData, note := "") -> void:
	clear()
	var page := CardInspectionContent.new()
	add_child(page)
	page.enable_reading()
	page.read_card(data, {}, note)


func inspect_item(item: ItemData, illustration: Texture2D) -> void:
	clear()
	if item is EquipmentData:
		var page := EquipmentInspection.new()
		add_child(page)
		page.configure(item)
		return
	var panel := PanelContainer.new()
	FolioTrim.frame(panel, MenuTheme.DARK, MenuTheme.LINE, 16)
	add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	panel.add_child(stack)
	var category := "药水"
	var ink := Folio.JADE
	var secret := item is ConsumableData and AdventurePotionService.SECRET.has(item)
	if item is CurioData:
		category = "奇物  ·  " + ["奇异", "珍稀", "传奇"][item.quality]
		ink = [Folio.JADE, Color("e1b3f3"), Folio.GOLD][item.quality]
	elif secret:
		category = "秘传药剂  ·  成品"
		ink = Color("e1b3f3")
	var kind := Folio.label(category, 16, ink)
	if secret:
		kind.tooltip_text = "仅购买成品，不解锁配方"
		kind.mouse_filter = MOUSE_FILTER_PASS
	kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(kind)
	var art := TextureRect.new()
	art.texture = illustration
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.size_flags_vertical = SIZE_EXPAND_FILL
	art.custom_minimum_size.y = 86
	art.size_flags_stretch_ratio = 1.3
	stack.add_child(art)
	var caption := Folio.label(item.item_name, 23, Folio.GOLD)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(caption)
	stack.add_child(Folio.rule())
	var body := _reading_area(stack)
	var rules := item.description
	if item is CurioData and item.power.is_empty():
		rules = rules.replace("（占位奇物，暂无效果）", "（暂无效果）")
	var desc := Folio.label(rules, 17)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_constant_override("line_spacing", 4)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(desc)


func inspect_curse(curse: CurseDefinition) -> void:
	clear()
	var panel := PanelContainer.new()
	FolioTrim.frame(panel, Color("261820"), Color("976048"), 14)
	add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	panel.add_child(stack)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 12)
	title.add_child(Folio.seal(Folio.Seal.CURSE, 35))
	title.add_child(Folio.label(curse.display_name + "之业", 23, Folio.CORAL))
	title.add_child(Folio.rule())
	stack.add_child(title)
	var body := _reading_area(stack)
	for entry in [["业", curse.industry_description, Folio.CORAL], ["报", curse.report_description, Folio.JADE]]:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 9)
		body.add_child(line)
		var seal := Folio.label(entry[0], 17, entry[2])
		seal.add_theme_stylebox_override("normal", Folio.plate(Color("16131a"), entry[2], 4))
		seal.size_flags_vertical = SIZE_SHRINK_BEGIN
		line.add_child(seal)
		var rules := Folio.label(entry[1], 16)
		rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rules.size_flags_horizontal = SIZE_EXPAND_FILL
		rules.add_theme_constant_override("line_spacing", 3)
		line.add_child(rules)


func _reading_area(stack: VBoxContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	InspectionLeaf.scrollbar(scroll)
	stack.add_child(scroll)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(box)
	return box
