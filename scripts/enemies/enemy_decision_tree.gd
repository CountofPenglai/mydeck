extends RefCounted
class_name EnemyDecisionTree

## 递归只读评估后，只沿实际走过的多分支节点各消耗一次battle随机。
## 单候选不抽，零候选不可用；查询本身绝不提前抽样。
static func evaluate(node: EnemyDecisionNode, context: Dictionary = {}) -> Dictionary:
	if node == null:
		return {"available": false, "weight": 0.0, "children": []}
	var condition: Callable = context.get("condition", Callable())
	var modifier: Callable = context.get("weight_rule", Callable())
	for id in node.condition_ids:
		if not condition.is_valid() or not condition.call(id, context):
			return {"available": false, "weight": 0.0, "children": []}
	var weight := node.base_weight
	for id in node.weight_rule_ids:
		if not modifier.is_valid():
			return {"available": false, "weight": 0.0, "children": []}
		weight += float(modifier.call(id, context))
	var children: Array[Dictionary] = []
	for child in node.children:
		var proof := evaluate(child, context)
		if proof.available:
			children.append(proof)
	return {"available": weight > 0.0 and (node.children.is_empty() or not children.is_empty()),
		"weight": maxf(0.0, weight), "node": node, "children": children}

static func choose(root: EnemyDecisionNode, context: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var proof := evaluate(root, context)
	var result := {"available": false, "payload": {}, "path": PackedStringArray(), "weights": []}
	if not proof.available or rng == null:
		return result
	while true:
		var node: EnemyDecisionNode = proof.node
		result.path.append(String(node.node_id))
		var children: Array = proof.children
		if children.is_empty():
			result.available = true
			result.payload = node.payload
			return result
		var weights := PackedFloat32Array()
		for child in children:
			weights.append(child.weight)
		result.weights.append(weights)
		var index := 0 if children.size() == 1 else EnemyIntentSchemePlanner.pick_weighted(weights, rng.randf())
		proof = children[index]
	return result
