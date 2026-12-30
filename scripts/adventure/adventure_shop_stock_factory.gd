extends RefCounted
class_name AdventureShopStockFactory

## 仅黑市开张时陈列奇物。补货保留原有展品，避免反复占用事件的唯一奇物。
static func initial_stock(run: PartyRunState, rng: RandomNumberGenerator, room: AdventureRoomState, reserved: Array) -> Array[Dictionary]:
	var stock := AdventureRewardService.new().generate_shop_stock(run, rng, room.is_black_market())
	if room.is_black_market():
		for path in AdventureCurios.select(run, rng, 3, -1, reserved, 2):
			var item := load(path) as CurioData
			stock.append({"kind": "relic", "path": path, "price": item.price, "name": item.caption(), "sold": false, "hero_id": ""})
			reserved.append(path)
		# 从五件实物中等概率选一件。标记跟随该条库存，同款补货也不继承。
		var eligible := stock.filter(func(entry): return entry.kind in ["equipment", "relic"])
		if eligible.is_empty():
			push_error("黑市 %s 缺少可受咒折价的商品" % room.room_id)
			return []
		var special: Dictionary = eligible[rng.randi_range(0, eligible.size() - 1)]
		special["curse_offer"] = true
	return stock


static func restock_item(run: PartyRunState, rng: RandomNumberGenerator, black_market := false) -> Dictionary:
	var candidates := AdventureRewardService.new().generate_shop_stock(run, rng, black_market)
	if candidates.is_empty():
		return {}
	return candidates[rng.randi_range(0, candidates.size() - 1)].duplicate(true)
