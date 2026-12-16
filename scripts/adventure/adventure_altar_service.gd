extends RefCounted
class_name AdventureAltarService

## 每张地图的净化次数与替代次数只存在唯一祭坛格。报价只读，执行在保存草稿中重新报价。
const RITUAL := "cycle_ritual"
const SACRIFICE := "sacrifice"
const BACKLASH := "backlash"
const NORMAL := "normal"
const DESTROY := "destroy"


static func cost(number: int) -> Dictionary:
	return {"hp": 3 * number, "junk": mini(2, number / 2), "danger": number - 1 if number >= 3 else 0}


static func next_number(room: AdventureRoomState) -> int:
	return int(room.runtime_data.get("purifications", 0)) + 1


static func alternatives_left(run: PartyRunState, room: AdventureRoomState) -> int:
	var limit := 1
	for hero in run.get_active_party():
		if hero.learned_talents.has(RITUAL):
			limit = 2
	return maxi(0, limit - int(room.runtime_data.get("substitutions", 0)))


static func _member(run: PartyRunState, id: String) -> CharacterState:
	for hero in run.get_active_party():
		if hero.adventure_character_id == id:
			return hero
	return null


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "message": reason}


static func quote(run: PartyRunState, mode: String, hero_id: String, curse_id := "", payer_id := "") -> Dictionary:
	if run == null or run.floor_state == null or run.run_failed or run.run_complete:
		return _fail("当前无法使用祭坛。")
	var room := run.floor_state.get_current_room()
	if room == null or room.room_type != AdventureEnums.RoomType.ALTAR or not room.visited or room.completed:
		return _fail("必须位于尚未摧毁的祭坛。")
	var hero := _member(run, hero_id)
	if hero == null:
		return _fail("请选择队员。")
	var number := next_number(room)
	if mode == DESTROY:
		if number != 1 or not curse_id.is_empty() or not payer_id.is_empty():
			return _fail("净化后不能摧毁祭坛。")
		return {"ok": true, "message": "%s 获得两张随机诅咒，祭坛永久失效。" % hero.get_character_name()}
	var curse := hero.find_curse_instance(curse_id)
	if curse == null or curse.state != CurseInstance.State.INDUSTRY or curse_id.is_empty():
		return _fail("只能净化牌库中尚未打出的诅咒。")
	var payment := cost(number)
	var bill := ""
	if mode == NORMAL:
		if not payer_id.is_empty() or hero.current_health <= payment.hp:
			return _fail("支付后需保留至少 1 生命。")
		bill = "%s 失去 %d 生命，加入 %d 张废牌，危险 +%d" % [hero.get_character_name(), payment.hp, payment.junk, payment.danger]
	else:
		var payer := _member(run, payer_id)
		if payer == null or payer.character_data.character_class != CardEnums.CardClass.DRUID or alternatives_left(run, room) <= 0:
			return _fail("没有可用的德鲁伊替代净化机会。")
		match mode:
			SACRIFICE:
				if payer.current_health <= 4 or payer.get_max_health() <= 4:
					return _fail("生命献祭后需保留至少 1 生命。")
				bill = "%s 本局生命上限和当前生命各降低 4" % payer.get_character_name()
			BACKLASH:
				if not payer.learned_talents.has(RITUAL):
					return _fail("尚未解锁轮回仪式。")
				bill = "%s 下一场战斗最大 AP −1" % payer.get_character_name()
			_:
				return _fail("未知的净化方式。")
	return {"ok": true, "message": "%s 移除「%s之业」，净化进度 +1。%s。" % [hero.get_character_name(), curse.get_display_name(), bill], "payment": payment}


static func execute(session: AdventureSessionService, mode: String, hero_id: String, curse_id: String, payer_id: String, floor_index: int, number: int) -> Dictionary:
	var result: Variant = AdventureRunCommand.execute(session, _apply.bind(session, mode, hero_id, curse_id, payer_id, floor_index, number))
	return result if result is Dictionary else _fail("无法保存，祭坛没有发生变化。")


static func _apply(session: AdventureSessionService, mode: String, hero_id: String, curse_id: String, payer_id: String, floor_index: int, number: int) -> Dictionary:
	var run := session.current_run
	if session._loadout_change_is_blocked() or run.floor_index != floor_index:
		return _fail("当前不能使用祭坛。")
	var result := quote(run, mode, hero_id, curse_id, payer_id)
	if not result.ok:
		return result
	var room := run.floor_state.get_current_room()
	if number != next_number(room):
		return _fail("净化代价已经变化，请重新选择。")
	var hero := _member(run, hero_id)
	var rng := run.random_streams.get_stream(&"map_events")
	if mode == DESTROY:
		var names := PackedStringArray()
		for i in 2:
			var id := AdventureCursePool.draw(EnemyCatalogRouter.chapter_for_floor(run.floor_index), rng)
			var instance := hero.acquire_curse(CurseCatalog.find(id))
			if instance == null:
				return _fail("无法取得诅咒 " + id)
			names.append(instance.get_display_name() + "之业")
		room.completed = true
		result.message = "%s 获得%s。祭坛已摧毁。" % [hero.get_character_name(), "、".join(names)]
		return result
	if mode == NORMAL:
		hero.current_health -= int(result.payment.hp)
		for i in int(result.payment.junk):
			var junk := CardStack.new()
			junk.card_data = CardRegistry.get_card(CardIds.ALTAR_JUNK)
			if junk.card_data == null:
				return _fail("缺失净化废牌。")
			junk.stack_id = hero.allocate_instance_id()
			junk.count = 1
			hero.deck.append(junk)
		if result.payment.danger > 0:
			AdventureDangerService.advance(run.floor_state, room.room_id, rng, int(result.payment.danger))
	else:
		var payer := _member(run, payer_id)
		if mode == SACRIFICE:
			payer.persistent_max_health_modifier -= 4
			payer.current_health -= 4
		else:
			payer.next_battle_ap_penalty += 1
		room.runtime_data["substitutions"] = int(room.runtime_data.get("substitutions", 0)) + 1
		if payer.learned_talents.has(RITUAL):
			payer.ritual_choices += 1
	hero.curse_instances.erase(hero.find_curse_instance(curse_id))
	hero.blessing_progress += 1
	room.runtime_data["purifications"] = number
	return result
