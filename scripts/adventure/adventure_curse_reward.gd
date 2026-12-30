extends RefCounted
class_name AdventureCurseReward

## 一场可同时发放多道升档诅咒与一张独立携咒。发奖和推进本章领取记录共享胜利事务。
static func attach(run: PartyRunState, room: AdventureRoomState, battle_id: String, ids: Array) -> bool:
	if ids.is_empty():
		return true
	if room == null or room.is_overrun():
		return false
	var choices := {}
	for id in ids:
		if CurseCatalog.find(id) == null or choices.has(id):
			push_error("战斗 %s 的诅咒无效或重复 %s" % [battle_id, id])
			return false
		choices[id] = ""
	var reward: Dictionary = run.adventure_flags.get("pending_reward", {})
	if reward.is_empty() or reward.get("settled", false):
		reward = {"room_id": room.room_id, "title": "战斗胜利"}
		run.begin_transaction(AdventureEnums.TransactionType.REWARD, "reward_%s" % room.room_id, {"room_id": room.room_id})
	reward["curse_battle"] = battle_id
	reward["curse_choices"] = choices
	run.adventure_flags["pending_reward"] = reward
	run.floor_state.offered_curse_count = run.floor_state.danger_curses.size()
	return true


## 空字符串为待选，角色永久 ID 为领取，false 为已放弃。
static func claim(session: AdventureSessionService, battle_id: String, id: String, hero_id: String, decline := false) -> bool:
	if battle_id.is_empty() or not session.has_pending_reward():
		return false
	var run := session.current_run
	var reward: Dictionary = run.adventure_flags.pending_reward
	var choice: Variant = reward.get("curse_choices", {}).get(id)
	if reward.get("curse_battle") != battle_id or not choice is String or not choice.is_empty():
		return false
	if decline:
		reward.curse_choices[id] = false
		return true
	var definition := CurseCatalog.find(id)
	for hero in run.party:
		if hero.adventure_character_id == hero_id and hero.acquire_curse(definition) != null:
			reward.curse_choices[id] = hero_id
			return true
	return false


static func valid(reward: Dictionary, party: Array) -> bool:
	if not reward.has("curse_choices"):
		return not reward.has("curse_battle")
	if not reward.get("curse_battle") is String or reward.curse_battle.is_empty() or not reward.curse_choices is Dictionary or reward.curse_choices.is_empty():
		return false
	for id in reward.curse_choices:
		if not id is String or CurseCatalog.find(id) == null:
			return false
		var choice: Variant = reward.curse_choices[id]
		if choice is bool and not choice:
			continue
		if not choice is String or (not choice.is_empty() and not party.any(func(h): return h is Dictionary and h.get("id") == choice)):
			return false
	return true
