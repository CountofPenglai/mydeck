extends RefCounted
class_name AdventureRunCommand

## 冒险命令在独立草稿中生成内容和推进 RNG，持久化成功才发布。
## 不运行战斗模拟，也不把 UI 查询包装成可变命令。
static func execute(session: AdventureSessionService, operation: Callable) -> Variant:
	if session.random_command_active:
		return operation.call()
	var original := session.current_run
	if original == null:
		return operation.call()
	var draft := session.save_store._deserialize_run(session.save_store._serialize_run(original))
	if draft == null:
		push_error("冒险命令无法复制当前存档，操作已取消。")
		return false
	var old_scenario := session.pending_battle_scenario
	session.current_run = draft
	session.random_command_active = true
	session.random_command_message = ""
	session.random_command_enter_battle = false
	var result: Variant = operation.call()
	session.random_command_active = false
	var ok: bool = (result is bool and result) or (result is Dictionary and bool(result.get("ok", false)))
	var error := OK
	if ok:
		var learned := AdventurePotionService.discover_recipes(draft)
		if not learned.is_empty():
			session.random_command_message += " 学会配方：" + "、".join(learned)
		AdventureRandomPreparation.prepare(draft)
		error = session.save_store.save_run(draft)
		ok = error == OK
	session.current_run = original
	if not ok:
		session.pending_battle_scenario = old_scenario
		if error != OK:
			session.status_message.emit("保存失败，操作未应用：%s" % error_string(error))
			return {"ok": false, "message": "保存失败，操作未应用。"} if result is Dictionary else false
		return result
	_publish(original, draft)
	# 新场景的玩家引用必须指向已发布的真实队伍，而非短期草稿。
	if session.pending_battle_scenario != null and session.pending_battle_scenario != old_scenario:
		session.pending_battle_scenario.players.clear()
		for hero in original.get_active_party():
			session.pending_battle_scenario.players.append(hero)
	if not session.random_command_message.is_empty():
		session.status_message.emit(session.random_command_message)
	session.state_changed.emit()
	if session.random_command_enter_battle and session.is_inside_tree():
		session._enter_pending_battle_scene()
	return result

static func _publish(target: PartyRunState, source: PartyRunState) -> void:
	# 保持角色及当前地图格引用稳定，避免现有 UI/战斗返回持有过期对象。
	var heroes: Array[CharacterState] = []
	for next in source.party:
		var existing: CharacterState
		for old in target.party:
			if old.adventure_character_id == next.adventure_character_id:
				existing = old
				break
		if existing == null:
			existing = next
		else:
			_copy_properties(existing, next)
		heroes.append(existing)
	if target.floor_state != null and source.floor_state != null and target.floor_index == source.floor_index:
		var rooms: Array[AdventureRoomState] = []
		for next in source.floor_state.rooms:
			var old := target.floor_state.get_room(next.room_id)
			if old != null:
				_copy_properties(old, next)
				rooms.append(old)
			else:
				rooms.append(next)
		_copy_properties(target.floor_state, source.floor_state)
		target.floor_state.rooms = rooms
		source.floor_state = target.floor_state
	_copy_properties(target, source)
	target.party = heroes
	target.random_streams = source.random_streams

static func _copy_properties(target: Resource, source: Resource) -> void:
	for property in source.get_property_list():
		if property.name != "script" and (int(property.usage) & PROPERTY_USAGE_STORAGE) != 0:
			target.set(property.name, source.get(property.name))
