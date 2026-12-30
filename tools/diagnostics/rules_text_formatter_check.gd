extends Node

var _exit_code := 0


class FormatterUser:
	extends RefCounted

	func get_attack_range(_equipment_slot: String = "") -> int:
		return 5

	func get_card_ap_cost(_card: CardData, _context: Dictionary = {}) -> int:
		return 0


func _ready() -> void:
	_test_card_text()
	_test_equipment_text()
	_test_enemy_text()
	_test_curse_text()
	_test_dynamic_enemy_text()
	_test_resource_corpus()
	if _exit_code == 0:
		print("RULES_TEXT_FORMATTER_CHECK: PASS")
	get_tree().quit(_exit_code)


func _test_card_text() -> void:
	var card := load("res://resources/cards/relentless.tres") as CardData
	var card_text := RulesTextFormatter.format_card(card)
	_expect(card_text.contains("史诗 | 战士 | 技能 | 1 AP"), "card metadata")
	_expect(card_text.contains("余势："), "momentum prose")
	_expect(not card_text.contains("打出："), "ordinary effect has no play prefix")
	var contextual_card := CardData.new()
	contextual_card.card_name = "上下文测试"
	contextual_card.card_type = CardEnums.CardType.ATTACK
	contextual_card.target_type = CardEnums.TargetType.SINGLE
	contextual_card.ap_cost = 3
	contextual_card.range_modifier = 2
	contextual_card.is_choice_one_card = true
	contextual_card.description = "造成1点伤害。"
	contextual_card.card_text = "新版造成2点伤害。"
	var contextual_text := RulesTextFormatter.format_card(contextual_card, {
		"user": FormatterUser.new(),
		"effective_ap_cost": 1,
	})
	_expect(contextual_text.contains("1 AP"), "card uses effective AP context")
	_expect(contextual_text.contains("范围 7"), "card uses effective runtime range")
	_expect(contextual_text.contains("选择一项"), "choice-one structured tag")
	_expect(contextual_text.contains("新版造成2点伤害。") and not contextual_text.contains("造成1点伤害。"),
		"card text overrides legacy description")
	contextual_card.card_text = ""
	_expect(RulesTextFormatter.format_card(contextual_card).contains("造成1点伤害。"),
		"empty card text falls back to legacy description")
	var dual_card := CardData.new()
	dual_card.is_druid_dual_card = true
	dual_card.description = "正位旧版效果。"
	dual_card.inverted_description = "逆位旧版效果。"
	dual_card.card_text = "正位新版效果。"
	_expect(RulesTextFormatter.format_card(dual_card, {"druid_orientation": CardEnums.DruidOrientation.INVERTED}).contains("逆位旧版效果。"),
		"inverted legacy description keeps priority")
	var shadow := CardRegistry.get_card(CardIds.RANGER_SHADOW_PASSAGE)
	var assault := CardRegistry.get_card(CardIds.RANGER_PERILOUS_ASSAULT)
	_expect(not shadow.has_combo and not assault.has_combo, "starter reworks do not display a combo cost")
	var pounce := CardRegistry.get_card(CardIds.DRUID_WILD_POUNCE)
	var front := RulesTextFormatter.card_sections(pounce, {"druid_orientation": CardEnums.DruidOrientation.UPRIGHT})
	var back := RulesTextFormatter.card_sections(pounce, {"druid_orientation": CardEnums.DruidOrientation.INVERTED})
	_expect("移动" in front.facts and "冲锋" not in front.facts, "upright detail shows movement tag")
	_expect("冲锋" in back.facts and "移动" not in back.facts, "inverted detail shows charge tag")
	for name in ["ranger_hunting_ground_lockdown", "ranger_waiting_prey", "ranger_exotic_sampling", "battle_charge"]:
		var page := RulesTextFormatter.card_sections(load("res://resources/cards/%s.tres" % name) as CardData)
		_expect(not page.focus.contains("武器范围") and page.body.contains("格"), "independent placement range " + name)
	_test_weapon_range_labels()
	_test_ranger_combo_display_faces()


func _test_weapon_range_labels() -> void:
	var cases := {
		"battle_slam": "武器范围", "sentinel_strike": "武器范围 +2",
		"ranger_split_shot": "武器范围", "ranger_exotic_bottle": "远程配件射程",
		"gather_momentum_whirlwind": "余势 武器范围 +1", "barbaric_brawl": "武器范围（余势 +2）",
		"monster_cards/holy_sweep": "武器范围", "warrior_defensive_pursuit": "余势 武器范围",
	}
	for name in cases:
		var page := RulesTextFormatter.card_sections(load("res://resources/cards/%s.tres" % name) as CardData)
		_expect(page.traits.range == cases[name] and cases[name] in page.focus, "range field " + name)
		_expect("武器范围" not in page.body and "配件射程" not in page.body, "no repeated reach " + name)
	var rock := load("res://resources/cards/druid_rockfall.tres") as CardData
	var both := RulesTextFormatter.card_sections(rock)
	_expect("正位 武器范围 +1／逆位 武器范围 +2" in both.focus, "dual range summary")
	var stone := RulesTextFormatter.card_sections(rock, {"druid_orientation": CardEnums.DruidOrientation.INVERTED})
	_expect(stone.traits.range == "武器范围 +2" and "法力共鸣2" in stone.body and "投掷" in stone.body, "inverted rockfall")
	var wave := RulesTextFormatter.card_sections(rock, {"druid_orientation": CardEnums.DruidOrientation.UPRIGHT})
	_expect(wave.traits.range == "武器范围 +1" and "120°" in wave.body and "武器范围" not in wave.body,
		"weapon reach moves to header and attack shape stays in body")


func _test_ranger_combo_display_faces() -> void:
	var paths := [
		"res://resources/cards/hidden_blade_again.tres",
		"res://resources/cards/ranger_seamless_pursuit.tres",
		"res://resources/cards/ranger_overdrawn_inspiration.tres",
		"res://resources/cards/ranger_desperate_string.tres",
		"res://resources/cards/ranger_relentless_backslash.tres",
		"res://resources/cards/ranger_tri_phase_dissection.tres",
	]
	for path: String in paths:
		var card := load(path) as CardData
		_expect(card != null, "%s loads ranger combo face" % path)
		if card == null:
			continue
		var display := card.get_description_for_context()
		_expect(display.begins_with("连击："), "%s uses canonical combo-first display" % path)
		_expect(not display.contains("以 0 AP") and not display.contains("以0 AP"), "%s hides explicit free-AP wording" % path)
		_expect(not card.card_text.strip_edges().is_empty() and not card.resolution_rules.strip_edges().is_empty(), "%s has canonical display fields" % path)
	var shared := load("res://resources/cards/hidden_blade_again.tres") as CardData
	_expect(shared != null and shared.is_available_to_class(CardEnums.CardClass.WARRIOR) and shared.is_available_to_class(CardEnums.CardClass.RANGER), "hidden blade keeps Warrior/Ranger availability")
	var seamless := load("res://resources/cards/ranger_seamless_pursuit.tres") as CardData
	_expect(seamless.get_description_for_context().contains("你本回合使用的下一张连击牌视为满足连击条件。")
		and seamless.get_resolution_rules_for_context().contains("正常打出也获得一次机会"),
		"seamless pursuit grants the next combo on either play mode")
	var overdrawn := load("res://resources/cards/ranger_overdrawn_inspiration.tres") as CardData
	var display := overdrawn.get_description_for_context()
	_expect(display.begins_with("连击：你的手牌数不超过2张。")
		and display.contains("抽4张牌。本回合弃牌阶段开始时，弃置其中仍在你手牌中的牌。"),
		"overdrawn inspiration discards only the drawn cards still in hand")


func _test_equipment_text() -> void:
	var equipment := load("res://resources/items/ranger_dagger_crossbow.tres") as EquipmentData
	var equipment_text := RulesTextFormatter.format_equipment(equipment)
	_expect(equipment_text.contains("标签：近战、单手"), "paired select-one weapon keeps one-hand rule tag")
	_expect(equipment_text.contains("近战组件"), "paired melee component")
	_expect(equipment_text.contains("远程组件"), "paired ranged component")
	_expect(equipment_text.count("乌狼猎刀") == 1, "paired primary component appears once")
	_expect(equipment_text.count("寻迹短弓") == 1, "paired secondary component appears once")
	_expect(equipment_text.contains(equipment.paired_component.description), "paired component rules body")
	var shield := EquipmentData.new()
	shield.item_name = "诊断护甲"
	shield.equip_slot = EquipmentData.EquipSlot.ARMOR
	shield.damage_reduction = 1
	var shield_text := RulesTextFormatter.format_equipment(shield)
	_expect(shield_text.contains("伤害减免 +1"), "armor numeric bonus")
	_expect(not shield_text.contains("单手") and not shield_text.contains("副手"), "non-weapon hides weapon category")
	var druid_weapon := load("res://resources/items/druid_brute_bear.tres") as EquipmentData
	var druid_text := RulesTextFormatter.format_equipment(druid_weapon)
	_expect(druid_text.contains("正位效果") and druid_text.contains("逆位效果"), "dual equipment renders both effects")
	_expect(druid_text.contains("标签：近战、单手"), "druid weapon keeps its hand rule tag")
	_expect(not druid_text.contains("druid_weapon") and not druid_text.contains("德鲁伊武器") and not druid_text.contains("T0"), "druid and tier metadata are not rendered as tags")
	var sword_shield := load("res://resources/items/ceremonial_sword_shield.tres") as EquipmentData
	var sword_shield_text := RulesTextFormatter.format_equipment(sword_shield)
	_expect(sword_shield_text.contains("标签：近战、单手、盾牌"), "sword-shield keeps hand and shield rule tags")
	_expect(not sword_shield_text.contains("T0"), "equipment tier is not rendered as a tag")
	var dual_wield := load("res://resources/items/iron_rock_pair.tres") as EquipmentData
	var dual_wield_text := RulesTextFormatter.format_equipment(dual_wield)
	_expect(dual_wield_text.contains("标签：近战、单手、双持"), "dual-wield keeps hand and dual-wield rule tags")
	_expect(not dual_wield_text.contains("T1"), "dual-wield tier is not rendered as a tag")


func _test_enemy_text() -> void:
	var enemy := ChapterOneEnemyCatalog.create_enemy(&"abyss_scale", 1)
	var enemy_text := RulesTextFormatter.format_enemy_data(enemy.enemy_data)
	_expect(enemy_text.contains("首领"), "enemy rank")
	_expect(enemy_text.contains("力量"), "enemy stats")
	_expect(not enemy.enemy_data.moves.is_empty(), "boss has a move list")
	for move in enemy.enemy_data.moves:
		_expect(enemy_text.contains(move.label) and enemy_text.contains(move.description), "boss move " + move.label)
		_expect(move.display_summary().count("【收尾·驻足】") == int(move.stand_after), "a single closing instruction " + move.label)
	_expect(not enemy_text.contains("牌组配方"), "no empty deck recipe for a move-based boss")
	var object_state := BattleObjectState.create(1, BattleObjectDefinition.Kind.EXPLOSIVE_BARREL, Vector2i.ZERO)
	var object_text := RulesTextFormatter.format_battle_object(object_state)
	_expect(object_text.contains("生命 4/4"), "battle object health")
	_expect(object_text.contains("阻挡移动"), "battle object blocking")
	_expect(object_text.contains("距离 1"), "battle object rules body")


func _test_curse_text() -> void:
	var definition := load("res://resources/curses/blood.tres") as CurseDefinition
	var curse := CurseInstance.new()
	curse.definition = definition
	curse.state = CurseInstance.State.INDUSTRY
	var industry := RulesTextFormatter.format_curse(curse)
	_expect(industry.contains("鲜血之业 · 牌库") and industry.contains(definition.industry_description), "industry and its rules")
	curse.state = CurseInstance.State.REPORT
	var curse_text := RulesTextFormatter.format_curse(curse)
	_expect(curse_text.contains("鲜血之报 · 留在诅咒区") and not curse_text.contains("D="), "curse metadata")
	_expect(curse_text.contains(definition.report_description), "curse current-state rules body")
	curse.report_active = true
	var active_text := RulesTextFormatter.format_curse(curse)
	_expect(active_text.contains("鲜血之报 · 本图生效") and active_text.contains(definition.report_description), "active report")


func _test_dynamic_enemy_text() -> void:
	var chapter_one_ids := [
		&"hungry_fish", &"harpoon_fish", &"bandit_blade", &"bandit_bow", &"fish_priest",
		&"unclean_one", &"fish_champion", &"kraken", &"high_priest", &"abyss_scale",
	]
	var chapter_two_ids := [
		&"gray_shield_guard", &"holy_spearman", &"fortress_crossbow", &"field_priest",
		&"punishment_knight", &"standard_bearer", &"holy_bastion_commander", &"creation_shard",
		&"blood_construct", &"corrupt_heart_veil", &"gray_bastion_paladin", &"triumph_statue",
		&"military_god_remains", &"flesh_spawn",
	]
	for enemy_id in chapter_one_ids:
		_check_generated_enemy(ChapterOneEnemyCatalog.create_enemy(enemy_id, 1701), "chapter_one:%s" % enemy_id)
	for enemy_id in chapter_two_ids:
		_check_generated_enemy(ChapterTwoEnemyCatalog.create_enemy(enemy_id, 2701), "chapter_two:%s" % enemy_id)
	_check_rules_body("chapter_two:gospel", ChapterTwoEnemyCatalog.create_gospel_card().description, "description")


func _check_generated_enemy(enemy: EnemyState, label: String) -> void:
	_expect(enemy != null and enemy.enemy_data != null, "%s can be created" % label)
	if enemy == null or enemy.enemy_data == null:
		return
	var trait_text := enemy.enemy_data.trait_summary.strip_edges()
	if not trait_text.is_empty():
		_check_rules_body(label, trait_text, "trait_summary")
	for stack in enemy.deck:
		if stack != null and stack.card_data != null:
			_check_rules_body("%s:%s" % [label, stack.card_data.card_name], stack.card_data.description, "description")


func _test_resource_corpus() -> void:
	for root in ["res://resources/cards", "res://resources/items", "res://resources/curses"]:
		for path in _collect_resource_paths(root):
			var resource := load(path)
			_expect(resource != null, "%s loads successfully" % path)
			if resource == null:
				continue
			_expect(_is_expected_resource_for_root(root, resource), "%s has an expected resource type" % path)
			if resource is CardData:
				var card := resource as CardData
				_check_rules_body(path, card.get_description_for_context(), "display description")
				for body in [card.card_text, card.inverted_card_text]:
					_expect("武器范围" not in body and "配件射程内" not in body,
						"%s keeps weapon reach in the range field" % path)
				_check_special_condition_sentence(path, card, CardEnums.CardPlayMode.COMBO, "连击")
				_check_special_condition_sentence(path, card, CardEnums.CardPlayMode.MOMENTUM, "余势")
				if card.is_druid_dual_card and card.allow_inverted_play:
					_check_rules_body(path, card.inverted_description, "inverted_description")
			elif resource is ItemData:
				_check_rules_body(path, (resource as ItemData).description, "description")
				if resource is EquipmentData and (resource as EquipmentData).is_weapon():
					_check_weapon_rule_tags(path, resource as EquipmentData)
			elif resource is CurseDefinition:
				var curse := resource as CurseDefinition
				_check_rules_body(path, curse.industry_description, "industry_description")
				_check_rules_body(path, curse.report_description, "report_description")
				_expect(curse.is_valid_definition(), path + " has a card and a report effect")
				if not curse.fruit_description.is_empty():
					_check_rules_body(path, curse.fruit_description, "fruit_description")


func _is_expected_resource_for_root(root: String, resource: Resource) -> bool:
	if root.ends_with("/cards"):
		return resource is CardData or resource is CardEffect or resource is CardPlayCondition or resource is CardStack
	if root.ends_with("/items"):
		return resource is ItemData or resource is EquipmentEffect or resource is InventoryStack
	if root.ends_with("/curses"):
		return resource is CurseDefinition
	return false


func _check_weapon_rule_tags(path: String, equipment: EquipmentData) -> void:
	var allowed_display_tags := PackedStringArray(["近战", "远程", "单手", "双手", "双持", "盾牌"])
	for tag in equipment.get_display_tags():
		_expect(allowed_display_tags.has(tag), "%s renders non-rule weapon tag '%s'" % [path, tag])
	var faces: Array[EquipmentData] = [equipment]
	if equipment.back_face != null:
		faces.append(equipment.back_face)
	for face in faces:
		for component in face.get_active_components():
			for tag in component.subcategories:
				_expect(tag in ["双持", "盾牌"], "%s stores non-rule weapon tag '%s'" % [path, tag])


func _check_rules_body(path: String, body: String, field_name: String) -> void:
	var text := body.strip_edges()
	# 驻足标记跟在完整招式句之后，检查标记之前的句末标点。
	for tag in ["【收尾·驻足】", "【起始·驻足】"]:
		if text.ends_with(tag):
			text = text.trim_suffix(tag).strip_edges()
			break
	_expect(not text.is_empty(), "%s has empty %s" % [path, field_name])
	if text.is_empty():
		return
	_expect(not text.contains("威力"), "%s uses legacy power term in %s" % [path, field_name])
	_expect(not text.contains("打出："), "%s uses ordinary play prefix in %s" % [path, field_name])
	_expect(text.ends_with("。") or text.ends_with("！") or text.ends_with("？"),
		"%s has incomplete ending in %s" % [path, field_name])


func _check_special_condition_sentence(path: String, card: CardData, play_mode: int, label: String) -> void:
	var enabled := card.has_combo if play_mode == CardEnums.CardPlayMode.COMBO else card.has_momentum
	if not enabled:
		return
	var conditions := card.get_special_conditions(play_mode)
	if conditions.is_empty():
		var display := card.get_description_for_context()
		var prefix_index := display.find("%s：" % label)
		var sentence_end := display.find("。", prefix_index + label.length() + 1) if prefix_index >= 0 else -1
		_expect(prefix_index >= 0 and sentence_end > prefix_index,
			"%s requires an explicit %s condition sentence" % [path, label])
		return
	var expected := "%s：%s。" % [label, card.get_special_condition_text(play_mode)]
	_expect(card.get_description_for_context().replace(" ", "").contains(expected.replace(" ", "")), "%s requires condition sentence '%s'" % [path, expected])


func _collect_resource_paths(root: String) -> PackedStringArray:
	var result := PackedStringArray()
	var directory := DirAccess.open(root)
	if directory == null:
		return result
	directory.list_dir_begin()
	var entry := directory.get_next()
	while not entry.is_empty():
		if directory.current_is_dir():
			result.append_array(_collect_resource_paths(root.path_join(entry)))
		elif entry.ends_with(".tres"):
			result.append(root.path_join(entry))
		entry = directory.get_next()
	directory.list_dir_end()
	return result


func _expect(condition: bool, label: String) -> void:
	if condition:
		return
	_exit_code = 1
	push_error("RULES_TEXT_FORMATTER_CHECK: %s" % label)
