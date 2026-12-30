extends Node

const E := BattleSurfaceState.Element
const K := CardEnums.DamageKind
var failures := 0


func _ready() -> void:
	_catalog()
	_map_elements()
	_surfaces()
	_search()
	_rockfall()
	_rain()
	_trees()
	_wall()
	print("DRUID_ELEMENT_EXPANSION: ", failures, " failures")
	get_tree().quit(int(failures > 0))


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("DRUID_ELEMENT_EXPANSION: " + message)


func _fixture(id: String, inverse := false) -> Dictionary:
	var f := DruidExpansionFixture.make(id, inverse)
	f.c.battle_objects.clear()
	f.c.surface_state.clear()
	f.c.battle_round = 1
	for unit in f.c.units:
		if unit != f.u and unit != f.enemy:
			unit.is_deployed = false
	return f


func _catalog() -> void:
	var catalog = load("res://resources/card_catalog.tres")
	var rewards = load("res://resources/adventure_reward_catalog.tres")
	for id in [CardIds.DRUID_TWILIGHT_SONG, CardIds.DRUID_RAMPART, CardIds.DRUID_RAIN, CardIds.DRUID_TWIN_TREES]:
		var card := CardRegistry.get_card(id)
		_check(card != null and card.is_druid_dual_card and card.effect != null, str(id))
		for pool in [catalog, rewards]:
			_check(pool.cards.filter(func(value): return value.card_id == id).size() == 1, "unique in catalog and rewards " + str(id))


func _map_elements() -> void:
	var map := BattleTemplateFixtures.map_from_rows(PackedStringArray(["...."]))
	var water := BattleTerrainCell.new()
	water.terrain = BattleSurfaceState.Terrain.SHALLOW_WATER
	water.cell = Vector2i.ZERO
	map.terrain_cells.append(water)
	var mud := BattleElementCell.new()
	mud.cell = Vector2i(1, 0)
	mud.element = E.EARTH
	map.element_cells.append(mud)
	var s := BattleSurfaceState.new()
	s.setup(map)
	s.advance_round(12)
	_check(s.is_water(water.cell) and s.has_base(mud.cell, E.EARTH), "authored elements persist until spent")
	s.apply_base_element(water.cell, E.AIR, 12)
	s.apply_base_element(mud.cell, E.WATER, 12)
	s.advance_round(14)
	_check(s.get_element(water.cell) == E.ICE and s.get_element(mud.cell) == E.POISON_BOG, "third round of map reactions")
	s.advance_round(15)
	s.advance_round(30)
	_check(s.get_element(water.cell) == E.NONE and s.get_element(mud.cell) == E.NONE, "nothing regenerates, even several rounds later")
	s.apply_base_element(water.cell, E.WATER, 30)
	s.apply_base_element(water.cell, E.WATER, 32)
	s.advance_round(34)
	_check(s.is_water(water.cell), "temporary water refreshed")
	s.advance_round(35)
	_check(s.get_element(water.cell) == E.NONE, "reapplied water has a deadline even on original water tile")


func _surfaces() -> void:
	var f := _fixture("druid_rockfall")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var s := c.surface_state
	var cell := u.cell
	var tag := {"source_card": f.card, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE}
	_check(DamageContext.resolve_kind(tag) == K.WATER and DamageContext.resolve_kind(tag.merged({"inverted": true})) == K.EARTH, "damage kind is independent from weapon scaling")
	_check(DamageContext.resolve_kind({"resolved_damage_type": CardEnums.DamageType.INTELLIGENCE}) == K.SPELL, "spell fallback")
	_check(DamageContext.resolve_kind({"fixed_damage": true}) == K.PHYSICAL, "fixed is a calculation, not a damage kind")
	_check(DamageContext.element_kind(E.AIR) == K.AIR and DamageContext.element_kind(E.WATER) == K.WATER, "wind and water map to their damage kinds")
	var weapon := EquipmentData.new()
	weapon.damage_kind = K.AIR
	_check(DamageContext.resolve_kind({"damage_weapon": weapon}) == K.AIR, "weapon kind")
	_check(DamageContext.resolve_kind(tag.merged({"damage_weapon": weapon})) == K.WATER, "card overrides weapon")
	s.set_base_element(cell, E.WATER)
	s.advance_round(50)
	_check(s.is_water(cell), "initial water has no deadline")
	s.apply_base_element(cell, E.FIRE, 50)
	s.advance_round(52)
	_check(s.get_air_effect(cell) == E.STEAM, "third round of steam")
	s.advance_round(53)
	_check(s.get_element(cell) == E.NONE, "initial water is consumed")
	for element in BattleSurfaceState.BASE_ELEMENTS + BattleSurfaceState.ADVANCED_ELEMENTS:
		if element in BattleSurfaceState.BASE_ELEMENTS:
			s.apply_base_element(cell, element, 60)
		else:
			s.create_advanced_surface(cell, element, 60)
		s.advance_round(62)
		_check(s.get_element(cell) == element, "third round " + str(element))
		s.advance_round(63)
		_check(s.get_element(cell) == E.NONE, "expires " + str(element))
	c.current_unit = f.enemy
	c.apply_base_surface_element(cell, E.EARTH)
	_check(u.has_status("slow"), "mud takes effect immediately")
	c.current_unit = u
	u.start_turn(c.config)
	BattleSurfaceService.start_turn(c, u)
	_check(u.get_status("slow").stacks == 1, "no duplicate mud before acting")
	u.remove_status("slow")
	u.start_turn(c.config)
	BattleSurfaceService.start_turn(c, u)
	_check(u.has_status("slow"), "mud reapplies next own turn")


func _search() -> void:
	for inverse in [false, true]:
		var f := _fixture("druid_twilight_song", inverse)
		var u: BattleUnitState = f.u
		var c: BattleController = f.c
		var kind := CardData.Guidance.DAWN if inverse else CardData.Guidance.MOON
		u.battle_action_flags[DruidGuidance.SEARCH_ACTIONS[kind]] = u.turn_serial
		u.gain_temporary_mana(2)
		var wanted := CardRegistry.get_card(CardIds.DRUID_WILD_SHAPE)
		u.discard_pile.append(wanted)
		_check(c.play_card(u, f.card, []) and u.enchant_zone.has(f.card), "enchant before own guidance")
		_check(c.resolution_runner.submit_hand_card_choice([wanted]), "paid search")
		_check(u.get_available_mana() == 0 and u.hand.has(wanted) and not DruidGuidance.can_retrieve(u, kind), "exactly two mana")
		u.gain_temporary_mana(2)
		u.set_druid_transformed(inverse)
		var other := CardRegistry.get_card(CardIds.DRUID_TWILIGHT_SONG)
		u.hand.append(other)
		u.discard_pile.append(CardRegistry.get_card(CardIds.DRUID_WILD_SHAPE))
		_check(c.play_card(u, other, []) and c.resolution_runner.has_pending_hand_card_choice(), "search again")
		c.resolution_runner.cancel_pending_hand_card_choice()
		_check(u.get_available_mana() == 2, "skip is free")


func _rockfall() -> void:
	var f := _fixture("druid_rockfall", true)
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var card: CardData = f.card
	var center: BattleUnitState = f.enemy
	var side: BattleUnitState = c.enemy_units[1]
	side.is_deployed = true
	side.statuses.clear()
	side.set_hex_cell(center.cell + Vector2i.RIGHT, c.map_data)
	var aim := center.cell
	var ctx := {"controller": c, "user": u, "card": card}
	var pay := {"pay_resonance": true}
	u.gain_temporary_mana(1)
	_check(not c.play_card(u, card, [aim], pay) and u.current_ap == 10 and u.get_available_mana() == 1, "insufficient resonance does not spend AP or mana")
	u.gain_temporary_mana(1)
	_check(card.requires_preplay_configuration(ctx) and card.get_preplay_configuration(ctx).resonance_cost == 2, "rockfall offers optional resonance")
	_check(card.effect.preview_affected_cells(ctx, aim) == [aim] and not BattleDamagePreview.direct_area(ctx, aim).has(side), "base rockfall stays single with mana available")
	ctx.merge(pay)
	var cells := c.map_data.get_cells_in_range(aim, 1)
	var terrain := BattleSurfaceService.preview_card(c, u, card, [aim], ctx)
	var hits := BattleDamagePreview.direct_area(ctx, aim)
	_check(terrain.changed.size() == 7 and cells.all(func(cell: Vector2i) -> bool: return terrain.changed.has(cell)), "resonance previews center and ring")
	_check(hits.size() == 2 and hits.has(center) and hits.has(side), "both enemies but not adjacent caster")
	_check(u.get_available_mana() == 2 and c.surface_state.get_element(aim) == E.NONE, "previews do not spend or place earth")
	_check(c.play_card(u, card, [aim], pay) and u.current_ap == 8 and u.get_available_mana() == 0, "one payment for the whole area")
	for victim in [center, side]:
		_check(hits.has(victim) and hits[victim].hits.size() == 1 and hits[victim].health == victim.get_current_health(), "each victim takes the previewed hit once")
	for cell in cells:
		_check(c.surface_state.has_base(cell, E.EARTH), "rockfall covers units and empty ground")
	_check(not c.surface_state.has_base(side.cell + Vector2i.RIGHT, E.EARTH), "earth stops after one ring")


func _rain() -> void:
	for inverse in [false, true]:
		for choice in [0, 1]:
			var f := _fixture("druid_rain", inverse)
			var c: BattleController = f.c
			var u: BattleUnitState = f.u
			var t: BattleUnitState = f.enemy
			var ctx := {"choice_indices": [choice], "pay_resonance": true}
			u.gain_temporary_mana(4)
			u.set_current_health(1)
			var before := t.get_current_health()
			if inverse and choice == 1:
				c.surface_state.set_base_element(t.cell, E.WATER)
			_check(not c.play_card(u, f.card, [u.cell], {"pay_resonance": true}) and u.current_ap == 10 and u.get_available_mana() == 4, "no element no payment")
			var query := ctx.merged({"controller": c, "user": u, "card": f.card})
			var preview := BattleDamagePreview.direct_area(query, u.cell)
			if inverse:
				_check(preview.has(t) and preview[t].hits.size() == 2, "both direct hits previewed")
				if choice == 1:
					_check(preview[t].hits[1] == preview[t].hits[0] and c.surface_state.is_water(t.cell), "earth consumes water before second fire hit, preview leaves map untouched")
			_check(c.play_card(u, f.card, [u.cell], ctx), "play rain")
			_check(u.current_ap == 6 and u.get_available_mana() == 0 and u.discard_pile.has(f.card), "one payment")
			if inverse:
				_check(t.get_current_health() < before and c.surface_state.has_base(t.cell, E.FIRE), "damage and ignition")
			else:
				var restored := 20 if choice == 0 else 16
				_check(u.get_current_health() == mini(1 + restored, u.get_max_health()) and t.get_current_health() == before, "water first heals more")
				_check(c.surface_state.get_ground_effect(u.cell) == E.ICE, "same area twice")


func _end(c: BattleController, u: BattleUnitState) -> void:
	c.push_action_frame(BattleActionFrame.create(BattleTurnPhaseService.collect_end, [c, u]))


func _trees() -> void:
	for inverse in [false, true]:
		var f := _fixture("druid_twin_trees", inverse)
		var c: BattleController = f.c
		var u: BattleUnitState = f.u
		var t: BattleUnitState = f.enemy
		u.add_status(DruidRootStatus.new())
		t.add_status(DruidRootStatus.new())
		c.surface_state.set_base_element(u.cell, E.WATER)
		if not inverse:
			c.surface_state.set_base_element(t.cell, E.AIR)
		var base := t.get_damage_bonus()
		_check(c.play_card(u, f.card, []) and u.enchant_zone.has(f.card), "tree enters enchant zone")
		u.set_druid_transformed(not inverse)
		_end(c, u)
		if inverse:
			_check(t.get_damage_bonus() == base - 2 and c.surface_state.has_base(t.cell, E.FIRE), "ash aura and end fire")
			var fire := DamageContext.create(c, null, t, 4)
			fire.metadata = DamageContext.fixed_metadata({"damage_kind": K.FIRE})
			fire.apply_battle_modifiers()
			_check(fire.amount == 7, "fire vulnerability affects fixed fire")
		else:
			_check(DruidTwinTreesEffect.damage_bonus(u) == 3, "both factions contribute")
			u.set_current_health(2)
			c.push_action_frame(BattleActionFrame.create(BattleTurnPhaseService._collect_start, [c, u]))
			_check(u.get_current_health() == 6, "turn healing benefits from water")
			_end(c, u)
			_end(c, u)
			_check(DruidTwinTreesEffect.damage_bonus(u) == 5, "growth cap")
		u.move_enchant_card_to_discard(f.card)
		_check(DruidTwinTreesEffect.damage_bonus(u) == 0 and t.get_damage_bonus() == base, "aura ends")


func _wall() -> void:
	var f := _fixture("druid_rampart")
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var t: BattleUnitState = f.enemy
	var center := Vector2i(7, 4)
	_check(not c.play_card(u, f.card, [center]) and u.current_ap == 10, "axis required")
	_check(c.play_card(u, f.card, [Vector2i(7, 5)], {"selected_cell": center}), "wall created")
	var wall := c.get_battle_object_at_cell(center)
	_check(wall != null and wall.blocks_movement() and not wall.can_be_damaged() and wall.blocks_line_of_sight(), "solid wall")
	_end(c, u)
	_check(c.get_battle_object_at_cell(center) != null, "wall survives current turn")
	u.start_turn(c.config)
	u.set_druid_transformed(true)
	var attack := CardRegistry.get_card(CardIds.DRUID_RAMPART)
	u.hand.append(attack)
	u.gain_temporary_mana(4)
	var ctx := {"controller": c, "user": u, "card": attack, "pay_resonance": true}
	var preview := BattleDamagePreview.direct_area(ctx, t.cell)
	_check(preview.has(t) and preview[t].hits.size() >= 2 and t.cell == Vector2i(5, 4), "wall impact preview is read-only")
	_check(c.play_card(u, attack, [t.cell], {"pay_resonance": true}), "beast sweep")
	_check(u.get_available_mana() == 0 and t.cell == Vector2i(6, 4) and t.get_current_health() == preview[t].health, "push stops at wall with enhanced damage")
	_end(c, u)
	_check(c.get_battle_object_at_cell(center) == null, "wall expires")
