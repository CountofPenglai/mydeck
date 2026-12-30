extends Resource
class_name AdventureFloorState

@export var floor_index: int = 0
@export var floor_seed: int = 0
@export var grid_size: Vector2i = Vector2i(8, 6)
@export var rooms: Array[AdventureRoomState] = []
@export var current_room_id: String = ""
@export var danger: int = 0
## 只在未侦查的普通问号首次进格时推进，换章随地图重置。
const MYSTERY_CHANCE_STEP := 10
@export var mystery_battle_chance: int = MYSTERY_CHANCE_STEP
## 按升档顺序记录本章危险诅咒。已经发放过的仍会强化之后的敌人。
@export var danger_curses := PackedStringArray()
@export var offered_curse_count := 0

@export var normal_battle_victories: int = 0
## 本章全部胜场用于卡牌品质。普通遭遇的分档仍只读普通胜场。
@export var battle_victories: int = 0


## 记录未修正的基础概率。腐化只修正本次判断，换档不会改写递增进度。
func battle_chance(band: PartyRunState.CorruptionBand) -> int:
	var modifier := 0
	match band:
		PartyRunState.CorruptionBand.LOW:
			modifier = -5
		PartyRunState.CorruptionBand.HIGH:
			modifier = 5
	return clampi(mystery_battle_chance + modifier, 0, 100)


func get_room(room_id: String) -> AdventureRoomState:
	for room in rooms:
		if room != null and room.room_id == room_id:
			return room
	return null


func get_room_at(cell: Vector2i) -> AdventureRoomState:
	for room in rooms:
		if room != null and room.cell == cell:
			return room
	return null


func get_current_room() -> AdventureRoomState:
	return get_room(current_room_id)


func get_adjacent_rooms(room_id: String = "") -> Array[AdventureRoomState]:
	var source := get_room(current_room_id if room_id.is_empty() else room_id)
	var result: Array[AdventureRoomState] = []
	if source == null:
		return result
	for neighbor_cell in AdventureHexGeometry.neighbors(source.cell):
		var neighbor := get_room_at(neighbor_cell)
		if neighbor != null:
			result.append(neighbor)
	return result


func are_connected(first_id: String, second_id: String) -> bool:
	var first := get_room(first_id)
	var second := get_room(second_id)
	return first != null and second != null and AdventureHexGeometry.distance(first.cell, second.cell) == 1


## 从一个房间沿可走的相邻格扩展。河岸和要塞缺口不能当成捷径。
func graph_distances(first_id: String) -> Dictionary:
	var first := get_room(first_id)
	if first == null:
		return {}
	var by_cell := {}
	for room in rooms:
		if room != null:
			by_cell[room.cell] = room
	var distances := {first_id: 0}
	var pending: Array[AdventureRoomState] = [first]
	while not pending.is_empty():
		var current: AdventureRoomState = pending.pop_front()
		var next_distance := int(distances[current.room_id]) + 1
		for cell in AdventureHexGeometry.neighbors(current.cell):
			var neighbor := by_cell.get(cell) as AdventureRoomState
			if neighbor == null or distances.has(neighbor.room_id):
				continue
			distances[neighbor.room_id] = next_distance
			pending.append(neighbor)
	return distances


func graph_distance(first_id: String, second_id: String) -> int:
	return graph_distances(first_id).get(second_id, -1)


func to_dict() -> Dictionary:
	var room_data: Array[Dictionary] = []
	for room in rooms:
		if room != null:
			room_data.append(room.to_dict())
	return {
		"floor_index": floor_index,
		"floor_seed": floor_seed,
		"grid_size": [grid_size.x, grid_size.y],
		"rooms": room_data,
		"current_room_id": current_room_id,
		"danger": danger,
		"mystery_battle_chance": mystery_battle_chance,
		"danger_curses": Array(danger_curses),
		"offered_curse_count": offered_curse_count,
		"normal_battle_victories": normal_battle_victories,
		"battle_victories": battle_victories,
	}


static func from_dict(data: Dictionary) -> AdventureFloorState:
	var result := AdventureFloorState.new()
	result.floor_index = int(data.get("floor_index", 0))
	result.floor_seed = int(data.get("floor_seed", 0))
	var grid_data: Array = data.get("grid_size", [8, 6]) as Array
	if grid_data.size() >= 2:
		result.grid_size = Vector2i(int(grid_data[0]), int(grid_data[1]))
	for room_data in data.get("rooms", []):
		if room_data is Dictionary:
			result.rooms.append(AdventureRoomState.from_dict(room_data))
	result.current_room_id = str(data.get("current_room_id", ""))
	result.danger = int(data.get("danger", 0))
	result.mystery_battle_chance = int(data.get("mystery_battle_chance", MYSTERY_CHANCE_STEP))
	result.danger_curses = PackedStringArray(data.get("danger_curses", []))
	result.offered_curse_count = int(data.get("offered_curse_count", 0))
	result.normal_battle_victories = int(data.get("normal_battle_victories", 0))
	result.battle_victories = int(data.get("battle_victories", 0))
	return result
