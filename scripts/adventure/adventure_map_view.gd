extends Control
class_name AdventureMapView

## 地图只展示存档中的格子和行军服务返回的路线，点击仅提交选择。
signal room_selected(room_id: String)
signal room_hovered(room_id: String)

const TILE_SCENE := preload("res://scenes/adventure/adventure_hex_tile.tscn")
const Illustration := preload("res://scripts/adventure/adventure_map_illustration.gd")

var floor_state: AdventureFloorState
var selected_room_id := ""
var room_nodes: Dictionary = {}
var preview_path: Array[String] = []
var _hovered_room_id := ""
var _radius := 0.0
var _origin := Vector2.ZERO
var _route := Node2D.new()


func _init() -> void:
	_route.name = "Route"
	_route.draw.connect(_draw_route)
	add_child(_route)


func _ready() -> void:
	resized.connect(_layout_rooms)
	mouse_filter = Control.MOUSE_FILTER_PASS


func set_floor_state(value: AdventureFloorState) -> void:
	floor_state = value
	_hovered_room_id = ""
	if floor_state == null:
		_clear_stale_nodes({})
		selected_room_id = ""
		_refresh_preview()
		queue_redraw()
		return
	if selected_room_id.is_empty() or floor_state.get_room(selected_room_id) == null:
		selected_room_id = floor_state.current_room_id
	_sync_room_nodes()


func set_selected_room(room_id: String) -> void:
	if selected_room_id != room_id:
		selected_room_id = room_id
		_refresh_preview()


func _sync_room_nodes() -> void:
	var active := {}
	for room in floor_state.rooms:
		if room == null:
			continue
		active[room.room_id] = true
		var tile := room_nodes.get(room.room_id) as AdventureHexTile
		if tile == null:
			tile = TILE_SCENE.instantiate() as AdventureHexTile
			tile.custom_minimum_size = Vector2.ZERO
			tile.selected.connect(_on_tile_selected)
			tile.hovered.connect(_on_tile_hovered)
			tile.mouse_exited.connect(_on_tile_exited.bind(room.room_id))
			add_child(tile)
			room_nodes[room.room_id] = tile
		tile.bind(room)
		tile.refresh(AdventureMapPresentation.for_room(floor_state, room, selected_room_id))
	_clear_stale_nodes(active)
	# 箭头仅盖在地图格之上，保持与地图同层，避免穿过后打开的对话框。
	move_child(_route, -1)
	_layout_rooms()
	_refresh_preview()


func _clear_stale_nodes(active: Dictionary) -> void:
	for room_id in room_nodes.keys():
		if active.has(room_id):
			continue
		var node := room_nodes[room_id] as Node
		if node != null:
			remove_child(node)
			node.queue_free()
		room_nodes.erase(room_id)


func _layout_rooms() -> void:
	if floor_state == null or room_nodes.is_empty():
		return
	# 以实际有格子的边界居中。奇数行右移半格，使用与相邻判定相同的投影。
	var bounds := Rect2()
	var first := true
	for tile: AdventureHexTile in room_nodes.values():
		var center := BattleHexGrid.cell_to_map(tile.room.cell, 1.0, Vector2.ZERO)
		bounds = Rect2(center, Vector2.ZERO) if first else bounds.expand(center)
		first = false
	bounds = bounds.grow(1.42)
	_radius = minf(size.x / bounds.size.x, size.y / bounds.size.y)
	_origin = size * 0.5 - bounds.get_center() * _radius
	for tile: AdventureHexTile in room_nodes.values():
		tile.size = Vector2.ONE * (_radius * 2.0 / AdventureHexTile.HEX_HEIGHT_RATIO)
		tile.position = BattleHexGrid.cell_to_map(tile.room.cell, _radius, _origin) - tile.size * 0.5
	queue_redraw()
	_route.queue_redraw()


func _refresh_preview() -> void:
	preview_path.clear()
	var focus_id := _hovered_room_id if not _hovered_room_id.is_empty() else selected_room_id
	var target := room_nodes.get(focus_id) as AdventureHexTile
	if target != null:
		preview_path.assign(target.presentation.path)
	for tile: AdventureHexTile in room_nodes.values():
		var id := tile.room.room_id
		tile.set_focus_state(id == selected_room_id, id == _hovered_room_id, preview_path.has(id))
	_route.queue_redraw()


func _on_tile_hovered(room_id: String) -> void:
	_hovered_room_id = room_id
	_refresh_preview()
	room_hovered.emit(room_id)


func _on_tile_exited(room_id: String) -> void:
	if room_id == _hovered_room_id:
		_hovered_room_id = ""
		_refresh_preview()
		room_hovered.emit("")


func _on_tile_selected(room_id: String) -> void:
	FolioMotion.cue(&"click")
	set_selected_room(room_id)
	room_selected.emit(room_id)


func _draw() -> void:
	if floor_state != null and _radius > 0 and not room_nodes.is_empty():
		Illustration.paint(self, floor_state, _origin, _radius)


func _draw_route() -> void:
	if preview_path.is_empty() or _radius <= 0:
		return
	# 箭头跨过每个实际共边，两端留空，使事件符号始终可辨认。
	var arrow := PackedVector2Array([Vector2(-10, -2.5), Vector2(1, -2.5), Vector2(-1, -7),
		Vector2(11, 0), Vector2(-1, 7), Vector2(1, 2.5), Vector2(-10, 2.5), Vector2(-8, 0)])
	var outline := arrow.duplicate()
	outline.append(arrow[0])
	var from := (room_nodes[floor_state.current_room_id] as AdventureHexTile).get_rect().get_center()
	for id in preview_path:
		var to := (room_nodes[id] as AdventureHexTile).get_rect().get_center()
		_route.draw_set_transform((from + to) * 0.5, (to - from).angle(), Vector2.ONE * _radius / 40.0)
		_route.draw_polyline(outline, Color("#382616"), 4.0, true)
		_route.draw_colored_polygon(arrow, Color("#ff9d28"))
		_route.draw_polyline(outline, Color("#fff3ac"), 1.0, true)
		from = to
