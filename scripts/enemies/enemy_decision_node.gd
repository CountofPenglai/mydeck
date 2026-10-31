extends RefCounted
class_name EnemyDecisionNode

## 一层可解释的加权决策。条件及动态权重通过稳定规则ID引用，不混入执行。
var node_id: StringName
var base_weight: float = 1.0
var condition_ids: PackedStringArray = []
var weight_rule_ids: PackedStringArray = []
var children: Array[EnemyDecisionNode] = []
var payload: Dictionary = {}

static func leaf(id: StringName, weight: float, value: Dictionary) -> EnemyDecisionNode:
	var node := EnemyDecisionNode.new()
	node.node_id = id
	node.base_weight = weight
	node.payload = value
	return node
