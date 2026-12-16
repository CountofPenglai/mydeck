extends RefCounted
class_name BattleStrikeResolver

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


func perform_strike_with_modifier_and_multiplier(attacker: BattleUnitState, target: BattleUnitState, source = null, damage_modifier: int = 0, damage_multiplier: float = 1.0, label: String = "打击", equipment_slot: String = "", options: Dictionary = {}) -> int:
	if controller == null or attacker == null or target == null or not attacker.is_alive() or (not target.is_alive() and not (bool(options.get("allow_pending_death_target", false)) and target.can_receive_pending_effects())):
		return 0
	var component := AttackComponentRules.resolve(attacker, source as CardData, {"controller": controller, "user": attacker, "equipment_slot": equipment_slot})
	if not component.ok:
		return 0
	equipment_slot = component.slot
	if not attacker.can_use_attack_mode(equipment_slot, {"controller": controller, "target": target, "source": source}):
		return 0

	# 先检查原目标的打击权限，再由实际承受者处理闪避和防御。范围内的逐个打击不触发护卫。
	var original_target := target
	if not options.get("area_strike", false):
		target = GuardStatus.receiver(controller, attacker, target)
	var profile_context := options.duplicate()
	profile_context["controller"] = controller
	profile_context["source"] = source
	profile_context["original_target"] = original_target
	profile_context["target"] = target
	profile_context["label"] = label
	profile_context["equipment_slot"] = equipment_slot
	profile_context["strike"] = true
	profile_context.merge(_strike_identity(attacker, equipment_slot))
	var judgment := BattleReportRules.claim_judgment(controller, attacker)
	damage_modifier += (judgment + BattleReportRules.claim_judgment(controller, attacker, true)) * 3
	attacker.reserve_weapon_strike(profile_context, component.range_type)
	var profile := attacker.build_strike_profile_object(equipment_slot, profile_context)
	profile_context = attacker.notify_before_strike(profile_context)
	var spirit_whisper_bonus := int(profile_context.get("druid_spirit_whisper_next_strike_bonus", 0))
	var druid_element := int(profile_context.get("druid_element", profile_context.get("surface_element", BattleSurfaceState.Element.NONE)))
	if druid_element == BattleSurfaceState.Element.NONE and attacker.druid_transformed:
		var foot_elements := controller.surface_state.get_readable_elements(attacker.cell)
		if not foot_elements.is_empty():
			druid_element = int(foot_elements[0])
	profile_context["druid_element"] = druid_element
	profile_context["druid_extra_earth"] = bool(profile_context.get("druid_extra_earth", false)) or controller.druid_element_rules.has_extra_earth(attacker)
	var resolved_multiplier := damage_multiplier
	var specified := float(options.get("ranger_attack_multiplier", 1.0))
	if bool(options.get("equipment_automatic", false)):
		attacker.leave_stealth()
		resolved_multiplier *= specified
	elif bool(options.get("skip_ranger_ambush", false)):
		resolved_multiplier *= specified
	else:
		var bonus := controller.consume_ranger_stealth_for_attack(attacker,
			maxf(specified, float(options.get("ranger_ambush_override", 0.0))), profile_context)
		resolved_multiplier *= maxf(bonus, specified)
	resolved_multiplier *= float(profile_context.get("strike_damage_multiplier", 1.0))
	var primary_weapon_damage := int(options.get("primary_base_damage_override", profile.primary_base_damage))
	var primary_base_damage := maxi(0, primary_weapon_damage + profile.primary_damage_bonus + damage_modifier + spirit_whisper_bonus)
	var primary_damage := _apply_damage_multiplier(primary_base_damage, resolved_multiplier)
	var damage_metadata := {
		"strike_equipment": profile_context.strike_equipment,
		"strike_id": profile_context.strike_id,
		"attack_action_id": profile_context.attack_action_id,
		"strike": true,
		"range_type": profile.primary_range_type,
		"equipment_slot": profile.primary_slot,
		"strike_motion": BattleStrikeFeedback.resolve_motion(source, profile.primary_equipment, profile.primary_range_type),
		"source_card": source,
		"ignore_ranged_surface_reduction": bool(options.get("ignore_ranged_surface_reduction", false)),
		"ignore_armor": bool(profile_context.get("ignore_armor", false)),
		"surface_element": int(profile_context.get("surface_element", BattleSurfaceState.Element.NONE)),
	}
	var actual_damage := controller.apply_damage(attacker, target, primary_damage, label, damage_metadata)
	var hit_results: Array[StrikeHitResult] = [
		StrikeHitResult.create(profile.primary_slot, profile.primary_equipment, primary_damage, actual_damage)
	]

	if profile.add_offhand and target.can_receive_pending_effects():
		var offhand_base_damage := maxi(0, profile.offhand_base_damage + profile.offhand_damage_bonus + damage_modifier + spirit_whisper_bonus)
		var offhand_damage := _apply_damage_multiplier(offhand_base_damage, resolved_multiplier)
		var offhand_actual := controller.apply_damage(attacker, target, offhand_damage, "%s（副手）" % label, {
			"strike_id": profile_context.strike_id,
			"attack_action_id": profile_context.attack_action_id,
			"strike": true,
			"range_type": profile.primary_range_type,
			"equipment_slot": "off",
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
		"strike_options": options,
	}
	trigger_context.merge(profile_context)
	controller.resolution_runner.begin_trigger_event(&"after_strike")
	attacker.notify_after_strike(trigger_context)
	controller.resolution_runner.invoke_trigger(Callable(controller.druid_element_rules, "resolve_after_strike"), [attacker, target, trigger_context])
	controller.resolution_runner.invoke_trigger(Callable(controller.druid_battle_rules, "notify_strike_finished"), [attacker, target, trigger_context])
	controller.enqueue_trigger(Callable(controller, "_emit_basic_attack_trigger"), [trigger_context], 0, "普通攻击触发", trigger_context)
	controller.resolution_runner.end_trigger_event()
	BattleReportRules.finish_judgment(controller, attacker, target, profile_context.strike_id, judgment)
	return actual_damage


func perform_object_strike_with_modifier(
	attacker: BattleUnitState,
	target: BattleObjectState,
	source = null,
	damage_modifier: int = 0,
	label: String = "打击",
	equipment_slot: String = ""
) -> int:
	if controller == null or attacker == null or target == null \
			or not attacker.is_alive() or not target.can_be_damaged():
		return 0
	var component := AttackComponentRules.resolve(attacker, source as CardData, {"controller": controller, "user": attacker, "equipment_slot": equipment_slot})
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
	if not attacker.can_use_attack_mode(equipment_slot, profile_context):
		return 0
	profile_context.merge(_strike_identity(attacker, equipment_slot))
	attacker.reserve_weapon_strike(profile_context, component.range_type)
	var profile := attacker.build_strike_profile_object(equipment_slot, profile_context)
	profile_context = attacker.notify_before_strike(profile_context)
	var spirit_whisper_bonus := int(profile_context.get("druid_spirit_whisper_next_strike_bonus", 0))
	var druid_element := int(profile_context.get("druid_element", profile_context.get("surface_element", BattleSurfaceState.Element.NONE)))
	if druid_element == BattleSurfaceState.Element.NONE and attacker.druid_transformed:
		var foot_elements := controller.surface_state.get_readable_elements(attacker.cell)
		if not foot_elements.is_empty():
			druid_element = int(foot_elements[0])
	profile_context["druid_element"] = druid_element
	profile_context["druid_extra_earth"] = bool(profile_context.get("druid_extra_earth", false)) or controller.druid_element_rules.has_extra_earth(attacker)
	var damage_multiplier := 1.0 if profile_context.goddess_followup else controller.consume_ranger_stealth_for_attack(
		attacker,
		0.0,
		profile_context
	)
	var primary_damage := maxi(
		0,
		profile.primary_base_damage + profile.primary_damage_bonus + damage_modifier + spirit_whisper_bonus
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
			profile.offhand_base_damage + profile.offhand_damage_bonus + damage_modifier + spirit_whisper_bonus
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
	controller.resolution_runner.begin_trigger_event(&"after_strike")
	attacker.notify_after_strike(trigger_context)
	controller.resolution_runner.invoke_trigger(Callable(controller.druid_element_rules, "resolve_after_strike"), [attacker, null, trigger_context])
	controller.enqueue_trigger(
		Callable(controller, "_emit_basic_attack_trigger"),
		[trigger_context],
		0,
		"普通攻击触发",
		trigger_context
	)
	controller.resolution_runner.end_trigger_event()
	return actual_damage


func _apply_damage_multiplier(amount: int, multiplier: float) -> int:
	if amount <= 0:
		return 0

	return maxi(0, ceili(float(amount) * multiplier))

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
