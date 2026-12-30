extends RefCounted
class_name AdventureShopStockFactory

## 仅黑市开张时陈列奇物。补货保留原有展品，避免反复占用事件的唯一奇物。
static func initial_stock(run: PartyRunState, rng: RandomNumberGenerator, room: AdventureRoomState, reserved: Array) -> Array[Dictionary]:
	var stock := AdventureRewardService.new().generate_shop_stock(run, rng, room.is_black_market())
	if room.is_black_market():
		for path in AdventureCurios.select(run, rng, 2, -1, reserved):
			var item := load(path) as CurioData
			stock.append({"kind": "relic", "path": path, "price": item.price, "name": item.caption(), "sold": false, "hero_id": ""})
			reserved.append(path)
	return stock


static func restock_item(run: PartyRunState, rng: RandomNumberGenerator, black_market := false) -> Dictionary:
	var candidates := AdventureRewardService.new().generate_shop_stock(run, rng, black_market)
	if candidates.is_empty():
		return {}
	return candidates[rng.randi_range(0, candidates.size() - 1)].duplicate(true)
