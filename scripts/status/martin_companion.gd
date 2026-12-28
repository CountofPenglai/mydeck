extends StatusEffect
class_name MartinCompanion

## 三个马丁共用一个本体。只保存派出者的编号，留守人数由实时的附着状态推算。
var owner_id := -1
var expire_turn := -1


func _init() -> void:
	status_id = "martin_companion"
	display_name = "小马丁"


static func at_home(c: BattleController, owner: BattleUnitState) -> int:
	var count := 3
	for unit in c.units:
		var companion := unit.get_status("martin_companion") as MartinCompanion
		if companion != null and companion.owner_id == owner.unit_id:
			count -= 1
	return count


static func recipients(c: BattleController, owner: BattleUnitState) -> Array[BattleUnitState]:
	var options := BastionInfantry.allies(c, owner, owner.cell, 3)
	options = options.filter(func(t): return not t.has_status("martin_companion"))
	options.sort_custom(func(a, b):
		var diff := BastionInfantry.missing(a) - BastionInfantry.missing(b)
		if diff != 0:
			return diff > 0
		if _attacks(a) != _attacks(b):
			return _attacks(a)
		return a.unit_id < b.unit_id)
	options.resize(mini(options.size(), at_home(c, owner) - 1))
	return options


static func _attacks(unit: BattleUnitState) -> bool:
	return unit.enemy_state != null and unit.enemy_state.intent_plan != null \
		and unit.enemy_state.intent_plan.primary_intents.has(EnemyIntentCategory.Type.ATTACK)


static func attach(c: BattleController, owner: BattleUnitState, ally: BattleUnitState) -> void:
	if ally.has_status("martin_companion") or at_home(c, owner) <= 1:
		return
	var companion := MartinCompanion.new()
	companion.owner_id = owner.unit_id
	companion.expire_turn = ally.turn_serial + 1
	ally.add_status(companion)
	c.heal_unit(owner, ally, 4, "分头包扎")


func on_turn_end(host: BattleUnitState, _context: Dictionary = {}) -> void:
	if host.turn_serial >= expire_turn:
		host.remove_status(status_id)


static func on_death(c: BattleController, unit: BattleUnitState) -> void:
	unit.remove_status("martin_companion")
	for host in c.units:
		var companion := host.get_status("martin_companion") as MartinCompanion
		if companion != null and companion.owner_id == unit.unit_id:
			host.remove_status(companion.status_id)


## 已付费的主动攻击才触发。反击、借机和其他派生打击不会经过出牌入口。
static func assist(c: BattleController, host: BattleUnitState, targets: Array, resume: Callable) -> bool:
	var victim: Variant = EnemyTargetSelectionService.select(c, host, targets)
	if not victim is BattleUnitState:
		return false
	var companion := host.get_status("martin_companion") as MartinCompanion
	for owner in c.units:
		if owner.unit_id == companion.owner_id and owner.is_alive():
			# 先回归，协攻与派生结清后再重验已付费的原攻击，既不重复付费也不重选目标。
			host.remove_status(companion.status_id)
			c.resolution_runner.begin_descendant_scope()
			c.apply_damage(owner, victim, 4, "小马丁协攻", {"attack": true})
			c.resolution_runner.enqueue_after_current_effect_queue(resume, [], "小马丁协攻后的攻击")
			c.resolution_runner.end_descendant_scope()
			return true
	return false
