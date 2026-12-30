extends RefCounted
class_name AdventureCurios

## 已取得的奇物永久退出本局候选。未领取的展品仅在本章的未决事件和商店中保留。
const ITEMS := {
	"watch": preload("res://resources/curios/watch.tres"),
	"copy": preload("res://resources/curios/copy.tres"),
	"hand": preload("res://resources/curios/hand.tres"),
	"pin": preload("res://resources/curios/pin.tres"),
	"shell": preload("res://resources/curios/shell.tres"),
	"scale": preload("res://resources/curios/scale.tres"),
	"thread": preload("res://resources/curios/thread.tres"),
	"torch": preload("res://resources/curios/torch.tres"),
	"lace": preload("res://resources/curios/lace.tres"),
	"flint": preload("res://resources/curios/flint.tres"),
	"feather": preload("res://resources/curios/feather.tres"),
	"pearl": preload("res://resources/curios/pearl.tres"),
	"charter": preload("res://resources/curios/charter.tres"),
	"net": preload("res://resources/curios/net.tres"),
	"salt": preload("res://resources/curios/salt.tres"),
	"ledger": preload("res://resources/curios/ledger.tres"),
	"lantern": preload("res://resources/curios/lantern.tres"),
	"rivets": preload("res://resources/curios/rivets.tres"),
	"purse": preload("res://resources/curios/purse.tres"),
	"bell": preload("res://resources/curios/bell.tres"),
	"trout": preload("res://resources/curios/trout.tres"),
	"mint": preload("res://resources/curios/mint.tres"),
	"letter": preload("res://resources/curios/letter.tres"),
	"oath": preload("res://resources/curios/oath.tres"),
	"plate": preload("res://resources/curios/plate.tres"),
	"books": preload("res://resources/curios/books.tres"),
	"sun": preload("res://resources/curios/sun.tres"),
	"bridle": preload("res://resources/curios/bridle.tres"),
	"flame": preload("res://resources/curios/flame.tres"),
}


static func powers(run: PartyRunState) -> Dictionary:
	var totals := {}
	if run.party.is_empty():
		return totals
	for stack in run.party[0].inventory:
		var item := stack.item_data as CurioData
		if item != null and not item.power.is_empty():
			var key := str(item.power)
			totals[key] = int(totals.get(key, 0)) + item.amount
	return totals


static func select(run: PartyRunState, rng: RandomNumberGenerator, count: int, quality := -1, reserved: Array = [], per_quality := 0) -> Array:
	var excluded := reserved.duplicate()
	excluded.append_array(run.adventure_flags.get("curios_found", []))
	for room in run.floor_state.rooms:
		if not room.completed or room.content_id == "market":
			excluded.append_array(room.runtime_data.get("exhibits", []))
		for entry in room.shop_stock:
			if entry.kind == "relic":
				excluded.append(entry.path)
	var pool := []
	for item: CurioData in ITEMS.values():
		if item.price > 0 and (quality < 0 or item.quality == quality) and not excluded.has(item.resource_path):
			pool.append(item)
	var result := []
	var picked := {}
	while not pool.is_empty() and result.size() < count:
		var item: CurioData = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		result.append(item.resource_path)
		# 黑市新增的第三件展品不能挤占同档事件的最后名额。
		if per_quality > 0:
			picked[item.quality] = picked.get(item.quality, 0) + 1
			if picked[item.quality] == per_quality:
				pool = pool.filter(func(other): return other.quality != item.quality)
	return result


static func exhibit(run: PartyRunState, room: AdventureRoomState, count: int, quality := -1) -> Array:
	var paths := select(run, run.random_streams.get_stream(&"map_events"), count, quality)
	var reserved: Array = room.runtime_data.get("exhibits", [])
	reserved.append_array(paths)
	room.runtime_data.exhibits = reserved
	return paths


static func claim(run: PartyRunState, item: CurioData) -> bool:
	var paths: Array = run.adventure_flags.get("curios_found", [])
	if paths.has(item.resource_path):
		return false
	paths.append(item.resource_path)
	run.adventure_flags.curios_found = paths
	return true


## 丢弃或换出后仍保留取得记录。背包中的每件奇物只能对应一条记录。
static func valid_inventory(found: Variant, bag: Array) -> bool:
	if not found is Array:
		return false
	var known := {}
	for path in found:
		if not path is String or known.has(path) or not ITEMS.values().any(func(item): return item.resource_path == path):
			return false
		known[path] = true
	for stack in bag:
		if not stack is Dictionary or not stack.get("item") is String:
			return false
		var path: String = stack.item
		if path.begins_with("res://resources/curios/"):
			if not known.erase(path) or stack.get("count") != 1:
				return false
	return true
