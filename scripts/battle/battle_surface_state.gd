extends RefCounted
class_name BattleSurfaceState

## 仅管理有效地表、永久供给与持续时间。生成伤害和传播由 BattleSurfaceService 结算。
signal state_changed(cell: Vector2i)

enum Element {
	NONE,
	FIRE,
	WATER,
	EARTH,
	AIR,
	STEAM,
	LAVA,
	BLAZE,
	POISON_BOG,
	ICE,
	SANDSTORM,
	IGNITION, # 瞬时事件，不是可持续存在的地表。
}

enum Terrain {
	NONE,
	SHALLOW_WATER,
	MAGMA_FISSURE,
	ABYSS,
}

enum Channel {
	NONE,
	GROUND,
	AIR,
}

const BASE_ELEMENTS: Array[int] = [Element.FIRE, Element.WATER, Element.EARTH, Element.AIR]
const ADVANCED_ELEMENTS: Array[int] = [
	Element.STEAM,
	Element.LAVA,
	Element.BLAZE,
	Element.POISON_BOG,
	Element.ICE,
	Element.SANDSTORM,
]
const REACTION_ORDER: Array[int] = [
	Element.STEAM, Element.ICE, Element.POISON_BOG,
	Element.IGNITION, Element.BLAZE, Element.SANDSTORM,
]
const SANDSTORM_ROUNDS := 2
const SLIDE_STEPS := 2
const SLIDES_PER_MOVE := 1

var _map_data: BattleMapData
var _cells: Dictionary = {}
var _collected_sources: Dictionary = {}
var _next_source_serial: int = 1


func setup(map_data: BattleMapData) -> void:
	_map_data = map_data
	_cells.clear()
	_collected_sources.clear()
	_next_source_serial = 1
	if map_data == null:
		return
	for terrain_entry in map_data.terrain_cells:
		if terrain_entry == null or not map_data.is_valid_cell(terrain_entry.cell):
			continue
		if terrain_entry.terrain <= Terrain.NONE or terrain_entry.terrain > Terrain.ABYSS:
			continue
		set_terrain(terrain_entry.cell, terrain_entry.terrain)
	for entry in map_data.element_cells:
		if entry == null or not map_data.is_valid_cell(entry.cell):
			continue
		if entry.element == Element.LAVA:
			create_advanced_surface(entry.cell, Element.LAVA, 1)
			continue
		if not BASE_ELEMENTS.has(entry.element):
			continue
		if not entry.renewable:
			add_residue(entry.cell, entry.element, 0, true)
			continue
		add_persistent_source(
			entry.cell,
			entry.element,
			"legacy:%d:%d:%d" % [entry.cell.x, entry.cell.y, entry.element],
			"map"
		)


func clear() -> void:
	_cells.clear()
	_collected_sources.clear()
	_next_source_serial = 1


func set_terrain(cell: Vector2i, terrain: int) -> bool:
	if not _is_valid_cell(cell) or terrain < Terrain.NONE or terrain > Terrain.ABYSS:
		return false
	var state: Dictionary = _get_or_create_cell(cell)
	var previous := int(state.get("terrain", Terrain.NONE))
	if previous == terrain:
		return false
	var sources: Array = state.get("sources", []) as Array
	for index in range(sources.size() - 1, -1, -1):
		var source: Dictionary = sources[index] as Dictionary
		if str(source.get("kind", "")) == "terrain":
			sources.remove_at(index)
	var terrain_element := _element_for_terrain(terrain)
	if terrain_element != Element.NONE:
		sources.append({
			"id": "terrain:%d:%d" % [cell.x, cell.y],
			"element": terrain_element,
			"kind": "terrain",
			"covered": not (state.ground as Dictionary).is_empty() or not (state.air as Dictionary).is_empty() or not (state.residues as Dictionary).is_empty(),
		})
	state["terrain"] = terrain
	state["sources"] = sources
	_store_or_erase(cell, state)
	state_changed.emit(cell)
	return previous != terrain


func get_terrain(cell: Vector2i) -> int:
	var state: Dictionary = _get_cell(cell)
	return int(state.get("terrain", Terrain.NONE))


func is_terrain_effective(cell: Vector2i, terrain: int = -1) -> bool:
	var state: Dictionary = _get_cell(cell)
	if not (state.get("ground", {}) as Dictionary).is_empty():
		return false
	var current: int = int(state.get("terrain", Terrain.NONE))
	if current in [Terrain.ABYSS, Terrain.SHALLOW_WATER] and not is_water(cell):
		return false
	return current != Terrain.NONE if terrain < 0 else current == terrain


func add_persistent_source(
	cell: Vector2i,
	element: int,
	source_id: String = "",
	source_kind: String = "effect"
) -> String:
	if not _is_valid_cell(cell) or not BASE_ELEMENTS.has(element):
		return ""
	var actual_id := source_id
	if actual_id.is_empty():
		actual_id = "source:%d" % _next_source_serial
		_next_source_serial += 1
	var state: Dictionary = _get_or_create_cell(cell)
	var sources: Array = state.get("sources", []) as Array
	for value in sources:
		var source: Dictionary = value as Dictionary
		if str(source.get("id", "")) == actual_id:
			source["element"] = element
			source["kind"] = source_kind
			_store_or_erase(cell, state)
			state_changed.emit(cell)
			return actual_id
	sources.append({"id": actual_id, "element": element, "kind": source_kind,
		"covered": not (state.ground as Dictionary).is_empty() or not (state.air as Dictionary).is_empty()})
	state["sources"] = sources
	_store_or_erase(cell, state)
	state_changed.emit(cell)
	return actual_id


func remove_persistent_source(cell: Vector2i, source_id: String) -> bool:
	var state: Dictionary = _get_cell(cell)
	var sources: Array = state.get("sources", []) as Array
	for index in range(sources.size() - 1, -1, -1):
		var source: Dictionary = sources[index] as Dictionary
		if str(source.get("id", "")) == source_id:
			sources.remove_at(index)
			state["sources"] = sources
			_store_or_erase(cell, state)
			state_changed.emit(cell)
			return true
	return false


func add_residue(cell: Vector2i, element: int, current_round: int, until_consumed := false) -> bool:
	if not _is_valid_cell(cell) or not BASE_ELEMENTS.has(element):
		return false
	var state: Dictionary = _get_or_create_cell(cell)
	var residues: Dictionary = state.get("residues", {}) as Dictionary
	var entry: Dictionary = residues.get(element, {}) as Dictionary
	if entry.is_empty():
		entry = {
			"id": "residue:%d" % _next_source_serial,
			"element": element,
			"kind": "residue",
		}
		_next_source_serial += 1
	entry["expires_round"] = -1 if until_consumed or entry.get("expires_round", 0) == -1 else current_round + 3
	residues[element] = entry
	state["residues"] = residues
	_store_or_erase(cell, state)
	state_changed.emit(cell)
	return true


func remove_residue(cell: Vector2i, element: int) -> bool:
	var state: Dictionary = _get_cell(cell)
	var residues: Dictionary = state.get("residues", {}) as Dictionary
	if not residues.has(element):
		return false
	residues.erase(element)
	state["residues"] = residues
	_store_or_erase(cell, state)
	state_changed.emit(cell)
	return true


func apply_base_element(cell: Vector2i, element: int, current_round: int) -> Dictionary:
	return apply_base_elements(cell, [element], current_round)


## 一次调用是一批真正同时生效的元素。多次调用严格保留先后顺序。
func apply_base_elements(cell: Vector2i, incoming: Array, current_round: int) -> Dictionary:
	var reactions: Array[int] = []
	var result := {"cell": cell, "reactions": reactions, "residue_created": false}
	if not _is_valid_cell(cell):
		return result
	var pool := get_reaction_elements(cell)
	var added: Array[int] = []
	for value in incoming:
		var element := int(value)
		if BASE_ELEMENTS.has(element):
			added.append(element)
	var state := _get_or_create_cell(cell)
	# 高级地表只接受明文规定的二次反应，不参与基础元素的拆分配对。
	if get_air_effect(cell) == Element.STEAM and added.has(Element.AIR):
		state.air = {}
		added.erase(Element.AIR)
	if get_air_effect(cell) == Element.SANDSTORM and added.has(Element.WATER):
		state.air = {}
		added.erase(Element.WATER)
		added.append(Element.EARTH)
	if get_ground_effect(cell) == Element.ICE and added.has(Element.FIRE):
		state.ground = {}
		added.erase(Element.FIRE)
		added.append(Element.WATER)
	if get_ground_effect(cell) == Element.POISON_BOG and added.has(Element.FIRE):
		state.ground = {}
		added.erase(Element.FIRE)
		reactions.append(Element.IGNITION)
	pool.append_array(added)
	for reaction in REACTION_ORDER:
		var pair := get_component_elements(reaction)
		while pool.has(pair[0]) and pool.has(pair[1]):
			pool.erase(pair[0])
			pool.erase(pair[1])
			for component in pair:
				if added.has(component):
					added.erase(component)
				else:
					_consume_base(state, component)
			reactions.append(reaction)
	for reaction in reactions:
		if reaction in [Element.IGNITION, Element.BLAZE]:
			added.append(Element.FIRE)
		else:
			create_advanced_surface(cell, reaction, current_round)
	for element in added:
		result.residue_created = add_residue(cell, element, current_round)
	_store_or_erase(cell, state)
	state_changed.emit(cell)
	return result


func _consume_base(state: Dictionary, element: int) -> void:
	(state.residues as Dictionary).erase(element)
	for source: Dictionary in state.sources:
		if source.element == element:
			source.covered = true


func create_advanced_surface(cell: Vector2i, element: int, current_round: int) -> void:
	if not _is_valid_cell(cell) or not ADVANCED_ELEMENTS.has(element):
		return
	var state: Dictionary = _get_or_create_cell(cell)
	var duration := SANDSTORM_ROUNDS if element == Element.SANDSTORM else 2 if element == Element.STEAM else 3
	var channel := get_channel_for_element(element)
	var key := "ground" if channel == Channel.GROUND else "air"
	var current: Dictionary = state.get(key, {}) as Dictionary
	if int(current.get("element", Element.NONE)) == element:
		current["expires_round"] = current_round + duration
	else:
		current = {
			"id": "effect:%d" % _next_source_serial,
			"element": element,
			"expires_round": current_round + duration,
			"kind": "advanced",
		}
		_next_source_serial += 1
	state[key] = current
	_store_or_erase(cell, state)
	state_changed.emit(cell)


func get_ground_effect(cell: Vector2i) -> int:
	var state: Dictionary = _get_cell(cell)
	var effect: Dictionary = state.get("ground", {}) as Dictionary
	return int(effect.get("element", Element.NONE))


func get_air_effect(cell: Vector2i) -> int:
	var state: Dictionary = _get_cell(cell)
	var effect: Dictionary = state.get("air", {}) as Dictionary
	return int(effect.get("element", Element.NONE))


## 【移除地表】清除实际覆盖格上的元素来源、残留与地表效果，保留地形和占格物件。
func remove_surfaces(cells: Array[Vector2i]) -> void:
	for cell in cells:
		clear_elements(cell)


func clear_elements(cell: Vector2i) -> void:
	var state := _get_cell(cell)
	if state.is_empty():
		return
	state["ground"] = {}
	state["air"] = {}
	state["sources"] = []
	state["residues"] = {}
	_store_or_erase(cell, state)
	state_changed.emit(cell)


func get_element(cell: Vector2i) -> int:
	var ground := get_ground_effect(cell)
	if ground != Element.NONE:
		return ground
	var air := get_air_effect(cell)
	if air != Element.NONE:
		return air
	var elements: Array[int] = get_readable_elements(cell)
	return elements[0] if not elements.is_empty() else Element.NONE


func get_base_element(cell: Vector2i) -> int:
	var elements: Array[int] = get_reaction_elements(cell)
	return elements[0] if not elements.is_empty() else Element.NONE


func set_base_element(cell: Vector2i, element: int) -> void:
	if not _is_valid_cell(cell) or not BASE_ELEMENTS.has(element):
		return
	var state: Dictionary = _get_or_create_cell(cell)
	state["sources"] = []
	state["residues"] = {}
	add_persistent_source(
		cell,
		element,
		"legacy:%d:%d" % [cell.x, cell.y],
		"legacy"
	)


func get_reaction_elements(cell: Vector2i) -> Array[int]:
	var result: Array[int] = []
	var state: Dictionary = _get_cell(cell)
	for value in state.get("sources", []) as Array:
		var source: Dictionary = value as Dictionary
		if bool(source.get("covered", false)):
			continue
		_append_base_element(result, int(source.get("element", Element.NONE)))
	var residues: Dictionary = state.get("residues", {}) as Dictionary
	for element in BASE_ELEMENTS:
		if residues.has(element):
			_append_base_element(result, element)
	return result


func get_readable_elements(cell: Vector2i) -> Array[int]:
	var result: Array[int] = get_reaction_elements(cell)
	for component in get_component_elements(get_ground_effect(cell)):
		_append_base_element(result, component)
	for component in get_component_elements(get_air_effect(cell)):
		_append_base_element(result, component)
	return result


func get_collectible_entries(cell: Vector2i, collector_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var state: Dictionary = _get_cell(cell)
	for value in state.get("sources", []) as Array:
		var source: Dictionary = value as Dictionary
		if bool(source.get("covered", false)):
			continue
		if not _collected_sources.has(_collection_key(collector_id, str(source.get("id", "")))):
			result.append(source.duplicate(true))
	var residues: Dictionary = state.get("residues", {}) as Dictionary
	for element in BASE_ELEMENTS:
		if residues.has(element):
			result.append((residues[element] as Dictionary).duplicate(true))
	for key in ["ground", "air"]:
		var effect: Dictionary = state.get(key, {}) as Dictionary
		if effect.is_empty():
			continue
		if _collected_sources.has(_collection_key(collector_id, str(effect.get("id", "")))):
			continue
		var collectible := effect.duplicate(true)
		collectible["components"] = get_component_elements(int(effect.get("element", Element.NONE)))
		result.append(collectible)
	return result


func commit_collection(
	cell: Vector2i,
	collector_id: String,
	entries: Array[Dictionary],
	successful_elements: Array[int]
) -> void:
	if successful_elements.is_empty():
		return
	var state: Dictionary = _get_cell(cell)
	var residues: Dictionary = state.get("residues", {}) as Dictionary
	var changed := false
	for entry in entries:
		var components: Array[int] = []
		if entry.has("components"):
			components.assign(entry.get("components", []) as Array)
		else:
			components.append(int(entry.get("element", Element.NONE)))
		var collected := false
		for component in components:
			if successful_elements.has(component):
				collected = true
				break
		if not collected:
			continue
		if str(entry.get("kind", "")) == "residue":
			var residue_element := int(entry.get("element", Element.NONE))
			if residues.has(residue_element):
				residues.erase(residue_element)
				changed = true
		else:
			_collected_sources[_collection_key(collector_id, str(entry.get("id", "")))] = true
	state["residues"] = residues
	_store_or_erase(cell, state)
	if changed:
		state_changed.emit(cell)


func advance_round(current_round: int) -> Dictionary:
	var restored := {}
	var changed_cells: Array[Vector2i] = []
	for cell_value in _cells.keys():
		var cell: Vector2i = cell_value
		var state: Dictionary = _get_cell(cell)
		var changed := false
		for key in ["ground", "air"]:
			var effect: Dictionary = state.get(key, {}) as Dictionary
			var expires_round := int(effect.get("expires_round", -1))
			if expires_round >= 0 and current_round >= expires_round:
				state[key] = {}
				changed = true
		var residues: Dictionary = state.get("residues", {}) as Dictionary
		for element_value in residues.keys():
			var residue: Dictionary = residues.get(element_value, {}) as Dictionary
			var expires_round := int(residue.get("expires_round", -1))
			if expires_round >= 0 and current_round >= expires_round:
				residues.erase(element_value)
				changed = true
		state["residues"] = residues
		if state.air.is_empty() and state.ground.is_empty() and residues.is_empty() and get_reaction_elements(cell).is_empty():
			for source: Dictionary in state.sources:
				if bool(source.get("covered", false)):
					source.covered = false
					restored[cell] = source.element
					changed = true
					break
		_store_or_erase(cell, state)
		if changed:
			changed_cells.append(cell)
	for cell in changed_cells:
		state_changed.emit(cell)
	return restored


## 预览只复制地表数据，不执行战斗事件或访问随机序列。
func preview_copy() -> BattleSurfaceState:
	var copy := BattleSurfaceState.new()
	copy._map_data = _map_data
	copy._cells = _cells.duplicate(true)
	copy._next_source_serial = _next_source_serial
	return copy


func water_damage(cell: Vector2i, amount: int, metadata: Dictionary) -> int:
	if not is_water(cell):
		return amount
	var card := metadata.get("source_card") as CardData
	if metadata.get("fire", false) or metadata.get("explosion", false) or (card != null and (card.element_tags & CardEnums.ElementTag.FIRE) != 0):
		return floori(float(amount) * 0.5)
	return amount


func has_base(cell: Vector2i, element: int) -> bool:
	return get_reaction_elements(cell).has(element)


func is_scorched_earth(cell: Vector2i) -> bool:
	var residue: Dictionary = _get_cell(cell).get("residues", {}).get(Element.EARTH, {})
	return residue.get("expires_round", 0) == -1


func is_water(cell: Vector2i) -> bool:
	return get_ground_effect(cell) == Element.NONE and has_base(cell, Element.WATER)


func get_movement_cost(cell: Vector2i, previous: Vector2i = BattleHexGrid.INVALID_CELL, aquatic := false, protected := false) -> int:
	var cost := 1
	if not protected and get_ground_effect(cell) == Element.POISON_BOG:
		cost += 1
	elif not aquatic and is_water(cell) and not is_water(previous):
		cost += 1
	if _map_data != null and _map_data.is_high_ground(cell) and not _map_data.is_high_ground(previous):
		cost += 1
	return cost


func entry_damage(cell: Vector2i, unit: BattleUnitState) -> int:
	if unit == null or unit.is_flying():
		return 0
	var amount := 3 if is_terrain_effective(cell, Terrain.MAGMA_FISSURE) else 0
	if not unit.has_status("surface_immunity"):
		if get_ground_effect(cell) == Element.LAVA:
			amount += 3
		if has_base(cell, Element.FIRE):
			amount += 2
	return amount


func blocks_sight(origin: Vector2i, target: Vector2i) -> bool:
	if BattleHexGrid.distance(origin, target) <= 1:
		return false
	for cell in BattleHexGrid.line(origin, target):
		if get_air_effect(cell) == Element.STEAM:
			return true
	return false


func wind_range_bonus(cell: Vector2i) -> int:
	return int(has_base(cell, Element.AIR))


func get_damage_reduction(cell: Vector2i, _is_ranged := false) -> int:
	return int(has_base(cell, Element.EARTH))


func get_component_elements(element: int) -> Array[int]:
	var result: Array[int] = []
	match element:
		Element.STEAM:
			result.assign([Element.FIRE, Element.WATER])
		Element.IGNITION, Element.LAVA:
			result.assign([Element.FIRE, Element.EARTH])
		Element.BLAZE:
			result.assign([Element.FIRE, Element.AIR])
		Element.POISON_BOG:
			result.assign([Element.WATER, Element.EARTH])
		Element.ICE:
			result.assign([Element.WATER, Element.AIR])
		Element.SANDSTORM:
			result.assign([Element.EARTH, Element.AIR])
		_:
			if BASE_ELEMENTS.has(element):
				result.append(element)
	return result


func get_cell_snapshot(cell: Vector2i) -> Dictionary:
	var state: Dictionary = _get_cell(cell)
	return {
		"terrain": int(state.get("terrain", Terrain.NONE)),
		"ground_effect": get_ground_effect(cell),
		"ground_effect_state": (state.get("ground", {}) as Dictionary).duplicate(true),
		"air_effect": get_air_effect(cell),
		"air_effect_state": (state.get("air", {}) as Dictionary).duplicate(true),
		"persistent_sources": (state.get("sources", []) as Array).duplicate(true),
		"residues": (state.get("residues", {}) as Dictionary).duplicate(true),
		"readable_elements": get_readable_elements(cell),
	}


func get_all_active_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell_value in _cells.keys():
		result.append(cell_value as Vector2i)
	result.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		return left.y < right.y or (left.y == right.y and left.x < right.x)
	)
	return result


static func get_channel_for_element(element: int) -> int:
	if [Element.LAVA, Element.POISON_BOG, Element.ICE].has(element):
		return Channel.GROUND
	if [Element.STEAM, Element.BLAZE, Element.SANDSTORM].has(element):
		return Channel.AIR
	return Channel.NONE


static func reaction_for(first: int, second: int) -> int:
	var low := mini(first, second)
	var high := maxi(first, second)
	if low == Element.FIRE and high == Element.WATER:
		return Element.STEAM
	if low == Element.FIRE and high == Element.EARTH:
		return Element.IGNITION
	if low == Element.FIRE and high == Element.AIR:
		return Element.BLAZE
	if low == Element.WATER and high == Element.EARTH:
		return Element.POISON_BOG
	if low == Element.WATER and high == Element.AIR:
		return Element.ICE
	if low == Element.EARTH and high == Element.AIR:
		return Element.SANDSTORM
	return Element.NONE


static func label(element: int) -> String:
	match element:
		Element.FIRE: return "\u706b"
		Element.WATER: return "\u6c34"
		Element.EARTH: return "\u571f"
		Element.AIR: return "风"
		Element.IGNITION: return "爆燃"
		Element.STEAM: return "\u84b8\u6c7d"
		Element.LAVA: return "\u7194\u5ca9"
		Element.BLAZE: return "\u70c8\u7130"
		Element.POISON_BOG: return "\u6bd2\u6cbc"
		Element.ICE: return "\u51b0\u9762"
		Element.SANDSTORM: return "\u6c99\u66b4"
		_: return "\u65e0"


static func terrain_label(terrain: int) -> String:
	match terrain:
		Terrain.SHALLOW_WATER, Terrain.ABYSS: return "水源"
		Terrain.MAGMA_FISSURE: return "岩浆裂隙"
		_: return "普通地面"


static func terrain_description(terrain: int) -> String:
	match terrain:
		Terrain.SHALLOW_WATER, Terrain.ABYSS:
			return "每轮开始时，若该格无其他元素或地表，恢复水元素。"
		Terrain.MAGMA_FISSURE:
			return "无地面效果覆盖时，非飞行单位进入或在本格开始回合时受到 3 点环境伤害。"
		_:
			return "没有额外地形效果。"


static func element_description(element: int) -> String:
	match element:
		Element.FIRE:
			return "生成、进入或在本格结束自身回合时受到 2 点环境伤害。生成及轮末对可破坏物件造成 2 点环境伤害。"
		Element.WATER:
			return "从非水格进入时多消耗 1 格移动距离，水生、飞行、强制移动、冲锋和转移除外。火焰和爆炸伤害减半。"
		Element.EARTH:
			return "伤害减免 +1。从本格开始的强制移动距离减少 1 格。"
		Element.AIR:
			return "远程射程和远程伤害各＋1。在风元素格上开始自身回合时，获得1格额外移动距离。"
		Element.STEAM:
			return "阻挡穿越雾区或从雾内发起、向雾内发起的远程选取。相邻和投掷除外。风可吹散。"
		Element.LAVA:
			return "生成时对非飞行单位和可破坏物件造成 3 点环境伤害。非飞行单位进入或在本格开始回合时再受到 3 点环境伤害。"
		Element.BLAZE:
			return "向半径 2 的 120° 扇形区域扩散火元素，中心留火。"
		Element.POISON_BOG:
			return "每格消耗 2 格移动距离。生成或进入时附加 2 层中毒，每次行动每人最多 2 层。遇火引发爆燃。"
		Element.ICE:
			return "非飞行单位移入时沿原方向免费滑行 2 格，冲锋则延长 2 格。遇火融化成水。"
		Element.SANDSTORM:
			return "生成或进入时致盲至下个自身回合结束，远程和投掷射程至多 2 格。遇水变为土。"
		_:
			return ""


static func color(element: int) -> Color:
	match element:
		Element.FIRE: return Color(0.9, 0.2, 0.08, 0.34)
		Element.WATER: return Color(0.1, 0.45, 0.9, 0.32)
		Element.EARTH: return Color(0.35, 0.5, 0.18, 0.34)
		Element.AIR: return Color(0.65, 0.85, 0.9, 0.28)
		Element.STEAM: return Color(0.75, 0.78, 0.8, 0.42)
		Element.LAVA: return Color(0.95, 0.15, 0.02, 0.5)
		Element.BLAZE: return Color(1.0, 0.48, 0.05, 0.48)
		Element.POISON_BOG: return Color(0.3, 0.58, 0.12, 0.46)
		Element.ICE: return Color(0.45, 0.8, 1.0, 0.44)
		Element.SANDSTORM: return Color(0.68, 0.58, 0.28, 0.42)
		_: return Color.TRANSPARENT


static func terrain_color(terrain: int) -> Color:
	match terrain:
		Terrain.SHALLOW_WATER: return Color(0.08, 0.34, 0.62, 0.36)
		Terrain.MAGMA_FISSURE: return Color(0.48, 0.08, 0.02, 0.52)
		Terrain.ABYSS: return Color(0.03, 0.08, 0.12, 0.7)
		_: return Color.TRANSPARENT


func _get_or_create_cell(cell: Vector2i) -> Dictionary:
	if _cells.has(cell):
		return _cells[cell] as Dictionary
	var state := {
		"terrain": Terrain.NONE,
		"ground": {},
		"air": {},
		"sources": [],
		"residues": {},
	}
	_cells[cell] = state
	return state


func _get_cell(cell: Vector2i) -> Dictionary:
	return _cells.get(cell, {}) as Dictionary


func _store_or_erase(cell: Vector2i, state: Dictionary) -> void:
	var terrain := int(state.get("terrain", Terrain.NONE))
	var ground: Dictionary = state.get("ground", {}) as Dictionary
	var air: Dictionary = state.get("air", {}) as Dictionary
	var sources: Array = state.get("sources", []) as Array
	var residues: Dictionary = state.get("residues", {}) as Dictionary
	if terrain == Terrain.NONE and ground.is_empty() and air.is_empty() \
			and sources.is_empty() and residues.is_empty():
		_cells.erase(cell)
	else:
		_cells[cell] = state


func _is_valid_cell(cell: Vector2i) -> bool:
	return _map_data == null or _map_data.is_valid_cell(cell)


func _append_base_element(target: Array[int], element: int) -> void:
	if BASE_ELEMENTS.has(element) and not target.has(element):
		target.append(element)


func _collection_key(collector_id: String, source_id: String) -> String:
	return "%s|%s" % [collector_id, source_id]


func _element_for_terrain(terrain: int) -> int:
	match terrain:
		Terrain.SHALLOW_WATER, Terrain.ABYSS:
			return Element.WATER
		Terrain.MAGMA_FISSURE:
			return Element.FIRE
	return Element.NONE
