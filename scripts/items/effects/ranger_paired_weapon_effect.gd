extends EquipmentEffect
class_name RangerPairedWeaponEffect

enum WeaponKind {
	WOLF,
	MARROW,
	BLOOD,
	SEA_DRAGON,
	LEAF_SHADOW,
	SACRED_TREE,
	BELOVED,
	WIND,
}

@export var weapon_kind: WeaponKind = WeaponKind.WOLF

const NEXT_MOVE_BONUS := "next_move_bonus"
const NEXT_MELEE_BONUS := "next_melee_bonus"
const TRANSIENT_TURN := "transient_turn"
const MARKS := "ranger_marks"
const HEAVY_COOLDOWN_UNTIL := "heavy_cooldown_until"
const HEAVY_RELOAD_TURN := "heavy_reload_turn"
const AMMO := "preloaded_ammo"
const AMMO_COPY_COUNT := "ammo_copy_count"
const REMOTE_BROKEN := "remote_broken"
const WIND_CALL_TURN := "wind_call_turn"


func get_damage_bonus(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> int:
	if not (context.get("equipment") is EquipmentData):
		return 0
	var slot := _context_slot(context)
	if weapon_kind == WeaponKind.BELOVED and slot == "weapon" and runtime.get_flag(REMOTE_BROKEN):
		return 3
	return 0


func get_next_move_distance_bonus(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> int:
	if weapon_kind == WeaponKind.WOLF and runtime.get_flag(NEXT_MOVE_BONUS) and _is_current_turn(_owner, runtime):
		return 1
	return 0


func modify_ranger_ambush_multiplier(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, current_multiplier: float, context: Dictionary = {}) -> float:
	if weapon_kind == WeaponKind.LEAF_SHADOW and str(context.get("equipment_slot", "")) != "paired":
		return maxf(current_multiplier, 2.0)
	return current_multiplier


func can_use_attack_mode(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, equipment_slot: String, _context: Dictionary = {}) -> bool:
	if equipment_slot != "paired" or owner.ranger_state.followup_slot == equipment_slot:
		return true
	if weapon_kind == WeaponKind.SEA_DRAGON:
		return owner.turn_serial > runtime.get_counter(HEAVY_COOLDOWN_UNTIL, -1)
	if weapon_kind == WeaponKind.BELOVED:
		return not runtime.get_flag(REMOTE_BROKEN) and not _ammo(runtime).is_empty()
	return true


func is_battle_setup_ready(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> bool:
	return true


func receives_inactive_runtime_event(event_name: String) -> bool:
	return weapon_kind == WeaponKind.SEA_DRAGON and event_name == "on_ranger_stealth_entered"


func get_runtime_summary(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> String:
	match weapon_kind:
		WeaponKind.BLOOD:
			var total := 0
			for value in _marks(runtime).values():
				total += int(value)
			return "游侠印记 %d" % total
		WeaponKind.SEA_DRAGON:
			return "重弩%s" % ("冷却中" if owner.turn_serial <= runtime.get_counter(HEAVY_COOLDOWN_UNTIL, -1) else "就绪")
		WeaponKind.BELOVED:
			return "弹仓 %d / 已补弹 %d/2%s" % [_ammo(runtime).size(), runtime.get_counter(AMMO_COPY_COUNT), " / 远程报废" if runtime.get_flag(REMOTE_BROKEN) else ""]
		WeaponKind.WIND:
			return "御风已用" if runtime.get_counter(WIND_CALL_TURN, -1) == owner.turn_serial else "御风就绪"
		_:
			return ""


func on_battle_started(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	if weapon_kind == WeaponKind.BELOVED:
		runtime.set_data(AMMO, [{"final": false}, {"final": false}, {"final": true}])
	var controller := context.get("controller") as BattleController
	if controller != null:
		controller.state_changed.emit()


func on_turn_end(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> void:
	if weapon_kind == WeaponKind.WOLF:
		_owner.pending_wolf_action_bonus = 0
		runtime.set_flag(NEXT_MOVE_BONUS, false)
		runtime.set_flag(NEXT_MELEE_BONUS, false)


## 正式打击提交时锁定参数／弹药；这些数据必须先于伤害计算，预览不得调用。
func reserve_strike(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	if weapon_kind == WeaponKind.MARROW and _context_slot(context) == "weapon":
		runtime.set_flag("marrow_bonus_pending", false)
	if _context_slot(context) != "paired":
		return
	if weapon_kind == WeaponKind.BELOVED:
		if context.get("goddess_followup", false):
			return
		var ammo := _ammo(runtime)
		if not ammo.is_empty():
			var entry: Dictionary = ammo.pop_front()
			runtime.set_data(AMMO, ammo)
			context["beloved_final"] = bool(entry.get("final", false))


## 压轴弹只消耗一次，半血判定按目标独立进行。预览只查看弹仓，不取弹。
func modify_strike_profile(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, profile: StrikeProfile, context: Dictionary = {}) -> void:
	if weapon_kind != WeaponKind.BELOVED or profile.primary_slot != "paired" or context.get("goddess_followup", false):
		return
	var target := context.get("target") as BattleUnitState
	if target == null or target.get_current_health() * 2 >= target.get_max_health():
		return
	var final: bool = context.get("beloved_final", false)
	if context.has("preview_strike_index"):
		var ammo := _ammo(runtime)
		final = not ammo.is_empty() and ammo.front().get("final", false)
	if final:
		profile.target_multiplier = 1.5


func on_after_strike(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	var profile := context.get("strike_profile_object") as StrikeProfile
	var target := context.get("target") as BattleUnitState
	if profile == null:
		return
	var melee := profile.primary_range_type == EquipmentData.WeaponRangeType.MELEE
	var actual_damage := int(context.get("actual_damage", 0))
	match weapon_kind:
		WeaponKind.WOLF:
			if not melee:
				runtime.set_flag(NEXT_MOVE_BONUS, true)
				runtime.set_counter(TRANSIENT_TURN, owner.turn_serial)
		WeaponKind.BLOOD:
			if actual_damage > 0 and target != null:
				_add_mark(runtime, target.unit_id, 1, not melee)
		WeaponKind.SEA_DRAGON:
			if not melee:
				if not context.get("goddess_followup", false):
					runtime.set_counter(HEAVY_COOLDOWN_UNTIL, owner.turn_serial + 1)
			elif owner.ranger_state.ranged_struck_this_turn and owner.turn_serial <= runtime.get_counter(HEAVY_COOLDOWN_UNTIL, -1) and runtime.get_counter(HEAVY_RELOAD_TURN, -1) != owner.turn_serial:
				runtime.set_counter(HEAVY_RELOAD_TURN, owner.turn_serial)
				var controller := context.get("controller") as BattleController
				if controller != null:
					controller.enter_ranger_stealth(owner, "潜鳞重装")
		WeaponKind.BELOVED:
			if melee and actual_damage > 0 and runtime.get_counter("ammo_copy_action", -1) != int(context.get("attack_action_id", -1)):
				_copy_front_ammo(runtime)
				runtime.set_counter("ammo_copy_action", int(context.get("attack_action_id", -1)))
			elif not melee and bool(context.get("beloved_final", false)):
				runtime.set_flag(REMOTE_BROKEN, true)
				var controller := context.get("controller") as BattleController
				if controller != null:
					controller.enter_ranger_stealth(owner, "弹尽变形")
		WeaponKind.WIND:
			if melee:
				owner.bonus_movement += 2


## 同一行动可命中多人或多段。收齐命中名单，在派生效果结束后只选一个存活目标。
func on_ranged_hit(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, context: Dictionary) -> void:
	if weapon_kind != WeaponKind.WIND:
		return
	var c: BattleController = context.controller
	var root: BattleActionRootState = context.action_root
	var t: BattleUnitState = context.target
	if root == null:
		c.resolution_runner.enqueue_after_current_effect_queue(_fire_arrow, [c, owner, [t]], "风矢")
		return
	var key := "wind_%d_%d" % [owner.unit_id, context.attack_action_id]
	if not root.wind_targets.has(key):
		var targets := []
		root.wind_targets[key] = targets
		root.collect_completion(key, _fire_arrow.bind(c, owner, targets))
	if not root.wind_targets[key].has(t):
		root.wind_targets[key].append(t)


func _fire_arrow(c: BattleController, owner: BattleUnitState, targets: Array) -> void:
	var chosen: BattleUnitState
	for t: BattleUnitState in targets:
		if not t.is_alive():
			continue
		if chosen == null or t.get_current_health() < chosen.get_current_health() or (
				t.get_current_health() == chosen.get_current_health() and t.unit_id < chosen.unit_id):
			chosen = t
	if chosen == null or not owner.is_alive():
		return
	var data := AttackComponentRules.thrown_attack_metadata({"wind_arrow": true,
		"resolved_damage_type": CardEnums.DamageType.AGILITY, "controller": c, "target": chosen})
	c.apply_damage(owner, chosen, 2 + owner.get_damage_bonus(data), "风矢", data)


func on_movement_completed(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	if bool(context.get("forced", false)):
		return
	if weapon_kind == WeaponKind.WOLF:
		runtime.set_flag(NEXT_MOVE_BONUS, false)
		_owner.pending_wolf_action_bonus += 1
		runtime.set_counter(TRANSIENT_TURN, _owner.turn_serial)


func on_ranger_stealth_entered(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> void:
	if weapon_kind == WeaponKind.SEA_DRAGON:
		runtime.set_counter(HEAVY_COOLDOWN_UNTIL, -1)


func on_ranger_stealth_cancelled(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	if weapon_kind != WeaponKind.LEAF_SHADOW:
		return
	var controller := context.get("controller") as BattleController
	var source := context.get("source") as BattleUnitState
	if controller == null or source == null or not source.is_alive() or source.faction == owner.faction:
		return
	if context.get("counterattack", false):
		return
	controller.enqueue_effect(BattleReaction.counter,
		[controller, owner, source, "树海猎手反击", "paired", {"equipment_automatic": true, "skip_ranger_ambush": true}],
		effect_priority, "树海猎手反击", context)


func on_environmental_enemy_damaged(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	if weapon_kind != WeaponKind.MARROW or runtime.get_flag("marrow_bonus_pending"):
		return
	runtime.set_flag("marrow_bonus_pending", true)
	owner.add_next_weapon_action_damage_bonus(2, true)


func on_consumable_drunk(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, _runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	if weapon_kind != WeaponKind.SACRED_TREE:
		return
	var controller := context.get("controller") as BattleController
	if controller != null:
		controller.heal_unit(owner, owner, 2, "圣树枝弓")
	var block := BlockStatus.new()
	block.stacks = 1
	owner.add_status(block)


func get_activated_actions(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	var phase_name := str(context.get("phase", ""))
	if weapon_kind == WeaponKind.BLOOD and phase_name == "battle":
		var controller := context.get("controller") as BattleController
		var has_target := false
		if controller != null:
			for unit in controller.units:
				if unit != null and unit.is_alive() and unit.faction != owner.faction and int(_marks(runtime).get(unit.unit_id, 0)) > 0:
					has_target = true
		actions.append({"action_id": "blood_volley", "label": "逐血齐射", "ap_cost": 0, "enabled": has_target and runtime.get_counter("volley_turn", -1) != owner.turn_serial})
	elif weapon_kind == WeaponKind.MARROW and phase_name == "battle":
		actions.append({"action_id": "marrow_pull", "label": "拖肉弩牵引", "ap_cost": 1, "requires_target": true, "enabled": runtime.get_counter("pull_turn", -1) != owner.turn_serial})
	elif weapon_kind == WeaponKind.WIND and phase_name == "battle":
		actions.append({"action_id": "wind_call", "label": "御风", "ap_cost": 0,
			"enabled": runtime.get_counter(WIND_CALL_TURN, -1) != owner.turn_serial})
	return actions


func activate(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> bool:
	var action_id := str(context.get("equipment_action_id", ""))
	if action_id == "blood_volley" and weapon_kind == WeaponKind.BLOOD:
		var controller := context.get("controller") as BattleController
		if controller == null or runtime.get_counter("volley_turn", -1) == owner.turn_serial:
			return false
		runtime.set_counter("volley_turn", owner.turn_serial)
		_resolve_mark_volley(controller, owner, runtime)
		return true
	if action_id == "marrow_pull" and weapon_kind == WeaponKind.MARROW:
		var controller := context.get("controller") as BattleController
		var target := context.get("target") as BattleUnitState
		if controller == null or target == null or not target.is_alive() or owner.cell_distance_to(target) > controller.get_effective_attack_range_against(owner, target, "paired"):
			return false
		runtime.set_counter("pull_turn", owner.turn_serial)
		controller.force_move_toward(target, owner.cell, 2, owner)
		return true
	if action_id == "wind_call" and weapon_kind == WeaponKind.WIND:
		var controller := context.get("controller") as BattleController
		if controller == null or runtime.get_counter(WIND_CALL_TURN, -1) == owner.turn_serial:
			return false
		runtime.set_counter(WIND_CALL_TURN, owner.turn_serial)
		controller.apply_base_surface_element(owner.cell, BattleSurfaceState.Element.AIR, {"source": owner, "source_cell": owner.cell})
		return true
	return false


func _context_slot(context: Dictionary) -> String:
	var slot := str(context.get("equipment_slot", ""))
	var equipment := context.get("equipment") as EquipmentData
	if slot.is_empty() and equipment != null:
		slot = "paired" if equipment.range_type == EquipmentData.WeaponRangeType.RANGED else "weapon"
	if slot.is_empty():
		var profile := context.get("strike_profile_object") as StrikeProfile
		if profile != null:
			slot = profile.primary_slot
	return "paired" if slot == "paired" else "weapon"


func _marks(runtime: EquipmentRuntimeState) -> Dictionary:
	return (runtime.get_data(MARKS, {}) as Dictionary).duplicate()


func _add_mark(runtime: EquipmentRuntimeState, unit_id: int, amount: int, only_if_empty: bool) -> void:
	var marks := _marks(runtime)
	var current := int(marks.get(unit_id, 0))
	if only_if_empty and current > 0:
		return
	marks[unit_id] = mini(3, current + amount)
	runtime.set_data(MARKS, marks)


func _resolve_mark_volley(controller: BattleController, owner: BattleUnitState, runtime: EquipmentRuntimeState) -> void:
	var marks := _marks(runtime)
	var targets: Array[BattleUnitState] = []
	for unit in controller.units:
		if unit != null and unit.is_alive() and unit.faction != owner.faction and int(marks.get(unit.unit_id, 0)) > 0:
			targets.append(unit)
	targets.sort_custom(func(a: BattleUnitState, b: BattleUnitState) -> bool: return a.unit_id < b.unit_id)
	if not targets.is_empty() and owner.is_stealthed():
		owner.leave_stealth()
	for target in targets:
		var combo := owner.ranger_state.combo_points
		var damage := 2 + mini(3, combo / 3)
		var dealt := controller.apply_damage(owner, target, damage, "逐血齐射", {"equipment_automatic": true, "fixed_damage": true, "damage_type": CardEnums.DamageType.AGILITY})
		if combo == 9 and dealt > 0:
			controller.heal_unit(owner, owner, 1, "逐血齐射")
		var remaining := int(marks.get(target.unit_id, 0)) - 1
		if remaining <= 0:
			marks.erase(target.unit_id)
		else:
			marks[target.unit_id] = remaining
	runtime.set_data(MARKS, marks)


func _ammo(runtime: EquipmentRuntimeState) -> Array:
	return (runtime.get_data(AMMO, []) as Array).duplicate(true)


func _copy_front_ammo(runtime: EquipmentRuntimeState) -> void:
	if runtime.get_counter(AMMO_COPY_COUNT) >= 2 or runtime.get_flag(REMOTE_BROKEN):
		return
	var ammo := _ammo(runtime)
	if ammo.is_empty():
		return
	ammo.insert(ammo.size() - 1, {"final": false})
	runtime.set_data(AMMO, ammo)
	runtime.add_counter(AMMO_COPY_COUNT, 1, 2)


func _is_current_turn(owner: BattleUnitState, runtime: EquipmentRuntimeState) -> bool:
	return owner != null and runtime.get_counter(TRANSIENT_TURN, -1) == owner.turn_serial
