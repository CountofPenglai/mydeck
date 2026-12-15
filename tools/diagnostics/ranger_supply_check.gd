extends Node

var failures := 0

func _ready() -> void:
	check_drops()
	check_throwing()
	check_camp_and_loot()
	print("RANGER_SUPPLY: %d failures" % failures)
	get_tree().quit(int(failures > 0))

func check_drops() -> void:
	var c := BattleController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario)
	var ranger: BattleUnitState
	var ally: BattleUnitState
	for unit in c.player_units:
		if unit.is_ranger(): ranger = unit
		else: ally = unit
	var enemy := c.enemy_units[0]
	c.surface_state.setup(BattleMapData.new())
	ranger.ranger_state.element_inventory.clear()
	var before := c.rng.state
	RangerKillRules.on_confirmed_death(c, enemy, {"source": ally})
	check(c.rng.state == before and ranger.ranger_state.get_element_total() == 0, "无候选不消耗随机数")
	c.surface_state.add_persistent_source(Vector2i.ZERO, BattleSurfaceState.Element.FIRE, "test", "fire")
	c.apply_damage(ally, enemy, enemy.get_max_health() + 100, "测试", DamageContext.fixed_metadata())
	check(ranger.ranger_state.get_element_total() == 0, "统一死亡检查前不掉落")
	c.resolve_effect_queue()
	check(ranger.ranger_state.get_element_total() == 1, "队友击杀掉落一份")
	var damage := DamageContext.create(c, ranger, enemy, 1)
	damage.metadata = {"strike": true, "equipment_slot": "weapon", "strike_equipment": (load("res://resources/items/ranger_sacred_tree_pair.tres") as EquipmentData).with_adventure_modifiers({"polished": true})}
	# 死亡确认只认致命打击记录的武器，即使此时角色已切换武器。
	RangerKillRules.on_confirmed_death(c, enemy, {"source": ranger, "damage_context": damage})
	check(ranger.ranger_state.get_element_total() == 3, "圣树近战双份相同元素")
	var second := BattleUnitState.new()
	second.setup_player(913, ranger.character_state.duplicate(true) as CharacterState, 1.0)
	second.ranger_state.element_inventory.clear()
	c.player_units.append(second)
	ranger.ranger_state.add_element(BattleSurfaceState.Element.FIRE, RangerCombatState.ELEMENT_LIMIT)
	RangerKillRules.on_confirmed_death(c, enemy, {"source": ranger, "damage_context": damage})
	check(second.ranger_state.get_element_total() == 2, "击杀游侠满仓时由有余量的队友接收双份掉落")
	enemy.enemy_state.enemy_data = enemy.enemy_state.enemy_data.duplicate() as EnemyData
	enemy.enemy_state.enemy_data.enemy_rank = EnemyEnums.EnemyRank.MINION
	before = c.rng.state
	RangerKillRules.on_confirmed_death(c, enemy, {"source": ranger, "damage_context": damage})
	check(c.rng.state == before and second.ranger_state.get_element_total() == 2, "爪牙没有材料")

func check_throwing() -> void:
	var c := BattleController.new()
	c.setup(load("res://resources/battle/sample_battle_scenario.tres") as BattleScenario)
	c.map_data = BattleMapData.new()
	c.battle_objects.clear()
	var origin := Vector2i(2, 4)
	var goal := Vector2i(4, 4)
	c.battle_objects.append(BattleObjectState.create(117, BattleObjectDefinition.Kind.UNSTABLE_PILLAR, Vector2i(3, 4)))
	check(not AttackComponentRules.cell_in_range(c, origin, goal, 3, CardEnums.AttackMode.RANGED), "障碍阻挡普通远程")
	check(AttackComponentRules.cell_in_range(c, origin, goal, 3, CardEnums.AttackMode.THROWN), "投掷可以越障")
	check(not AttackComponentRules.cell_in_range(c, origin, goal, 1, CardEnums.AttackMode.THROWN), "投掷仍限射程")
	var bottle := CardRegistry.get_card(&"ranger_005")
	check(bottle.attack_mode == CardEnums.AttackMode.THROWN and AdventurePotionService.find_recipe(&"blast").is_thrown(), "两种爆瓶均使用投掷关键词")


func check_camp_and_loot() -> void:
	var session := AdventureSessionService.new()
	session.save_store = AdventureSaveStore.new("ranger_supply_diagnostic")
	var run := session.start_new_demo(64037)
	var ranger: CharacterState
	for hero in run.party:
		if hero.character_data.character_class == CardEnums.CardClass.RANGER: ranger = hero
	var holder := run.party[0]
	run.adventure_flags["interfloor_camp"] = true
	ranger.ranger_element_inventory[BattleSurfaceState.Element.EARTH] = 3
	var points := run.camp_points
	check(session.brew_potion(ranger.adventure_character_id, &"stone"), "营地药剂制作")
	check(points == run.camp_points and ranger.ranger_element_inventory[BattleSurfaceState.Element.EARTH] == 1, "免费调制保留余料")
	var stored := holder.inventory.back() as InventoryStack
	check(holder.inventory_capacity == 14 and is_same(holder.inventory,ranger.inventory), "队伍共享14格")
	check(session.change_potion_slot(holder.adventure_character_id, 0, stored.stack_id), "队友装配")
	while holder.get_inventory_item_count() < holder.inventory_capacity:
		CharacterEquipmentModel.add_inventory_item(holder, AdventurePotionService.find_recipe(&"haste"))
	var count := holder.get_inventory_item_count()
	stored = holder.inventory.back() as InventoryStack
	check(session.change_potion_slot(holder.adventure_character_id, 0, stored.stack_id), "满包直接交换")
	check(holder.get_inventory_item_count() == count and not session.change_potion_slot(holder.adventure_character_id, 0), "满包不能卸下")
	var restored := session.save_store.load_run()
	check(restored != null and restored.party[0].consumable_slots[0].recipe_id == &"haste" and restored.party[0].get_inventory_item_count() == count, "存读档恢复栏位且背包不重复")
	var room := AdventureRoomState.new()
	room.room_id = "test"
	var service := AdventureRewardService.new()
	room.room_type = AdventureEnums.RoomType.NORMAL_BATTLE
	run.adventure_flags["potion_attempt"] = 7
	var reward := service.create_battle_reward(run,room,AdventureEnums.EncounterTier.WEAK)
	check(reward.get("consumables", []).size() == 1 and int(run.adventure_flags.potion_attempt) == 1, "第七战必掉且生成时重置")
	var before := run.random_streams.get_stream(&"map_events").state
	service.create_cards_only_reward(run,room,AdventureEnums.EncounterTier.WEAK)
	check(run.random_streams.get_stream(&"map_events").state == before and int(run.adventure_flags.potion_attempt) == 1, "仅掉牌战跳过材料随机")
	room.room_type = AdventureEnums.RoomType.BOSS_BATTLE
	reward = service.create_battle_reward(run,room,AdventureEnums.EncounterTier.BOSS)
	var kinds := {}
	for item in reward.get("consumables", []): kinds[item.path] = true
	check(kinds.size() == 3, "首领提供三种不同消耗品")
	run.adventure_flags["pending_reward"] = reward
	var option: Dictionary = reward.consumables[0]
	check(not session.claim_potion(str(option.id)), "满包不能领取")
	check(session.discard_bag_item(holder.adventure_character_id, holder.inventory[0].stack_id), "奖励中整理")
	check(session.claim_potion(str(option.id)) and not session.claim_potion(str(reward.consumables[1].id)), "三选一且不会重复领取")
	session.save_store.delete_save()
	session.free()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("RANGER_SUPPLY: " + label)
