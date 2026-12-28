extends CardEffect
class_name RangerExoticBottleCardEffect

@export_range(0, 99, 1) var center_base_damage: int = 10
@export_range(0, 99, 1) var adjacent_base_damage: int = 6

func get_fixed_equipment_slot(_context: Dictionary = {}) -> String:
	return "paired"


func requires_ranger_recipe_choice(context: Dictionary = {}) -> bool:
	return not context.has("bottle_payload")


func get_ranger_recipe_options(context: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for payload in _preview_payloads(context):
		var labels: Array[String] = []
		for element in payload:
			labels.append(BattleSurfaceState.label(element))
		result.append({"label": "不消耗元素" if payload.is_empty() else "装载：%s" % " → ".join(labels), "bottle_payload": payload.duplicate()})
	return result


func can_play(context: Dictionary = {}) -> bool:
	var user := context.get("user") as BattleUnitState
	if user == null or not user.is_ranger():
		return false
	var paired_equipment := user.character_state.get_equipment_for_attack_slot(
		"paired",
		user.get_active_weapon_face_index()
	)
	if paired_equipment == null or paired_equipment.range_type != EquipmentData.WeaponRangeType.RANGED:
		return false
	return true


func modify_effective_range(user_value, equipment_slot: String, current_range: int) -> int:
	var user := user_value as BattleUnitState
	if user == null or equipment_slot != "paired":
		return current_range
	return user.get_attack_range_for_targeting(equipment_slot, {"controller": user.battle_controller})


func can_pay_play_cost(context: Dictionary = {}) -> bool:
	var payload := _payload_from_context(context)
	if not context.has("bottle_payload") or (context.get("bottle_payload") as Array).size() != payload.size():
		return false
	var available := _preview_elements(context)
	for element in payload:
		if int(available.get(element, 0)) <= 0:
			return false
	return true


func are_targets_valid(context: Dictionary = {}, targets: Array = [], write_log: bool = true) -> bool:
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	if controller == null or user == null or targets.size() != 1 or not targets[0] is Vector2i:
		return false
	var cell := targets[0] as Vector2i
	if controller.map_data == null or not controller.map_data.is_valid_cell(cell):
		return false
	var card := context.get("card") as CardData
	var mode := card.attack_mode if card != null else CardEnums.AttackMode.THROWN
	if AttackComponentRules.cell_in_range(controller, user.cell, cell, controller.get_effective_targeting_range_at_cell(user, cell, "paired"), mode):
		return true
	if write_log:
		controller._emit_log("异域爆瓶的目标位置超出远程配件实际射程。")
	return false


func preview_affected_cells(context: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	return context.controller.map_data.get_cells_in_range(cell, 1)


func base_damage(center: bool, count: int) -> int:
	return (center_base_damage if center else adjacent_base_damage) + count * 2


func hit_metadata(card: CardData) -> Dictionary:
	return AttackComponentRules.thrown_attack_metadata({
		"source_card": card, "area": true, "intelligence_damage": true, "explosion": true,
	})


func _bonus(c: BattleController, u: BattleUnitState, card: CardData) -> int:
	return u.get_damage_bonus({"controller": c, "source": card, "card": card, "resolved_damage_type": CardEnums.DamageType.INTELLIGENCE})


func _amount(base: int, bonus: int, multiplier: float) -> int:
	return maxi(0, floori(float(base + bonus) * multiplier))


func preview_area_hits(context: Dictionary, center: Vector2i) -> Array[DamageContext]:
	var c: BattleController = context.controller
	var u: BattleUnitState = context.user
	var card: CardData = context.card
	var count := _payload_from_context(context).size()
	var bonus := _bonus(c, u, card) + BattleDamagePreview.pending(u, card)
	var multiplier := u.modify_ranger_ambush_multiplier(1.5, {}) if u.is_stealthed() else 1.0
	var hits: Array[DamageContext] = []
	for t in BattleHexLines.opponents(c, u, preview_affected_cells(context, center)):
		var amount := _amount(base_damage(t.cell == center, count), bonus, multiplier)
		var hit := DamageContext.create(c, u, t, amount)
		hit.metadata = hit_metadata(card)
		hits.append(hit)
	return hits


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if controller == null or user == null or card == null or targets.size() != 1 or not targets[0] is Vector2i:
		return
	var payload := _payload_from_context(context)
	if not user.ranger_state.pay_elements(payload):
		return
	user.sync_ranger_element_inventory()
	var target_cell := targets[0] as Vector2i
	var bonus := _bonus(controller, user, card)
	var multiplier := controller.consume_ranger_stealth_for_attack(user)
	controller.resolution_runner.begin_attack_scope()
	controller.resolution_runner.begin_descendant_scope()
	_apply_damage(controller, user, target_cell, base_damage(true, payload.size()), bonus, multiplier, "异域爆瓶中心", card)
	for cell in BattleHexGrid.neighbors(target_cell):
		if controller.map_data.is_valid_cell(cell):
			_apply_damage(controller, user, cell, base_damage(false, payload.size()), bonus, multiplier, "异域爆瓶波及", card)
	controller.resolution_runner.end_descendant_scope()
	controller.resolution_runner.end_attack_scope()
	controller.resolution_runner.enqueue_after_current_effect_queue(Callable(self, "_place_payload"), [controller, user, card, target_cell, payload, context.get("surface_direction", -1)], "异域爆瓶：投放地表")

func _place_payload(controller: BattleController, user: BattleUnitState, card: CardData, target_cell: Vector2i, payload: Array, direction: int) -> void:
	if payload.is_empty():
		return
	for element in payload:
		controller.apply_surface_element(target_cell, element, {
			"source": user,
			"source_cell": user.cell,
			"source_card": card,
			"bottle_payload": true,
			"volley": true,
			"surface_direction": direction,
		})
	var final_surface := controller.surface_state.get_element(target_cell)
	if final_surface != BattleSurfaceState.Element.NONE:
		for cell in BattleHexGrid.neighbors(target_cell):
			if controller.map_data.is_valid_cell(cell):
				controller.apply_surface_element(cell, final_surface, {
					"source": user,
					"source_cell": target_cell,
					"source_card": card,
					"bottle_spread": true,
					"volley": true,
				})
	user.remove_expired_statuses()

func _apply_damage(controller: BattleController, user: BattleUnitState, cell: Vector2i, base: int, bonus: int, multiplier: float, label: String, card: CardData) -> void:
	var amount := _amount(base, bonus, multiplier)
	var unit := controller.get_unit_at_cell(cell)
	if unit != null and unit.faction != user.faction and unit.is_alive():
		controller.apply_damage(user, unit, amount, label, hit_metadata(card))
	var object := controller.get_battle_object_at_cell(cell)
	if object != null:
		controller.apply_object_damage(user, object, amount, label, AttackComponentRules.thrown_attack_metadata({
			"source_card": card,
			"area": true,
			"source_cell": user.cell,
		}))

func _preview_payloads(context: Dictionary) -> Array[Array]:
	var elements := _preview_elements(context)
	var bases: Array[int] = []
	for element in BattleSurfaceState.BASE_ELEMENTS:
		if int(elements.get(element, 0)) > 0:
			bases.append(element)
	var result: Array[Array] = [[]]
	for first in bases:
		result.append([first])
		for second in bases:
			if first != second: result.append([first, second])
	return result

func _preview_elements(context: Dictionary) -> Dictionary:
	var user := context.get("user") as BattleUnitState
	return user.ranger_state.element_inventory if user != null else {}

func _payload_from_context(context: Dictionary) -> Array[int]:
	var raw: Array = context.get("bottle_payload", []) as Array
	if raw.size() > 2:
		return []
	var result: Array[int] = []
	for value in raw:
		var element := int(value)
		if not BattleSurfaceState.BASE_ELEMENTS.has(element) or result.has(element):
			return []
		result.append(element)
	return result
