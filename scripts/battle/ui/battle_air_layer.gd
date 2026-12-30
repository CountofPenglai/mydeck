extends SubViewport

## 每格仅一像素，RGB 分别标记风、蒸汽、沙暴。整片云共享流场和透明度上限。
## 地图只在起雾和散尽时增删一条绘制命令，平移、缩放和雾的流动都不重建遮罩。
signal visibility_changed

const E := BattleSurfaceState.Element
const WIND := 1 << (E.AIR - 1)
const HAZE := preload("res://scripts/battle/ui/battle_air.gdshader")
const LIFT := 0.94
const MARGIN := 2.0
const PITCH := Vector2(BattleHexGrid.SQRT_THREE, 1.5)

var bounds := Rect2()
var _extent: Vector2
var _mask: Image
var _field: ImageTexture
var _ink := ShaderMaterial.new()
var _sheet := ColorRect.new()
var _dirty := false
var _visible := false


func _init() -> void:
	size = Vector2i(2, 2)
	disable_3d = true
	gui_disable_input = true
	transparent_bg = true
	render_target_update_mode = UPDATE_DISABLED
	_ink.shader = HAZE
	_ink.set_shader_parameter("brush", preload("res://assets/art/environment_3d/brush.webp"))
	_sheet.material = _ink
	add_child(_sheet)


func reset(map: BattleMapData) -> void:
	_dirty = false
	_set_visible(false)
	if map == null:
		return
	_mask = Image.create_empty(map.grid_columns, map.grid_rows, false, Image.FORMAT_RGBA8)
	_field = null
	_extent = _span(_mask.get_size())
	bounds = Rect2(map.grid_origin - Vector2(MARGIN, MARGIN + LIFT) * map.hex_size, _extent * map.hex_size)
	_ink.set_shader_parameter("extent", _extent)
	_ink.set_shader_parameter("margin", MARGIN)


func _span(cells: Vector2i) -> Vector2:
	# 以格子半径为单位，奇数行多留半格，四周留出柔边飘动的空间。
	return (Vector2(cells) - Vector2(0.5, 1.0)) * PITCH + Vector2.ONE * MARGIN * 2.0


func set_cell(cell: Vector2i, air: int, mask: int) -> void:
	# 遮罩按 RGB 读取。Color.TRANSPARENT 的 RGB 是白色，清除时必须把三路都归零。
	var color := Color(0, 0, 0, 0)
	if air == E.STEAM:
		color = Color.GREEN
	elif air == E.SANDSTORM:
		color = Color.BLUE
	elif mask & WIND:
		color = Color.RED
	if _mask.get_pixelv(cell) == color:
		return
	_mask.set_pixelv(cell, color)
	_dirty = true


func flush() -> void:
	if not _dirty:
		return
	_dirty = false
	var area := _mask.get_used_rect()
	_set_visible(area.has_area())
	if not _visible:
		return
	if _field == null:
		# 首次起雾才分配画布。限制极大地图的渲染尺寸，缩放镜头无需重新分配。
		size = Vector2i((_extent * minf(38.0, 1152.0 / maxf(_extent.x, _extent.y))).ceil())
		_field = ImageTexture.create_from_image(_mask)
		_ink.set_shader_parameter("coverage", _field)
	else:
		_field.update(_mask)
	# 只在有雾的区域计算卷云。坐标固定在整张地图，范围变化时云纹不会跳动。
	var pixels := Vector2(size) / _extent
	_sheet.position = Vector2(area.position) * PITCH * pixels
	_sheet.size = _span(area.size) * pixels
	sync_motion()


func _set_visible(value: bool) -> void:
	if not value:
		render_target_update_mode = UPDATE_DISABLED
	if value != _visible:
		_visible = value
		visibility_changed.emit()


func sync_motion() -> void:
	if not _visible:
		return
	var still := FolioMotion.speed == 2
	_ink.set_shader_parameter("motion", 0.0 if still else 1.0)
	render_target_update_mode = UPDATE_ONCE if still else UPDATE_WHEN_VISIBLE


func draw_over(view: CanvasItem, projection: Transform2D, observing: bool) -> void:
	if _visible:
		var tint := Color(1, 1, 1, 0.52 if observing else 1.0)
		view.draw_texture_rect(get_texture(), projection * bounds, false, tint)
