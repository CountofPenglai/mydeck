extends Node

var failures := 0

func _ready() -> void:
	if not ResourceLoader.exists("res://resources/card_catalog.tres"):
		_check(false, "export-safe card catalog missing")
	else:
		await _exercise_catalog()
	print("CARD_ENCYCLOPEDIA: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _exercise_catalog() -> void:
	var script: Script = load("res://scripts/menu/card_catalog.gd")
	var catalog: Resource = script.new()
	var dual := CardData.new()
	dual.card_id = &"test_dual"
	dual.card_name = "测试正位"
	dual.is_druid_dual_card = true
	dual.inverted_name = "测试逆位"
	dual.inverted_ap_cost = 3
	dual.inverted_card_text = "逆位规则正文"
	dual.inverted_resolution_rules = "逆位详细裁定"
	dual.allowed_classes = PackedInt32Array([CardEnums.CardClass.WARRIOR, CardEnums.CardClass.DRUID])
	var basic := CardData.new()
	basic.card_id = &"test_basic"
	basic.card_name = "基础样本"
	basic.rarity = CardEnums.Rarity.BASIC
	var cards: Array[CardData] = [dual, basic, dual]
	catalog.cards = cards
	_check(catalog.query().size() == 2, "duplicate resources deduplicated")
	_check(catalog.query()[0] == basic, "basic sorted before common")
	_check(catalog.query(CardEnums.CardClass.DRUID, -1, "  逆位 ").size() == 1, "multiclass and reverse-name search")
	_check(catalog.query(CardEnums.CardClass.NEUTRAL).size() == 1, "explicit multiclass not misclassified neutral")
	_check(catalog.query(-1, CardEnums.Rarity.BASIC).size() == 1, "rarity filter")
	_check(catalog.query(-1, -1, "不存在").is_empty(), "empty search result")
	var real: Resource = load("res://resources/card_catalog.tres")
	var paths: Array[String] = []
	for card in real.query():
		_check(card != null, "all references load")
		paths.append(card.resource_path)
	var rewards := load("res://resources/adventure_reward_catalog.tres") as AdventureRewardCatalog
	var reward_before := rewards.cards.duplicate()
	for card in rewards.cards:
		_check(paths.has(card.resource_path), "reward card included: " + card.card_name)
	for hero_path in AdventureSessionService.HERO_PATHS:
		var hero := load(hero_path) as CharacterState
		for stack in hero.deck:
			_check(paths.has(stack.card_data.resource_path), "starter included")
	for path in ["res://resources/cards/curse_disease.tres", "res://resources/cards/monster_cards/temporary_jinx.tres", "res://resources/cards/curse_industry_blood.tres"]:
		_check(paths.has(path), "player-generated curse included")
	var service := AdventureRewardService.new()
	for id in [CardIds.RANGER_HUNTER_THREE_ACTS, CardIds.RANGER_STEAL_PLAN, CardIds.DRUID_CURSE_PRAYER,
			CardIds.CURSE_INDUSTRY_DISEASE, CardIds.CURSE_INDUSTRY_GREED, CardIds.CURSE_INDUSTRY_PASSING,
			CardIds.CURSE_INDUSTRY_UNBOUND, CardIds.CURSE_INDUSTRY_GOSPEL, CardIds.CURSE_INDUSTRY_COUNTERFEIT]:
		_check(CardRegistry.get_card(id) != null, "archived ID still resolves: " + str(id))
		_check(not paths.has(CardDefinitionIndex.PATHS[id]) and service.create_card_stack(id, "archive") == null, "archived card unavailable: " + str(id))
		for definition in CurseCatalog.load_definitions():
			_check(definition.industry_card.card_id != id, "archived curse not offered: " + str(id))
	_check(not paths.has("res://resources/cards/monster_cards/approach_bite.tres"), "enemy-only card excluded")
	var page: Control = load("res://scenes/ui/card_encyclopedia.tscn").instantiate()
	page.catalog = catalog
	add_child(page)
	await get_tree().process_frame
	_check(page.class_tabs.get_tab_metadata(page.class_tabs.current_tab) == CardEnums.CardClass.WARRIOR, "encyclopedia opens on warrior category")
	_check(page.filtered.size() == 1 and page.filtered[0] == dual, "default category only shows matching cards")
	var basic_index := CardCatalog.RARITY_ORDER.find(CardEnums.Rarity.BASIC) + 1
	page.rarity_filter.select(basic_index)
	page.rarity_filter.item_selected.emit(basic_index)
	_check(page.filtered.is_empty() and page.selected_card == null, "class and rarity filters combine")
	for index in range(page.class_tabs.tab_count):
		if page.class_tabs.get_tab_metadata(index) == CardEnums.CardClass.NEUTRAL:
			page.class_tabs.current_tab = index
	_check(page.filtered.size() == 1 and page.filtered[0] == basic, "changing category keeps the rarity filter")
	_check(page.count_label.text.contains("中立") and page.count_label.text.contains("基础"), "summary identifies active filters")
	page.class_tabs.current_tab = 0
	page.rarity_filter.select(0)
	page.rarity_filter.item_selected.emit(0)
	page.search_edit.text = "逆位"
	page.search_edit.text_changed.emit(page.search_edit.text)
	_check(page.filtered.size() == 1 and page.filtered[0] == dual, "reverse-name search combines with category")
	page.search_edit.text = "不存在"
	page.search_edit.text_changed.emit(page.search_edit.text)
	_check(page.filtered.is_empty() and page.artwork.texture == null, "empty search clears stale details")
	page.search_edit.text = ""
	page.search_edit.text_changed.emit("")
	page.class_tabs.current_tab = page.class_tabs.tab_count - 1
	_check(page.filtered.size() == 2, "all category includes every eligible card")
	page.show_card(dual, true)
	var selected_style := page.card_list.get_theme_stylebox("selected") as StyleBoxFlat
	var panel_style := page.card_list.get_theme_stylebox("panel") as StyleBoxFlat
	var selected_background := panel_style.bg_color.blend(selected_style.bg_color)
	var selected_foreground: Color = page.card_list.get_theme_color("font_selected_color")
	_check(absf(selected_foreground.get_luminance() - selected_background.get_luminance()) > 0.35, "selected card text retains readable contrast")
	_check(page.detail_title.text.contains("测试逆位") and page._page.face.cost_label.text == "3 AP", "reverse name and cost")
	_check(page.detail_body.text.contains("逆位规则正文") and page.detail_rules.text.contains("逆位详细裁定"), "existing rules shown")
	_check(page._page.rules_button.visible and not page.detail_rules.visible, "ruling starts folded")
	page._page.rules_button.pressed.emit()
	_check(page.detail_rules.visible and page.detail_rules.text == "逆位详细裁定", "inspect a ruling on the reverse face")
	page._page.rules_button.pressed.emit()
	_check(not page.detail_rules.visible, "ruling folds back")
	_check(page.find_child("PlayButton", true, false) == null, "encyclopedia is read-only")
	_check(dual.card_name == "测试正位" and rewards.cards == reward_before, "browsing cannot mutate cards or rewards")
	page.show_card(basic)
	_check(not page._page.rules_button.visible and not page.detail_rules.visible, "no empty ruling placeholder")
	page.free()
	await _check_scrolling(real)


func _check_scrolling(real: CardCatalog) -> void:
	var page := preload("res://scenes/ui/card_encyclopedia.tscn").instantiate() as CardEncyclopedia
	add_child(page)
	page.class_tabs.current_tab = page.class_tabs.tab_count - 1
	await _check_frames(page.card_list, "catalog")
	page.free()
	var deck := AdventureDeckView.new()
	add_child(deck)
	deck.size = Vector2(940, 510)
	var hero := CharacterState.new()
	for card in real.query().slice(0, 39):
		var stack := CardStack.new()
		stack.card_data = card
		stack.count = 1
		hero.deck.append(stack)
	deck.bind_hero(hero)
	await _check_frames(deck.card_list, "deck")
	deck.free()


func _check_frames(list: ItemList, label: String) -> void:
	for i in 4:
		await get_tree().process_frame
	var bar := list.get_v_scroll_bar()
	var first := RarityRim.grid_icon_rect(list, 0)
	_check(bar.max_value - bar.page > list.get_item_rect(0).size.y, label + " needs several rows")
	for offset in [87, 216.7, bar.max_value, 0]:
		bar.value = offset
		await get_tree().process_frame
		var delta := first.position.y - RarityRim.grid_icon_rect(list, 0).position.y
		_check(absf(delta - bar.value) < 1.0, label + " border does not follow scrolling")
		var last := list.get_item_at_position(Vector2(60, list.size.y * .5))
		_check(last >= 0 and list.get_item_at_position(RarityRim.grid_icon_rect(list, last).get_center()) == last,
			label + " frame no longer encloses the matching card")

func _check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		printerr("CARD_ENCYCLOPEDIA: " + label)
