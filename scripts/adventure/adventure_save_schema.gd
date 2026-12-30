extends RefCounted
class_name AdventureSaveSchema

const SLOT_NAME := "adventure_hex_run"
const LEGACY_SLOT_NAME := "adventure_run"
# 危险升档抽取及首胜发放记录无法从旧版战斗倒计时重建。
const VERSION := 25

enum LoadStatus {
	NONE,
	LOADED_PRIMARY,
	RESTORED_BACKUP,
	LEGACY_SAVE_DETECTED,
	UNSUPPORTED_SCHEMA,
	CORRUPT_SAVE,
}

enum PayloadStatus {
	CURRENT,
	UNSUPPORTED,
	CORRUPT,
}


static func get_payload_status(payload: Dictionary) -> PayloadStatus:
	var raw_version = payload.get("version", null)
	if not (raw_version is int or raw_version is float):
		return PayloadStatus.CORRUPT
	if int(raw_version) != raw_version:
		return PayloadStatus.CORRUPT
	if int(raw_version) != VERSION:
		return PayloadStatus.UNSUPPORTED
	if not valid_corruption(payload.get("corruption")):
		return PayloadStatus.CORRUPT
	for key in ["adventure_flags", "equipment_reward_offers", "equipment_class_miss_streaks", "item_modifiers"]:
		if not (payload.get(key, null) is Dictionary):
			return PayloadStatus.CORRUPT
	for key in ["party", "equipment_reward_drawn_paths", "shared_inventory"]:
		if not (payload.get(key, null) is Array):
			return PayloadStatus.CORRUPT
	if not AdventureCurios.valid_inventory(payload.adventure_flags.get("curios_found", []), payload.shared_inventory):
		return PayloadStatus.CORRUPT
	var reward: Variant = payload.adventure_flags.get("pending_reward", {})
	if not reward is Dictionary:
		return PayloadStatus.CORRUPT
	if not AdventureCurseReward.valid(reward, payload.party):
		return PayloadStatus.CORRUPT
	var random_data: Variant = payload.get("random_streams")
	if random_data is Dictionary and random_data.get("version") != RunRandomStreams.VERSION:
		return PayloadStatus.UNSUPPORTED
	if not random_data is Dictionary or not RunRandomStreams.validate(random_data) \
			or not RunRandomStreams.is_int_string(payload.get("run_seed")) or payload.run_seed != random_data.run_seed:
		return PayloadStatus.CORRUPT
	if not _is_valid_floor(payload.get("floor", null)) or not _is_valid_pending(payload.get("pending", null)):
		return PayloadStatus.CORRUPT
	var pending: Dictionary = payload.pending
	if int(pending.type) in [AdventureEnums.TransactionType.MOVE, AdventureEnums.TransactionType.SHOP] and not pending.committed:
		if pending.payload.random_after.run_seed != payload.run_seed:
			return PayloadStatus.CORRUPT
	if int(pending.type) == AdventureEnums.TransactionType.BATTLE and not pending.committed:
		var battle: Dictionary = pending.payload
		if not BattleRandomContext.is_valid_snapshot(battle.get("battle_rng_start")) \
				or not battle.get("battle_id") is String or battle.battle_id.is_empty() \
				or battle.battle_rng_start != random_data.streams.battle:
			return PayloadStatus.CORRUPT
		if not _is_integer(battle.get("enemy_chapter")) or not AdventureEnemySnapshot.validate(battle.get("enemy_archetypes"), battle.get("enemy_configs"), int(battle.enemy_chapter)):
			return PayloadStatus.CORRUPT
		if not AdventureBattleDangerService.valid_snapshot(battle, payload.floor):
			return PayloadStatus.CORRUPT
		var generation: Variant = battle.get("battlefield_generation_version")
		if not _is_integer(generation):
			return PayloadStatus.CORRUPT
		if int(generation) != 2:
			return PayloadStatus.UNSUPPORTED
		if int(generation) == 2:
			if not battle.get("battlefield_layout") is Dictionary:
				return PayloadStatus.CORRUPT
			var layout: Dictionary = battle.battlefield_layout
			if _is_integer(layout.get("version")) and int(layout.version) != BattleLayoutSnapshot.VERSION:
				return PayloadStatus.UNSUPPORTED
			if not BattleLayoutSnapshot.validate(layout).is_empty():
				return PayloadStatus.CORRUPT
			if not battle.get("enemy_archetypes") is Array or battle.enemy_archetypes.is_empty() \
					or layout.enemy_cells.size() != battle.enemy_archetypes.size():
				return PayloadStatus.CORRUPT
	if not _is_integer(payload.get("scrap", 0)) or int(payload.get("scrap", 0)) < 0:
		return PayloadStatus.CORRUPT
	if not CardSaveReferences.validate(payload) or not CardSaveReferences.validate_instances(payload):
		return PayloadStatus.CORRUPT
	return PayloadStatus.CURRENT


static func get_version_status(payload: Dictionary) -> PayloadStatus:
	var raw_version = payload.get("version", null)
	if not (raw_version is int or raw_version is float):
		return PayloadStatus.CORRUPT
	if int(raw_version) != raw_version:
		return PayloadStatus.CORRUPT
	if int(raw_version) != VERSION:
		return PayloadStatus.UNSUPPORTED
	var random_data: Variant = payload.get("random_streams")
	if random_data is Dictionary and random_data.get("version") != RunRandomStreams.VERSION:
		return PayloadStatus.UNSUPPORTED
	return PayloadStatus.CURRENT


static func _is_rng_string(value: Variant) -> bool:
	return value is String and not (value as String).is_empty() and (value as String).is_valid_int()


static func _is_valid_floor(value: Variant) -> bool:
	if not (value is Dictionary):
		return false
	var floor := value as Dictionary
	for key in ["floor_index", "floor_seed", "grid_size", "rooms", "current_room_id", "danger", "normal_battle_victories"]:
		if not floor.has(key):
			return false
	if not _is_integer(floor["floor_index"]) or not _is_integer(floor["floor_seed"]) or not _is_integer(floor["danger"]):
		return false
	var chance: Variant = floor.get("mystery_battle_chance")
	if not _is_integer(chance) or chance < AdventureFloorState.MYSTERY_CHANCE_STEP or chance > 100 or int(chance) % AdventureFloorState.MYSTERY_CHANCE_STEP != 0:
		return false
	var curses: Variant = floor.get("danger_curses")
	var offered: Variant = floor.get("offered_curse_count")
	if floor.danger < 0 or not curses is Array or curses.size() != AdventureDangerService.curse_count(int(floor.danger)):
		return false
	if not _is_integer(offered) or offered < 0 or offered > curses.size():
		return false
	for id in curses:
		if not id is String or curses.count(id) != 1 or not AdventureCursePool.is_ordinary(EnemyCatalogRouter.chapter_for_floor(int(floor.floor_index)), id):
			return false
	var wins: Variant = floor.get("battle_victories", 0)
	if not _is_integer(floor["normal_battle_victories"]) or not _is_integer(wins) or wins < 0:
		return false
	if not (floor["grid_size"] is Array) or (floor["grid_size"] as Array).size() != 2:
		return false
	for coordinate in floor["grid_size"] as Array:
		if not _is_integer(coordinate):
			return false
	if not (floor["rooms"] is Array) or (floor["rooms"] as Array).is_empty():
		return false
	if not (floor["current_room_id"] is String) or (floor["current_room_id"] as String).is_empty():
		return false
	var room_ids := {}
	var cells := {}
	var altars := 0
	var chests := 0
	for room_value in floor["rooms"] as Array:
		if not _is_valid_room(room_value, room_ids, cells):
			return false
		if room_value.scouted and not room_value.content_revealed:
			return false
		if room_value.runtime_data.has("market_curse") or room_value.runtime_data.has("market_bargain_used"):
			var curse_id: Variant = room_value.runtime_data.get("market_curse")
			if int(room_value.type) != AdventureEnums.RoomType.SHOP or int(room_value.back_type) != AdventureEnums.BackType.MYSTERY:
				return false
			if not curse_id is String or not AdventureCursePool.is_ordinary(EnemyCatalogRouter.chapter_for_floor(int(floor.floor_index)), curse_id):
				return false
			if room_value.runtime_data.has("market_bargain_used") and (not room_value.visited or room_value.runtime_data.market_bargain_used != true):
				return false
		if int(room_value.type) == AdventureEnums.RoomType.MYSTERY:
			if int(room_value.back_type) != AdventureEnums.BackType.MYSTERY or room_value.content_id != "mystery":
				return false
			if room_value.visited != room_value.runtime_data.has("overrun"):
				return false
		if room_value.runtime_data.has("overrun"):
			if room_value.runtime_data.overrun != true or not room_value.visited or floor.danger <= AdventureDangerService.LIMIT:
				return false
			if int(room_value.type) in [AdventureEnums.RoomType.SHELTER, AdventureEnums.RoomType.BOSS_BATTLE, AdventureEnums.RoomType.START]:
				return false
			var intercept: Variant = room_value.runtime_data.get("encounter")
			if not intercept is Dictionary or intercept.get("tier") != AdventureEnums.EncounterTier.STRONG:
				return false
		if int(room_value.type) == AdventureEnums.RoomType.EVENT and not AdventureEventCurses.valid(room_value, EnemyCatalogRouter.chapter_for_floor(int(floor.floor_index))):
			return false
		if int(room_value.type) == AdventureEnums.RoomType.CHEST:
			chests += 1
			if int(room_value.back_type) != AdventureEnums.BackType.MYSTERY or room_value.content_id != "chest":
				return false
			if room_value.completed and not room_value.visited:
				return false
		if int(room_value.type) == AdventureEnums.RoomType.ALTAR:
			altars += 1
			if int(room_value.back_type) != AdventureEnums.BackType.ALTAR or room_value.content_id != "altar":
				return false
			var used: Variant = room_value.runtime_data.get("purifications", 0)
			var paid: Variant = room_value.runtime_data.get("substitutions", 0)
			if not _is_integer(used) or not _is_integer(paid) or used < 0 or paid < 0 or paid > mini(2, int(used)) or (room_value.completed and used != 0):
				return false
		var pending_elite: bool = room_value.runtime_data.get("encounter_pending", false) == true
		if room_value.runtime_data.has("encounter_pending") and not pending_elite:
			return false
		if pending_elite and (EnemyCatalogRouter.chapter_for_floor(int(floor.floor_index)) != 1 or int(room_value.type) != AdventureEnums.RoomType.ELITE_BATTLE or bool(room_value.completed) or room_value.runtime_data.has("encounter")):
			return false
		if int(room_value.type) in [AdventureEnums.RoomType.NORMAL_BATTLE, AdventureEnums.RoomType.ELITE_BATTLE, AdventureEnums.RoomType.BOSS_BATTLE] \
				and not room_value.runtime_data.has("encounter") and not pending_elite:
			return false
		if room_value.rest_used:
			var actions: Variant = room_value.runtime_data.get("actions")
			if int(room_value.type) != AdventureEnums.RoomType.SHELTER or not actions is Array or actions.size() > 3:
				return false
			for action in actions:
				if not action is String or actions.count(action) != 1:
					return false
		if int(room_value.type) == AdventureEnums.RoomType.EVENT:
			if not AdventureContentCatalog.EVENT_DEFINITIONS.has(room_value.content_id):
				return false
			if room_value.content_id in ["supper", "nail"] and not room_value.runtime_data.has("encounter"):
				return false
		for key in ["encounter"]:
			if not room_value.runtime_data.has(key):
				continue
			var encounter: Variant = room_value.runtime_data[key]
			if not encounter is Dictionary or not AdventureEnemySnapshot.validate(encounter.get("enemies"), encounter.get("enemy_configs"), EnemyCatalogRouter.chapter_for_floor(int(floor.floor_index))):
				return false
			if not _is_integer(encounter.get("tier")) or not AdventureBattleDangerService.valid_lineup(encounter, int(encounter.tier)):
				return false
	return altars == 1 and chests == AdventureContentAllocator.CHEST_COUNT and room_ids.has(floor["current_room_id"])


static func _is_valid_room(value: Variant, room_ids: Dictionary, cells: Dictionary) -> bool:
	if not (value is Dictionary):
		return false
	var room := value as Dictionary
	for key in ["id", "cell", "back_type", "type", "content_id", "visited", "completed", "content_revealed", "scouted", "shop_stock", "shop_initialized", "shop_restock_count", "camp_visit_closed", "shelter_type", "rest_used", "runtime_data"]:
		if not room.has(key):
			return false
	if not (room["id"] is String) or (room["id"] as String).is_empty() or room_ids.has(room["id"]):
		return false
	if not (room["cell"] is Array) or (room["cell"] as Array).size() != 2:
		return false
	var cell_values := room["cell"] as Array
	if not _is_integer(cell_values[0]) or not _is_integer(cell_values[1]):
		return false
	var cell_id := "%d,%d" % [int(cell_values[0]), int(cell_values[1])]
	if cells.has(cell_id):
		return false
	if not _is_integer(room["back_type"]) or not _is_integer(room["type"]) or not _is_integer(room["shop_restock_count"]) or not _is_integer(room["shelter_type"]):
		return false
	if not (room["content_id"] is String) or (room["content_id"] as String).is_empty():
		return false
	for key in ["visited", "completed", "content_revealed", "scouted", "shop_initialized", "camp_visit_closed", "rest_used"]:
		if not (room[key] is bool):
			return false
	if not (room["shop_stock"] is Array) or not (room["runtime_data"] is Dictionary):
		return false
	if bool(room["shop_initialized"]) and (room["shop_stock"] as Array).is_empty():
		return false
	var has_offer := false
	for stock_value in room["shop_stock"] as Array:
		if not _is_valid_shop_stock_entry(stock_value):
			return false
		if stock_value.has("curse_offer"):
			if has_offer or stock_value.curse_offer != true or stock_value.kind not in ["equipment", "relic"]:
				return false
			if not room.runtime_data.has("market_curse") or (room.runtime_data.has("market_bargain_used") and not stock_value.sold):
				return false
			has_offer = true
	room_ids[room["id"]] = true
	cells[cell_id] = true
	return true


static func _is_valid_shop_stock_entry(value: Variant) -> bool:
	if not (value is Dictionary):
		return false
	var entry := value as Dictionary
	for key in ["kind", "name", "price", "hero_id", "sold"]:
		if not entry.has(key):
			return false
	if str(entry["kind"]) not in ["card", "equipment", "consumable", "relic"]:
		return false
	var reference := "card_id" if entry["kind"] == "card" else "path"
	return entry["kind"] is String and (entry.get(reference) is String or entry.get(reference) is StringName) and entry["name"] is String \
		and _is_integer(entry["price"]) and int(entry["price"]) >= 0 \
		and entry["hero_id"] is String and entry["sold"] is bool


static func _is_valid_pending(value: Variant) -> bool:
	if not (value is Dictionary):
		return false
	var pending := value as Dictionary
	for key in ["type", "id", "payload", "committed"]:
		if not pending.has(key):
			return false
	if not _is_integer(pending["type"]) or not (pending["id"] is String) \
			or not (pending["payload"] is Dictionary) or not (pending["committed"] is bool):
		return false
	if bool(pending["committed"]):
		return true
	var payload := pending["payload"] as Dictionary
	var transaction_type := int(pending["type"])
	var operation_id := str(pending["id"])
	if transaction_type == AdventureEnums.TransactionType.MOVE:
		return _is_valid_map_operation_payload(payload, operation_id, true)
	if transaction_type == AdventureEnums.TransactionType.SHOP:
		var result: Variant = payload.get("result", null)
		return _is_valid_map_operation_payload(payload, operation_id, false) \
			and _is_valid_random_snapshot(payload.get("random_after")) \
			and result is Dictionary and _is_valid_shop_stock_entry((result as Dictionary).get("item", null))
	return true


static func _is_valid_map_operation_payload(payload: Dictionary, operation_id: String, is_move: bool) -> bool:
	var floor_after = payload.get("floor_after", null)
	var result = payload.get("result", null)
	if not _is_valid_random_snapshot(payload.get("random_after")):
		return false
	if not (floor_after is Dictionary) or not _is_valid_floor(floor_after as Dictionary) \
			or not (result is Dictionary):
		return false
	var result_data := result as Dictionary
	if not (result_data.get("ok", null) is bool) or not bool(result_data["ok"]) \
			or not (result_data.get("operation_id", null) is String) \
			or str(result_data["operation_id"]).is_empty() \
			or str(result_data["operation_id"]) != operation_id \
			or not _is_integer(result_data.get("danger", null)) or int(result_data["danger"]) < 0:
		return false
	if not is_move:
		return true
	return result_data.get("target_id", null) is String and not str(result_data["target_id"]).is_empty() \
		and str(result_data["target_id"]) == str((floor_after as Dictionary)["current_room_id"])


static func valid_corruption(value: Variant) -> bool:
	return _is_integer(value) and value >= 0 and value <= PartyRunState.MAX_CORRUPTION


static func _is_integer(value: Variant) -> bool:
	return (value is int or value is float) and int(value) == value

static func _is_valid_random_snapshot(value: Variant) -> bool:
	return value is Dictionary and RunRandomStreams.validate(value)
