extends RefCounted
class_name AdventureRandomPreparation

## 仅由命令／保存入口调用。把必须展示的结果提前锁定，getter 不承担生成职责。
static func prepare(run: PartyRunState) -> void:
	if run == null or run.random_streams == null:
		return
	var room := run.floor_state.get_current_room() if run.floor_state != null else null
	if room == null or room.completed or room.is_overrun() or room.room_type != AdventureEnums.RoomType.EVENT:
		return
	ChapterEvents.prepare(run, room)
	if room.content_id == "market":
		ChapterEvents.refresh_market(run, room)
