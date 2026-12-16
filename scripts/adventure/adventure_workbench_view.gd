extends VBoxContainer
class_name AdventureWorkbenchView

## 共用背包和已装备武器分开展示。回收需要在此页再确认一次，执行只提交实例 ID。
var session: AdventureSessionService


func configure(value: AdventureSessionService) -> void:
	session = value
	add_theme_constant_override("separation", 10)
	_refresh()


func _refresh(feedback: String = "") -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var run := session.current_run
	var smith := AdventureSalvageService.warrior(run)
	if smith == null:
		_label("需要可行动的战士。")
		return
	_label("队伍废料 %d　　扎营物资 %d　　加工不消耗扎营点" % [run.scrap, run.camp_supplies])
	if not feedback.is_empty():
		_label(feedback)
	_button("整理物资　3 废料换 1 份扎营物资", _submit.bind(&"supply", ""), run.scrap < AdventureSalvageService.SUPPLY_COST)
	_label("共享背包　·　回收会永久销毁该件装备")
	var count := 0
	for index in smith.inventory.size():
		var stack := smith.inventory[index]
		var value := AdventureSalvageService.salvage_value(stack, smith)
		if value == 0:
			continue
		count += 1
		var gear := stack.item_data as EquipmentData
		var name_text := "第 %d 格　%s　%s" % [index + 1, gear.get_rarity_label(), gear.item_name]
		_label(name_text)
		var row := HBoxContainer.new()
		add_child(row)
		_button("回收　+%d 废料" % value, _confirm.bind(stack.stack_id, name_text, value), false, row)
		if gear.is_weapon():
			_polish_button(row, gear, stack.stack_id)
	if count == 0:
		_label("背包里没有可回收的武器或饰品。已装备的物品需先卸下。")
	_label("已装备武器　·　打磨使主手基础伤害 +1，每件限一次")
	for hero in run.party:
		for slot in ["weapon", "reserve_weapon"]:
			var gear := CharacterEquipmentModel.get_slot_equipment(hero, slot)
			if gear == null:
				continue
			var location := "当前" if slot == "weapon" else "备战"
			_label("%s　%s　%s" % [hero.get_character_name(), location, gear.item_name])
			_polish_button(self, gear, str(hero.equipment_instance_ids[slot]))


func _polish_button(row: Container, gear: EquipmentData, id: String) -> void:
	var run := session.current_run
	var mods: Dictionary = run.party[0].equipment_adventure_modifiers.get(id, {})
	var polished := bool(mods.get("polished", false))
	var text := "已打磨　基础伤害 %d" % (gear.base_damage + 1) if polished else "打磨　%d → %d　消耗 4 废料" % [gear.base_damage, gear.base_damage + 1]
	_button(text, _submit.bind(&"polish", id), polished or run.scrap < AdventureSalvageService.POLISH_COST, row)
	var smith := AdventureSalvageService.warrior(run)
	if not smith.learned_talents.has("forge"):
		return
	var actions := HBoxContainer.new()
	add_child(actions)
	var active := str(mods.get("reforge", ""))
	for key in AdventureReforge.NAMES:
		var text_value := ("已重铸  " if active == key else "重铸  ") + str(AdventureReforge.NAMES[key])
		_button(text_value, _confirm_reforge.bind(id, gear.item_name, key), active == key or run.scrap < AdventureReforge.PRICE, actions)


func _confirm_reforge(id: String, item: String, effect: String) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_label("消耗 4 废料，将重铸转移到%s，替换此前的重铸效果。打磨保留。" % item)
	_label(AdventureReforge.NAMES[effect] + "  " + AdventureReforge.EFFECTS[effect])
	_button("确认重铸", _submit.bind(StringName("reforge_" + effect), id))
	_button("取消", _refresh)


func _confirm(id: String, description: String, value: int) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_label("确认回收 %s？\n获得 %d 份废料，该件装备和强化将永久消失。" % [description, value])
	_button("确认回收", _submit.bind(&"salvage", id))
	_button("取消", _refresh)


func _submit(operation: StringName, id: String) -> void:
	var ok := session.use_workbench(operation, id)
	_refresh("已完成加工。" if ok else "未完成加工，请检查装备、废料和存档状态。")


func _label(text: String) -> void:
	var line := Label.new()
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(line)


func _button(text: String, callback: Callable, disabled: bool = false, parent: Container = null) -> void:
	var button := Button.new()
	button.text = text
	button.disabled = disabled
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	(parent if parent != null else self).add_child(button)
