extends Node

## 用真实 AI 声明、提交和付款验证整套普通施咒。固定目标与地图，排除开局随机站位。
var failures := 0
var behavior := TacticalEnemyBehavior.new()


func _ready() -> void:
	for key in ["blood", "cripple", "possession", "unrest", "drowning", "isolation", "scale"] + BattleMiracleRules.IDS:
		_cast(key)
	for id in BattleMiracleRules.IDS:
		_player_miracle(id)
		var fixture := _new(id)
		var m := fixture.current_unit.enemy_state.curse_move
		var card := CardRegistry.get_card(StringName(m.action_ids[0]))
		for u in [fixture.current_unit, fixture.player_units[0]]:
			var ctx := {"user": u, "controller": fixture, "card": card}
			u.set_current_health(3)
			_expect(not card.effect.can_pay_play_cost(ctx), "miracle cannot spend last 3 HP " + id)
			u.set_current_health(4)
			_expect(card.effect.can_pay_play_cost(ctx), "miracle payable at 4 HP " + id)
	_interrupt()
	_anchor()
	var c := _new("ascension")
	_declare(c, &"curse_ascension")
	var u := c.current_unit
	u.set_hex_cell(Vector2i(3, 5), c.map_data)
	_step(c)
	_expect(EnemyMoveAuthority.available(u, CardIds.CURSE_INDUSTRY_ASCENSION), "no new route after displacement")
	print("ORDINARY_CURSE: %d failures" % failures)
	get_tree().quit(failures)


func _new(key: String, id := &"phalanx") -> BattleController:
	var c := EnemyReworkFixture.create([id])
	var t := c.player_units[0]
	t.set_hex_cell(Vector2i(4, 4), c.map_data)
	c.player_units.assign([t])
	c.units.assign([t, c.current_unit])
	var state := c.current_unit.enemy_state
	state.battle_curse_id = key
	EnemyCurseRules.install(state)
	EnemyCurseRules.install(state)
	_expect(state.enemy_data.moves.count(state.curse_move) == 1, "unique " + key)
	return c


## 直接指定一份施咒声明，隔离鸣钟本身的伤害。组合时序另外走真实制定流程。
func _declare(c: BattleController, key: StringName) -> void:
	var u := c.current_unit
	var move := u.enemy_state.curse_move
	_expect(move.move_id == key, "configured " + key)
	u.enemy_state.intent_plan = EnemyMovePlanner.commit(c, u, move, 1)
	if move.warning_kind == EnemyIntentDeclaration.TargetKind.AREA:
		EnemyCurseRules.publish(c, u, u.enemy_state.intent_plan.declarations[0], move)


func _step(c: BattleController) -> bool:
	return behavior.choose_action({"controller": c}, c.current_unit).action_started


func _cast(key: String) -> void:
	var c := _new(key)
	var t := c.player_units[0]
	var u := c.current_unit
	var state := u.enemy_state
	var move := state.curse_move
	var id := move.move_id
	var hp := t.get_current_health()
	var armor := u.get_armor_stacks()
	u.set_current_health(u.get_max_health() - 10)
	var before := u.get_current_health()
	_expect(not EnemyMovePlanner.candidates(c, u).children.any(func(node): return node.node_id == id), "no independent casting " + key)
	_declare(c, id)
	var d := state.intent_plan.declarations[0]
	if move.warning_kind == EnemyIntentDeclaration.TargetKind.AREA:
		_expect(d.warning_cells.has(t.cell), "red preview " + key)
	_expect(_step(c), "cast " + key)
	_expect(u.hand.is_empty() and not EnemyMoveAuthority.available(u, d.card_id), "single payment " + key)
	var next := _echo(c, u)
	_expect(next.declarations.size() == 1, "no second use " + key)
	var damage := hp - t.get_current_health()
	match key:
		"blood":
			_expect(damage == 12 and u.get_current_health() == before + 7, "blood payment and healing")
		"cripple":
			# 此处与施咒者相邻，牵引第一步就会触发双方各 4 点的角色碰撞。
			_expect(damage == 14 and u.get_current_health() == before - 4 and t.has_status("ranger_rooted"), "adjacent pull collides and roots")
		"possession":
			_expect(damage == t.get_attack() + 6, "possession self")
		"unrest":
			_expect(u.get_current_health() == before - floori(before * 0.5) and u.get_status("tenacity").stacks == 2 and damage == 0, "unrest")
		"drowning":
			_expect(t.has_status("stun") and t.get_status("stun").stacks == 2, "stun")
		"isolation":
			_expect(damage == 18, "isolated")
		"scale":
			_expect(u.get_armor_stacks() == armor + 15 and u.get_status_damage_reduction() == 3, "scale")
		"martyrdom":
			_expect(u.get_armor_stacks() == armor + 6 and u.get_current_health() == before - 3, "shield")
		"alms":
			_expect(damage == 4 and u.get_current_health() == before + 1, "chalice")
		"ascension":
			_expect(damage == 8 and u.get_current_health() == before - 3 and u.voluntary_steps == 6, "wing " + str([damage, u.cell, before - u.get_current_health()]))
		"judgment":
			_expect(damage == 6 and u.get_current_health() == before - 3, "sword")


# 通过玩家实际的业牌付款，核对同一套奇迹在不同阵营下的作用对象。
func _player_miracle(key: String) -> void:
	var c := EnemyReworkFixture.create([&"phalanx", &"phalanx"])
	var u := c.player_units[0]
	var ally := c.player_units[1]
	var a := c.enemy_units[0]
	var b := c.enemy_units[1]
	c.current_unit = u
	u.current_ap = 0
	ally.is_deployed = true
	ally.set_hex_cell(Vector2i(6, 6), c.map_data)
	ally.set_current_health(ally.get_max_health() - 10)
	b.set_current_health(b.get_max_health() / 2)
	var targets := []
	if key == "judgment":
		targets.append(a.cell)
	elif key == "ascension":
		# 给三格宽的侧翼也留足六步，原起点第六步左侧已经越界。
		var edge := BattleHexCharge.trace(c, u, 3, 6, u.cell, BattleMiracleRules._wing_options())
		_expect(edge.route.size() == 6 and edge.cells.has(a.cell) and edge.cells.has(b.cell), "wide charge stops before flank crosses boundary")
		u.set_hex_cell(Vector2i(8, 4), c.map_data)
		targets.append(Vector2i(7, 4))
	u.character_state.acquire_curse(CurseCatalog.find(key))
	var card := u.character_state.create_industry_cards().back() as CardData
	u.hand.append(card)
	u.set_current_health(3)
	_expect(not c.play_card(u, card, targets) and u.hand.has(card), "reject lethal cost " + key)
	u.set_current_health(4)
	var hp := [a.get_current_health(), b.get_current_health(), ally.get_current_health()]
	_expect(c.play_card(u, card, targets) and u.current_ap == 0 and u.curse_zone.size() == 1, "player casts " + key)
	var hit := [hp[0] - a.get_current_health(), hp[1] - b.get_current_health()]
	match key:
		"martyrdom":
			_expect(u.get_armor_stacks() == 6 and ally.get_armor_stacks() == 6 and u.get_current_health() == 1, "shield without stealing armor")
		"alms":
			_expect(hit == [4, 4] and u.get_current_health() == 9 and ally.get_current_health() == hp[2] + 6, "life steal and heal another")
		"ascension":
			_expect(hit == [8, 8] and u.voluntary_steps == 6, "six steps and both lanes hit %s" % str([hit, u.voluntary_steps, u.cell]))
		"judgment":
			_expect(hit == [6, 10], "each target checks half health separately")


func _echo(c: BattleController, u: BattleUnitState) -> EnemyIntentPlan:
	for move in u.enemy_state.enemy_data.moves:
		if move.move_id == &"phalanx_echo":
			return EnemyMovePlanner.commit(c, u, move, 1)
	return null


func _interrupt() -> void:
	var c := _new("blood")
	var u := c.current_unit
	var state := u.enemy_state
	state.intent_plan = _echo(c, u)
	_expect(state.intent_plan.declarations.size() == 2 and state.intent_plan.declarations[1].card_id == CardIds.CURSE_INDUSTRY_BLOOD, "bell then curse")
	u.current_ap = 0
	_step(c)
	_expect(EnemyMoveAuthority.available(u, CardIds.CURSE_INDUSTRY_BLOOD), "interrupted bell cannot cast")
	_declare(c, &"curse_blood")
	u.set_current_health(5)
	u.current_ap = 4
	_step(c)
	_expect(EnemyMoveAuthority.available(u, CardIds.CURSE_INDUSTRY_BLOOD), "no charge on failed cost")


func _anchor() -> void:
	var c := EnemyReworkFixture.create([&"sunken_anchor"])
	var state := c.current_unit.enemy_state
	AdventureBattleDangerService.apply_enemy(state, {"chapter": 1, "empowered_slot": 0, "curse_id": "scale"}, 0)
	EnemyCurseRules.install(state)
	_expect(state.curse_move == null and state.battle_curse_id == "scale" and state.curse_health_bonus == 6 and state.curse_damage_bonus == 1, "passive curse keeps stats and reward")
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var found := false
	for i in 128:
		_expect(AdventureCursePool.draw(1 + i % 2, rng, true) != "unrest", "elite pool excludes unrest")
		if AdventureCursePool.draw(1, rng) == "unrest":
			found = true
	_expect(found, "ordinary pool retains unrest")


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("ORDINARY_CURSE: FAIL " + label)
