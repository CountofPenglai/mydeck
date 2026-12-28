extends RefCounted
class_name BattleTurnPhaseService

## 回合阶段编排。开始触发与抽牌是两个独立行动，所有职业共享完成／死亡屏障。
## 开战触发共享一次收集，死亡检查完成后再抽起始手牌。召唤物不重复领牌。
static func collect_opening(c: BattleController) -> void:
	var starters := c.units.duplicate()
	c.resolution_runner.begin_trigger_event(&"battle_start")
	for unit in c.units:
		initialize_current_weapon(c, unit)
		BattleTalentRules.collect(unit, ["revelation", "protection", "muster", "war_god", "initiative", "trap_master", "moon_favor", "world_tree"])
		unit.notify_equipment_battle_started({"controller": c, "phase": "battle_start"})
		unit.notify_curse_battle_started({"controller": c, "phase": "battle_start"})
	EnemyRuleDispatcher.on_battle_started(c)
	c.resolution_runner.end_trigger_event()
	c.push_action_frame(BattleActionFrame.create(
		Callable(BattleTurnPhaseService, "draw_opening"), [c, starters], 0, "起始抽牌"
	).after_settlement())


static func draw_opening(c: BattleController, starters: Array) -> void:
	if c.phase != BattleController.Phase.BATTLE:
		return
	for unit: BattleUnitState in starters:
		if unit == null or not c.units.has(unit) or not unit.is_alive():
			continue
		unit.draw_opening_hand(c.config, c.rng)
		if not unit.initialize_mage_opening_hand().is_empty():
			c._emit_log("%s 根据起手牌获得了四系法术力。" % unit.get_display_name())
	c.push_action_frame(BattleActionFrame.create(
		Callable(c, "_finish_battle_start_action"), [], 0, "起始抽牌结算后指定意图"
	).after_settlement())


static func begin_turn(controller: BattleController, unit: BattleUnitState) -> bool:
	return controller.push_action_frame(BattleActionFrame.create(
		Callable(BattleTurnPhaseService, "resolve_start"), [controller, unit], 0,
		"回合开始", {"unit": unit, "phase": "turn_start"},
		Callable(BattleTurnPhaseService, "_after_start"), [controller, unit]).after_settlement())

static func resolve_start(controller: BattleController, unit: BattleUnitState) -> void:
	if controller.phase != BattleController.Phase.BATTLE or unit == null or not unit.is_alive():
		return
	# 仅真实回合开始时发放新序号，插入的行动结束后继续使用原行动者的序号。
	controller.started_turn_count += 1
	controller.active_turn_serial = controller.started_turn_count
	unit.start_turn(controller.config)
	controller.druid_battle_rules.expire_source_statuses(unit)
	# 产法是法力区收益的规则前置阶段，其派生完成后才收集同一时点的收益。
	controller.enqueue_effect(Callable(DruidTurnRules, "resolve_turn_start"), [unit, {"controller": controller, "phase": "turn_start"}], 0, "回合开始产法", null, 0.0)
	controller.enqueue_effect(Callable(BattleTurnPhaseService, "_collect_start"), [controller, unit], 0, "回合开始触发", null, 0.0)

static func _collect_start(controller: BattleController, unit: BattleUnitState) -> void:
	controller.resolution_runner.begin_trigger_event(&"turn_start")
	if unit.turn_serial == 1:
		BattleTalentRules.collect(unit, ["bloodlust", "inspiration"])
	unit.notify_zone_turn_start({"controller": controller, "phase": "turn_start"})
	EnemyRuleDispatcher.on_turn_started(controller, unit)
	for observer in controller.units:
		if observer != null:
			observer.remove_expired_statuses()
			observer.notify_observed_unit_turn_start(unit, {"controller": controller, "phase": "turn_start"})
	controller._queue_unit_status_effects("on_turn_start", unit)
	controller._queue_global_effects("on_turn_start", unit)
	unit.notify_equipment_turn_start({"controller": controller, "phase": "turn_start"})
	controller.enqueue_trigger(Callable(unit, "resolve_distortion_turn_start"), [], BattleEffectPriority.PENALTY, "畸变回合开始", {"unit": unit, "phase": "distortion_turn_start"})
	controller.enqueue_trigger(Callable(controller, "_apply_surface_turn_start"), [unit], BattleEffectPriority.SURFACE, "回合开始地表")
	controller.resolution_runner.end_trigger_event()

static func _after_start(controller: BattleController, unit: BattleUnitState) -> void:
	if controller.phase != BattleController.Phase.BATTLE or unit == null or controller.current_unit != unit or not unit.is_alive():
		controller._finish_turn_start_action(unit)
		return
	if controller.unbound_skip_enemy_pending and unit.faction == BattleUnitState.Faction.ENEMY:
		controller._finish_turn_start_action(unit)
		return
	controller.turn_flow_state = BattleController.TurnFlowState.DRAW_PENDING
	controller.push_action_frame(BattleActionFrame.create(
		Callable(BattleTurnPhaseService, "resolve_draw"), [controller, unit], 0,
		"抽牌阶段", {"unit": unit, "phase": "draw_phase"},
		Callable(controller, "_finish_turn_start_action"), [unit]).after_settlement())

static func resolve_draw(controller: BattleController, unit: BattleUnitState) -> void:
	if unit.uses_enemy_moves() or not unit.is_alive() or controller.current_unit != unit:
		return
	controller.enqueue_effect(Callable(unit, "notify_draw_phase_before"), [{"controller": controller, "phase": "draw_phase_before", "draw_source": "draw_phase"}], 0, "抽牌前", null, 0.0)
	controller.enqueue_effect(Callable(controller, "_resolve_draw_phase"), [unit], 0, "阶段抽牌", null, 0.0)
	controller.enqueue_effect(Callable(controller, "_resolve_warlock_corruption"), [unit], 0, "腐化", null, 0.0)
	controller.enqueue_effect(Callable(controller, "_resolve_distortion_post_draw"), [unit], 0, "畸变衰退", null, 0.0)

static func initialize_current_weapon(controller: BattleController, unit: BattleUnitState) -> void:
	if controller.phase != BattleController.Phase.BATTLE or unit == null or unit.character_state == null or unit.has_used_battle_action("opening_weapon_entry"):
		return
	var weapon := unit.character_state.weapon_equipment
	if weapon == null:
		return
	unit.mark_battle_action_used("opening_weapon_entry")
	unit.notify_equipment_switched_in(weapon, unit.get_active_weapon_face_index(), {"controller": controller, "phase": "battle_start", "initial_entry": true})


static func collect_end(c: BattleController, unit: BattleUnitState) -> void:
	c.resolution_runner.begin_trigger_event(&"turn_end")
	c.enqueue_trigger(BattleController.BattleSurfaceService.end_turn, [c, unit], BattleEffectPriority.SURFACE, "回合结束地表")
	c._queue_unit_status_effects("on_turn_end", unit)
	c._queue_global_effects("on_turn_end", unit)
	BattleTalentRules.collect(unit, ["holy_flame"])
	unit.notify_zone_turn_end({"controller": c, "unit": unit, "phase": "turn_end"})
	unit.notify_equipment_turn_end({"controller": c, "phase": "turn_end"})
	c.enqueue_trigger(Callable(c, "_resolve_stealth_and_combo_end"), [unit], BattleEffectPriority.BENEFIT, "潜行与连击到期")
	EnemyRuleDispatcher.on_turn_ended(c, unit)
	c.enqueue_trigger(Callable(unit, "exile_expiring_temporary_cards"), [c], BattleEffectPriority.PENALTY, "临时牌到期", {"controller": c, "unit": unit, "phase": "turn_end"})
	c.resolution_runner.end_trigger_event()
