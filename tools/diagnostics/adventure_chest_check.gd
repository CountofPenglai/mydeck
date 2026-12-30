extends Node

class MemoryStore extends AdventureSaveStore:
	var reject := false
	var saved := {}
	func save_run(run: PartyRunState) -> Error:
		if reject:
			return ERR_FILE_CANT_WRITE
		saved = _serialize_run(run)
		return OK if AdventureSaveSchema.get_payload_status(saved) == AdventureSaveSchema.PayloadStatus.CURRENT else ERR_INVALID_DATA

var failures := 0

func _ready() -> void:
	_thresholds()
	for chapter in [0, 1]:
		_open(chapter)
	print("ADVENTURE_CHEST: %d failures" % failures)
	get_tree().quit(failures)


func _check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		printerr("ADVENTURE_CHEST: FAIL " + label)


func _chests(floor: AdventureFloorState) -> Array[AdventureRoomState]:
	return floor.rooms.filter(func(room): return room.room_type == AdventureEnums.RoomType.CHEST)


func _thresholds() -> void:
	var run := AdventureRunLifecycle.build_run(427, AdventureDefinition.new())
	var floor := run.floor_state
	var rooms := _chests(floor)
	var before := run.random_streams.to_dict()
	var hidden := rooms.filter(func(r): return not r.content_revealed)
	_check(hidden.size() == 2 and AdventureRevealService.chest_count(floor) == 0, "one revealed, none opened")
	var public_chest := rooms.filter(func(r): return r.content_revealed).front() as AdventureRoomState
	floor.current_room_id = _approach(floor, public_chest).room_id
	_check(not AdventureRevealService.targets(floor).has(public_chest.room_id), "public chest never consumes a scout")
	var spot := _approach(floor, hidden[0])
	floor.current_room_id = spot.room_id
	var expected := hidden.filter(func(r): return AdventureHexGeometry.distance(spot.cell, r.cell) <= 2)
	var found := AdventureRevealService.scout(run)
	_check(not expected.is_empty() and floor.danger == 0, "local chests")
	for room in rooms:
		_check(found.has(room.room_id) == expected.has(room) and not room.visited and not room.completed, "only in radius")
	_check(AdventureRevealService.chest_count(floor, true) == 2 - expected.size(), "all nearby hidden chests")
	_check(run.random_streams.to_dict() == before, "scout never rolls")
	AdventureDangerService.advance(floor, run.random_streams.get_stream(&"enemies"), 12)
	_check(AdventureRevealService.chest_count(floor, true) == 2 - expected.size(), "no automatic reveal")
	for key in before.streams:
		_check((before.streams[key] != run.random_streams.to_dict().streams[key]) == (key == "enemies"), "only enemy stream advances")


## 构造已探索过的出发格时，不能提前把相邻的另一个宝箱标为已开启。
func _approach(floor: AdventureFloorState, chest: AdventureRoomState) -> AdventureRoomState:
	for neighbor in floor.get_adjacent_rooms(chest.room_id):
		if neighbor.room_type not in [AdventureEnums.RoomType.CHEST, AdventureEnums.RoomType.MYSTERY] and not neighbor.runtime_data.has("encounter_pending"):
			return neighbor
	return null


func _open(index: int) -> void:
	var session := AdventureSessionService.new()
	var store := MemoryStore.new("chest")
	session.save_store = store
	var run := AdventureRunLifecycle.build_run(3245, AdventureDefinition.new())
	session.current_run = run
	if index == 1:
		run.floor_index = index
		run.floor_state = AdventureMapGenerator.new().generate(run.run_seed, index, AdventureDefinition.new(), run.random_streams)
	var floor := run.floor_state
	# 河岸先开公开宝箱，灰垒留到第三箱，奖励随实际开启顺序。
	var rooms := _chests(floor)
	rooms.sort_custom(func(a, b): return a.content_revealed and not b.content_revealed)
	if index == 1:
		rooms.reverse()
	var ids := rooms.map(func(room): return room.room_id)
	var chest := floor.get_room(ids[0])
	var neighbor := _approach(floor, chest)
	neighbor.visited = true
	neighbor.completed = true
	neighbor.content_revealed = true
	floor.current_room_id = neighbor.room_id
	if index == 1:
		_check(not AdventureRevealService.scout(run).is_empty(), "scout near")
	var before := run.random_streams.to_dict()
	var gold := run.gold
	_check(session.request_move(chest.room_id).ok and session.has_pending_reward(), "walk onto chest")
	var reward := session.get_pending_reward()
	if reward.is_empty():
		session.free()
		return
	_check(reward.gold == 20 and reward.equipment.size() == 1 and reward.max_equipment == 1 and not reward.has("cards"), "exact rewards")
	_check(int(reward.equipment[0].rarity) == (CardEnums.Rarity.RARE if index == 0 else CardEnums.Rarity.EPIC), "chapter rarity")
	var after := run.random_streams.to_dict()
	for key in before.streams:
		_check((after.streams[key] != before.streams[key]) == (key == "equipment_rewards"), "chest sequence " + key)
	_check(run.gold == gold and run.floor_state.danger == 1, "initial visit")
	store.reject = true
	_check(not session.claim_reward_resource("gold") and run.gold == gold, "rollback coins")
	store.reject = false
	_check(session.claim_reward_resource("gold") and run.gold == gold + 20, "claim coins")
	run = store._deserialize_run(store.saved)
	session.current_run = run
	_check(not session.claim_reward_resource("gold") and session.get_pending_reward().equipment == reward.equipment, "one gold payout across reload")
	var id := str(reward.equipment[0].id)
	var hero := run.party[0]
	_check(session.claim_reward_candidate(id), "claim gear")
	_check(not session.claim_reward_candidate(id), "gear claimed once")
	_check(session.settle_pending_reward(), "leave")
	_check(session.request_move(neighbor.room_id).ok and session.request_move(chest.room_id).ok, "revisit")
	_check(not session.has_pending_reward() and run.random_streams.to_dict() == after and run.gold == gold + 20, "no repeat loot")
	for number in [2, 3]:
		var target := run.floor_state.get_room(ids[number - 1])
		var start := _approach(run.floor_state, target)
		start.visited = true
		start.content_revealed = true
		run.floor_state.current_room_id = start.room_id
		_check(session.request_move(target.room_id).ok and session.has_pending_reward(), "open chest %d" % number)
		var offer := session.get_pending_reward()
		if offer.is_empty():
			break
		_check(offer.max_equipment == 1 and offer.equipment.size() == (2 if number == 3 and index == 1 else 1), "one pick")
		_check(int(offer.equipment[0].rarity) == (CardEnums.Rarity.EPIC if number == 3 or index == 1 else CardEnums.Rarity.RARE), "third chest quality")
		_check(session.settle_pending_reward(), "settle")
	session.free()
