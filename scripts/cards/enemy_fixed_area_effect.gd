extends CardEffect
class_name EnemyFixedAreaEffect

## 固定本体半径的区域攻击：中心可以无人，不按视线裁切；一次攻击作用于去重后的敌方目标。
@export var center_range: int = 3
@export var base_damage: int = 8
@export var spawn_arm: bool = false

func provides_area_target_cells() -> bool:
	return true

func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	result.assign(get_valid_targets(context))
	return result

func get_valid_targets(context: Dictionary = {}) -> Array:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	if c == null or u == null:
		return []
	return c.map_data.get_cells_in_range(context.get("targeting_origin", u.cell), center_range)

func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	return targets.size() == 1 and targets[0] is Vector2i and get_valid_targets(context).has(targets[0])

func play(context: Dictionary = {}, targets: Array = []) -> void:
	var c := context.get("controller") as BattleController
	var u := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if not are_targets_valid(context, targets) or not u.is_alive():
		return
	var center: Vector2i = targets[0]
	var damage := base_damage + u.get_damage_bonus({"controller": c, "damage_type": CardEnums.DamageType.STRENGTH, "card": card})
	c.resolution_runner.begin_attack_scope()
	for target in c.get_hostile_target_candidates(u):
		if target is BattleUnitState and not target.is_deployed:
			continue
		if c.map_data.get_distance(center, target.cell) > 1:
			continue
		if target is BattleUnitState:
			c.apply_damage(u, target, damage, card.card_name, {"source_card": card, "attack": true})
		elif target is BattleObjectState:
			c.apply_object_damage(u, target, damage, card.card_name, {"source_card": card, "attack": true})
	# 原中心在攻击后代完成后重验，不另选位置补生。
	c.resolution_runner.end_attack_scope()
	if spawn_arm:
		c.enqueue_effect(func():
			if u.is_alive():
				KrakenAbility.spawn_at(c, u, center), [], 0, "轰落：攻击后检查中心", context)
