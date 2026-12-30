extends RefCounted

## Each member owns an equal share of the strip. Pending decisions never resize a neighbour.
const Folio := preload("res://scripts/adventure/adventure_folio.gd")


static func create(scene: AdventureMapScene, hero: CharacterState, compact := false) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = 125
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pending := hero.pending_talent_routes.size()
	var flask := not AdventureFlask.pending(scene.run_state, hero).is_empty()
	var ready := pending > 0 or hero.ritual_choices > 0 or flask
	FolioTrim.frame(panel, Color("132529fa"), Color("b38c4f") if ready else MenuTheme.LINE, 9)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5 if compact else 10)
	panel.add_child(row)
	if not compact:
		row.add_child(_portrait(hero))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	info.add_child(line)
	var title := Folio.label(hero.get_character_name(), 19, Folio.GOLD)
	title.add_theme_font_override("font", MenuTheme.titles())
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.tooltip_text = hero.get_character_name() + "  ·  " + hero.get_class_label()
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	line.add_child(Folio.label("诅咒 %d" % hero.curse_progress, 14, Folio.CORAL))
	line.add_child(Folio.label("祝福 %d" % hero.blessing_progress, 14, Folio.JADE))
	info.add_child(_health(hero))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	info.add_child(actions)
	var id := hero.adventure_character_id
	for spec in [
		["背包", Folio.Seal.BAG, scene._show_inventory, "装备与共享背包"],
		["卡组", Folio.Seal.DECK, scene._show_deck, "查看卡组"],
		["诅咒", Folio.Seal.CURSE, scene._show_curse_zone, "诅咒区"],
	]:
		var button := Folio.action(spec[0], spec[2].bind(id), 56)
		button.tooltip_text = spec[3]
		button.name = ["", "BagButton", "DeckButton", "CurseButton"][spec[1]]
		button.icon = Folio.tile(Folio.SEALS, spec[1])
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.add_theme_constant_override("icon_max_width", 38)
		button.add_theme_constant_override("h_separation", 0)
		button.add_theme_constant_override("v_separation", 0)
		button.add_theme_font_size_override("font_size", 14)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for state in ["normal","hover","pressed","focus"]:
			button.get_theme_stylebox(state).set_content_margin_all(1)
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		actions.add_child(button)
	var count := pending
	var caption := "天赋树"
	var hint := "已习得 %d / %d" % [hero.learned_talents.size(), TalentCatalog.tree(hero).size()]
	if flask:
		caption = "领药瓶"
		hint = "领取不竭药瓶"
		count = 0
	elif hero.ritual_choices > 0:
		caption = "轮回仪式"
		hint = "轮回仪式还可进行 %d 次" % hero.ritual_choices
		count = hero.ritual_choices
	if pending > 0:
		hint += "\n待选天赋 %d 层" % pending
	row.add_child(_talent(scene._show_talents.bind(id), caption, hint, count, ready, compact))
	return panel


static func _portrait(hero: CharacterState) -> Control:
	var frame := PanelContainer.new()
	frame.custom_minimum_size.x = 78
	frame.add_theme_stylebox_override("panel", Folio.plate(Color("101c1d"), MenuTheme.LINE, 2))
	frame.tooltip_text = "%s · 力量 %d   敏捷 %d   智力 %d" % [
		hero.get_class_label(), hero.get_strength(), hero.get_agility(), hero.get_intelligence()]
	var portrait := TextureRect.new()
	portrait.texture = BattleTheme.portrait_crop(MenuTheme.bust_for(hero))
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(portrait)
	var role := Folio.label(hero.get_class_label(), 14, Color("f0d7a4"))
	role.size_flags_vertical = Control.SIZE_SHRINK_END
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role.add_theme_stylebox_override("normal", Folio.plate(Color("0a171be8"), Color.TRANSPARENT, 1))
	frame.add_child(role)
	return frame


static func _health(hero: CharacterState) -> Control:
	var meter := Control.new()
	meter.custom_minimum_size.y = 19
	var hp := maxi(0, hero.current_health)
	var maximum := hero.get_max_health()
	var ratio := clampf(float(hp) / maxi(1, maximum), 0, 1)
	meter.draw.connect(func() -> void:
		var w := meter.size.x
		var h := meter.size.y
		meter.draw_colored_polygon([Vector2(0,h/2),Vector2(5,1),Vector2(w-5,1),Vector2(w,h/2),Vector2(w-5,h-1),Vector2(5,h-1)], Color("38231f"))
		var span := (w-12)*ratio
		if span > 0:
			meter.draw_rect(Rect2(6,3,span,h-6), Color("b04529") if ratio > 0.35 else Color("cf3826"))
			meter.draw_rect(Rect2(6,3,span,2), Color("ea895a"))
			meter.draw_rect(Rect2(6,h-6,span,3), Color("83311e"))
		meter.draw_polyline([Vector2(1,h/2),Vector2(6,1),Vector2(w-6,1),Vector2(w-1,h/2),Vector2(w-6,h-1),Vector2(6,h-1),Vector2(1,h/2)], Color("b29061"),1,true)
	)
	var value := Folio.label("%d / %d" % [hp, maximum], 14, Color("fff3d6"))
	value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.add_theme_color_override("font_outline_color", Color("391913"))
	value.add_theme_constant_override("outline_size", 3)
	meter.add_child(value)
	return meter


static func _talent(action: Callable, caption: String, hint: String, count: int, ready: bool, compact: bool) -> Button:
	var button := MenuTheme.button("", "TalentButton")
	button.accessibility_name = "天赋树  " + hint
	button.tooltip_text = "天赋树\n" + hint
	button.custom_minimum_size = Vector2(68 if compact else 80, 104)
	for state in ["normal", "pressed", "hover", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.pressed.connect(action)
	var icon := Folio.tile(Folio.SEALS, Folio.Seal.TREE)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	button.draw.connect(func() -> void:
		var lit := button.is_hovered() or button.has_focus()
		var bright := lit or ready
		var edge := Folio.GOLD if bright else Color("9b855d")
		var w := button.size.x
		var center := Vector2(w/2, button.size.y/2-12)
		var r := minf(w/2-5, 35) + (2 if lit else 0) - (3 if button.button_pressed else 0)
		for i in 24:
			var dir := Vector2.RIGHT.rotated(TAU*i/24)
			button.draw_line(center+dir*(r-1), center+dir*(r+(6 if i%3==0 else 3)), edge, 1.35,true)
		if ready:
			for i in 4:
				button.draw_circle(center, r+i*2, Color("ffb13f28"), true,-1,true)
		button.draw_circle(center,r,edge,false,1.5,true)
		button.draw_texture_rect(icon,Rect2(center-Vector2.ONE*r,Vector2.ONE*r*2),false,Color.WHITE if bright else Color("bfbea8"))
		var font := MenuTheme.titles()
		var font_size := 15 if caption.length() > 3 else 17
		button.draw_string(font,Vector2(0,button.size.y-5),caption,HORIZONTAL_ALIGNMENT_CENTER,w,font_size,edge if bright else MenuTheme.INK)
		if count > 0:
			var p := center+Vector2(r*0.74,-r*0.72)
			button.draw_circle(p,13,Color("26180f"),true,-1,true)
			button.draw_circle(p,12,Color("ffdb87"),true,-1,true)
			button.draw_circle(p,10.5,Color("9a351c"),true,-1,true)
			button.draw_string(button.get_theme_default_font(),p+Vector2(-11,5),str(count),HORIZONTAL_ALIGNMENT_CENTER,22,15,Color("fff7cc"))
	)
	return button
