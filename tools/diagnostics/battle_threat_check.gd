extends Node

## 只用专项场景。验证公开信息、真实输入和只读性，--capture 另存三档实画。
const Filter = BattleWarningZones.Filter
var failures := 0
var viewport: SubViewport
var battle: BattleScene
var c: BattleController
var view: BattleMapView


func _ready() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.gui_embed_subwindows = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	battle = load("res://scenes/battle_scene.tscn").instantiate() as BattleScene
	var scenario := load("res://resources/battle/sample_battle_scenario.tres").duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.generate_battlefield_features = false
	scenario.enemies.assign([ChapterOneEnemyCatalog.create_enemy(&"phalanx", 7),
		ChapterTwoEnemyCatalog.create_enemy(CathedralBattle.PALADIN, 8), ChapterOneEnemyCatalog.create_enemy(&"drowned_hunter", 9)])
	battle.scenario = scenario
	viewport.add_child(battle)
	await _settle()
	c = battle.controller
	view = battle.map_view
	c.map_data = BattleMapData.new()
	c.map_data.theme_id = &"reef"
	c.battle_objects.clear()
	c.surface_state = BattleSurfaceState.new()
	c.surface_state.setup(c.map_data)
	var player_cells := [Vector2i(4, 4), Vector2i(5, 2), Vector2i(3, 6)]
	var enemy_cells := [Vector2i(7, 4), Vector2i(6, 6), Vector2i(8, 2)]
	for i in 3:
		c.player_units[i].is_deployed = true
		c.player_units[i].set_hex_cell(player_cells[i], c.map_data)
		c.enemy_units[i].set_hex_cell(enemy_cells[i], c.map_data)
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.battle_round = 2
	c._rebuild_turn_order()
	c.current_unit = c.player_units[0]
	c.current_turn_index = c.turn_order.find(c.current_unit)
	c.current_unit.current_ap = 4
	c.current_unit.hand.clear()
	for id in ["battle_slam", "ranger_cross_hunt_step", "defensive_stance", "battle_slam"]:
		c.current_unit.hand.append(load("res://resources/cards/%s.tres" % id).duplicate(true))
	c.current_unit.gain_armor(8)
	_test_direct_damage()
	await _observe()
	await _preview_camera()
	await _aim()
	await _red_zones()
	await _multi_hit_zones()
	await _enemy_hud()
	viewport.queue_free()
	await get_tree().process_frame
	print("BATTLE_THREAT_CHECK: %d failures" % failures)
	get_tree().quit(failures)


func _test_direct_damage() -> void:
	var hunter := c.enemy_units[2]
	var target := c.current_unit
	var before := c.rng.state
	var attack := EnemyIntentDeclaration.new()
	attack.mode = EnemyIntentDeclaration.Mode.CORE
	attack.card_id = CardIds.ENEMY_HUNTER_SPEAR
	var profile := hunter.build_strike_profile_object()
	var raw := profile.primary_base_damage + profile.primary_damage_bonus
	var value := BattleWarningDamage.intent(c, hunter, attack, target)
	_expect(value == Vector2i(raw + 2, 0), "spear modifier missing or target armor deducted")
	attack.card_id = CardIds.ENEMY_HUNTER_NET
	_expect(BattleWarningDamage.intent(c, hunter, attack, target) == Vector2i.ZERO, "utility acquired fake weapon damage")
	attack.mode = EnemyIntentDeclaration.Mode.NORMAL
	_expect(BattleWarningDamage.intent(c, hunter, attack, target) == Vector2i(raw, 0), "undecided attack should use only weapon reference")
	_expect(before == c.rng.state and target.get_armor_stacks() == 8, "intent read changed combat state")


func _observe() -> void:
	var a := c.enemy_units[0]
	var b := c.enemy_units[1]
	var hidden := c.enemy_units[2]
	var named := c.player_units[0]
	var other := c.player_units[1]
	named.threat_level_modifier = 2
	# 显式创建一份点名与一份锁区，不依赖首领的开场连招权重。
	a.enemy_state.intent_plan = EnemyMovePlanner.commit(c, a, preload("res://resources/enemy_moves/phalanx_hammer.tres"), 2)
	b.enemy_state.intent_plan = EnemyMovePlanner.commit(c, b, preload("res://resources/enemy_moves/paladin_verdict.tres"), 2)
	c._lock_enemy_intent(hidden)
	hidden.enter_stealth()
	hidden.enemy_state.regular_plan = b.enemy_state.intent_plan
	var oracle := OracleStatus.new()
	oracle.warning = a.enemy_state.intent_plan.declarations[0]
	oracle.display_name = "不可见追加动作"
	hidden.add_status(oracle)
	var first := BattleThreat.new(c, a)
	_expect(first.locks == [named] and first.first == named, "pointed target missing")
	other.threat_level_modifier = 8
	var before := _snapshot()
	battle._refresh()
	battle.battle_hud_root.battle_message_panel.hide()
	await _settle()
	var second := BattleThreat.new(c, a)
	_expect(second.movement == 0 and second.steps[0].motion == &"", "stationary hammer should not suggest movement")
	_expect(second.locks == [named] and second.first == other, "changed aggro replaced a locked target")
	_expect(second.steps[0].cap == 4 and second.steps[0].category == EnemyIntentCategory.Type.ATTACK, "disclosed action or budget lost")
	var hammer_bonus := CharacterAttributeRules.get_damage_bonus(a.get_strength())
	var center := PhalanxAttackEffect.HAMMER_CENTER_DAMAGE + hammer_bonus
	var side := PhalanxAttackEffect.HAMMER_ARM_DAMAGE + hammer_bonus
	_expect(second.steps[0].damage == Vector2i(center, side) and second.details().contains("次伤 %d" % side), "hammer lost main or side damage")
	var verdict := BattleThreat.new(c, b)
	_expect(verdict.fixed_area and verdict.steps[0].damage == Vector2i(16, 0), "single attack invented a second hit")
	var concealed := BattleThreat.new(c, hidden)
	_expect(concealed.movement < 0, "stealth leaked movement")
	_expect(concealed.hidden and concealed.first != null and concealed.steps.is_empty() and concealed.locks.is_empty() and not concealed.fixed_area, "stealth leaked on badge")
	var info := EnemyInspectionModel.build(hidden, c)
	_expect(info.intent_rows.is_empty() and not info.plain_text.contains(oracle.display_name) and not info.plain_text.contains(b.enemy_state.intent_plan.get_headline()), "stealth leaked on inspection")
	var tip := view._get_tooltip(view.map_to_screen(hidden.position))
	_expect(tip.contains("潜行中") and tip.contains("第一仇恨") and not tip.contains(oracle.warning.card_label), "stealth leaked on hover")
	var pointer := view.map_to_screen(a.position)
	var motion := InputEventMouseMotion.new()
	motion.position = pointer
	motion.global_position = motion.position
	viewport.notify_mouse_entered()
	viewport.push_input(motion, true)
	_expect(view._hover_target == a, "portrait hover not found")
	_expect(view._get_tooltip(pointer).contains(named.get_display_name()) and view._get_tooltip(pointer).contains(other.get_display_name()), "hover lost distinct aggro or lock")
	await _capture("hover")
	motion.position = Vector2(100, 300)
	motion.global_position = motion.position
	viewport.push_input(motion, true)
	await _capture("idle")
	for extent in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		viewport.size = extent
		await _settle()
		_shift(true)
		await _settle()
		var labels := BattleTokenLabels.new(view, view.get_theme_default_font())
		_expect(view.observing and labels.legend.has_area(), "Shift did not show legend")
		var bounds: Array[Rect2] = [labels.legend]
		for entry in labels.labels:
			_expect(view._get_label_safe_rect().encloses(entry.rect), "badge clipped at %s" % extent)
			for prior in bounds:
				_expect(not prior.intersects(entry.rect), "overlapping badges at %s" % extent)
			bounds.append(entry.rect)
		await _capture("observe")
		_shift(false)
		_expect(not view.observing, "Shift release did not close observation")
	_expect(_snapshot() == before, "observation spent resources, changed target or advanced random state")
	viewport.size = Vector2i(1280, 720)
	await _settle()
	var trap := c.spawn_battle_object(BattleObjectDefinition.Kind.ELEMENTAL_TRAP, Vector2i(6, 3))
	trap.threat_level = 20
	battle._refresh()
	var object_focus := BattleThreat.new(c, a)
	_expect(object_focus.first == trap and object_focus.locks == [named], "object cannot attract aggro independently")
	var button := battle.battle_hud_root.turn_order_bar.get_node("Margin/Row/Observe") as Button
	await _settle()
	_hold(button, true)
	_expect(view.observing, "hold control did not show observation")
	var bounds := view.terrain_renderer.object_screen_bounds(trap)
	for entry in BattleTokenLabels.new(view, view.get_theme_default_font()).labels:
		_expect(not entry.rect.intersects(bounds), "label covers a targeted trap")
	await _capture("object")
	_hold(button, false)
	_expect(not view.observing, "release control left observation visible")
	named.is_deployed = false
	var lost := BattleThreat.new(c, a)
	_expect(lost.lost_lock and lost.locks.is_empty() and lost.first == trap, "lost lock retargeted")
	named.is_deployed = true
	hidden.enemy_state.regular_plan = null
	hidden.remove_status("oracle")
	_check_additional(a, named)


func _check_additional(a: BattleUnitState, named: BattleUnitState) -> void:
	var plan := a.enemy_state.intent_plan
	var single := EnemyIntentDeclaration.new()
	single.target_visibility = EnemyIntentDeclaration.TargetVisibility.EXPLICIT
	single.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
	single.target_ids = PackedInt64Array([named.unit_id])
	var warning := EnemyMoveWarning.cells(c, a, single)
	_expect(warning.get("marker_only", false) and warning.target == named, "single lock marked as an area")
	var move: EnemyMoveDefinition
	for candidate in a.enemy_state.enemy_data.moves:
		if candidate.move_id == &"phalanx_echo":
			move = candidate
	_expect(EnemyAdditionalIntent.prepend(c, a, move), "additional fixture")
	var before := _snapshot()
	var intent := BattleThreat.new(c, a)
	_expect(intent.fixed_area and intent.locks == [named], "additional action replaced a public lock")
	var fixed := false
	var tracking := false
	for area in EnemyIntentPresentation.area_warnings(c):
		if area.owner == a:
			fixed = fixed or not area.tracking
			tracking = tracking or (area.tracking and area.target == named)
	_expect(fixed and tracking and before == _snapshot(), "warning query lost the regular plan or changed state")
	EnemyAdditionalIntent.resume(a)
	_expect(a.enemy_state.intent_plan == plan and not BattleThreat.new(c, a).fixed_area, "resumed plan left a stale area")


func _preview_camera() -> void:
	var hud := battle.battle_hud_root as BattleHudRoot
	var target := c.enemy_units[0]
	target.set_hex_cell(Vector2i(11, 5), c.map_data)
	# 以详情实际左边界定位遮挡样本，不依赖哪一列恰好被默认镜头遮住。
	var original_offset := view.view_offset
	view.view_offset.x += hud.detail_panel.position.x + 33 - view.map_to_screen(target.position).x
	view._clamp_view_offset()
	var point := view.map_to_screen(target.position)
	var original := view.fit_safe_rect
	_expect(hud.detail_panel.get_rect().has_point(point), "edge target is outside the panel footprint")
	hud.detail_panel.preview_card(c.current_unit.hand[0], hud._card_context(c.current_unit.hand[0]))
	hud._apply_responsive_layout()
	await _settle()
	_expect(view.map_to_screen(c.enemy_units[0].position).is_equal_approx(point), "card hover moved target")
	hud.detail_panel.dismiss()
	hud._preview_movement()
	await _settle()
	_expect(view.fit_safe_rect == original and view.map_to_screen(c.enemy_units[0].position).is_equal_approx(point), "move hover moved target")
	hud.detail_panel.lock_current()
	_expect(view._get_label_safe_rect().end.x < hud.detail_panel.position.x, "pinned details do not reserve label space")
	_expect(view.fit_safe_rect == original and view.map_to_screen(target.position).is_equal_approx(point), "pinned movement details moved target")
	var labels := BattleTokenLabels.new(view, view.get_theme_default_font())
	for entry in labels.labels:
		_expect(entry.unit != target and not entry.rect.intersects(hud.detail_panel.get_rect()), "badge protrudes from behind details")
	hud.detail_panel.dismiss()
	labels = BattleTokenLabels.new(view, view.get_theme_default_font())
	_expect(labels.labels.any(func(entry: Dictionary) -> bool: return entry.unit == target), "dismissal failed to restore the edge badge")
	_expect(view._get_label_safe_rect() == original and view.map_to_screen(c.enemy_units[0].position).is_equal_approx(point), "dismissal failed to restore label space or moved target")
	view.view_offset = original_offset


func _aim() -> void:
	var user := c.current_unit
	var target := c.enemy_units[0]
	target.set_hex_cell(Vector2i(5, 4), c.map_data)
	var object := c.spawn_battle_object(BattleObjectDefinition.Kind.WATER_CISTERN, Vector2i(3, 4))
	battle.pending_card = user.hand[0]
	battle.input_mode = BattleScene.InputMode.CARD_TARGET
	battle._refresh()
	await _settle()
	var before := _snapshot()
	var p := view.map_to_screen(target.position)
	var edge := p + Vector2.DOWN * (view._display_token_radius(target) * view.view_zoom + 1)
	_expect(view.is_legal_target_at(edge) and c.map_data.map_to_cell(view._pick_map_position(edge)) == target.cell, "portrait rim does not snap")
	_expect(view.is_legal_target_at(view.terrain_renderer.object_screen_bounds(object).get_center()), "object body not selectable")
	_expect(not view.is_legal_target_at(view.map_to_screen(user.position)) and not view.is_legal_target_at(Vector2(-1, 0)), "illegal self or map edge marked")
	var motion := InputEventMouseMotion.new()
	motion.position = p
	motion.global_position = motion.position
	viewport.push_input(motion, true)
	await _capture("aim")
	battle.pending_card = user.hand[1]
	battle.pending_unit_target = target
	battle.input_mode = BattleScene.InputMode.CARD_LANDING
	battle._refresh()
	# 交错猎步的近战落点距离目标 2～3 格。战士冲锋已经改为选方向。
	var landing := Vector2i(7, 4)
	_expect(view.is_legal_target_at(view.map_to_screen(c.map_data.cell_to_map(landing))), "legal landing not highlighted")
	_expect(not view.is_legal_target_at(p), "occupied landing marked legal")
	battle._on_move_pressed()
	battle._refresh()
	_expect(view.is_legal_target_at(view.map_to_screen(c.map_data.cell_to_map(Vector2i(4, 5)))) and not view.is_legal_target_at(p), "movement preview disagrees with occupied tile")
	_expect(_snapshot() == before, "aim changed gameplay or random state")
	# 同一处头像边缘，方向牌选地面，不能沿用单体的吸附。
	var fan := load("res://resources/cards/flame_breath.tres").duplicate(true) as CardData
	user.hand.append(fan)
	battle.pending_card = fan
	battle.input_mode = BattleScene.InputMode.CARD_TARGET
	battle._refresh()
	before = _snapshot()
	_expect(view._pick_map_position(edge).is_equal_approx(view.screen_to_map(edge)), "area snapped to portrait")
	_expect(view.is_legal_target_at(p) and not view.is_legal_target_at(view.map_to_screen(user.position)), "directional area lost the facing rule")
	var far := view.map_to_screen(c.map_data.cell_to_map(Vector2i(10, 4)))
	_expect(not view.is_legal_target_at(far), "directional area reaches past range")
	_expect(_snapshot() == before, "area preview changed gameplay or random state")


func _red_zones() -> void:
	battle._clear_input()
	var a := c.enemy_units[0]
	var b := c.enemy_units[1]
	a.set_hex_cell(Vector2i(7, 4), c.map_data)
	a.enemy_state.intent_plan = EnemyMovePlanner.commit(c, a, preload("res://resources/enemy_moves/phalanx_echo.tres"), 2)
	b.enemy_state.intent_plan = EnemyMovePlanner.commit(c, b, preload("res://resources/enemy_moves/paladin_verdict.tres"), 2)
	var echo := a.enemy_state.intent_plan.declarations[0]
	var sword := b.enemy_state.intent_plan.declarations[0]
	var shared := BattleHexGrid.INVALID_CELL
	for cell in sword.warning_cells:
		if echo.warning_cells.has(cell) and c.map_data.get_distance(a.cell, cell) > 1:
			shared = cell
			break
	var state := _snapshot()
	battle._refresh()
	await _settle()
	var zones := view.warning_zones
	var picker := battle.battle_hud_root.warning_picker as BattleWarningPicker
	_expect(zones.fixed.sources.keys() == [echo, sword] and picker.visible, "both public red declarations are visible")
	_expect(picker.get_global_rect().end.x < battle.battle_hud_root.turn_order_bar.position.x, "selector covers turn order")
	var echo_amount := 13 + CharacterAttributeRules.get_damage_bonus(a.get_strength())
	_expect(shared != BattleHexGrid.INVALID_CELL and zones.total.get(shared) == echo_amount + 16, "overlap does not add two public hits")
	var text := view._get_tooltip(view.map_to_screen(c.map_data.cell_to_map(shared)))
	_expect(text.contains(echo.card_label) and text.contains(sword.card_label), "cell tooltip lost damage sources")
	var offset := view.view_offset
	await _capture("red-sum")
	_click_at(view.map_to_screen(a.position))
	_expect(zones.selected_owner == a and zones.total.get(shared) == echo_amount, "enemy click did not isolate the bell")
	battle._refresh()
	await _settle()
	_expect(zones.selected_owner == a, "refresh changed the selected enemy")
	await _capture("red-single")
	_click_at(view.map_to_screen(a.position))
	_expect(zones.selected_owner == null and zones.total.get(shared) == echo_amount + 16, "second click did not restore the total")
	var bar := battle.battle_hud_root.turn_order_bar as BattleTurnOrderBar
	for portrait in bar.order_list.get_children():
		if portrait.get_meta("unit", null) == b:
			_click_at(portrait.get_global_rect().get_center())
			break
	_expect(zones.selected_owner == b and zones.total.get(shared) == 16, "turn order portrait did not isolate the sword")
	battle.battle_hud_root.detail_panel.dismiss()
	_expect(zones.selected_owner == null and zones.total.get(shared) == echo_amount + 16, "closing inspection left a solo overlay")
	if view._badge_rects.has(b):
		_click_at(view._badge_rects[b].get_center())
		_expect(zones.selected_owner == b, "enemy intent plaque did not isolate the sword")
	_expect(view.view_offset == offset and _snapshot() == state, "area controls changed camera, RNG or gameplay")
	await _mixed_zones(a, b, picker)
	_click_at(view.map_to_screen(b.position))
	b.enter_stealth()
	battle._refresh()
	_expect(zones.selected_owner == null and zones.total.get(shared) == echo_amount, "concealed source remains selectable")
	_expect(not zones.tooltip(shared).contains(sword.card_label), "concealed warning leaked in the tooltip")
	battle.battle_hud_root.clear_detail_inspection()


func _mixed_zones(a: BattleUnitState, b: BattleUnitState, picker: BattleWarningPicker) -> void:
	var zones := view.warning_zones
	var echo := a.enemy_state.intent_plan
	var verdict := b.enemy_state.intent_plan
	var named := c.current_unit
	a.enemy_state.intent_plan = EnemyMovePlanner.commit(c, a, preload("res://resources/enemy_moves/phalanx_hammer.tres"), 2)
	b.enemy_state.intent_plan = EnemyMovePlanner.commit(c, b, preload("res://resources/enemy_moves/paladin_double.tres"), 2)
	b.enemy_state.regular_plan = verdict
	for source in [a, b]:
		source.enemy_state.intent_plan.declarations[0].target_ids = PackedInt64Array([named.unit_id])
	var before := _snapshot()
	battle._refresh()
	_click_filter(picker, Filter.ALL)
	await _settle()
	var cell := named.cell
	var hammer := PhalanxAttackEffect.HAMMER_CENTER_DAMAGE + CharacterAttributeRules.get_damage_bonus(a.get_strength())
	var profile := b.build_strike_profile_object()
	var charge := profile.primary_base_damage + profile.primary_damage_bonus - 2
	var red: int = 16 if verdict.declarations[0].warning_cells.has(cell) else 0
	var sequence := BattleThreat.new(c, b, zones.intent_damage).steps
	_expect(sequence.size() == 3 and sequence[0].damage == Vector2i(charge, 0) and sequence[1].damage == Vector2i(14, 0) and sequence[2].damage == Vector2i(16, 0), "separate attacks merged into subscript")
	_expect(BattleThreat.new(c, a, zones.intent_damage).steps[0].damage.x == hammer, "ground and badge disagree on primary damage")
	_expect(zones.selected_owner == null and zones.tracking.amounts.get(cell) == hammer + charge, "overlapping blue attacks lost a hit")
	_expect(zones.total.get(cell) == red + hammer + charge, "mixed total lost fixed or tracking damage")
	_expect(zones.tracking.sources.size() == 2 and zones.fixed.sources.size() == 1, "missing additional or regular intent")
	var tip := zones.tooltip(cell)
	_expect(tip.contains("蓝区") and tip.contains(a.get_display_name()) and tip.contains(b.get_display_name()), "blue tooltip lacks both sources")
	_expect(BattleMapMarks.TRACKING.b > BattleMapMarks.TRACKING.r and BattleMapMarks.TRACKING.b > BattleMapMarks.TRACKING.g, "tracking edge must be blue")
	for tint: Color in BattleWarningZones.BLUE_FILLS:
		_expect(tint.b > tint.r and tint.b > tint.g, "all tracking damage tiers must be blue")
	_expect(picker.buttons[Filter.BLUE].accessibility_name == "蓝区", "tracking filter label")
	await _capture("zones-all")
	_click_filter(picker, Filter.BLUE)
	_expect(zones.fixed.amounts.is_empty() and zones.total.get(cell) == hammer + charge, "blue filter did not sum both attacks")
	_expect(zones.fill(cell) == BattleWarningZones.BLUE_FILLS[BattleStrikeFeedback.damage_tier(hammer + charge)], "blue tier ignored damage")
	_expect(not zones.tooltip(cell).contains("红区"), "red tooltip leaked through blue filter")
	var font := view.get_theme_default_font()
	var base_width := view._unit_label_rect(named, font).size.x
	_shift(true)
	_expect(view._warning_amount(named) == hammer + charge and view._unit_label_rect(named, font).size.x > base_width, "occupied tile forecast must fit the health bar")
	await _capture("zones-blue-numbers")
	_shift(false)
	_expect(view._warning_amount(named) == 0, "release Shift left a forecast on the health bar")
	await _capture("zones-blue")
	_click_filter(picker, Filter.RED)
	_expect(zones.tracking.amounts.is_empty() and zones.fixed.sources.size() == 1, "red filter leaked tracking attacks")
	_expect(not zones.tooltip(cell).contains("蓝区"), "tracking tooltip leaked through red filter")
	await _capture("zones-red")
	_click_at(view.map_to_screen(b.position))
	_expect(zones.selected_owner == b and zones.fixed.sources.size() == 1 and zones.tracking.sources.size() == 1, "solo must keep both intents from one enemy")
	_expect(not zones.tooltip(cell).contains(a.get_display_name()), "solo tooltip leaked second enemy")
	await _capture("zones-solo")
	_click_filter(picker, Filter.BLUE)
	_expect(zones.selected_owner == null and zones.total.get(cell) == hammer + charge, "switching from solo to a category failed")
	battle._refresh()
	_expect(zones.mode == Filter.BLUE and zones.fixed.amounts.is_empty(), "refresh cleared category")
	_click_filter(picker, Filter.ALL)
	_expect(_snapshot() == before, "viewing filters spent AP or changed random state")
	a.enemy_state.intent_plan = echo
	b.enemy_state.intent_plan = verdict
	b.enemy_state.regular_plan = null
	battle._refresh()
	await _settle()


func _multi_hit_zones() -> void:
	var unit := c.enemy_units[0]
	var plan := unit.enemy_state.intent_plan
	var d := plan.declarations[0]
	var wet := Vector2i(4, 4)
	var dry := Vector2i(5, 4)
	var zones := view.warning_zones
	# 两道雨各自向下取整，11 + 11。若合并后再乘危险加成则会误报 23。
	unit.enemy_state.danger_damage_bonus_percent = 15
	d.card_id = CardIds.ENEMY_GOD_RAIN
	d.warning_cells.clear()
	d.target_cells.assign([wet, dry])
	battle._refresh()
	_expect(BattleThreat.new(c, unit, zones.intent_damage).steps[0].damage == Vector2i(11, 0), "badge must reflect danger per hit, not the overlap sum")
	_expect(zones.fixed.sources.keys() == [d] and zones.total.get(wet) == 22, "rain must scale each hit before summing")
	# 两枚固定爆弹与一枚追踪弹独立结算，水格每枚各减半。
	plan.move = preload("res://resources/enemy_moves/siege_fire.tres")
	plan.order = SiegeOrder.new()
	plan.order.target = c.current_unit.unit_id
	plan.order.centers.assign([wet, dry])
	d.card_id = CardIds.ENEMY_SIEGE_FIRE
	d.target_kind = EnemyIntentDeclaration.TargetKind.UNIT
	d.target_ids = PackedInt64Array([c.current_unit.unit_id])
	c.surface_state.set_base_element(wet, BattleSurfaceState.Element.WATER)
	battle._refresh()
	_expect(zones.fixed.amounts.get(wet) == 4 and zones.fixed.amounts.get(dry) == 8, "fixed volleys lost water damage")
	_expect(zones.tracking.amounts.get(wet) == 2 and zones.total.get(wet) == 6 and zones.total.get(dry) == 12, "tracking bomb missing or counted twice")
	_expect(zones.fill(dry) == BattleWarningZones.RED_FILLS[3], "mixed intensity must use combined damage")
	_expect(zones.tooltip(dry).contains("红区") and zones.tooltip(dry).contains("蓝区"), "one skill with two kinds of coverage lost its breakdown")
	# 留下重合的红区，再将追踪弹引至另一片水面，检查低伤害蓝区与水格的区分。
	var destination := Vector2i(2, 6)
	for cell in c.map_data.get_cells_in_range(destination, 1):
		if cell != destination:
			c.surface_state.set_base_element(cell, BattleSurfaceState.Element.WATER)
	c.current_unit.set_hex_cell(destination, c.map_data)
	battle._refresh()
	await _capture("zones-water")
	_expect(zones.total.get(wet) == 4 and zones.tracking.amounts.get(c.current_unit.cell) == 4, "moving the target must only move blue damage")


## 同一排相邻敌人，覆盖两章与公共池所有受咒图案。确认图标和原有战斗输入互不抢占。
func _enemy_hud() -> void:
	battle._clear_input()
	var panel := battle.battle_hud_root.detail_panel as BattleDetailPanel
	panel.dismiss()
	c.battle_objects.clear()
	view.warning_zones.select(Filter.ALL)
	c.current_unit.set_hex_cell(Vector2i(4, 4), c.map_data)
	var groups := [PackedStringArray(["blood", "cripple", "possession", "scale"]),
		PackedStringArray(["martyrdom", "alms", "ascension", "judgment"]),
		PackedStringArray(["drowning", "isolation", "unrest"])]
	for i in 3:
		var u := c.enemy_units[i]
		u.leave_stealth()
		u.statuses.clear()
		u.enemy_state.battle_curse_id = ""
		u.enemy_state.danger_curses = groups[i]
		u.set_hex_cell(Vector2i(6 + i, 4), c.map_data)
		EnemyCurseRules.show_passive(u)
	var target := c.enemy_units[0]
	target.enemy_state.intent_plan = EnemyMovePlanner.commit(c, target, preload("res://resources/enemy_moves/phalanx_hammer.tres"), 2)
	view._reset_view_to_fit()
	var font := view.get_theme_default_font()
	var hp := view._unit_label_rect(target, font)
	target.gain_armor(4)
	var poison := PoisonStatus.new()
	poison.stacks = 3
	target.add_status(poison)
	target.add_status(StunStatus.new())
	var before := _snapshot()
	battle._refresh()
	battle.battle_hud_root.battle_message_panel.hide()
	await _settle()
	var chosen := _check_status_layout()
	await _capture_hud("dense")
	_shift(true)
	await _settle()
	_expect(hp == view._unit_label_rect(target, font) and target.get_armor_stacks() > 0, "armor/observe moved health")
	_shift(false)
	await _settle()
	if DisplayServer.get_name() != "headless":
		_expect(not view._status_marks.is_empty(), "map did not register interactive statuses")
		var motion := InputEventMouseMotion.new()
		motion.position = chosen
		motion.global_position = chosen
		viewport.push_input(motion, true)
		await _settle()
		_expect(view._hover_target == target and view._health_rects.get(target) == hp, "status hover changed owner or health position")
		await _capture_hud("hover")
		_click_at(chosen)
		await _settle()
		_expect(panel.locked_enemy() == target and panel.enemy_content._selected_status == "poison", "click did not pin the selected status")
		for mark in view._status_marks:
			if mark.icon.key == "enemy_curse_scale":
				_click_at(mark.rect.get_center())
				break
		await _settle()
		_expect(panel.locked_enemy() == target and panel.enemy_content._selected_status == "enemy_curse_scale", "second icon closed the panel")
		view._clear_threat_hover()
		await _capture_hud("pinned")
		var first := panel.enemy_content._status_strip.get_child(0) as BaseButton
		_click_at(first.get_global_rect().get_center())
		await _settle()
		_expect(panel.enemy_content._selected_status == "enemy_curse_blood" and panel.enemy_content._status_text.text == EnemyCurseRules.EFFECTS.blood, "could not switch effect in pinned strip")
		panel.refresh_unit_inspection(c)
		_expect(panel.enemy_content._selected_status == "enemy_curse_blood", "refresh changed selected effect")
		panel.dismiss()
		battle.input_mode = BattleScene.InputMode.MOVE
		_expect(view._pick_map_position(chosen) == view.screen_to_map(chosen), "status intercepted movement")
		battle.input_mode = BattleScene.InputMode.CARD_LANDING
		_expect(view._pick_map_position(chosen) == view.screen_to_map(chosen), "status intercepted card landing")
		battle._clear_input()
	_expect(_snapshot() == before, "status inspection affected combat")
	c.enemy_units[2].set_hex_cell(Vector2i(6, 5), c.map_data)
	battle._refresh()
	_check_status_layout()
	await _capture_hud("cluster")
	view._zoom_at(view.map_to_screen(target.position), 0.5)
	_check_status_layout()
	await _capture_hud("distant")
	if OS.get_cmdline_user_args().has("--enemy-hud"):
		viewport.size = Vector2i(1920, 1080)
		c.enemy_units[1].set_hex_cell(Vector2i(7, 7), c.map_data)
		c.enemy_units[2].set_hex_cell(Vector2i(8, 2), c.map_data)
		battle._refresh()
		await _settle()
		view._reset_view_to_fit()
		await _capture_hud("battle")
	target.remove_status("poison")
	var model := EnemyInspectionModel.build(target, c)
	_expect(not model.plain_text.contains("中毒") and not model.statuses.any(func(icon): return icon.key == "poison"), "expired status still shown")


func _check_status_layout() -> Vector2:
	var font := view.get_theme_default_font()
	var layout := BattleTokenLabels.new(view, font)
	var symbols := {}
	var seen: Array[Rect2] = []
	var chosen := Vector2.ZERO
	var badge_count := 0
	for entry in layout.labels:
		if entry.intent != null:
			badge_count += 1
			_expect(absf(entry.origin.x - entry.rect.get_center().x) <= 35, "intent left the enemy's head")
		for rect in seen:
			_expect(not rect.intersects(entry.rect), "overlap in crowded formation %s / %s" % [rect, entry.rect])
		seen.append(entry.rect)
	_expect(badge_count == 3, "dense formation lost intent")
	for mark in layout.icons:
		var icon := mark.icon as BattleStatusIcon
		_expect(mark.rect.position.y >= view._unit_label_rect(mark.unit, font).end.y, "status above health")
		_expect(icon.key != "armor", "armor duplicated in status ribbon")
		for rect in seen:
			_expect(not rect.intersects(mark.rect), "status overlaps another label")
		seen.append(mark.rect)
		if icon.key.begins_with("enemy_curse_"):
			symbols[icon.symbol] = true
		if icon.key == "poison":
			chosen = mark.rect.get_center()
			_expect(icon.count == "3", "poison missing stacks")
	_expect(symbols.size() == 11 and chosen != Vector2.ZERO, "missing unique curse or poison icon")
	return chosen


func _capture_hud(label: String) -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("--enemy-hud"):
		return
	await _settle()
	await RenderingServer.frame_post_draw
	var file := DiagnosticArtifacts.path("screenshots/enemy-hud/%s.png" % label)
	_expect(viewport.get_texture().get_image().save_png(file) == OK, "HUD screenshot failed")


func _click_filter(picker: BattleWarningPicker, category: BattleWarningZones.Filter) -> void:
	_click_at(picker.buttons[category].get_global_rect().get_center())


func _click_at(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		viewport.push_input(event, true)


func _shift(pressed: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.pressed = pressed
	viewport.push_input(key, true)


func _hold(button: Button, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.pressed = pressed
	viewport.push_input(event, true)


func _snapshot() -> Array:
	var u := c.current_unit
	return [c.rng.state, u.current_ap, u.cell, u.hand.duplicate(), u.get_current_health(), u.get_armor_stacks(),
		c.enemy_units[0].enemy_state.intent_plan.declarations[0].target_ids.duplicate()]


func _capture(label: String) -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("--capture"):
		return
	await _settle()
	if label == "hover":
		await get_tree().create_timer(0.75).timeout
	await RenderingServer.frame_post_draw
	var file := "screenshots/battle-threat/%s-%dx%d.png" % [label, viewport.size.x, viewport.size.y]
	_expect(viewport.get_texture().get_image().save_png(DiagnosticArtifacts.path(file)) == OK, "screenshot failed")


func _settle() -> void:
	for i in 4:
		await get_tree().process_frame


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
