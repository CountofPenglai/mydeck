extends RefCounted
class_name ChapterEvents

## 房间首次翻面时锁定展品。骰点、后续奖励只在玩家正式选择时抽取。
const RARE := CardEnums.Rarity.RARE
const EPIC := CardEnums.Rarity.EPIC


static func prepare(run: PartyRunState, room: AdventureRoomState) -> void:
	var d := room.runtime_data
	if d.has("prepared") or room.completed:
		return
	var rng := run.random_streams.get_stream(&"map_events")
	match room.content_id:
		"case", "mule", "scribe":
			d.supplies = supplies(run, 3)
		"bell", "wages", "armory":
			d.curios = AdventureCurios.exhibit(run, room, 1, -1 if room.content_id == "bell" else 1)
			if room.content_id == "armory":
				d.stage = 0
		"market":
			d.masked = rng.randi_range(1, 4) == 1
			d.trades = []
			d.gear = gear(run, room, "stall", 1)
			d.curios = AdventureCurios.exhibit(run, room, 1, 0)
			d.exchange = {}
		"harbor":
			d.curios = AdventureCurios.exhibit(run, room, 2, 0)
			d.gear = gear(run, room, "channel", 2)
		"volley":
			d.gear = gear(run, room, "volley", 2)
		"sentry":
			d.lessons = {}
			for h in run.party:
				d.lessons[h.adventure_character_id] = cards(run, h, RARE)
	d.prepared = true


## 交易展品按已持有的品质生成。钟楼和集市先后顺序不影响交易次数。
static func refresh_market(run: PartyRunState, room: AdventureRoomState) -> void:
	var data := room.runtime_data
	if not data.masked or data.trades.has("masked"):
		return
	for stack in run.party[0].inventory:
		var item := stack.item_data as CurioData
		if item != null and not data.exchange.has(str(item.quality)):
			data.exchange[str(item.quality)] = AdventureCurios.exhibit(run, room, 3, item.quality)


static func supplies(run: PartyRunState, count: int, drinks := false) -> Array:
	var paths := []
	for item in AdventurePotionService.CATALOG.consumables:
		if not drinks or not item.is_thrown():
			paths.append(item.resource_path)
	AdventureContentAllocator._shuffle(paths, run.random_streams.get_stream(&"map_events"))
	return paths.slice(0, count)


static func gear(run: PartyRunState, room: AdventureRoomState, tag: String, count: int) -> Array:
	var paths := []
	var salt := (room.room_id + "/" + tag).hash()
	for entry in AdventureRewardService.new().get_equipment_candidates(run, salt, count, run.floor_index, true):
		paths.append(entry.path)
	return paths


static func cards(run: PartyRunState, h: CharacterState, rarity: int) -> Array:
	var result := AdventureRewardService.new().get_card_candidates(h.character_data.character_class, rarity,
		run.run_seed, 0, 3, run.random_streams.get_stream(&"card_rewards"))
	if result.size() != 3 or result.any(func(c): return int(c.rarity) != rarity):
		push_error("职业牌候选不足 %s / %d" % [h.adventure_character_id, rarity])
		return []
	return result


static func ingredient_ids(run: PartyRunState, key: String) -> Array:
	var ids := []
	for stack in run.party[0].inventory:
		if stack.item_data is ConsumableData and stack.item_data.recipe_id == key:
			for i in stack.count:
				ids.append(stack.stack_id)
	return ids


static func owned(run: PartyRunState, id: String) -> ItemData:
	for stack in run.party[0].inventory:
		if stack.stack_id == id:
			return stack.item_data
	for h in run.party:
		for slot in h.equipment_instance_ids:
			if h.equipment_instance_ids[slot] == id:
				return CharacterEquipmentModel.get_slot_equipment(h, slot)
	return null


static func consume(run: PartyRunState, id: String) -> bool:
	var bag := run.party[0]
	for i in bag.inventory.size():
		if bag.inventory[i].stack_id == id:
			CharacterEquipmentModel.remove_inventory_item_at(bag, i)
			bag.equipment_adventure_modifiers.erase(id)
			return true
	for h in run.party:
		for slot in h.equipment_instance_ids:
			if h.equipment_instance_ids[slot] == id:
				CharacterEquipmentModel._set_slot_equipment(h, slot, null)
				h.equipment_instance_ids.erase(slot)
				h.equipment_adventure_modifiers.erase(id)
				h.current_health = mini(h.current_health, h.get_max_health())
				return true
	return false


static func health_cost(h: CharacterState, action: String) -> int:
	match action:
		"dive": return 6
		"swim", "rush": return floori(h.get_max_health() * 0.25)
		"donate": return floori(h.get_max_health() * 0.2)
	return 0


## D20 预览与执行共用相同属性、DC 和失败伤势。所有职业暂不计熟练。
static func check(run: PartyRunState, h: CharacterState, stage: int, method: String) -> Dictionary:
	var bonus := int([h.get_strength(), h.get_agility(), h.get_intelligence()][stage]) - 4
	var dc := int([10, 13, 16][stage])
	var auto := method in ["giant", "small", "flight"]
	var need := dc - bonus
	var chance := clampi(21 - need, 0, 20) / 20.0
	if method == "insight":
		chance = 1.0 - (1.0 - chance) ** 2
	if auto:
		chance = 1.0
	var losses := {}
	var damage := PackedStringArray()
	for member in run.party:
		if auto or (member != h and (stage != 2 or method == "blast")):
			continue
		var loss := mini(maxi(0, member.current_health - 1), floori(member.get_max_health() * float([0.25, 0.4, 0.35][stage])))
		losses[member.adventure_character_id] = loss
		damage.append("%s −%d" % [member.get_character_name(), loss])
	var text := "免检通过（100%）" if auto else "%s %+d · DC %d · %d 以上 · 成功 %s%%\n失败　%s" % [
		["力量", "敏捷", "智力"][stage], bonus, dc, need, str(snappedf(chance * 100, 0.01)), "，".join(damage)]
	return {"auto": auto, "need": need, "text": text, "losses": losses, "probability": chance}


var s: AdventureSessionService
var run: PartyRunState
var room: AdventureRoomState
var d: Dictionary
var flags: Dictionary
var rng: RandomNumberGenerator
var notes := PackedStringArray()


func _init(session: AdventureSessionService) -> void:
	s = session
	run = s.current_run
	room = run.floor_state.get_current_room()
	d = room.runtime_data
	flags = run.adventure_flags
	rng = run.random_streams.get_stream(&"map_events")


func _receive(path: String) -> bool:
	var item := load(path) as ItemData
	if item == null:
		return false
	if not s.has_bag_space():
		# 先提交已确定的掷骰和战利品，避免因背包满而重新掷骰。
		var waiting: Array = d.get("waiting", [])
		waiting.append(path)
		d.waiting = waiting
		notes.append("背包已满，待领取 " + item.item_name)
		return true
	if not s._store_reward_item(path).ok:
		return false
	if item is EquipmentData:
		run.mark_equipment_reward_drawn(path)
	notes.append("取得 " + item.item_name)
	return true


func _receive_all(paths: Array) -> bool:
	for path in paths:
		if not _receive(path):
			return false
	return true


func _card_reward(heroes: Array, rarity: int) -> bool:
	var offers := []
	for h in heroes:
		var picks := cards(run, h, rarity)
		if picks.is_empty():
			return false
		for entry in picks:
			entry.id = "lesson_%d" % offers.size()
			entry.hero_id = h.adventure_character_id
			offers.append(entry)
	flags.pending_reward = {"room_id": room.room_id, "title": AdventureContentCatalog.EVENT_DEFINITIONS[room.content_id].title,
		"instructions": "每人选一张，也可以放弃。" + str(AdventureContentCatalog.AFTER.get(room.content_id + "_pluck", "")),
		"cards": offers, "claimed_cards": [], "max_cards": heroes.size(), "settled": false}
	run.begin_transaction(AdventureEnums.TransactionType.REWARD, "lesson_" + room.room_id, {"room_id": room.room_id})
	return true


func _roll() -> int:
	var die := rng.randi_range(1, 6)
	notes.append("1D6 掷出 %d" % die)
	return die


func _battle(tier: int) -> bool:
	if not s._prepare_battle_transaction(room, tier, {"event_id": room.content_id, "event_battle": true}):
		return false
	s.random_command_enter_battle = true
	return true


func _danger() -> void:
	AdventureDangerService.advance(run.floor_state, run.random_streams.get_stream(&"enemies"))
	notes.append("危险 +1")


func _gold(value: int) -> void:
	run.add_gold(value)
	notes.append("金币 +%d" % value)


func _heal(percent: int, skip: CharacterState = null) -> void:
	for h in run.party:
		if h != skip and h.current_health > 0:
			h.current_health = mini(h.get_max_health(), h.current_health + floori(h.get_max_health() * percent / 100.0))


func _scout() -> void:
	var ids := AdventureRevealService.scout(run)
	notes.append("侦查标出 %d 处地点。" % ids.size() if not ids.is_empty() else "附近没有新情报。")


func _spend_potion(key: String, count := 1) -> bool:
	var ids := ingredient_ids(run, key)
	if ids.size() < count:
		return false
	for i in count:
		if not consume(run, ids[i]):
			return false
	return true


func _armory(action: String, h: CharacterState) -> bool:
	var stage := int(d.stage)
	var test := check(run, h, stage, action)
	if action != "check" and not _spend_potion(action, 2 if action == "blast" else 1):
		return false
	var die := 0
	if not test.auto:
		die = rng.randi_range(1, 20)
		notes.append("D20 掷出 %d" % die)
		if action == "insight":
			var other := rng.randi_range(1, 20)
			notes.append("优势骰 %d，取较高值。" % other)
			die = maxi(die, other)
	else:
		notes.append("免检通过。")
		if action == "small":
			notes.append("沟底刻着一行比指甲还小的精灵文。「确实能过。」")
	if not test.auto and die < test.need:
		for id in test.losses:
			s._get_hero(id).current_health -= int(test.losses[id])
		notes.append("检定失败，带伤撤离。此前取得的物品仍归队伍所有。")
		if stage == 2:
			notes.append("尘土落尽，铜牌翻了下来。「请向值班工兵报告故障。」")
		room.completed = true
		return true
	notes.append("机关已解除。可随时带着所得撤离。")
	match stage:
		0:
			d.stage = 1
			return _blasts()
		1:
			d.choosing = true
			d.gear = gear(run, room, "rack", 2)
			return d.gear.size() == 2
		2:
			room.completed = true
			notes.append("事故报告上盖了十二枚印章。「本库落成以来，未发生过一起盗窃。」")
			return _receive(d.curios[0])
	return false


func _blasts() -> bool:
	var path := AdventurePotionService.find_recipe(&"blast").resource_path
	return _receive_all([path, path])


func _salvage(action: String, h: CharacterState, picks: Array) -> bool:
	match action:
		"deck":
			room.completed = true
		"dive":
			var roll := _roll()
			if roll == 1:
				h.current_health -= 6
				room.completed = true
				notes.append("船板断裂，%s 失去 6 点生命。" % h.get_character_name())
			elif roll <= 3:
				d.cargo = "gold"
			elif roll <= 5:
				d.cargo = gear(run, room, "cargo", 1)[0]
			else:
				d.cargo = AdventureCurios.exhibit(run, room, 1, 0)[0]
			if not room.completed:
				notes.append("货舱里有 " + ("20 金币" if d.cargo == "gold" else ChapterChoices.describe(d.cargo)))
		"lift":
			room.completed = true
			if d.cargo == "gold":
				_gold(20)
			else:
				return _receive(d.cargo)
		"captain":
			var roll := _roll()
			d.erase("cargo")
			if roll <= 4:
				return _battle(AdventureEnums.EncounterTier.ELITE)
			d.private = gear(run, room, "private", 3 if roll == 5 else 2)
			if roll == 6:
				d.private.append_array(AdventureCurios.exhibit(run, room, 1))
			return d.private.size() == 3
		"take_private":
			room.completed = true
			return _receive(picks[0])
		_:
			return false
	return true


func _market(action: String, picks: Array) -> bool:
	if d.trades.size() >= 1 + int(flags.get("bell_repaired", false)):
		return false
	match action:
		"carry":
			_gold(15)
		"vendor":
			if not _receive_all(supplies(run, 2, true)):
				return false
		"quarter", "collector":
			if not consume(run, picks[0]) or not consume(run, picks[1]):
				return false
			if not _receive(d.gear[0] if action == "quarter" else d.curios[0]):
				return false
		"masked":
			if not consume(run, picks[0]) or not _receive(picks[1]):
				return false
		_:
			return false
	d.trades.append(action)
	room.completed = d.trades.size() >= 1 + int(flags.get("bell_repaired", false))
	return true


func _resolve(action: String, picks: Array, h: CharacterState) -> bool:
	if room.content_id == "market":
		return _market(action, picks)
	if room.content_id == "salvage":
		return _salvage(action, h, picks)
	if action == "fight":
		return _battle(int(room.runtime_data.encounter.tier))
	if room.content_id == "armory" and action != "withdraw":
		if action == "rack":
			d.stage = 2
			d.choosing = false
			return _receive(picks[0])
		return _armory(action, h)
	if action in ["drill", "watch", "letter", "escort", "wait", "crack"]:
		_danger()
	if action in ["swim", "rush", "donate"]:
		h.current_health -= health_cost(h, action)
	match action:
		"purse": _gold(15)
		"invoice": _gold(25)
		"loot": _gold(70)
		"wait": _gold(30)
		"single", "unpack", "purchase":
			if not _receive_all(picks):
				return false
			if action == "purchase" and not _receive_all(supplies(run, 1, true)):
				return false
		"rescue":
			var die := _roll()
			if die == 6:
				if not _receive_all(d.supplies) or not _receive(AdventurePotionService.SECRET[rng.randi_range(0, 2)].resource_path):
					return false
			elif die >= 3:
				var saved: Array = d.supplies.duplicate()
				saved.remove_at(rng.randi_range(0, 2))
				if not _receive_all(saved):
					return false
			else:
				notes.append("三只药瓶全碎在了船底。")
		"swim", "hire", "post":
			if not _receive(d.curios[0]):
				return false
		"repair":
			_gold(15)
			_scout()
			flags.bell_repaired = true
			for spot in run.floor_state.rooms:
				if spot.content_id == "market" and spot.runtime_data.get("trades", []).size() == 1:
					spot.completed = false
		"stitch", "receive":
			var curse := AdventureEventCurses.grant(room, action, h, 1)
			if curse.is_empty():
				return false
			notes.append(h.get_character_name() + " 获得 " + curse)
			_heal(20 if action == "stitch" else 30)
		"meal": _heal(10)
		"eat", "sit": _heal(15)
		"directions", "walk", "follow": _scout()
		"story":
			_scout()
			var before := run.corruption
			run.corruption -= 1
			notes.append("全队腐化 %d → %d" % [before, run.corruption])
		"teach":
			if s._remove_card_stack(h, picks[1]).is_empty() or not _add_card(h, picks[2]):
				return false
		"drill":
			if s._remove_card_stack(h, picks[1]).is_empty() or s._remove_card_stack(s._get_hero(picks[2]), picks[3]).is_empty():
				return false
		"watch", "letter":
			if not _receive(AdventureCurios.ITEMS["watch" if action == "watch" else "copy"].resource_path):
				return false
		"channel", "family", "rush", "crawl":
			if action == "crawl" and not _spend_potion("small"):
				return false
			if action == "channel":
				_gold(20)
			if not _receive(picks.back()):
				return false
		"pluck":
			if not _card_reward(run.party, RARE):
				return false
		"repair_litter":
			if not consume(run, picks.front()):
				return false
			h.current_health = h.get_max_health()
		"escort": _heal(20)
		"sign":
			_gold(45)
			flags.wage_debt = h.adventure_character_id
		"retreat":
			flags.tactical_rehearsal = true
		"wager":
			var die := _roll()
			if die == 6:
				if not _card_reward([h], EPIC):
					return false
			elif die >= 3:
				var rewards := cards(run, h, RARE)
				if rewards.is_empty() or not _add_card(h, rewards.front().card_id):
					return false
			else:
				notes.append("白手套收走了赌注。")
		"donate": _heal(35, h)
		"salute": flags.shadow_guard = true
		"crack": flags.cracked_pillar = picks[0]
		"tools":
			if not _blasts():
				return false
		"withdraw", "bypass": pass
		_: return false
	room.completed = true
	return true


func _add_card(hero: CharacterState, card_id: String) -> bool:
	var stack := s.reward_service.create_card_stack(card_id, hero.allocate_instance_id(), hero.character_data.character_class)
	if stack == null:
		return false
	hero.deck.append(stack)
	notes.append(hero.get_character_name() + " 获得 " + stack.card_data.card_name)
	return true


func resolve(action: String, picks: Array, cost: int) -> Dictionary:
	var hero := s._get_hero(str(picks.back() if action == "repair_litter" else picks[0])) if not picks.is_empty() else null
	if action != "leave":
		if not run.spend_gold(cost) or not _resolve(action, picks, hero):
			return s._failure("无法完成这次选择，未消耗资源。")
		if room.completed:
			flags["choice_" + room.content_id] = action
	elif not AdventureContentCatalog.AFTER.has(room.content_id + "_leave"):
		notes.append("暂时离开，回来时可以继续。")
	var after := str(AdventureContentCatalog.AFTER.get(room.content_id + "_" + action, ""))
	if hero != null:
		after = after.replace("〔姓名〕", hero.get_character_name())
	if action == "letter" and flags.get("choice_harbor") == "family":
		after += "\n" + AdventureContentCatalog.AFTER.scribe_names
	if not after.is_empty():
		notes.append(after)
	if notes.is_empty():
		notes.append("选择已生效。" if room.completed else "还可以继续行动。")
	if room.completed or action == "leave":
		s._finish_event_decision()
	var message := "\n".join(notes)
	s._save_and_emit(message)
	return {"ok": true, "message": message, "completed": room.completed, "battle": s.has_pending_battle(), "reward": s.has_pending_reward()}


func victory() -> bool:
	var key := "hand" if room.content_id == "supper" else "pin"
	if room.content_id not in ["supper", "nail"] or not _receive(AdventureCurios.ITEMS[key].resource_path):
		return false
	room.completed = true
	d.outcome = AdventureContentCatalog.AFTER[room.content_id + "_victory"] + "\n" + "\n".join(notes)
	return true
