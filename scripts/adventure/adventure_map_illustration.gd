extends RefCounted

## 地图衬画。整个图廓和地砖采用同一种六边形投影，插画画在地砖下方，不参与命中。
const Terrain := preload("res://scripts/adventure/adventure_map_terrain.gd")
const RIVER := preload("res://assets/art/adventure/hex_tiles/river.svg")
const STRONGHOLD := preload("res://assets/art/adventure/hex_tiles/stronghold.svg")
const RADIUS := 40.0


static func paint(canvas: Control, floor: AdventureFloorState, origin: Vector2, radius: float) -> void:
	canvas.draw_set_transform(origin, 0, Vector2.ONE * radius / RADIUS)
	if not Terrain.is_legacy(floor):
		if floor.floor_index == 0:
			canvas.draw_texture_rect(RIVER, Rect2(-46, 108, 440, 360), false)
			_draw_compass(canvas, Vector2(680, 10))
		elif floor.floor_index == 1:
			canvas.draw_texture_rect(STRONGHOLD, Rect2(449, -46, 320, 280), false)
	# 逐层铺开海岸线、地基和古铜边，无格处保留背景。
	var coastline := Color("#395e60") if floor.floor_index == 0 else Color("#544e42")
	_fill(canvas, floor, 53.5, Color(0.04, 0.07, 0.08, 0.32), Vector2(0, 3))
	_fill(canvas, floor, 49.0, coastline)
	_fill(canvas, floor, 47.5, Color("#172426"))
	_fill(canvas, floor, 45.0, Color("#96663e"))
	_fill(canvas, floor, 43.2, Color("#eac786"))
	_fill(canvas, floor, 41.6, Color("#302923"))


static func _fill(canvas: Control, floor: AdventureFloorState, radius: float, color: Color, offset := Vector2.ZERO) -> void:
	for room in floor.rooms:
		if room == null:
			continue
		var center := BattleHexGrid.cell_to_map(room.cell, RADIUS, offset)
		var points := BattleHexGrid.polygon(Vector2i.ZERO, radius, center)
		canvas.draw_colored_polygon(points, color)
		if color.a == 1.0:
			points.append(points[0])
			canvas.draw_polyline(points, color, 0.9, true)


static func _draw_compass(canvas: Control, center: Vector2) -> void:
	var brass := Color("#c19b60")
	var ink := Color("#1d2c30")
	for ring in [46.0, 42.5, 30.0, 24.0]:
		canvas.draw_arc(center, ring, 0, TAU, 80, Color("#ae8954b0"), 1.0, true)
	for index in 32:
		var axis := Vector2.UP.rotated(TAU * float(index) / 32.0)
		canvas.draw_line(center + axis * 40, center + axis * (34 if index % 2 else 32), brass, 1.1, true)
	for index in 8:
		var axis := Vector2.UP.rotated(TAU * float(index) / 8.0)
		var perpendicular := axis.orthogonal()
		var tip := center + axis * (54 if index % 2 == 0 else 30)
		var base := center + axis * 8
		var left := base + perpendicular * 5
		var right := base - perpendicular * 5
		canvas.draw_colored_polygon(PackedVector2Array([left, tip, center]), brass)
		canvas.draw_colored_polygon(PackedVector2Array([center, tip, right]), ink)
		canvas.draw_polyline(PackedVector2Array([left, tip, right]), brass, 1, true)
	canvas.draw_circle(center, 7, brass, true, -1, true)
	canvas.draw_circle(center, 5, ink, true, -1, true)
	canvas.draw_circle(center, 2, brass, true, -1, true)
