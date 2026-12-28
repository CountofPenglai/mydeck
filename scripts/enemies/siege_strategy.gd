extends RefCounted
class_name SiegeStrategy

const S := &"siege_shield"
const K := &"holy_bastion_commander"
const H := &"siege_hammer"
const B := &"siege_bomber"
const ORDERS := {&"siege_breach": H, &"siege_execution": S, &"siege_earth": B}
const FOLLOW := {H: &"siege_roll", S: &"siege_assist", B: &"siege_fire"}


## 保留缺员的军令权重。受令的随员不掷常规招式，也不推进自己的循环。
static func choose(c: BattleController, weights: Dictionary) -> StringName:
	var root := EnemyDecisionNode.new()
	for id in weights:
		if weights[id] > 0:
			root.children.append(EnemyDecisionNode.leaf(id, weights[id], {"id": id}))
	return EnemyDecisionTree.choose(root, {}, c.rng).payload.id


static func coordinated(c: BattleController, group: Dictionary) -> SiegeOrder:
	var key := choose(c, {&"siege_breach": 40, &"siege_execution": 25, &"siege_earth": 35})
	return prepare(c, group, key)


static func prepare(c: BattleController, group: Dictionary, key: StringName) -> SiegeOrder:
	var o := SiegeOrder.new()
	o.id = key
	o.recipient = ORDERS[o.id]
	var leader: BattleUnitState = group[K]
	var main := SiegeGeometry.priority(c, leader)
	if main == null:
		return o
	o.target = main.unit_id
	o.direction = BattleHexGrid.direction_index(leader.cell, main.cell)
	if o.recipient == H:
		SiegeGeometry.breach(c, leader, group.get(H), main, o)
	elif o.recipient == B and group.has(B):
		SiegeGeometry.bomb_sites(c, leader, group[B], o)
	return o


static func independent(c: BattleController, u: BattleUnitState) -> SiegeOrder:
	var o := SiegeOrder.new()
	var role := u.enemy_state.enemy_data.archetype_id
	var previous: StringName = u.enemy_state.runtime_state.get("last_regular", &"")
	var count := BastionInfantry.adjacent_count(c, u, u.cell)
	match role:
		H:
			o.id = &"siege_slam" if previous == &"siege_shoulder" else &"siege_shoulder"
		S:
			var wounded := SiegeGeometry.priority(c, u, true)
			var chase := 60 if wounded != null and EnemyTendencyRules.health_ratio(wounded) <= 0.5 else 20
			o.id = choose(c, {&"siege_dance": 60 if count > 0 else 20, &"siege_defense": 25, &"siege_chase": chase})
		B:
			var escape := 0 if previous == &"siege_escape" or count == 0 else (70 if count == 1 else 100)
			o.id = choose(c, {&"siege_fragment": 100 - escape, &"siege_escape": escape})
	var victim := SiegeGeometry.priority(c, u, o.id == &"siege_chase", o.id == &"siege_fragment")
	if victim != null:
		o.target = victim.unit_id
		o.direction = BattleHexGrid.direction_index(u.cell, victim.cell)
	return o
