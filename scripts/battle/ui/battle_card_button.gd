extends Button
class_name BattleCardButton

# 按钮始终留在卡槽里。只有纸面离开滚动区，抬高、让位和飞行都不改变鼠标命中。
signal preview_requested
signal preview_ended

const FACE := preload("res://scripts/battle/ui/card_face.gd")
const EXTENT := Vector2(84, 112)
const LIFT_SCALE := 1.5
const LIFT_OFFSET := Vector2(0, -47)
var face := FACE.new(true)
var paper := Panel.new()
var selected := false
var playing := false
var held := false
var lifted := false
var _shift := 0.0
var _motion: Tween
var _turn: Tween
var _old_face: BattleCardFace
var _last_slot := Vector2.INF
var _last_origin := Vector2.INF
var _shadow := StyleBoxFlat.new()


func _init() -> void:
	custom_minimum_size = EXTENT
	size = EXTENT
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_shadow.draw_center = false
	_shadow.shadow_color = Color(0.03, 0.04, 0.04, 0.56)
	_shadow.shadow_offset = Vector2(1, 3)
	_shadow.shadow_size = 4
	_shadow.set_corner_radius_all(4)
	paper.name = "Paper"
	paper.add_theme_stylebox_override("panel", _shadow)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(paper)
	face.name = "CardFace"
	paper.add_child(face)
	resized.connect(_fit_paper)
	_fit_paper()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		if event.pressed:
			inspect()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		accept_event()
		inspect()


func inspect() -> void:
	pass


func _has_point(point: Vector2) -> bool:
	# 两张牌之间的细缝由两侧均分，慢速横移时也不会反复关闭详情。
	var row := get_parent() as HBoxContainer
	var pad := maxf(row.get_theme_constant("separation") * 0.5, 0) if row != null else 0.0
	return Rect2(Vector2.ZERO, size).grow_individual(pad, 0, pad, 0).has_point(point)


func _fit_paper() -> void:
	paper.size = size
	paper.pivot_offset = size * 0.5
	face.set_face_size(size, true)
	face.pivot_offset = size * 0.5


func set_lift(value: bool, shift := 0.0) -> void:
	if lifted == value and is_equal_approx(_shift, shift):
		return
	lifted = value
	queue_redraw()
	_shift = shift
	if held or playing:
		return
	_settle(0.12)


func set_selected(value: bool) -> void:
	if selected != value:
		selected = value
		if not held and not playing:
			_settle(0.12)


func align_to_slot() -> void:
	if not held and not playing and (paper.top_level or selected or lifted):
		_settle(0.1)


func place_after_layout(origin: Vector2, delay: float, in_view: bool) -> void:
	var previous := _last_slot
	var origin_changed := _last_origin != global_position
	_last_slot = position
	_last_origin = global_position
	if held or playing:
		return
	if not in_view:
		_stop_motion()
		_ground()
		return
	if previous == position:
		if origin_changed:
			align_to_slot()
		return
	if previous == Vector2.INF:
		_float(11)
		paper.position = origin - size * 0.5
		paper.scale = Vector2.ONE * 0.46
		paper.modulate.a = 0
		_settle(0.22, delay)
	else:
		if not paper.top_level:
			paper.position += previous - position
		_settle(0.15)


func follow(point: Vector2, zoom: float) -> void:
	if not held:
		held = true
		queue_redraw()
	_stop_motion()
	_float(42)
	paper.scale = Vector2.ONE * zoom
	paper.position = point - size * 0.5
	paper.rotation = -0.035
	paper.modulate.a = 0.94


func release_paper() -> void:
	held = false
	queue_redraw()
	if not playing:
		_settle(0.16)


func mark_played() -> void:
	playing = true
	held = false
	queue_redraw()
	_glide(global_position + Vector2(0, -67), 0.88, 0.14, 0, 24)


func finish_play() -> void:
	playing = false
	queue_redraw()
	_settle(0.16)


# 已有的结算决定牌去了哪个区域。飞行结束只释放图像，不向控制器发送任何事件。
func depart(layer: Control, destination: Vector2, consumed: bool) -> void:
	if FolioMotion.speed == 2:
		return
	_stop_motion()
	_float(23)
	_clear_old_face()
	paper.reparent(layer, false)
	var flight := paper.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD)
	flight.set_ease(Tween.EASE_IN)
	var duration := FolioMotion.duration(0.21 if consumed else 0.19)
	flight.tween_property(paper, "position", destination - size * 0.5, duration)
	flight.tween_property(paper, "scale", Vector2.ONE * (0.66 if consumed else 0.28), duration)
	flight.tween_property(paper, "rotation", -0.13 if consumed else 0.11, duration)
	var tint := Color(1.45, 0.62, 0.25, 0) if consumed else Color(1, 1, 1, 0)
	flight.tween_property(paper, "modulate", tint, duration * 0.72).set_delay(duration * 0.28)
	flight.chain().tween_callback(paper.queue_free)


func turn_face() -> void:
	_clear_old_face()
	if FolioMotion.speed == 2:
		return
	_old_face = face
	_old_face.name = "PreviousFace"
	face = FACE.new(true)
	face.name = "CardFace"
	paper.add_child(face)
	_fit_paper()
	face.scale.x = 0.001
	_turn = create_tween().set_trans(Tween.TRANS_SINE)
	_turn.tween_property(_old_face, "scale:x", 0.001, FolioMotion.duration(0.075)).set_ease(Tween.EASE_IN)
	_turn.tween_callback(_old_face.queue_free)
	_turn.tween_property(face, "scale:x", 1.0, FolioMotion.duration(0.1)).set_ease(Tween.EASE_OUT)


func _clear_old_face() -> void:
	if _turn != null:
		_turn.kill()
	if is_instance_valid(_old_face):
		_old_face.queue_free()
	_old_face = null
	face.scale.x = 1.0


func _stop_motion() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null


func _float(depth: int) -> void:
	if not paper.top_level:
		var origin := paper.global_position
		paper.top_level = true
		paper.position = origin
	paper.z_index = depth
	_shadow.shadow_offset = Vector2(2, 7)
	_shadow.shadow_size = 9


func _settle(duration: float, delay := 0.0) -> void:
	var offset := LIFT_OFFSET if lifted else Vector2(_shift, -10 if selected else 0)
	var zoom := LIFT_SCALE if lifted else (1.05 if selected else 1.0)
	var depth := 26 if lifted else (15 if selected else 12)
	if FolioMotion.speed == 2:
		_stop_motion()
		_ground()
		if lifted or selected:
			_float(depth)
			paper.position = global_position + offset
			paper.scale = Vector2.ONE * zoom
			_sharpen()
		return
	var target := global_position + offset if lifted or selected or paper.top_level else offset
	_glide(target, zoom, duration, delay, depth)
	if lifted:
		_motion.chain().tween_callback(_sharpen)
	elif not selected:
		_motion.chain().tween_callback(_ground)


# 只在放大结束后以显示尺寸栅格化文字，避免每帧产生一套新字号。
func _sharpen() -> void:
	paper.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED


func _glide(target: Vector2, zoom: float, duration: float, delay: float, depth: int) -> void:
	_stop_motion()
	duration = FolioMotion.duration(duration)
	if lifted or selected or held or playing or paper.top_level:
		_float(depth)
	paper.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_DISABLED
	_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if delay > 0:
		_motion.tween_interval(FolioMotion.duration(delay))
	_motion.tween_property(paper, "position", target, duration)
	_motion.parallel().tween_property(paper, "scale", Vector2.ONE * zoom, duration)
	_motion.parallel().tween_property(paper, "rotation", 0.0, duration)
	_motion.parallel().tween_property(paper, "modulate:a", 1.0, duration * 0.6)


func _ground() -> void:
	paper.top_level = false
	paper.z_index = 0
	paper.position = Vector2(_shift, 0)
	paper.scale = Vector2.ONE
	paper.rotation = 0
	paper.modulate = Color.WHITE
	_shadow.shadow_offset = Vector2(1, 3)
	_shadow.shadow_size = 4


func _draw() -> void:
	if not lifted and not held and not playing:
		return
	var well := Rect2(Vector2(2, 2), size - Vector2(4, 4))
	draw_rect(well, Color("1018177a"))
	draw_rect(well, Color("dbb77865"), false)
	for sign_x in [-1, 1]:
		for sign_y in [-1, 1]:
			var inset := Vector2(sign_x, sign_y)
			var point := well.get_center() + (well.size * 0.5 - Vector2(4, 4)) * inset
			draw_line(point, point - Vector2(sign_x * 9, 0), Color("e7cf9e99"), 1)
			draw_line(point, point - Vector2(0, sign_y * 9), Color("e7cf9e99"), 1)
