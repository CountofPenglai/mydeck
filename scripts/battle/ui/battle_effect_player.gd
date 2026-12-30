extends Node
class_name BattleEffectPlayer

# 一个场景时钟 + 有界复用实例，直接绘制到地图的单位与文字之间；不创建粒子节点、不拦截输入。
const DamageNumbers = preload("res://scripts/battle/ui/battle_damage_numbers.gd")
const MAX_ACTIVE := 48
const BONE := Color("eee6cf")
const BLUE := Color("91bdd1")

class Visual:
	var event: BattleEffectEvent
	var age := 0.0
	var start := 0.0
	var duration := 0.25
	var count := 1
	var damage_scale := 1.0
	var custom_trace := false
	var damage_color := Color.WHITE
	var direction := Vector2.RIGHT

var _controller: BattleController
var _map: BattleMapView
var _active: Array[Visual] = []
var _pool: Array[Visual] = []
var numbers := DamageNumbers.new(MAX_ACTIVE)
var figures := BattleFigureMotion.new()
var cathedral := CathedralMotion.new()
var actions: Dictionary[BattleUnitState, EnemyActionMotion] = {}
var peak_active := 0
var dropped_secondary := 0
# 仅属于本场景的装饰随机源，用户要求的方向变化不消费／保存到六条玩法随机序列。
var _visual_rng := RandomNumberGenerator.new()


func bind(controller: BattleController, map_view: BattleMapView) -> void:
	_controller = controller
	_map = map_view
	_visual_rng.randomize()
	for index in MAX_ACTIVE:
		_pool.append(Visual.new())
	controller.effect_presented.connect(play)
	controller.cathedral_presented.connect(_on_cathedral)
	controller.enemy_action_presented.connect(_on_enemy_action)
	controller.step_presented.connect(_on_step)
	controller.walk_finished.connect(_on_walk_finished)
	controller.resolution_runner.effect_settled.connect(_on_effect_settled)
	map_view.effect_player = self
	controller.resolution_runner.timing.enabled = true


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if _controller == null:
		return
	var timing := _controller.resolution_runner.timing
	if timing.paused or timing.speed <= 0.0:
		return
	var elapsed := maxf(0.0, delta) * timing.speed
	var changed := cathedral.advance(elapsed)
	changed = numbers.advance(elapsed) or changed
	if not actions.is_empty():
		changed = true
		for unit in actions.keys():
			var m := actions[unit]
			m.age += elapsed
			if m.age >= m.length or FolioMotion.speed == 2:
				actions.erase(unit)
	changed = figures.advance(elapsed) or changed or not _active.is_empty()
	for index in range(_active.size() - 1, -1, -1):
		var visual := _active[index]
		visual.age += elapsed
		if visual.age >= visual.duration:
			_release(index)
	_controller.resolution_runner.advance_presentation(delta)
	if changed or not _active.is_empty():
		_map.queue_redraw()


func _on_cathedral(action: StringName, source: BattleUnitState, target: BattleUnitState, warning: EnemyIntentDeclaration) -> void:
	if FolioMotion.speed == 2:
		return
	cathedral.begin(_controller, figures, action, source, target, warning)
	_map.queue_redraw()


func _on_enemy_action(id: StringName, unit: BattleUnitState, aim: Vector2i, cells: Array[Vector2i]) -> void:
	if FolioMotion.speed == 2:
		return
	if id == EnemyActionCue.LANDED or id == EnemyActionCue.FOLLOW:
		if not actions.has(unit):
			return
		var current := actions[unit]
		if id == EnemyActionCue.LANDED:
			current.land(_controller.resolution_runner.timing, figures.tracks.get(unit))
		else:
			current.follow = true
			current.aim = _controller.map_data.cell_to_map(aim)
		return
	var m := EnemyActionMotion.new()
	m.begin(_controller, figures, id, unit, aim, cells)
	actions[unit] = m
	figures.face(unit, Vector2.RIGHT if m.right else Vector2.LEFT)
	_map.queue_redraw()


## 移动中的迫阵与出手后的招式共用同一段预演隐藏期，其他单位的预警仍然有效。
func performing(unit: BattleUnitState) -> bool:
	if cathedral.performing(unit) or (actions.has(unit) and actions[unit].action != EnemyActionCue.WAKE):
		return true
	var track := figures.tracks.get(unit) as BattleFigureMotion.Track
	return track != null and track.pressing and track.walking()


func _on_step(unit: BattleUnitState, previous: Vector2i, forced: bool) -> void:
	if FolioMotion.speed != 2:
		figures.step(unit, _controller.map_data.cell_to_map(previous), forced)
		if actions.has(unit):
			actions[unit].step(figures.tracks.get(unit))
		if cathedral.caster != null:
			cathedral.step(unit, figures.tracks.get(unit))
		_map.queue_redraw()


func _on_walk_finished(unit: BattleUnitState) -> void:
	# AI 的下一次选择能在同帧覆盖步幅。只补足已有步行动画的余量，不给每个格子追加等待。
	if unit != _controller.current_unit or unit.faction != BattleUnitState.Faction.ENEMY:
		return
	var timing := _controller.resolution_runner.timing
	var track := figures.tracks.get(unit) as BattleFigureMotion.Track
	if track != null and track.walking() and not track.forced and not timing.is_trigger():
		timing.wait_after_effect(track.travel_time - track.travel_age)


func play(event: BattleEffectEvent) -> void:
	var contact := 0.0
	var hint := -1.0
	if FolioMotion.speed != 2:
		hint = cathedral.hit_delay(event)
		var source := event.source_ref.get_ref() as BattleUnitState if event.source_ref != null else null
		if source != null and event.starts_attack and source.combat_tags.has("spectral_relic") and source.enemy_state.runtime_state.role == &"sword":
			_on_enemy_action(EnemyActionCue.RIPOSTE, source, _controller.map_data.map_to_cell(event.target_position), [])
		if source != null and actions.has(source):
			hint = actions[source].hit_delay(event)
		contact = figures.play(event, hint)
		if hint >= 0.0 and event.kind == BattleEffectEvent.Kind.STRIKE and event.shadow_ref == null:
			# 专属招式已有武器轨迹，保留实际受击和格挡反馈。
			return
		if event.kind == BattleEffectEvent.Kind.HEAL:
			_map.queue_redraw()
	if event.kind in [BattleEffectEvent.Kind.HEAL, BattleEffectEvent.Kind.DRAW]:
		return
	# 同帧相同伤害的闪光可以合并，每段实际伤害仍各跳一次。
	numbers.add(event, contact)
	# 只合并同来源、同动作、同单段伤害的短时反馈，不把多次小伤害累加成重击。
	for visual in _active:
		if _can_merge(visual, event):
			visual.count = mini(visual.count + 1, 3)
			return
	if _pool.is_empty():
		if event.kind == BattleEffectEvent.Kind.HIT:
			dropped_secondary += 1
			return
		var replace_index := 0
		for index in _active.size():
			if _active[index].event.kind == BattleEffectEvent.Kind.HIT:
				replace_index = index
				break
		_release(replace_index)
	var visual: Visual = _pool.pop_back()
	visual.event = event
	visual.custom_trace = hint >= 0.0
	visual.age = 0.0
	# 刀痕从目标身侧起笔。命中闪光和后撤在武器实际接触时出现。
	visual.start = maxf(0.0, contact - 0.029) if event.kind == BattleEffectEvent.Kind.STRIKE else contact
	visual.count = 1
	visual.direction = Vector2.RIGHT
	if event.kind == BattleEffectEvent.Kind.STRIKE and event.motion in [BattleStrikeFeedback.Motion.SLASH, BattleStrikeFeedback.Motion.IMPACT]:
		visual.direction = Vector2.from_angle(_visual_rng.randf_range(0.0, TAU))
	var style := BattleStrikeFeedback.style_for_damage(event.amount)
	visual.damage_scale = style.scale
	visual.damage_color = style.color
	visual.duration = [0.28, 0.34, 0.18, 0.22][event.kind]
	if event.is_trigger:
		visual.duration *= 0.65
	if contact > 0.0 and hint >= 0.0:
		visual.duration += contact
	_active.append(visual)
	peak_active = maxi(peak_active, _active.size())
	_map.queue_redraw()


func draw_effects(canvas: BattleMapView) -> void:
	CathedralDraw.in_front(canvas, cathedral)
	for m in actions.values():
		EnemyActionDraw.in_front(canvas, m)
	for visual in _active:
		var event := visual.event
		if cathedral.action == CardIds.ENEMY_GOD_FALL and not cathedral.landed and event.kind == BattleEffectEvent.Kind.HIT \
				and event.source_id == cathedral.caster.get_instance_id() and event.target_id != event.source_id:
			CathedralDraw.wing_edge(canvas, cathedral.caster, event.target_position, visual.age, visual.start)
		if visual.age < visual.start:
			continue
		var progress := clampf((visual.age - visual.start) / maxf(0.001, visual.duration - visual.start), 0.0, 1.0)
		var target := event.target_ref.get_ref() as BattleUnitState if event.target_ref != null else null
		var position := event.live_position()
		if target != null and target.is_alive() and figures.tracks.has(target):
			position = figures.tracks[target].location(position)
		var center := BattleFigureDraw.chest(canvas, target, canvas.map_to_screen(position))
		var radius := maxf(20.0, event.radius * canvas.view_zoom)
		var alpha := pow(1.0 - progress, 0.7) * (0.72 if event.is_trigger else 1.0)
		match event.kind:
			BattleEffectEvent.Kind.STRIKE:
				if event.shadow_ref != null:
					BattleFigureDraw.draw_shadow(canvas, event, progress)
				if visual.custom_trace:
					continue
				var direction := _screen_strike_direction(canvas, visual)
				BattleStrikeDraw.draw(canvas, event.motion, center, direction, radius * visual.damage_scale, progress, visual.damage_color, alpha, visual.count)
			BattleEffectEvent.Kind.SHIELD, BattleEffectEvent.Kind.BLOCK:
				_draw_shield(canvas, center, radius, progress, alpha, event.kind == BattleEffectEvent.Kind.BLOCK)
			BattleEffectEvent.Kind.HIT:
				_draw_hit(canvas, center, radius * visual.damage_scale, progress, alpha, visual.damage_color)
	canvas.draw_set_transform(Vector2.ZERO)


func _screen_strike_direction(canvas: BattleMapView, visual: Visual) -> Vector2:
	if visual.event.motion == BattleStrikeFeedback.Motion.THRUST:
		# 突刺按出手时双方位置的连线投影；目标随后位移不使已出现的刺痕旋转。
		var axis := canvas.map_to_screen(visual.event.target_position) - canvas.map_to_screen(visual.event.source_position)
		return axis.normalized() if not axis.is_zero_approx() else Vector2.RIGHT
	return visual.direction


func _can_merge(visual: Visual, event: BattleEffectEvent) -> bool:
	var previous := visual.event
	return visual.age < 0.035 and previous.kind == event.kind \
		and previous.target_ref != null and event.target_ref != null \
		and previous.target_ref.get_ref() != null and previous.target_ref.get_ref() == event.target_ref.get_ref() \
		and previous.source_id == event.source_id and previous.action_id == event.action_id and previous.shadow_ref == event.shadow_ref \
		and previous.motion == event.motion and previous.amount == event.amount \
		and previous.is_trigger == event.is_trigger and previous.source_position == event.source_position \
		and previous.target_position == event.target_position


func _draw_shield(canvas: BattleMapView, center: Vector2, radius: float, progress: float, alpha: float, blocked: bool) -> void:
	var scale := radius * lerpf(0.9, 1.12, progress)
	var points := PackedVector2Array([
		Vector2(-0.62, -0.72), Vector2(0, -0.92), Vector2(0.62, -0.72),
		Vector2(0.55, 0.28), Vector2(0, 0.88), Vector2(-0.55, 0.28),
	])
	canvas.draw_set_transform(center + Vector2(0, -progress * radius * 0.22), 0.0, Vector2.ONE * scale)
	canvas.draw_colored_polygon(points, Color(BLUE, alpha * (0.24 if blocked else 0.15)))
	canvas.draw_polyline(points + PackedVector2Array([points[0]]), Color(BLUE, alpha * 0.95), 2.0 / scale, true)
	canvas.draw_line(Vector2(0, -0.58), Vector2(0, 0.42), Color(BONE, alpha * 0.7), 1.5 / scale, true)
	canvas.draw_line(Vector2(-0.32, -0.17), Vector2(0.32, -0.17), Color(BONE, alpha * 0.7), 1.5 / scale, true)
	canvas.draw_set_transform(Vector2.ZERO)
	canvas.draw_arc(center, radius * (1.0 + progress * 0.42), -2.7, 0.75, 24, Color(BLUE, alpha * 0.55), 1.8, true)


func _draw_hit(canvas: BattleMapView, center: Vector2, radius: float, progress: float, alpha: float, color: Color) -> void:
	canvas.draw_circle(center, radius * 0.93, Color(color, alpha * 0.16))
	for index in 4:
		var direction := Vector2.from_angle(0.35 + index * PI * 0.5)
		var start := center + direction * radius * (0.7 + progress * 0.45)
		var end := start + direction * radius * (0.32 * (1.0 - progress))
		canvas.draw_line(start, end, Color(BONE, alpha * 0.8), 1.8, true)


func _on_effect_settled() -> void:
	# 一次效果完成才刷新数值和规则预览；动画帧只请求重绘，避免反复重建 3D 地形。
	if _controller != null:
		_controller.state_changed.emit()


func _release(index: int) -> void:
	var visual := _active[index]
	_active.remove_at(index)
	visual.event = null
	_pool.append(visual)


func clear() -> void:
	numbers.clear()
	figures.clear()
	cathedral.clear()
	actions.clear()
	while not _active.is_empty():
		_release(_active.size() - 1)
	if is_instance_valid(_map):
		_map.queue_redraw()


func _exit_tree() -> void:
	clear()
	if _controller != null:
		_controller.effect_presented.disconnect(play)
		_controller.cathedral_presented.disconnect(_on_cathedral)
		_controller.enemy_action_presented.disconnect(_on_enemy_action)
		_controller.step_presented.disconnect(_on_step)
		_controller.walk_finished.disconnect(_on_walk_finished)
		_controller.resolution_runner.effect_settled.disconnect(_on_effect_settled)
	if is_instance_valid(_map):
		_map.effect_player = null
	_controller = null
	_map = null
