extends Node

const K := SiegeOrders.K
const H := SiegeOrders.H
const S := SiegeOrders.S
const B := SiegeOrders.B
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_team()
	for role in [K, S, &""]:
		_execution(role)
	_breach()
	_fire()
	_after_target_lost()
	_forecasts()
	_solo()
	_block()
	print("SERGEANT: %d failures" % failures)
	get_tree().quit(failures)


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("SERGEANT: FAIL " + label)


func _scene(ids: Array[StringName]) -> BattleController:
	var c := EnemyReworkFixture.create(ids, 2)
	var target := c.player_units[0]
	c.player_units.assign([target])
	c.units.assign([target])
	c.units.append_array(c.enemy_units)
	ChapterTwoEnemyRules.on_battle_started(c)
	c._rebuild_turn_order()
	return c


func _order(c: BattleController, key: StringName) -> SiegeOrder:
	var members := SiegeOrders.team(c)
	var o := SiegeStrategy.prepare(c, members, key)
	for role in members:
		var unit: BattleUnitState = members[role]
		SiegeOrders.assign(c, unit, o if role in [K, o.recipient] else SiegeStrategy.independent(c, unit))
	c.battle_round = 1
	c._rebuild_turn_order()
	return o


func _team() -> void:
	var c := _scene([K, H, S, B])
	var leader := c.current_unit
	c._lock_all_enemy_intents()
	var original := leader.enemy_state.intent_plan
	var mate: BattleUnitState = SiegeOrders.team(c)[original.order.recipient]
	_expect(mate.enemy_state.intent_plan.order == original.order, "shared preview")
	_expect(c.enemy_units[1].get_armor_stacks() == 0, "hammer has no starting armor")
	c.battle_round = 1
	for i in 3:
		c._lock_enemy_intent(c.enemy_units[i])
	_expect(leader.enemy_state.intent_plan == original, "wait until everyone finishes")
	c._lock_enemy_intent(c.enemy_units[3])
	_expect(leader.enemy_state.intent_plan.round_locked == 2, "next round")
	for id in SiegeStrategy.ORDERS:
		var o := _order(c, id)
		_expect(c.turn_order[c.turn_order.find(leader) + 1] == SiegeOrders.team(c)[o.recipient], "adjacent initiative " + id)


## 直接跑两人的回合，而非顺序调用卡牌效果。若交棒重复启动回合，回合数和实际付款记录都会出错。
func _execution(stunned: StringName) -> void:
	var c := _scene([K, S])
	var leader := c.current_unit
	var guard := c.enemy_units[1]
	var player := c.player_units[0]
	player.gain_armor(50, {"controller": c})
	_order(c, &"siege_execution")
	if not stunned.is_empty():
		var stun := StunStatus.new()
		stun.stacks = 4
		SiegeOrders.team(c)[stunned].add_status(stun)
	c.turn_order.assign([leader, guard, player])
	c.current_turn_index = 0
	c.turn_flow_state = BattleController.TurnFlowState.START_PENDING
	BattleTurnPhaseService.begin_turn(c, leader)
	var key := " skip=" + str(stunned)
	_expect(c.current_unit == player and c.suspended_actor == null, "resume initiative" + key)
	_expect(leader.turn_serial == 1 and guard.turn_serial == 1, "one turn each" + key)
	for id in [CardIds.ENEMY_SIEGE_HAND, CardIds.ENEMY_SIEGE_THROAT]:
		_expect(leader.enemy_state.action_uses.get(id, 0) == int(stunned != K), "leader pays once " + id + key)
	for id in [CardIds.ENEMY_SIEGE_LEFT, CardIds.ENEMY_SIEGE_RIGHT]:
		_expect(guard.enemy_state.action_uses.get(id, 0) == int(stunned != S), "guard pays once " + id + key)
	_expect(player.has_status("slow") == (stunned != S), "shield slow" + key)


func _act(c: BattleController, unit: BattleUnitState) -> void:
	c.current_unit = unit
	for i in 5:
		if not behavior.choose_action({"controller": c}, unit).action_started:
			return
	_expect(false, "unbounded actions")


func _breach() -> void:
	var c := _scene([K, H])
	var h := c.enemy_units[1]
	var o := _order(c, &"siege_breach")
	_expect(not o.route.is_empty(), "public hammer route")
	h.set_hex_cell(Vector2i(4, 5), c.map_data)
	_act(c, h)
	_expect(h.current_ap == 4 and h.cell == Vector2i(4, 5), "cannot rotate a fixed lane after displacement")
	var solo := _scene([K])
	_order(solo, &"siege_breach")
	_act(solo, solo.current_unit)
	_expect(solo.current_unit.enemy_state.action_uses.has(CardIds.ENEMY_SIEGE_BREACH), "leader keeps sweep without hammer")


func _fire() -> void:
	var c := _scene([K, B])
	var o := _order(c, &"siege_earth")
	_expect(o.centers.size() == 2 and c.map_data.get_distance(o.centers[0], o.centers[1]) >= 3, "separate bomb centers")
	var t := c.player_units[0]
	var hp := t.get_current_health()
	_act(c, c.enemy_units[1])
	_expect(hp - t.get_current_health() == 10, "two direct hits and fire generation, damage=" + str(hp - t.get_current_health()))
	_expect(c.enemy_units[1].current_ap == 0, "volley paid once")


func _after_target_lost() -> void:
	var c := _scene([K, B])
	var o := _order(c, &"siege_earth")
	var bomber := c.enemy_units[1]
	bomber.set_hex_cell(Vector2i(1, 4), c.map_data)
	o.centers.assign([Vector2i(9, 4), Vector2i(6, 4)])
	o.target = -1
	_act(c, bomber)
	for site in o.centers:
		_expect(c.surface_state.has_base(site, BattleSurfaceState.Element.FIRE), "reach fixed bomb after losing marked target " + str(site))


func _forecasts() -> void:
	var c := _scene([K, S])
	var leader := c.current_unit
	var guard := c.enemy_units[1]
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(5, 4), c.map_data)
	var order := _order(c, &"siege_execution")
	var alerts := EnemyIntentPresentation.area_warnings(c)
	for u in [leader, guard]:
		for step in u.enemy_state.intent_plan.declarations:
			if step.card_id == CardIds.ENEMY_SIEGE_THROAT:
				continue
			var rows := alerts.filter(func(row): return row.owner == u and row.label == step.card_label)
			_expect(rows.size() == 1 and rows[0].tracking and rows[0].cells.size() > 1, "tracked sector " + step.card_label)
			if not rows.is_empty():
				var card := CardRegistry.get_card(step.card_id)
				var targets := card.get_target_declaration({"controller": c, "user": u, "card": card})
				_expect(targets.has(t) == rows[0].cells.has(t.cell), "response follows footprint " + step.card_label)
	_expect(order.sweep_direction == -1, "preview cannot fix the second swing")
	_order(c, &"siege_earth")
	var earth := EnemyIntentPresentation.area_warnings(c).filter(func(row): return row.owner == leader)
	_expect(earth.size() == 1 and earth[0].cells.has(t.cell) and earth[0].tracking, "stomp forecast")
	var sites := leader.enemy_state.intent_plan.order.centers.duplicate()
	t.set_hex_cell(Vector2i(1, 3), c.map_data)
	var updated := EnemyIntentPresentation.area_warnings(c).filter(func(row): return row.owner == leader)
	_expect(updated[0].target == t and updated[0].cells.has(t.cell) and updated[0].cells != earth[0].cells, "stomp follows the named player")
	_expect(leader.enemy_state.intent_plan.order.centers == sites, "fixed bombs stay fixed")


func _solo() -> void:
	for role in [S, H, B]:
		var c := _scene([role])
		c._lock_all_enemy_intents()
		var u := c.current_unit
		_expect(u.enemy_state.intent_plan.move != null, "survivor " + role)
		_act(c, u)
		_expect(not u.enemy_state.action_uses.is_empty(), "survivor can act " + role)
		if role == H:
			_expect(SiegeStrategy.independent(c, u).id == &"siege_slam", "alternate after shoulder")


func _block() -> void:
	var c := _scene([S])
	var guard := c.current_unit
	var player := c.player_units[0]
	var block := guard.get_status("siege_block") as SiegeBlockStatus
	var preview := BattleDamagePreview.weapon({"controller": c, "user": player}, guard)
	_expect(block.spent_round < 0, "preview does not use block")
	c.perform_strike(player, guard)
	_expect(guard.get_current_health() == preview.health, "predicted reduction")
	var before := guard.get_current_health()
	c.perform_strike(player, guard)
	_expect(before - guard.get_current_health() > guard.get_max_health() - before, "second hit unguarded")
