extends RefCounted
class_name AdventureCurseReward

## 只读进战快照。敌人没有发动、发动后死亡或复制施法都不会改变战利品。
static func attach(run: PartyRunState, room: AdventureRoomState, battle_id: String, id: String) -> bool:
	if id.is_empty():
		return true
	if CurseCatalog.find(id) == null or room == null:
		push_error("无法发放战斗 %s 的诅咒 %s" % [battle_id, id])
		return false
	# 事件可能另有后续选择。用独立奖励页先处理诅咒，不覆盖事件奖励。
	var reward: Dictionary = run.adventure_flags.get("pending_reward", {})
	if reward.is_empty() or reward.get("settled", false):
		reward = {"room_id": room.room_id, "title": "战斗胜利"}
		run.begin_transaction(AdventureEnums.TransactionType.REWARD, "reward_%s" % room.room_id, {"room_id": room.room_id})
	reward["curse_id"] = id
	reward["curse_battle"] = battle_id
	reward["curse_recipient"] = ""
	run.adventure_flags["pending_reward"] = reward
	return true


static func claim(session: AdventureSessionService, battle_id: String, id: String, hero_id: String) -> bool:
	if battle_id.is_empty() or not session.has_pending_reward():
		return false
	var run := session.current_run
	var reward: Dictionary = run.adventure_flags.pending_reward
	if reward.get("curse_battle") != battle_id or reward.get("curse_id") != id or reward.get("curse_recipient") != "":
		return false
	var definition := CurseCatalog.find(id)
	for hero in run.party:
		if hero.adventure_character_id == hero_id and hero.acquire_curse(definition) != null:
			reward.curse_recipient = hero_id
			return true
	return false
