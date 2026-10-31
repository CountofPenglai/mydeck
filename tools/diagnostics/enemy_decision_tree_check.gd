extends Node

var failures := 0

func _ready() -> void:
	var rng := RunRandomStreams.create(71).get_stream(&"battle")
	var twin := RunRandomStreams.create(71).get_stream(&"battle")
	var root := EnemyDecisionNode.leaf(&"root", 1, {})
	var left := EnemyDecisionNode.leaf(&"left", 1, {})
	var right := EnemyDecisionNode.leaf(&"right", 1, {})
	for branch in [left, right]:
		branch.children.append(EnemyDecisionNode.leaf(&"a", 1, {"value": 1}))
		branch.children.append(EnemyDecisionNode.leaf(&"b", 2, {"value": 2}))
	root.children.assign([left, right])
	var before := rng.state
	for i in range(5):
		_check(EnemyDecisionTree.evaluate(root).available, "read-only evaluation available")
	_check(rng.state == before, "evaluation consumes nothing")
	var result := EnemyDecisionTree.choose(root, {}, rng)
	twin.randf()
	twin.randf()
	_check(result.available and result.path.size() == 3 and rng.state == twin.state, "one draw per traversed branching node")
	right.base_weight = 0
	left.children[1].base_weight = 0
	before = rng.state
	result = EnemyDecisionTree.choose(root, {}, rng)
	_check(result.available and rng.state == before, "single positive branch consumes nothing")
	left.base_weight = 0
	_check(not EnemyDecisionTree.choose(root, {}, rng).available and rng.state == before, "zero positive branches unavailable")
	left.base_weight = 1
	left.condition_ids = ["ready"]
	_check(not EnemyDecisionTree.choose(root, {"condition": func(_id, _ctx): return false}, rng).available and rng.state == before, "condition gates branch before draw")
	var replay := RunRandomStreams.create(71).get_stream(&"battle")
	right.base_weight = 1
	left.condition_ids.clear()
	left.children[1].base_weight = 2
	rng = RunRandomStreams.create(71).get_stream(&"battle")
	_check(EnemyDecisionTree.choose(root, {}, rng).path == EnemyDecisionTree.choose(root, {}, replay).path and rng.state == replay.state, "fixed seed reproduces path")
	print("ENEMY_DECISION_TREE: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("ENEMY_DECISION_TREE: FAIL " + label)
