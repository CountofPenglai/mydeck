extends Node
var failures := 0
var danger_service: Script
var reveal_service: Script
var travel_service: Script

func _ready() -> void:
	for path in ["adventure_danger_service", "adventure_reveal_service", "adventure_travel_service"]:
		_check(ResourceLoader.exists("res://scripts/adventure/"+path+".gd"), path+" missing")
	if failures:
		get_tree().quit(1)
		return
	danger_service = load("res://scripts/adventure/adventure_danger_service.gd")
	reveal_service = load("res://scripts/adventure/adventure_reveal_service.gd")
	travel_service = load("res://scripts/adventure/adventure_travel_service.gd")
	_test_danger()
	_test_reveal()
	_test_travel()
	print("HEX_DANGER_TRAVEL: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _floor():
	var result = AdventureFloorState.new()
	result.floor_seed = 73
	result.current_room_id = "a"
	for i in range(7):
		var room = AdventureRoomState.from_dict({
			"id": String.chr(97+i), "cell": [i,0],
			"type": AdventureEnums.RoomType.CHEST if i > 0 else AdventureEnums.RoomType.START,
			"visited": i == 0, "content_revealed": i == 0, "completed": i == 0,
		})
		result.rooms.append(room)
	return result

func _test_danger() -> void:
	var rng := RunRandomStreams.create(427).get_stream(&"enemies")
	for row in [[0,0],[3,0],[4,10],[7,10],[8,20],[11,20],[12,40],[15,40],[16,60],[17,60],[99,60]]:
		_check(danger_service.bonus_percent(row[0]) == row[1], "danger multiplier boundary")
	var floor = _floor()
	floor.danger = 3
	danger_service.advance(floor, rng)
	_check(floor.danger == 4 and _visible_chests(floor) == 0, "first threshold does not reveal")
	_check(floor.get_room("a").content_revealed and not floor.get_room("b").content_revealed, "exclude revealed and entering tiles")
	for i in range(4):
		danger_service.advance(floor, rng)
	_check(floor.danger == 8 and _visible_chests(floor) == 0, "second threshold does not reveal")
	var restored = AdventureFloorState.from_dict(floor.to_dict())
	danger_service.advance(restored, rng)
	_check(_visible_chests(restored) == 0, "restore never repeats reveals")
	var scarce = _floor()
	for room in scarce.rooms:
		room.room_type = AdventureEnums.RoomType.EVENT
	scarce.danger = 5
	danger_service.advance(scarce, rng)
	scarce.rooms[2].room_type = AdventureEnums.RoomType.CHEST
	danger_service.advance(scarce, rng)
	_check(_visible_chests(scarce) == 0, "no deferred compensation")

func _test_reveal() -> void:
	var run := PartyRunState.new()
	run.floor_state = _floor()
	_check(reveal_service.targets(run.floor_state) == ["b", "c"], "radius two")
	_check(reveal_service.scout(run) == ["b", "c"], "reveal both")
	_check(reveal_service.scout(run).is_empty(), "no second scan")
	_check(not run.floor_state.get_room("d").content_revealed, "outside radius")
	_check(run.floor_state.current_room_id == "a" and run.floor_state.danger == 0, "no movement")


func _test_travel() -> void:
	var floor = _floor()
	_check(travel_service.plan(floor, "b") == _strings(["b"]), "adjacent new tile allowed")
	_check(travel_service.plan(floor, "c").is_empty(), "cannot cross unexplored intermediate")
	floor.get_room("b").visited = true
	_check(travel_service.plan(floor, "c") == _strings(["b","c"]), "explored intermediate allowed")
	floor.get_room("c").content_revealed = true
	_check(travel_service.plan(floor, "d").is_empty(), "scouted intermediate still unexplored")
	_check(travel_service.plan(floor, "missing").is_empty(), "invalid destination")
	_check(travel_service.plan(floor, "a").is_empty(), "current tile no travel")

func _visible_chests(floor) -> int:
	var total := 0
	for room in floor.rooms:
		if room.room_type == AdventureEnums.RoomType.CHEST and room.content_revealed:
			total += 1
	return total

func _strings(values: Array) -> Array[String]:
	var result: Array[String] = []
	for value in values:
		result.append(str(value))
	return result

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("HEX_DANGER_TRAVEL: "+message)
