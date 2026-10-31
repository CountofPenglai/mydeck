extends Node

var failures := 0

func _ready() -> void:
	var c := BattleController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres"))
	c.map_data = BattleMapData.new()
	c.battle_objects.clear()
	c.surface_state = BattleSurfaceState.new()
	c.surface_state.setup(c.map_data)
	for unit in c.units:
		unit.is_deployed = false
	var owner := c.enemy_units[0]
	var player := c.player_units[0]
	owner.enemy_state = ChapterOneEnemyCatalog.create_enemy(&"kraken", 17)
	owner.is_deployed = true
	player.is_deployed = true
	owner.set_hex_cell(Vector2i(1, 4), c.map_data)
	player.set_hex_cell(Vector2i(6, 4), c.map_data)
	var arm := c.spawn_battle_object(BattleObjectDefinition.Kind.KRAKEN_ARM, Vector2i(5, 4))
	arm.owner = owner
	arm.owner_faction = owner.faction
	arm.combat_tags = ["enemy", "minion"]
	_check(not arm.is_trap and c.get_hostile_target_candidates(player).has(arm), "enemy object is hostile without trap semantics")
	_check(not c.get_hostile_target_candidates(owner).has(arm), "own arm is not hostile")
	_check(arm.blocks_movement() and not arm.blocks_line_of_sight(), "arm obstacle properties")
	_check(not BattleMinionRules.blocks_victory(arm) and BattleMinionRules.blocks_victory(owner), "minions do not block victory")
	_check(BattleAttackCoverage.get_cells(c, owner).has(player.cell), "arm extends coverage")
	_check(not BattleAttackCoverage.get_cells(c, owner, {"body_only": true}).has(player.cell), "body-only radius does not extend")
	c.phase = BattleController.Phase.BATTLE
	c.current_unit = owner
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	var card := CardRegistry.get_card(CardIds.ENEMY_STRIKE_MELEE)
	_check(c.can_preview_card_targets(owner, card, [player]), "card preview uses coverage")
	c.apply_object_damage(player, arm, 100, "test")
	_check(not arm.is_targetable() and not c.get_hostile_target_candidates(player).has(arm), "destroyed arms leave target set")
	_check(not BattleAttackCoverage.get_cells(c, owner).has(player.cell), "destruction immediately removes coverage")
	owner.combat_tags.append("minion")
	_check(not BattleMinionRules.blocks_victory(owner), "unit minion uses same victory policy")
	print("ENEMY_MINION_OBJECTS: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(failures)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("ENEMY_MINION_OBJECTS: FAIL " + label)
