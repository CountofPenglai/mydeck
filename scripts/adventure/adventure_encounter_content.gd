extends RefCounted
class_name AdventureEncounterContent

## 普通遭遇在生成时冻结；第一章精英只保存待定类型，具体组合在实际入场抽取。
static func populate(floor: AdventureFloorState, source_rng: RandomNumberGenerator = null) -> void:
	if floor == null or floor.get_current_room() == null:
		return
	var start: AdventureRoomState = null
	for room in floor.rooms:
		if room.room_type == AdventureEnums.RoomType.START:
			start = room
			break
	if start == null:
		return
	var rng := source_rng if source_rng != null else RunRandomStreams.create(floor.floor_seed).get_stream(&"enemies")
	var ordered: Array[AdventureRoomState] = floor.rooms.duplicate()
	ordered.sort_custom(func(a: AdventureRoomState, b: AdventureRoomState):
		var da := BattleHexGrid.distance(start.cell, a.cell)
		var db := BattleHexGrid.distance(start.cell, b.cell)
		return a.room_id < b.room_id if da == db else da < db
	)
	var ordinary_index := 0
	for room in ordered:
		var tier := ordinary_tier(ordinary_index)
		if room.room_type == AdventureEnums.RoomType.NORMAL_BATTLE:
			ordinary_index += 1
		elif room.room_type == AdventureEnums.RoomType.ELITE_BATTLE:
			tier = AdventureEnums.EncounterTier.ELITE
		elif room.room_type == AdventureEnums.RoomType.BOSS_BATTLE:
			tier = AdventureEnums.EncounterTier.BOSS
		elif room.content_id not in ["supper", "nail"]:
			continue
		freeze_room(floor, room, tier, rng)


static func freeze_room(floor: AdventureFloorState, room: AdventureRoomState, tier: int, rng: RandomNumberGenerator) -> void:
	var key := "encounter"
	if room.runtime_data.has(key):
		return
	var seed := AdventureMapGenerator.derive_seed(floor.floor_seed, key, room.room_id.hash())
	var chapter := EnemyCatalogRouter.chapter_for_floor(floor.floor_index)
	if chapter == 1 and tier == AdventureEnums.EncounterTier.ELITE:
		room.runtime_data["encounter_pending"] = true
		return
	var encounter: Dictionary
	if room.content_id in ["supper", "nail"]:
		tier = AdventureEnums.EncounterTier.MIXED if room.content_id == "supper" else AdventureEnums.EncounterTier.STRONG
		var wanted := "chaplain_line" if room.content_id == "supper" else "punishment_banner"
		for entry in ChapterTwoEnemyCatalog.MIXED_ENCOUNTERS + ChapterTwoEnemyCatalog.STRONG_ENCOUNTERS:
			if entry.id == wanted:
				encounter = entry
				break
		if encounter.is_empty():
			push_error("圣物守军缺失 " + wanted)
			return
	else:
		encounter = EnemyCatalogRouter.pick_with_rng(chapter, tier, rng)
	room.runtime_data[key] = _freeze(encounter, chapter, tier, seed)


static func _freeze(encounter: Dictionary, chapter: int, tier: int, seed: int) -> Dictionary:
	var fixed := encounter.duplicate(true)
	fixed["enemy_configs"] = AdventureEnemySnapshot.generate(chapter, fixed.get("enemies", []))
	fixed["tier"] = tier
	fixed["seed"] = seed
	return fixed


## 与移动后的地图和敌人序列一起保存。读档及重开战斗都不重抽，也不消耗精英抽取机会。
static func freeze_overrun(floor: AdventureFloorState, room: AdventureRoomState, rng: RandomNumberGenerator) -> void:
	var chapter := EnemyCatalogRouter.chapter_for_floor(floor.floor_index)
	var tier := AdventureEnums.EncounterTier.STRONG
	var encounter := EnemyCatalogRouter.pick_with_rng(chapter, tier, rng)
	var seed := AdventureMapGenerator.derive_seed(floor.floor_seed, "overrun", room.room_id.hash())
	room.runtime_data.erase("encounter_pending")
	room.runtime_data["encounter"] = _freeze(encounter, chapter, tier, seed)
	room.runtime_data["overrun"] = true

static func ordinary_tier(index: int) -> int:
	if index < 2:
		return AdventureEnums.EncounterTier.WEAK
	if index < 4:
		return AdventureEnums.EncounterTier.MIXED
	return AdventureEnums.EncounterTier.STRONG

static func get_encounter(room: AdventureRoomState) -> Dictionary:
	return (room.runtime_data.get("encounter", {}) as Dictionary).duplicate(true)
