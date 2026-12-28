extends RefCounted
class_name BattleFigureMotion

## 只记录本场的绘制状态。脚步、出手和受力可同时存在，均由 BattleEffectPlayer 推进。
## 原地转移不经过脚步队列。记录的是已到达的折点，绝不预测下一格。
enum Action { NONE, ATTACK, GUARD, BLESS }
const STRIKE_TIME := 0.24
const IMPACT_TIME := 0.145
const WINDUP := 0.235
const FLIGHT := 0.29

class Track:
	var path := PackedVector2Array()
	var travel_time := 0.0
	var travel_age := 0.0
	var delay := 0.0
	var forced := false
	var pressing := false
	var action := Action.NONE
	var alternate := false
	var missile := false
	var action_age := 0.0
	var action_time := STRIKE_TIME
	var aim := Vector2.ZERO
	var aim_unit: BattleUnitState
	var hit_age := IMPACT_TIME
	var force := Vector2.ZERO
	var healing := false
	var dying := false
	var impact_position := Vector2.ZERO

	func walking() -> bool:
		return travel_age < travel_time and path.size() >= 2

	func progress() -> float:
		return minf(action_age / action_time, 1.0)

	func segment() -> float:
		return (travel_age / travel_time) * (path.size() - 1) if walking() else 0.0

	func stride() -> float:
		# 疾跑仍经过所有折点。短时间内最多做三个起落，避免长路径高频抖动。
		return (travel_age / travel_time) * mini(path.size() - 1, 3) if walking() else 0.0

	func location(last: Vector2) -> Vector2:
		if not walking() or not path[-1].is_equal_approx(last):
			return last
		var step := segment()
		var from := mini(floori(step), path.size() - 2)
		return path[from].lerp(path[from + 1], step - from)

	func advance(seconds: float) -> bool:
		travel_age += maxf(0.0, seconds - delay)
		delay = maxf(0.0, delay - seconds)
		action_age += seconds
		hit_age += seconds
		if action_age >= action_time:
			action = Action.NONE
		if not walking():
			path.clear()
		return walking() or action != Action.NONE or hit_age < IMPACT_TIME

var tracks: Dictionary[BattleUnitState, Track] = {}
var _facing_right: Dictionary[int, bool] = {}


func clear() -> void:
	tracks.clear()
	_facing_right.clear()


func advance(delta: float) -> bool:
	if tracks.is_empty():
		return false
	for unit in tracks.keys():
		if not tracks[unit].advance(delta):
			tracks.erase(unit)
	return true


func _pressing(unit: BattleUnitState) -> bool:
	var plan := unit.enemy_state.intent_plan if unit.enemy_state != null else null
	return plan != null and plan.move != null and plan.move.move_id == &"paladin_press"


func _track(unit: BattleUnitState) -> Track:
	if not tracks.has(unit):
		tracks[unit] = Track.new()
	return tracks[unit]


func _face(unit: BattleUnitState, axis: Vector2) -> void:
	if absf(axis.x) > 0.01:
		_facing_right[unit.get_instance_id()] = axis.x > 0.0


func facing_right(unit: BattleUnitState) -> bool:
	return _facing_right.get(unit.get_instance_id(), unit.faction == BattleUnitState.Faction.PLAYER)


func step(unit: BattleUnitState, previous: Vector2, forced: bool) -> void:
	if previous.is_equal_approx(unit.position) or BattleFigureArt.for_unit(unit) == null:
		return
	var track := _track(unit)
	# 同一帧的连续落脚拼成一条折线。若接到新指令，从上一段的可见位置继续。
	if not track.walking() or not track.path[-1].is_equal_approx(previous) or track.forced != forced:
		track.path = PackedVector2Array([previous])
		track.delay = 0.0
	elif track.travel_age > 0.0:
		var current := track.location(previous)
		track.path = track.path.slice(floori(track.segment()))
		track.path[0] = current
	track.path.append(unit.position)
	track.travel_age = 0.0
	track.forced = forced
	track.pressing = not forced and _pressing(unit)
	# 普通步行至少保留一次清楚的起落。玩家可以立即继续操作。
	var extra := track.path.size() - 2
	track.travel_time = minf(0.46, 0.19 + 0.078 * extra)
	if not forced:
		_face(unit, unit.position - track.path[0])
	if track.pressing:
		track.travel_time = 0.22 + 0.12 * extra
	elif forced:
		track.travel_time = minf(0.15, 0.07 + 0.028 * extra)


## 只在既有的特效时长内安排接触帧，不要求结算栈等待出手或弹道。
func play(event: BattleEffectEvent, contact_hint := -1.0) -> float:
	if event.kind == BattleEffectEvent.Kind.DRAW:
		return 0.0
	var source := event.source_ref.get_ref() as BattleUnitState if event.source_ref != null else null
	var target := event.target_ref.get_ref() as BattleUnitState if event.target_ref != null else null
	var duration := STRIKE_TIME * (0.65 if event.is_trigger else 1.0)
	# 专属出手已由动作轨控制，不让通用打击的蓄力把贯穿路线压缩到几帧。
	if contact_hint < 0.0 and event.starts_attack and source != null and source != target:
		_act(source, Action.ATTACK, event.target_position, duration, event)
	elif event.kind == BattleEffectEvent.Kind.HEAL and source != null:
		_act(source, Action.BLESS, event.target_position, duration)
	var contact := maxf(0.0, contact_hint)
	if contact_hint < 0.0 and event.attack_contact and source != null and tracks.has(source):
		var attacker := tracks[source]
		if attacker.action == Action.ATTACK:
			var fraction := WINDUP + (1.0 - WINDUP) * FLIGHT if attacker.missile else WINDUP
			contact = maxf(0.0, fraction * attacker.action_time - attacker.action_age)
	if target == null or BattleFigureArt.for_unit(target) == null:
		return contact
	match event.kind:
		BattleEffectEvent.Kind.SHIELD, BattleEffectEvent.Kind.BLOCK:
			_act(target, Action.GUARD, event.source_position, duration)
		BattleEffectEvent.Kind.HIT, BattleEffectEvent.Kind.HEAL:
			var track := _track(target)
			track.healing = event.kind == BattleEffectEvent.Kind.HEAL
			track.hit_age = -contact
			track.impact_position = event.target_position
			track.dying = not track.healing and target.get_current_health() <= 0
			var axis := event.source_position.direction_to(event.target_position)
			if axis.is_zero_approx():
				axis = Vector2.LEFT if facing_right(target) else Vector2.RIGHT
			track.force = axis * float(BattleStrikeFeedback.style_for_damage(event.amount).scale)
	return contact


func _act(unit: BattleUnitState, action: Action, aim: Vector2, duration: float, attack: BattleEffectEvent = null) -> void:
	var art := BattleFigureArt.for_unit(unit)
	if art == null or not unit.is_deployed:
		return
	var track := _track(unit)
	# 同批范围打击共用一次起手。反伤和附带叠甲不能抹掉主动作。
	if track.action == Action.ATTACK and (action != Action.ATTACK or track.action_age < 0.035):
		return
	track.action = action
	track.pressing = track.walking() and track.pressing
	track.alternate = attack != null and art.use_alternate(attack)
	track.missile = attack != null and not track.alternate and art.style in [BattleFigureArt.Style.BOW, BattleFigureArt.Style.STAFF]
	track.action_time = duration
	track.action_age = 0.0
	track.aim = aim
	track.aim_unit = attack.target_ref.get_ref() as BattleUnitState if attack != null and attack.target_ref != null else null
	if action == Action.GUARD:
		_face(unit, aim - unit.position)
	elif action == Action.ATTACK:
		_face(unit, aim - unit.position)
		if track.walking():
			# 冲锋或快速接牌时仍从此刻的画面位置跑到出手点。
			if track.travel_time - track.travel_age > duration * WINDUP:
				var current := track.location(unit.position)
				track.path = track.path.slice(floori(track.segment()))
				track.path[0] = current
				track.travel_time = duration * WINDUP
				track.travel_age = 0.0
