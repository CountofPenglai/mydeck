extends RefCounted
class_name AdventureQuestDelivery

const EVENT_ID := "quest_delivery"


static func is_delivery(reward: Dictionary) -> bool:
	return reward.get("event_id") == EVENT_ID


static func locks_item(reward: Dictionary, stack_id: String) -> bool:
	return is_delivery(reward) and reward.get("delivery_stack_id") == stack_id and str(reward.get("claimed_equipment", "")).is_empty()


## 只查询背包中的真实道具。开始交付和领取都在 AdventureRunCommand 的草稿中执行。
static func accepts(stack: InventoryStack, room: AdventureRoomState) -> bool:
	if room == null or room.room_type != AdventureEnums.RoomType.SHELTER or room.camp_visit_closed:
		return false
	return stack != null and stack.item_data is QuestItemData and stack.count == 1 \
		and not stack.stack_id.is_empty() and stack.item_data.delivery_site == room.shelter_type


static func _slot(bag: CharacterState, room: AdventureRoomState, stack_id: String) -> int:
	if bag != null:
		for i in bag.inventory.size():
			var stack := bag.inventory[i]
			if accepts(stack, room) and stack.stack_id == stack_id:
				return i
	return -1


static func begin(run: PartyRunState, bag: CharacterState, room: AdventureRoomState, stack_id: String, rewards: AdventureRewardService) -> Dictionary:
	var index := _slot(bag, room, stack_id)
	if index < 0:
		return {"ok": false, "message": "这里无法交付这件道具。"}
	var item := bag.inventory[index].item_data as QuestItemData
	var choices := rewards.delivery_equipment(run, stack_id, item.equipment_choices)
	if choices.is_empty():
		return {"ok": false, "message": "当前没有可领取的装备。"}
	run.adventure_flags["pending_event_reward"] = {
		"event_id": EVENT_ID, "room_id": room.room_id,
		"delivery_stack_id": stack_id, "kind": "equipment",
		"title": "交付" + item.item_name, "instructions": "选 1 件装备，确认后交付道具。",
		"starts_battle": false, "complete_room": false,
		"completion_message": "道具已交付，装备已收入共享背包。",
		"required_equipment": 1, "equipment": choices, "claimed_equipment": "",
		"cards": [], "required_card_hero_ids": [], "claimed_cards": {},
	}
	return {"ok": true, "message": "请选择 1 件本层装备。", "pending_event_reward": true}


## 读档、整理背包后按实例重新查找，不能用另一件同名道具顶替。
static func pending_slot(bag: CharacterState, room: AdventureRoomState, reward: Dictionary) -> int:
	if not is_delivery(reward) or room == null or room.room_id != reward.get("room_id") or not str(reward.get("claimed_equipment", "")).is_empty():
		return -1
	return _slot(bag, room, str(reward.get("delivery_stack_id", "")))


static func exchange(bag: CharacterState, room: AdventureRoomState, reward: Dictionary, path: String, rewards: AdventureRewardService) -> Dictionary:
	var index := pending_slot(bag, room, reward)
	if index < 0:
		return {"ok": false, "message": "待交付道具或交付地点已改变。"}
	var equipment := rewards.create_item_stack(path, bag.allocate_instance_id())
	if equipment == null or not equipment.item_data is EquipmentData:
		return {"ok": false, "message": "交付奖励不是有效的装备。"}
	# 领取前保留道具，满包时也能原格兑换。存档失败时整份草稿一起回滚。
	bag.inventory[index] = equipment
	return {"ok": true, "message": "「%s」已收入共享背包。" % equipment.item_data.item_name}
