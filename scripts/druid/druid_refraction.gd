extends RefCounted
class_name DruidRefraction

## 只有晨光／月影导致的实际换形才产生折射。减费先处理已经在手的副本。
static func changed(u: BattleUnitState, runtime: EquipmentRuntimeState, beast: bool, ctx: Dictionary) -> void:
	if ctx.get("reason") != "guidance" or u.battle_controller.current_unit != u:
		return
	var source := ctx.get("source_card") as CardData
	if source == null:
		return
	for card in u.hand:
		var state := u.get_card_runtime_state(card, false)
		if state.get("refraction", false):
			state.ap_delta = int(state.ap_delta) - 1
	var direction := "to_beast" if beast else "to_human"
	if runtime.get_counter(direction, -1) != u.turn_serial:
		runtime.set_counter(direction, u.turn_serial)
		runtime.set_data("pending_copy", source)


static func complete(u: BattleUnitState, runtime: EquipmentRuntimeState, card: CardData) -> void:
	if runtime.get_data("pending_copy") != card:
		return
	runtime.data.erase("pending_copy")
	var copy := card.duplicate(true) as CardData
	u.mark_temporary_card(copy, 0, true, true)
	u.get_card_runtime_state(copy)["refraction"] = true
	var added: Array[CardData] = [copy]
	u.add_revealed_cards_to_hand(added, {"controller":u.battle_controller, "reason":"refraction"})
