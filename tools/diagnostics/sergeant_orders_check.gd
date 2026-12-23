extends Node

## 按公开招式驱动实际执行，验证受击归属、声明间隔、武器切换与真实费用。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _weights(c: BattleController) -> Dictionary:
	var before := c.rng.state
	var weights := {}
	for node in EnemyMovePlanner.candidates(c, c.current_unit).children:
		weights[node.node_id] = node.base_weight
	_expect(c.rng.state == before, "read-only decision")
	return weights


func _declare(c: BattleController, key: StringName) -> void:
	var u := c.current_unit
	var data := u.enemy_state.enemy_data
	var weights := data.move_weights
	data.move_weights = {key: 10}
	c._lock_enemy_intent(u)
	data.move_weights = weights
	_expect(u.enemy_state.last_move_id == key, "declaration " + key)


func _step(c: BattleController) -> bool:
	return behavior.choose_action({"controller": c}, c.current_unit).action_started


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("BASTION: FAIL " + label)


func _new(ids: Array[StringName], distance := 1) -> BattleController:
	var c := EnemyReworkFixture.create(ids, 2)
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(3 + distance, 4), c.map_data)
	c.player_units.assign([t])
	c.units.assign([t])
	c.units.append_array(c.enemy_units)
	c._rebuild_turn_order()
	return c


const S := SiegeStrategy.S
const H := SiegeStrategy.H
const K := SiegeStrategy.K


func _ready() -> void:
	_declare_team()
	_jump(false)
	_jump(true)
	_flank()
	_recall()
	_shield_budget()
	_casualties()
	_teams()
	print("SERGEANT: %d failures" % failures)
	get_tree().quit(failures)


func _scene(cursed := false) -> BattleController:
	var c := _new([S, K, H], 2)
	c.enemy_units[1].set_hex_cell(Vector2i(3,4), c.map_data)
	c.enemy_units[0].set_hex_cell(Vector2i(3,3), c.map_data)
	c.enemy_units[2].set_hex_cell(Vector2i(3,5), c.map_data)
	if cursed:
		var state := c.enemy_units[1].enemy_state
		state.battle_curse_id = "blood"
		EnemyCurseRules.install(state)
	ChapterTwoEnemyRules.on_battle_started(c)
	return c


func _use(c: BattleController, i: int) -> bool:
	c.current_unit = c.enemy_units[i]
	return _step(c)


func _order(c: BattleController, key: StringName) -> SiegeOrder:
	for o in SiegeStrategy.coordinated(c, SiegeOrders.team(c)):
		if o.id == key:
			for t in c.enemy_units:
				SiegeOrders.assign(c, t, o)
			c.battle_round = 1
			return o
	_expect(false, "missing order " + key)
	return null


func _declare_team() -> void:
	var c := _scene()
	var s := c.enemy_units[0]
	var k := c.enemy_units[1]
	var h := c.enemy_units[2]
	_expect(s.get_max_health() == 26 and k.get_max_health() == 44 and h.get_max_health() == 28 and h.get_armor_stacks() == 10, "stats")
	_expect(c.turn_order.find(s) < c.turn_order.find(k) and c.turn_order.find(k) < c.turn_order.find(h), "fixed order")
	_expect(k.get_damage_reduction() == 0, "no old reduction")
	c._lock_all_enemy_intents()
	var original := k.enemy_state.intent_plan
	var rng := c.rng.state
	_expect(s.enemy_state.intent_plan.order == original.order and h.enemy_state.intent_plan.order == original.order and original.order != null, "one shared choice")
	c.battle_round = 1
	c._lock_enemy_intent(s)
	c._lock_enemy_intent(k)
	_expect(k.enemy_state.intent_plan == original and rng == c.rng.state, "wait for hammer")
	c._lock_enemy_intent(h)
	_expect(k.enemy_state.intent_plan != original and k.enemy_state.intent_plan.round_locked == 2, "next round")


func _jump(occupied: bool) -> void:
	var c := _scene()
	var t := c.player_units[0]
	if not occupied:
		t.set_hex_cell(Vector2i(7,4), c.map_data)
	var o := _order(c, &"clear")
	if o == null:
		return
	var s := c.enemy_units[0]
	var h := c.enemy_units[2]
	var hp := t.get_current_health()
	_expect(not EnemyIntentPresentation.area_warnings(c).is_empty(), "jump warnings")
	_use(c,0)
	_step(c)
	if occupied:
		_expect(o.shield == t.cell and not s.enemy_state.runtime_state.has("braced"), "block shield")
		_expect(_use(c,1) and hp - t.get_current_health() == 7, "halberd")
		_expect(_use(c,2) and hp - t.get_current_health() == 13 and h.cell_distance_to(t) == 1, "small jump + assist")
	else:
		_expect(s.cell == o.shield and s.enemy_state.runtime_state.get("braced") == 1 and s.current_ap <= 2, "walk and brace")
		_expect(_use(c,2) and h.cell == o.landing and hp - t.get_current_health() == 12, "big jump on declared cells")


func _flank() -> void:
	var c := _scene()
	var t := c.player_units[0]
	var hp := t.get_current_health()
	var o := _order(c, &"flank")
	if o == null:
		return
	_expect(_use(c,1) and c.current_unit.cell == o.landing and hp - t.get_current_health() == 7, "charge")
	_expect(_use(c,2) and _step(c) and hp - t.get_current_health() == 18, "1+2 AP")
	c = _scene()
	o = _order(c, &"flank")
	var h := c.enemy_units[2]
	h.current_ap = 1
	_expect(_use(c,2) and h.current_ap == 0 and not _step(c) and h.cell_distance_to(c.player_units[0]) == 1, "cannot borrow AP")


func _recall() -> void:
	var c := _scene()
	var s := c.enemy_units[0]
	var h := c.enemy_units[2]
	var t := c.player_units[0]
	h.set_hex_cell(Vector2i(8,4), c.map_data)
	var o := _order(c, &"recall")
	if o != null:
		_use(c,0)
		_step(c)
		_expect(s.get_armor_stacks() == 6 and s.has_status("guard"), "guard on gathering")
		ChapterTwoEnemyRules.on_turn_started(c,s)
		_expect(not s.has_status("guard"), "guard expired")
	t.set_hex_cell(Vector2i(7,4), c.map_data)
	var hp := t.get_current_health()
	var path: Array[Vector2i] = [h.cell, t.cell, Vector2i(6,4)]
	var predicted := BattleShoulderAside.landing(c, h.cell, t.cell, s.cell)
	c.push_action_frame(BattleActionFrame.create(func(): BattleShoulderAside.follow(c,h,path,s.cell,2), [], 0, "突围"))
	_expect(h.cell == path[2] and t.cell == predicted and hp - t.get_current_health() == 2, "shoulder aside")


func _shield_budget() -> void:
	for key in [&"siege_brace", &"siege_cover"]:
		var c := _scene()
		var s := c.enemy_units[0]
		c.config = c.config.duplicate() as BattleConfig
		c.config.base_movement = 2
		c.config.agility_per_move_cell = 0
		var goal := Vector2i(6, 3)
		var order := SiegeOrder.new(&"test", 1, {S: key})
		order.gather = goal
		order.shield = goal
		SiegeOrders.assign(c, s, order)
		c.surface_state.set_terrain(goal, BattleSurfaceState.Terrain.ABYSS)
		_expect(_use(c, 0) and s.cell != goal and s.current_ap == 4, "shield leaves AP for abyss surcharge " + str(key))
		if key == &"siege_cover":
			_expect(_step(c) and s.has_status("guard"), "cover at affordable landing")
		else:
			_expect(not _step(c) and not s.enemy_state.runtime_state.has("braced"), "brace cannot move off declared cell")


func _casualties() -> void:
	var c := _scene(true)
	var k := c.enemy_units[1]
	var o := _order(c, &"clear")
	var regular := k.enemy_state.intent_plan
	c.push_action_frame(BattleActionFrame.create(func():
		c.lose_life(null,c.enemy_units[0],26)
		c.lose_life(null,c.enemy_units[2],28), [], 0, "两人阵亡"))
	var status := k.get_status("last_order") as LastOrderStatus
	_expect(status != null and status.pending and regular.order == o and k.enemy_state.intent_plan == regular, "arm once, no rewrite")
	status.on_turn_start(k, {"controller": c})
	_expect(k.enemy_state.regular_plan == regular and _use(c,1) and k.current_ap == 4, "extra 0 AP curse")
	_expect(not k.has_status("last_order") and _step(c) and k.enemy_state.intent_plan == regular and k.current_ap == 2, "restore order")
	_expect(k.enemy_state.action_uses.get(CardIds.CURSE_INDUSTRY_BLOOD,0) == 1, "one successful curse")


func _teams() -> void:
	var solo := _new([H])
	var o := SiegeOrder.new(&"fury", 0, {})
	var t := solo.player_units[0]
	_expect(SiegeGeometry.prepare_jump(solo, o, null, solo.current_unit, t), "solo hammer can jump beside player")
	_expect(solo.get_unit_at_cell(o.landing) == null and o.smash.has(t.cell), "empty landing, strike on player")
	for ids in [[S,H],[K,H],[S,K],[S],[K],[H]]:
		var keys: Array[StringName] = []
		keys.assign(ids)
		var c := _new(keys)
		c._lock_all_enemy_intents()
		for u in c.enemy_units:
			_expect(u.enemy_state.intent_plan.move != null, "survivor plan " + str(keys))
