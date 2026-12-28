extends RefCounted
class_name EnemyActionMotion

## 一人一段，允许多件遗兵同时升起，借机攻击不挤掉冲锋者的动作。
const CHARGES := EnemyActionCue.CHARGES
const THROWS := [CardIds.ENEMY_SIEGE_FIRE, CardIds.ENEMY_SIEGE_FRAGMENT]
const WIND := 0.085
const STEP := 0.053
const RELEASE := 0.105

var caster: BattleUnitState
var action: StringName
var origin: Vector2
var aim: Vector2
var points := PackedVector2Array()
var age := 0.0
var length := 0.36
var contact := 0.14
var landed := false
var follow := false
var right := false


func begin(c: BattleController, figures: BattleFigureMotion, id: StringName, unit: BattleUnitState, cell: Vector2i, cells: Array[Vector2i]) -> void:
	caster = unit
	action = id
	origin = unit.position
	aim = c.map_data.cell_to_map(cell)
	right = figures.facing_right(unit) if is_equal_approx(aim.x, origin.x) else aim.x > origin.x
	for p in cells:
		points.append(c.map_data.cell_to_map(p))
	var timing := c.resolution_runner.timing
	if id == CardIds.ENEMY_SPECTRAL_DANCE and not is_equal_approx(aim.x, origin.x):
		right = origin.x > aim.x
	if id == EnemyActionCue.WAKE:
		length = 0.46
		return # 唤醒和意图同时出现，玩家不必等待。
	if id == EnemyActionCue.RIPOSTE:
		contact = 0.057
		length = 0.21
		return
	if id in CHARGES:
		# 真正的接触格、落点和回退只由后续的脚步和落地通知确定。
		length = 0.82
		contact = WIND
		timing.skip_current_interval()
		return
	var grouped := false
	match action:
		CardIds.ENEMY_SIEGE_BREACH:
			contact = 0.19
			length = 0.44
			grouped = true
		CardIds.ENEMY_SIEGE_HAND:
			contact = 0.18
			length = 0.4
		CardIds.ENEMY_SIEGE_EARTH:
			contact = 0.18
			length = 0.49
		CardIds.ENEMY_SIEGE_SLAM:
			contact = 0.24
			length = 0.49
			grouped = true
		CardIds.ENEMY_SIEGE_LEFT, CardIds.ENEMY_SIEGE_RIGHT, CardIds.ENEMY_SIEGE_SHIELD, CardIds.ENEMY_SIEGE_BLADE:
			contact = 0.12
			length = 0.35
			grouped = true
		CardIds.ENEMY_SIEGE_FIRE, CardIds.ENEMY_SIEGE_FRAGMENT:
			contact = RELEASE + 0.164
			length = contact + 0.23
		CardIds.ENEMY_SIEGE_ESCAPE:
			contact = 0.11
			length = 0.31
		CardIds.ENEMY_RELIC_BOLT:
			contact = 0.22
			length = 0.37
		CardIds.ENEMY_RELIC_SWORD:
			length = 0.27
		CardIds.ENEMY_SPECTRAL_VOLLEY:
			contact = 0.225
			length = 0.38
		CardIds.ENEMY_SPECTRAL_ORDER, EnemyActionCue.PLACE:
			length = 0.25
		CardIds.ENEMY_SPECTRAL_DANCE, CardIds.ENEMY_SPECTRAL_RANK:
			length = 0.32
	if timing.is_trigger():
		return
	# 扇扫/重砸的受击组、牵引的位移条目在出手后才执行，余势与这些条目重叠。
	var queued := (grouped or id == CardIds.ENEMY_SIEGE_HAND) and not points.is_empty()
	if queued or id == CardIds.ENEMY_SIEGE_EARTH or id in THROWS:
		timing.skip_current_interval()
		timing.wait_after_effect(contact)
	else:
		timing.wait_after_effect(length)


func step(track: BattleFigureMotion.Track) -> void:
	if action not in CHARGES or landed or track == null or track.forced:
		return
	track.delay = maxf(0.0, WIND - age)
	track.travel_time = STEP * (track.path.size() - 1)
	length = maxf(length, age + track.delay + track.travel_time + 0.26)


func land(timing: BattleEffectTiming, track: BattleFigureMotion.Track) -> void:
	landed = true
	contact = maxf(age, WIND)
	if track != null and track.walking() and not track.forced:
		if not track.path[-1].is_equal_approx(caster.position):
			track.path.append(caster.position)
			track.travel_time += STEP
		contact = age + track.delay + track.travel_time - track.travel_age
	length = contact + (0.255 if follow else 0.15)
	if not timing.is_trigger():
		timing.wait_after_effect(length - age)


func hit_delay(event: BattleEffectEvent) -> float:
	if not event.attack_contact or action == EnemyActionCue.WAKE:
		return -1.0
	if action in CHARGES and not landed:
		var pitch := caster.battle_controller.map_data.hex_size * BattleHexGrid.SQRT_THREE
		var distance := origin.distance_to(event.target_position) / pitch
		var stops_short := action in [CardIds.ENEMY_SIEGE_SHOULDER, CardIds.ENEMY_SIEGE_CHASE]
		var step_count := maxf(0.0, distance - (1.0 if stops_short else 0.0))
		return maxf(0.0, WIND + STEP * step_count + (0.115 if follow else 0.0) - age)
	return maxf(0.0, contact - age)
