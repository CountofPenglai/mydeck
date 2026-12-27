extends CardEffect
class_name MonsterCardEffect

const TEMPORARY_JINX_PATH := "res://resources/cards/monster_cards/temporary_jinx.tres"

enum Kind {
	APPROACH_BITE,
	DRAG_TEAR,
	PACK_HUNT,
	HUNKER_HIDE,
	SEWAGE_SPIT,
	SUBMERGE,
	GUARD_HISS,
	EMPTY_EYE,
	LASHING_TENTACLE,
	BLOOD_MOUTH,
	EXTRA_LIMBS,
	SCORCH_SAC,
	ENLIGHTENED_TUMOR,
	NIGHT_MEMBRANE,
	IRRADIATED_GLAND,
	STAMPEDING_FEET,
	TEMPORARY_JINX,
}

@export var kind: int = Kind.APPROACH_BITE


func can_play(context: Dictionary = {}) -> bool:
	var user := context.get("user") as BattleUnitState
	return kind != Kind.TEMPORARY_JINX and user != null and user.faction == BattleUnitState.Faction.ENEMY


func is_unit_target_allowed(context: Dictionary = {}, target: BattleUnitState = null) -> bool:
	var user := context.get("user") as BattleUnitState
	if user == null or target == null or not target.is_alive():
		return false
	if kind == Kind.GUARD_HISS:
		return target.faction == user.faction
	if kind in [Kind.HUNKER_HIDE, Kind.EMPTY_EYE, Kind.ENLIGHTENED_TUMOR, Kind.TEMPORARY_JINX]:
		return target == user
	return target.faction != user.faction


func validates_target_geometry(_context: Dictionary = {}) -> bool:
	return kind in [Kind.APPROACH_BITE, Kind.SEWAGE_SPIT]


func are_targets_valid(context: Dictionary = {}, targets: Array = [], _write_log: bool = true) -> bool:
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	if controller == null or user == null:
		return false
	var origin: Vector2i = context.get("targeting_origin", user.cell)
	if kind in [Kind.HUNKER_HIDE, Kind.EMPTY_EYE, Kind.ENLIGHTENED_TUMOR, Kind.EXTRA_LIMBS, Kind.STAMPEDING_FEET, Kind.TEMPORARY_JINX]:
		return targets.is_empty() or (targets.size() == 1 and targets[0] == user)
	if kind == Kind.SUBMERGE:
		return targets.size() == 1 and targets[0] is Vector2i and _is_valid_water_cell(controller, user, targets[0], origin)
	if targets.size() != 1 or not (targets[0] is BattleUnitState):
		return false
	var target := targets[0] as BattleUnitState
	if not is_unit_target_allowed(context, target):
		return false
	var card := context.get("card") as CardData
	var allowed_range := card.get_effective_range(user, str(context.get("equipment_slot", ""))) if card != null else user.get_attack_range()
	if kind == Kind.SEWAGE_SPIT:
		return not BattleHexLines.through(controller.map_data, origin, target.cell, 3).is_empty()
	if kind == Kind.APPROACH_BITE:
		allowed_range += 1
	return BattleTargetProjection.distance(controller, user, target, origin, context) <= allowed_range


func resolves_hostility_per_target() -> bool:
	return kind == Kind.SEWAGE_SPIT


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	if controller == null or user == null:
		return super.get_target_declaration(context, targets)
	if kind == Kind.SEWAGE_SPIT and targets.size() == 1 and targets[0] is BattleUnitState:
		var area := BattleHexLines.through(controller.map_data, user.cell, targets[0].cell, 3)
		return BattleHexLines.opponents(controller, user, area)
	if kind == Kind.EXTRA_LIMBS:
		return _get_even_segment_targets(controller, user, 3)
	if kind == Kind.STAMPEDING_FEET:
		return _get_stamping_targets(controller, user)
	return super.get_target_declaration(context, targets)


func provides_area_target_cells() -> bool:
	return kind == Kind.SUBMERGE


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	if controller == null or user == null:
		return result
	var origin: Vector2i = context.get("targeting_origin", user.cell)
	for cell in controller.map_data.get_cells_in_range(origin, 4):
		if _is_valid_water_cell(controller, user, cell, origin):
			result.append(cell)
	return result


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var controller := context.get("controller") as BattleController
	var user := context.get("user") as BattleUnitState
	var card := context.get("card") as CardData
	if controller == null or user == null:
		return
	var target := targets[0] as BattleUnitState if targets.size() == 1 and targets[0] is BattleUnitState else null
	match kind:
		Kind.APPROACH_BITE:
			controller.resolution_runner.enqueue_inline_steps([
				func(): _move_into_weapon_range(controller, user, target, 1),
				func():
					if target != null and target.is_alive() and user.cell_distance_to(target) <= controller.get_effective_attack_range_against(user, target):
						controller.perform_strike(user, target, card, "逼近啃咬")], "逼近啃咬", context)
		Kind.DRAG_TEAR:
			var result := {"damage": 0}
			controller.resolution_runner.enqueue_inline_steps([
				func(): result.damage = controller.perform_strike(user, target, card, "拖曳撕扯"),
				func():
					if result.damage > 0 and target != null and target.is_alive():
						controller.force_move_toward(target, user.cell, 1, user)], "拖曳撕扯", context)
		Kind.PACK_HUNT:
			controller.perform_strike_with_modifier(user, target, card, 2 if _has_adjacent_ally(controller, user, target) else 0, "群猎")
		Kind.HUNKER_HIDE:
			user.gain_armor(5, {"controller": controller, "source_card": card})
		Kind.SEWAGE_SPIT:
			_spray(controller, user, target, card, context)
		Kind.SUBMERGE:
			if targets.size() == 1 and targets[0] is Vector2i:
				controller.apply_transfer_to_cell(user, targets[0], "潜泥")
				user.gain_armor(3, {"controller": controller, "source_card": card})
		Kind.GUARD_HISS:
			if target != null:
				target.gain_armor(4, {"controller": controller, "source": user, "source_card": card})
				target.draw_cards(1, controller.rng, {"controller": controller, "reason": "护群嘶鸣"})
		Kind.EMPTY_EYE:
			_choose_from_top_three(user)
		Kind.LASHING_TENTACLE:
			controller.resolution_runner.enqueue_inline_steps([
				func(): controller.perform_strike(user, target, card, "鞭笞触腕"),
				func():
					if target != null and target.is_alive(): _apply_stun(target, 2)], "鞭笞触腕", context)
		Kind.BLOOD_MOUTH:
			controller.resolution_runner.begin_attack_scope()
			var dealt := controller.perform_strike(user, target, card, "觅血口器")
			controller.resolution_runner.enqueue_after_current_effect_queue(func():
				if dealt > 0: controller.heal_unit(user, user, dealt, "觅血口器吸血"), [], "觅血口器吸血")
			controller.resolution_runner.end_attack_scope()
		Kind.EXTRA_LIMBS:
			_deal_even_segments(controller, user, card, _get_confirmed_targets(context, controller, user, 3))
		Kind.SCORCH_SAC:
			_queue_damage_then_surface(controller, user, target, card, 3, BattleSurfaceState.Element.FIRE, "灼喉囊", context)
		Kind.ENLIGHTENED_TUMOR:
			_manifest_from_draw_pile(controller, user, card)
		Kind.NIGHT_MEMBRANE:
			var released: int = user.release_all_manifestations({
				"controller": controller,
				"source_card": card,
				"reason": "night_membrane",
			})
			if target != null and released > 0:
				controller.lose_life(user, target, released * 2, "披夜薄膜", {"fixed_damage": true})
		Kind.IRRADIATED_GLAND:
			_discard_random_other(user, card, controller)
			_add_temporary_jinx(target, controller)
		Kind.STAMPEDING_FEET:
			_strike_all_in_range(controller, user, card, "奔踏畸足", _get_confirmed_stamping_targets(context, controller, user))
		Kind.TEMPORARY_JINX:
			pass


## “然后”是正文步骤边界：伤害的全部派生与死亡检查结束后才铺设地表。
## 伤害为0或目标已死也不取消后一步，仍向目标所在格施加元素。
func _spray(c: BattleController, u: BattleUnitState, target: BattleUnitState, card: CardData, context: Dictionary) -> void:
	if target == null:
		return
	var area := BattleHexLines.through(c.map_data, u.cell, target.cell, 3)
	var steps: Array[Callable] = []
	for other in BattleHexLines.opponents(c, u, area):
		steps.append(_deal_typed_damage.bind(c, u, other, card, 3, CardEnums.DamageType.INTELLIGENCE, "污水喷吐"))
	# 命中与施水各用一个表现间隔。各格照原顺序结算，空格也能成为静水潜伏的落点。
	var timing := c.resolution_runner.timing
	timing.begin_group()
	c.resolution_runner.enqueue_inline_steps(steps, "污水喷吐", context)
	timing.end_group()
	steps.clear()
	for cell in area:
		if c.map_data.is_valid_cell(cell):
			steps.append(c.apply_base_surface_element.bind(cell, BattleSurfaceState.Element.WATER))
	timing.begin_group()
	c.resolution_runner.enqueue_inline_steps(steps, "污水喷吐", context)
	timing.end_group()


func _queue_damage_then_surface(controller: BattleController, user: BattleUnitState, target: BattleUnitState, card: CardData, base: int, element: int, label: String, context: Dictionary) -> void:
	controller.resolution_runner.enqueue_inline_steps([
		func(): _deal_typed_damage(controller, user, target, card, base, CardEnums.DamageType.INTELLIGENCE, label),
		func():
			if target != null:
				controller.apply_base_surface_element(target.cell, element)], label, context)


func _deal_typed_damage(controller: BattleController, user: BattleUnitState, target: BattleUnitState, card: CardData, base: int, damage_type: int, label: String) -> int:
	if target == null:
		return 0
	var total := base + user.get_damage_bonus({"controller": controller, "card": card, "target": target, "resolved_damage_type": damage_type})
	return controller.apply_damage(user, target, total, label, {"source_card": card, "resolved_damage_type": damage_type})


func _move_into_weapon_range(controller: BattleController, user: BattleUnitState, target: BattleUnitState, max_steps: int) -> void:
	if target == null or user.cell_distance_to(target) <= user.get_attack_range():
		return
	var best := BattleHexGrid.INVALID_CELL
	var best_distance := user.cell_distance_to(target)
	for cell in controller.map_data.get_cells_in_range(user.cell, max_steps):
		if BattleCardPathMovement.query_path(controller, user, user.cell, cell, max_steps).is_empty():
			continue
		var distance := controller.map_data.get_distance(cell, target.cell)
		if distance < best_distance:
			best = cell
			best_distance = distance
	if best != BattleHexGrid.INVALID_CELL:
		BattleCardPathMovement.move_to_committed_cell(controller, user, best, max_steps, "逼近啃咬")


func _has_adjacent_ally(controller: BattleController, user: BattleUnitState, target: BattleUnitState) -> bool:
	if target == null:
		return false
	for ally in controller.units:
		if ally != null and ally != user and ally.is_alive() and ally.faction == user.faction and ally.cell_distance_to(target) <= 1:
			return true
	return false


func _is_valid_water_cell(controller: BattleController, user: BattleUnitState, cell: Vector2i, origin: Vector2i) -> bool:
	return controller.map_data.is_valid_cell(cell) \
		and controller.map_data.get_distance(origin, cell) <= 4 \
		and controller.surface_state.get_readable_elements(cell).has(BattleSurfaceState.Element.WATER) \
		and controller.targeting.is_unit_cell_clear(user, cell, false)


func _choose_from_top_three(user: BattleUnitState) -> void:
	var count := mini(3, user.draw_pile.size())
	if count <= 0:
		return
	var top: Array[CardData] = []
	for _i in range(count):
		top.append(user.draw_pile.pop_back())
	var chosen: CardData = top.pop_front() as CardData
	user.hand.append(chosen)
	for card in top:
		user.draw_pile.push_front(card)


func _apply_stun(target: BattleUnitState, amount: int) -> void:
	if target == null:
		return
	var stun := StunStatus.new()
	stun.stacks = amount
	target.add_status(stun)


func _get_even_segment_targets(controller: BattleController, user: BattleUnitState, segment_count: int) -> Array[BattleUnitState]:
	var targets := controller.get_opposing_units(user)
	var attack_range := user.get_attack_range()
	targets = targets.filter(func(target: BattleUnitState) -> bool: return user.cell_distance_to(target) <= attack_range)
	if targets.is_empty():
		return []
	targets.sort_custom(func(a: BattleUnitState, b: BattleUnitState) -> bool:
		var da := user.cell_distance_to(a)
		var db := user.cell_distance_to(b)
		if da != db:
			return da < db
		if a.get_current_health() != b.get_current_health():
			return a.get_current_health() < b.get_current_health()
		return a.turn_order_index < b.turn_order_index
	)
	var result: Array[BattleUnitState] = []
	if targets.is_empty():
		return result
	for index in range(segment_count):
		result.append(targets[index % targets.size()] as BattleUnitState)
	return result


func _get_confirmed_targets(context: Dictionary, controller: BattleController, user: BattleUnitState, segment_count: int) -> Array[BattleUnitState]:
	var declaration := context.get("confirmed_target_declaration", []) as Array
	var result: Array[BattleUnitState] = []
	for target_value in declaration:
		var target := target_value as BattleUnitState
		if target != null:
			result.append(target)
	return result if not result.is_empty() else _get_even_segment_targets(controller, user, segment_count)


func _deal_even_segments(controller: BattleController, user: BattleUnitState, card: CardData, targets: Array[BattleUnitState]) -> void:
	var damage_type := user.build_strike_profile_object().primary_damage_type
	for target in targets:
		if target != null and target.is_alive() and target.is_deployed and target.faction != user.faction \
				and user.cell_distance_to(target) <= user.get_attack_range():
			_deal_typed_damage(controller, user, target, card, 1, damage_type, "增生附肢")


func _manifest_from_draw_pile(controller: BattleController, user: BattleUnitState, source_card: CardData) -> void:
	var candidate: CardData
	for card in user.draw_pile:
		if card != source_card and card.has_mutation_fields():
			candidate = card
			break
	if candidate == null:
		return
	var manifested: CardData = user.manifest_card_from_draw_pile(candidate, {
		"controller": controller,
		"source_card": source_card,
		"reason": "enlightened_tumor",
	}) as CardData
	if manifested != null:
		controller._emit_log("%s 显化了%s。" % [user.get_display_name(), manifested.card_name])


func _discard_random_other(user: BattleUnitState, source_card: CardData, controller: BattleController) -> void:
	var candidates: Array[CardData] = []
	for card in user.hand:
		if card != source_card:
			candidates.append(card)
	if not candidates.is_empty():
		user.discard_card(candidates[controller.rng.randi_range(0, candidates.size() - 1)], {"controller": controller, "reason": "辐照腺体"})


func _add_temporary_jinx(target: BattleUnitState, controller: BattleController) -> void:
	if target == null:
		return
	var template := load(TEMPORARY_JINX_PATH) as CardData
	if template == null:
		return
	var card := template.duplicate(true) as CardData
	target.draw_pile.append(card)
	target.mark_temporary_card(card, 0, false, false)
	target.shuffle_draw_pile(controller.rng)


func _get_stamping_targets(controller: BattleController, user: BattleUnitState) -> Array[BattleUnitState]:
	var result: Array[BattleUnitState] = []
	for target in controller.get_opposing_units(user):
		if target != null and target.is_alive() and target.is_deployed and user.cell_distance_to(target) <= controller.get_effective_attack_range_against(user, target):
			result.append(target)
	return result


func _get_confirmed_stamping_targets(context: Dictionary, controller: BattleController, user: BattleUnitState) -> Array[BattleUnitState]:
	var declaration := context.get("confirmed_target_declaration", []) as Array
	var result: Array[BattleUnitState] = []
	for target_value in declaration:
		var target := target_value as BattleUnitState
		if target != null:
			result.append(target)
	return result if not result.is_empty() else _get_stamping_targets(controller, user)


func _strike_all_in_range(controller: BattleController, user: BattleUnitState, card: CardData, label: String, targets: Array[BattleUnitState]) -> void:
	controller.resolution_runner.timing.begin_group()
	for target in targets:
		controller.enqueue_effect(Callable(self, "_strike_if_still_in_range"), [controller, user, target, card, label], 0, label)
	controller.resolution_runner.timing.end_group()

func _strike_if_still_in_range(controller: BattleController, user: BattleUnitState, target: BattleUnitState, card: CardData, label: String) -> void:
	if user.is_alive() and target != null and target.is_alive() and target.is_deployed and target.faction != user.faction and user.cell_distance_to(target) <= controller.get_effective_attack_range_against(user, target):
		controller.perform_strike(user, target, card, label)

func uses_queued_resolution_steps(_context: Dictionary = {}, _targets: Array = []) -> bool:
	return kind in [Kind.APPROACH_BITE, Kind.DRAG_TEAR, Kind.LASHING_TENTACLE, Kind.STAMPEDING_FEET, Kind.SEWAGE_SPIT, Kind.SCORCH_SAC]
