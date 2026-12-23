extends Node

## 以实际声明和支付路径覆盖猎团合作，含玩家拆掉配合后的独立步骤。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	_test_guard()
	_test_combo()
	_test_slam()
	_test_net()
	_test_projection()
	_test_slam_bonus()
	print("SUNKEN_HUNT: %d failures" % failures)
	get_tree().quit(failures)


func _fixture(two_players: bool = false) -> BattleController:
	var c := EnemyReworkFixture.create([&"drowned_hunter", &"sunken_anchor"])
	var h := c.enemy_units[0]
	var a := c.enemy_units[1]
	var t := c.player_units[0]
	if two_players:
		var other := c.player_units[1]
		other.is_deployed = true
		other.set_hex_cell(Vector2i(3, 6), c.map_data)
		c.player_units.assign([t, other])
		c.units.assign([a, h, t, other])
	else:
		c.player_units.assign([t])
		c.units.assign([a, h, t])
	a.set_hex_cell(Vector2i(4, 6), c.map_data)
	h.set_hex_cell(Vector2i(2, 4), c.map_data)
	t.set_hex_cell(Vector2i(5, 4), c.map_data)
	return c


func _choose(c: BattleController, u: BattleUnitState, id: StringName) -> void:
	c.current_unit = u
	var weights := u.enemy_state.enemy_data.move_weights
	u.enemy_state.enemy_data.move_weights = {id: 10}
	c._lock_enemy_intent(u)
	u.enemy_state.enemy_data.move_weights = weights
	_check(u.enemy_state.last_move_id == id, "declares " + id)


func _step(c: BattleController, u: BattleUnitState) -> bool:
	c.current_unit = u
	return behavior.choose_action({"controller": c}, u).action_started


func _weights(c: BattleController, u: BattleUnitState) -> Dictionary:
	var before := c.rng.state
	var result := {}
	for node in EnemyMovePlanner.candidates(c, u).children:
		result[node.node_id] = node.base_weight
	_check(before == c.rng.state, "preview consumes no randomness")
	return result


func _test_guard() -> void:
	var c := _fixture()
	var h := c.enemy_units[0]
	var a := c.enemy_units[1]
	var t := c.player_units[0]
	_check(h.get_max_health() == 24 and a.get_max_health() == 42 and a.get_strength() == 6, "elite stats")
	_check(h.get_attack_range() == 4 and h.get_attack_range("weapon") == 1, "paired modes")
	for u in c.enemy_units:
		_check(u.uses_enemy_moves() and u.hand.is_empty() and u.enemy_state.deck.is_empty() and u.enemy_state.enemy_data.moves.size() == 3, "three moves without a deck")
	t.set_hex_cell(Vector2i(5, 6), c.map_data)
	var w := _weights(c, a)
	_check(w.get(&"anchor_hold") == 10 and w.get(&"anchor_double") == 20, "one adjacent target")
	a.enemy_state.last_move_id = &"anchor_double"
	_check(_weights(c, a).get(&"anchor_double") == 10, "half after bonus")
	_choose(c, a, &"anchor_hold")
	_check(_weights(c, a).get(&"anchor_hold") == 5, "guard half")
	var before := t.get_current_health()
	_check(_step(c, a) and a.get_armor_stacks() == 5 and a.current_ap == 3, "guard 1 AP")
	_check(_step(c, a) and a.current_ap == 2 and t.get_current_health() == before - 4, "sweep 1 AP and four damage")
	c = _fixture()
	a = c.enemy_units[1]
	_choose(c, a, &"anchor_hold")
	_check(_step(c, a) and _step(c, a) and a.current_ap == 2 and a.get_armor_stacks() == 5, "guard and sweep with no one adjacent")


func _test_combo() -> void:
	var c := _fixture()
	var h := c.enemy_units[0]
	var t := c.player_units[0]
	var w := _weights(c, h)
	_check(w.get(&"hunter_cut") == 20 and w.get(&"hunter_cover") == 10 and not w.has(&"hunter_net"), "only cut and cover")
	_choose(c, h, &"hunter_cut")
	t.gain_armor(20)
	_check(_step(c, h) and t.cell == Vector2i(3, 4) and h.current_ap == 2, "pull even through armor")
	_check(_step(c, h) and h.current_ap == 0 and h.enemy_state.action_uses.get(CardIds.ENEMY_HUNTER_CUT) == 1, "inherits and cuts")
	c = _fixture()
	h = c.enemy_units[0]
	t = c.player_units[0]
	_choose(c, h, &"hunter_cut")
	_step(c, h)
	t.set_hex_cell(Vector2i(6, 4), c.map_data)
	_step(c, h)
	_check(not h.enemy_state.action_uses.has(CardIds.ENEMY_HUNTER_CUT), "missed follow-up cannot retarget")
	c = _fixture()
	var a := c.enemy_units[1]
	t = c.player_units[0]
	t.set_hex_cell(Vector2i(5, 6), c.map_data)
	_choose(c, a, &"anchor_double")
	_check(_step(c, a) and _step(c, a) and a.current_ap == 0 and a.enemy_state.action_uses.get(CardIds.ENEMY_STRIKE_MELEE) == 2, "two separately paid swings")


func _test_slam() -> void:
	var c := _fixture()
	var h := c.enemy_units[0]
	var a := c.enemy_units[1]
	var t := c.player_units[0]
	_check(SunkenHuntCoordination.declaration_order(c.enemy_units)[0] == a, "anchor declares first")
	_choose(c, a, &"anchor_slam")
	var area := SunkenHuntCoordination.get_pending_area(c, h)
	_check(not area.is_empty() and area.cells.has(t.cell), "aim at current target")
	if area.is_empty():
		return
	_check(not _weights(c, a).has(&"anchor_slam"), "no immediate repeat")
	t.set_hex_cell(Vector2i(10, 4), c.map_data)
	var hp := t.get_current_health()
	_check(EnemyIntentPresentation.area_warnings(c)[0].center == area.center, "announced area fixed")
	_check(_step(c, a) and a.current_ap == 1 and t.get_current_health() == hp, "empty slam still costs three")
	_check(SunkenHuntCoordination.get_pending_area(c, h).is_empty(), "no cooperation with resolved area")
	_check(_step(c, a) and a.current_ap == 0 and a.get_armor_stacks() == 5, "independent guard")
	_check(not _step(c, a) and a.cell == Vector2i(4, 6), "stand after slam")


func _test_net() -> void:
	var c := _fixture()
	var h := c.enemy_units[0]
	var a := c.enemy_units[1]
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(4, 4), c.map_data)
	_choose(c, a, &"anchor_slam")
	t.set_hex_cell(Vector2i(6, 4), c.map_data)
	# 制定时按下一回合恢复的移动距离估计。不能走位时才只剩射击和入围。
	h.movement_spent = h.get_move_distance(c.config)
	var mobile := _weights(c, h)
	_check(mobile.get(&"hunter_cut") == 20 and mobile.get(&"hunter_net") == 30 and mobile.get(&"hunter_cover") == 10, "refreshed movement enables all three")
	h.add_status(RangerRootedStatus.new())
	var w := _weights(c, h)
	_check(w.get(&"hunter_net") == 30 and w.get(&"hunter_cover") == 10 and not w.has(&"hunter_cut"), "four cells while rooted yields one-quarter shot")
	_choose(c, h, &"hunter_net")
	_check(_step(c, h) and t.cell == Vector2i(4, 4), "drag outsider into public area")
	_check(_step(c, h) and h.get_armor_stacks() == 5 and h.current_ap == 1, "parry follows net")
	_check(not _weights(c, h).has(&"hunter_net"), "inside target not an outsider")
	c = _fixture()
	h = c.enemy_units[0]
	a = c.enemy_units[1]
	t = c.player_units[0]
	t.set_hex_cell(Vector2i(4, 4), c.map_data)
	_choose(c, a, &"anchor_slam")
	t.set_hex_cell(Vector2i(6, 4), c.map_data)
	_choose(c, h, &"hunter_net")
	a.set_current_health(0)
	_check(_step(c, h) and not h.enemy_state.action_uses.has(CardIds.ENEMY_HUNTER_PULL) and h.get_armor_stacks() == 5, "partner gone, skip hook and keep independent parry")


func _test_slam_bonus() -> void:
	var c := _fixture()
	var h := c.enemy_units[0]
	var a := c.enemy_units[1]
	var t := c.player_units[0]
	# 猎手可将圈外目标送入中心附近，但不能把自己的站位提前平移。
	t.set_hex_cell(Vector2i(6, 4), c.map_data)
	var center := Vector2i(4, 4)
	_check(SunkenHuntCoordination.preview(c, a, [center]).bonus == 10, "ally can pull outsider")
	h.set_hex_cell(Vector2i(1, 4), c.map_data)
	_check(SunkenHuntCoordination.preview(c, a, [center]).bonus == 0, "no credit for prospective hunter movement")
	c = _fixture(true)
	a = c.enemy_units[1]
	c.enemy_units[0].set_current_health(0)
	c.player_units[0].set_hex_cell(Vector2i(5, 6), c.map_data)
	var weights := _weights(c, a)
	_check(weights.get(&"anchor_hold") == 20 and weights.get(&"anchor_slam") == 20, "two adjacent opponents without a partner")


func _test_projection() -> void:
	var c := _fixture()
	var h := c.enemy_units[0]
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(5, 3), c.map_data)
	var predicted := BattleForcedMovement.projected_pull(c, t, h.cell, 2, h)
	c.force_move_toward(t, h.cell, 2, h)
	_check(t.cell == predicted, "off-axis pull matches real steps")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("SUNKEN_HUNT: FAIL " + label)
