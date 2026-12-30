extends Node

const E := BattleSurfaceState.Element
var failures := 0


func _ready() -> void:
	_single_attacks()
	_execution()
	_lanes()
	_wind()
	_ranged()
	_spells()
	_final_ammo()
	print("THREE_CLASS_ATTACKS failures=", failures)
	get_tree().quit(int(failures > 0))


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("THREE_CLASS_ATTACKS: " + message)


func _give(f: Dictionary, id: StringName) -> CardData:
	var card := CardRegistry.get_card(id)
	f.u.hand.assign([card])
	return card


func _single_attacks() -> void:
	for id in [CardIds.WARRIOR_HEAVY_SLASH, CardIds.WARRIOR_BLOOD_FLURRY]:
		var f := WarriorWeaponTestFixture.create("training_sword")
		var card := _give(f, id)
		var old_hp: int = f.u.get_current_health()
		var preview := BattleDamagePreview.single({"controller": f.c, "user": f.u, "card": card}, f.e)
		var flurry: bool = id == CardIds.WARRIOR_BLOOD_FLURRY
		_expect(f.c.play_card(f.u, card, [f.e]), card.card_name)
		_expect(f.u.current_ap == 8 and f.u.get_current_health() == old_hp - (4 if flurry else 0), "cost " + card.card_name)
		_expect(preview.health == f.e.get_current_health() and preview.hits.size() == (2 if flurry else 1), "hits " + card.card_name)
	var hero := WarriorWeaponTestFixture.create("training_sword")
	var charge := _give(hero, CardIds.WARRIOR_HEROIC_ASSAULT)
	_expect(hero.c.play_card(hero.u, charge, [Vector2i(5, 5)]) and hero.u.current_ap == 8, "off-axis heroic charge")


func _execution() -> void:
	for layers in 3:
		for lethal in [false, true]:
			var f := WarriorWeaponTestFixture.create("training_sword")
			var card := _give(f, CardIds.MERCILESS_SLAUGHTER)
			var profile: StrikeProfile = f.u.build_strike_profile_object()
			f.u.set_current_health(8)
			f.e.set_current_health(1 if lethal else profile.primary_base_damage * 4 + profile.primary_damage_bonus)
			var protection := TenacityStatus.new()
			protection.stacks = layers
			if layers > 0:
				f.e.add_status(protection)
			var save := layers >= (2 if lethal else 1)
			var preview := BattleDamagePreview.single({"controller":f.c, "user":f.u, "card":card}, f.e)
			_expect(protection.stacks == layers, "preview never consumes tenacity")
			_expect(f.c.play_card(f.u, card, [f.e]), "execute")
			_expect(f.u.current_ap == 6 and f.u.get_current_health() == (8 if save else 23), "heal only after a kill")
			_expect(f.e.is_alive() == save and preview.health == f.e.get_current_health(), "strike then execution")
			_expect(protection.stacks == maxi(0, layers - 1 - int(lethal)), "each lethal segment costs one layer")


func _lanes() -> void:
	for stance in [false, true]:
		var f := WarriorWeaponTestFixture.create("training_sword")
		var card := _give(f, CardIds.WARRIOR_EARTHSPLITTER)
		if stance:
			WarriorStanceService.enter_stance(f.c, f.u)
		var ctx := {"controller": f.c, "user": f.u, "card": card, "equipment_slot": "weapon"}
		var aim: Vector2i = f.e.cell
		var empty := aim + Vector2i.RIGHT
		f.c.apply_base_surface_element(empty, E.WATER)
		f.c.apply_base_surface_element(f.u.cell, E.AIR)
		var profile: StrikeProfile = f.u.build_strike_profile_object()
		var damage := (profile.primary_base_damage + profile.primary_damage_bonus + 4) * (3 if stance else 2)
		var results := BattleDamagePreview.direct_area(ctx, aim)
		_expect(results.has(f.e) and results[f.e].health == 1000 - damage, "lane preview")
		_expect(f.c.play_card(f.u, card, [aim]), "lane play")
		_expect(f.e.get_current_health() == 1000 - damage and not WarriorStanceService.has_stance(f.u), "lane actual and stance")
		_expect(f.c.surface_state.get_element(empty) == E.NONE and f.c.surface_state.has_base(f.u.cell, E.AIR), "clear empty cells inside only")


func _archer() -> Dictionary:
	var f := WarriorWeaponTestFixture.create("training_sword")
	for u in f.c.player_units:
		u.is_deployed = u.is_ranger()
		if u.is_ranger():
			f.u = u
	f.c.current_unit = f.u
	f.u.current_ap = 10
	f.u.turn_serial = 1
	f.u.set_hex_cell(Vector2i(4, 4), f.c.map_data)
	f.u.character_state.weapon_equipment = load("res://resources/items/ranger_dagger_crossbow.tres").duplicate(true)
	f.u.equipment_runtime_states.clear()
	f.e.set_hex_cell(Vector2i(5, 4), f.c.map_data)
	return f


func _wind() -> void:
	var f := _archer()
	var card := _give(f, CardIds.RANGER_CALL_WIND)
	var ctx := {"controller": f.c, "user": f.u, "card": card, "selected_cell": f.u.cell}
	var edge: Vector2i = f.e.cell
	var cells := card.effect.preview_affected_cells(ctx, edge)
	_expect(cells.size() == 3 and cells.has(edge) and cells.has(f.u.cell), "triangle")
	f.u.draw_pile.assign([CardRegistry.get_card(CardIds.RANGER_ARROW_VOLLEY)])
	_expect(not f.c.play_card(f.u, card, [edge]), "require anchor")
	_expect(f.c.play_card(f.u, card, [edge], {"selected_cell": f.u.cell}), "wind on occupied cells")
	_expect(f.u.current_ap == 9 and f.u.hand.size() == 1, "draw and cost")
	for cell in cells:
		_expect(f.c.surface_state.has_base(cell, E.AIR), "wind tile")


func _ranged() -> void:
	var f := _archer()
	var recoil := _give(f, CardIds.RANGER_RECOIL_SHOT)
	var base: int = f.u.get_attack_range("paired")
	_expect(f.c.play_card(f.u, recoil, [f.e]), "recoil")
	_expect(f.u.cell == Vector2i(2,4) and f.e.cell == Vector2i(7,4), "both pushed two")
	_expect(f.u.get_attack_range("paired") == base + 3, "range boost")
	var volley := _give(f, CardIds.RANGER_ARROW_VOLLEY)
	var hp: int = f.e.get_current_health()
	_expect(f.c.play_card(f.u, volley, [f.e]), "fixed volley in extended range")
	_expect(f.e.get_current_health() == hp - 15 and f.u.get_attack_range("paired") == base, "three hits, reach spent")
	f = _archer()
	f.e.set_current_health(1)
	var protection := TenacityStatus.new()
	protection.stacks = 3
	f.e.add_status(protection)
	var three := _give(f, CardIds.RANGER_ARROW_VOLLEY)
	_expect(f.c.play_card(f.u, three, [f.e]) and f.e.get_current_health() == 1 and protection.stacks == 0, "three arrows consume three protections")
	f = _archer()
	var split := _give(f, CardIds.RANGER_SPLIT_SHOT)
	var ctx := {"controller": f.c, "user": f.u, "card": split, "equipment_slot": "paired"}
	var hits := BattleDamagePreview.direct_area(ctx, f.e.cell)
	var profile: StrikeProfile = f.u.build_strike_profile_object("paired")
	var close := 2 * (profile.primary_base_damage + profile.primary_damage_bonus)
	_expect(hits.has(f.e) and hits[f.e].health == 1000 - close, "split close preview")
	_expect(f.c.play_card(f.u, split, [f.e.cell]) and f.e.get_current_health() == 1000 - close, "split close actual")


func _spells() -> void:
	for inverse in [false, true]:
		var f := DruidExpansionFixture.make("druid_rockfall", inverse)
		var ctx := {"controller": f.c, "user": f.u, "card": f.card}
		var aim: Vector2i = f.enemy.cell
		_expect(f.card.effect.weapon_bonus(ctx) == (5 if inverse else 3), "correct bonus for each face")
		_expect((f.card.effect.spell_mode(ctx) == CardEnums.AttackMode.THROWN) == inverse, "only rockfall is thrown")
		var hits := BattleDamagePreview.direct_area(ctx, aim)
		if not inverse:
			f.c.surface_state.clear_elements(aim + Vector2i.RIGHT)
			f.c.apply_base_surface_element(aim + Vector2i.RIGHT, E.EARTH)
			f.c.surface_state.clear_elements(Vector2i(5, 3))
		_expect(hits.has(f.enemy) and f.c.play_card(f.u, f.card, [aim]), "element spell")
		_expect(f.u.current_ap == 8 and hits.has(f.enemy) and hits[f.enemy].health == f.enemy.get_current_health(), "element spell damage before terrain")
		_expect(f.c.surface_state.has_base(aim, E.EARTH if inverse else E.WATER), "ground under enemy")
		if not inverse:
			_expect(f.c.surface_state.get_element(aim + Vector2i.RIGHT) == E.POISON_BOG, "water reacts with earth on an empty tile")
			_expect(f.c.surface_state.has_base(Vector2i(5, 3), E.WATER), "water covers ordinary empty tile")
	var rock := DruidExpansionFixture.make("druid_rockfall", true)
	var empty := Vector2i(7, 4)
	rock.c.spawn_battle_object(BattleObjectDefinition.Kind.UNSTABLE_PILLAR, Vector2i(6, 4))
	_expect(rock.c.play_card(rock.u, rock.card, [empty]) and rock.c.surface_state.has_base(empty, E.EARTH), "throw over obstacle onto empty tile")


func _final_ammo() -> void:
	var f := _archer()
	var c: BattleController = f.c
	var u: BattleUnitState = f.u
	var second: BattleUnitState = c.enemy_units[1]
	second.is_deployed = true
	second.set_hex_cell(Vector2i(6, 4), c.map_data)
	# 示例地图的这个格子原有土元素，隔离其减伤，单独检查压轴弹倍率。
	c.surface_state.clear_elements(second.cell)
	second.statuses.clear()
	var weapon := load("res://resources/items/ranger_beloved_pair.tres").duplicate(true) as EquipmentData
	u.character_state.weapon_equipment = weapon
	u.notify_equipment_battle_started({"controller": c})
	c.resolve_effect_queue()
	var runtime := u.get_equipment_runtime_state(weapon)
	runtime.set_data("preloaded_ammo", [{"final":true}])
	var card := _give(f, CardIds.RANGER_SPLIT_SHOT)
	second.enemy_state.enemy_data = EnemyData.new()
	second.enemy_state.fixed_max_health_override = 1000
	second.enemy_state.damage_reduction = 0
	second.set_current_health(499)
	var before := second.get_current_health()
	var ctx := {"controller":c, "user":u, "card":card, "equipment_slot":"paired"}
	var hits := BattleDamagePreview.direct_area(ctx, f.e.cell)
	_expect(hits.has(second) and hits.has(f.e) and runtime.get_data("preloaded_ammo").size() == 1, "preview keeps bolt")
	var base := u.build_strike_profile_object("paired")
	var damage := base.primary_base_damage + base.primary_damage_bonus
	_expect(hits.has(second) and hits[second].health == before - floori(1.5 * damage), "final shot on wounded target, before %d base %d predicted %s" % [before, damage, hits[second].text() if hits.has(second) else "miss"])
	_expect(c.play_card(u, card, [f.e.cell]), "fire final split shot")
	_expect(f.e.get_current_health() < 1000 and second.get_current_health() < before, "final bolt must hit both targets")
	_expect(runtime.get_data("preloaded_ammo").is_empty(), "one bolt spent")
	_expect(hits.has(second) and hits[second].health == second.get_current_health() and hits[f.e].health == f.e.get_current_health(), "evaluate health per target")
