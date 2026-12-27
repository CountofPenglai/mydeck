extends Control

## Read-only. The host label keeps its plain-text alternative and target bounds.
signal mana_requested

const INK := Color("f2e1bf")
const PALE := Color("f6e5b9")
const BRASS := Color("c69950")
const COPPER := Color("ffc364")
const VERDIGRIS := Color("8de1cb")
const SLATE := Color("2b393e")
const DIM := Color("577172")
const AMBER := Color("f1aa44")

var _unit: BattleUnitState
var _signature: Array = []
var _flash := 0.0
var _pulse: Tween
var _hint := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func display(unit: BattleUnitState, label: Label) -> void:
	var mark: Array = []
	var extra := ""
	if unit != null and unit.faction == BattleUnitState.Faction.PLAYER:
		if unit.get_character_class() == CardEnums.CardClass.WARRIOR:
			mark = [WarriorStanceService.has_stance(unit)]
			extra = "架势不会叠加。终势行动结算完毕后收势。"
		elif unit.is_ranger():
			mark = [unit.ranger_state.combo_points, unit.is_stealthed()]
			extra = "连击跨回合保留。每满十点获得猎杀时刻。"
		elif unit.is_druid():
			mark = [unit.druid_transformed, unit.get_unspent_persistent_mana(), unit.druid_state.temporary]
			extra = "先用临时法力。点击查看法力区和各张牌的余量。"
	visible = not mark.is_empty()
	label.self_modulate.a = 0.0 if visible else 1.0
	label.max_lines_visible = 1 if visible else 2
	label.custom_minimum_size.y = 49 if visible else 0
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if visible and unit.is_druid() else CURSOR_ARROW
	tooltip_text = label.tooltip_text + "\n" + extra
	if unit != _unit or mark != _signature:
		if _pulse:
			_pulse.kill()
		_flash = 0
		_hint = ""
		if unit == _unit and visible and not _signature.is_empty():
			if FolioMotion.speed != 2:
				_pulse = create_tween()
				_pulse.tween_method(_shine, 1.0, 0.0, FolioMotion.duration(0.32))
		_unit = unit
		_signature = mark
	queue_redraw()


func preview(card: CardData, context: Dictionary = {}) -> void:
	_hint = ""
	if _unit != null and card != null and _unit.hand.has(card):
		if _unit.is_druid():
			var cost := _unit.get_card_resonance_cost(card, context)
			if cost > 0:
				var plan := _unit.druid_state.payment(cost, context.get("burn_card"))
				if plan.is_empty():
					_hint = "共鸣 %d · 法力不足" % cost
				else:
					_hint = "共鸣  临时 %d + 常驻 %d" % [plan.temporary, cost - int(plan.temporary)]
		elif _unit.get_character_class() == CardEnums.CardClass.WARRIOR and card.effect != null:
			if card.effect.has_finisher(context):
				_hint = "可发动终势" if WarriorStanceService.has_stance(_unit) else "终势需要架势"
	queue_redraw()


func _shine(strength: float) -> void:
	_flash = strength
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if _unit != null and _unit.is_druid():
			accept_event()
			mana_requested.emit()


func _draw() -> void:
	if _unit == null or _signature.is_empty():
		return
	var p := Vector2(25, size.y * 0.5)
	draw_circle(p, 22, Color("101c20"), true, -1, true)
	draw_arc(p, 20, 0, TAU, 64, BRASS, 1.5, true)
	if _unit.is_druid():
		_druid(p)
	elif _unit.is_ranger():
		_ranger(p)
	else:
		_warrior(p)
	if _flash > 0:
		draw_circle(p, 21, Color(AMBER, _flash * 0.33), true, -1, true)
		draw_arc(p, 24 - 2 * _flash, 0, TAU, 40, Color(COPPER, _flash), 2.0, true)


func _text(pos: Vector2, value: String, font_size := 14, color := INK, width := -1.0) -> void:
	draw_string(get_theme_default_font(), pos, value, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, color)


func _warrior(p: Vector2) -> void:
	var ready := WarriorStanceService.has_stance(_unit)
	var metal := AMBER if ready else Color("b4ac98")
	var shield := PackedVector2Array([Vector2(-13,-8), Vector2(0,-12), Vector2(13,-8),
		Vector2(10,6), Vector2(0,15), Vector2(-10,6)])
	for i in shield.size():
		shield[i] += p
	draw_colored_polygon(shield, Color("803222") if ready else SLATE)
	shield.append(shield[0])
	draw_polyline(shield, metal, 1.6, true)
	draw_line(p + Vector2(0, -11), p + Vector2(0, 14), metal, 1.4, true)
	var edge := Vector2.UP if ready else Vector2(0.73, -0.68)
	var side := edge.orthogonal()
	draw_colored_polygon([p + edge * 18, p + edge * 11 + side * 2.5, p - edge * 7 + side * 2.5,
		p - edge * 7 - side * 2.5, p + edge * 11 - side * 2.5], PALE)
	draw_line(p - edge * 6 - side * 7, p - edge * 6 + side * 7, metal, 2.6, true)
	draw_line(p - edge * 7, p - edge * 15, metal, 2.6, true)
	_text(Vector2(55, 20), "架势中" if ready else "无架势", 17, COPPER if ready else INK)
	var color := COPPER if ready else DIM
	draw_line(Vector2(116, 14), Vector2(size.x - 6, 14), color)
	for x in [115, size.x - 6]:
		var c := Vector2(x, 14)
		draw_colored_polygon([c+Vector2.UP*4, c+Vector2.RIGHT*4, c+Vector2.DOWN*4, c+Vector2.LEFT*4], color)
	var caption := "终势就绪" if ready else "可用架势牌起势"
	_text(Vector2(55, 40), caption if _hint.is_empty() else _hint, 14, INK, size.x - 56)


func _ranger(p: Vector2) -> void:
	var points := _unit.ranger_state.combo_points
	for i in 10:
		var a := PI * 0.5 + TAU * i / 10
		var color := AMBER if i < points else Color("596467")
		draw_arc(p, 17, a + 0.07, a + TAU / 10 - 0.07, 7, color, 4.6, true)
	_text(p + Vector2(-6, 7), str(points), 19, PALE)
	_text(Vector2(54, 18), "连击", 14)
	var span := (size.x - 153) / 10.0
	for i in 10:
		var x := 87 + i * span
		var c := COPPER if i < points else Color("263d40")
		draw_rect(Rect2(x, 6, span - 1.5, 14), BRASS if i < points else DIM)
		draw_rect(Rect2(x + 1, 7, span - 3.5, 12), c)
		if i < points:
			draw_line(Vector2(x + 1, 8), Vector2(x + span - 3, 8), AMBER)
	_text(Vector2(size.x - 59, 18), "潜行" if _unit.is_stealthed() else "显形", 14, VERDIGRIS)
	_text(Vector2(54, 40), "元素  " + _unit.ranger_state.get_summary(), 13, INK, size.x - 54)


func _druid(p: Vector2) -> void:
	var pool := _unit.get_mana_capacity()
	var stored := _unit.get_unspent_persistent_mana()
	var temp := _unit.druid_state.temporary
	for i in 8:
		var leaf := Vector2.RIGHT.rotated(i * PI / 4)
		var side := leaf.orthogonal()
		draw_colored_polygon([p+leaf*21, p+leaf*15+side*3.5, p+leaf*11, p+leaf*15-side*3.5],
			Color("98ceab") if i % 2 == 0 else AMBER)
	draw_circle(p, 12, Color("155149"), true, -1, true)
	var number := str(_unit.get_available_mana())
	_text(p + Vector2(-5 if number.length() == 1 else -10, 6), number, 16, PALE)
	_text(Vector2(54, 18), "兽形" if _unit.druid_transformed else "人形", 15, COPPER if _unit.druid_transformed else VERDIGRIS)
	_text(Vector2(94, 18), "法力 %d/%d" % [stored, pool], 14)
	_text(Vector2(size.x - 58, 18), "临时 %d" % temp, 13, COPPER)
	if not _hint.is_empty():
		_text(Vector2(54, 40), _hint, 13, INK, size.x - 54)
		return
	var edge := size.x - 48
	draw_line(Vector2(53, 35), Vector2(edge, 35), VERDIGRIS, 1.6)
	var leaves := mini(pool, 10)
	var full_leaves := ceili(float(stored) * leaves / pool) if pool > 0 else 0
	for i in leaves:
		var pt := Vector2(61 + (edge - 64) * i / leaves, 35)
		var branch := Vector2(8, -8 if i % 2 == 0 else 8)
		var half_width := branch.orthogonal().normalized() * 3.5
		draw_colored_polygon([pt, pt + branch * 0.5 + half_width, pt + branch,
			pt + branch * 0.5 - half_width], VERDIGRIS if i < full_leaves else DIM)
	if pool == 0:
		_text(Vector2(56, 32), "未蓄积", 11, INK)
	_text(Vector2(edge + 4, 40), "查看", 13, VERDIGRIS)
	if get_rect().has_point(get_parent().get_local_mouse_position()):
		draw_line(Vector2(edge+4, 43), Vector2(edge+31, 43), VERDIGRIS)
