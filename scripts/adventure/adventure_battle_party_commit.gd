extends RefCounted
class_name AdventureBattlePartyCommit

## 战后角色变更只应用到冒险命令草稿；保存成功后与随机游标、奖励一同发布。
## 不把战斗临时属性/状态整体覆盖回冒险角色。
static func apply(run: PartyRunState, result: BattleResult) -> bool:
	var seen := {}
	var uses := 0
	for state in result.hero_states:
		if state == null or state.adventure_character_id.is_empty() or seen.has(state.adventure_character_id):
			return false
		seen[state.adventure_character_id] = true
		var hero: CharacterState
		for candidate in run.party:
			if candidate.adventure_character_id == state.adventure_character_id:
				hero = candidate
				break
		if hero == null:
			return false
		var count := state.commit_curse_state_to(hero)
		if count < 0:
			return false
		uses += count
		hero.current_health = clampi(state.current_health, 1 if result.victory else 0, hero.get_max_health())
		hero.next_battle_ap_penalty = 0
		hero.consumable_slots.assign(state.consumable_slots)
		hero.ranger_element_inventory = state.ranger_element_inventory.duplicate(true)
	if uses > 0:
		var floor := run.floor_state
		if floor == null or run.random_streams == null:
			return false
		AdventureDangerService.advance(floor, floor.current_room_id, run.random_streams.get_stream(&"map_events"), uses)
	return true
