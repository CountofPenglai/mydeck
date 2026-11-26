extends RefCounted
class_name EquipmentActionService

## 武器主动的只读可用性、目标选择与提交事务。取消选择不支付也不取得终势资格。
static func action_for(c: BattleController, u: BattleUnitState, effect: EquipmentEffect, id: String) -> Dictionary:
	if u == null or effect == null:
		return {}
	for action in u.get_equipment_actions({"controller": c, "unit": u, "phase": "deployment" if c.phase == BattleController.Phase.DEPLOYMENT else "battle"}):
		if action.effect == effect and str(action.get("action_id", "default")) == id:
			return action
	return {}

static func can_begin(c: BattleController, u: BattleUnitState, effect: EquipmentEffect, id: String = "default") -> bool:
	if u == null or c.is_resolving_actions() or c.resolution_state_notification_active:
		return false
	if c.phase == BattleController.Phase.DEPLOYMENT:
		if not c.player_units.has(u):
			return false
	elif not c._can_submit_turn_action(u, "武器启动", false):
		return false
	var action := action_for(c, u, effect, id)
	if not _available(u, action):
		return false
	if u.get_class_resource_value(str(action.get("resource_name", ""))) < maxi(0, int(action.get("resource_cost", 0))):
		return false
	return not bool(action.get("requires_target", false)) or not targets(c, u, id).is_empty()

static func begin(c: BattleController, u: BattleUnitState, effect: EquipmentEffect, id: String = "default") -> bool:
	if not can_begin(c, u, effect, id):
		return false
	if c.phase == BattleController.Phase.DEPLOYMENT:
		resolve(c, u, effect, id)
		return true
	return c.push_action_frame(BattleActionFrame.create(Callable(EquipmentActionService, "resolve"), [c, u, effect, id], 0, "武器启动", {"unit": u}))

static func resolve(c: BattleController, u: BattleUnitState, effect: EquipmentEffect, id: String = "default") -> void:
	var action := action_for(c, u, effect, id)
	if not _available(u, action):
		return
	if bool(action.get("requires_target", false)):
		# 复用目标选择器的展示来源，只用于标题，不作为游戏牌加入任何区域。
		var source := CardData.new()
		source.card_name = str(action.label)
		c.resolution_runner.request_unit_target_choice(u, source, "选择武器打击目标（取消不消耗）", Callable(EquipmentActionService, "_target_chosen").bind(c, u, effect, id), targets(c, u, id))
	else:
		_commit(c, u, effect, id, null)

static func _available(u: BattleUnitState, action: Dictionary) -> bool:
	return u != null and u.is_alive() and not action.is_empty() and bool(action.get("enabled", false)) and u.current_ap >= maxi(0, int(action.get("ap_cost", 0))) and (not bool(action.get("finisher", false)) or WarriorStanceService.has_stance(u))

static func _target_chosen(target: Variant, c: BattleController, u: BattleUnitState, effect: EquipmentEffect, id: String) -> void:
	if target != null:
		_commit(c, u, effect, id, target)

static func _commit(c: BattleController, u: BattleUnitState, effect: EquipmentEffect, id: String, target: Variant) -> void:
	var action := action_for(c, u, effect, id)
	if not _available(u, action) or (c.phase == BattleController.Phase.BATTLE and not c._is_turn_action_execution_valid(u)):
		return
	if bool(action.get("requires_target", false)) and not targets(c, u, id).has(target):
		return
	var context := {"controller": c, "unit": u, "target": target, "action_id": c.get_current_action_id(), "equipment_action_id": id, "phase": "deployment" if c.phase == BattleController.Phase.DEPLOYMENT else "battle"}
	var payment := EquipmentActionPayment.new()
	var cost := maxi(0, int(action.get("ap_cost", 0)))
	if not payment.reserve(u, cost, str(action.get("resource_name", "")), int(action.get("resource_cost", 0))):
		return
	# 合法性已重验；终势在原动作发生前锁定，保证这次打击仍享有架势。
	if bool(action.get("finisher", false)):
		context["finisher_scope"] = WarriorStanceService.begin_finisher(c, u, context)
	if not effect.activate(u, action.root, action.component, action.runtime, context):
		payment.rollback()
		if bool(action.get("finisher", false)):
			push_error("终势装备主动在通过合法性重验后失败：" + str(action.label))
		return
	payment.commit()
	c._record_action_ap_spent(u, cost)
	if c.phase == BattleController.Phase.BATTLE:
		c._close_ranger_combo_window(u)
	c._emit_log("%s 使用 %s。" % [u.get_display_name(), action.label])
	c.state_changed.emit()

static func targets(c: BattleController, u: BattleUnitState, id: String = "default") -> Array:
	var result: Array = []
	for target in c.get_hostile_target_candidates(u):
		if id == "marrow_pull":
			if target is BattleUnitState and u.cell_distance_to(target) <= c.get_effective_attack_range_against(u, target, "paired"):
				result.append(target)
		elif c.can_basic_attack_target(u, target):
			result.append(target)
	for target in c.battle_objects:
		if id != "marrow_pull" and not result.has(target) and c.can_basic_attack_target(u, target):
			result.append(target)
	return result
