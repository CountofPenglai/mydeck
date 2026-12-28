extends Node

var _exit_code := 0

## 验证在借机打击之后、下一步移动之前，派生掉血也会截停。治疗补满不抹去掉血事实。
class FollowUp extends StatusEffect:
	func _init() -> void:
		status_id = "test_opportunity_followup"
	func on_after_strike(unit: BattleUnitState, context: Dictionary = {}) -> void:
		var c := context.controller as BattleController
		var t := context.target as BattleUnitState
		c.lose_life(unit, t, 1)
		t.set_current_health(t.get_current_health() + 1)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		FolioMotion.effects = false
	_direction()
	_ordinary()
	_side_push_and_chalice()
	_ice()
	_lethal()
	_shared_bonus()
	_opportunity()
	_guard_and_counter()
	_weapon_formula()
	await _test_scene_selection()
	if _exit_code == 0:
		print("CHARGE_LANDING: PASS")
	get_tree().quit(_exit_code)


func _fixture() -> Dictionary:
	var scenario := (load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario).duplicate(true)
	var c := BattleController.new()
	c.setup(scenario)
	c.map_data = BattleMapData.new()
	c.battle_objects.clear()
	c.surface_state = BattleSurfaceState.new()
	c.surface_state.setup(c.map_data)
	for unit in c.player_units + c.enemy_units:
		unit.is_deployed = false
	var u := c.player_units[0] as BattleUnitState
	var target := c.enemy_units[0] as BattleUnitState
	u.is_deployed = true
	target.is_deployed = true
	u.statuses.clear()
	target.statuses.clear()
	u.set_hex_cell(Vector2i(2, 4), c.map_data)
	target.set_hex_cell(Vector2i(4, 4), c.map_data)
	u.current_ap = 10
	c.current_unit = u
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	var card := (load("res://resources/cards/battle_charge.tres") as CardData).duplicate(true)
	u.hand.assign([card])
	return {"controller": c, "user": u, "target": target, "card": card, "equipment_slot": "weapon"}


func _direction() -> void:
	var f := _fixture()
	var effect := f.card.effect as ChargeCardEffect
	var c := f.controller as BattleController
	var u := f.user as BattleUnitState
	var hp: int = f.target.get_current_health()
	var rng := c.rng.state
	var near := effect.preview_charge(f, Vector2i(3, 4))
	var far := effect.preview_charge(f, Vector2i(9, 4))
	_expect(near.cells == far.cells and near.cells.has(f.target.cell), "distance follows base movement even with a near click")
	_expect(near.route.size() == 1 + u.get_move_distance(c.config), "uses base movement")
	_expect(c.rng.state == rng and u.cell == Vector2i(2, 4) and u.current_ap == 10, "preview is read only")
	_expect(not c.play_card(u, f.card, [u.cell]), "must give a direction")
	_expect(not c.play_card(u, f.card, [f.target]), "no legacy enemy + landing choice")
	_expect(u.current_ap == 10 and u.hand.has(f.card), "invalid direction spends nothing")
	_expect(c.play_card(u, f.card, [Vector2i(3, 4)], {"equipment_slot": "weapon"}), "near click plays")
	_expect(u.cell == near.path.back() and u.current_ap == 8 and f.target.get_current_health() < hp, "projected landing and damage")
	var off_axis := BattleHexCharge.aim(c, u, u.cell + Vector2i(2, 3), 4)
	_expect(off_axis.route.size() > 1 and off_axis.cells.size() >= off_axis.route.size() - 1, "arbitrary bearing")


func _ordinary() -> void:
	var f := _fixture()
	var c := f.controller as BattleController
	var u := f.user as BattleUnitState
	var ally := c.player_units[1] as BattleUnitState
	ally.is_deployed = true
	ally.set_hex_cell(Vector2i(3, 4), c.map_data)
	var line := BattleHexCharge.aim(c, u, f.target.cell, 3, u.cell, {"piercing": false})
	_expect(line.path.size() == 1 and not line.cells.has(f.target.cell), "ordinary charge stops before ally")
	ally.is_deployed = false
	f.target.set_hex_cell(Vector2i(3, 4), c.map_data)
	var hp: int = f.target.get_current_health()
	line = BattleHexCharge.aim(c, u, f.target.cell, 3, u.cell, {"piercing": false})
	BattleHexCharge.resolve(f, line)
	_expect(line.path.size() == 1 and u.cell == Vector2i(2, 4) and f.target.get_current_health() < hp, "adjacent contact without displacement")


func _side_push_and_chalice() -> void:
	var f := _fixture()
	var c := f.controller as BattleController
	var u := f.user as BattleUnitState
	var target := f.target as BattleUnitState
	target.gain_armor(100)
	var end := target.cell
	var line := BattleHexCharge.trace(c, u, 0, 2, u.cell, {"width": 3, "push": 1})
	_expect(line.path.back() == end and target.cell == end, "side push frees end cell without moving target in preview")
	BattleHexCharge.resolve(f, line)
	_expect(u.cell == end and target.cell != end, "actual landing after side push")

	f = _fixture()
	c = f.controller
	u = f.user
	target = f.target
	c.cathedral = CathedralBattle.new()
	var cup := c.spawn_battle_object(BattleObjectDefinition.Kind.LITTLE_CHALICE, Vector2i(3, 4))
	cup.owner = target
	cup.owner_faction = target.faction
	c.cathedral.cups.append(cup)
	u.clear_armor(f)
	u.set_current_health(1)
	var hp := target.get_current_health()
	line = BattleHexCharge.trace(c, u, 0, 3)
	_expect(line.path.back() == cup.cell and not line.cells.has(target.cell) and cup.is_active(), "lethal chalice cuts preview without breaking")
	BattleHexCharge.resolve(f, line)
	_expect(not cup.is_active() and not u.is_alive() and u.cell == cup.cell and target.get_current_health() == hp, "lethal chalice stops actual charge")


func _ice() -> void:
	var f := _fixture()
	var c := f.controller as BattleController
	var u := f.user as BattleUnitState
	var second := c.enemy_units[1] as BattleUnitState
	second.is_deployed = true
	second.statuses.clear()
	second.set_hex_cell(Vector2i(6, 4), c.map_data)
	for point in [Vector2i(3, 4), Vector2i(5, 4)]:
		c.surface_state.create_advanced_surface(point, BattleSurfaceState.Element.ICE, 1)
	var line: Dictionary = f.card.effect.preview_charge(f, Vector2i(3, 4))
	_expect(line.route.size() == 3 + u.get_move_distance(c.config), "ice grants two steps once")
	_expect(line.progress[f.target.cell] == 2 and line.progress[second.cell] == 4, "first contact sets bonus")
	var front := BattleDamagePreview.weapon(f, f.target)
	var back := BattleDamagePreview.weapon(f, second, 3)
	_expect(c.play_card(u, f.card, [Vector2i(3, 4)], {"equipment_slot": "weapon"}), "ice charge")
	_expect(u.cell == line.path.back() and f.target.get_current_health() == front.health and second.get_current_health() == back.health, "damage and landing match ice preview")


func _lethal() -> void:
	var f := _fixture()
	var c := f.controller as BattleController
	var u := f.user as BattleUnitState
	var first := Vector2i(3, 4)
	c.surface_state.create_advanced_surface(first, BattleSurfaceState.Element.LAVA, 1)
	u.clear_armor(f)
	u.set_current_health(1)
	var hp: int = f.target.get_current_health()
	_expect(f.card.effect.preview_charge(f, first).path.back() == first, "lethal ground trims preview")
	_expect(c.play_card(u, f.card, [first]), "charge into lava submits")
	_expect(not u.is_alive() and u.cell == first, "lethal intermediate surface stops movement")
	_expect(f.target.get_current_health() == hp, "dead charger does not strike")


func _shared_bonus() -> void:
	var f := WarriorWeaponTestFixture.create("iron_rock_pair")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var first: BattleUnitState = f.e
	var second := c.enemy_units[1] as BattleUnitState
	second.is_deployed = true
	second.set_hex_cell(Vector2i(4, 4), c.map_data)
	second.enemy_state.fixed_max_health_override = 1000
	second.enemy_state.damage_reduction = 0
	second.set_current_health(1000)
	second.statuses.clear()
	var card := load("res://resources/cards/battle_charge.tres") as CardData
	u.hand.assign([card])
	u.gain_next_strike_damage_bonus(3)
	first.add_status(BlockStatus.new())
	first.gain_armor(4)
	second.add_status(SiegeBlockStatus.new())
	var runtime := u.get_equipment_runtime_state(f.weapon)
	var events: Array[int] = []
	c.basic_attack_triggered.connect(func(event): events.append(event.strike_id))
	var context := {"controller": c, "user": u, "card": card, "equipment_slot": "weapon"}
	var a := BattleDamagePreview.weapon(context, first)
	var b := BattleDamagePreview.weapon(context, second)
	_expect(a.hits.size() == 2 and a.hits.front() == 0 and a.blocks == 0, "block only cancels the first hand")
	_expect(first.get_armor_stacks() == 4 and first.get_status("block").stacks == 1, "preview does not consume defense")
	_expect(runtime.get_counter(IronRockPairEffect.REMAINING) == 2 and u.pending_next_strike_damage_bonus == 3, "preview preserves burst")
	_expect(c.play_card(u, card, [second.cell]), "dual charge")
	_expect(events.size() == 1 and runtime.get_counter(IronRockPairEffect.REMAINING) == 1, "one event and one burst for both targets")
	_expect(a.health == first.get_current_health() and b.health == second.get_current_health() and a.armor == first.get_armor_stacks(), "per-target defense and shared bonus agree %s" % str([a.hits, b.hits, a.health, first.get_current_health(), b.health, second.get_current_health(), a.armor, first.get_armor_stacks()]))


func _weapon_formula() -> void:
	var f := _fixture()
	var u: BattleUnitState = f.user
	var t: BattleUnitState = f.target
	var card: CardData = f.card
	var weapon := EquipmentData.new()
	weapon.base_damage = 6
	weapon.damage_type = CardEnums.DamageType.FIXED
	weapon.equip_slot = EquipmentData.EquipSlot.WEAPON
	weapon.equip_category = EquipmentData.EquipCategory.TWO_HAND
	u.character_state.weapon_equipment = weapon
	u.equipment_runtime_states.clear()
	t.enemy_state.damage_reduction = 2
	t.set_current_health(20)
	t.gain_armor(4)
	var before := t.get_current_health()
	var body := card.get_description_for_context(f)
	_expect(card.get_description_for_context().contains("【3】＋武器伤害") and body.contains("【9】点武器伤害"), "library formula and current hand numbers")
	var result := BattleDamagePreview.weapon(f, t, 3)
	_expect(result.armor == 0 and result.health == before - 3, "9 damage reduced by two then four armor")
	f.controller.perform_strike_with_modifier(u, t, card, 3)
	_expect(t.get_armor_stacks() == result.armor and t.get_current_health() == result.health, "fixed component follows preview")


func _opportunity() -> void:
	for mode in ["normal", "blocked", "followup"]:
		var protect: bool = mode != "normal"
		var f := _fixture()
		var c := f.controller as BattleController
		var u := f.user as BattleUnitState
		var victim := f.target as BattleUnitState
		victim.set_hex_cell(Vector2i(3, 4), c.map_data)
		var guard := c.enemy_units[1] as BattleUnitState
		guard.is_deployed = true
		guard.set_hex_cell(Vector2i(1, 4), c.map_data)
		guard.enemy_state.enemy_data = EnemyData.new()
		guard.enemy_state.enemy_data.weapon_equipment = load("res://resources/items/heavy_greatsword.tres") as EquipmentData
		guard.statuses.clear()
		guard.add_status(OpportunityStatus.new())
		if mode == "followup":
			guard.add_status(FollowUp.new())
		c.turn_order.assign([u, guard, victim])
		if protect:
			u.gain_armor(100)
		var hp := victim.get_current_health()
		var before := u.get_current_health()
		var line: Dictionary = f.card.effect.preview_charge(f, victim.cell)
		_expect(line.cells.has(victim.cell) == protect and BattleReaction.available(c, guard, BattleReaction.OPPORTUNITY), "opportunity preview does not spend reaction")
		_expect(c.play_card(u, f.card, [victim.cell]), "charge with opportunity")
		if mode == "followup":
			_expect(victim.get_current_health() == hp and u.cell != line.path.back(), "descendant loss stops charge even when healed")
		else:
			_expect((victim.get_current_health() < hp) == protect and u.cell == line.path.back(), "interrupted charge never hits next contact")
		_expect((u.get_current_health() == before) == protect and not BattleReaction.available(c, guard, BattleReaction.OPPORTUNITY), "blocked opportunity still spent")


func _guard_and_counter() -> void:
	var f := _fixture()
	var c := f.controller as BattleController
	var u := f.user as BattleUnitState
	var victim := f.target as BattleUnitState
	var guard := c.enemy_units[1] as BattleUnitState
	victim.set_hex_cell(Vector2i(3, 4), c.map_data)
	guard.is_deployed = true
	guard.set_hex_cell(Vector2i(3, 5), c.map_data)
	guard.statuses.clear()
	guard.add_status(GuardStatus.new())
	victim.add_status(SiegeCounterStatus.new())
	u.add_status(SiegeCounterStatus.new())
	c.turn_order.assign([u, guard, victim])
	var hp := victim.get_current_health()
	var before := u.get_current_health()
	var guard_hp := guard.get_current_health()
	_expect(GuardStatus.receiver(c, u, victim, true) == guard, "single weapon attack would be guarded")
	c.push_action_frame(BattleActionFrame.create(func(): BattleHexCharge.area_strike(f, [victim], 0, "范围武器攻击")))
	_expect(victim.get_current_health() < hp and guard.get_current_health() == guard_hp, "one-target area still bypasses guard")
	_expect(u.get_current_health() < before and not BattleReaction.available(c, victim, BattleReaction.COUNTER), "area can be countered")
	_expect(BattleReaction.available(c, u, BattleReaction.COUNTER), "counter does not chain")


func _test_scene_selection() -> void:
	var scene := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	add_child(scene)
	await get_tree().process_frame
	var c := scene.controller
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	var u := c.player_units[0] as BattleUnitState
	var target := c.enemy_units[0] as BattleUnitState
	u.is_deployed = true
	target.is_deployed = true
	u.set_hex_cell(Vector2i(2, 4), c.map_data)
	target.set_hex_cell(Vector2i(4, 4), c.map_data)
	u.current_ap = 10
	c.current_unit = u
	var card := (load("res://resources/cards/battle_charge.tres") as CardData).duplicate(true)
	u.hand.append(card)
	scene.pending_card = card
	scene.pending_equipment_slot = "weapon"
	scene.input_mode = BattleScene.InputMode.CARD_TARGET
	scene._handle_card_target(target.cell, target)
	_expect(scene.input_mode != BattleScene.InputMode.CARD_LANDING and not u.hand.has(card), "real scene commits on the first click")
	scene.queue_free()
	await get_tree().process_frame

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_exit_code = 1
		push_error("CHARGE_LANDING: FAIL " + message)
