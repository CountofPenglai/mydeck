extends HBoxContainer
class_name AdventureTalentPanel

## 左侧始终可浏览六层，右侧只提交当前层。预览、切人和关闭都不消费进度。
signal ritual_started

const Folio := preload("res://scripts/adventure/adventure_folio.gd")
const Branches := preload("res://scripts/talents/adventure_talent_branches.gd")
const OAK := preload("res://assets/art/ui/folio/talent_oak.webp")
var session: AdventureSessionService
var hero: CharacterState
var tier := 0
var selected := ""
var choices: Array[OptionButton] = []
var message := ""
var branches: Branches
var progress: HBoxContainer
var status: Label
var _heading: HBoxContainer
var _scroll: ScrollContainer
var _description: VBoxContainer
var _actions: VBoxContainer
var _confirm_button: Button
var _reforge_note: Label
var _painting: TextureRect


func setup(adventure: AdventureSessionService, member: CharacterState) -> void:
	session = adventure
	hero = member
	name = "AdventureTalentPanel"
	add_theme_constant_override("separation", 14)
	custom_minimum_size.y = 480
	size_flags_vertical = SIZE_EXPAND_FILL
	if TalentCatalog.tree(hero).is_empty():
		add_child(Folio.label("此职业尚无天赋树。", 18))
		return
	var tree := _column(Color("0d1b1e"), 10, 1.85)
	progress = HBoxContainer.new()
	progress.name = "Progress"
	progress.custom_minimum_size.y = 37
	tree.add_child(progress)
	tree.add_child(Folio.rule())
	branches = Branches.new()
	tree.add_child(branches)
	branches.setup(hero)
	branches.preview.connect(_select)
	var pane := _column(Color("18292b"), 14)
	pane.custom_minimum_size.x = 284
	pane.add_theme_constant_override("separation", 12)
	_painting = TextureRect.new()
	_painting.texture = OAK
	_painting.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_painting.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_painting.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_painting.mouse_filter = MOUSE_FILTER_IGNORE
	pane.add_child(_painting)
	_heading = HBoxContainer.new()
	_heading.custom_minimum_size.y = 38
	pane.add_child(_heading)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	pane.add_child(_scroll)
	_description = VBoxContainer.new()
	_description.size_flags_horizontal = SIZE_EXPAND_FILL
	_description.add_theme_constant_override("separation", 10)
	_scroll.add_child(_description)
	status = Folio.label("", 16, MenuTheme.MUTED)
	status.name = "ChoiceStatus"
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pane.add_child(status)
	_actions = VBoxContainer.new()
	pane.add_child(_actions)
	_refresh()


func _column(fill: Color, pad: int, stretch := 1.0) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = stretch
	FolioTrim.frame(frame, fill, MenuTheme.LINE, pad)
	add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	frame.add_child(column)
	return column


func _refresh() -> void:
	tier = hero.learned_talents.size()
	var rows := TalentCatalog.tree(hero)
	if selected.is_empty():
		selected = rows[tier][1] if tier < rows.size() else hero.learned_talents[-1]
		if not AdventureFlask.pending(session.current_run, hero).is_empty():
			selected = "secret_recipes"
		elif hero.ritual_choices > 0:
			selected = "cycle_ritual"
	_progress()
	_detail()


func _progress() -> void:
	_empty(progress)
	var pending := hero.pending_talent_routes.size()
	var cost := TalentCatalog.next_cost(hero)
	var text := "待选 %d 层" % pending if pending else "已学 %d / %d" % [tier, TalentCatalog.tree(hero).size()]
	var badge := Folio.label(text, 16, Folio.GOLD)
	badge.name = "Learned"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.custom_minimum_size.x = 99
	badge.add_theme_stylebox_override("normal", Folio.plate(Color("533521") if pending else Color("1d3030"), MenuTheme.LINE, 5))
	progress.add_child(badge)
	var goal := Folio.label("第 %d 层进度" % TalentCatalog.unlocked_count(hero) if cost else "六层已解锁", 16)
	goal.name = "NextGoal"
	goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal.size_flags_horizontal = SIZE_EXPAND_FILL
	progress.add_child(goal)
	if cost == 0:
		return
	for side in [0,2]:
		var value := hero.curse_progress if side == 0 else hero.blessing_progress
		var tone: Color = Branches.COLORS[side]
		var readout := Folio.label("%s %d/%d" % [TalentCatalog.LABELS[side], value, cost], 16, tone)
		readout.mouse_filter = MOUSE_FILTER_STOP
		readout.tooltip_text = ("打出永久诅咒牌" if side == 0 else "在祭坛净化诅咒") + "获得进度。先达标的一侧解锁本分支和通用天赋。"
		progress.add_child(readout)
		var pips := Control.new()
		pips.custom_minimum_size.x = cost * 12
		pips.draw.connect(_draw_progress.bind(pips, tone, value, cost))
		progress.add_child(pips)


func _draw_progress(pips: Control, tone: Color, amount: int, cost: int) -> void:
	for i in cost:
		var p := Vector2(6+i*12, floorf(pips.size.y / 2))
		Folio.diamond(pips, p, 5, tone)
		if i >= amount:
			Folio.diamond(pips, p, 3.5, MenuTheme.DARK)


func _select(key: String) -> void:
	if key == selected:
		return
	selected = key
	message = ""
	_detail()


func _detail() -> void:
	for parent in [_heading, _description, _actions]:
		_empty(parent)
	_scroll.scroll_vertical = 0
	choices.clear()
	_confirm_button = null
	_reforge_note = null
	branches.focus_talent(selected)
	var rows := TalentCatalog.tree(hero)
	var level := 0
	for i in rows.size():
		if selected in rows[i]:
			level = i
			break
	var side: int = rows[level].find(selected)
	var tone: Color = Branches.COLORS[side]
	var glyph := TextureRect.new()
	glyph.texture = Branches.mark(selected)
	glyph.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	glyph.custom_minimum_size = Vector2(34,34)
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.modulate = tone
	_heading.add_child(glyph)
	var info: Dictionary = TalentCatalog.DETAILS[selected]
	var title := Folio.label(info.name, 23, Folio.GOLD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	_heading.add_child(title)
	_heading.add_child(Folio.label("%s · %d 层" % [TalentCatalog.LABELS[side], level], 15, tone))
	var effect := Folio.label(info.effect, 17)
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.add_theme_constant_override("line_spacing", 5)
	_description.add_child(effect)
	_status("", tone)
	var routes := TalentCatalog.routes(hero, tier, selected)
	if selected == "cycle_ritual" and hero.ritual_choices > 0:
		_ritual()
	elif selected == "secret_recipes" and not AdventureFlask.pending(session.current_run, hero).is_empty():
		_actions.add_child(Folio.action("领取不竭药瓶", _claim_flask, 42, true))
	elif hero.learned_talents.has(selected):
		_status("已习得", Folio.JADE)
	elif level < tier:
		_status("此层已选「%s」" % TalentCatalog.DETAILS[hero.learned_talents[level]].name)
	elif TalentCatalog.pending_route(hero, level).is_empty():
		if level == TalentCatalog.unlocked_count(hero):
			_status("诅咒或祝福达到 %d 点解锁" % TalentCatalog.next_cost(hero))
		else:
			_status("第 %d 层未解锁" % level)
	elif not TalentCatalog.unlocked(hero, level, selected):
		var route := TalentCatalog.pending_route(hero, level)
		_status("本层可选%s或通用" % TalentCatalog.LABELS[TalentCatalog.ROUTES.find(route)])
	elif routes.is_empty():
		_status("请先完成第 %d 层" % tier)
	elif not TalentCatalog.available(selected):
		_status("仅供预览")
	elif session._loadout_change_is_blocked() or session.pending_battle_scenario != null:
		_status("请先完成战斗和奖励领取")
	elif not session.current_run.get_active_party().has(hero):
		_status("无法习得")
	else:
		_learning(routes[0])
	_actions.visible = _actions.get_child_count() > 0
	_painting.custom_minimum_size.y = 112 if not choices.is_empty() else 135
	if not message.is_empty():
		_status(message, Folio.GOLD)
	FolioMotion.reveal(_heading, 0.10)


func _status(text: String, tint := MenuTheme.MUTED) -> void:
	status.text = text
	status.visible = not text.is_empty()
	status.add_theme_color_override("font_color", tint)


func _learning(route: String) -> void:
	match selected:
		"secret_recipes":
			_picker("装入药剂", AdventureFlask.choices(session.current_run, hero))
		"forge":
			_picker("重铸武器", AdventureReforge.weapons(session.current_run))
			_picker("重铸效果", AdventureReforge.NAMES)
			_reforge_note = Folio.label("", 15, Folio.GOLD)
			_reforge_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_description.add_child(_reforge_note)
		"revelation":
			_card_picker("绑定牌")
		"forbidden_copy":
			_card_picker("保留原牌")
			_card_picker("替换牌 1")
			_card_picker("替换牌 2", true)
	_confirm_button = Folio.action("确认习得「%s」" % TalentCatalog.DETAILS[selected].name, _confirm.bind(route, tier, selected), 44, true)
	_confirm_button.name = "ConfirmTalent"
	_actions.add_child(_confirm_button)
	_validate_choices()


func _claim_flask() -> void:
	message = "已领取不竭药瓶" if AdventureFlask.claim(session, hero.adventure_character_id) else "请先腾出背包或消耗品栏"
	_refresh()


func _ritual() -> void:
	_status("剩余 %d 次" % hero.ritual_choices, Folio.GOLD)
	_card_picker("永久移除")
	_confirm_button = Folio.action("移除并选牌", _resolve_ritual.bind(hero.ritual_choices, false), 40, true)
	_actions.add_child(_confirm_button)
	_actions.add_child(Folio.action("放弃本次机会", _resolve_ritual.bind(hero.ritual_choices, true), 34))
	_validate_choices()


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


func _picker(title: String, entries: Dictionary, optional := false) -> void:
	var row := HBoxContainer.new()
	_description.add_child(row)
	var caption := Folio.label(title, 15, MenuTheme.MUTED)
	caption.custom_minimum_size.x = 66
	row.add_child(caption)
	var picker := OptionButton.new()
	picker.size_flags_horizontal = SIZE_EXPAND_FILL
	picker.custom_minimum_size.y = 35
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_size_override("font_size", 15)
	picker.add_item("不替换" if optional else "请选择")
	picker.set_item_metadata(0, "")
	for id in entries:
		picker.add_item(entries[id])
		picker.set_item_metadata(picker.item_count - 1, id)
	picker.item_selected.connect(func(_index: int) -> void: _validate_choices())
	row.add_child(picker)
	choices.append(picker)


func _card_picker(title: String, optional := false) -> void:
	var cards := AdventureTalentService.eligible_cards(hero)
	var names := {}
	for id in cards:
		var stack: CardStack = cards[id]
		names[id] = "%02d   %s" % [hero.deck.find(stack) + 1, stack.card_data.card_name]
	_picker(title, names, optional)


func _validate_choices() -> void:
	var valid := true
	for i in choices.size():
		var picker := choices[i]
		var key := str(picker.get_item_metadata(picker.selected))
		picker.tooltip_text = picker.text if picker.selected > 0 else ""
		if key.is_empty() and not (selected == "forbidden_copy" and i == 2):
			valid = false
		if selected == "forbidden_copy":
			for j in range(1, picker.item_count):
				var taken := false
				for other in choices:
					if picker != other and other.selected == j:
						taken = true
				picker.set_item_disabled(j, taken)
				if taken and picker.selected == j:
					valid = false
		if _reforge_note and i == 1:
			_reforge_note.text = AdventureReforge.EFFECTS.get(key, "")
	_confirm_button.disabled = not valid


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
		message = ""
		selected = ""
	else:
		message = "未能习得，请检查选择或存档。"
	_refresh()


func _empty(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
