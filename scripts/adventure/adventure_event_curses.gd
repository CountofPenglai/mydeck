extends RefCounted
class_name AdventureEventCurses

## 每章最多抽到一次主动受咒事件。首次进入时随事件一起锁定诅咒。
const OFFERS := {
	"weaver": {"option": "stitch", "count": 1},
	"ward": {"option": "receive", "count": 1},
}


static func freeze(room: AdventureRoomState, chapter: int, rng: RandomNumberGenerator) -> void:
	var offer: Dictionary = OFFERS[room.content_id]
	var ids := []
	for i in int(offer.count):
		ids.append(AdventureCursePool.draw(chapter, rng))
	room.runtime_data["event_curses"] = {offer.option: ids}


static func valid(room: Dictionary, chapter: int) -> bool:
	var offer: Dictionary = OFFERS.get(room.content_id, {})
	var record: Variant = room.runtime_data.get("event_curses")
	if offer.is_empty():
		return record == null
	if not record is Dictionary or record.size() != 1:
		return false
	var ids: Variant = record.get(offer.option)
	if not ids is Array or ids.size() != offer.count:
		return false
	for id in ids:
		if not id is String or not AdventureCursePool.is_ordinary(chapter, id):
			return false
	return true


static func _ids(room: AdventureRoomState, option: String) -> Array:
	if room == null or room.room_type != AdventureEnums.RoomType.EVENT:
		return []
	return room.runtime_data.get("event_curses", {}).get(option, [])


## 翻面与侦查是两个状态。直接进入再离开不解锁名称；未侦查时不向界面返回定义。
static func preview(room: AdventureRoomState, option: String) -> String:
	var ids := _ids(room, option)
	if ids.is_empty() or not room.content_revealed:
		return ""
	var text := PackedStringArray()
	text.append("接受后获得一张普通诅咒。")
	if room.scouted:
		for i in ids.size():
			var curse := CurseCatalog.find(ids[i])
			text.append("%d. %s之业　%s\n报　%s" % [i + 1, curse.display_name, curse.industry_description, curse.report_description])
	return "\n".join(text)


## 只在冒险草稿内向选定角色发放已锁定的诅咒。
static func grant(room: AdventureRoomState, option: String, hero: CharacterState, amount: int) -> String:
	var ids := _ids(room, option)
	if amount < 1 or amount > ids.size() or room.completed:
		return ""
	var names := PackedStringArray()
	for i in amount:
		var instance := hero.acquire_curse(CurseCatalog.find(ids[i]))
		if instance == null:
			return ""
		names.append(instance.get_display_name() + "之业")
	return "、".join(names)
