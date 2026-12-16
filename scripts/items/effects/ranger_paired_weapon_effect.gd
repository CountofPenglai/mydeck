extends EquipmentEffect
class_name RangerPairedWeaponEffect

const BattleHexGrid = preload("res://scripts/battle/battle_hex_grid.gd")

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
const WIND_DIRECTION := "wind_direction"
const WIND_SET_TURN := "wind_set_turn"
const WIND_PERMISSION := "wind_permission"
const WIND_PIN_AVAILABLE := "wind_pin_available"
const WIND_PIN_PREPARED := "wind_pin_prepared"
const WIND_PIN_LOCKED := "wind_pin_locked"

const DIRECTION_LABELS := ["东", "东北", "西北", "西", "西南", "东南"]


func get_damage_bonus(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> int:
	if not (context.get("equipment") is EquipmentData):
		return 0
	var slot := _context_slot(context)
	if weapon_kind == WeaponKind.BELOVED and slot == "weapon" and runtime.get_flag(REMOTE_BROKEN):
		return 3
	if weapon_kind == WeaponKind.WIND and slot == "paired":
		return 1 if _is_downwind(owner, runtime, context.get("target") as BattleUnitState) else -1
	return 0


func modify_attack_range(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, current_range: int, context: Dictionary = {}) -> int:
	if weapon_kind != WeaponKind.WIND or str(context.get("equipment_slot", "")) != "paired":
		return current_range
	var target := context.get("target") as BattleUnitState
	var target_cell: Vector2i = target.cell if target != null else context.get("target_cell", BattleHexGrid.INVALID_CELL) as Vector2i
	if target_cell == BattleHexGrid.INVALID_CELL:
		return current_range
	return maxi(1, current_range + (1 if _is_downwind_cell(owner, runtime, target_cell) else -1))


func get_next_move_distance_bonus(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> int:
	if weapon_kind == WeaponKind.WOLF and runtime.get_flag(NEXT_MOVE_BONUS) and _is_current_turn(_owner, runtime):
		return 1
	if weapon_kind == WeaponKind.WIND and runtime.get_flag(NEXT_MOVE_BONUS) and _is_current_turn(_owner, runtime):
		return 2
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
			var direction := runtime.get_counter(WIND_DIRECTION, -1)
			if not _is_current_turn(owner, runtime):
				direction = -1
			return "风向 %s / 风钉%s" % [DIRECTION_LABELS[direction] if direction >= 0 else "未定", "已预备" if runtime.get_flag(WIND_PIN_PREPARED) else "可用" if runtime.get_flag(WIND_PIN_AVAILABLE, true) else "已用"]
		_:
			return ""


func on_battle_started(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	if weapon_kind == WeaponKind.BELOVED:
		runtime.set_data(AMMO, [{"final": false}, {"final": false}, {"final": true}])
	elif weapon_kind == WeaponKind.WIND:
		runtime.set_flag(WIND_PIN_AVAILABLE, true)
	var controller := context.get("controller") as BattleController
	if controller != null:
		controller.state_changed.emit()


func on_turn_start(owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> void:
	if weapon_kind == WeaponKind.WIND and runtime.get_counter(WIND_SET_TURN, -1) < owner.turn_serial:
		runtime.set_counter(WIND_DIRECTION, -1)


func on_turn_end(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, _context: Dictionary = {}) -> void:
	if weapon_kind in [WeaponKind.WOLF, WeaponKind.WIND]:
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
			if bool(entry.get("final", false)) and context.get("target") is BattleUnitState:
				var target := context.get("target") as BattleUnitState
				if target.get_current_health() * 2 < target.get_max_health():
					context["strike_damage_multiplier"] = 1.5
	elif weapon_kind == WeaponKind.WIND:
		var target := context.get("target") as BattleUnitState
		var downwind := _is_downwind(owner, runtime, target)
		if downwind and runtime.get_flag(WIND_PIN_PREPARED):
			runtime.set_flag(WIND_PIN_PREPARED, false)
			runtime.set_flag(WIND_PIN_LOCKED, true)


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
				runtime.set_flag(NEXT_MOVE_BONUS, true)
				runtime.set_counter(TRANSIENT_TURN, owner.turn_serial)
			elif runtime.get_flag(WIND_PIN_LOCKED):
				runtime.set_flag(WIND_PIN_LOCKED, false)
				if target != null and target.is_alive():
					var rooted := RangerRootedStatus.new()
					rooted.expires_on_turn_serial = target.turn_serial + 1
					target.remove_status(rooted.status_id)
					target.add_status(rooted)


func on_movement_completed(_owner: BattleUnitState, _root: EquipmentData, _component: EquipmentData, runtime: EquipmentRuntimeState, context: Dictionary = {}) -> void:
	if bool(context.get("forced", false)):
		return
	if weapon_kind == WeaponKind.WOLF:
		runtime.set_flag(NEXT_MOVE_BONUS, false)
		_owner.pending_wolf_action_bonus += 1
		runtime.set_counter(TRANSIENT_TURN, _owner.turn_serial)
	elif weapon_kind == WeaponKind.WIND:
		runtime.set_flag(NEXT_MOVE_BONUS, false)
		runtime.set_counter(WIND_DIRECTION, -1)
		runtime.set_flag(WIND_PERMISSION, true)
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
	if owner.cell_distance_to(source) > controller.get_effective_attack_range_against(owner, source, "paired"):
		return
	controller.enqueue_effect(
		Callable(controller, "perform_strike_with_options"),
		[owner, source, owner.character_state.weapon_equipment, 0, 1.0, "树海猎手反击", "paired", {"equipment_automatic": true, "skip_ranger_ambush": true}],
		effect_priority,
		"树海猎手反击",
		context
	)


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
		controller.heal_unit(owner, owner, 4, "圣树枝弓")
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
		if runtime.get_flag(WIND_PERMISSION) and _is_current_turn(owner, runtime):
			for index in range(BattleHexGrid.AXIAL_DIRECTIONS.size()):
				actions.append({"action_id": "wind_%d" % index, "label": "定风：%s" % DIRECTION_LABELS[index], "enabled": true})
		if runtime.get_flag(WIND_PIN_AVAILABLE, true) and not runtime.get_flag(WIND_PIN_PREPARED):
			actions.append({"action_id": "wind_pin", "label": "预备风钉弹", "enabled": true})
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
	if action_id.begins_with("wind_") and action_id != "wind_pin":
		if not runtime.get_flag(WIND_PERMISSION):
			return false
		var direction := int(action_id.trim_prefix("wind_"))
		if direction < 0 or direction >= BattleHexGrid.AXIAL_DIRECTIONS.size():
			return false
		runtime.set_flag(WIND_PERMISSION, false)
		runtime.set_counter(WIND_DIRECTION, direction)
		runtime.set_counter(WIND_SET_TURN, owner.turn_serial)
		return true
	if action_id == "wind_pin" and runtime.get_flag(WIND_PIN_AVAILABLE, true) and not runtime.get_flag(WIND_PIN_PREPARED):
		runtime.set_flag(WIND_PIN_AVAILABLE, false)
		runtime.set_flag(WIND_PIN_PREPARED, true)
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


func _is_downwind(owner: BattleUnitState, runtime: EquipmentRuntimeState, target: BattleUnitState) -> bool:
	if owner == null or target == null:
		return false
	return _is_downwind_cell(owner, runtime, target.cell)


func _is_downwind_cell(owner: BattleUnitState, runtime: EquipmentRuntimeState, target_cell: Vector2i) -> bool:
	if owner == null or target_cell == BattleHexGrid.INVALID_CELL:
		return false
	if runtime.get_counter(WIND_SET_TURN, -1) != owner.turn_serial:
		return false
	var direction := runtime.get_counter(WIND_DIRECTION, -1)
	return direction >= 0 and BattleHexGrid.direction_index(owner.cell, target_cell) == direction


func _is_current_turn(owner: BattleUnitState, runtime: EquipmentRuntimeState) -> bool:
	return owner != null and runtime.get_counter(TRANSIENT_TURN, -1) == owner.turn_serial
