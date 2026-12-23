extends RefCounted

## 在三维地形与战术覆盖层之间绘制海面和甲板。按实际地形重绘，沉没格不残留木纹。
const PLANKS := [Color("906042"), Color("855638"), Color("99694a"), Color("805238")]


static func draw(view: Control, c: BattleController) -> void:
	var map := c.map_data
	var r := map.hex_size
	for cell in map.get_all_cells():
		var center := map.cell_to_map(cell)
		var polygon := map.get_cell_polygon(cell)
		if AbyssScaleRules.is_deck(c, cell):
			_deck(view, center, polygon, r, cell)
		else:
			# 纹理随格位固定，不取战斗随机数。地图外保留背景，深渊可站立。
			view.draw_colored_polygon(polygon, Color("072633be"))
			var offset := Vector2((cell.y % 3 - 1) * 0.18, (cell.x % 3 - 1) * 0.22) * r
			var wave := center + offset
			view.draw_polyline(PackedVector2Array([
				wave + Vector2(-0.34, 0) * r, wave + Vector2(-0.14, -0.04) * r,
				wave + Vector2(0.08, 0.02) * r, wave + Vector2(0.34, -0.03) * r,
			]), Color("64b1ac55"), 1.25, true)


static func _deck(view: Control, center: Vector2, polygon: PackedVector2Array, r: float, cell: Vector2i) -> void:
	view.draw_colored_polygon(polygon, Color("422f28"))
	# 六边形上下肩部分段收窄，每段木板都留在本格内。
	for i in 8:
		var top := -1.0 + i * 0.25 + 0.022
		var bottom := top + 0.215
		var a := 0.84 * minf(1.0, (1.0 - absf(top)) * 2.0)
		var b := 0.84 * minf(1.0, (1.0 - absf(bottom)) * 2.0)
		var left := center + Vector2(-a, top) * r
		var right := center + Vector2(a, top) * r
		view.draw_colored_polygon(PackedVector2Array([
			left, right, center + Vector2(b, bottom) * r, center + Vector2(-b, bottom) * r
		]), PLANKS[(i + cell.x * 3 + cell.y) % PLANKS.size()])
		view.draw_line(left, right, Color("d4a97185"), 1.0, true)
		if i in [2, 5]:
			for side in [-1, 1]:
				view.draw_circle(center + Vector2(side * 0.69, top + 0.1) * r, r * 0.036, Color("443932"))
