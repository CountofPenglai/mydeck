extends RefCounted
class_name AdventureRandomPreparation

## 仅由命令／保存入口调用。把必须展示的结果提前锁定，getter 不承担生成职责。
static func prepare(run: PartyRunState) -> void:
	if run == null or run.random_streams == null:
		return
	var rng := run.random_streams.get_stream(&"map_events")
	for hero in run.party:
		if hero == null:
			continue
		var milestone := hero.get_pending_distortion_milestone()
		if milestone < 0:
			continue
		var key := distortion_key(hero.adventure_character_id, milestone)
		if not run.adventure_flags.has(key):
			run.adventure_flags[key] = Array(DistortionCatalog.get_options_for_tier(milestone, hero.selected_distortion_fields, 0, rng))
	var room := run.floor_state.get_current_room() if run.floor_state != null else null
	if room == null or room.completed or room.room_type != AdventureEnums.RoomType.EVENT:
		return
	var event := AdventureEventVariantService.describe(room.content_id, run.floor_state.danger)
	var rewards := AdventureRewardService.new()
	for option in event.get("options", []):
		var id := str(option.get("id", ""))
		if id not in ["take_supply", "aid"]:
			continue
		var key := "event_consumables_%s" % id
		if not room.runtime_data.has(key):
			room.runtime_data[key] = rewards.get_consumable_candidates(run.run_seed, 0, 3, rng)

static func distortion_key(hero_id: String, milestone: int) -> String:
	return "distortion_choices:%s:%d" % [hero_id, milestone]
