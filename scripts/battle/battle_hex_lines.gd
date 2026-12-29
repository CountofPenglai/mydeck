extends RefCounted
class_name BattleHexLines

## 六向直线按轴坐标推进。宽线由中轴向两侧逐对展开，每一条只在自身遇到永久墙体或地图边界时停止。
static func cells(map: BattleMapData, origin: Vector2i, direction: int, length: int, width: int = 1) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if direction < 0 or direction >= 6 or length < 1 or width not in [1, 3, 5]:
		return result
	var start := BattleHexGrid.offset_to_axial(origin)
	var forward := BattleHexGrid.AXIAL_DIRECTIONS[direction]
	for lane in width:
		var side := 0 if lane == 0 else (-1 if lane % 2 == 1 else 1)
		var first := start + BattleHexGrid.AXIAL_DIRECTIONS[posmod(direction + side, 6)] * maxi(1, (lane + 1) / 2)
		for i in length:
			var cell := BattleHexGrid.axial_to_offset(first + forward * i)
			if map.blocks_static_sight(cell):
				break
			result.append(cell)
	return result


## 直线喷吐只能选六条轴线上的主目标。锁人后取最近方向的攻击则允许偏轴。
static func through(map: BattleMapData, origin: Vector2i, target: Vector2i, length: int) -> Array[Vector2i]:
	var line := cells(map, origin, BattleHexGrid.direction_index(origin, target), length)
	if not line.has(target):
		line.clear()
	return line


static func opponents(c: BattleController, u: BattleUnitState, area: Array[Vector2i]) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	for other in c.get_opposing_units(u):
		if not other.is_deployed:
			continue
		for cell in other.get_occupied_cells():
			if area.has(cell):
				result.append(other)
				break
	return result


## 扇形以六向中轴为中心。逐格检查投射线，永久地形只遮住自身和后面的格。
static func fan(map: BattleMapData, origin: Vector2i, direction: int, length: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if direction < 0 or direction >= 6:
		return result
	# 向两侧展开至半径的一半，两条方向分界线均计入，避免取整使某个朝向偏窄。
	var axis := BattleHexGrid.AXIAL_DIRECTIONS[direction]
	var start := BattleHexGrid.offset_to_axial(origin)
	for cell in map.get_cells_in_range(origin, length):
		var depth := BattleHexGrid.distance(origin, cell)
		var center := BattleHexGrid.axial_to_offset(start + axis * depth)
		if depth == 0 or BattleHexGrid.distance(center, cell) * 2 > depth:
			continue
		if clear_ray(map, origin, cell):
			result.append(cell)
	return result


## 选择命中角色最多的六向扇形，同分按方向顺序取首个。
static func best_fan(c: BattleController, u: BattleUnitState, origin: Vector2i, radius: int) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	var score := -1
	for direction in 6:
		var area := fan(c.map_data, origin, direction, radius)
		var hits := opponents(c, u, area).size()
		if hits > score:
			best = area
			score = hits
	return best


## 自由瞄准的单格直线，最远到指定格。与六向直线一样，永久障碍截断射线。
static func toward(map: BattleMapData, origin: Vector2i, goal: Vector2i, length: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell in BattleHexGrid.line(origin, goal):
		if cell == origin:
			continue
		if result.size() >= length or map.blocks_static_sight(cell):
			break
		result.append(cell)
	return result


static func clear_ray(map: BattleMapData, origin: Vector2i, goal: Vector2i) -> bool:
	for point in BattleHexGrid.line(origin, goal):
		if point != origin and map.blocks_static_sight(point):
			return false
	return true


## 六向扇形以邻格确定中轴。自由瞄准直接用目标方向，两者共用边界和遮挡判定。
static func sector(c: BattleController, origin: Vector2i, direction: int, radius: int) -> Array[Vector2i]:
	if direction < 0 or direction >= 6:
		return []
	var aim := BattleHexGrid.offset_to_axial(origin) + BattleHexGrid.AXIAL_DIRECTIONS[direction]
	return sector_toward(c.map_data, origin, BattleHexGrid.axial_to_offset(aim), radius)


static func sector_toward(map: BattleMapData, origin: Vector2i, goal: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var start := map.cell_to_map(origin)
	var axis := (map.cell_to_map(goal) - start).normalized()
	for cell in map.get_cells_in_range(origin, radius):
		# 两侧各 60°，恰在边界的格心计入范围。
		var bearing := (map.cell_to_map(cell) - start).normalized()
		if axis.dot(bearing) >= 0.5 - 0.00001 and clear_ray(map, origin, cell):
			result.append(cell)
	return result


## 轴坐标两基向量夹角60°。返回点积的两倍，半圆边界和同向击退排序均用整数比较。
static func depth_along(origin: Vector2i, cell: Vector2i, axis: Vector2i) -> int:
	var delta := BattleHexGrid.offset_to_axial(cell) - BattleHexGrid.offset_to_axial(origin)
	return delta.x * (2 * axis.x + axis.y) + delta.y * (axis.x + 2 * axis.y)


static func semicircle(map: BattleMapData, origin: Vector2i, direction: int, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var axis := BattleHexGrid.AXIAL_DIRECTIONS[direction]
	for cell in map.get_cells_in_range(origin, radius):
		if cell != origin and depth_along(origin, cell, axis) >= 0 and clear_ray(map, origin, cell):
			result.append(cell)
	return result
