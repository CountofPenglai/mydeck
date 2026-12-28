extends RefCounted
class_name AdventureCamp

## 营地只保存本次驻留的行动记录。跨战准备写入队伍，在下一场战斗快照中消费。
const TYPES := AdventureEnums.ShelterType
const BENEFITS := {
	TYPES.OUTPOST: "老兵教导 · 免费删除一张非诅咒牌",
	TYPES.SANCTUARY: "自然恩赐 · 一人本局最大生命 +3，恢复 3 点",
	TYPES.ADVENTURER_CAMP: "交换战利品 · 领一件本章装备，可另换一件同品质装备（三选一）",
}


static func badge(room: AdventureRoomState) -> String:
	return {TYPES.OUTPOST: "训", TYPES.SANCTUARY: "愈", TYPES.ADVENTURER_CAMP: "换"}[room.shelter_type]


static func remaining(room: AdventureRoomState) -> int:
	if room == null or not room.rest_used or room.camp_visit_closed:
		return 0
	return maxi(0, 3 - room.runtime_data.get("actions", []).size())


static func rest(s: AdventureSessionService, room: AdventureRoomState) -> bool:
	if room == null or room.rest_used or not s._camp_is_available():
		return false
	var run := s.current_run
	var data := room.runtime_data
	room.rest_used = true
	data.actions = []
	s._heal_party_percent((30 + int(AdventureCurios.powers(run).get("rest", 0))) / 100.0)
	data.supplies = ChapterEvents.supplies(run, 3)
	if room.shelter_type == TYPES.ADVENTURER_CAMP:
		var gear := ChapterEvents.gear(run, room, "gift", 1)
		if gear.is_empty():
			return false
		data.gift = gear[0]
		if s.has_bag_space() and not collect(s, room):
			return false
	s._save_and_emit("扎营休息完毕。专属奖励不消耗三次行动。")
	return true


static func collect(s: AdventureSessionService, room: AdventureRoomState) -> bool:
	var data := room.runtime_data
	if not data.has("gift") or not s._store_reward_item(data.gift).ok:
		return false
	s.current_run.mark_equipment_reward_drawn(data.gift)
	data.received = data.gift
	data.erase("gift")
	# 同品质的装备共享一组候选，先冻结四件，展示时排除交出的实物。
	data.exchange = {}
	var rng := s.current_run.random_streams.get_stream(&"equipment_rewards")
	for gear in AdventureRewardService.REWARD_CATALOG.equipment:
		if gear.has_tag("事件"):
			continue
		if not s.current_run.party.any(func(member): return gear.is_available_to_class(member.character_data.character_class)):
			continue
		var key := str(gear.rarity)
		if not data.exchange.has(key):
			data.exchange[key] = []
		data.exchange[key].append(gear.resource_path)
	for key in data.exchange:
		AdventureContentAllocator._shuffle(data.exchange[key], rng)
		data.exchange[key] = data.exchange[key].slice(0, 4)
	return true


static func used(room: AdventureRoomState, action: String, hero_id := "") -> bool:
	return room.runtime_data.get("actions", []).has(action + "/" + hero_id)


static func spend(room: AdventureRoomState, action: String, hero_id := "") -> bool:
	if remaining(room) == 0 or used(room, action, hero_id):
		return false
	room.runtime_data.actions.append(action + "/" + hero_id)
	return true


## 仅由验证选择后的冒险命令调用。失败时整个草稿回滚。
static func apply(s: AdventureSessionService, room: AdventureRoomState, action: String, picks: Array) -> bool:
	var run := s.current_run
	var data := room.runtime_data
	var id := str(picks[0]) if not picks.is_empty() else ""
	var hero := s._get_hero(id)
	match action:
		"gift":
			return collect(s, room)
		"lesson", "bless", "swap", "keep":
			if data.get("benefit", false):
				return false
			match action:
				"lesson":
					if s._remove_card_stack(hero, picks[1]).is_empty():
						return false
				"bless":
					hero.persistent_max_health_modifier += 3
					hero.current_health = mini(hero.get_max_health(), hero.current_health + 3)
				"swap":
					if not ChapterEvents.consume(run, id) or not s._store_reward_item(picks[1]).ok:
						return false
					run.mark_equipment_reward_drawn(picks[1])
			data.benefit = true
			return true
	if not spend(room, action, id if action in ["bandage", "armor"] else ""):
		return false
	match action:
		"bandage":
			var percent := 25 + int(AdventureCurios.powers(run).get("bandage", 0))
			hero.current_health = mini(hero.get_max_health(), hero.current_health + floori(hero.get_max_health() * percent / 100.0))
		"armor":
			var armor: Dictionary = run.adventure_flags.get("camp_armor", {})
			armor[id] = int(armor.get(id, 0)) + 8
			run.adventure_flags.camp_armor = armor
		"tactics":
			run.adventure_flags.tactical_rehearsal = true
		"scout":
			return not AdventureRevealService.scout(run).is_empty()
		"pack":
			return s._store_reward_item(id).ok
		_:
			return false
	return true
