extends Control
class_name AdventureHexTile

## 单个可点击的地图图格。只读公开的牌面数据，未翻面格不会按隐藏内容着色。
signal selected(room_id: String)
signal hovered(room_id: String)

const Terrain := preload("res://scripts/adventure/adventure_map_terrain.gd")
const LANDMARKS := preload("res://assets/art/adventure/hex_tiles/landmarks.svg")
const BASE_TEXTURE := preload("res://assets/art/adventure/hex_tiles/parchment_base.png")
const BORDER_TEXTURE := preload("res://assets/art/adventure/hex_tiles/brush_border.png")
const HEX_HEIGHT_RATIO := 0.92
const RADIUS := 40.0
const INK := Color("#241f1a")
const GOLD := Color("#ffcf68")
const LIGHT := Color("#fff2b5")

var room: AdventureRoomState
var presentation: Dictionary = {}
var symbol_texture: Texture2D
var _hovered := false
var _light := 0.0
var _light_tween: Tween
var _on_path := false


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void:
		if room != null:
			hovered.emit(room.room_id)
	)


func bind(value: AdventureRoomState) -> void:
	room = value
	name = "Hex_%s" % room.room_id if room != null else "Hex"


func refresh(value: Dictionary) -> void:
	if presentation.get("symbol_path") != value.symbol_path:
		symbol_texture = load(value.symbol_path) as Texture2D
	presentation = value
	queue_redraw()


func set_focus_state(is_selected: bool, is_hovered: bool, on_path: bool) -> void:
	if presentation.selected == is_selected and _hovered == is_hovered and _on_path == on_path:
		return
	presentation.selected = is_selected
	if _hovered != is_hovered:
		_hovered = is_hovered
		_fade_focus(1.0 if _hovered else 0.0)
	_on_path = on_path
	queue_redraw()


# 仅改变图案的亮度和大小；六边形的命中边界和路线响应始终保持不变。
func _fade_focus(target: float) -> void:
	if _light_tween:
		_light_tween.kill()
	var duration := FolioMotion.duration(0.11)
	if duration <= 0 or not is_inside_tree():
		_light = target
		return
	_light_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_light_tween.tween_method(_set_light, _light, target, duration)


func _set_light(value: float) -> void:
	_light = value
	queue_redraw()


func _has_point(local_point: Vector2) -> bool:
	var hex := BattleHexGrid.polygon(Vector2i.ZERO, size.y * HEX_HEIGHT_RATIO * 0.5, size * 0.5)
	return Geometry2D.is_point_in_polygon(local_point, hex)


func _gui_input(event: InputEvent) -> void:
	if room == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and _has_point(event.position):
		selected.emit(room.room_id)
		accept_event()


func _draw() -> void:
	if presentation.is_empty() or size.y <= 0.0:
		return
	var scale_factor := size.y * HEX_HEIGHT_RATIO / (RADIUS * 2.0)
	draw_set_transform(size * 0.5, 0, Vector2.ONE * scale_factor)
	var face := BattleHexGrid.polygon(Vector2i.ZERO, 38.0, Vector2.ZERO)
	var boss: bool = presentation.face_type == AdventureEnums.BackType.BOSS
	_draw_paper(face, _pigment(boss))
	if not presentation.current and not boss and presentation.region != Terrain.Region.LEGACY:
		var stamp := Rect2((int(presentation.region) - 1) * 160.0, 0, 160, 160)
		var mirror := (room.cell.x + room.cell.y) % 2 != 0
		var ink := 0.18 if presentation.region == Terrain.Region.WILDERNESS else 0.28
		draw_texture_rect_region(LANDMARKS, Rect2(-40, -40, -80 if mirror else 80, 80), stamp, Color(1, 1, 1, ink))
	var border_size := Vector2.ONE * 76.0 / HEX_HEIGHT_RATIO
	draw_texture_rect(BORDER_TEXTURE, Rect2(-border_size * 0.5, border_size), false, Color(0.12, 0.09, 0.07, 0.52))
	_draw_rim(boss)
	if presentation.current:
		_draw_seal()
	if symbol_texture != null:
		var extent := 38.0 + 4.0 * _light
		if boss:
			extent = 53.0
		elif presentation.current:
			extent = 40.0
		elif presentation.completed:
			extent = 35.0 + 4.0 * _light
		var offset := Vector2(-extent, -extent) * 0.5
		var shade := Color(0.87, 0.87, 0.8, 0.68) if presentation.completed and not presentation.current else Color.WHITE
		draw_texture_rect(symbol_texture, Rect2(offset + Vector2.DOWN * 1.4, Vector2.ONE * extent), false, Color(0.1, 0.05, 0.02, 0.38))
		draw_texture_rect(symbol_texture, Rect2(offset, Vector2.ONE * extent), false, shade)
	if not presentation.current:
		_draw_status()
	if not str(presentation.get("camp_badge", "")).is_empty():
		draw_circle(Vector2(16, 12), 11, Color("#392520"))
		draw_string(ThemeDB.fallback_font, Vector2(5, 17), presentation.camp_badge, HORIZONTAL_ALIGNMENT_CENTER, 22, 14, Color("#ffdf94"))


func _pigment(boss: bool) -> Color:
	var tint := Color("#d9c99a")
	if presentation.region == Terrain.Region.STRONGHOLD:
		tint = Color("#b5b8a9")
	elif presentation.region == Terrain.Region.WILDERNESS:
		tint = Color("#c4be8a")
	if boss:
		tint = Color("#ab3828")
	elif presentation.face_type == AdventureEnums.BackType.ELITE:
		tint = tint.lerp(Color("#dc8247"), 0.45)
	elif presentation.face_type == AdventureEnums.BackType.SHOP:
		tint = Color("#f5d379")
	if presentation.current:
		return Color("#883324")
	if presentation.visited:
		tint = Color("#91a49c")
	elif presentation.revealed:
		tint = tint.lerp(Color("#e4ffed"), 0.5)
	if _on_path or _light > 0:
		var amount := 0.28 if boss else 0.65
		tint = tint.lerp(Color("#fff2bd"), amount if _on_path else amount * _light)
	elif presentation.reachable and not presentation.visited:
		tint = tint.lerp(Color("#fff3c2"), 0.6)
	return tint


func _draw_paper(face: PackedVector2Array, pigment: Color) -> void:
	# 纸纹按地图坐标裁取，不使用随机序列。上沿留光，下沿压暗。
	var uv_center := Vector2(0.25, 0.25) + Vector2(room.cell.x % 4, room.cell.y % 4) / 6.0
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	for point in face:
		var light := 1.03 - point.y * 0.005 - point.x * 0.002
		colors.append(Color(pigment.r * light, pigment.g * light, pigment.b * light))
		uv.append(point / 160.0 + uv_center)
	draw_polygon(face, colors, uv, BASE_TEXTURE)
	var rim := Color(0.26, 0.12, 0.04, 0.17)
	for edge in 6:
		draw_polygon(PackedVector2Array([Vector2.ZERO, face[edge], face[(edge + 1) % 6]]),
			PackedColorArray([Color(rim, 0.0), rim, rim]))


func _draw_rim(boss: bool) -> void:
	_ring(38.6, INK, 1.9)
	_ring(36.8, Color(1, 0.92, 0.66, 0.42), 1.2)
	if boss:
		_ring(34.5, GOLD, 1.5)
	elif presentation.region == Terrain.Region.STRONGHOLD:
		_ring(33.0, Color("#66563e"), 1.0)
		for point in BattleHexGrid.polygon(Vector2i.ZERO, 32.0, Vector2.ZERO):
			draw_circle(point, 1.8, Color("#584536"), true, -1.0, true)
	if _hovered or presentation.selected and not presentation.current:
		_ring(36.5, Color("#613b19"), 6.0)
		_ring(36.5, LIGHT, 3.7)
	elif _on_path or presentation.current:
		_ring(36.5, GOLD, 3.5)
	elif presentation.reachable and not presentation.visited:
		_ring(35.6, Color("#153833"), 6.2)
		_ring(35.6, Color("#82e4cc"), 3.0)


func _ring(radius: float, color: Color, width: float) -> void:
	var points := BattleHexGrid.polygon(Vector2i.ZERO, radius, Vector2.ZERO)
	points.append(points[0])
	draw_polyline(points, color, width, true)


func _draw_seal() -> void:
	draw_circle(Vector2.ZERO, 28, INK, true, -1, true)
	draw_circle(Vector2.ZERO, 26.5, GOLD, true, -1, true)
	draw_circle(Vector2.ZERO, 23.5, Color("#a9602a"), true, -1, true)
	draw_circle(Vector2.ZERO, 22, Color("#ffe399"), true, -1, true)
	var tip := PackedVector2Array([Vector2(-9, -34), Vector2(0, -23), Vector2(9, -34)])
	draw_colored_polygon(tip, LIGHT)
	draw_polyline(tip, INK, 1.5, true)


func _draw_status() -> void:
	var mark := Vector2(0, 25)
	if presentation.completed:
		draw_circle(mark, 9, Color("#23433b"), true, -1, true)
		draw_polyline(PackedVector2Array([Vector2(-5, 24), Vector2(-1, 29), Vector2(6, 21)]), LIGHT, 2.6, true)
	elif presentation.scouted:
		var eye := PackedVector2Array([Vector2(-11, 25), Vector2(-4, 20), Vector2(4, 20),
			Vector2(11, 25), Vector2(4, 30), Vector2(-4, 30)])
		draw_colored_polygon(eye, Color("#153833"))
		draw_circle(mark, 3.0, Color("#94ffe0"), true, -1, true)
	elif presentation.revealed and not presentation.visited:
		draw_colored_polygon(PackedVector2Array([Vector2(0, 19), Vector2(6, 25), Vector2(0, 31), Vector2(-6, 25)]), INK)
		draw_circle(mark, 3.0, GOLD, true, -1, true)
