extends Node

class FailingStore extends AdventureSaveStore:
	func save_run(_run: PartyRunState) -> Error:
		return ERR_FILE_CANT_WRITE

var failures := 0

func _ready() -> void:
	var run := _fixture()
	_check(run.random_streams.get_stream(&"shop").seed != run.run_seed, "shop seed has its own fixed domain")
	_check(AdventureShopService.initialize_map(run), "initialize both shops")
	var shops := _shops(run)
	var before := run.random_streams.get_stream(&"shop").state
	var stock := AdventureShopService.get_stock(shops[0])
	stock.clear()
	_check(not shops[0].shop_stock.is_empty() and run.random_streams.get_stream(&"shop").state == before, "getter is an immutable pure read")
	_check(AdventureShopService.initialize_map(run) and run.random_streams.get_stream(&"shop").state == before, "opening initialized shops does not draw")
	_check(not AdventureShopService.restock(run, "missing", "invalid").ok and run.random_streams.get_stream(&"shop").state == before, "invalid request does not advance")
	_test_merchandise()
	_test_bargain()
	_test_order_and_independence()
	_test_restock_recovery_and_limit()
	_test_cross_map_stream()
	_test_restock_variety()
	print("SHOP_STREAM: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _fixture() -> PartyRunState:
	var run := PartyRunState.new()
	var hero := (load("res://resources/characters/battle_warrior_state.tres") as CharacterState).duplicate(true) as CharacterState
	hero.adventure_source_path = "res://resources/characters/battle_warrior_state.tres"
	hero.ensure_initialized()
	run.initialize_adventure(2468, [hero], AdventureDefinition.new())
	run.floor_state = AdventureMapGenerator.new().generate(2468, 0)
	return run

func _shops(run: PartyRunState) -> Array[AdventureRoomState]:
	var result: Array[AdventureRoomState] = []
	for room in run.floor_state.rooms:
		if room.room_type == AdventureEnums.RoomType.SHOP:
			result.append(room)
	result.sort_custom(func(a: AdventureRoomState, b: AdventureRoomState): return a.room_id < b.room_id)
	return result

func _visit(run: PartyRunState, id: String) -> void:
	run.floor_state.current_room_id = id
	var room := run.floor_state.get_room(id)
	room.visited = true
	room.content_revealed = true
	room.runtime_data["shop_revisit_available"] = true

func _test_order_and_independence() -> void:
	var first := _fixture()
	var second := _fixture()
	second.floor_state.rooms.reverse()
	AdventureShopService.initialize_map(first)
	AdventureShopService.initialize_map(second)
	var shops := _shops(first)
	_check(first.random_streams.get_stream(&"shop").state == second.random_streams.get_stream(&"shop").state, "initialization order independent of room array")
	for shop in shops:
		_check(shop.shop_stock == second.floor_state.get_room(shop.room_id).shop_stock, "same initial stock by stable id")
	var before := first.random_streams.get_stream(&"shop").state
	AdventureRevealService.scout(first)
	for room in first.floor_state.rooms:
		if room.is_combat_room():
			AdventureBattleSetupService.create_payload(first, room, AdventureEnums.EncounterTier.WEAK)
			break
	_check(first.random_streams.get_stream(&"shop").state == before, "scouting and battle RNG do not advance shop stream")
	# 两类店的货源不同。同样的到访顺序要复现同一件商品及同一条商店序列进度。
	for shop in shops:
		var id := shop.room_id
		_visit(first, id)
		_visit(second, id)
		var a := AdventureShopService.restock(first, id, "a" + id)
		var b := AdventureShopService.restock(second, id, "b" + id)
		_check(a.ok and b.ok and a.item == b.item and first.random_streams.get_stream(&"shop").state == second.random_streams.get_stream(&"shop").state, "restock reproduces by shop type and visit order")
		_check(a.item.kind in (["equipment", "consumable"] if shop.is_black_market() else ["card", "equipment", "consumable"]), "restock belongs to shop pool")
		_check(not a.item.has("curse_offer"), "restock never adds a bargain")
		if shop.is_black_market():
			var marked := shop.shop_stock.filter(AdventureShopService.is_bargain)
			_check(marked.size() == 1 and first.floor_state.get_room(id).shop_stock.filter(AdventureShopService.is_bargain) == marked, "restock preserves unsold special")
		if a.item.kind == "consumable":
			_check(AdventurePotionService.SECRET.has(load(a.item.path)) == shop.is_black_market(), "restock uses the right potion pool")


func _test_merchandise() -> void:
	var run := AdventureRunLifecycle.build_run(4257, AdventureDefinition.new())
	var service := AdventureSessionService.new()
	service.save_store = DiagnosticArtifacts.chapter_store("adventure_market_purchase")
	service.current_run = run
	run.gold = 1000
	for chapter in [0, 1]:
		if chapter == 1:
			run.floor_index = chapter
			run.floor_state = AdventureMapGenerator.new().generate(run.run_seed, chapter, null, run.random_streams)
			var streams: Dictionary = run.random_streams.to_dict().streams
			_check(AdventureShopService.initialize_map(run), "generate new chapter shops")
			for key in streams:
				_check((streams[key] != run.random_streams.to_dict().streams[key]) == (key == "shop"), "only the shop stream advances")
		for shop in _shops(run):
			var stock := shop.shop_stock
			var black := shop.is_black_market()
			var equipment := stock.filter(func(e): return e.kind == "equipment")
			var potions := stock.filter(func(e): return e.kind == "consumable")
			var curios := stock.filter(func(e): return e.kind == "relic")
			var cards := stock.filter(func(e): return e.kind == "card")
			_check(equipment.size() == 2 and potions.size() == (2 if black else 3), "gear and potion counts")
			_check(curios.size() == (3 if black else 0) and cards.size() == (0 if black else 4 * run.party.size()), "shop identity")
			_check(stock.filter(AdventureShopService.is_bargain).size() == int(black), "one special per black market")
			_check(stock.filter(func(e): return e.has("curse_offer")).size() == int(black), "no extra markers")
			var seen := {}
			var qualities := {}
			for entry in stock:
				if entry.kind == "card":
					continue
				_check(not seen.has(entry.path), "distinct initial items")
				seen[entry.path] = true
				var item := load(entry.path)
				if item is EquipmentData:
					_check(item.rarity == (CardEnums.Rarity.EPIC if black or chapter == 1 else CardEnums.Rarity.RARE), "gear tier")
				elif item is ConsumableData:
					_check(AdventurePotionService.SECRET.has(item) == black and not item.is_thrown(), "secret or ordinary potion")
				else:
					qualities[item.quality] = true
					_check(item is CurioData and item.price > 0 and not run.adventure_flags.get("curios_found", []).has(entry.path), "available non-event curio")
			_check(not black or qualities.size() >= 2, "leave enough same-tier curios for events")
			if not black:
				for hero in run.party:
					var ids := {}
					for card in cards:
						if card.hero_id == hero.adventure_character_id:
							ids[card.card_id] = true
					_check(ids.size() == 4, "four distinct cards per hero")
			elif chapter == 0:
				_visit(run, shop.room_id)
				var before := run.random_streams.to_dict()
				var potion_id := (load(potions[0].path) as ConsumableData).recipe_id
				_check(service.buy_shop_entry(stock.find(potions[0])), "buy a secret potion")
				_check(not run.adventure_flags.has("recipe_" + str(potion_id)), "no secret recipe")
				_check(service.buy_shop_entry(stock.find(curios[0])) and run.adventure_flags.curios_found.has(curios[0].path), "claim curio")
				var loaded := service.save_store.load_run()
				_check(loaded != null and loaded.random_streams.to_dict() == before, "purchases and reload never reroll")
				if loaded != null:
					var persisted := loaded.floor_state.get_current_room().shop_stock
					_check(JSON.parse_string(JSON.stringify(shop.shop_stock)) == persisted, "all stock including sold flags restored")
					_check(persisted.filter(func(entry): return entry.sold).size() == 2, "two purchased offers")
	service.save_store.delete_save()
	service.free()


func _test_bargain() -> void:
	var service := AdventureSessionService.new()
	var store := DiagnosticArtifacts.chapter_store("adventure_market_bargain")
	var run := AdventureRunLifecycle.build_run(412, AdventureDefinition.new())
	service.current_run = run
	service.save_store = store
	var shops := _shops(run)
	var black := shops[0] if shops[0].is_black_market() else shops[1]
	var ordinary := shops[1] if black == shops[0] else shops[0]
	var buyer := run.party[1]
	var who := buyer.adventure_character_id
	var count := buyer.curse_instances.size()
	var before := run.random_streams.to_dict()
	var corruption := run.corruption
	run.gold = 500
	_visit(run, ordinary.room_id)
	_check(not service.buy_shop_entry(0, who), "cannot use bargain in public shop")
	_check(AdventureShopService.bargain_curse(black) == null, "no hidden preview")
	_visit(run, black.room_id)
	var offer := black.shop_stock.find_custom(AdventureShopService.is_bargain)
	_check(offer >= 0, "one assigned offer")
	if offer < 0:
		service.free()
		return
	var potion := black.shop_stock.find_custom(func(item): return item.kind == "consumable")
	for i in black.shop_stock.size():
		if i != offer:
			_check(AdventureShopService.bargain_curse(black, i) == null and not service.buy_shop_entry(i, who), "reject every unmarked good including potions")
	_check(run.gold == 500 and buyer.curse_instances.size() == count and not black.shop_stock.any(func(e): return e.sold), "no charge or curse for unmarked goods")
	var curse := AdventureShopService.bargain_curse(black)
	_check(curse != null and AdventureCursePool.is_ordinary(1, curse.curse_id), "locked chapter curse")
	_check(store.save_run(run) == OK and AdventureShopService.bargain_curse(store.load_run().floor_state.get_current_room()) == curse, "preview survives reload")
	# 原价买走标记商品不产生诅咒，折扣也不会转移到别的货位。
	var copy := store.load_run()
	service.current_run = copy
	var current := copy.floor_state.get_current_room()
	_check(AdventureShopService.bargain_curse(current, offer) == curse, "same marked item after reload")
	_check(service.buy_shop_entry(offer) and copy.gold == 500 - int(black.shop_stock[offer].price), "pay full price for marked good")
	_check(not current.runtime_data.has("market_bargain_used") and AdventureShopService.bargain_curse(current) == null, "no replacement deal")
	_check(copy.party[1].curse_instances.size() == count and copy.random_streams.to_dict() == before, "full-price purchase is curse-free")
	service.current_run = run
	var broken := run.floor_state.to_dict()
	for room in broken.rooms:
		if room.id == black.room_id:
			room.shop_stock[potion]["curse_offer"] = true
			_check(not AdventureSaveSchema._is_valid_floor(broken), "reject extra marked potion")
			room.shop_stock[potion].erase("curse_offer")
			room.runtime_data.market_curse = "devotion"
	_check(not AdventureSaveSchema._is_valid_floor(broken), "reject boss curse as market cost")
	_check(not service.buy_shop_entry(offer, "missing") and run.gold == 500, "invalid buyer cannot spend")
	var price := int(black.shop_stock[offer].price)
	var half := AdventureShopService.half_price(price)
	_check(AdventureShopService.half_price(51) == 26 and half == int((price + 1) / 2), "odd prices round up")
	run.gold = half - 1
	_check(not service.buy_shop_entry(offer, who) and run.gold == half - 1, "insufficient gold")
	run.gold = half
	var bag := service.shared_bag()
	var initial_size := bag.inventory.size()
	for slot in range(bag.get_inventory_item_count(), bag.inventory_capacity):
		bag.inventory.append(service.reward_service.create_item_stack("res://resources/items/training_sword.tres", bag.allocate_instance_id()))
	_check(not service.buy_shop_entry(offer, who), "full bag blocks bargain")
	bag.inventory.resize(initial_size)
	service.save_store = FailingStore.new()
	_check(not service.buy_shop_entry(offer, who), "save failure cancels bargain")
	_check(buyer.curse_instances.size() == count and run.gold == half and not black.shop_stock[offer].sold and bag.inventory.size() == initial_size, "failed purchase leaves all costs and goods untouched")
	_check(AdventureShopService.bargain_curse(black) == curse and before == run.random_streams.to_dict(), "failed bargain never rerolls")
	service.save_store = store
	_check(service.buy_shop_entry(offer, who), "exact half price succeeds")
	_check(buyer.curse_instances.size() == count + 1 and buyer.curse_instances.back().get_curse_id() == curse.curse_id, "only chosen recipient gets previewed curse")
	_check(run.gold == 0 and black.shop_stock[offer].sold and black.shop_stock[offer].price == price and bag.inventory.size() == initial_size + 1, "half price and one item atomically")
	_check(run.random_streams.to_dict() == before and run.corruption == corruption, "no reroll or curse use")
	run = store.load_run()
	service.current_run = run
	run.gold = 500
	var id := black.room_id
	_visit(run, id)
	_check(AdventureShopService.restock(run, id, "bargain_revisit").ok and AdventureShopService.bargain_curse(run.floor_state.get_current_room()) == null, "bargain stays spent after reload and restock")
	_check(not service.buy_shop_entry(potion, run.party[0].adventure_character_id) and run.gold == 500, "second bargain rejected")
	_check(service.buy_shop_entry(potion) and run.gold == 476, "full price remains available")
	store.delete_save()
	service.free()


func _test_restock_recovery_and_limit() -> void:
	var run := _fixture()
	AdventureShopService.initialize_map(run)
	var shop := _shops(run)[0]
	var id := shop.room_id
	shop.shop_stock[0]["sold"] = true
	var original := shop.shop_stock.duplicate(true)
	_visit(run, id)
	var before_rng := run.random_streams.get_stream(&"shop").state
	var before_danger := run.floor_state.danger
	_check(AdventureShopService.prepare_restock(run, id, "recover").ok, "prepare restock")
	_check(run.random_streams.get_stream(&"shop").state == before_rng and shop.shop_stock == original, "prepare has no effect")
	var store := DiagnosticArtifacts.chapter_store("hex_diagnostic_shop_recovery")
	_check(store.save_run(run) == OK, "prepared restock saved")
	var restored := store.load_run()
	_check(restored != null, "prepared restock restored")
	if restored == null:
		store.delete_save()
		return
	_check(restored.random_streams.get_stream(&"shop").state == before_rng, "64-bit RNG state roundtrips exactly")
	_check(AdventureShopService.apply_pending_restock(restored).ok, "prepared restock resumes")
	var after := restored.random_streams.get_stream(&"shop").state
	_check(AdventureShopService.restock(restored, id, "recover").ok and restored.random_streams.get_stream(&"shop").state == after, "duplicate operation cannot reroll")
	var room := restored.floor_state.get_room(id)
	_check(room.shop_stock.size() == original.size() + 1 and bool(room.shop_stock[0].sold), "restock retains old and sold entries")
	_check(restored.floor_state.danger == before_danger + 1 and room.shop_restock_count == 1, "one danger and count")
	_check(not AdventureShopService.restock(restored, id, "same_visit").ok, "UI reopening does not allow another restock")
	_visit(restored, id)
	_check(AdventureShopService.restock(restored, id, "second").ok, "second physical revisit restocks")
	_visit(restored, id)
	after = restored.random_streams.get_stream(&"shop").state
	_check(not AdventureShopService.restock(restored, id, "third").ok and restored.random_streams.get_stream(&"shop").state == after, "third restock rejected without draw")
	_check(AdventureShopService.get_stock(restored.floor_state.get_room(id)).size() == original.size() + 2, "old stock remains accessible after limit")
	store.delete_save()

func _test_cross_map_stream() -> void:
	var run := _fixture()
	AdventureShopService.initialize_map(run)
	var seed := run.random_streams.get_stream(&"shop").seed
	var prior_state := run.random_streams.get_stream(&"shop").state
	var store := DiagnosticArtifacts.chapter_store("unused_shop_serialization")
	var restored := store._deserialize_run(JSON.parse_string(JSON.stringify(store._serialize_run(run))))
	run.floor_index = 1
	restored.floor_index = 1
	run.floor_state = AdventureMapGenerator.new().generate(run.run_seed, 1)
	restored.floor_state = AdventureMapGenerator.new().generate(restored.run_seed, 1)
	AdventureShopService.initialize_map(run)
	AdventureShopService.initialize_map(restored)
	_check(run.random_streams.get_stream(&"shop").seed == seed and run.random_streams.get_stream(&"shop").state != prior_state, "cross-map generation continues stream")
	_check(run.random_streams.get_stream(&"shop").state == restored.random_streams.get_stream(&"shop").state, "reload then next map uses identical sequence")
	for shop in _shops(run):
		_check(shop.shop_stock == restored.floor_state.get_room(shop.room_id).shop_stock, "next-map stock stable after reload")

func _test_restock_variety() -> void:
	var run := _fixture()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var kinds := {}
	for index in range(10 if "--map-smoke" in OS.get_cmdline_user_args() else 40):
		var entry := AdventureShopStockFactory.restock_item(run, rng)
		kinds[str(entry.get("kind", ""))] = true
	_check(kinds.has("card") and kinds.has("equipment") and kinds.has("consumable"), "restock draws from all existing merchandise kinds")

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("SHOP_STREAM: " + message)
