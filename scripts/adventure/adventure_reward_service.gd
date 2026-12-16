extends RefCounted
class_name AdventureRewardService

const CHEST_GOLD := 20
const REWARD_CATALOG: AdventureRewardCatalog = preload("res://resources/adventure_reward_catalog.tres")

var _card_pool: Array[CardData] = []
var _equipment_pool: Array[EquipmentData] = []
var _consumable_pool: Array[ConsumableData] = []
var _catalog_initialized: bool = false


## 进入时只抽本章一件，重开界面读取已存奖励。装备全部领过才允许宝箱重复。
func create_chest_reward(run: PartyRunState, room: AdventureRoomState) -> Dictionary:
	_ensure_catalog()
	var source := "chest:%d:%s" % [run.floor_index, room.room_id]
	var equipment := _equipment_candidates(run, run.random_streams.get_stream(&"equipment_rewards"), 1, run.floor_index, source, true)
	if equipment.size() != 1:
		push_error("宝箱缺少本章装备候选 " + source)
		return {}
	return {
		"room_id": room.room_id, "title": "探索宝箱", "reward_mode": "chest",
		"instructions": "分别领取金币和装备。离开后，未领取的奖励将被放弃。",
		"gold": CHEST_GOLD, "claimed_resources": [], "equipment": equipment,
		"max_equipment": 1, "claimed_equipment": [], "settled": false,
	}


func create_battle_reward(run_state: PartyRunState, room: AdventureRoomState, encounter_tier: int) -> Dictionary:
	_ensure_catalog()
	var rng := run_state.random_streams.get_stream(&"card_rewards")
	var reward := {
		"room_id": room.room_id,
		"cards": [],
		"equipment": [],
		"claimed_cards": [],
		"claimed_equipment": [],
		"claimed_resources": [],
		"max_cards": 2,
		"max_equipment": 0,
		"gold": 0,
		"camp_supplies": 0,
		"settled": false,
	}
	if room.room_type == AdventureEnums.RoomType.NORMAL_BATTLE:
		_add_normal_card_candidates(reward, run_state.get_active_party(), encounter_tier, rng)
	elif room.room_type == AdventureEnums.RoomType.ELITE_BATTLE:
		_add_elite_card_candidates(reward, run_state.get_active_party(), rng, 1)
		reward["equipment"] = _equipment_candidates(
			run_state, run_state.random_streams.get_stream(&"equipment_rewards"), 3, -1, "battle:%d:%s" % [run_state.floor_index, room.room_id]
		)
		reward["max_equipment"] = 1
	elif room.room_type == AdventureEnums.RoomType.BOSS_BATTLE:
		_add_elite_card_candidates(reward, run_state.get_active_party(), rng, 2)
		if run_state.floor_index < run_state.floor_count - 1:
			reward["equipment"] = _equipment_candidates(
				run_state,
				run_state.random_streams.get_stream(&"equipment_rewards"),
				3,
				run_state.floor_index + 1,
				"battle:%d:%s" % [run_state.floor_index, room.room_id]
			)
			reward["max_equipment"] = 1
			reward["camp_supplies"] = 1
	# 判定与种类使用地图事件序列；已生成的具体结果进入奖励事务。
	var loot_rng := run_state.random_streams.get_stream(&"map_events")
	var count := 0
	match room.room_type:
		AdventureEnums.RoomType.NORMAL_BATTLE:
			var attempt := int(run_state.adventure_flags.get("potion_attempt", 1))
			var dropped := loot_rng.randf() < minf(1.0, 0.1579831 * attempt) or attempt >= 7
			run_state.adventure_flags["potion_attempt"] = 1 if dropped else attempt + 1
			count = 1 if dropped else 0
		AdventureEnums.RoomType.ELITE_BATTLE: count = 1
		AdventureEnums.RoomType.BOSS_BATTLE: count = 3
	if count > 0:
		reward["consumables"] = get_consumable_candidates(run_state.run_seed, 0, count, loot_rng)
	return reward



## Constructs only the ordinary card choice. No event callback or fixed loot.
func create_cards_only_reward(run_state: PartyRunState, room: AdventureRoomState, encounter_tier: int) -> Dictionary:
	_ensure_catalog()
	var rng := run_state.random_streams.get_stream(&"card_rewards")
	var reward := {
		"room_id": room.room_id,
		"reward_mode": "cards_only",
		"cards": [],
		"equipment": [],
		"claimed_cards": [],
		"claimed_equipment": [],
		"max_cards": 2,
		"max_equipment": 0,
		"settled": false,
	}
	_add_normal_card_candidates(reward, run_state.get_active_party(), encounter_tier, rng)
	return reward


func get_shop_stock(run_state: PartyRunState, room: AdventureRoomState) -> Array[Dictionary]:
	return room.shop_stock.duplicate(true) if room != null else []

func generate_shop_stock(run_state: PartyRunState, rng: RandomNumberGenerator) -> Array[Dictionary]:
	_ensure_catalog()
	var stock: Array[Dictionary] = []
	for hero in run_state.party:
		if hero == null or hero.character_data == null:
			continue
		var candidates := _cards_for_class(hero.character_data.character_class)
		_shuffle(candidates, rng)
		for index in range(mini(2, candidates.size())):
			var card := candidates[index]
			stock.append(_stock_entry("card", str(card.card_id), card.card_name, _card_price(card.rarity), hero.adventure_character_id))
	for equipment in _pick_shop_equipment(run_state, rng, 2):
		stock.append(_stock_entry("equipment", equipment.resource_path, equipment.item_name, _equipment_price(equipment.rarity)))
	var consumables: Array[ConsumableData] = _consumable_pool.duplicate()
	_shuffle(consumables, rng)
	for index in range(mini(3, consumables.size())):
		var consumable: ConsumableData = consumables[index]
		stock.append(_stock_entry("consumable", consumable.resource_path, consumable.item_name, 12))
	return stock


func get_wilderness_merchant_stock(run_state: PartyRunState, room: AdventureRoomState) -> Array[Dictionary]:
	return room.shop_stock.duplicate(true) if room != null else []


func create_card_stack(card_id: StringName, stack_id: String, card_class: int = -1) -> CardStack:
	var card := CardRegistry.get_card(card_id)
	if card == null or not card.can_appear_in_rewards():
		return null
	if card_class >= 0 and not card.is_available_to_class(card_class):
		return null
	var stack := CardStack.new()
	stack.card_data = card
	stack.count = 1
	stack.stack_id = stack_id
	return stack


func create_item_stack(item_path: String, stack_id: String) -> InventoryStack:
	var item := load(item_path) as ItemData
	if item == null:
		return null
	var stack := InventoryStack.new()
	stack.item_data = item
	stack.count = 1
	stack.stack_id = stack_id
	return stack


func get_random_consumable(run_seed: int, salt: int, source_rng: RandomNumberGenerator = null) -> ConsumableData:
	_ensure_catalog()
	if _consumable_pool.is_empty():
		return null
	var rng := _source_or_standalone(source_rng, run_seed, "consumable", salt)
	return _consumable_pool[rng.randi_range(0, _consumable_pool.size() - 1)]


func get_random_card(card_class: int, rarity: int, run_seed: int, salt: int, source_rng: RandomNumberGenerator = null) -> CardData:
	_ensure_catalog()
	var candidates: Array[CardData] = []
	for card in _card_pool:
		if card.can_appear_in_rewards() and card.rarity == rarity and card.is_available_to_class(card_class):
			candidates.append(card)
	if candidates.is_empty():
		candidates = _cards_for_class(card_class)
	if candidates.is_empty():
		return null
	var rng := _source_or_standalone(source_rng, run_seed, "event_card", salt)
	return candidates[rng.randi_range(0, candidates.size() - 1)]


func get_consumable_candidates(run_seed: int, salt: int, count: int = 3, source_rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	_ensure_catalog()
	var candidates: Array[ConsumableData] = _consumable_pool.duplicate()
	var rng := _source_or_standalone(source_rng, run_seed, "event_consumables", salt)
	_shuffle(candidates, rng)
	var result: Array[Dictionary] = []
	for index in range(mini(maxi(0, count), candidates.size())):
		var item: ConsumableData = candidates[index]
		result.append({"id": "consumable_%02d" % index, "path": item.resource_path, "name": item.item_name, "description": RulesTextFormatter.format_item(item)})
	return result


func get_card_candidates(card_class: int, rarity: int, run_seed: int, salt: int, count: int = 3, source_rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	_ensure_catalog()
	var candidates: Array[CardData] = []
	for card in _card_pool:
		if card.can_appear_in_rewards() and card.rarity == rarity and card.is_available_to_class(card_class):
			candidates.append(card)
	if candidates.is_empty():
		candidates = _cards_for_class(card_class)
	var rng := _source_or_standalone(source_rng, run_seed, "event_cards", salt)
	_shuffle(candidates, rng)
	var result: Array[Dictionary] = []
	for index in range(mini(maxi(0, count), candidates.size())):
		var card: CardData = candidates[index]
		result.append({
			"id": "card_%02d" % index,
			"card_id": str(card.card_id),
			"name": card.card_name,
			"description": RulesTextFormatter.format_card(card),
			"ap": card.ap_cost,
			"rarity": card.rarity,
		})
	return result


## 轮回仪式没有遭遇等级，沿用普通混合战的品质权重。仅抽职业本身的牌，每抽一张就移出候选池。
func ritual_cards(run: PartyRunState, hero: CharacterState, removed_id: String) -> Array[Dictionary]:
	_ensure_catalog()
	var rng := run.random_streams.get_stream(&"card_rewards")
	var pool := {}
	for card in _card_pool:
		if card.card_class == CardEnums.CardClass.DRUID and card.can_appear_in_rewards():
			pool[card.card_id] = card
	var result: Array[Dictionary] = []
	if pool.size() < 3:
		return result
	for i in 3:
		var rarity := _roll_normal_rarity(AdventureEnums.EncounterTier.MIXED, rng)
		var matches := pool.values().filter(func(card): return card.rarity == rarity)
		var options := matches if not matches.is_empty() else pool.values()
		var chosen: CardData = options[rng.randi_range(0, options.size() - 1)]
		pool.erase(chosen.card_id)
		result.append({
			"id": "ritual_%s_%d" % [removed_id, i], "hero_id": hero.adventure_character_id,
			"card_id": str(chosen.card_id), "name": chosen.card_name, "rarity": chosen.rarity,
			"description": RulesTextFormatter.format_card(chosen), "ap": chosen.ap_cost,
		})
	return result


func get_equipment_candidates(run_state: PartyRunState, salt: int, count: int = 3, floor_override: int = -1, required := false) -> Array[Dictionary]:
	_ensure_catalog()
	var rng := run_state.random_streams.get_stream(&"equipment_rewards")
	return _equipment_candidates(
		run_state,
		rng,
		count,
		floor_override,
		"event:%d:%d:%d" % [run_state.floor_index, salt, floor_override],
		required
	)


## 独立目录工具／诊断的确定性入口；冒险调用必须注入所属用途序列。
func _source_or_standalone(source: RandomNumberGenerator, seed_value: int, domain: String, salt: int) -> RandomNumberGenerator:
	if source != null:
		return source
	var rng := RandomNumberGenerator.new()
	rng.seed = AdventureMapGenerator.derive_seed(seed_value, domain, salt)
	return rng


func _add_normal_card_candidates(reward: Dictionary, party: Array[CharacterState], tier: int, rng: RandomNumberGenerator) -> void:
	for hero in party:
		_add_card_candidate(reward, hero, _roll_normal_rarity(tier, rng), rng)
	var bonus_heroes := party.duplicate()
	_shuffle(bonus_heroes, rng)
	for index in range(mini(2, bonus_heroes.size())):
		_add_card_candidate(reward, bonus_heroes[index], _roll_normal_rarity(tier, rng), rng)


func _add_elite_card_candidates(reward: Dictionary, party: Array[CharacterState], rng: RandomNumberGenerator, per_hero: int) -> void:
	for hero in party:
		for _index in range(per_hero):
			_add_card_candidate(reward, hero, CardEnums.Rarity.EPIC if rng.randf() < 0.25 else CardEnums.Rarity.RARE, rng)
	if per_hero == 1:
		var bonus_heroes := party.duplicate()
		_shuffle(bonus_heroes, rng)
		for index in range(mini(2, bonus_heroes.size())):
			_add_card_candidate(reward, bonus_heroes[index], CardEnums.Rarity.EPIC if rng.randf() < 0.25 else CardEnums.Rarity.RARE, rng)


func _add_card_candidate(reward: Dictionary, hero: CharacterState, rarity: int, rng: RandomNumberGenerator) -> void:
	if hero == null or hero.character_data == null:
		return
	var candidates: Array[CardData] = []
	for card in _card_pool:
		if card.can_appear_in_rewards() and card.rarity == rarity and card.is_available_to_class(hero.character_data.character_class):
			candidates.append(card)
	if candidates.is_empty():
		candidates = _cards_for_class(hero.character_data.character_class)
	if candidates.is_empty():
		return
	var card := candidates[rng.randi_range(0, candidates.size() - 1)]
	var cards := reward["cards"] as Array
	cards.append({
		"id": "card_%03d" % cards.size(),
		"hero_id": hero.adventure_character_id,
		"card_id": str(card.card_id),
		"name": card.card_name,
		"rarity": card.rarity,
	})


func _equipment_candidates(
	run_state: PartyRunState,
	rng: RandomNumberGenerator,
	count: int,
	floor_override: int = -1,
	source_id: String = "",
	repeat_when_empty := false
) -> Array[Dictionary]:
	var resolved_source := source_id if not source_id.is_empty() else "anonymous:%d" % rng.seed
	if run_state.equipment_reward_offers.has(resolved_source):
		var cached = run_state.equipment_reward_offers.get(resolved_source, [])
		return _equipment_candidate_entries(cached as Array, resolved_source) if cached is Array else []
	var equipment := _pick_reward_equipment(run_state, rng, count, floor_override)
	if repeat_when_empty and equipment.is_empty():
		equipment = _pick_reward_equipment(run_state, rng, count, floor_override, true)
	var offer_records: Array[Dictionary] = []
	for entry in equipment:
		var item := entry.get("equipment") as EquipmentData
		if item == null:
			continue
		offer_records.append({
			"path": item.resource_path,
			"reward_class": int(entry.get("reward_class", CardEnums.CardClass.NEUTRAL)),
		})
	run_state.equipment_reward_offers[resolved_source] = offer_records.duplicate(true)
	return _equipment_candidate_entries(offer_records, resolved_source)


func _equipment_candidate_entries(offer_records: Array, source_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for record_value in offer_records:
		if not (record_value is Dictionary):
			continue
		var record := record_value as Dictionary
		var equipment := load(str(record.get("path", ""))) as EquipmentData
		if equipment == null:
			continue
		var index := result.size()
		result.append({
			"id": "equipment_%s_%03d" % [abs(source_id.hash()), index],
			"path": equipment.resource_path,
			"name": equipment.item_name,
			"rarity": equipment.rarity,
			"reward_class": int(record.get("reward_class", CardEnums.CardClass.NEUTRAL)),
		})
	return result


func _pick_reward_equipment(
	run_state: PartyRunState,
	rng: RandomNumberGenerator,
	count: int,
	floor_override: int = -1,
	include_claimed := false
) -> Array[Dictionary]:
	var floor_index := run_state.floor_index if floor_override < 0 else floor_override
	var target_rarity := CardEnums.Rarity.RARE if floor_index <= 0 else CardEnums.Rarity.EPIC
	var party_classes := _get_party_classes(run_state)
	var class_buckets: Dictionary = {}
	for card_class in party_classes:
		class_buckets[int(card_class)] = []
	for equipment in _equipment_pool:
		if equipment.rarity != target_rarity \
				or (not include_claimed and run_state.equipment_reward_drawn_paths.has(equipment.resource_path)):
			continue
		for card_class in party_classes:
			if equipment.is_available_to_class(int(card_class)):
				(class_buckets[int(card_class)] as Array).append(equipment)

	var eligible_classes: Array[int] = []
	for card_class in party_classes:
		if not (class_buckets[int(card_class)] as Array).is_empty():
			eligible_classes.append(int(card_class))
	var appeared: Dictionary = {}
	var selected_paths: Dictionary = {}
	var result: Array[Dictionary] = []
	for _index in range(maxi(0, count)):
		var available_classes: Array[int] = []
		for card_class in eligible_classes:
			if _bucket_has_unselected(class_buckets[card_class] as Array, selected_paths):
				available_classes.append(card_class)
		if available_classes.is_empty():
			break
		var selected_class := _pick_weighted_equipment_class(
			available_classes, run_state.equipment_class_miss_streaks, rng
		)
		var available_items: Array[EquipmentData] = []
		for item in class_buckets[selected_class] as Array:
			if item is EquipmentData and not selected_paths.has((item as EquipmentData).resource_path):
				available_items.append(item as EquipmentData)
		if available_items.is_empty():
			continue
		var selected := available_items[rng.randi_range(0, available_items.size() - 1)]
		selected_paths[selected.resource_path] = true
		appeared[selected_class] = true
		result.append({"equipment": selected, "reward_class": selected_class})

	for card_class in eligible_classes:
		var key := str(card_class)
		if appeared.has(card_class):
			run_state.equipment_class_miss_streaks[key] = 0
		else:
			run_state.equipment_class_miss_streaks[key] = int(
				run_state.equipment_class_miss_streaks.get(key, 0)
			) + 1
	return result


func _pick_shop_equipment(
	run_state: PartyRunState,
	rng: RandomNumberGenerator,
	count: int,
	floor_override: int = -1
) -> Array[EquipmentData]:
	var floor_index := run_state.floor_index if floor_override < 0 else floor_override
	var target_rarity := CardEnums.Rarity.RARE if floor_index <= 0 else CardEnums.Rarity.EPIC
	var candidates: Array[EquipmentData] = []
	for equipment in _equipment_pool:
		if equipment.rarity != target_rarity:
			continue
		for card_class in _get_party_classes(run_state):
			if equipment.is_available_to_class(int(card_class)):
				candidates.append(equipment)
				break
	_shuffle(candidates, rng)
	return candidates.slice(0, mini(maxi(0, count), candidates.size())) as Array[EquipmentData]


func _get_party_classes(run_state: PartyRunState) -> Array[int]:
	var result: Array[int] = []
	for hero in run_state.party:
		if hero == null or hero.character_data == null:
			continue
		var card_class := hero.character_data.character_class
		if not result.has(card_class):
			result.append(card_class)
	return result


func _bucket_has_unselected(bucket: Array, selected_paths: Dictionary) -> bool:
	for value in bucket:
		if value is EquipmentData and not selected_paths.has((value as EquipmentData).resource_path):
			return true
	return false


func _pick_weighted_equipment_class(
	classes: Array[int],
	miss_streaks: Dictionary,
	rng: RandomNumberGenerator
) -> int:
	var total_weight := 0.0
	for card_class in classes:
		total_weight += 1.0 + float(maxi(0, int(miss_streaks.get(str(card_class), 0))))
	var roll := rng.randf() * total_weight
	for card_class in classes:
		roll -= 1.0 + float(maxi(0, int(miss_streaks.get(str(card_class), 0))))
		if roll <= 0.0:
			return card_class
	return classes.back()


func _cards_for_class(card_class: int) -> Array[CardData]:
	var result: Array[CardData] = []
	for card in _card_pool:
		if card.can_appear_in_rewards() and card.is_available_to_class(card_class):
			result.append(card)
	return result


func _roll_normal_rarity(tier: int, rng: RandomNumberGenerator) -> int:
	var roll := rng.randf()
	match tier:
		AdventureEnums.EncounterTier.MIXED:
			return CardEnums.Rarity.COMMON if roll < 0.60 else (CardEnums.Rarity.RARE if roll < 0.95 else CardEnums.Rarity.EPIC)
		AdventureEnums.EncounterTier.STRONG:
			return CardEnums.Rarity.COMMON if roll < 0.40 else (CardEnums.Rarity.RARE if roll < 0.90 else CardEnums.Rarity.EPIC)
		_:
			return CardEnums.Rarity.COMMON if roll < 0.80 else CardEnums.Rarity.RARE


func _stock_entry(kind: String, path: String, name: String, price: int, hero_id: String = "") -> Dictionary:
	var entry := {"kind": kind, "name": name, "price": price, "hero_id": hero_id, "sold": false}
	entry["card_id" if kind == "card" else "path"] = path
	return entry


func _sanitize_shop_stock(stock: Array) -> Array[Dictionary]:
	var sanitized: Array[Dictionary] = []
	for entry_data in stock:
		if not (entry_data is Dictionary):
			continue
		var entry := entry_data as Dictionary
		if str(entry.get("kind", "")) == "card":
			var card := CardRegistry.get_card(StringName(entry.get("card_id", "")))
			if card == null or not card.can_appear_in_rewards():
				continue
		sanitized.append(entry.duplicate(true))
	return sanitized


func _card_price(rarity: int) -> int:
	match rarity:
		CardEnums.Rarity.RARE:
			return 30
		CardEnums.Rarity.EPIC:
			return 60
		_:
			return 15


func _equipment_price(rarity: int) -> int:
	match rarity:
		CardEnums.Rarity.RARE:
			return 70
		CardEnums.Rarity.EPIC:
			return 120
		_:
			return 35


func _ensure_catalog() -> void:
	if _catalog_initialized:
		return
	_catalog_initialized = true
	for card in REWARD_CATALOG.cards:
		if card != null and card.can_appear_in_rewards():
			_card_pool.append(card)
	for equipment in REWARD_CATALOG.equipment:
		if equipment != null and not equipment.has_tag("事件"):
			_equipment_pool.append(equipment)
	for consumable in REWARD_CATALOG.consumables:
		if consumable != null:
			_consumable_pool.append(consumable)
	if _card_pool.is_empty():
		push_error("AdventureRewardService: explicit reward catalog contains no eligible cards")
	if _equipment_pool.is_empty():
		push_error("AdventureRewardService: explicit reward catalog contains no eligible equipment")
	if _consumable_pool.is_empty():
		push_error("AdventureRewardService: explicit reward catalog contains no consumables")


func _shuffle(values: Array, rng: RandomNumberGenerator) -> void:
	for index in range(values.size() - 1, 0, -1):
		var other_index := rng.randi_range(0, index)
		var temporary = values[index]
		values[index] = values[other_index]
		values[other_index] = temporary
