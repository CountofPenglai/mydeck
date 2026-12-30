extends RefCounted
class_name MovementContours

# Work entirely in map coordinates so camera changes never rebuild geometry.
# Vertex quantization joins floating-point hex corners without smoothing edges.
const VERTEX_PRECISION := 100.0


static func build_layers(map_data: BattleMapData, costs: Dictionary, distance_budget: int, origin: Vector2i) -> Array[Dictionary]:
	var layers: Array[Dictionary] = []
	if map_data == null or costs.is_empty():
		return layers
	var previous_cells: Array[Vector2i] = []
	for budget in range(maxi(0, distance_budget) + 1):
		var cells: Array[Vector2i] = []
		for cell in map_data.get_all_cells():
			if cell != origin and costs.has(cell) and int(costs[cell]) <= budget:
				cells.append(cell)
		if cells.is_empty():
			continue
		# Departure belongs to a real movement region, but cannot create one.
		if map_data.is_valid_cell(origin):
			cells.append(origin)
		if cells == previous_cells:
			continue
		previous_cells = cells
		var segments := boundary_segments(map_data, cells)
		var label_position := Vector2.ZERO
		var best_y := INF
		for segment in segments:
			for index in range(segment.size() - 1):
				var midpoint := (segment[index] + segment[index + 1]) * 0.5
				if midpoint.y < best_y:
					best_y = midpoint.y
					label_position = midpoint
		layers.append({"distance": budget, "segments": segments, "label_position": label_position, "cells": cells})
	return layers


static func boundary_segments(map_data: BattleMapData, cells: Array[Vector2i]) -> Array[PackedVector2Array]:
	var edges := {}
	for cell in cells:
		var polygon := map_data.get_cell_polygon(cell)
		# 仍按原始共享边消去内部线，外轮廓再接到真实高度。
		var top := BattleRelief.polygon(map_data, cell)
		for index in range(6):
			var a := polygon[index]
			var b := polygon[(index + 1) % 6]
			var a_key := _vertex_key(a)
			var b_key := _vertex_key(b)
			var reverse := [b_key, a_key]
			if edges.has(reverse):
				edges.erase(reverse)
			else:
				# 单侧被高台遮挡时第 2、3 顶点是同一格角的上下端。
				var start := index + int(top.size() == 7 and index >= 2)
				edges[[a_key, b_key]] = [top[start], top[(start + 1) % top.size()]]
	var outgoing := {}
	for key in edges:
		outgoing[key[0]] = key
	var result: Array[PackedVector2Array] = []
	while not outgoing.is_empty():
		var cursor: Vector2i = outgoing.keys()[0]
		var segment := PackedVector2Array()
		while outgoing.has(cursor):
			var key: Array = outgoing[cursor]
			var edge: Array = edges[key]
			outgoing.erase(cursor)
			if segment.is_empty() or not segment[-1].is_equal_approx(edge[0]):
				segment.append(edge[0])
			segment.append(edge[1])
			cursor = key[1]
		if not segment[-1].is_equal_approx(segment[0]):
			segment.append(segment[0])
		result.append(segment)
	return result


static func _vertex_key(point: Vector2) -> Vector2i:
	return Vector2i(roundi(point.x * VERTEX_PRECISION), roundi(point.y * VERTEX_PRECISION))
