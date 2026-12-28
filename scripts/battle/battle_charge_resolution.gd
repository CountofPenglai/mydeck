extends RefCounted
class_name BattleChargeResolution

## 一次冲锋段独占命中记录和攻击批次。每个接触、地表和陷阱有自己的正文步骤，
## 后一步等待前一步的伤害、物件破坏、派生效果和死亡检查全部完成。
var c: BattleController
var u: BattleUnitState
var card: CardData
var label: String
var slot: String
var options: Dictionary
var direction: int
var length: int
var traveled := 0
var extended := false
var push_along: BattlePushAlong
var reef := false
var motion := {"stopped": false}
var path: Array[Vector2i] = []
var cells: Array[Vector2i] = []
var seen := {}
var axis: Array[Vector2i] = []
var strike := BattleStrikeResolver.Area.new()


func start(context: Dictionary, line: Dictionary, on_finish: Callable) -> void:
	c = context.controller
	u = context.user
	card = context.get("card")
	label = line.options.get("label", card.card_name if card != null else "冲锋")
	slot = context.get("equipment_slot", "")
	options = line.options.merged({"card": card})
	direction = line.direction
	axis = line.axis
	if options.get("push_along", false):
		push_along = BattlePushAlong.new()
	length = line.length
	if not u.can_start_voluntary_movement() or not u.is_alive() or not u.is_deployed or u.cell != line.path[0]:
		return
	if not c.resolution_runner.action_active:
		var sequence := self
		c.push_action_frame(BattleActionFrame.create(func(): sequence._schedule(line, on_finish), [], 0, label))
	else:
		_schedule(line, on_finish)


func _schedule(line: Dictionary, on_finish: Callable) -> void:
	var steps: Array = line.steps
	path.append(u.cell)
	if card != null and card.card_id in EnemyActionCue.CHARGES:
		EnemyActionCue.show(c, u, card.card_id, line.aim)
	c.resolution_runner.begin_attack_scope()
	strike.attack_scope = c.resolution_runner.attack_after_scopes.back()
	for i in steps.size():
		var step: BattleHexCharge.Step = steps[i]
		c.enqueue_effect(_advance, [step, i + 1], 0, label + "路径", null, 0.0)
	# 方法引用不持有 RefCounted。让队尾闭包保留本段状态，直到最后一次落地检查。
	var sequence := self
	c.enqueue_effect(func(): sequence._land(), [], 0, label + "落点", null, 0.0)
	c.resolution_runner.end_attack_scope()
	if on_finish.is_valid():
		c.enqueue_effect(func():
			if u.is_alive() and u.is_deployed:
				on_finish.call(cells, reef), [], 0, label + "后续", null, 0.0)


func _can_continue() -> bool:
	return not motion.stopped and u.is_alive() and u.is_deployed and u.can_start_voluntary_movement() and u.cell == path.back()


func _advance(step: BattleHexCharge.Step, progress: int) -> void:
	if progress > length or not _can_continue() or not u.permits_steps(progress - traveled):
		return
	if options.get("ignore_terrain", false) and c.map_data.get_cell_kind(step.cell) == BattleMapData.CellKind.OUTSIDE:
		motion.stopped = true
		return
	if OpportunityStatus.interrupt(c, u, step.cell, motion, _advance.bind(step, progress)):
		return
	for cell in step.contacts:
		c.enqueue_effect(_contact, [cell, progress], 0, label + "接触", null, 0.0)
	c.enqueue_effect(_enter, [step.cell, progress], 0, label + "经过", null, 0.0)


func _contact(cell: Vector2i, progress: int) -> void:
	if not _can_continue():
		return
	var obj := c.get_battle_object_at_cell(cell)
	if BattleHexCharge.fixed_obstacle(c, cell, obj):
		if options.get("ignore_terrain", false):
			return
		reef = c.map_data.get_cell_kind(cell) == BattleMapData.CellKind.SOLID or obj != null
		motion.stopped = true
		return
	cells.append(cell)
	var t := BattleHexCharge.occupant(c, u, cell)
	if t != null and push_along != null:
		if push_along.target == null and (t.faction != u.faction or options.get("friendly_fire", false)):
			push_along.bind(c, u, t)
			_hit(t, cell)
		if push_along.target != t:
			motion.stopped = true
		else:
			c.enqueue_effect(_push_one, [cell, progress], 0, "接触后推行", null, 0.0)
		return
	if t != null and not seen.has(t):
		seen[t] = true
		if t.faction != u.faction or options.get("friendly_fire", false):
			_hit(t, cell)
		var push := int(options.get("push", 0))
		if BattleHexCharge.pushes(options, u, t, axis.has(cell)):
			c.enqueue_effect(BattleShoulderAside.push_sideways, [c, u, t, cell, direction, push], 0, label + "撞开")
		if not options.get("piercing", true):
			motion.stopped = true
			return
	if obj == null or not obj.can_be_damaged() or seen.has(obj):
		return
	seen[obj] = true
	if options.has("base"):
		var damage := BattleHexCharge.direct_damage(c, u, null, options, axis.has(cell))
		c.apply_object_damage(u, obj, damage, label, _metadata())
	else:
		c.strike_resolver.perform_object_strike_with_modifier(u, obj, card, BattleHexCharge.weapon_bonus(options, axis.has(cell)), label, slot, strike)
	if not BattleHexCharge.crosses_objects(options):
		c.enqueue_effect(func():
			if obj.is_active():
				motion.stopped = true, [], 0, label + "物件复核", null, 0.0)


func _metadata() -> Dictionary:
	return {"source_card": card, "attack": true, "attack_scope_id": strike.attack_scope,
		"resolved_damage_type": options.get("damage_type", CardEnums.DamageType.STRENGTH),
		"fixed_damage": options.get("fixed", false), "curse_source": options.get("curse_source", false)}


func _hit(t: BattleUnitState, cell: Vector2i) -> void:
	var before := t.get_current_health()
	if options.has("base"):
		c.apply_damage(u, t, BattleHexCharge.direct_damage(c, u, t, options, axis.has(cell)), label, _metadata())
	else:
		c.perform_strike_with_options(u, t, card, BattleHexCharge.weapon_bonus(options, axis.has(cell)), 1.0, label, slot,
			{"area_strike": true, "area": strike})
	var lost := maxi(0, before - t.get_current_health())
	var after_hit: Callable = options.get("after_hit", Callable())
	if after_hit.is_valid():
		c.enqueue_effect(after_hit, [t, lost], 0, label + "命中后", null, 0.0)
	if int(options.get("stun", 0)) > 0 and not c.is_hostile_action_cancelled(u, t):
		var stun := StunStatus.new()
		stun.stacks = int(options.stun)
		if t.is_alive():
			t.add_status(stun)


func _push_one(cell: Vector2i, progress: int) -> void:
	if _can_continue():
		push_along.advance(c, cell, length - progress + 1, BattlePushAlong.next_direction(axis, cell, progress))


func _enter(cell: Vector2i, progress: int) -> void:
	if push_along != null and (push_along.stopped or BattleHexCharge.occupant(c, u, cell) != null):
		motion.stopped = true
	if not _can_continue():
		return
	# 跨墙、越沟期间不把单位放入非法格。绊索按真实线段检查，落地后再累计越过的步数。
	var edge_from: Vector2i = axis[progress - 2] if progress > 1 else path[0]
	if not c.map_data.is_valid_cell(cell):
		motion.stopped = c.trap_controller.on_unit_moved(u, edge_from, cell)
		return
	var previous := u.cell
	# 贯穿时经过被占格也会触发地表与陷阱，最终落点统一回退。
	u.set_hex_cell(cell, c.map_data)
	path.append(cell)
	u.voluntary_steps += progress - traveled
	traveled = progress
	c.step_presented.emit(u, previous, false)
	BattleCardPathMovement.reveal_adjacent(c, u)
	if not extended and BattleHexCharge.extends_on_ice(c, u, cell):
		extended = true
		length += 2
	c.process_surface_entry(u, cell)
	motion.stopped = c.trap_controller.on_unit_moved(u, edge_from, cell)


func _land() -> void:
	if push_along != null:
		push_along.finish(c)
	# 被派生效果移走时保留真实位置。落点修正本身不再次结算移动。
	if u.is_alive() and u.is_deployed and u.cell == path.back() and path.size() > 1:
		for index in range(path.size() - 1, -1, -1):
			if index == 0 or BattlePathfinder.can_land(c, u, path[index]):
				u.set_hex_cell(path[index], c.map_data)
				break
		c._complete_card_movement(u, path[0], label, traveled, &"charge")
	c.strike_resolver.finish_area(strike)
	if card != null and card.card_id in EnemyActionCue.CHARGES and u.is_alive() and u.is_deployed:
		EnemyActionCue.show(c, u, EnemyActionCue.LANDED, u.cell)
