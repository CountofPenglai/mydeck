extends RefCounted
class_name BattleWarningZones

## 只汇总公开范围。按敌人查看时保留它的全部招式和后续段，按颜色查看时跨敌人合计。
signal changed
enum Filter { ALL, RED, BLUE }
const FIXED_LABEL := "红区"
const TRACKING_LABEL := "蓝区"
const RED := Color("ff725e")
const RED_FILLS := [Color("ec946418"), Color("ff986c30"), Color("ff69414e"), Color("f437296b"), Color("d01129a1")]
const BLUE_FILLS := [Color("84caff20"), Color("6ebfff40"), Color("439cff61"), Color("247cf18a"), Color("1254e3b4")]

## 同一招的多个落点合并为一行。烈火齐投等既有锁区又有追踪的招式分两行。
class Layer:
	var amounts: Dictionary[Vector2i, int] = {}
	var edges: Array[PackedVector2Array] = []
	var sources: Dictionary = {}

	func clear() -> void:
		amounts.clear()
		sources.clear()
		edges.clear()

	func add(area: Dictionary, total: Dictionary[Vector2i, int], repeated: Dictionary[Vector2i, bool]) -> void:
		var key: Object = area.get("declaration", area.owner)
		if not sources.has(key):
			var label := "%s · %s" % [area.owner.get_display_name(), area.label]
			if area.get("high_risk", false):
				label += "（命中时）"
			elif area.get("wing_impact", false):
				label += "（坠击触发时）"
			elif area.get("conditional", false):
				label += "（触发时）"
			sources[key] = {"label": label, "values_by_cell": {}}
		var part: Dictionary = sources[key].values_by_cell
		var counts: Dictionary = area.get("counts", {})
		for cell: Vector2i in area.amounts:
			var value: int = area.amounts[cell]
			if int(counts.get(cell, 0)) > 1 or (value > 0 and int(part.get(cell, 0)) > 0):
				repeated[cell] = true
			part[cell] = int(part.get(cell, 0)) + value
			amounts[cell] = amounts.get(cell, 0) + value
			total[cell] = total.get(cell, 0) + value

	func outline(map: BattleMapData) -> void:
		if not amounts.is_empty():
			edges = MovementContours.boundary_segments(map, amounts.keys())

	func describe(cell: Vector2i, title: String, lines: PackedStringArray) -> void:
		if not amounts.has(cell):
			return
		for source: Dictionary in sources.values():
			var value: int = source.values_by_cell.get(cell, -1)
			if value >= 0:
				var suffix := "  %d" % value if value > 0 else "  ·  无直接伤害"
				lines.append("%s  %s%s" % [title, source.label, suffix])


# 与预警同次失效，重绘与切换红蓝区都不重新计算武器和分摊。
var intent_damage: Dictionary = {}
var mode := Filter.ALL
var selected_owner: BattleUnitState
var fixed := Layer.new()
var tracking := Layer.new()
var shown: Array[Dictionary] = []
var total: Dictionary[Vector2i, int] = {}
var _all: Array[Dictionary] = []
var _paused: Array[BattleUnitState] = []
var _map: BattleMapData
var _repeated: Dictionary[Vector2i, bool] = {}


func refresh(c: BattleController) -> void:
	intent_damage.clear()
	_all.clear()
	_paused.clear()
	_map = c.map_data
	if c.phase == BattleController.Phase.BATTLE:
		for area in EnemyIntentPresentation.area_warnings(c):
			# 单体点名有独立的锁标，不能当作一格的范围攻击。
			if area.get("marker_only", false) or area.cells.is_empty():
				continue
			area.amounts = BattleWarningDamage.amounts(c, area, intent_damage)
			_all.append(area)
		if selected_owner != null and (not selected_owner.is_alive() or not selected_owner.is_deployed or selected_owner.is_stealthed()):
			selected_owner = null
	else:
		mode = Filter.ALL
		selected_owner = null
	_rebuild()
	changed.emit()


func has_areas() -> bool:
	return not _all.is_empty()


func select(category: Filter, owner: BattleUnitState = null) -> void:
	if mode == category and selected_owner == owner:
		return
	mode = category
	selected_owner = owner
	_rebuild()
	changed.emit()


## 动画期间暂时收起施术者自己的预警，按住观察时恢复。拖动镜头不重新计算伤害。
func sync_animation(player: BattleEffectPlayer, observing: bool) -> void:
	var paused: Array[BattleUnitState] = []
	if player != null and not observing:
		for area in _all:
			if player.performing(area.owner) and not paused.has(area.owner):
				paused.append(area.owner)
	if _paused != paused:
		_paused = paused
		_rebuild()


func _rebuild() -> void:
	shown.clear()
	total.clear()
	fixed.clear()
	tracking.clear()
	_repeated.clear()
	for area in _all:
		if _paused.has(area.owner) or (selected_owner != null and area.owner != selected_owner):
			continue
		var follows: bool = area.get("tracking", false)
		if (mode == Filter.RED and follows) or (mode == Filter.BLUE and not follows):
			continue
		shown.append(area)
		var layer := tracking if follows else fixed
		layer.add(area, total, _repeated)
	fixed.outline(_map)
	tracking.outline(_map)


func tooltip(cell: Vector2i) -> String:
	if not total.has(cell):
		return ""
	var lines := PackedStringArray()
	if total[cell] > 0:
		lines.append("预计伤害  %d  ·  减免前" % total[cell])
	fixed.describe(cell, FIXED_LABEL, lines)
	tracking.describe(cell, TRACKING_LABEL, lines)
	return "\n".join(lines)


func fill(cell: Vector2i) -> Color:
	var tier := BattleStrikeFeedback.damage_tier(total[cell])
	return RED_FILLS[tier] if fixed.amounts.has(cell) else BLUE_FILLS[tier]


## 观察时在空地直接读数。平时只保留同一招重复命中的提示，不遮人物和名牌。
func draw_amounts(view: BattleMapView, font: Font, layout: BattleTokenLabels) -> void:
	if not view.observing and _repeated.is_empty():
		return
	var safe := view._get_label_safe_rect().grow(-10)
	var font_size := clampi(roundi(_map.hex_size * view.view_zoom * 0.42), 11, 16)
	for cell in total:
		if total[cell] <= 0 or (not view.observing and not _repeated.has(cell)):
			continue
		var center := view.map_to_screen(_map.cell_to_map(cell)).round()
		var box := Rect2(center - Vector2(11, 9), Vector2(22, 18))
		if not safe.has_point(center) or layout.occupied.any(func(rect: Rect2): return box.intersects(rect)):
			continue
		var p := center + Vector2(-16, font_size * 0.36)
		view.draw_string_outline(font, p, str(total[cell]), HORIZONTAL_ALIGNMENT_CENTER, 32, font_size, 4, Color("401a1a") if fixed.amounts.has(cell) else Color("071d41"))
		view.draw_string(font, p, str(total[cell]), HORIZONTAL_ALIGNMENT_CENTER, 32, font_size, Color("ffe4c9") if fixed.amounts.has(cell) else Color("d4efff"))


func draw_ground(view: BattleMapView) -> void:
	# 交叠格按合计伤害只铺一次底色，用格子下沿的一小段蓝线标出追踪伤害。
	for cell in total:
		var polygon := BattleRelief.polygon(_map, cell)
		view.draw_colored_polygon(polygon, fill(cell))
		if fixed.amounts.has(cell) and tracking.amounts.has(cell):
			var center := BattleRelief.center(_map, cell)
			var bottom := minf(polygon[2].y, polygon[3].y) if polygon.size() == 7 else polygon[2].y
			var tip := center.lerp(Vector2(center.x, bottom), 0.79)
			var left := tip + Vector2(-0.277, -0.16) * _map.hex_size
			var right := tip + Vector2(0.277, -0.16) * _map.hex_size
			var mark := PackedVector2Array([left, tip, right])
			view.draw_polyline(mark, BattleMapMarks.INK, 4.0 / view.view_zoom, true)
			view.draw_polyline(mark, BattleMapMarks.TRACKING, 2.3 / view.view_zoom, true)
	for edge in fixed.edges:
		view.draw_polyline(edge, RED, 2.6 / view.view_zoom, true)
	for edge in tracking.edges:
		for i in range(1, edge.size()):
			view.draw_dashed_line(edge[i - 1], edge[i], BattleMapMarks.TRACKING, 2.5 / view.view_zoom, 6.0 / view.view_zoom)
	var centers := {}
	for area in shown:
		var follows: bool = area.get("tracking", false)
		if not follows:
			if area.cells.has(area.center) and not centers.has(area.center):
				centers[area.center] = true
				var center := BattleRelief.center(_map, area.center)
				if area.get("direct_hit", false):
					var ring := BattleRelief.polygon(_map, area.center)
					ring.append(ring[0])
					view.draw_polyline(ring, RED, 2.5 / view.view_zoom, true)
				view.draw_line(center - Vector2(10, 0), center + Vector2(10, 0), RED, 2.0)
				view.draw_line(center - Vector2(0, 10), center + Vector2(0, 10), RED, 2.0)
			continue
		# 擒杀的抓取候选格没有额外的冲锋伤害，地面只画断环。
		if area.has("grab"):
			for cell in area.grab:
				var point := BattleRelief.center(_map, cell)
				for side in 4:
					var start := side * TAU / 4.0
					view.draw_arc(point, _map.hex_size * 0.44, start + 0.17, start + 1.4, 8,
						Color(BattleMapMarks.TRACKING, 0.84), 1.8 / view.view_zoom, true)
		var color := Color("ed8e36") if area.get("conditional", false) else BattleMapMarks.TRACKING
		var arrows: Dictionary = area.get("arrows", {})
		for origin in arrows:
			var from := BattleRelief.center(_map, origin)
			var to := BattleRelief.center(_map, arrows[origin])
			view.draw_line(from, to, color, 3.0)
			for side in [-1, 1]:
				view.draw_line(to, to + (from - to).normalized().rotated(side * 0.5) * 12.0, color, 3.0)
