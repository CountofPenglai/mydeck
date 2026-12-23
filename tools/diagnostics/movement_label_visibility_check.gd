extends Node

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]
var failures: Array[String] = []
var checks := 0

# Records the existing draw placement before the layout fix exists, so RED
# reproduces actual clipping rather than just a missing helper method.
class LabelProbe extends BattleMapView:
	var labels: Array[Dictionary] = []
	func _draw_movement_label(font: Font, center: Vector2, text: String, _color: Color) -> void:
		var extent := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 13) + Vector2(12, 6)
		labels.append({"rect": Rect2(center - extent * 0.5, extent), "text": text})


func _ready() -> void:
	for target in SIZES:
		await check_size(target)
	for failure in failures:
		push_error("MOVEMENT_LABEL_VISIBILITY_CHECK: " + failure)
	print("MOVEMENT_LABEL_VISIBILITY_CHECK: %d checks, %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


func check_size(target: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = target
	add_child(viewport)
	var battle := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	viewport.add_child(battle)
	await settle()
	var c := battle.controller
	var preferred := [Vector2i(2, 4), Vector2i(1, 6), Vector2i(3, 6)]
	for index in range(c.player_units.size()):
		var player: BattleUnitState = c.player_units[index]
		if not c.deploy_player_unit_at_cell(player, preferred[index]):
			for cell in c.map_data.get_all_cells():
				if c.deploy_player_unit_at_cell(player, cell):
					break
		expect(player.is_deployed, "real fixture deployment")
	var u := c.player_units[0]
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c._rebuild_turn_order()
	c.current_unit = u
	u.current_ap = 4
	c._lock_all_enemy_intents()
	battle._refresh()
	battle._on_move_pressed()
	await settle()
	var map := battle.get_node("%MapView") as BattleMapView
	var hud := battle.get_node("%BattleHudRoot") as BattleHudRoot
	(hud.get_node("%BattleMessagePanel") as Control).hide()
	map._ensure_movement_preview()
	var costs := map._move_preview_costs
	var layers := map._move_contour_layers
	var gameplay := [u.cell, u.current_ap, u.hand.duplicate(), c.rng.state]
	check_labels(map, "%s default MOVE cover" % target)
	# Exercise actual pointer hover, then actual drag and wheel handlers.
	for cell in costs:
		var point := map.map_to_screen(c.map_data.cell_to_map(cell))
		if cell != u.cell and map._get_fit_safe_rect().grow(-40).has_point(point):
			var motion := InputEventMouseMotion.new()
			motion.position = point
			map._gui_input(motion)
			break
	expect(map._move_hover_cell != BattleHexGrid.INVALID_CELL, "real hover target at %s" % target)
	check_labels(map, "%s hovered MOVE" % target)
	var pointer := map._get_fit_safe_rect().get_center()
	var delta := Vector2(95, -55)
	map._start_pointer(pointer)
	map._update_pointer_drag(pointer + delta, delta)
	map._finish_pointer(pointer + delta)
	check_labels(map, "%s panned MOVE" % target)
	var wheel := InputEventMouseButton.new()
	wheel.position = pointer
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	map._gui_input(wheel)
	check_labels(map, "%s zoomed MOVE" % target)
	var offset_before_detail := map.view_offset
	var detail := hud.get_node("%BattleDetailPanel") as BattleDetailPanel
	detail.preview_movement(u, c)
	detail.lock_current()
	hud._apply_responsive_layout()
	await settle()
	expect(map.view_offset.is_equal_approx(offset_before_detail), "details preserve real manual camera")
	check_labels(map, "%s MOVE detail" % target)
	expect(not map._ensure_movement_preview(), "camera/overlay reuses movement query at %s" % target)
	expect(is_same(costs, map._move_preview_costs) and is_same(layers, map._move_contour_layers), "camera/overlay retains cached query and geometry at %s" % target)
	expect(gameplay == [u.cell, u.current_ap, u.hand.duplicate(), c.rng.state], "label/camera changes preserve gameplay at %s" % target)
	viewport.queue_free()
	await settle()


func check_labels(map: BattleMapView, state: String) -> void:
	var labels: Array = []
	if map.has_method("_movement_label_layout"):
		labels = map.call("_movement_label_layout", map.get_theme_default_font())
	else:
		var probe := LabelProbe.new()
		probe.controller = map.controller
		probe.battle_scene = map.battle_scene
		probe.size = map.size
		probe.view_zoom = map.view_zoom
		probe.view_offset = map.view_offset
		probe._move_contour_layers = map._move_contour_layers
		probe._move_preview_costs = map._move_preview_costs
		probe._move_hover_cell = map._move_hover_cell
		probe._draw_movement_labels()
		labels = probe.labels.duplicate()
		probe.free()
	var safe := map._get_fit_safe_rect()
	var occupied: Array[Rect2] = []
	for label in labels:
		var rect: Rect2 = label.rect
		expect(safe.encloses(rect), "%s clipped/obscured label %s at %s, safe %s" % [state, label.text, rect, safe])
		# Independently measure what the draw code displays, including zoomed
		# portraits and real compact enemy intent text rather than fixed boxes.
		var font := map.get_theme_default_font()
		for unit in map.controller.units:
			if not unit.is_deployed or not unit.is_alive():
				continue
			var center := map.map_to_screen(unit.position)
			var radius := maxf(unit.token_radius * map.view_zoom, 20.0) + 9.0
			expect(not rect.intersects(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2)), "%s label covers actual unit" % state)
			var hp_text := "%d/%d · %d牌" % [unit.get_current_health(), unit.get_max_health(), unit.hand.size()]
			var hp_size := font.get_string_size(hp_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 12) + Vector2(14, 8)
			var hp_rect := Rect2(center + Vector2(-hp_size.x * 0.5, radius - 1.0), hp_size)
			expect(not rect.intersects(hp_rect), "%s label covers HP/hand count" % state)
			if unit.faction == BattleUnitState.Faction.ENEMY and unit.enemy_state.intent_plan != null:
				var intent_text := unit.enemy_state.intent_plan.get_compact_execution_display()
				while font.get_string_size(intent_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > 118 and intent_text.length() > 2:
					intent_text = intent_text.left(intent_text.length() - 2) + "…"
				var intent_size := font.get_string_size(intent_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 12) + Vector2(14, 7)
				var intent_rect := Rect2(center + Vector2(radius - 1.0, -intent_size.y * 0.5), intent_size)
				expect(not rect.intersects(intent_rect), "%s label covers actual enemy intent" % state)
		for prior in occupied:
			expect(not rect.intersects(prior), "%s labels overlap" % state)
		occupied.append(rect)
		if label.has("anchor") and not label.get("hover", false):
			var distance := INF
			for layer in map._move_contour_layers:
				if int(layer.distance) != int(label.distance):
					continue
				for segment in layer.segments:
					for i in range(segment.size() - 1):
						distance = minf(distance, label.anchor.distance_to(Geometry2D.get_closest_point_to_segment(label.anchor, map.map_to_screen(segment[i]), map.map_to_screen(segment[i + 1]))))
			expect(distance < 0.1, "%s label is associated with its actual contour" % state)
			expect(label.anchor.distance_to(rect.get_center()) < 110, "%s label too far from contour" % state)
	for layer in map._move_contour_layers:
		var visible := false
		for segment in layer.segments:
			for i in range(segment.size() - 1):
				if edge_visible(map.map_to_screen(segment[i]), map.map_to_screen(segment[i + 1]), safe.grow(-20)):
					visible = true
		var found := false
		for label in labels:
			if label.text == "%d 点" % int(layer.distance) and not label.get("hover", false):
				found = true
		expect(not visible or found, "%s visible %d point boundary lacks a label" % [state, layer.distance])
	if map.controller.map_data.is_valid_cell(map._move_hover_cell):
		var expected := "消耗 %d" % int(map._move_preview_costs[map._move_hover_cell]) if map._move_preview_costs.has(map._move_hover_cell) else "无法移动"
		var found := false
		for label in labels:
			if label.text == expected:
				found = true
		expect(found, "%s hovered cost must remain readable" % state)


func edge_visible(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	if rect.has_point(a) or rect.has_point(b):
		return true
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in range(4):
		if Geometry2D.segment_intersects_segment(a, b, corners[i], corners[(i + 1) % 4]) != null:
			return true
	return false


func settle() -> void:
	for i in range(5):
		await get_tree().process_frame


func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
