extends Node
var failures: Array[String] = []
const SIZES := [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1080)]
func _ready() -> void:
	for target in SIZES: await check_size(target)
	for failure in failures: push_error("BATTLE_MAP_NAVIGATION_CHECK: " + failure)
	if failures.is_empty(): print("BATTLE_MAP_NAVIGATION_CHECK: PASS")
	get_tree().quit(0 if failures.is_empty() else 1)
func check_size(target: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = target
	add_child(viewport)
	var packed := load("res://scenes/battle_scene.tscn") as PackedScene
	if packed == null:
		expect(false,"battle scene failed to load")
		viewport.queue_free()
		return
	var battle := packed.instantiate() as BattleScene
	if battle == null:
		expect(false,"battle scene failed to instantiate")
		viewport.queue_free()
		return
	viewport.add_child(battle)
	await settle()
	var c := battle.controller
	var u := c.player_units[0]
	for player in c.player_units:
		for cell in c.map_data.get_all_cells():
			if c.deploy_player_unit_at_cell(player,cell): break
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c._rebuild_turn_order()
	c.current_unit = u
	u.current_ap = 4
	battle._refresh()
	await settle()
	var map := battle.get_node("%MapView") as BattleMapView
	map._user_adjusted_view = false
	map._reset_view_to_fit()
	var hud := battle.get_node("%BattleHudRoot") as BattleHudRoot
	var mapped_size := BattleMapView.TerrainRenderer.projected_map_bounds(c.map_data).size * map.view_zoom
	var available := hud.get_battle_safe_rect().size
	expect(is_equal_approx(maxf(mapped_size.x / available.x, mapped_size.y / available.y), 0.95),"default camera must fill 95 percent of the usable battle area at %s" % target)
	var safe := hud.get_battle_safe_rect().grow(-40)
	expect(safe.has_point(map.map_to_screen(u.position)),"default active unit hidden behind HUD")
	var pointer := safe.get_center()
	var anchor := map.screen_to_map(pointer)
	var zoom_before := map.view_zoom
	var auto_offset := map.view_offset
	hud.preview_unit(c.enemy_units[0], true)
	await settle()
	expect(hud.detail_panel.is_locked() and map._get_label_safe_rect().end.x < hud.detail_panel.position.x, "pinned enemy detail overlaps labels")
	expect(map.view_offset == auto_offset and map.view_zoom == zoom_before, "enemy detail shifts default camera at %s" % target)
	hud.dismiss_detail()
	await settle()
	expect(map.view_offset == auto_offset and map.view_zoom == zoom_before, "closing enemy detail shifts default camera at %s" % target)
	var wheel := InputEventMouseButton.new()
	wheel.position = pointer
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	map._gui_input(wheel)
	expect(map.view_zoom > zoom_before,"wheel does not zoom in")
	expect(map.map_to_screen(anchor).distance_to(pointer) < 0.1,"wheel changes point under cursor")
	for point in [Vector2.ZERO,c.map_data.map_size,Vector2(321,217)]:
		expect(map.screen_to_map(map.map_to_screen(point)).distance_to(point) < 0.01,"map transform roundtrip drifts")
	var before := [u.current_ap,u.cell,u.hand.duplicate(),c.rng.state,battle.pending_card]
	# Drag the four actual extreme cells into the interaction rectangle using
	# production drag/clamp handlers; this also proves the gesture isn't a click.
	var last := Vector2i(c.map_data.grid_columns - 1,c.map_data.grid_rows - 1)
	for cell in [Vector2i.ZERO,Vector2i(last.x,0),Vector2i(0,last.y),last]:
		var world := c.map_data.cell_to_map(cell)
		var delta := safe.get_center() - map.map_to_screen(world)
		map._start_pointer(pointer)
		map._update_pointer_drag(pointer + delta,delta)
		map._finish_pointer(pointer + delta)
		expect(safe.has_point(map.map_to_screen(world)),"edge cell inaccessible with panning: %s at %s" % [cell,target])
	expect(before == [u.current_ap,u.cell,u.hand.duplicate(),c.rng.state,battle.pending_card],"camera gestures mutate game state")
	var manual_offset := map.view_offset
	hud.inspect_card(load("res://resources/cards/battle_slam.tres") as CardData)
	await settle()
	expect(map.view_offset.is_equal_approx(manual_offset),"opening details overrides manual pan")
	var detail := hud.get_node("%BattleDetailPanel") as BattleDetailPanel
	var saved_zoom := map.view_zoom
	wheel.position = detail.card_content.scroll.get_global_rect().get_center()
	wheel.global_position = wheel.position
	viewport.push_input(wheel,true)
	await settle()
	expect(is_equal_approx(map.view_zoom,saved_zoom),"rules scrolling zooms map through detail")
	detail.dismiss()
	hud._apply_responsive_layout()
	await settle()
	var saved_zoom_after_detail := map.view_zoom
	var hud_point: Vector2 = (hud.bottom_hud as Control).get_global_rect().get_center()
	wheel.position = hud_point
	wheel.global_position = hud_point
	viewport.push_input(wheel,true)
	await settle()
	expect(is_equal_approx(map.view_zoom,saved_zoom_after_detail),"wheel over HUD changes map camera")
	# A panel must not change the pan limit or minimum zoom of the next gesture.
	map._zoom_at(safe.get_center(),0.01)
	var pan_delta := Vector2(10000,0)
	map._start_pointer(pointer)
	map._update_pointer_drag(pointer + pan_delta,pan_delta)
	map._finish_pointer(pointer + pan_delta)
	var minimum_zoom_offset := map.view_offset
	var minimum_zoom := map.view_zoom
	hud.inspect_card(load("res://resources/cards/battle_slam.tres") as CardData)
	await settle()
	expect(map.view_offset.is_equal_approx(minimum_zoom_offset) and is_equal_approx(map.view_zoom,minimum_zoom),
		"minimum-zoom manual camera jumps when detail opens at %s: %s -> %s" % [target,minimum_zoom_offset,map.view_offset])
	map._zoom_at(pointer, 0.9)
	expect(map.view_offset.is_equal_approx(minimum_zoom_offset) and is_equal_approx(map.view_zoom, minimum_zoom),
		"pinned details changed zoom or pan limits at %s" % target)
	detail.dismiss()
	hud._apply_responsive_layout()
	await settle()
	# Focus changes must reveal an obscured actor with only a necessary pan.
	var next := c.player_units[1]
	map.view_offset = Vector2(-10000,-10000)
	map._clamp_view_offset()
	c.current_unit = next
	battle._refresh()
	await settle()
	expect(safe.has_point(map.map_to_screen(next.position)),"new acting unit remains behind HUD at %s: %s within %s" % [target,map.map_to_screen(next.position),safe])
	viewport.queue_free()
	await settle()
func settle() -> void:
	for i in range(4): await get_tree().process_frame
func expect(ok: bool,message: String) -> void:
	if not ok: failures.append(message)
