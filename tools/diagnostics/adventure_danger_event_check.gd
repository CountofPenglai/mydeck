extends Node

class MemoryStore extends AdventureSaveStore:
	var reject := false
	var saved := {}
	func save_run(run: PartyRunState) -> Error:
		if reject:
			return ERR_FILE_CANT_WRITE
		saved = JSON.parse_string(JSON.stringify(_serialize_run(run)))
		return OK if AdventureSaveSchema.get_payload_status(saved) == AdventureSaveSchema.PayloadStatus.CURRENT else ERR_INVALID_DATA

const R := AdventureEnums.RoomType
var failures := 0


func _check(value: bool, label: String) -> void:
	if not value:
		printerr("DANGER_EVENTS FAIL " + label)
		failures += 1

## 危险 8 投放旧港，已访问的事件不受超限影响。
func _ready() -> void:
	for type in [R.CHEST, R.MYSTERY, R.SHOP, R.ALTAR, R.NORMAL_BATTLE, R.ELITE_BATTLE, R.SHELTER, R.BOSS_BATTLE]:
		_enter(type, 16)
	_enter(R.CHEST, 15)
	_enter(R.EVENT, 17, true)
	_enter(R.SHOP, 18, true)
	var run := AdventureRunLifecycle.build_run(34573, AdventureDefinition.new())
	var floor := run.floor_state
	var room: AdventureRoomState = floor.rooms.filter(func(r): return r.room_type == R.MYSTERY)[0]
	AdventureDangerService.advance(floor, run.random_streams.get_stream(&"enemies"), 7)
	_check(not AdventureContentAllocator.event_pool(floor, room).has("harbor"), "no harbor before eight")
	AdventureDangerService.advance(floor, run.random_streams.get_stream(&"enemies"))
	_check(AdventureContentAllocator.event_pool(floor, room).has("harbor"), "harbor at eight")
	room.room_type = R.EVENT
	room.content_id = "harbor"
	_check(not AdventureContentAllocator.event_pool(floor, room).has("harbor"), "only one harbor")
	_mysteries()
	print("DANGER_EVENTS: %d failures" % failures)
	get_tree().quit(failures)


func _enter(type: int, danger: int, visited := false) -> void:
	var s := AdventureSessionService.new()
	var store := MemoryStore.new("danger")
	s.save_store = store
	var run := AdventureRunLifecycle.build_run(34573, AdventureDefinition.new())
	s.current_run = run
	var floor := run.floor_state
	var site: AdventureRoomState = floor.rooms.filter(func(r): return r.room_type == (R.MYSTERY if type == R.EVENT else type))[0]
	if type == R.EVENT:
		site.room_type = R.EVENT
		site.content_id = "case"
	var origin: AdventureRoomState = floor.get_adjacent_rooms(site.room_id).filter(func(r): return r.room_type != R.MYSTERY and not r.runtime_data.has("encounter_pending"))[0]
	floor.current_room_id = origin.room_id
	origin.visited = true
	origin.completed = true
	origin.content_revealed = true
	site.visited = visited
	site.content_revealed = true
	site.scouted = type in [R.CHEST, R.EVENT, R.MYSTERY]
	AdventureDangerService.advance(floor, run.random_streams.get_stream(&"enemies"), danger)
	var intercepted := danger >= 16 and not visited and type not in [R.BOSS_BATTLE, R.SHELTER]
	var label := "%d/%d/%s" % [type, danger, visited]
	var rng := run.random_streams.to_dict()
	var view := AdventureMapPresentation.for_room(floor, site, "")
	_check(view.overrun == intercepted, "map " + label)
	if intercepted:
		var preview := AdventureEncounterPreviewService.describe(run, site)
		_check(preview.get("predicted_danger") == danger + 1 and preview.enemies.is_empty(), "forecast " + label)
	_check(run.random_streams.to_dict() == rng, "preview RNG")
	_check(s._store_reward_item(AdventureCurios.ITEMS.charter.resource_path).ok, "gold curio")
	var before := run.gold
	var opened := AdventureRevealService.chest_count(floor)
	var move := s.request_move(site.room_id)
	_check(move.ok and site.is_overrun() == intercepted, "entry " + label + str(move.get("message", "")))
	if intercepted and s.has_pending_battle():
		var payload := run.pending_transaction.payload
		_check(payload.encounter_tier == AdventureEnums.EncounterTier.STRONG and payload.danger_snapshot.danger_curses.size() == 4, "strong cursed battle " + label)
		_check(not s.pending_battle_grants_reward() and not s.has_pending_reward(), "no normal reward")
		_check(not site.runtime_data.get("prepared", false) and run.gold == before, "original content disabled")
		var after: Dictionary = run.random_streams.to_dict().streams
		_check(after.card_rewards == rng.streams.card_rewards and after.equipment_rewards == rng.streams.equipment_rewards, "no reward rolls")
		var result := BattleResult.new()
		result.battle_id = payload.battle_id
		result.battle_rng_after = payload.battle_rng_start
		result.victory = true
		s.current_run = store._deserialize_run(store.saved)
		var resumed := s.current_run
		_check(resumed != null and resumed.floor_state.get_current_room().is_overrun(), "restore " + label)
		store.reject = true
		_check(not s.resolve_pending_battle_result(result) and resumed.gold == before and s.has_pending_battle(), "failed save rollback")
		store.reject = false
		_check(s.resolve_pending_battle_result(result) and not s.has_pending_reward() and not s.has_pending_battle(), "settled " + label)
		_check(s.resolve_pending_battle_result(result) and resumed.gold == before + 8, "five plus three, once")
		_check(resumed.random_streams.to_dict().streams == after and s.get_shop_stock().is_empty(), "no drops or shop")
		_check(AdventureRevealService.chest_count(resumed.floor_state) == opened, "no phantom chest")
		_check(s.request_move(origin.room_id).ok and s.request_move(site.room_id).ok and not s.has_pending_battle(), "cleared route safe")
	elif intercepted:
		_check(false, "missing battle " + label)
	elif type == R.BOSS_BATTLE:
		_check(s.has_pending_battle() and run.pending_transaction.payload.encounter_tier == AdventureEnums.EncounterTier.BOSS and s.pending_battle_grants_reward(), "boss preserved")
	elif type == R.SHELTER:
		_check(not s.has_pending_battle() and AdventureCamp.remaining(site) == 3, "camp preserved")
	elif type == R.SHOP:
		_check(not s.has_pending_battle() and not s.get_shop_stock().is_empty(), "old shop preserved")
	elif type == R.EVENT:
		_check(not s.has_pending_battle() and not s.get_current_event_options().is_empty(), "old event preserved")
	elif type == R.CHEST:
		_check(s.has_pending_reward() and not s.has_pending_battle() and floor.danger == 16, "last safe chest")
	s.free()


func _mysteries() -> void:
	var run := AdventureRunLifecycle.build_run(34573, AdventureDefinition.new())
	var floor := run.floor_state
	for value in [0, 3, 4, 5, 6, 7, 10]:
		run.corruption = value
		var initial := 5 if value <= 3 else (10 if value <= 6 else 15)
		_check(floor.battle_chance(run.corruption_band()) == initial, "initial odds at %d" % value)
		floor.mystery_battle_chance = 100
		_check(floor.battle_chance(run.corruption_band()) == mini(100, 90 + initial), "capped odds")
		floor.mystery_battle_chance = 10
	var shop: AdventureRoomState = floor.rooms.filter(func(r): return r.content_id == "shop_hidden")[0]
	floor.current_room_id = floor.get_adjacent_rooms(shop.room_id)[0].room_id
	_check(AdventureRevealService.scout(run).has(shop.room_id) and not shop.visited, "reveal hidden shop")
	_mystery_move(false, 10)
	_mystery_move(false, 100)
	_mystery_move(true, 100)
	_mystery_move(true, 30)
	_band_roll(run)


func _mystery_move(scout: bool, base: int) -> void:
	var s := AdventureSessionService.new()
	var store := MemoryStore.new("mystery")
	s.save_store = store
	var run := AdventureRunLifecycle.build_run(34573, AdventureDefinition.new())
	s.current_run = run
	var floor := run.floor_state
	var site: AdventureRoomState = floor.rooms.filter(func(r): return r.room_type == R.MYSTERY)[0]
	var origin: AdventureRoomState = floor.get_adjacent_rooms(site.room_id).filter(func(r): return r.room_type != R.MYSTERY and not r.runtime_data.has("encounter_pending"))[0]
	floor.current_room_id = origin.room_id
	origin.visited = true
	origin.completed = true
	origin.content_revealed = true
	floor.mystery_battle_chance = base
	var before := run.random_streams.to_dict()
	if scout:
		_check(AdventureRevealService.scout(run).has(site.room_id), "nearby mystery")
	_check(site.content_id == "mystery" and s.get_event_definition(site).is_empty() and not site.visited and site.scouted == scout, "delayed choice")
	_check(run.random_streams.to_dict() == before, "no roll on scout")
	store.reject = true
	_check(not s.request_move(site.room_id).ok and not site.visited and before == run.random_streams.to_dict() and floor.mystery_battle_chance == base, "rejected roll")
	store.reject = false
	_check(AdventureMapOperationService.prepare_move(run, site.room_id, "mystery").ok, "stage roll")
	var staged := AdventureFloorState.from_dict(run.pending_transaction.payload.floor_after)
	var chosen := staged.get_current_room().content_id
	_check(store.save_run(run) == OK, "save pending roll")
	s.current_run = store._deserialize_run(store.saved)
	_check(s._finish_pending_move().ok, "resume pending roll")
	var after := s.current_run.floor_state
	var battle := base == 100 and not scout
	_check(after.get_current_room().content_id == chosen and chosen != "mystery", "same choice after reload")
	_check(s.has_pending_battle() == battle and after.get_current_room().room_type == (R.NORMAL_BATTLE if battle else R.EVENT), "ordinary fight or event")
	_check(after.mystery_battle_chance == (base if scout else (10 if battle else base + 10)), "skip, reset or increment odds")
	if battle:
		_check(s.pending_battle_grants_reward(), "ordinary fight grants normal rewards")
	s.free()


## 固定同一次掷骰，使它落在低、高腐化两档的判定差内。只换腐化档，不改变地图和基础概率。
func _band_roll(run: PartyRunState) -> void:
	var probe := RunRandomStreams.from_dict(run.random_streams.to_dict()).get_stream(&"map_events")
	var roll := probe.randi_range(1, 100)
	var base := floori((roll + 4) / 10.0) * 10
	_check(base >= 10 and base <= 100, "fixture roll %d" % roll)
	for corruption in [3, 7]:
		var floor := AdventureFloorState.from_dict(run.floor_state.to_dict())
		var room: AdventureRoomState = floor.rooms.filter(func(r): return r.room_type == R.MYSTERY and not r.scouted)[0]
		floor.mystery_battle_chance = base
		run.corruption = corruption
		AdventureContentAllocator.resolve_mystery(floor, room, RunRandomStreams.from_dict(run.random_streams.to_dict()), run.corruption_band())
		_check(room.room_type == (R.EVENT if corruption == 3 else R.NORMAL_BATTLE), "same roll, different band")
