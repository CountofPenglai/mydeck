extends RefCounted
class_name AdventureRitualService

## 删牌与锁定三张候选在同一个存档命令中完成。读档走通用必选奖励页，不再抽取。
static func resolve(session: AdventureSessionService, id: String, count: int, stack_id: String, decline := false) -> bool:
	if session == null or session._loadout_change_is_blocked() or session.pending_battle_scenario != null:
		return false
	return AdventureRunCommand.execute(session, func() -> bool:
		var run := session.current_run
		var hero := session._get_hero(id)
		if hero == null or hero.ritual_choices != count or count <= 0 or not run.get_active_party().has(hero):
			return false
		if not hero.learned_talents.has(AdventureAltarService.RITUAL):
			return false
		if decline:
			if not stack_id.is_empty():
				return false
			hero.ritual_choices -= 1
			return true
		var stack := AdventureTalentService.eligible_cards(hero).get(stack_id) as CardStack
		if stack == null:
			return false
		var cards := session.reward_service.ritual_cards(run, hero, stack_id)
		if cards.size() != 3:
			return false
		hero.remove_permanent_card(stack)
		hero.ritual_choices -= 1
		run.adventure_flags["pending_event_reward"] = {
			"kind": "cycle_ritual", "title": "轮回仪式", "complete_room": false,
			"removed": {"id": stack_id, "card_id": str(stack.card_data.card_id)},
			"instructions": "已移除「%s」。请为%s选择一张职业牌。" % [stack.card_data.card_name, hero.get_character_name()],
			"cards": cards, "required_card_hero_ids": [id], "claimed_cards": {},
			"required_equipment": 0, "equipment": [], "claimed_equipment": "",
		}
		return true)
