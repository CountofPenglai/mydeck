extends VBoxContainer

## 只重排货架显示。摊位持有原库存的索引，补货也不改变已有商品的购买目标。
const Folio := preload("res://scripts/adventure/adventure_folio.gd")
const WOOD := preload("res://assets/art/ui/folio/market_counters.webp")
const TRADERS := preload("res://assets/art/ui/folio/market_traders.webp")
var _black := false


static func illustration(sheet: Texture2D, black: bool) -> TextureRect:
	var region := AtlasTexture.new()
	region.atlas = sheet
	var h := sheet.get_height() / 2
	region.region = Rect2(0, h if black else 0, sheet.get_width(), h)
	region.filter_clip = true
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.texture = region
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _init() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)


func display(black: bool, party: Array, stock: Array[Dictionary], goods: Array) -> void:
	_black = black
	var cards := {}
	var curios := []
	var gear := []
	var potions := []
	for i in stock.size():
		var entry := stock[i]
		match entry.kind:
			"card":
				if not cards.has(entry.hero_id):
					cards[entry.hero_id] = []
				cards[entry.hero_id].append(goods[i])
			"relic":
				curios.append(goods[i])
			"equipment":
				gear.append(goods[i])
			"consumable":
				potions.append(goods[i])
	if not cards.is_empty():
		_card_rows(party, cards)
	var goods_row: Array = gear + potions
	if not black:
		_goods(goods_row, 7, 0.82)
		return
	# 上层先摆装备，再摆秘药。补货只把多出的药剂移到下层，奇物始终放在下层。
	var top := clampi(ceili((goods_row.size() + curios.size()) * 0.5), gear.size(), goods_row.size())
	if top > 0:
		_goods(goods_row.slice(0, top), top, 1.13)
	_goods(curios + goods_row.slice(top), 5, 1.0)


func _card_rows(party: Array, groups: Dictionary) -> void:
	var by_owner := []
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 0)
	heading.custom_minimum_size.y = 46
	add_child(heading)
	# 同一职业补到五、六张时扩为三列，保持两层。人物标题使用同一组宽度。
	var rows := 1 if groups.size() == 1 and groups.values()[0].size() <= 4 else 2
	var widths: Array[int] = []
	for hero: CharacterState in party:
		if hero == null or not groups.has(hero.adventure_character_id):
			continue
		var cards: Array = groups[hero.adventure_character_id]
		by_owner.append(cards)
		var slots := ceili(float(cards.size()) / rows)
		widths.append(slots)
		var owner := HBoxContainer.new()
		owner.size_flags_horizontal = SIZE_EXPAND_FILL
		owner.size_flags_stretch_ratio = slots
		owner.alignment = BoxContainer.ALIGNMENT_CENTER
		owner.add_theme_constant_override("separation", 9)
		heading.add_child(owner)
		owner.add_child(Folio.rule())
		var portrait := TextureRect.new()
		portrait.texture = BattleTheme.portrait_crop(MenuTheme.bust_for(hero))
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		portrait.custom_minimum_size = Vector2(42, 38)
		portrait.size_flags_vertical = SIZE_SHRINK_CENTER
		owner.add_child(portrait)
		var title := Folio.label(hero.get_character_name(), 18, Folio.GOLD)
		title.add_theme_font_override("font", MenuTheme.titles())
		title.tooltip_text = hero.get_character_name()
		title.mouse_filter = MOUSE_FILTER_PASS
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.custom_minimum_size.x = clampf(19 * title.text.length(), 44, 86)
		owner.add_child(title)
		owner.add_child(Folio.rule())
	for level in rows:
		var row := _rack(1.0)
		for index in by_owner.size():
			var group: Array = by_owner[index]
			var columns := widths[index]
			var column := HBoxContainer.new()
			column.add_theme_constant_override("separation", 0)
			column.size_flags_horizontal = SIZE_EXPAND_FILL
			column.size_flags_stretch_ratio = columns
			row.add_child(column)
			for tile in group.slice(level * columns, (level + 1) * columns):
				column.add_child(tile)


func _goods(items: Array, columns: int, ratio: float) -> void:
	for i in range(0, items.size(), columns):
		var row := _rack(ratio)
		for button in items.slice(i, i + columns):
			row.add_child(button)


func removal_cards(black: bool, buttons: Array) -> void:
	_black = black
	_goods(buttons, 5, 1.0)


func _rack(ratio: float) -> HBoxContainer:
	var rack := PanelContainer.new()
	rack.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	rack.size_flags_vertical = SIZE_EXPAND_FILL
	rack.size_flags_stretch_ratio = ratio
	rack.custom_minimum_size.y = 221 if _black else 132
	add_child(rack)
	rack.add_child(illustration(WOOD, _black))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	rack.add_child(row)
	return row
