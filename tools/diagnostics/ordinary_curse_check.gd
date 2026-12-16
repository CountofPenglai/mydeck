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
	_expect(_weights(c).get(id) == 10, "weight " + key)
	_declare(c, id)
	var d := state.intent_plan.declarations[0]
	if move.warning_kind == EnemyIntentDeclaration.TargetKind.AREA:
		_expect(d.warning_cells.has(t.cell), "red preview " + key)
	_expect(_step(c), "cast " + key)
	_expect(u.hand.is_empty() and not EnemyMoveAuthority.available(u, d.card_id), "single payment " + key)
	_expect(not _weights(c).has(id), "no second use " + key)
	var damage := hp - t.get_current_health()
	match key:
		"blood":
			_expect(damage == 12 and u.get_current_health() == before + 7, "blood payment and healing")
		"cripple":
			_expect(damage == 10 and t.has_status("ranger_rooted"), "pull and root")
		"possession":
			_expect(damage == t.get_attack() + 6, "possession self")
		"unrest":
			_expect(u.get_current_health() == 1 and u.has_status("tenacity") and damage > 0, "unrest")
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
			_expect(damage == 8 and u.get_current_health() == before - 3 and u.voluntary_steps <= 3, "wing " + str([damage, u.cell, before - u.get_current_health()]))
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
		targets.append(Vector2i(5, 4))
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
			_expect(hit == [8, 8] and u.voluntary_steps == 6, "six steps and both lanes hit")
		"judgment":
			_expect(hit == [6, 10], "each target checks half health separately")


func _interrupt() -> void:
	var c := _new("blood")
	var u := c.current_unit
	var state := u.enemy_state
	EnemyCurseRules.record(u, EnemyMoveDefinition.new())
	_expect(_weights(c).get(&"curse_blood") == 20, "accumulate")
	_declare(c, &"curse_blood")
	_expect(state.curse_weight == 10, "reset on declare")
	u.set_current_health(5)
	_step(c)
	_expect(EnemyMoveAuthority.available(u, CardIds.CURSE_INDUSTRY_BLOOD), "no charge on failed cost")
	_expect(not _weights(c).has(&"curse_blood"), "cannot plan lethal cost")


func _anchor() -> void:
	var c := _new("scale", &"sunken_anchor")
	var u := c.current_unit
	var armor := u.get_armor_stacks()
	_declare(c, &"curse_scale")
	for i in 3:
		if not _step(c):
			break
		if u.get_armor_stacks() >= armor + 20:
			break
	_expect(u.get_armor_stacks() == armor + 20 and u.current_ap == 3, "anchor follow up")


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("ORDINARY_CURSE: FAIL " + label)
