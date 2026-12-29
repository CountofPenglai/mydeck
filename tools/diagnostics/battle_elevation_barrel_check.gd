extends Node

## 用一行地图固定推拉方向。单独验证射程、视线、伤害与地表传播。
const E := BattleSurfaceState.Element
const K := BattleObjectDefinition.Kind
const A := CardEnums.AttackMode
var failures := 0


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _ready() -> void:
	_sight()
	_height_and_wind()
	_direct_damage()
	_forced()
	_barrels()
	_terrain()
	_blaze()
	print("BATTLE_ELEVATION_BARREL: ", failures)
	get_tree().quit(int(failures > 0))


func _battle(row := "............") -> BattleController:
	var c := BattleTemplateFixtures.make_controller(PackedStringArray([row]), Vector2i(1, 0), [Vector2i(11, 0)])
	c.battle_objects.clear()
	c.scenario.feature_chapter = 2
	c.battle_round = 1
	c.current_unit.start_turn(c.config)
	return c


func _sight() -> void:
	var c := _battle()
	var u := c.current_unit
	var cell := Vector2i(4, 0)
	var mid := Vector2i(2, 0)
	c.spawn_battle_object(K.CHAPEL_PEW, mid)
	_check(not c.targeting.has_line_of_sight(u.cell, cell), "ground cannot see through pew")
	c.map_data.high_ground.append(u.cell)
	_check(c.targeting.has_line_of_sight(u.cell, cell), "high ground sees over low pew")
	c.map_data.high_ground.erase(u.cell)
	c.battle_objects.clear()
	var barrel := c.spawn_battle_object(K.EXPLOSIVE_BARREL, mid)
	_check(not c.targeting.has_line_of_sight(u.cell, cell), "ground cannot shoot over a barrel")
	c.map_data.high_ground.append(cell)
	_check(not c.targeting.has_line_of_sight(u.cell, cell), "uphill sight still blocked")
	c.map_data.high_ground.append(u.cell)
	_check(c.targeting.has_line_of_sight(u.cell, cell), "high ground clears a low barrel")
	c.map_data.high_ground.append(mid)
	_check(not c.targeting.has_line_of_sight(u.cell, cell), "barrel on high ground still blocks")
	c.map_data.high_ground.erase(mid)
	barrel.definition.tall = true
	_check(not c.targeting.has_line_of_sight(u.cell, cell), "height is independent of destructibility")
	c.battle_objects.clear()
	for fog in [u.cell, mid, cell]:
		c.apply_advanced_surface(fog, E.STEAM)
		_check(not AttackComponentRules.can_aim(c, u, u.cell, cell, 4, A.RANGED), "steam blocks high ranged aim")
		_check(AttackComponentRules.can_aim(c, u, u.cell, cell, 4, A.THROWN), "steam does not block throws")
		_check(c.targeting.has_line_of_sight(u.cell, mid), "adjacency bypasses steam")
		c.surface_state.clear_elements(fog)
	c = _battle("..#.........")
	u = c.current_unit
	c.map_data.high_ground.append(u.cell)
	_check(not c.targeting.has_line_of_sight(u.cell, cell), "tall stone wall")
	c.map_data.low_walls.append(mid)
	_check(c.targeting.has_line_of_sight(u.cell, cell), "permanent low wall")
	_check(not BattleSurfaceService.blaze_cells(c, u.cell, 0).has(Vector2i(3, 0)), "wall still stops fire spread")


func _direct_damage() -> void:
	var f := DruidExpansionFixture.make("druid_moonlit_mend", false)
	var c := f.c as BattleController
	var u := f.u as BattleUnitState
	var t := f.enemy as BattleUnitState
	c.map_data.high_ground.append(u.cell)
	var moon := f.card as CardData
	var ctx := {"controller": c, "user": u, "card": moon, "druid_orientation": CardEnums.DruidOrientation.UPRIGHT}
	var before := c.rng.state
	var forecast := BattleDamagePreview.single(ctx, t)
	_check(c.rng.state == before and forecast != null, "moonlight previews without rolling")
	_check(c.play_card(u, moon, [t]) and t.get_current_health() == forecast.health, "moonlight projection includes high ground")
	ctx.card = CardRegistry.get_card(CardIds.DRUID_WILD_WANDER)
	ctx.druid_orientation = CardEnums.DruidOrientation.INVERTED
	ctx.pay_resonance = true
	c.surface_state.set_base_element(t.cell, E.WATER)
	var wave := BattleDamagePreview.direct_area(ctx, t.cell)
	_check(wave.has(t) and c.surface_state.is_water(t.cell), "line preview preserves element")
	ctx.card = CardRegistry.get_card(CardIds.FLAME_BREATH)
	var breath := BattleDamagePreview.direct_area(ctx, t.cell)
	_check(breath.has(t) and breath[t].hits == [6], "fire preview includes water reduction")


func _height_and_wind() -> void:
	var c := _battle()
	var u := c.current_unit
	var enemy := c.enemy_units[0]
	u.character_state.weapon_equipment.attack_range = 3
	c.map_data.high_ground.append(u.cell)
	c.apply_base_surface_element(u.cell, E.AIR)
	_check(AttackComponentRules.ranged_reach(c, u, u.cell, enemy.cell, 3) == 5, "wind and downhill stack")
	var damage := DamageContext.create(c, u, enemy, 4)
	damage.metadata = AttackComponentRules.thrown_attack_metadata()
	damage.apply_position_bonuses()
	_check(damage.amount == 7, "throw receives wind and high ground bonuses once")
	c.map_data.high_ground.append(enemy.cell)
	_check(AttackComponentRules.ranged_reach(c, u, u.cell, enemy.cell, 3) == 4, "same height only grants wind")
	c.map_data.high_ground.erase(enemy.cell)
	c.apply_advanced_surface(u.cell, E.SANDSTORM)
	_check(AttackComponentRules.ranged_reach(c, u, u.cell, enemy.cell, 3) == 2, "blind caps final boosted range")
	_check(not AttackComponentRules.can_aim(c, u, u.cell, Vector2i(4, 0), 5, A.THROWN), "blind caps throws")
	_check(u.get_attack_range() == 3, "blind does not boost or reduce melee")
	var blind := u.get_status("ranger_blind")
	blind.on_turn_end(u)
	u.remove_expired_statuses()
	_check(u.has_status("ranger_blind"), "blind applied on own turn survives its end")
	blind.on_turn_end(u)
	u.remove_expired_statuses()
	_check(not u.has_status("ranger_blind"), "blind expires on next own turn end")
	var ranger := c.player_units[1]
	ranger.is_deployed = true
	ranger.set_hex_cell(Vector2i(6, 0), c.map_data)
	ranger.character_state.weapon_equipment = (load("res://resources/items/ranger_dagger_crossbow.tres") as EquipmentData).duplicate(true)
	ranger.character_state.weapon_face = 0
	ranger.equipment_runtime_states.clear()
	c.current_unit = ranger
	c.map_data.high_ground.append(ranger.cell)
	c.apply_base_surface_element(ranger.cell, E.AIR)
	_check(c.can_basic_attack_target(ranger, enemy, ranger.cell, "paired"), "actual ranged weapon gets +2 reach")
	var shot := load("res://resources/cards/ranger_hunt_moment.tres") as CardData
	ranger.hand.append(shot)
	ranger.current_ap = 9
	_check(c.can_preview_card_targets(ranger, shot, [enemy], "paired"), "ranged finisher is legal before blind")
	c.apply_advanced_surface(ranger.cell, E.SANDSTORM)
	_check(not c.can_preview_card_targets(ranger, shot, [enemy], "paired"), "ranged finisher cannot bypass blind")
	_check(not BattleAttackCoverage.contains_cell(c, ranger, enemy.cell, {"range": 7, "equipment_slot": "paired"}), "map highlights respect final blind cap")
	_check(not c.get_units_in_attack_range(ranger, 4, BattleController.UnitFilter.OPPONENTS, "paired").has(enemy), "range queries respect final blind cap")


func _forced() -> void:
	var c := _battle()
	var u := c.current_unit
	c.map_data.high_ground.append(Vector2i(2, 0))
	var hp := u.get_current_health()
	c.force_move_away(u, Vector2i.ZERO, 2)
	_check(u.cell.x == 1 and hp - u.get_current_health() == 6 - u.get_damage_reduction(), "uphill collision")
	c.map_data.high_ground.clear()
	c.map_data.high_ground.append(u.cell)
	hp = u.get_current_health()
	c.force_move_away(u, Vector2i.ZERO, 2)
	_check(u.cell.x == 3 and hp - u.get_current_health() == 6 - u.get_damage_reduction(), "downhill fall followed by remaining push")
	c.map_data.high_ground.append(u.cell)
	BattleTemplateFixtures.set_flying(u, true)
	hp = u.get_current_health()
	c.force_move_away(u, Vector2i.ZERO, 2)
	_check(u.cell.x == 5 and hp == u.get_current_health(), "flying ignores fall")


func _barrels() -> void:
	var angled := BattleTemplateFixtures.make_controller(PackedStringArray(["......", "......", "......"]), Vector2i(2, 0), [Vector2i(5, 0)])
	angled.battle_objects.clear()
	var oblique := angled.spawn_battle_object(K.EXPLOSIVE_BARREL, Vector2i(3, 1))
	oblique.definition.movable = true
	var pulled := BattleMovableObject.push(angled, oblique, angled.current_unit.cell, 3, false)
	_check(pulled == 1 and oblique.is_active(), "off-axis pull stops on first adjacent cell")
	var ordinary := _battle()
	var soaked := ordinary.current_unit
	var keg := ordinary.spawn_battle_object(K.EXPLOSIVE_BARREL, Vector2i(2, 0))
	keg.definition.military_barrel = false
	_check(keg.definition.movable, "ordinary barrels can be kicked without becoming military barrels")
	ordinary.apply_base_surface_element(soaked.cell, E.WATER)
	var life := soaked.get_current_health()
	ordinary.apply_object_damage(null, keg, keg.current_health)
	_check(life - soaked.get_current_health() == maxi(0, 2 - soaked.get_damage_reduction()), "water halves ordinary barrel damage")
	var c := _battle()
	var u := c.current_unit
	var obj := c.spawn_battle_object(K.EXPLOSIVE_BARREL, Vector2i(4, 0))
	_check(obj.definition.movable and obj.current_health == 4, "chapter two military barrel")
	_check(not BattleMovableObject.can_kick(c, u, obj), "out of kick range")
	BattleMovableObject.push(c, obj, u.cell, 5, false)
	_check(obj.is_active() and obj.cell.x == 2, "pull stops beside source")
	var ap := u.current_ap
	_check(not BattleMovableObject.kick(c, u, obj) and ap == u.current_ap and obj.cell.x == 2, "adjacent kick locked without talent")
	u.character_state.learned_talents.append("kick")
	_check(BattleMovableObject.kick(c, u, obj) and ap - u.current_ap == 1 and obj.cell.x == 5, "unlocked kick pays exactly one AP for three cells")
	BattleMovableObject.push(c, obj, u.cell, 5, false)
	c.apply_base_surface_element(obj.cell, E.EARTH)
	_check(BattleMovableObject.push(c, obj, u.cell, 1, true) == 1 and obj.cell.x == 3 and obj.is_active(), "mud does not shorten a push")
	BattleMovableObject.push(c, obj, u.cell, 1, false)
	c.apply_advanced_surface(Vector2i(3, 0), E.ICE)
	c.spawn_battle_object(K.DORMANT_RELIC, Vector2i(4, 0))
	BattleMovableObject.push(c, obj, u.cell, 1, true)
	_check(obj.is_active() and obj.cell.x == 5, "ice adds two free cells and nonblocking objects do not explode barrels")
	c.map_data.high_ground.append(obj.cell)
	BattleMovableObject.push(c, obj, u.cell, 2, true)
	_check(not obj.is_active() and obj.cell.x == 6 and c.surface_state.has_base(Vector2i(8, 0), E.FIRE), "barrel explodes at fall destination")
	c = _battle()
	u = c.current_unit
	obj = c.spawn_battle_object(K.EXPLOSIVE_BARREL, Vector2i(2, 0))
	var second := c.spawn_battle_object(K.EXPLOSIVE_BARREL, Vector2i(4, 0))
	c.apply_base_surface_element(u.cell, E.WATER)
	var hp := u.get_current_health()
	BattleMovableObject.push(c, obj, u.cell, 3, true)
	_check(not obj.is_active() and not second.is_active() and obj.cell.x == 3, "collision chain uses last legal cell")
	_check(hp - u.get_current_health() == 3 - u.get_damage_reduction(), "water halves outer radius, no additional fire")
	c = _battle()
	u = c.current_unit
	obj = c.spawn_battle_object(K.EXPLOSIVE_BARREL, Vector2i(2, 0))
	for i in range(3, 10):
		c.apply_base_surface_element(Vector2i(i, 0), E.EARTH)
	c.apply_base_surface_element(Vector2i(2, 0), E.FIRE)
	_check(not obj.is_active() and c.surface_state.has_base(Vector2i(9, 0), E.FIRE), "fire ignites barrel and spreads through earth")


func _terrain() -> void:
	var template := BattleMapTemplateService.get_template(&"bastion_gate")
	for tier in [AdventureEnums.EncounterTier.WEAK, AdventureEnums.EncounterTier.STRONG]:
		var strong: bool = tier == AdventureEnums.EncounterTier.STRONG
		for seed_value in [7, 21, 34]:
			var map := BattleMapTemplateService.build(template, seed_value, false, null, tier)
			_check(map != null, "bastion generated")
			if map == null:
				continue
			var earth := {}
			for entry in map.element_cells:
				_check(not template.protected_cells.has(entry.cell), "oil excludes reserved cells")
				earth[entry.cell] = true
			var count := 0
			while not earth.is_empty():
				var patch := BastionField._cluster(earth.keys().front(), earth.keys(), {}, 30)
				_check(patch.size() >= (5 if strong else 4) and patch.size() <= (9 if strong else 7), "scorched earth cluster size")
				for point in patch:
					earth.erase(point)
				count += 1
			_check(count >= 2 and count <= (3 if strong else 2), "scorched earth cluster count")
			_check(map.object_placements.size() in ([2, 3] if strong else [1, 2]), "barrel counts")
			var snapshot := BattleLayoutSnapshot.encode(map, template.template_id, template.version, [])
			var restored := BattleLayoutSnapshot.decode(snapshot)
			_check(restored != null and restored.high_ground == map.high_ground and restored.low_walls == map.low_walls, "height snapshot")
			if restored == null or restored.element_cells.is_empty():
				continue
			var s := BattleSurfaceState.new()
			s.setup(restored)
			var cell := restored.element_cells[0].cell
			s.advance_round(5)
			_check(s.is_scorched_earth(cell), "oil waits for consumption")
			s.apply_base_elements(cell, [E.FIRE], 5)
			s.advance_round(10)
			_check(not s.has_base(cell, E.EARTH), "consumed oil cannot recover")


func _blaze() -> void:
	var c := _battle()
	var u := c.player_units[1]
	u.is_deployed = true
	u.set_hex_cell(Vector2i(5, 0), c.map_data)
	u.character_state.weapon_equipment = (load("res://resources/items/ranger_dagger_crossbow.tres") as EquipmentData).duplicate(true)
	u.character_state.weapon_face = 0
	u.equipment_runtime_states.clear()
	u.current_ap = 9
	u.turn_serial = 1
	c.current_unit = u
	c.apply_base_surface_element(u.cell, E.AIR)
	var bottle := (load("res://resources/cards/ranger_exotic_bottle.tres") as CardData).duplicate(true) as CardData
	u.ranger_state.add_element(E.FIRE)
	u.hand.append(bottle)
	var other := c.enemy_units[0]
	other.set_hex_cell(Vector2i(7, 0), c.map_data)
	var query := {"controller": c, "user": u, "card": bottle, "bottle_payload": [E.FIRE]}
	var center := BattleDamagePreview.direct_area(query, other.cell)
	var ring := BattleDamagePreview.direct_area(query, Vector2i(6, 0))
	_check(center.has(other) and ring.has(other) and center[other].hits[0] - ring[other].hits[0] == 4, "center and splash damage differ")
	var options := {"bottle_payload": [E.FIRE]}
	var pending := BattleSurfaceService.preview_card(c, u, bottle, [u.cell], options)
	_check(pending.choose_direction and not c.surface_state.has_base(u.cell, E.FIRE), "choice happens before payment or mutation")
	options.surface_direction = 3
	var preview := BattleSurfaceService.preview_card(c, u, bottle, [u.cell], options)
	_check(not preview.choose_direction and preview.changed.has(Vector2i(3, 0)) and not preview.changed.has(Vector2i(7, 0)), "selected direction previews correct side")
	var scene := SurfaceChoiceScene.new()
	scene.controller = c
	scene._submit_card(u, bottle, [u.cell], {"bottle_payload": [E.FIRE]}, CardEnums.CardPlayMode.NORMAL)
	_check(scene.input_mode == BattleScene.InputMode.SURFACE_DIRECTION and u.current_ap == 9 and u.hand.has(bottle), "actual card pauses before payment")
	scene.handle_map_click(c.map_data.cell_to_map(Vector2i(3, 0)))
	_check(scene.input_mode == BattleScene.InputMode.NONE and not u.hand.has(bottle), "direction selection commits once")
	scene.free()
	_check(c.surface_state.has_base(Vector2i(3, 0), E.FIRE) and not c.surface_state.has_base(Vector2i(7, 0), E.FIRE), "selected heading drives actual propagation")


# 此处只验证方向选择，未挂载完整 HUD。
class SurfaceChoiceScene extends BattleScene:
	func _show_action_hint(_message: String) -> void:
		pass
