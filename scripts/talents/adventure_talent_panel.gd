extends VBoxContainer
class_name AdventureTalentPanel

## 六层始终可浏览。只在确认按钮处提交，换路线或关闭面板不改变冒险。
signal ritual_started

const COLORS := [Color("ffaf99"), Color("f1d78c"), Color("9fdfda")]
var session: AdventureSessionService
var hero: CharacterState
var tier := 0
var selected := ""
var choices: Array[OptionButton] = []
var message := ""


func setup(adventure: AdventureSessionService, member: CharacterState) -> void:
	session = adventure
	hero = member
	add_theme_constant_override("separation", 9)
	_refresh()


func _refresh() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	choices.clear()
	tier = hero.learned_talents.size()
	var rows := TalentCatalog.tree(hero)
	if rows.is_empty():
		_label(self, "此职业尚无天赋树。")
		return
	if selected.is_empty():
		selected = rows[tier][1] if tier < rows.size() else hero.learned_talents[-1]
		if not AdventureFlask.pending(session.current_run, hero).is_empty():
			selected = "secret_recipes"
		elif hero.ritual_choices > 0:
			selected = "cycle_ritual"
	var cost := TalentCatalog.next_cost(hero)
	var progress := "全部六层已解锁" if cost == 0 else "第 %d 层进度    诅咒 %d/%d    祝福 %d/%d" % [
		TalentCatalog.unlocked_count(hero), hero.curse_progress, cost, hero.blessing_progress, cost]
	if not hero.pending_talent_routes.is_empty():
		progress = "待选 %d 层    ·    %s" % [hero.pending_talent_routes.size(), progress]
	_label(self, progress, Color("f7e4ac"), 18)
	var headers := _row()
	_label(headers, "层级", Color("bbb7ad")).custom_minimum_size.x = 68
	for i in 3:
		var header := _label(headers, TalentCatalog.LABELS[i], COLORS[i])
		header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in rows.size():
		var row := _row()
		var route := TalentCatalog.pending_route(hero, i)
		var status := "已选" if i < tier else "未开"
		if not route.is_empty():
			status = TalentCatalog.LABELS[TalentCatalog.ROUTES.find(route)]
		var badge := _label(row, "%d  ·  %s" % [i, status], Color("f7e4ac") if i == tier else Color("bbb7ad"))
		badge.custom_minimum_size.x = 68
		for j in 3:
			var key: String = rows[i][j]
			var button := Button.new()
			var learned := hero.learned_talents.has(key)
			var unlocked := TalentCatalog.unlocked(hero, i, key) and TalentCatalog.available(key)
			var ready := unlocked and i == tier
			var prefix := "已学  " if learned else ("可选  " if ready else ("待选  " if unlocked else ""))
			button.text = prefix + str(TalentCatalog.DETAILS[key].name)
			button.tooltip_text = TalentCatalog.DETAILS[key].effect
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.custom_minimum_size.y = 39
			button.toggle_mode = true
			button.button_pressed = key == selected
			button.add_theme_color_override("font_color", COLORS[j] if learned or unlocked else Color("bbb7ad"))
			button.add_theme_color_override("font_pressed_color", COLORS[j])
			var tile := BattleTheme.panel(Color("203437") if ready else Color("162327"), Color(COLORS[j], 0.8 if learned or unlocked else 0.3))
			tile.border_width_left = 4 if ready or learned else 1
			button.add_theme_stylebox_override("normal", tile)
			var studying := BattleTheme.panel(Color("473932"), COLORS[j])
			studying.border_width_left = 4
			button.add_theme_stylebox_override("pressed", studying)
			button.pressed.connect(FolioMotion.cue.bind(&"click"))
			button.pressed.connect(_select.bind(key))
			row.add_child(button)
	add_child(HSeparator.new())
	_detail()


func _detail() -> void:
	_label(self, TalentCatalog.DETAILS[selected].name, Color("f7e4ac"), 18)
	_label(self, TalentCatalog.DETAILS[selected].effect).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not message.is_empty():
		_label(self, message, Color("ffce96"))
	var routes := TalentCatalog.routes(hero, tier, selected)
	if selected == "cycle_ritual" and hero.ritual_choices > 0:
		_ritual()
	elif selected == "secret_recipes" and not AdventureFlask.pending(session.current_run, hero).is_empty():
		var button := Button.new()
		button.text = "整理背包或空出消耗品栏后，领取不竭药瓶"
		button.pressed.connect(_claim_flask)
		add_child(button)
	elif hero.learned_talents.has(selected):
		_label(self, "已习得此天赋。")
	elif routes.is_empty():
		var chosen_tier := -1
		var rows := TalentCatalog.tree(hero)
		for i in rows.size():
			if selected in rows[i]:
				chosen_tier = i
				break
		if chosen_tier < tier:
			_label(self, "此层已选择其他天赋。")
		elif TalentCatalog.pending_route(hero, chosen_tier).is_empty():
			_label(self, "本层尚未解锁。诅咒或祝福先达标的一侧将解锁对应分支和通用天赋。")
		elif TalentCatalog.unlocked(hero, chosen_tier, selected):
			_label(self, "此天赋已解锁，请先完成第 %d 层的选择。" % tier)
		else:
			_label(self, "本层已锁定另一条路线，仍可选择通用天赋。")
	elif not TalentCatalog.available(selected):
		_label(self, "当前版本仅可预览。")
	elif session._loadout_change_is_blocked() or session.pending_battle_scenario != null:
		_label(self, "请先完成战斗和奖励领取。")
	else:
		if selected == "secret_recipes":
			_option_picker("免费装入", AdventureFlask.choices(session.current_run, hero))
		if selected == "forge":
			_option_picker("重铸武器", AdventureReforge.weapons(session.current_run))
			_option_picker("重铸效果", AdventureReforge.NAMES)
			for key in AdventureReforge.NAMES:
				_label(self, AdventureReforge.NAMES[key] + "  " + AdventureReforge.EFFECTS[key])
		if selected in ["revelation", "forbidden_copy"]:
			_card_picker("绑定牌" if selected == "revelation" else "保留原牌")
			if selected == "forbidden_copy":
				_card_picker("替换第一张")
				_card_picker("替换第二张", true)
		for route in routes:
			var button := Button.new()
			button.text = "确认习得%s" % TalentCatalog.DETAILS[selected].name
			button.pressed.connect(_confirm.bind(route, tier, selected))
			add_child(button)


func _claim_flask() -> void:
	message = "已领取不竭药瓶。" if AdventureFlask.claim(session, hero.adventure_character_id) else "领取失败，请确认有空位。"
	_refresh()


func _ritual() -> void:
	_label(self, "还可调整 %d 次。移除后必须从三张职业牌中选一张。" % hero.ritual_choices)
	_card_picker("永久移除")
	var row := _row()
	for skip in [false, true]:
		var button := Button.new()
		button.text = "放弃本次机会" if skip else "确认移除并选牌"
		button.pressed.connect(_resolve_ritual.bind(hero.ritual_choices, skip))
		row.add_child(button)


func _resolve_ritual(count: int, skip: bool) -> void:
	var id := "" if skip else str(choices[0].get_item_metadata(choices[0].selected))
	if not AdventureRitualService.resolve(session, hero.adventure_character_id, count, id, skip):
		message = "未能提交仪式，请检查所选牌和存档。"
	elif not skip:
		ritual_started.emit()
		return
	else:
		message = "已放弃一次调整机会。"
	_refresh()


func _option_picker(title: String, entries: Dictionary) -> void:
	var row := _row()
	_label(row, title).custom_minimum_size.x = 108
	var picker := OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.add_item("请选择")
	picker.set_item_metadata(0, "")
	for id in entries:
		picker.add_item(entries[id])
		picker.set_item_metadata(picker.item_count - 1, id)
	row.add_child(picker)
	choices.append(picker)


func _card_picker(title: String, optional := false) -> void:
	var row := _row()
	_label(row, title).custom_minimum_size.x = 108
	var picker := OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.add_item("不替换" if optional else "请选择一张牌")
	picker.set_item_metadata(0, "")
	var cards := AdventureTalentService.eligible_cards(hero)
	for id in cards:
		var stack: CardStack = cards[id]
		picker.add_item("%02d   %s" % [hero.deck.find(stack) + 1, stack.card_data.card_name])
		picker.set_item_metadata(picker.item_count - 1, id)
	row.add_child(picker)
	choices.append(picker)


func _select(key: String) -> void:
	selected = key
	message = ""
	_refresh()


func _confirm(route: String, expected: int, key: String) -> void:
	var options := {"targets": []}
	for i in choices.size():
		var id := str(choices[i].get_item_metadata(choices[i].selected))
		if key == "secret_recipes":
			options.recipe = id
		elif key == "forge":
			options["weapon" if i == 0 else "effect"] = id
		elif i == 0:
			options["source"] = id
		elif not id.is_empty():
			options.targets.append(id)
	if AdventureTalentService.learn(session, hero.adventure_character_id, expected, key, route, options):
		message = "已习得%s。" % TalentCatalog.DETAILS[key].name
		selected = ""
	else:
		message = "未能习得。请确认当前分支、所选牌互不重复且存档可写。"
	_refresh()


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	return row


func _label(parent: Control, text: String, tint := Color.WHITE, font_size := 16) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
