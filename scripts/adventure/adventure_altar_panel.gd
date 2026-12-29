extends VBoxContainer
class_name AdventureAltarPanel

## 确认前只读报价。按钮绑定角色与单张牌的实例编号，重开时重新读取祭坛状态。
signal resolved(message: String)
var session: AdventureSessionService
var number: int
var floor_index: int


func open(service: AdventureSessionService, destroy: bool) -> void:
	session = service
	var run := service.current_run
	floor_index = run.floor_index
	number = AdventureAltarService.next_number(run.floor_state.get_current_room())
	add_theme_constant_override("separation", 10)
	if destroy:
		_text("指定一名队员获得两张随机诅咒。摧毁后无法再次使用本图的祭坛。")
		for hero in run.get_active_party():
			_button(hero.get_character_name(), _confirm.bind("destroy", hero.adventure_character_id, "", ""))
		return
	_text("选择牌库中尚未打出的诅咒。每次移除一张。%s。" % AdventureAltarService.purification_preview(run))
	var amount := 0
	for hero in run.get_active_party():
		for curse in hero.curse_instances:
			if curse.state != CurseInstance.State.INDUSTRY:
				continue
			amount += 1
			_button("%s   ·   %s之业   ·   第 %d 张" % [hero.get_character_name(), curse.get_display_name(), amount],
				_methods.bind(hero.adventure_character_id, curse.instance_id))
	if amount == 0:
		_text("队伍的牌库中没有可净化的诅咒。可以稍后回来。")


func _methods(id: String, curse_id: String) -> void:
	_clear()
	var hero := session._get_hero(id)
	var curse := hero.find_curse_instance(curse_id)
	if curse == null:
		open(session, false)
		return
	_text("%s  ·  %s之业\n%s\n\n报　%s" % [hero.get_character_name(), curse.get_display_name(), curse.definition.industry_description, curse.definition.report_description])
	_option("常规净化", "normal", id, curse_id, "")
	for payer in session.current_run.get_active_party():
		if payer.character_data.character_class == CardEnums.CardClass.DRUID:
			_option("生命献祭", "sacrifice", id, curse_id, payer.adventure_character_id)
			if payer.learned_talents.has(AdventureAltarService.RITUAL):
				_option("承接反噬", "backlash", id, curse_id, payer.adventure_character_id)
	_button("重新选牌", func():
		_clear()
		open(session, false))


func _option(label: String, mode: String, id: String, curse_id: String, payer: String) -> void:
	var quote := AdventureAltarService.quote(session.current_run, mode, id, curse_id, payer)
	var button := _button(label + "\n" + str(quote.message), _confirm.bind(mode, id, curse_id, payer))
	button.disabled = not quote.ok


func _confirm(mode: String, id: String, curse_id: String, payer: String) -> void:
	var quote := AdventureAltarService.quote(session.current_run, mode, id, curse_id, payer)
	_clear()
	_text(quote.message)
	if quote.ok:
		_button("确认摧毁" if mode == "destroy" else "确认净化", _submit.bind(mode, id, curse_id, payer))
	_button("返回", func():
		_clear()
		open(session, mode == "destroy"))


func _submit(mode: String, id: String, curse_id: String, payer: String) -> void:
	var result := AdventureAltarService.execute(session, mode, id, curse_id, payer, floor_index, number)
	if result.ok:
		resolved.emit(result.message)
	else:
		_clear()
		_text(result.message)


func _clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


func _button(label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = 44
	button.pressed.connect(FolioMotion.cue.bind(&"click"))
	button.pressed.connect(callback)
	add_child(button)
	return button


func _text(value: String) -> void:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = value
	add_child(label)
