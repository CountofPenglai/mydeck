extends StatusEffect
class_name OpportunityStatus

## 每个行动回合可借机一次。默认持续至自身回合开始，外部授予时由授予者收回。
var expires_with := -1


func _init() -> void:
	status_id = "opportunity"
	display_name = "借机攻击"


func on_turn_start(unit: BattleUnitState, _context: Dictionary = {}) -> void:
	if expires_with == -1:
		unit.remove_status(status_id)


static func grant_until_turn(unit: BattleUnitState, source: BattleUnitState) -> void:
	var watch := unit.get_status("opportunity") as OpportunityStatus
	if watch == null:
		watch = OpportunityStatus.new()
		unit.add_status(watch)
	# 共用本回合已发动的记录，不因重复授予刷新。
	watch.expires_with = source.unit_id


static func expire_from(c: BattleController, source: BattleUnitState) -> void:
	for unit in c.units:
		var watch := unit.get_status("opportunity") as OpportunityStatus
		if watch != null and watch.expires_with == source.unit_id:
			unit.remove_status(watch.status_id)


static func sources(c: BattleController, mover: BattleUnitState, origin: Vector2i, destination: Vector2i) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	for guard in c.turn_order if not c.turn_order.is_empty() else c.units:
		if guard.faction == mover.faction or not guard.is_alive() or not guard.is_deployed:
			continue
		var watch := guard.get_status("opportunity") as OpportunityStatus
		var entrenched := guard.enemy_state != null and guard.enemy_state.enemy_data.archetype_id == &"gray_shield_guard" and guard.get_armor_stacks() > 0
		if (watch == null and not entrenched) or not BattleReaction.available(c, guard, BattleReaction.OPPORTUNITY):
			continue
		var radius := guard.get_attack_range()
		if c.map_data.get_distance(guard.cell, origin) <= radius and c.map_data.get_distance(guard.cell, destination) > radius:
			result.append(guard)
	return result


## 仍在起点先打击，再等待派生结算。护卫承受的实际伤害不能计作移动者掉血。
static func interrupt(c: BattleController, mover: BattleUnitState, destination: Vector2i, state: Dictionary, resume: Callable) -> bool:
	var guards := sources(c, mover, mover.cell, destination)
	if guards.is_empty():
		return false
	var guard := guards[0]
	BattleReaction.claim(c, guard, BattleReaction.OPPORTUNITY)
	var before := mover.life_loss_serial
	c.perform_strike(guard, mover, null, "借机攻击")
	if guard.combat_tags.has("spectral_relic"):
		SpectralRelics.after_attack(c, guard)
	# 等当前打击的所有派生效果结清，再决定能否迈出这一步。
	c.enqueue_effect(_after_strike, [mover, before, state, resume], 0, "借机攻击后检查移动", null, 0.0)
	return true


static func _after_strike(mover: BattleUnitState, before: int, state: Dictionary, resume: Callable) -> void:
	if mover.life_loss_serial != before:
		state.stopped = true
	else:
		resume.call()
