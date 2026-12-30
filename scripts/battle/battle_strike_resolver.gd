extends RefCounted
class_name BattleStrikeResolver

## 一段范围攻击共享打击编号、消耗和加值；各目标仍以自己的防御、距离与反击条件结算。
class Area:
	var snapshot := {}
	var component := {}
	var face := {}
	var event := {}
	var attack_scope := 0

	func collect(hit: Dictionary) -> void:
		if event.is_empty():
			event = hit
		else:
			event.actual_damage += hit.actual_damage
			event.attack_results.append_array(hit.attack_results)
			event.attack_result_objects.append_array(hit.attack_result_objects)
			if not event.has("target") and hit.has("target"):
				event.target = hit.target


var controller: BattleController
var _next_strike_id := 1


func setup(new_controller: BattleController) -> void:
	controller = new_controller
	_next_strike_id = 1


func perform_strike(attacker: BattleUnitState, target: BattleUnitState, source = null, label: String = "打击", equipment_slot: String = "") -> int:
	return perform_strike_with_modifier(attacker, target, source, 0, label, equipment_slot)


func perform_strike_with_modifier(attacker: BattleUnitState, target: BattleUnitState, source = null, damage_modifier: int = 0, label: String = "打击", equipment_slot: String = "") -> int:
	return perform_strike_with_modifier_and_multiplier(attacker, target, source, damage_modifier, 1.0, label, equipment_slot)


func perform_strike_with_multiplier(attacker: BattleUnitState, target: BattleUnitState, source = null, damage_multiplier: float = 1.0, label: String = "打击", equipment_slot: String = "") -> int:
	return perform_strike_with_modifier_and_multiplier(attacker, target, source, 0, damage_multiplier, label, equipment_slot)


## 同一范围打击只在第一名目标结算时检查组件可用性。最后一发弹药也要覆盖整个区域。
func _component(attacker: BattleUnitState, source: CardData, slot: String, area: Area) -> Dictionary:
	if area != null and not area.snapshot.is_empty():
		return area.component
	var context := {"controller": controller, "user": attacker, "equipment_slot": slot}
	if area != null:
		context.merge(area.face)
	var result := AttackComponentRules.resolve(attacker, source, context)
	if area != null:
		area.component = result
	return result


func perform_strike_with_modifier_and_multiplier(attacker: BattleUnitState, target: BattleUnitState, source = null, damage_modifier: int = 0, damage_multiplier: float = 1.0, label: String = "打击", equipment_slot: String = "", options: Dictionary = {}) -> int:
	if controller == null or attacker == null or target == null or (not attacker.is_alive() and not (options.get("committed_sacrifice", false) and attacker.can_receive_pending_effects())) or (not target.is_alive() and not (bool(options.get("allow_pending_death_target", false)) and target.can_receive_pending_effects())):
		return 0
	if options.get("recheck_range", false) and (not target.is_deployed or target.faction == attacker.faction or attacker.cell_distance_to(target) > controller.get_effective_attack_range_against(attacker, target)):
		return 0
	var area := options.get("area") as Area
	var component := _component(attacker, source as CardData, equipment_slot, area)
	if not component.ok:
		return 0
	equipment_slot = component.slot
	if (area == null or area.snapshot.is_empty()) and not attacker.can_use_attack_mode(equipment_slot, {"controller": controller, "target": target, "source": source}):
		return 0

	# 先检查原目标的打击权限，再由实际承受者处理闪避和防御。范围内的逐个打击不触发护卫。
	var original_target := target
	if not options.get("area_strike", false):
		target = GuardStatus.receiver(controller, attacker, target)
	# 等到每名实际承受者结算时再取位置。高危加值替换本击的普通加值，不改动共享的攻击快照。
	var risk := options.get("high_risk") as EnemyIntentDeclaration
	if risk != null and risk.in_high_risk(target):
		damage_modifier = int(options.high_risk_bonus)
	var profile_context := options.duplicate()
	profile_context["controller"] = controller
	profile_context["source"] = source
	profile_context["original_target"] = original_target
	profile_context["target"] = target
	profile_context["label"] = label
	profile_context["equipment_slot"] = equipment_slot
	profile_context["strike"] = true
	profile_context.erase("area")
	profile_context = _prepare_strike(attacker, profile_context, component.range_type, area)
	var profile := attacker.build_strike_profile_object(equipment_slot, profile_context)
	profile.primary_range_type = component.range_type
	var judgment := int(profile_context.judgment)
	damage_modifier += int(profile_context.shared_bonus)
	var shadow := EnemyCurseRules.shadow_partner(target) if profile_context.get("borrow_shadow", false) else null
	if shadow != null:
		damage_modifier += EnemyCurseRules.FIRST_STRIKE_BONUS
	var resolved_multiplier := damage_multiplier * float(profile_context.shared_multiplier) * profile.target_multiplier
	var primary_weapon_damage := int(options.get("primary_base_damage_override", profile.primary_base_damage))
	var primary_base_damage := maxi(0, primary_weapon_damage + profile.primary_damage_bonus + damage_modifier)
	var primary_damage := _apply_damage_multiplier(primary_base_damage, resolved_multiplier)
	var card := source as CardData
	var inverted := card != null and card._is_inverted_context(area.face if area != null else {"user": attacker})
	var damage_metadata := {
		"damage_weapon": profile.primary_equipment, "inverted": inverted,
		"strike_equipment": profile_context.strike_equipment,
		"strike_id": profile_context.strike_id,
		"attack_action_id": profile_context.attack_action_id,
		"strike": true,
		"counterattack": options.get("counterattack", false),
		"range_type": profile.primary_range_type,
		"equipment_slot": profile.primary_slot,
		"resolved_damage_type": profile.primary_damage_type,
		"fixed_damage": profile.primary_damage_type == CardEnums.DamageType.FIXED,
		"strike_motion": BattleStrikeFeedback.resolve_motion(source, profile.primary_equipment, profile.primary_range_type),
		"source_card": source,
		"ignore_ranged_surface_reduction": bool(options.get("ignore_ranged_surface_reduction", false)),
		"ignore_armor": bool(profile_context.get("ignore_armor", false)),
		"surface_element": int(profile_context.get("surface_element", BattleSurfaceState.Element.NONE)),
	}
	if shadow != null:
		damage_metadata["shadow_partner"] = shadow
	var actual_damage := controller.apply_damage(attacker, target, primary_damage, label, damage_metadata)
	var hit_results: Array[StrikeHitResult] = [
		StrikeHitResult.create(profile.primary_slot, profile.primary_equipment, primary_damage, actual_damage)
	]

	if profile.add_offhand and target.can_receive_pending_effects():
		var offhand_base_damage := maxi(0, profile.offhand_base_damage + profile.offhand_damage_bonus + damage_modifier)
		var offhand_damage := _apply_damage_multiplier(offhand_base_damage, resolved_multiplier)
		var offhand_actual := controller.apply_damage(attacker, target, offhand_damage, "%s（副手）" % label, {
			"strike_id": profile_context.strike_id,
			"attack_action_id": profile_context.attack_action_id,
			"strike": true,
			"counterattack": options.get("counterattack", false),
			"range_type": profile.primary_range_type,
			"equipment_slot": "off",
			"damage_weapon": profile.offhand_equipment, "inverted": inverted,
			"resolved_damage_type": profile.offhand_damage_type,
			"fixed_damage": profile.offhand_damage_type == CardEnums.DamageType.FIXED,
			"strike_motion": BattleStrikeFeedback.resolve_motion(source, profile.offhand_equipment, profile.primary_range_type),
			"source_card": source,
			"ignore_ranged_surface_reduction": bool(options.get("ignore_ranged_surface_reduction", false)),
		})
		actual_damage += offhand_actual
		hit_results.append(StrikeHitResult.create("off", profile.offhand_equipment, offhand_damage, offhand_actual))

	var attack_results := []
	for result in hit_results:
		attack_results.append(result.to_dict())

	var trigger_context := {
		"controller": controller,
		"action_id": controller.get_current_action_id(),
		"attacker": attacker,
		"target": target,
		"source": source,
		"damage_amount": primary_damage,
		"base_damage_amount": primary_base_damage,
		"damage_modifier": damage_modifier,
		"damage_multiplier": resolved_multiplier,
		"actual_damage": actual_damage,
		"label": label,
		"strike_profile": profile.to_dict(),
		"strike_profile_object": profile,
		"attack_results": attack_results,
		"attack_result_objects": hit_results,
		"equipment_slot": profile.primary_slot,
		"strike_options": options.duplicate(),
	}
	trigger_context.merge(profile_context)
	trigger_context.strike_options.erase("area")
	controller.resolution_runner.begin_trigger_event(&"after_strike")
	if area == null:
		_notify_strike(attacker, trigger_context)
	else:
		area.collect(trigger_context)
	BastionInfantry.struck(controller, target, attacker, profile.primary_range_type)
	if target != original_target and GuardStatus.is_fish_guard(target) and not options.get("counterattack", false):
		controller.enqueue_trigger(BattleReaction.counter.bind(controller, target, attacker, "盾矛反击"), [], BattleEffectPriority.BENEFIT, "盾矛反击")
	controller.resolution_runner.invoke_trigger(Callable(controller.druid_battle_rules, "notify_strike_finished"), [attacker, target, trigger_context])
	controller.resolution_runner.end_trigger_event()
	BattleReportRules.finish_judgment(controller, attacker, target, profile_context.strike_id, judgment)
	return actual_damage


func perform_object_strike_with_modifier(
	attacker: BattleUnitState,
	target: BattleObjectState,
	source = null,
	damage_modifier: int = 0,
	label: String = "打击",
	equipment_slot: String = "",
	area: Area = null
) -> int:
	if controller == null or attacker == null or target == null \
			or not attacker.is_alive() or not target.can_be_damaged():
		return 0
	var component := _component(attacker, source as CardData, equipment_slot, area)
	if not component.ok:
		return 0
	equipment_slot = component.slot
	var profile_context := {
		"controller": controller,
		"source": source,
		"target_object": target,
		"goddess_followup": attacker.ranger_state.followup_slot == equipment_slot and not equipment_slot.is_empty(),
		"label": label,
		"equipment_slot": equipment_slot,
		"strike": true,
	}
	if (area == null or area.snapshot.is_empty()) and not attacker.can_use_attack_mode(equipment_slot, profile_context):
		return 0
	profile_context = _prepare_strike(attacker, profile_context, component.range_type, area)
	damage_modifier += int(profile_context.shared_bonus)
	var profile := attacker.build_strike_profile_object(equipment_slot, profile_context)
	var damage_multiplier := float(profile_context.shared_multiplier)
	var primary_damage := maxi(
		0,
		profile.primary_base_damage + profile.primary_damage_bonus + damage_modifier
	)
	primary_damage = _apply_damage_multiplier(primary_damage, damage_multiplier)
	var actual_damage := controller.apply_object_damage(
		attacker,
		target,
		primary_damage,
		label,
		{
			"strike_id": profile_context.strike_id,
			"attack_action_id": profile_context.attack_action_id,
			"strike": true,
			"range_type": profile.primary_range_type,
			"equipment_slot": equipment_slot,
			"strike_motion": BattleStrikeFeedback.resolve_motion(source, profile.primary_equipment, profile.primary_range_type),
			"source_cell": attacker.cell,
			"attack_scope_id": area.attack_scope if area != null else 0,
			"source_card": source,
		}
	)
	var hit_results: Array[StrikeHitResult] = [
		StrikeHitResult.create(
			profile.primary_slot,
			profile.primary_equipment,
			primary_damage,
			actual_damage
		)
	]
	if profile.add_offhand and target.can_be_damaged():
		var offhand_damage := maxi(
			0,
			profile.offhand_base_damage + profile.offhand_damage_bonus + damage_modifier
		)
		offhand_damage = _apply_damage_multiplier(offhand_damage, damage_multiplier)
		var offhand_actual := controller.apply_object_damage(
			attacker,
			target,
			offhand_damage,
			"%s（副手）" % label,
			{
				"strike_id": profile_context.strike_id,
				"attack_action_id": profile_context.attack_action_id,
				"strike": true,
				"range_type": profile.primary_range_type,
				"equipment_slot": "off",
				"strike_motion": BattleStrikeFeedback.resolve_motion(source, profile.offhand_equipment, profile.primary_range_type),
				"source_cell": attacker.cell,
				"attack_scope_id": area.attack_scope if area != null else 0,
				"source_card": source,
			}
		)
		actual_damage += offhand_actual
		hit_results.append(StrikeHitResult.create(
			"off",
			profile.offhand_equipment,
			offhand_damage,
			offhand_actual
		))
	var attack_results: Array = []
	for result in hit_results:
		attack_results.append(result.to_dict())
	var trigger_context := {
		"controller": controller,
		"action_id": controller.get_current_action_id(),
		"attacker": attacker,
		"target_object": target,
		"source": source,
		"damage_amount": primary_damage,
		"base_damage_amount": primary_damage,
		"damage_modifier": damage_modifier,
		"damage_multiplier": damage_multiplier,
		"actual_damage": actual_damage,
		"label": label,
		"strike_profile": profile.to_dict(),
		"strike_profile_object": profile,
		"attack_results": attack_results,
		"attack_result_objects": hit_results,
		"equipment_slot": profile.primary_slot,
		"strike_options": {"object_target": true},
	}
	trigger_context.merge(profile_context)
	if area != null:
		area.collect(trigger_context)
	else:
		controller.resolution_runner.begin_trigger_event(&"after_strike")
		_notify_strike(attacker, trigger_context)
		controller.resolution_runner.end_trigger_event()
	return actual_damage


func _apply_damage_multiplier(amount: int, multiplier: float) -> int:
	if amount <= 0:
		return 0

	return maxi(0, floori(float(amount) * multiplier))

func _strike_identity(attacker: BattleUnitState, equipment_slot: String) -> Dictionary:
	var strike_id := _next_strike_id
	_next_strike_id += 1
	var action_id := controller.get_current_action_id()
	return {
		"strike_id": strike_id,
		"action_id": action_id,
		"attack_action_id": action_id if action_id > 0 else -strike_id,
		"strike_equipment": attacker.character_state.weapon_equipment if attacker.character_state != null else attacker.enemy_state.get_active_weapon(),
		"equipment_slot": equipment_slot,
	}

## 预留只在本次第一个合法命中执行。多次武器伤害会分别进入此处，双持不会再预留一次。
func _prepare_strike(attacker: BattleUnitState, context: Dictionary, range_type: int, area: Area) -> Dictionary:
	if area != null and not area.snapshot.is_empty():
		context.merge(area.snapshot)
		context["judgment"] = 0
		return context
	context.merge(_strike_identity(attacker, context.equipment_slot))
	var judgment := BattleReportRules.claim_judgment(controller, attacker) if context.has("target") else 0
	var blessing := BattleReportRules.claim_judgment(controller, attacker, true) if context.has("target") else 0
	context["judgment"] = judgment
	context["shared_bonus"] = (judgment + blessing) * 3 + CathedralBattle.claim_sword(attacker)
	EnemyCurseRules.reserve_strike(attacker, context)
	attacker.reserve_weapon_strike(context, range_type)
	context = attacker.notify_before_strike(context)
	var multiplier := float(context.get("ranger_attack_multiplier", 1.0))
	if context.get("equipment_automatic", false):
		attacker.leave_stealth()
	elif not context.get("skip_ranger_ambush", false) and not context.get("goddess_followup", false):
		var ambush := controller.consume_ranger_stealth_for_attack(attacker,
			maxf(multiplier, float(context.get("ranger_ambush_override", 0.0))), context)
		multiplier = maxf(ambush, multiplier)
	context["shared_multiplier"] = multiplier
	if area != null:
		area.snapshot = context.duplicate()
		for key in ["target", "original_target", "target_object"]:
			area.snapshot.erase(key)
	return context


func _notify_strike(attacker: BattleUnitState, event: Dictionary) -> void:
	attacker.notify_after_strike(event)
	controller.enqueue_trigger(Callable(controller, "_emit_basic_attack_trigger"), [event], 0, "普通攻击触发", event)


func finish_area(area: Area) -> void:
	if area.event.is_empty():
		return
	controller.resolution_runner.begin_trigger_event(&"after_strike")
	_notify_strike(area.event.attacker, area.event)
	controller.resolution_runner.end_trigger_event()


func perform_weapon_zone(context: Dictionary, hits: Dictionary, label: String) -> void:
	perform_area_strike(context, hits.keys(), 0, label, {}, hits)


func perform_area_strike(context: Dictionary, targets: Array, modifier: int, label: String,
		options: Dictionary = {}, per_target: Dictionary = {}) -> void:
	var area := Area.new()
	# 天赋可跨形态打出另一面，攻击方式跟随实际打出的牌面。
	if context.has("druid_orientation"):
		area.face["druid_orientation"] = context.druid_orientation
	var u := context.user as BattleUnitState
	var slot := str(context.get("equipment_slot", ""))
	var card := context.card as CardData
	var runner := controller.resolution_runner
	runner.begin_attack_scope()
	area.attack_scope = runner.attack_after_scopes.back()
	runner.timing.begin_group()
	for t in targets:
		if t is BattleObjectState:
			controller.enqueue_effect(perform_object_strike_with_modifier, [u, t, card, modifier, label, slot, area], 0, label, context)
		else:
			var hit: Dictionary = per_target.get(t, {})
			controller.enqueue_effect(perform_strike_with_modifier_and_multiplier,
				[u, t, card, hit.get("bonus", modifier), hit.get("multiplier", 1.0), label, slot,
				options.merged({"area_strike": true, "area": area})], 0, label, context)
	runner.timing.end_group()
	controller.enqueue_effect(finish_area, [area], 0, label + "完成", context, 0.0)
	runner.end_attack_scope()
