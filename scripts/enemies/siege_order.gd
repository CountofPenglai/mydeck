extends RefCounted
class_name SiegeOrder

## 一次抽选产生一份军令，成员各持一份独立执行进度。坐标与目标在投票完成后只读。
var id: StringName
var weight := 0.0
var moves := {}
var target := -1
var blocker := -1
var pull_end := BattleHexGrid.INVALID_CELL
var shield := BattleHexGrid.INVALID_CELL
var landing := BattleHexGrid.INVALID_CELL
var small_hit := BattleHexGrid.INVALID_CELL
var smash: Array[Vector2i] = []
var route: Array[Vector2i] = []
var arrows := {}
var gather := BattleHexGrid.INVALID_CELL


func _init(key: StringName, odds: float, members: Dictionary) -> void:
	id = key
	weight = odds
	moves = members


## 制定时估算费用与执行时分派使用同一份招式定义。
func move_for(unit: BattleUnitState) -> EnemyMoveDefinition:
	var data := unit.enemy_state.enemy_data
	var key: StringName = moves.get(data.archetype_id, &"")
	for move in data.moves:
		if move.move_id == key:
			return move
	return null
