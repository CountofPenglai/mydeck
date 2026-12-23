extends RefCounted


static func create(scene: AdventureMapScene, hero: CharacterState, compact := false) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	FolioTrim.frame(panel, Color("132328f5"), MenuTheme.LINE, 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var portrait := TextureRect.new()
	var artwork := MenuTheme.bust_for(hero)
	portrait.texture = BattleTheme.portrait_crop(artwork)
	portrait.custom_minimum_size.x = 77
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.tooltip_text = "%s · 力量 %d   敏捷 %d   智力 %d" % [
		hero.get_class_label(), hero.get_strength(), hero.get_agility(), hero.get_intelligence()]
	portrait.mouse_filter = Control.MOUSE_FILTER_STOP
	portrait.visible = not compact
	row.add_child(portrait)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)
	var line := HBoxContainer.new()
	info.add_child(line)
	var name_label := MenuTheme.label(hero.get_character_name(), 18)
	name_label.add_theme_color_override("font_color", MenuTheme.ACCENT)
	name_label.clip_text = true
	name_label.tooltip_text = hero.get_character_name()
	name_label.mouse_filter = Control.MOUSE_FILTER_STOP
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_label)
	line.add_child(MenuTheme.label("%d / %d     诅咒 %d    净化 %d" % [
		hero.current_health, hero.get_max_health(), hero.curse_progress, hero.blessing_progress], 14))
	var health := ProgressBar.new()
	health.custom_minimum_size.y = 6
	health.show_percentage = false
	health.max_value = hero.get_max_health()
	health.value = hero.current_health
	health.add_theme_stylebox_override("background", BattleTheme.panel(Color("392522"), MenuTheme.LINE))
	health.add_theme_stylebox_override("fill", BattleTheme.panel(Color("b65136"), Color("d99062")))
	info.add_child(health)
	var buttons := GridContainer.new()
	buttons.columns = 2 if compact else 4
	buttons.add_theme_constant_override("h_separation", 4)
	buttons.add_theme_constant_override("v_separation", 4)
	info.add_child(buttons)
	var ready := TalentCatalog.ready(hero, "curse") or TalentCatalog.ready(hero, "blessing")
	var talent := "天赋 · 可加点" if ready else "天赋树"
	if hero.ritual_choices > 0:
		talent = "轮回仪式 %d" % hero.ritual_choices
	for entry in [
		["装备与背包", scene._show_inventory, "整理共享背包，更换装备"],
		["查看卡组", scene._show_deck, "查看卡牌、数量与效果"],
		["诅咒区", scene._show_curse_zone, "查看牌库中的业与诅咒区中的报"],
		[talent, scene._show_talents, "查看诅咒、通用与净化路线"],
	]:
		var button := Button.new()
		button.text = entry[0]
		button.tooltip_text = entry[2]
		button.add_theme_font_size_override("font_size", 14)
		button.custom_minimum_size.y = 31
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if button.text == talent and (ready or hero.ritual_choices > 0):
			button.add_theme_color_override("font_color", MenuTheme.ACCENT)
		button.pressed.connect(FolioMotion.cue.bind(&"click"))
		button.pressed.connect(entry[1].bind(hero.adventure_character_id))
		buttons.add_child(button)
	return panel
