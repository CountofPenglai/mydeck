extends RefCounted
class_name BattleRelief

## 正交镜头中，Y 轴抬高 h 等价于棋盘平面向上偏移 h / tan(俯角)。
## 坐标换算只发生在显示层。寻路、视线和射程始终使用原始格子。
const PITCH := deg_to_rad(53.0)
const HEIGHT := 0.52
const LIFT := HEIGHT / tan(PITCH)


static func center(map: BattleMapData, cell: Vector2i) -> Vector2:
	var p := map.cell_to_map(cell)
	if map.is_high_ground(cell):
		p.y -= map.hex_size * LIFT
	return p


## 右前、左前分别占最低两位，供格线、移动预览及贴地元素共用遮挡关系。
static func occlusion(map: BattleMapData, cell: Vector2i) -> int:
	if map.high_ground.is_empty() or map.is_high_ground(cell):
		return 0
	var right := cell + Vector2i(cell.y & 1, 1)
	return int(map.is_high_ground(right)) | (int(map.is_high_ground(right + Vector2i.LEFT)) << 1)


static func polygon(map: BattleMapData, cell: Vector2i) -> PackedVector2Array:
	var shape := map.get_cell_polygon(cell)
	if map.high_ground.is_empty():
		return shape
	var rise := map.hex_size * LIFT
	if map.is_high_ground(cell):
		for i in 6:
			shape[i].y -= rise
	else:
		# 前排高台遮住了后排平地的下沿，格线和预警随可见边界收口。
		var front := occlusion(map, cell)
		if front & 1:
			shape[1].y -= rise
		if front & 2:
			shape[3].y -= rise
		if front == 3:
			shape[2].y -= rise
		elif front != 0:
			# 单侧遮挡时，台壁拐角是短竖线，另一侧仍保留在原来的落脚面。
			shape.insert(2 if front == 1 else 3, shape[2] - Vector2(0, rise))
	return shape


static func project(map: BattleMapData, p: Vector2) -> Vector2:
	if map == null or map.high_ground.is_empty():
		return p
	var cell := map.map_to_cell(p)
	var height := float(map.is_high_ground(cell))
	var delta := (p - map.cell_to_map(cell)) / map.hex_size
	# 跨格的小人和弹道在两端中心之间连续升降，落脚点与实际台面重合。
	if delta.length_squared() > 0.04:
		var next := map.map_to_cell(map.cell_to_map(cell) + delta.normalized() * map.hex_size * BattleHexGrid.SQRT_THREE)
		var axis := (map.cell_to_map(next) - map.cell_to_map(cell)) / map.hex_size
		var t := delta.dot(axis) / 3.0
		height = lerpf(height, float(map.is_high_ground(next)), smoothstep(0.12, 0.88, t))
	return p - Vector2.DOWN * (height * map.hex_size * LIFT)


static func pick(map: BattleMapData, plane: Vector2) -> Vector2:
	if map == null or map.high_ground.is_empty():
		return plane
	# 先命中抬起的台面，再试下层。台壁投影仍在其所属格内。
	var raised := plane + Vector2.DOWN * (map.hex_size * LIFT)
	return raised if map.is_high_ground(map.map_to_cell(raised)) else plane
