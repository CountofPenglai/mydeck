extends RefCounted
class_name CathedralMotion

## 每场教堂战只有一位持徽者。动作读取出手瞬间的落点和圣徽，绝不回写意图、伤害或位置。
const CHARGES := [CardIds.ENEMY_PALADIN_DOUBLE, CardIds.ENEMY_GOD_FALL]
const DARK := [CardIds.ENEMY_GOD_THIRST, CardIds.ENEMY_GOD_RAIN, CardIds.ENEMY_GOD_STRIP, CardIds.ENEMY_GOD_FALL]
const SWING := 0.23
const RELEASE := 0.49
const RISE := 1.57
const SPAN := 1.98

var action: StringName
var caster: BattleUnitState
var target: BattleUnitState
var origin: Vector2
var aim: Vector2
var right := false
var age := 0.0
var length := 0.0
var contact := 0.0
var landed := false
var points := PackedVector2Array()
var rays := PackedVector2Array()
var emblems: Array[int] = []
var oracle := false
var twisted := false


func clear() -> void:
	action = &""
	caster = null
	target = null
	points.clear()
	rays.clear()
	emblems.clear()
	landed = false
	age = 0.0
	length = 0.0
	contact = 0.0


func advance(delta: float) -> bool:
	if caster == null:
		return false
	age += delta
	if age >= length or FolioMotion.speed == 2:
		clear()
	return true


func active(unit: BattleUnitState) -> bool:
	return caster != null and caster == unit


func lifting(unit: BattleUnitState) -> bool:
	return unit != null and target == unit and action in [CardIds.ENEMY_PALADIN_THROW, CathedralBattle.WING_SLAM] and age < contact


func performing(unit: BattleUnitState) -> bool:
	return active(unit) and action != CathedralBattle.ORACLE_REVEALED


func focus(unit: BattleUnitState) -> bool:
	if active(unit):
		return action != CathedralBattle.ORACLE_REVEALED or age < 0.28
	return target == unit and action in [CardIds.ENEMY_PALADIN_DOUBLE, CardIds.ENEMY_PALADIN_THROW, CardIds.ENEMY_GOD_WING,
		CathedralBattle.WING_LANDED, CathedralBattle.WING_SLAM] and age < contact + 0.08


func begin(c: BattleController, figures: BattleFigureMotion, key: StringName, source: BattleUnitState,
		victim: BattleUnitState, declaration: EnemyIntentDeclaration) -> void:
	var timing := c.resolution_runner.timing
	if key == CathedralBattle.CHARGE_LANDED:
		if active(source) and action in CHARGES:
			_land(timing, figures.tracks.get(source))
		return
	var last := origin
	clear()
	action = key
	caster = source
	target = victim
	origin = source.position
	aim = victim.position if victim != null else origin
	right = figures.facing_right(source) if is_equal_approx(aim.x, origin.x) else aim.x > origin.x
	oracle = key in CathedralMoves.CARDS and source.enemy_state.enemy_data.archetype_id == CathedralBattle.PALADIN
	twisted = key in DARK
	var map := c.map_data
	match action:
		CathedralBattle.ORACLE_REVEALED:
			twisted = declaration.card_id in DARK
			emblems.append(CathedralMoves.CARDS.find(declaration.card_id) % 4)
			length = 0.68
			return # 神谕只作预告，不锁玩家输入。
		CathedralBattle.AWAKENED:
			right = false
			_timing(SPAN, RISE)
			_pillars(c)
		CardIds.ENEMY_PALADIN_PRESS:
			_timing(0.50, SWING)
		CardIds.ENEMY_PALADIN_THROW:
			_timing(0.68, RELEASE)
		CardIds.ENEMY_PALADIN_GUARD:
			_timing(0.44, 0.17)
		CardIds.ENEMY_PALADIN_VERDICT:
			_timing(0.72, 0.36)
			_rays(map, declaration.warning_origin, 6, declaration.warning_cells)
		CardIds.ENEMY_PALADIN_DOUBLE, CardIds.ENEMY_GOD_FALL:
			# 起步和落地分开。真实经过的格子由 step_presented 给出，截停时也会收到落地。
			_timing(0.9, 0.08)
			if key == CardIds.ENEMY_GOD_FALL:
				aim = map.cell_to_map(declaration.target_cells[0])
				right = aim.x > origin.x
			timing.skip_current_interval()
			return
		CardIds.ENEMY_GOD_WING:
			_timing(0.39, 0.275)
		CathedralBattle.WING_LANDED:
			_timing(0.25, 0.12)
			points.append(last)
		CathedralBattle.WING_SLAM:
			_timing(0.52, 0.30)
		CardIds.ENEMY_GOD_BLADES:
			right = figures.facing_right(source)
			_timing(0.70, 0.33)
			origin = map.cell_to_map(declaration.warning_origin)
			points.append(origin)
			_pillars(c)
			for p in points:
				_rays(map, map.map_to_cell(p), map.grid_columns + map.grid_rows)
		CardIds.ENEMY_GOD_RAIN:
			_timing(0.71, 0.34)
			for cell in declaration.target_cells:
				points.append(map.cell_to_map(cell))
				_rays(map, cell, 4)
		CardIds.ENEMY_GOD_SHIELD, CardIds.ENEMY_GOD_STRIP:
			_timing(0.55, 0.24)
			if twisted:
				_opponents(c)
		CardIds.ENEMY_GOD_CUP, CardIds.ENEMY_GOD_THIRST:
			_timing(0.61, 0.34)
			if twisted:
				_opponents(c)
			elif c.cathedral != null:
				for cup in c.cathedral.cups:
					if cup.is_active():
						points.append(map.cell_to_map(cup.cell))
	# 与普通效果取较长的一次间隔。复起是两阶段的交界，借机攻击等派生效果不追加时间。
	if key == CathedralBattle.AWAKENED or not timing.is_trigger():
		# 万军之剑把整组打击排到本条目之后。有人受击时先等到剑路张开，余光与同批受击共用时间。
		var grouped := key == CardIds.ENEMY_GOD_BLADES and victim != null
		timing.wait_after_effect(contact if grouped else length)


func _timing(total: float, hit: float) -> void:
	length = total
	contact = hit


func _pillars(c: BattleController) -> void:
	if c.cathedral == null:
		return
	for i in c.cathedral.pillars.size():
		var pillar := c.cathedral.pillars[i]
		if pillar.is_active():
			points.append(c.map_data.cell_to_map(pillar.cell))
			emblems.append(i)


func _opponents(c: BattleController) -> void:
	for other in c.get_opposing_units(caster):
		if other.is_deployed:
			points.append(other.position)


func _rays(map: BattleMapData, cell: Vector2i, distance: int, locked: Array[Vector2i] = []) -> void:
	for direction in 6:
		var cells := BattleHexLines.cells(map, cell, direction, distance)
		if action == CardIds.ENEMY_PALADIN_VERDICT:
			while not cells.is_empty() and not locked.has(cells.back()):
				cells.pop_back()
		if not cells.is_empty():
			rays.append(map.cell_to_map(cell))
			rays.append(map.cell_to_map(cells.back()))


func step(unit: BattleUnitState, track: BattleFigureMotion.Track) -> void:
	if track == null:
		return
	if active(unit) and action in CHARGES and not track.forced:
		track.travel_time = 0.11 + 0.047 * (track.path.size() - 1)
		# 途中撞上不同单位或机关可能分次结算，保持动作直到这段真实路径走完。
		length = maxf(length, age + track.travel_time + BattleResolutionEntry.DEFAULT_EFFECT_TIME)
		track.pressing = false
	elif track.forced and action == CardIds.ENEMY_GOD_FALL and not landed:
		# 宽冲锋先在对应一排被击中，再被断翼的冲击抛向侧面。
		track.delay = maxf(0.0, -track.hit_age)
	elif track.forced and (action in [CathedralBattle.AWAKENED, CardIds.ENEMY_PALADIN_PRESS, CardIds.ENEMY_GOD_SHIELD, CardIds.ENEMY_GOD_STRIP] or lifting(unit)):
		# 先看到剑锋、盾面或复起的冲击，再沿结算已经给出的路线弹开。
		if lifting(unit):
			track.travel_time = maxf(0, contact - age)
		else:
			track.delay = maxf(0, contact - age)
			track.travel_time = maxf(track.travel_time, minf(0.18, length - age - track.delay))


func _land(timing: BattleEffectTiming, track: BattleFigureMotion.Track) -> void:
	landed = true
	var remaining := 0.0
	if track != null and track.walking() and not track.forced:
		# 贯穿终点若有占位，先冲至最后一个接触格再退回实际落点。
		if not track.path[-1].is_equal_approx(caster.position):
			track.path.append(caster.position)
		remaining = maxf(0.0, track.travel_time - track.travel_age)
	contact = age + remaining
	length = contact + (0.28 if action == CardIds.ENEMY_GOD_FALL else 0.105)
	if not timing.is_trigger():
		# 折翼的范围伤害是落地后的独立条目，冲击波与它同时开始。
		timing.wait_after_effect(remaining if action == CardIds.ENEMY_GOD_FALL and caster.is_alive() else length - age)


func hit_delay(event: BattleEffectEvent) -> float:
	if caster == null or caster.get_instance_id() != event.source_id or action == CathedralBattle.ORACLE_REVEALED:
		return -1.0
	if action == CardIds.ENEMY_GOD_FALL and not landed:
		# 折翼沿途的撞击可能分几次入栈，按这一排的接触时刻计时。
		return 0.135
	if action == CardIds.ENEMY_PALADIN_DOUBLE and not landed:
		var pitch := caster.battle_controller.map_data.hex_size * BattleHexGrid.SQRT_THREE
		return maxf(0.0, 0.07 + 0.047 * origin.distance_to(event.target_position) / pitch - age)
	return maxf(0, contact - age)
