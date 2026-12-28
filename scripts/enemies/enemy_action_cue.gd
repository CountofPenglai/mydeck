extends RefCounted
class_name EnemyActionCue

## 执行时才通知地图。蓄力、落地与追击都取本次动作的事实，绝不从意图预演反推。
const CHARGES := [CardIds.ENEMY_SIEGE_ROLL, CardIds.ENEMY_SIEGE_SHOULDER, CardIds.ENEMY_SIEGE_CHASE,
	CardIds.ENEMY_RELIC_LANCE, CardIds.ENEMY_SPECTRAL_CHARGE]
const LANDED := &"charge_landed"
const FOLLOW := &"siege_follow"
const PLACE := &"relic_place"
const WAKE := &"relic_wake"
const RIPOSTE := &"relic_riposte"


static func positions(units: Array[BattleUnitState]) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for unit in units:
		cells.append(unit.cell)
	return cells


static func show(c: BattleController, u: BattleUnitState, action: StringName, aim: Vector2i, cells: Array[Vector2i] = []) -> void:
	c.enemy_action_presented.emit(action, u, aim, cells)
