extends RefCounted
class_name EnemyFormationPosition

## 只在一次选点内记录仍在场的搭档。队形只改变落点评分，不改变招式合法性或行动费用。
const SUPPORT_RADIUS := 3
const FOLLOW_WEIGHT := 1.5
const FRONT_WEIGHT := 0.6
const COVER_BONUS := 2.0

var _allies: Array[Vector2i] = []
var _throw_lane: Array[Vector2i] = []
var _radius := SUPPORT_RADIUS
var _weight := FOLLOW_WEIGHT
var _carrying := false
var _role: StringName


func _init(c: BattleController, u: BattleUnitState) -> void:
	_role = u.enemy_state.enemy_data.archetype_id
	match _role:
		SunkenHuntCoordination.HUNTER, SunkenHuntCoordination.ANCHOR:
			var partner := SunkenHuntCoordination.partner(c, u)
			if partner == null:
				return
			_allies.append(partner.cell)
			if _role == SunkenHuntCoordination.HUNTER:
				_throw_lane = SunkenHuntCoordination.pending_throw_lane(c, partner)
			else:
				_weight = FRONT_WEIGHT
		&"standard_bearer":
			if not BattleStandard.is_carrier(u):
				return
			_carrying = true
			_radius = BattleStandard.AURA_RADIUS
			_collect_allies(c, u)
		&"gray_shield_guard", &"holy_spearman":
			# 前排尽量留在移动中的战旗附近，但不因执旗官落后而停止接敌。
			for ally in c.enemy_units:
				if BattleStandard.is_carrier(ally):
					_allies.append(ally.cell)
					_radius = BattleStandard.AURA_RADIUS
					_weight = FRONT_WEIGHT
		&"fish_priest", &"high_priest":
			_collect_allies(c, u)


func _collect_allies(c: BattleController, u: BattleUnitState) -> void:
	for ally in c.enemy_units:
		if ally != u and ally.is_deployed and ally.is_alive() and not ally.combat_tags.has("minion"):
			_allies.append(ally.cell)


## 纯移动回合也保留配合招式的距离。落单时沿用各自原有的追击策略。
func preferred_distance(move_id: StringName, fallback: int) -> int:
	if _allies.is_empty():
		return fallback
	if _role == SunkenHuntCoordination.HUNTER:
		if move_id == &"hunter_spear":
			return 4
		if move_id in [&"sprint_close", &"hunter_net"]:
			return 3
	if _carrying:
		return BattleStandard.AURA_RADIUS
	if move_id == &"sprint_close" and _role in [&"fish_priest", &"high_priest"]:
		return SUPPORT_RADIUS
	return fallback


func score(cell: Vector2i) -> float:
	if _allies.is_empty():
		return 0.0
	var nearest := 999
	var covered := 0
	for other in _allies:
		var distance := BattleHexGrid.distance(cell, other)
		nearest = mini(nearest, distance)
		if distance <= _radius:
			covered += 1
	# 支援者脱队一格的代价高于向敌人多走一格的收益。圈内可自由散开。
	var value := -_weight * maxi(0, nearest - _radius)
	if _carrying:
		value += COVER_BONUS * covered
	if _throw_lane.has(cell):
		value -= 8.0
	return value
