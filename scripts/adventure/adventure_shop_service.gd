extends RefCounted
class_name AdventureShopService

const RESULTS_KEY := "shop_operation_results"

static func initialize_map(run: PartyRunState) -> bool:
	if run == null or run.floor_state == null or run.random_streams == null:
		return false
	var shops: Array[AdventureRoomState] = []
	for room in run.floor_state.rooms:
		if room != null and room.room_type == AdventureEnums.RoomType.SHOP and not room.shop_initialized:
			shops.append(room)
	shops.sort_custom(func(a: AdventureRoomState, b: AdventureRoomState): return a.room_id < b.room_id)
	var random_after := RunRandomStreams.from_dict(run.random_streams.to_dict())
	var rng := random_after.get_stream(&"shop")
	var generated := {}
	var reserved := []
	for room in shops:
		var stock := AdventureShopStockFactory.initial_stock(run, rng, room, reserved)
		if stock.is_empty():
			push_error("AdventureShopService: initial shop stock has no valid candidates")
			return false
		generated[room.room_id] = stock
	for room in shops:
		room.shop_stock = (generated[room.room_id] as Array).duplicate(true)
		room.shop_initialized = true
	run.random_streams = random_after
	return true

static func get_stock(room: AdventureRoomState) -> Array[Dictionary]:
	if room == null:
		return []
	return room.shop_stock.duplicate(true)

static func is_bargain(entry: Dictionary) -> bool:
	return entry.get("curse_offer", false) and not entry.sold and entry.kind in ["equipment", "relic"]


## 省略货位时供地图查询。实际交易只认被标记且未售出的那一件，读档和浏览均不补抽。
static func bargain_curse(room: AdventureRoomState, index: int = -1) -> CurseDefinition:
	if room == null or not room.is_black_market() or not room.visited or not room.content_revealed \
			or room.is_overrun() or room.runtime_data.get("market_bargain_used", false):
		return null
	if index == -1:
		if not room.shop_stock.any(is_bargain):
			return null
	elif index < 0 or index >= room.shop_stock.size() or not is_bargain(room.shop_stock[index]):
		return null
	var id := str(room.runtime_data.get("market_curse", ""))
	return CurseCatalog.find(id) if not id.is_empty() else null


static func half_price(price: int) -> int:
	return ceili(price * 0.5)


static func prepare_restock(run: PartyRunState, tile_id: String, operation_id: String) -> Dictionary:
	if run == null or run.floor_state == null or operation_id.is_empty():
		return _failure("无效的商店重访。")
	var previous: Dictionary = run.adventure_flags.get(RESULTS_KEY, {})
	if previous.has(operation_id):
		var duplicate: Dictionary = previous[operation_id].duplicate(true)
		duplicate["duplicate"] = true
		return duplicate
	if run.pending_transaction != null and not run.pending_transaction.committed:
		return _failure("请先完成当前事务。")
	var room := run.floor_state.get_room(tile_id)
	if room == null or room.is_overrun() or run.floor_state.current_room_id != tile_id or room.room_type != AdventureEnums.RoomType.SHOP \
			or not bool(room.runtime_data.get("shop_revisit_available", false)) or room.shop_restock_count >= 2:
		return _failure("当前不能补货。")
	var random_after := RunRandomStreams.from_dict(run.random_streams.to_dict())
	var rng := random_after.get_stream(&"shop")
	var item := AdventureShopStockFactory.restock_item(run, rng, room.is_black_market())
	if item.is_empty():
		return _failure("没有可用商品。")
	var after := AdventureFloorState.from_dict(run.floor_state.to_dict())
	var after_room := after.get_room(tile_id)
	after_room.shop_stock.append(item.duplicate(true))
	after_room.shop_restock_count += 1
	after_room.runtime_data["shop_revisit_available"] = false
	var danger_change := AdventureDangerService.advance(after, random_after.get_stream(&"enemies"))
	var result := {
		"ok": true, "operation_id": operation_id, "danger": after.danger,
		"danger_change": danger_change, "item": item.duplicate(true),
	}
	run.begin_transaction(AdventureEnums.TransactionType.SHOP, operation_id, {
		"floor_after": after.to_dict(), "random_after": random_after.to_dict(), "result": result,
	})
	return result.duplicate(true)

static func apply_pending_restock(run: PartyRunState) -> Dictionary:
	if run == null or run.pending_transaction == null \
			or run.pending_transaction.transaction_type != AdventureEnums.TransactionType.SHOP \
			or run.pending_transaction.committed:
		return _failure("没有待恢复的商店事务。")
	var pending := run.pending_transaction
	var previous: Dictionary = run.adventure_flags.get(RESULTS_KEY, {})
	if previous.has(pending.transaction_id):
		return previous[pending.transaction_id].duplicate(true)
	var floor_data: Dictionary = pending.payload.get("floor_after", {})
	var result: Dictionary = pending.payload.get("result", {})
	if floor_data.is_empty() or result.is_empty():
		return _failure("商店事务数据不完整。")
	var random_after := RunRandomStreams.from_dict(pending.payload.get("random_after", {}))
	if random_after == null:
		return _failure("商店事务随机状态无效。")
	run.floor_state = AdventureFloorState.from_dict(floor_data)
	run.random_streams = random_after
	previous[pending.transaction_id] = result.duplicate(true)
	run.adventure_flags[RESULTS_KEY] = previous
	run.commit_transaction()
	return result.duplicate(true)

static func restock(run: PartyRunState, tile_id: String, operation_id: String) -> Dictionary:
	var prepared := prepare_restock(run, tile_id, operation_id)
	if not bool(prepared.get("ok", false)) or bool(prepared.get("duplicate", false)):
		return prepared
	return apply_pending_restock(run)

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}
