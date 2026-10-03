extends Node

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]
const CARD_PATHS := ["battle_slam", "defensive_stance", "battle_charge", "gather_momentum_whirlwind", "ranger_farthest_arrow", "druid_moonlit_mend"]
var _failures: Array[String] = []
var _captures := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("TACTICAL_BATTLE_VISUAL_CHECK: requires real renderer")
		get_tree().quit(1)
		return
	for target in SIZES:
		await _capture_size(target)
	if _captures != SIZES.size() * 14:
		_failures.append("expected 42 screenshots, saved %d" % _captures)
	if _failures.is_empty():
		print("TACTICAL_BATTLE_VISUAL_CHECK: PASS — 42 real-render states across three sizes, including all classes, independent moonlight card/portrait, movement details, multi-cell occupancy and popups")
	else:
		for failure in _failures:
			push_error("TACTICAL_BATTLE_VISUAL_CHECK: " + failure)
	get_tree().quit(0 if _failures.is_empty() else 1)


func _capture_size(target: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = target
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.gui_embed_subwindows = true
	add_child(viewport)
	var packed := load("res://scenes/battle_scene.tscn") as PackedScene
	if packed == null:
		_failures.append("battle scene failed to load at %s" % target)
		viewport.queue_free()
		return
	var battle := packed.instantiate() as BattleScene
	if battle == null:
		_failures.append("battle scene failed to instantiate at %s" % target)
		viewport.queue_free()
		return
	viewport.add_child(battle)
	await _settle()
	if battle.controller == null or battle.controller.map_data == null:
		_failures.append("battle controller/map failed to initialize at %s" % target)
		viewport.queue_free()
		return
	await _save(viewport, target, "deployment")
	var controller := battle.controller
	var preferred := [Vector2i(2, 4), Vector2i(1, 6), Vector2i(3, 6)]
	for index in range(controller.player_units.size()):
		var player: BattleUnitState = controller.player_units[index]
		if not controller.deploy_player_unit_at_cell(player, preferred[index % preferred.size()]):
			for cell in controller.map_data.get_all_cells():
				if controller.deploy_player_unit_at_cell(player, cell):
					break
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.battle_round = 1
	controller._rebuild_turn_order()
	var unit: BattleUnitState = controller.player_units[0]
	controller.current_unit = unit
	controller.current_turn_index = controller.turn_order.find(unit)
	unit.current_ap = 4
	unit.hand.clear()
	for card_name in CARD_PATHS:
		unit.hand.append(load("res://resources/cards/%s.tres" % card_name) as CardData)
	controller._lock_all_enemy_intents()
	battle._refresh()
	await _settle()
	var hud := battle.get_node("%BattleHudRoot")
	var detail := hud.get_node("%BattleDetailPanel") as Control
	(hud.get_node("%BattleMessagePanel") as Control).hide()
	await _save(viewport, target, "overview")
	battle._open_battle_menu()
	await _save(viewport, target, "menu")
	battle._close_battle_menu()
	hud.call("inspect_card", unit.hand[0])
	await _save(viewport, target, "card_detail")
	detail.call("dismiss")
	battle._on_move_pressed()
	battle._refresh()
	(hud.get_node("%BattleMessagePanel") as Control).hide()
	var map := battle.get_node("%MapView") as BattleMapView
	if controller.has_method("get_movement_ap_costs"):
		var costs: Dictionary = controller.call("get_movement_ap_costs", unit)
		for cell in costs:
			if cell != unit.cell and int(costs[cell]) == 2:
				var event := InputEventMouseMotion.new()
				event.position = map.map_to_screen(controller.map_data.cell_to_map(cell))
				map._gui_input(event)
				break
	await _save(viewport, target, "movement")
	if detail.has_method("preview_movement"):
		detail.call("preview_movement", unit, controller)
		detail.call("lock_current")
		hud.call("_apply_responsive_layout")
		await _save(viewport, target, "movement_detail")
		detail.call("dismiss")
	else:
		_failures.append("movement detail adapter missing")
	battle._clear_input()
	var long_card := unit.hand[0].duplicate() as CardData
	long_card.card_name = "长标题与完整效果阅读验证"
	long_card.card_text = "你对 1 名敌人进行 1 次武器打击，然后获得 3 点势。\n\n".repeat(20)
	unit.hand.append(long_card)
	for index in range(13):
		unit.hand.append(unit.hand[index % CARD_PATHS.size()])
	battle._refresh()
	hud.call("inspect_card", long_card)
	await _save(viewport, target, "long_hand_rules")
	var content := detail.find_child("CardInspectionContent", true, false)
	if content != null:
		var rules := content.find_child("RulesScroll", true, false) as ScrollContainer
		if rules != null:
			rules.scroll_vertical = int(rules.get_v_scroll_bar().max_value)
			await _save(viewport, target, "rules_bottom")
		else:
			_failures.append("rules scroll missing")
	else:
		_failures.append("card inspection content missing")
	detail.call("dismiss")
	var druid: BattleUnitState = controller.player_units[2]
	druid.character_state.weapon_equipment = load("res://resources/items/druid_double_slime.tres") as EquipmentData
	druid.character_state.weapon_face = 0
	druid.equipment_runtime_states.clear()
	druid.notify_equipment_battle_started({"controller": controller})
	if druid.get_occupied_cells().size() != 2:
		_failures.append("multi-cell fixture did not create both bodies")
	else:
		for occupied in druid.get_occupied_cells():
			if controller.get_unit_at_cell(occupied) != druid:
				_failures.append("multi-cell hit identity lost")
	battle._refresh()
	(hud.get_node("%BattleMessagePanel") as Control).hide()
	await _settle()
	# This acceptance state must show the entire real footprint, rather than
	# inheriting a camera still following the warrior. Restore it after saving.
	var saved_view := [map.view_offset, map.view_zoom, map._user_adjusted_view]
	map._user_adjusted_view = true
	var safe := map._get_fit_safe_rect().grow(-12)
	for attempt in range(3):
		var bounds := _multi_cell_screen_bounds(map, druid)
		var fit := minf(safe.size.x / bounds.size.x, safe.size.y / bounds.size.y)
		if fit < 1.0:
			map.view_zoom *= fit * 0.9
			bounds = _multi_cell_screen_bounds(map, druid)
		map.view_offset += safe.get_center() - bounds.get_center()
	if not safe.encloses(_multi_cell_screen_bounds(map, druid)):
		_failures.append("multi-cell presentation outside unobscured area at %s" % target)
	for occupied in druid.get_occupied_cells():
		var center := map.map_to_screen(controller.map_data.cell_to_map(occupied))
		var hit_cell := controller.map_data.map_to_cell(map.screen_to_map(center))
		if controller.get_unit_at_cell(hit_cell) != druid:
			_failures.append("framed multi-cell screen hit identity lost at %s" % target)
	map.queue_redraw()
	await _save(viewport, target, "multi_cell")
	map.view_offset = saved_view[0]
	map.view_zoom = saved_view[1]
	map._user_adjusted_view = saved_view[2]
	map.queue_redraw()
	unit.discard_pile.append(unit.hand[0])
	battle._on_discard_pressed()
	await _save(viewport, target, "discard_popup")
	battle._hide_discard_popup()
	for player in controller.player_units:
		if player == unit:
			continue
		controller.current_unit = player
		controller.current_turn_index = controller.turn_order.find(player)
		player.current_ap = 4
		var representative := "druid_moonlit_mend" if player.is_druid() else "ranger_farthest_arrow"
		player.hand.append(load("res://resources/cards/%s.tres" % representative) as CardData)
		battle._refresh()
		(hud.get_node("%BattleMessagePanel") as Control).hide()
		await _save(viewport, target, "druid_hud" if player.is_druid() else "ranger_hud")
		if player.is_druid():
			hud.call("preview_unit", player, true)
			await _save(viewport, target, "druid_portrait")
			detail.call("dismiss")
			hud.call("inspect_card", player.hand.back())
			await _save(viewport, target, "moonlight_card")
			detail.call("dismiss")
	viewport.queue_free()
	await _settle()


func _multi_cell_screen_bounds(map: BattleMapView, unit: BattleUnitState) -> Rect2:
	var center := map.map_to_screen(unit.position)
	var radius := map._display_token_radius(unit) * map.view_zoom + 9.0
	var bounds := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2)
	for occupied in unit.get_occupied_cells():
		for point in map.controller.map_data.get_cell_polygon(occupied):
			bounds = bounds.expand(map.map_to_screen(point))
	return bounds.merge(map._unit_label_rect(unit, map.get_theme_default_font())).grow(3)


func _save(viewport: SubViewport, target: Vector2i, state: String) -> void:
	await _settle()
	await RenderingServer.frame_post_draw
	var directory := ProjectSettings.globalize_path("res://temp/screenshots/tactical_ui")
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join("%dx%d_%s.png" % [target.x, target.y, state])
	var screenshot := viewport.get_texture().get_image()
	if screenshot == null or screenshot.is_empty():
		_failures.append("empty render: " + path)
		return
	var error := screenshot.save_png(path)
	if error != OK:
		_failures.append("save failed: " + path)
	else:
		_captures += 1
		print("TACTICAL_SCREENSHOT: " + path)


func _settle() -> void:
	for frame in range(5):
		await get_tree().process_frame
