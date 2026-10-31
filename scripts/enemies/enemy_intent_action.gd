extends RefCounted
class_name EnemyIntentAction

# 一次待提交的具体行动：实体牌、目标／落点、费用及评分，与跨阶段保留的公开声明分离。
enum Kind {
	CARD,
	BASIC_ATTACK,
	MOVE,
}

var kind: int = Kind.CARD
var label: String = ""
var card: CardData
var targets: Array = []
var play_context: Dictionary = {}
# 只读评分的假想起点，不向实际出牌上下文传播。
var evaluation_origin: Vector2i = BattleHexGrid.INVALID_CELL
var cell: Vector2i = BattleHexGrid.INVALID_CELL
var path: Array[Vector2i] = []
var ap_cost: int = 0
var score: float = 0.0
var provided_tags: PackedStringArray = []
# 协作判定使用的行动前快照；完整结算后比较净变化，不能仅凭提交成功记协作成功。
var outcome_before: Dictionary = {}


func is_valid() -> bool:
	match kind:
		Kind.CARD:
			return card != null
		Kind.BASIC_ATTACK:
			return targets.size() == 1 and (targets[0] is BattleUnitState or targets[0] is BattleObjectState)
		Kind.MOVE:
			return cell != BattleHexGrid.INVALID_CELL
	return false
