extends RefCounted

## 两章共用偏移六边格。# 是陆地，F 是完整的堡垒，+ 沿已有陆地生长，. 留给水面或荒野。
## 轮廓决定新图布局与绘图风格，读档后命中和行军以保存的格子为准。
const BANK := [
	"####+++.....",
	"#####++++...",
	"+#######+++.",
	"..+######++.",
	"....++#####+",
	".....+####+.",
	"....++####+.",
	"...++###++..",
]
const MARCH := [
	"##+++#+....",
	"###+##++...",
	"+######+...",
	"+###++#FFFF",
	"++###++FFFF",
	"++##++.FFFF",
	".++++..FFFF",
]
const LEGACY_COLUMNS := 8
enum Region { LEGACY, RIVER, WILDERNESS, STRONGHOLD }
const LABELS := ["", "新月河岸", "旷野", "失落圣垒"]


static func shape(floor_index: int) -> Array:
	return BANK if floor_index == 0 else MARCH


static func build_cells(floor_index: int, count: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var mask := shape(floor_index)
	var occupied := {}
	var shore: Array[Vector2i] = []
	for y in mask.size():
		for x in mask[y].length():
			match mask[y][x]:
				"#", "F":
					occupied[Vector2i(x, y)] = true
				"+":
					shore.append(Vector2i(x, y))

	# 新格至少有两条共边，保留绕行。河岸按行延展，避免在岸上挖出孤立的水坑。
	while occupied.size() < count:
		var candidates: Array[Vector2i] = []
		for cell in shore:
			if floor_index == 0 and not (occupied.has(cell + Vector2i.LEFT) or occupied.has(cell + Vector2i.RIGHT)):
				continue
			var neighbors := 0
			for adjacent in AdventureHexGeometry.neighbors(cell):
				if occupied.has(adjacent):
					neighbors += 1
			if neighbors >= 2:
				candidates.append(cell)
		if candidates.is_empty():
			push_error("No more terrain cells for chapter %d, requested %d" % [floor_index + 1, count])
			break
		var next := candidates[rng.randi_range(0, candidates.size() - 1)]
		occupied[next] = true
		shore.erase(next)
	# 按行分配房间 ID，地块生长顺序不影响后续角色分配的遍历顺序。
	var cells: Array[Vector2i] = []
	for y in mask.size():
		for x in mask[y].length():
			if occupied.has(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
	return cells


static func is_legacy(floor: AdventureFloorState) -> bool:
	return floor.grid_size.x <= LEGACY_COLUMNS


static func boss_anchor(floor: AdventureFloorState) -> Vector2i:
	# 河湾最远端是右下岬角，中段凸进水中的礁石并不改变首领候选区。
	if not is_legacy(floor) and floor.floor_index == 0:
		return Vector2i(8, 7)
	return floor.grid_size - Vector2i.ONE


static func shop_anchor(floor: AdventureFloorState) -> Vector2i:
	return floor.grid_size / 2


static func region_at(floor: AdventureFloorState, cell: Vector2i) -> Region:
	if floor == null or is_legacy(floor):
		return Region.LEGACY
	if floor.floor_index == 0:
		return Region.RIVER
	if cell.y >= 0 and cell.y < MARCH.size():
		var row: String = MARCH[cell.y]
		if cell.x >= 0 and cell.x < row.length() and row[cell.x] == "F":
			return Region.STRONGHOLD
	return Region.WILDERNESS
