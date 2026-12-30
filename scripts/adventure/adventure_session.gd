extends Node
class_name AdventureSessionService

const CurseCatalog = preload("res://scripts/curses/curse_catalog.gd")

signal state_changed
signal status_message(message: String)
signal operation_failed(message: String)

const MAP_SCENE_PATH := "res://scenes/adventure_map_scene.tscn"
const BATTLE_SCENE_PATH := "res://scenes/battle_scene.tscn"
const HERO_PATHS := [
	"res://resources/characters/battle_warrior_state.tres",
	"res://resources/characters/battle_ranger_state.tres",
	"res://resources/characters/battle_druid_state.tres",
]

var current_run: PartyRunState
var definition := AdventureDefinition.new()
var map_generator := AdventureMapGenerator.new()
var save_store := AdventureSaveStore.new()
var reward_service := AdventureRewardService.new()
var pending_battle_scenario: BattleScenario
var random_command_active := false
var random_command_message := ""
var random_command_enter_battle := false


func _ready() -> void:
	if is_inside_tree() and self == get_node_or_null("/root/AdventureSession") and OS.get_cmdline_user_args().has("--main-menu-diagnostics"):
		save_store = AdventureSaveStore.new("main_menu_diagnostic_autoload", "main_menu_diagnostic_legacy")
	definition.floor_count = 2
	current_run = save_store.load_run()
	if current_run == null or current_run.pending_transaction == null:
		return
	match current_run.pending_transaction.transaction_type:
		AdventureEnums.TransactionType.BATTLE:
			_rebuild_pending_battle_scenario()
		AdventureEnums.TransactionType.MOVE:
			_finish_pending_move()
		AdventureEnums.TransactionType.SHOP:
			var recovered := AdventureShopService.apply_pending_restock(current_run)
			if recovered.get("ok", false):
				_save_only()


func ensure_run() -> PartyRunState:
	if current_run == null:
		if save_store.load_status != AdventureSaveSchema.LoadStatus.NONE:
			return null
		start_new_demo()
	return current_run


func start_new_demo(seed_value: int = 0) -> PartyRunState:
	var result := start_new_game(seed_value, true)
	if not result.ok:
		report_failure(result.message)
		return null
	status_message.emit("新的两层冒险已生成。")
	return current_run


func get_menu_state() -> Dictionary:
	return AdventureRunLifecycle.get_menu_state(self)


func start_new_game(seed_value: int = 0, confirmed: bool = false, party: Array[ExpeditionMember] = []) -> Dictionary:
	return AdventureRunLifecycle.start_new_game(self, seed_value, confirmed, party)


func prepare_continue() -> Dictionary:
	return AdventureRunLifecycle.prepare_continue(self)


func prepare_return_to_menu(from_battle: bool) -> Dictionary:
	return AdventureRunLifecycle.prepare_return_to_menu(self, from_battle)


func restart_same_seed() -> void:
	var seed_value := current_run.run_seed if current_run != null else 0
	start_new_demo(seed_value)


func equip_inventory_item(hero_id: String, stack_id: String, slot: String) -> Dictionary:
	if not random_command_active:
		var result_value: Variant = AdventureRunCommand.execute(self, equip_inventory_item.bind(hero_id, stack_id, slot))
		return result_value if result_value is Dictionary else _failure("无法创建冒险草稿。")
	if not _can_manage_inventory():
		return _failure("战斗期间不能更换装备。")
	var hero := _get_hero(hero_id)
	if hero == null:
		return _failure("没有找到要整理装备的角色。")
	var result := CharacterEquipmentModel.equip_inventory_stack_to_slot(hero, stack_id, slot)
	if not bool(result.get("success", false)):
		return _failure(str(result.get("message", "换装失败。")))
	_save_and_emit("%s：%s" % [hero.get_character_name(), str(result.get("message", "换装完成。"))])
	return {"ok": true, "message": result.get("message", ""), "result": result}


func unequip_item(hero_id: String, slot: String) -> Dictionary:
	if not random_command_active:
		var result_value: Variant = AdventureRunCommand.execute(self, unequip_item.bind(hero_id, slot))
		return result_value if result_value is Dictionary else _failure("无法创建冒险草稿。")
	if not _can_manage_inventory():
		return _failure("战斗期间不能更换装备。")
	var hero := _get_hero(hero_id)
	if hero == null:
		return _failure("没有找到要整理装备的角色。")
	var result := CharacterEquipmentModel.unequip_slot_to_inventory(hero, slot)
	if not bool(result.get("success", false)):
		return _failure(str(result.get("message", "卸装失败。")))
	_save_and_emit("%s：%s" % [hero.get_character_name(), str(result.get("message", "卸装完成。"))])
	return {"ok": true, "message": result.get("message", ""), "result": result}


func sort_inventory() -> Dictionary:
	if not random_command_active:
		var result_value: Variant = AdventureRunCommand.execute(self, sort_inventory)
		return result_value if result_value is Dictionary else _failure("无法创建冒险草稿。")
	if not _can_manage_inventory():
		return _failure("战斗期间不能整理背包。")
	var bag := shared_bag()
	if bag == null or not CharacterEquipmentModel.sort_inventory(bag):
		return _failure("整理背包失败。")
	_save_and_emit("共享背包已按装备位和品质整理。")
	return {"ok": true, "message": "背包整理完成。"}


func set_enemy_health_percent(value: int) -> bool:
	var run := ensure_run()
	var resolved_value := clampi(value, 1, 1000)
	if run.enemy_health_percent == resolved_value:
		return true
	run.enemy_health_percent = resolved_value
	_save_and_emit("测试设置：后续战斗的怪物生命为 %d%%。" % resolved_value)
	return true


func request_move(target_room_id: String, operation_id: String = "") -> Dictionary:
	var run := ensure_run()
	if run == null or run.run_complete or run.run_failed or run.floor_state == null:
		return _failure("本次冒险不可继续。")
	if has_pending_reward() or has_pending_event_reward() or not run.floor_state.get_current_room().runtime_data.get("waiting", []).is_empty():
		return _failure("请先领取或放弃当前地点的剩余奖励。")
	var serial := int(run.adventure_flags.get("move_serial", 0)) + 1
	var id := operation_id if not operation_id.is_empty() else "move_%d" % serial
	var original_pending := run.pending_transaction.to_dict()
	var original_flags := run.adventure_flags.duplicate(true)
	var result := AdventureMapOperationService.prepare_move(run, target_room_id, id)
	if not result.ok:
		return _failure(str(result.message))
	if result.get("duplicate", false):
		return result
	run.adventure_flags["move_serial"] = serial
	if not _save_only():
		run.pending_transaction = PendingAdventureTransaction.from_dict(original_pending)
		run.adventure_flags = original_flags
		return _failure("移动尚未保存，未应用探索代价。")
	return _finish_pending_move()


func _finish_pending_move() -> Dictionary:
	var outcome: Variant = AdventureRunCommand.execute(self, _apply_and_activate_pending_move)
	return outcome if outcome is Dictionary else _failure("无法恢复移动。")

func _apply_and_activate_pending_move() -> Dictionary:
	var result := AdventureMapOperationService.apply_pending_move(current_run)
	if not result.ok:
		return result
	current_run.commit_transaction()
	var room := current_run.floor_state.get_current_room()
	if not _activate_current_room(room):
		return _failure("已抵达房间，但战斗未能建立；请重试。")
	result["room"] = room
	result["battle"] = has_pending_battle()
	_save_and_emit("抵达%s，危险 %d。" % [room.get_display_name(), current_run.floor_state.danger])
	return result


func _activate_current_room(room: AdventureRoomState) -> bool:
	if room == null or room.completed:
		return true
	if room.is_combat_room():
		return _prepare_battle_transaction(room, get_current_encounter_tier())
	if room.room_type == AdventureEnums.RoomType.CHEST:
		var reward := reward_service.create_chest_reward(current_run, room)
		if reward.is_empty():
			return false
		current_run.adventure_flags["pending_reward"] = reward
		current_run.begin_transaction(AdventureEnums.TransactionType.REWARD, "chest_%s" % room.room_id, {"room_id": room.room_id})
		room.completed = true
		return true
	if room.room_type == AdventureEnums.RoomType.EVENT:
		if room.content_id == "salvage" and not room.runtime_data.has("deck_gold"):
			room.runtime_data.deck_gold = true
			current_run.add_gold(10)
		ChapterEvents.prepare(current_run, room)
		current_run.begin_transaction(AdventureEnums.TransactionType.EVENT, "event_%s" % room.room_id, {"room_id": room.room_id})
	elif room.room_type == AdventureEnums.RoomType.SHELTER:
		if not room.camp_visit_closed and not room.rest_used:
			return rest_at_current_shelter()
	return true


func get_current_encounter_tier() -> int:
	var run := ensure_run()
	if run == null or run.floor_state == null:
		return AdventureEnums.EncounterTier.WEAK
	return AdventureEncounterContent.ordinary_tier(run.floor_state.normal_battle_victories)


func start_current_battle() -> bool:
	if has_pending_battle():
		return resume_pending_battle()
	var run := ensure_run()
	var room := run.floor_state.get_current_room() if run != null and run.floor_state != null else null
	if room == null or not room.is_combat_room() or room.completed:
		return false
	var tier := get_current_encounter_tier()
	if room.room_type == AdventureEnums.RoomType.ELITE_BATTLE:
		tier = AdventureEnums.EncounterTier.ELITE
	elif room.room_type == AdventureEnums.RoomType.BOSS_BATTLE:
		tier = AdventureEnums.EncounterTier.BOSS
	if not _prepare_battle_transaction(room, tier):
		return false
	return _enter_pending_battle_scene()


func resume_pending_battle() -> bool:
	if current_run == null or current_run.pending_transaction == null \
		or current_run.pending_transaction.transaction_type != AdventureEnums.TransactionType.BATTLE:
		return false
	if pending_battle_scenario == null:
		_rebuild_pending_battle_scenario()
	return _enter_pending_battle_scene()


func restart_pending_battle() -> bool:
	if current_run == null or current_run.pending_transaction == null \
			or current_run.pending_transaction.transaction_type != AdventureEnums.TransactionType.BATTLE:
		return false
	_rebuild_pending_battle_scenario()
	return _enter_pending_battle_scene()


func consume_pending_battle_scenario() -> BattleScenario:
	return pending_battle_scenario


func has_pending_battle() -> bool:
	return current_run != null and current_run.pending_transaction != null \
		and current_run.pending_transaction.transaction_type == AdventureEnums.TransactionType.BATTLE \
		and not current_run.pending_transaction.committed


func pending_battle_grants_reward() -> bool:
	if not has_pending_battle():
		return false
	var payload := current_run.pending_transaction.payload
	var room := current_run.floor_state.get_room(str(payload.get("room_id", ""))) if current_run.floor_state != null else null
	if room == null or room.is_overrun():
		return false
	return (payload.get("event_id") == "salvage" or not bool(payload.get("event_battle", false)) \
			or not AdventureBattleDangerService.drops(payload.danger_snapshot, current_run.floor_state).is_empty())


func complete_pending_battle(result: BattleResult) -> void:
	if not resolve_pending_battle_result(result):
		return
	get_tree().change_scene_to_file(MAP_SCENE_PATH)


func resolve_pending_battle_result(result: BattleResult) -> bool:
	var resolved: Variant = AdventureRunCommand.execute(self, _resolve_pending_battle_result.bind(result))
	return resolved is bool and resolved

func _resolve_pending_battle_result(result: BattleResult) -> bool:
	if result == null or current_run == null or current_run.pending_transaction == null:
		return false
	var transaction := current_run.pending_transaction
	if transaction.transaction_type != AdventureEnums.TransactionType.BATTLE:
		return not result.battle_id.is_empty() and result.battle_id == str(current_run.adventure_flags.get("last_completed_battle_id", ""))
	var payload := transaction.payload
	if result.battle_id != str(payload.get("battle_id", "")) or result.battle_id.is_empty() \
			or not BattleRandomContext.is_valid_snapshot(result.battle_rng_after) \
			or result.battle_rng_after.seed != payload.battle_rng_start.seed:
		return false
	if not AdventureBattlePartyCommit.apply(current_run, result):
		return false
	# 此方法在AdventureRunCommand草稿中执行；游标、结果与奖励只提交一次。
	current_run.random_streams.get_stream(&"battle").state = int(result.battle_rng_after.state)
	current_run.adventure_flags["last_completed_battle_id"] = result.battle_id
	var room := current_run.floor_state.get_room(str(payload.get("room_id", ""))) \
		if current_run.floor_state != null else null
	var event_battle := bool(payload.get("event_battle", false))
	var curse_drops := AdventureBattleDangerService.drops(payload.danger_snapshot, current_run.floor_state)
	pending_battle_scenario = null
	if not result.victory:
		current_run.run_failed = true
		current_run.commit_transaction()
		_save_only()
		return true
	for hero in current_run.party:
		if hero != null and result.downed_hero_ids.has(hero.adventure_character_id):
			hero.current_health = 1
	current_run.add_gold(int(payload.get("adventure_effects", {}).get("powers", {}).get("gold", 0)))
	if room != null and room.is_overrun():
		# 拦截战保留战斗内强化和奇物效果，直接结算金币，不抽取任何战利品。
		room.completed = true
		current_run.add_gold(AdventureDangerService.OVERRUN_GOLD)
		current_run.commit_transaction()
		curse_drops.clear()
	elif event_battle and payload.get("event_id") != "salvage":
		if room == null or room.content_id != payload.event_id or not ChapterEvents.new(self).victory():
			return false
		current_run.commit_transaction()
	elif room != null:
		room.completed = true
		if room.room_type == AdventureEnums.RoomType.NORMAL_BATTLE:
			current_run.floor_state.normal_battle_victories += 1
		var tier := int(payload.get("encounter_tier", AdventureEnums.EncounterTier.WEAK))
		var source := room
		if event_battle:
			# 沉船守卫只复用精英奖励，原地图格仍是已完成的事件。
			source = AdventureRoomState.from_dict(room.to_dict())
			source.room_type = AdventureEnums.RoomType.ELITE_BATTLE
		var reward := reward_service.create_battle_reward(current_run, source, tier)
		_prepare_resource_rewards(source, reward)
		current_run.adventure_flags["pending_reward"] = reward
		current_run.begin_transaction(AdventureEnums.TransactionType.REWARD, "reward_%s" % room.room_id, {"room_id": room.room_id})
	else:
		current_run.commit_transaction()
	# 本场用入场前的胜场数生成奖励。事件、精英和首领也只在胜利事务中计入一次。
	if current_run.floor_state != null:
		current_run.floor_state.battle_victories += 1
	if not AdventureCurseReward.attach(current_run, room, result.battle_id, curse_drops):
		return false
	_save_only()
	return true


func claim_reward_curse(battle_id: String, id: String, hero_id: String) -> bool:
	return bool(AdventureRunCommand.execute(self, AdventureCurseReward.claim.bind(self, battle_id, id, hero_id)))


func decline_reward_curse(battle_id: String, id: String) -> bool:
	return bool(AdventureRunCommand.execute(self, AdventureCurseReward.claim.bind(self, battle_id, id, "", true)))


func has_pending_reward() -> bool:
	if current_run == null:
		return false
	var reward = current_run.adventure_flags.get("pending_reward", {})
	return reward is Dictionary and not (reward as Dictionary).is_empty() and not bool((reward as Dictionary).get("settled", false))


func get_pending_reward() -> Dictionary:
	if not has_pending_reward():
		return {}
	return (current_run.adventure_flags.get("pending_reward", {}) as Dictionary).duplicate(true)


func has_pending_event_reward() -> bool:
	if current_run == null:
		return false
	var reward = current_run.adventure_flags.get("pending_event_reward", {})
	return reward is Dictionary and not (reward as Dictionary).is_empty()


func get_pending_event_reward() -> Dictionary:
	if not has_pending_event_reward():
		return {}
	return (current_run.adventure_flags.get("pending_event_reward", {}) as Dictionary).duplicate(true)


func claim_pending_event_reward(action_id: String, hero_id: String = "", candidate_id: String = "") -> Dictionary:
	var result: Variant = AdventureRunCommand.execute(self, _claim_pending_event_reward.bind(action_id, hero_id, candidate_id))
	return result if result is Dictionary else _failure("无法准备事件奖励。")

func _claim_pending_event_reward(action_id: String, hero_id: String, candidate_id: String) -> Dictionary:
	if not has_pending_event_reward():
		return _failure("当前没有待选择的事件奖励。")
	var reward := current_run.adventure_flags["pending_event_reward"] as Dictionary
	var hero := _get_hero(hero_id)
	if action_id == "card" and hero == null:
		return _failure("请选择奖励接收者。")
	match action_id:
		"equipment":
			if not str(reward.get("claimed_equipment", "")).is_empty():
				return _failure("已经选择过装备奖励。")
			var candidate := _find_reward_candidate(reward.get("equipment", []) as Array, candidate_id)
			if candidate.is_empty():
				return _failure("所选装备不在本次候选中。")
			var path := str(candidate.get("path", ""))
			var result: Dictionary
			if AdventureQuestDelivery.is_delivery(reward):
				result = AdventureQuestDelivery.exchange(shared_bag(), _current_room_of_type(AdventureEnums.RoomType.SHELTER), reward, path, reward_service)
			else:
				result = _store_reward_item(path)
			if not bool(result.get("ok", false)):
				return result
			current_run.mark_equipment_reward_drawn(str(candidate.get("path", "")))
			reward["claimed_equipment"] = candidate_id
			_save_and_emit(result.message)
			return result
		"card":
			var claimed_cards := reward.get("claimed_cards", {}) as Dictionary
			if claimed_cards.has(hero_id):
				return _failure("%s 已经选择过职业牌。" % hero.get_character_name())
			var candidate := _find_reward_candidate(reward.get("cards", []) as Array, candidate_id)
			if candidate.is_empty() or str(candidate.get("hero_id", "")) != hero_id:
				return _failure("该卡牌不属于所选角色的候选。")
			var stack := reward_service.create_card_stack(
				StringName(candidate.get("card_id", "")),
				hero.allocate_instance_id(),
				hero.character_data.character_class
			)
			if stack == null:
				return _failure("所选卡牌资源无效。")
			hero.deck.append(stack)
			if reward.get("kind") == "cycle_ritual":
				# 仪式不推进地图事件，领牌与释放冒险操作锁同时提交。
				current_run.adventure_flags.erase("pending_event_reward")
				return {"ok": true, "message": "轮回仪式完成。"}
			claimed_cards[hero_id] = candidate_id
			reward["claimed_cards"] = claimed_cards
			_save_and_emit("%s 获得卡牌「%s」。" % [hero.get_character_name(), str(candidate.get("name", "卡牌"))])
			return {"ok": true, "message": "卡牌选择已锁定。"}
	return _failure("未知的事件奖励选择。")


func settle_pending_event_reward() -> Dictionary:
	var outcome: Variant = AdventureRunCommand.execute(self, _settle_pending_event_reward)
	return outcome if outcome is Dictionary else _failure("奖励尚未结算。")


func _settle_pending_event_reward() -> Dictionary:
	if not has_pending_event_reward():
		return _failure("当前没有待结算的事件奖励。")
	var reward := current_run.adventure_flags["pending_event_reward"] as Dictionary
	if int(reward.get("required_equipment", 0)) > 0 and str(reward.get("claimed_equipment", "")).is_empty():
		return _failure("请先选择 1 件装备。")
	var required_hero_ids := reward.get("required_card_hero_ids", []) as Array
	var claimed_cards := reward.get("claimed_cards", {}) as Dictionary
	for hero_id_value in required_hero_ids:
		if not claimed_cards.has(str(hero_id_value)):
			return _failure("请为每名冒险者各选择 1 张职业牌。")
	var room := current_run.floor_state.get_room(str(reward.get("room_id", ""))) if current_run.floor_state != null else null
	current_run.adventure_flags.erase("pending_event_reward")
	if room != null and bool(reward.get("complete_room", true)):
		room.completed = true
	_finish_event_decision()
	var message := str(reward.get("completion_message", "事件奖励结算完成。"))
	_save_and_emit(message)
	return {"ok": true, "message": message, "completed": room != null and room.completed}


func claim_reward_resource(resource_key: String) -> bool:
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, claim_reward_resource.bind(resource_key)))
	if not has_pending_reward() or resource_key != "gold":
		return false
	var reward := current_run.adventure_flags["pending_reward"] as Dictionary
	var claimed := reward.get("claimed_resources", []) as Array
	var amount := int(reward.get(resource_key, 0))
	if amount <= 0 or claimed.has(resource_key):
		return false
	claimed.append(resource_key)
	reward["claimed_resources"] = claimed
	current_run.add_gold(amount)
	var label := "金币"
	_save_and_emit("已领取%s ×%d。" % [label, amount])
	return true


func claim_reward_candidate(candidate_id: String) -> bool:
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, claim_reward_candidate.bind(candidate_id)))
	if not has_pending_reward():
		return false
	var reward := current_run.adventure_flags["pending_reward"] as Dictionary
	for card_data in reward.get("cards", []):
		if not (card_data is Dictionary) or str(card_data.get("id", "")) != candidate_id:
			continue
		var claimed_cards := reward["claimed_cards"] as Array
		if claimed_cards.size() >= int(reward.get("max_cards", 0)) or AdventureRewardService.has_chosen_card(reward, str(card_data.hero_id)):
			return false
		var hero := _get_hero(str(card_data.get("hero_id", "")))
		if hero == null:
			return false
		var stack := reward_service.create_card_stack(
			StringName(card_data.get("card_id", "")),
			hero.allocate_instance_id(),
			hero.character_data.character_class
		)
		if stack == null:
			return false
		hero.deck.append(stack)
		claimed_cards.append(candidate_id)
		_save_and_emit("%s 获得了 %s。" % [hero.get_character_name(), str(card_data.get("name", "卡牌"))])
		return true
	for equipment_data in reward.get("equipment", []):
		if not (equipment_data is Dictionary) or str(equipment_data.get("id", "")) != candidate_id:
			continue
		var claimed_equipment := reward["claimed_equipment"] as Array
		if claimed_equipment.size() >= int(reward.get("max_equipment", 0)) or claimed_equipment.has(candidate_id):
			return false
		var stored := _store_reward_item(str(equipment_data.get("path", "")))
		if not stored.ok:
			return false
		current_run.mark_equipment_reward_drawn(str(equipment_data.get("path", "")))
		claimed_equipment.append(candidate_id)
		_save_and_emit(stored.message)
		return true
	return false


func settle_pending_reward() -> bool:
	return bool(AdventureRunCommand.execute(self, _settle_pending_reward))


func _settle_pending_reward() -> bool:
	if not has_pending_reward():
		return false
	var reward := current_run.adventure_flags["pending_reward"] as Dictionary
	reward["settled"] = true
	var room := current_run.floor_state.get_room(str(reward.get("room_id", "")))
	current_run.commit_transaction()
	if room != null and room.room_type == AdventureEnums.RoomType.BOSS_BATTLE:
		if current_run.floor_index >= current_run.floor_count - 1:
			current_run.run_complete = true
		else:
			current_run.adventure_flags["interfloor_camp"] = true
	_save_and_emit("奖励结算完成。")
	return true


func enter_next_floor() -> bool:
	return bool(AdventureRunCommand.execute(self, _enter_next_floor))

func _enter_next_floor() -> bool:
	if current_run == null or not bool(current_run.adventure_flags.get("interfloor_camp", false)) or has_pending_reward() or has_pending_event_reward():
		return false
	_heal_party_percent(0.25)
	current_run.floor_index += 1
	current_run.floor_state = map_generator.generate(current_run.run_seed, current_run.floor_index, definition, current_run.random_streams)
	AdventureShopService.initialize_map(current_run)
	current_run.adventure_flags.erase("interfloor_camp")
	_save_and_emit("进入第 %d 层。" % (current_run.floor_index + 1))
	return true


func rest_at_current_shelter() -> bool:
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, rest_at_current_shelter))
	return AdventureCamp.rest(self, _current_room_of_type(AdventureEnums.RoomType.SHELTER))


func deliverable_items() -> Array[InventoryStack]:
	var result: Array[InventoryStack] = []
	if not _camp_is_available():
		return result
	var room := _current_room_of_type(AdventureEnums.RoomType.SHELTER)
	var bag := shared_bag()
	if bag != null:
		for stack in bag.inventory:
			if AdventureQuestDelivery.accepts(stack, room):
				result.append(stack)
	return result


func begin_item_delivery(stack_id: String) -> Dictionary:
	var result: Variant = AdventureRunCommand.execute(self, _begin_item_delivery.bind(stack_id))
	return result if result is Dictionary else _failure("无法准备交付奖励。")


func _begin_item_delivery(stack_id: String) -> Dictionary:
	if not _camp_is_available():
		return _failure("当前无法交付道具。")
	var room := _current_room_of_type(AdventureEnums.RoomType.SHELTER)
	var result := AdventureQuestDelivery.begin(current_run, shared_bag(), room, stack_id, reward_service)
	if result.ok:
		_save_and_emit(result.message)
	return result


func use_camp_activity(activity_id: String, hero_id: String = "") -> bool:
	if _current_room_of_type(AdventureEnums.RoomType.SHELTER) == null:
		return false
	return resolve_current_event(activity_id, [] if hero_id.is_empty() else [hero_id]).ok


func use_workbench(operation: StringName, instance_id: String = "") -> bool:
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, use_workbench.bind(operation, instance_id)))
	if not _camp_is_available() or not AdventureSalvageService.perform(current_run, operation, instance_id):
		return false
	_save_and_emit("营地加工完成。剩余 %d 份废料。" % current_run.scrap)
	return true


## 营地调制及背包装配在同一份事务草稿扣料、入包、保存。
func brew_potion(hero_id: String, recipe: StringName) -> bool:
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, brew_potion.bind(hero_id, recipe)))
	var hero := _get_hero(hero_id)
	if not _camp_is_available() or not AdventurePotionService.brew(current_run, hero, recipe):
		return false
	_save_and_emit("已将%s收入共享背包。" % AdventurePotionService.find_recipe(recipe).item_name)
	return true


func change_potion_slot(hero_id: String, slot: int, stack_id: String = "") -> bool:
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, change_potion_slot.bind(hero_id, slot, stack_id)))
	if not _can_manage_inventory() or not AdventurePotionService.change_slot(_get_hero(hero_id), slot, stack_id):
		return false
	_save_and_emit("已更新消耗品栏。")
	return true


func discard_bag_item(stack_id: String) -> bool:
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, discard_bag_item.bind(stack_id)))
	var bag := shared_bag()
	if bag == null or not _can_manage_inventory():
		return false
	for i in range(bag.inventory.size()):
		var stack := bag.inventory[i]
		if stack != null and stack.stack_id == stack_id:
			if AdventureQuestDelivery.locks_item(get_pending_event_reward(), stack_id):
				return false
			CharacterEquipmentModel.remove_inventory_item_at(bag, i)
			if stack.count == 0:
				bag.equipment_adventure_modifiers.erase(stack_id)
			_save_and_emit("已丢弃1件%s。" % stack.item_data.item_name)
			return true
	return false


func claim_potion(candidate_id: String) -> bool:
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, claim_potion.bind(candidate_id)))
	if not has_pending_reward():
		return false
	var reward := current_run.adventure_flags["pending_reward"] as Dictionary
	if reward.get("potion_taken", false):
		return false
	var hero := shared_bag()
	if not has_bag_space():
		return false
	for entry in reward.get("consumables", []):
		if entry.id != candidate_id:
			continue
		var item := load(str(entry.path)) as ConsumableData
		if not CharacterEquipmentModel.add_inventory_item(hero, item):
			return false
		reward["potion_taken"] = true
		_save_and_emit("已领取%s。" % item.item_name)
		return true
	return false


func infuse_card(druid_id: String, target_hero_id: String, stack_id: String, element: int) -> bool:
	var camp_room := _current_room_of_type(AdventureEnums.RoomType.SHELTER)
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, infuse_card.bind(druid_id, target_hero_id, stack_id, element)))
	if camp_room == null or not _camp_is_available():
		return false
	var druid := _get_hero(druid_id)
	var target := _get_hero(target_hero_id)
	if druid == null or target == null or druid.character_data == null \
		or druid.character_data.character_class != CardEnums.CardClass.DRUID \
		or not BattleSurfaceState.BASE_ELEMENTS.has(element):
		return false
	var selected_stack: CardStack
	for stack in target.deck:
		if stack != null and stack.stack_id == stack_id and stack.card_data != null and not stack.card_data.is_curse_card():
			selected_stack = stack
			break
	var existing_modifier := target.card_adventure_modifiers.get(stack_id, {}) as Dictionary
	if selected_stack == null or existing_modifier.has("element") or not AdventureCamp.spend(camp_room, "infusion"):
		return false
	var updated_modifier := existing_modifier.duplicate(true)
	updated_modifier["element"] = element
	target.card_adventure_modifiers[stack_id] = updated_modifier
	_save_and_emit("%s 为 %s 注入了%s元素。" % [druid.get_character_name(), selected_stack.card_data.card_name, BattleSurfaceState.label(element)])
	return true


func get_shop_stock() -> Array[Dictionary]:
	return AdventureShopService.get_stock(_current_room_of_type(AdventureEnums.RoomType.SHOP))


func request_shop_restock(operation_id: String = "") -> Dictionary:
	var result: Variant = AdventureRunCommand.execute(self, _request_shop_restock.bind(operation_id))
	return result if result is Dictionary else _failure("无法准备补货。")

func _request_shop_restock(operation_id: String) -> Dictionary:
	var room := _current_room_of_type(AdventureEnums.RoomType.SHOP)
	if room == null or current_run.run_complete or current_run.run_failed or has_pending_reward() or has_pending_event_reward():
		return _failure("当前不能重访商店。")
	var serial := int(current_run.adventure_flags.get("shop_operation_serial", 0)) + 1
	var id := operation_id if not operation_id.is_empty() else "shop_restock_%d" % serial
	var result := AdventureShopService.prepare_restock(current_run, room.room_id, id)
	if not result.get("ok", false) or result.get("duplicate", false):
		return result
	current_run.adventure_flags["shop_operation_serial"] = serial
	if not _save_only():
		current_run.commit_transaction()
		return _failure("补货尚未保存，未扣除探索代价。")
	result = AdventureShopService.apply_pending_restock(current_run)
	if result.get("ok", false):
		_save_and_emit("商店补充 1 件商品，危险增加 1。")
	return result


func buy_shop_entry(index: int, curse_hero_id := "") -> bool:
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, buy_shop_entry.bind(index, curse_hero_id)))
	var room := _current_room_of_type(AdventureEnums.RoomType.SHOP)
	if room == null or _loadout_change_is_blocked():
		return false
	var stock := AdventureShopService.get_stock(room)
	if index < 0 or index >= stock.size():
		return false
	var entry := stock[index]
	if str(entry.get("kind", "")) == "card" and CardRegistry.get_card(StringName(entry.get("card_id", ""))) == null:
		return false
	var price := int(entry.price)
	var recipient: CharacterState
	var curse: CurseDefinition
	if not curse_hero_id.is_empty():
		recipient = _get_hero(curse_hero_id)
		curse = AdventureShopService.bargain_curse(room, index)
		if recipient == null or curse == null:
			return false
		price = AdventureShopService.half_price(price)
	if bool(entry.get("sold", false)) or not current_run.spend_gold(price):
		return false
	var success := false
	var entry_kind := str(entry.get("kind", ""))
	if entry_kind == "card":
		var hero := _get_hero(str(entry.get("hero_id", "")))
		if hero != null:
			var stack := reward_service.create_card_stack(
				StringName(entry.get("card_id", "")),
				hero.allocate_instance_id(),
				hero.character_data.character_class
			)
			if stack != null:
				hero.deck.append(stack)
				success = true
	else:
		success = _store_reward_item(str(entry.get("path", ""))).ok
	if not success:
		current_run.add_gold(price)
		return false
	# 扣款、入包、受咒和用掉本店机会都在同一份购买草稿中提交。
	var message := "购买了 %s。" % entry.name
	if recipient != null:
		if recipient.acquire_curse(curse) == null:
			return false
		room.runtime_data["market_bargain_used"] = true
		message += "%s 获得%s之业。" % [recipient.get_character_name(), curse.display_name]
	entry["sold"] = true
	stock[index] = entry
	room.shop_stock = stock
	_save_and_emit(message)
	return true


func remove_shop_card(hero_id: String, stack_id: String) -> bool:
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, remove_shop_card.bind(hero_id, stack_id)))
	var room := _current_room_of_type(AdventureEnums.RoomType.SHOP)
	if room == null or bool(room.runtime_data.get("card_removal_used", false)):
		return false
	var hero := _get_hero(hero_id)
	if hero == null or hero.deck.size() <= 1:
		return false
	var selected_stack: CardStack
	for stack in hero.deck:
		if stack != null and stack.stack_id == stack_id and stack.card_data != null and not stack.card_data.is_curse_card():
			selected_stack = stack
			break
	var price := definition.get_economy().get_card_removal_price(current_run.card_removals_used)
	if selected_stack == null or not current_run.spend_gold(price):
		return false
	hero.remove_permanent_card(selected_stack)
	room.runtime_data["card_removal_used"] = true
	current_run.card_removals_used += 1
	_save_and_emit("从 %s 的牌组中移除了 %s。" % [hero.get_character_name(), selected_stack.card_data.card_name])
	return true


func get_current_event_options(room: AdventureRoomState = null) -> Array[Dictionary]:
	if room == null:
		room = current_run.floor_state.get_current_room()
	if room == null or room.completed:
		return []
	return ChapterChoices.new(current_run, room).options


func get_event_definition(room: AdventureRoomState) -> Dictionary:
	if room == null or room.room_type != AdventureEnums.RoomType.EVENT:
		return {}
	var info := AdventureContentCatalog.get_event_definition(room.content_id)
	var d := room.runtime_data
	var details := PackedStringArray()
	match room.content_id:
		"salvage":
			details.append("甲板的 10 金币已送上岸。")
		"market":
			var limit := 1 + int(current_run.adventure_flags.get("bell_repaired", false))
			details.append("本集市已成交 %d/%d 次。每摊限一次，蒙面古物商有 25% 概率到访。" % [d.get("trades", []).size(), limit])
		"bell":
			if room.scouted and d.has("curios"):
				details.append(ChapterChoices.describe(d.curios[0]))
		"weaver", "ward":
			details.append(AdventureEventCurses.preview(room, AdventureEventCurses.OFFERS[room.content_id].option))
		"wages":
			if current_run.adventure_flags.get("choice_sentry") == "watch":
				details.append("有一封信的地址只写着南方，信封上画着一只没有指针的表。")
		"volley":
			for path in d.get("gear", []):
				details.append(ChapterChoices.describe(path))
	if d.has("outcome"):
		details.append(d.outcome)
	info.rules = "\n".join(details)
	return info


func resolve_current_event(option_id: String, picks: Array = []) -> Dictionary:
	var result: Variant = AdventureRunCommand.execute(self, _resolve_current_event.bind(option_id, picks))
	return result if result is Dictionary else _failure("无法保存本次选择。")


func _resolve_current_event(action: String, picks: Array) -> Dictionary:
	if current_run == null or current_run.floor_state == null or has_pending_battle() or has_pending_reward() or has_pending_event_reward():
		return _failure("请先完成当前战斗或奖励。")
	var room := current_run.floor_state.get_current_room()
	var choices := ChapterChoices.new(current_run, room)
	if not choices.valid(action, picks):
		return _failure("当前无法执行该选择，请重新检查代价与目标。")
	if room.room_type == AdventureEnums.RoomType.SHELTER:
		if not _camp_is_available() or not AdventureCamp.apply(self, room, action, picks):
			return _failure("请检查剩余行动和共享背包容量。")
		var message := "扎营行动剩余 %d 次。" % AdventureCamp.remaining(room)
		_save_and_emit(message)
		return {"ok": true, "message": message, "completed": false}
	return ChapterEvents.new(self).resolve(action, picks, int(choices.find(action).cost))


func take_waiting(path: String, abandon := false) -> bool:
	if not random_command_active:
		return bool(AdventureRunCommand.execute(self, take_waiting.bind(path, abandon)))
	var room := current_run.floor_state.get_current_room()
	var waiting: Array = room.runtime_data.get("waiting", [])
	if not waiting.has(path) or has_pending_battle() or has_pending_reward() or has_pending_event_reward():
		return false
	if not abandon:
		if not _store_reward_item(path).ok:
			return false
		if load(path) is EquipmentData:
			current_run.mark_equipment_reward_drawn(path)
	waiting.erase(path)
	return true


func _prepare_battle_transaction(room: AdventureRoomState, tier: int, extra_payload: Dictionary = {}) -> bool:
	if has_pending_battle():
		return str(current_run.pending_transaction.payload.get("room_id", "")) == room.room_id
	var original_room := room.runtime_data.duplicate(true)
	var original_flags := current_run.adventure_flags.duplicate(true)
	var original_random := current_run.random_streams.to_dict()
	var original_pending := current_run.pending_transaction
	var original_scenario := pending_battle_scenario
	var result := AdventureBattleSetupService.try_create_payload(current_run, room, tier, extra_payload)
	if not result.ok:
		report_failure("无法建立战斗：%s" % "；".join(result.errors))
		return false
	var candidate := _build_battle_scenario(result.payload)
	if candidate == null:
		room.runtime_data = original_room
		current_run.adventure_flags = original_flags
		current_run.random_streams = RunRandomStreams.from_dict(original_random)
		report_failure("无法载入战斗布局。")
		return false
	# Do not mutate the original transaction object before persistence succeeds.
	current_run.pending_transaction = PendingAdventureTransaction.new()
	current_run.begin_transaction(AdventureEnums.TransactionType.BATTLE, str(result.payload.battle_id), result.payload)
	pending_battle_scenario = candidate
	if not _save_only():
		room.runtime_data = original_room
		current_run.adventure_flags = original_flags
		current_run.random_streams = RunRandomStreams.from_dict(original_random)
		current_run.pending_transaction = original_pending
		pending_battle_scenario = original_scenario
		return false
	return true


func _rebuild_pending_battle_scenario() -> void:
	if current_run == null or current_run.pending_transaction == null:
		return
	pending_battle_scenario = _build_battle_scenario(current_run.pending_transaction.payload)


func _build_battle_scenario(payload: Dictionary) -> BattleScenario:
	return AdventureBattleScenarioBuilder.build(current_run, payload)


func _roll_chapter_one_abyss(chapter: int, tier: int, battlefield_seed: int) -> bool:
	return AdventureBattleSetupService.roll_chapter_one_abyss(current_run, chapter, tier, battlefield_seed)


func _enter_pending_battle_scene() -> bool:
	if random_command_active:
		random_command_enter_battle = true
		return true
	if pending_battle_scenario == null or pending_battle_scenario.players.is_empty():
		report_failure("没有可以参加战斗的冒险者。")
		return false
	if not _save_only():
		return false
	return get_tree().change_scene_to_file(BATTLE_SCENE_PATH) == OK


func _prepare_resource_rewards(room: AdventureRoomState, reward: Dictionary) -> void:
	reward["gold"] = definition.get_economy().get_battle_gold(room.room_type, current_run.floor_index)
	reward["claimed_resources"] = []


func _find_reward_candidate(candidates: Array, candidate_id: String) -> Dictionary:
	for candidate_data in candidates:
		if candidate_data is Dictionary and str(candidate_data.get("id", "")) == candidate_id:
			return (candidate_data as Dictionary).duplicate(true)
	return {}


func can_store_equipment_reward() -> bool:
	var reward := get_pending_event_reward()
	if AdventureQuestDelivery.is_delivery(reward):
		return AdventureQuestDelivery.pending_slot(shared_bag(), _current_room_of_type(AdventureEnums.RoomType.SHELTER), reward) >= 0
	return has_bag_space()


func _store_reward_item(item_path: String) -> Dictionary:
	if not has_bag_space():
		return _failure("共享背包已满，请先整理。")
	var bag := shared_bag()
	var stack := reward_service.create_item_stack(item_path, bag.allocate_instance_id())
	if stack == null:
		return _failure("奖励物品资源无效。")
	if stack.item_data is CurioData and not AdventureCurios.claim(current_run, stack.item_data):
		return _failure("该奇物已在本局取得。")
	bag.inventory.append(stack)
	return {"ok": true, "message": "「%s」已收入共享背包。" % stack.item_data.item_name}


func _remove_card_stack(hero: CharacterState, stack_id: String) -> String:
	if hero == null:
		return ""
	for stack in hero.deck:
		if stack != null and stack.stack_id == stack_id and stack.card_data != null and not stack.card_data.is_curse_card():
			var card_name := stack.card_data.card_name
			hero.remove_permanent_card(stack)
			return card_name
	return ""


func _heal_party_percent(ratio: float) -> void:
	for hero in current_run.party:
		if hero != null and hero.current_health > 0:
			hero.current_health = mini(hero.get_max_health(), hero.current_health + floori(hero.get_max_health() * ratio))


func _camp_is_available() -> bool:
	if current_run == null or current_run.run_complete or current_run.run_failed or has_pending_battle() or has_pending_reward() or has_pending_event_reward():
		return false
	var room := _current_room_of_type(AdventureEnums.RoomType.SHELTER)
	return (room != null and not room.camp_visit_closed) or bool(current_run.adventure_flags.get("interfloor_camp", false))


func _finish_event_decision() -> void:
	if current_run != null and current_run.pending_transaction != null and current_run.pending_transaction.transaction_type == AdventureEnums.TransactionType.EVENT:
		current_run.commit_transaction()


func _current_room_of_type(room_type: int) -> AdventureRoomState:
	if current_run == null or current_run.floor_state == null:
		return null
	var room := current_run.floor_state.get_current_room()
	return room if room != null and not room.is_overrun() and room.room_type == room_type else null


func _can_manage_inventory() -> bool:
	return current_run != null and not current_run.run_failed and not has_pending_battle() and (
		has_pending_reward() or has_pending_event_reward() or not _loadout_change_is_blocked()
		or current_run.pending_transaction.transaction_type == AdventureEnums.TransactionType.EVENT)


func _loadout_change_is_blocked() -> bool:
	if current_run == null or current_run.run_complete or current_run.run_failed:
		return true
	if has_pending_reward() or has_pending_event_reward():
		return true
	return current_run.pending_transaction != null and not current_run.pending_transaction.committed


func _get_hero(hero_id: String) -> CharacterState:
	if current_run == null:
		return null
	for hero in current_run.party:
		if hero != null and hero.adventure_character_id == hero_id:
			return hero
	return null


## PartyRunState binds every member to one array. Use one stable instance ID
## allocator for new party items, independent of class, health and equipped slots.
func shared_bag() -> CharacterState:
	if current_run != null:
		for member in current_run.party:
			if member != null:
				return member
	return null


func has_bag_space() -> bool:
	var bag := shared_bag()
	return bag != null and bag.get_inventory_item_count() < bag.inventory_capacity


func bag_summary() -> String:
	var bag := shared_bag()
	return "共享背包  %d/%d" % [bag.get_inventory_item_count(), bag.inventory_capacity] if bag != null else "共享背包"


func _save_only() -> bool:
	if random_command_active:
		return true
	if current_run == null:
		return false
	# 非命令入口也可能首次准备待展示候选；保存失败时不能泄漏这次抽取。
	var original_random := current_run.random_streams.to_dict()
	var original_flags := current_run.adventure_flags.duplicate(true)
	var room := current_run.floor_state.get_current_room() if current_run.floor_state != null else null
	var original_room_data: Dictionary = room.runtime_data.duplicate(true) if room != null else {}
	AdventureRandomPreparation.prepare(current_run)
	var error := save_store.save_run(current_run)
	if error != OK:
		current_run.random_streams = RunRandomStreams.from_dict(original_random)
		current_run.adventure_flags = original_flags
		if room != null:
			room.runtime_data = original_room_data
		report_failure("自动存档失败：%s" % error_string(error))
	return error == OK


func _save_and_emit(message: String) -> void:
	if random_command_active:
		random_command_message = message
		return
	_save_only()
	status_message.emit(message)
	state_changed.emit()


func report_failure(message: String) -> void:
	status_message.emit(message)
	operation_failed.emit(message)


func _failure(message: String) -> Dictionary:
	report_failure(message)
	return {"ok": false, "message": message}
