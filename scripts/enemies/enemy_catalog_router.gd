extends RefCounted
class_name EnemyCatalogRouter

const CHAPTER_ONE := 1
const CHAPTER_TWO := 2


static func chapter_for_floor(floor_index: int) -> int:
	return CHAPTER_TWO if floor_index >= 1 else CHAPTER_ONE


static func draw_encounter(chapter: int, tier: int, seed: int, remaining_ids: Array, last_id: String = "") -> Dictionary:
	if chapter == CHAPTER_TWO:
		return ChapterTwoEnemyCatalog.draw_encounter(tier, seed, remaining_ids, last_id)
	return ChapterOneEnemyCatalog.draw_encounter(tier, seed, remaining_ids, last_id)


static func pick_encounter(chapter: int, tier: int, seed: int, last_id: String = "") -> Dictionary:
	if chapter == CHAPTER_TWO:
		return ChapterTwoEnemyCatalog.pick_encounter(tier, seed, last_id)
	return ChapterOneEnemyCatalog.pick_encounter(tier, seed, last_id)


static func create_enemy(chapter: int, archetype: StringName, seed: int = -1, source_rng: RandomNumberGenerator = null, build_deck: bool = true) -> EnemyState:
	if chapter == CHAPTER_TWO:
		return ChapterTwoEnemyCatalog.create_enemy(archetype, seed, source_rng, build_deck)
	return ChapterOneEnemyCatalog.create_enemy(archetype, seed, source_rng, build_deck)

static func pick_with_rng(chapter: int, tier: int, rng: RandomNumberGenerator) -> Dictionary:
	if chapter == CHAPTER_TWO:
		return ChapterTwoEnemyCatalog.draw_encounter(tier, 0, [], "", rng).get("encounter", {}).duplicate(true)
	return ChapterOneEnemyCatalog.draw_encounter(tier, 0, [], "", rng).get("encounter", {}).duplicate(true)

static func create_deck_rule(chapter: int, archetype: StringName) -> EnemyDeckRule:
	return ChapterTwoEnemyCatalog.create_deck_rule(archetype) if chapter == CHAPTER_TWO else ChapterOneEnemyCatalog.create_deck_rule(archetype)
