extends Node

## 从正式命令和 JSON 往返验证两章事件，不写入玩家存档。
class MemoryStore extends AdventureSaveStore:
	var reject := false
	var saved := {}
	func save_run(run: PartyRunState) -> Error:
		if reject:
			return ERR_FILE_CANT_WRITE
		saved = JSON.parse_string(JSON.stringify(_serialize_run(run)))
		return OK if AdventureSaveSchema.get_payload_status(saved) == AdventureSaveSchema.PayloadStatus.CURRENT else ERR_INVALID_DATA

var failures := 0
var s := AdventureSessionService.new()
var store := MemoryStore.new("chapter_events")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("CHAPTER_EVENTS FAIL " + label)


func _ready() -> void:
	s.save_store = store
	for key in AdventureContentCatalog.EVENT_DEFINITIONS:
		_exercise(key)
	_camps()
	_links()
	_full_bag()
	_curio_supply()
	_battle("supper")
	_battle("nail")
	_battle("salvage")
	s.free()
	print("CHAPTER_EVENTS: %d failures" % failures)
	get_tree().quit(failures)


func _fixture(key: String) -> AdventureRoomState:
	var run := AdventureRunLifecycle.build_run(9996, AdventureDefinition.new())
	s.current_run = run
	if key in AdventureContentCatalog.FORT or key == "ward":
		run.floor_index = 1
		run.floor_state = AdventureMapGenerator.new().generate(run.run_seed, 1, null, run.random_streams)
		AdventureShopService.initialize_map(run)
	var room: AdventureRoomState = run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.MYSTERY)[0]
	room.room_type = AdventureEnums.RoomType.EVENT
	room.content_id = key
	if AdventureEventCurses.OFFERS.has(key):
		AdventureEventCurses.freeze(room, run.floor_index + 1, run.random_streams.get_stream(&"map_events"))
	if key in ["supper", "nail"]:
		AdventureEncounterContent.populate(run.floor_state, run.random_streams.get_stream(&"enemies"))
	run.floor_state.current_room_id = room.room_id
	room.visited = true
	room.content_revealed = true
	if key == "harbor":
		AdventureDangerService.advance(run.floor_state, run.random_streams.get_stream(&"enemies"), 8)
	run.gold = 100
	run.party[0].current_health -= 3
	for item in ["giant", "small", "insight", "flight", "stone"]:
		s._store_reward_item(AdventurePotionService.find_recipe(item).resource_path)
	for gear in AdventureRewardService.REWARD_CATALOG.equipment.slice(0, 2):
		s._store_reward_item(gear.resource_path)
	_check(s._activate_current_room(room), "activate " + key)
	AdventureRandomPreparation.prepare(run)
	_check(store.save_run(run) == OK, "snapshot " + key)
	return room


func _exercise(key: String) -> void:
	var room := _fixture(key)
	var saved := store.saved
	var rng := s.current_run.random_streams.to_dict()
	var options := s.get_current_event_options()
	_check(not options.is_empty(), "options " + key)
	_check(options == s.get_current_event_options() and rng == s.current_run.random_streams.to_dict(), "preview " + key)
	for option in options:
		s.current_run = store._deserialize_run(saved)
		if not option.available:
			continue
		var picks := []
		var menu := ChapterChoices.new(s.current_run, s.current_run.floor_state.get_current_room())
		for step in option.steps:
			var rows := menu.entries(step, picks, option.id)
			if rows.is_empty():
				break
			picks.append(rows.front().id)
		if picks.size() != option.steps.size():
			continue
		var result := s.resolve_current_event(option.id, picks)
		_check(result.ok, "choose %s/%s %s" % [key, option.id, result.message])
		if result.get("completed", false):
			_check(not s.resolve_current_event(option.id, picks).ok, "one use " + key)
		if option.id == "story":
			_check(s.current_run.corruption == 4 and s.current_run.floor_state.danger == 0, "arrows cleanse without danger")
		if option.id == "pluck":
			_check(s.get_pending_reward().cards.size() == 9, "three sets")
			for i in [0, 3, 6]:
				_check(s.claim_reward_candidate(s.get_pending_reward().cards[i].id), "one card per hero")
			_check(not s.claim_reward_candidate(s.get_pending_reward().cards[1].id), "no double claim")
		if option.id == "giant":
			var id := s.current_run.party[0].adventure_character_id
			_check(s.resolve_current_event("small", [id]).ok, "armory second gate")
			var rack := s.current_run.floor_state.get_current_room().runtime_data
			_check(s.resolve_current_event("rack", [rack.gear[0]]).ok, "armory gear")
			var h := s.current_run.party[0]
			var before := h.current_health
			var count := h.inventory.size()
			var stream := s.current_run.random_streams.get_stream(&"map_events")
			# 固定一个失败点数，不靠重复执行事件验证失败分支。
			stream.state = 1
			var copy := RandomNumberGenerator.new()
			copy.state = stream.state
			var failed: bool = copy.randi_range(1, 20) < ChapterEvents.check(s.current_run, h, 2, "check").need
			_check(s.resolve_current_event("check", [id]).ok, "armory final")
			_check(failed and h.current_health < before and h.inventory.size() == count, "injury retains prizes")
			_check(not s.resolve_current_event("check", [id]).ok, "no retry")


func _camps() -> void:
	for kind in [0, 1, 2]:
		var run := AdventureRunLifecycle.build_run(406, AdventureDefinition.new())
		s.current_run = run
		var room := run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.SHELTER and r.shelter_type == kind).front() as AdventureRoomState
		run.floor_state.current_room_id = room.room_id
		room.visited = true
		room.content_revealed = true
		var hero := run.party[0]
		hero.current_health = 1
		_check(s.rest_at_current_shelter() and not s.rest_at_current_shelter(), "single rest")
		_check(hero.current_health == 1 + floori(hero.get_max_health() * 0.3), "rest hp")
		var menu := ChapterChoices.new(run, room)
		var bonus := menu.options[0]
		var picks := []
		for step in bonus.steps:
			picks.append(menu.entries(step, picks, bonus.id)[0].id)
		_check(s.resolve_current_event(bonus.id, picks).ok and AdventureCamp.remaining(room) == 3, "free " + bonus.id)
		_check(s.use_camp_activity("bandage", hero.adventure_character_id) and not s.use_camp_activity("bandage", hero.adventure_character_id), "bandage once")
		_check(s.use_camp_activity("tactics") and s.use_camp_activity("scout"), "three activities")
		_check(not s.use_camp_activity("armor", hero.adventure_character_id), "no fourth action")
		_check(AdventureCamp.remaining(store._deserialize_run(store.saved).floor_state.get_current_room()) == 0, "camp reload")


func _links() -> void:
	var market := _fixture("market")
	var id := market.room_id
	var run := s.current_run
	store.reject = true
	var before := run.random_streams.to_dict()
	_check(not s.resolve_current_event("vendor").ok and before == run.random_streams.to_dict() and run.gold == 100, "failed save rollback")
	store.reject = false
	_check(s.resolve_current_event("carry").ok and market.completed, "first trade")
	var bell := run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.MYSTERY).front() as AdventureRoomState
	bell.room_type = AdventureEnums.RoomType.EVENT
	bell.content_id = "bell"
	run.floor_state.current_room_id = bell.room_id
	bell.visited = true
	bell.content_revealed = true
	s._activate_current_room(bell)
	_check(s.resolve_current_event("repair").ok, "repair")
	run.floor_state.current_room_id = id
	_check(not market.completed and not s.resolve_current_event("carry").ok and s.resolve_current_event("vendor").ok, "reopen another stall")
	_check(market.completed and not s.resolve_current_event("vendor").ok, "limit")
	var shop := run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.SHOP).front() as AdventureRoomState
	run.floor_state.current_room_id = shop.room_id
	shop.visited = true
	shop.content_revealed = true
	var offer: Dictionary = shop.shop_stock.back()
	_check(offer.kind == "relic" and s.buy_shop_entry(shop.shop_stock.size() - 1), "curio shop")
	_check(not s._store_reward_item(offer.path).ok, "unique")


func _battle(key: String) -> void:
	var room := _fixture(key)
	if key == "salvage":
		room.runtime_data.cargo = "gold"
		var preview := RandomNumberGenerator.new()
		var cursor := s.current_run.random_streams.get_stream(&"map_events")
		preview.state = cursor.state
		while preview.randi_range(1, 6) > 4:
			cursor.state = preview.state
	var saved := store._serialize_run(s.current_run)
	for won in [false, true]:
		s.current_run = store._deserialize_run(saved)
		var count := s.shared_bag().inventory.size()
		var result := s.resolve_current_event("captain" if key == "salvage" else "fight")
		_check(result.get("battle", false), "fight " + key + " " + str(result))
		if not result.get("battle", false):
			continue
		var payload := s.current_run.pending_transaction.payload
		_check(s.shared_bag().inventory.size() == count, "no prize on entry")
		var outcome := BattleResult.new()
		outcome.battle_id = payload.battle_id
		outcome.battle_rng_after = payload.battle_rng_start
		outcome.victory = won
		_check(s.resolve_pending_battle_result(outcome), "settle " + key)
		_check(s.shared_bag().inventory.size() == count + int(won and key != "salvage"), "only on victory " + key)
		if won and key == "salvage":
			_check(s.get_pending_reward().equipment.size() == 3, "elite choice")



func _full_bag() -> void:
	var room := _fixture("case")
	var path := str(room.runtime_data.supplies[0])
	var item_path := AdventurePotionService.find_recipe("giant").resource_path
	while s.has_bag_space():
		if not s._store_reward_item(item_path).ok:
			_check(false, "fill bag")
			return
	_check(s.resolve_current_event("single", [path]).ok and room.completed, "full bag accepts choice")
	s.current_run = store._deserialize_run(store.saved)
	var waiting: Array = s.current_run.floor_state.get_current_room().runtime_data.get("waiting", [])
	_check(waiting == [path] and not s.take_waiting(path), "reward held after reload")
	_check(not s.request_move(room.room_id).ok, "unclaimed item prevents departure")
	_check(s.discard_bag_item(s.shared_bag().inventory.back().stack_id), "free a slot")
	_check(s.take_waiting(path) and not s.take_waiting(path) and not s.has_bag_space(), "collect exactly once")


func _curio_supply() -> void:
	var run := AdventureRunLifecycle.build_run(2756, AdventureDefinition.new())
	s.current_run = run
	var rng := run.random_streams.get_stream(&"map_events")
	# 全局四家商店、钟楼、打捞、古物商若都拿走珍稀品，仍须给军饷和内库各留一件。
	for room in run.floor_state.rooms:
		room.shop_stock.clear()
		room.shop_initialized = false
	var rare := AdventureCurios.select(run, rng, 7, 1)
	_check(rare.size() == 7 and AdventureCurios.select(run, rng, 2, 1, rare).size() == 2, "rare pool covers both chapters")
	for path in AdventureCurios.select(run, rng, AdventureCurios.ITEMS.size()):
		_check((load(path) as CurioData).price > 0, "no exclusive curio in pool")
	for id in ["lantern", "rivets", "purse"]:
		_check(s._store_reward_item(AdventureCurios.ITEMS[id].resource_path).ok, "placeholder " + id)
	_check(AdventureCurios.powers(run).is_empty(), "placeholders do not change gameplay")
	var stack_id: String = s.shared_bag().inventory.back().stack_id
	_check(s.discard_bag_item(stack_id) and not s._store_reward_item(AdventureCurios.ITEMS.purse.resource_path).ok, "history after discard")
	var damaged := store.saved.duplicate(true)
	damaged.adventure_flags.curios_found.clear()
	_check(AdventureSaveSchema.get_payload_status(damaged) == AdventureSaveSchema.PayloadStatus.CORRUPT, "reject missing curio history")
