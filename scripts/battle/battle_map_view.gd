extends Control
class_name BattleMapView

const BattleSurfaceState = preload("res://scripts/battle/battle_surface_state.gd")
const BattleHexGrid = preload("res://scripts/battle/battle_hex_grid.gd")
const MovementContours = preload("res://scripts/battle/ui/movement_contours.gd")
const UnitPortraitToken = preload("res://scripts/battle/ui/unit_portrait_token.gd")
const TerrainRenderer = preload("res://scripts/battle/battle_terrain_renderer_3d.gd")
const MOVE_BLUE := Color(0.48, 0.72, 0.9, 0.95)
const MOVEMENT_STATE_POLL_INTERVAL := 0.15

const DRAG_THRESHOLD := 8.0
const CAMERA_ZOOM_STEP := 1.12
const CAMERA_DEFAULT_COVER_RATIO := 0.95
const CAMERA_MIN_COVER_RATIO := 0.5
const CAMERA_MAX_COVER_RATIO := 2.0
const CAMERA_ACTOR_MARGIN := 40.0
const LEGAL_FILL := Color(0.52, 1.0, 0.6, 0.22)
const LEGAL_STROKE := Color(0.62, 1.0, 0.68, 0.82)
const INVALID_DIM := Color(0.0, 0.0, 0.0, 0.18)
const PANEL_BG := Color(0.02, 0.025, 0.02, 0.72)

var battle_scene: BattleScene
var controller: BattleController
var view_offset := Vector2.ZERO
var view_zoom := 1.0
var fit_safe_rect := Rect2()

var _pointer_down := false
var _is_panning := false
var _user_adjusted_view := false
var _press_position := Vector2.ZERO
var _last_position := Vector2.ZERO
var _move_preview_costs: Dictionary = {}
var _move_contour_layers: Array[Dictionary] = []
var _move_preview_signature: Array = []
var _move_hover_cell := BattleHexGrid.INVALID_CELL
var _move_hover_path: Array[Vector2i] = []
var _movement_state_poll_elapsed := 0.0
var _move_preview_valid := false
var _card_target_preview_units: Array[BattleUnitState] = []
var _card_target_preview_valid := false
var _card_area_preview_cells: Array[Vector2i] = []
var _card_area_preview_valid := false
var _card_landing_preview_cells: Array[Vector2i] = []
var _card_landing_preview_valid := false
var inspected_enemy: BattleUnitState
var _camera_actor_signature: Array = []
var terrain_renderer: BattleTerrainRenderer3D
var effect_player: BattleEffectPlayer


func setup(scene: BattleScene, battle_controller: BattleController) -> void:
	battle_scene = scene
	controller = battle_controller
	if terrain_renderer == null:
		terrain_renderer = TerrainRenderer.new()
		add_child(terrain_renderer)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	if not mouse_exited.is_connected(_clear_movement_hover):
		mouse_exited.connect(_clear_movement_hover)
	call_deferred("_reset_view_to_fit")
	invalidate_preview_cache()
	queue_redraw()


func set_fit_safe_rect(value: Rect2) -> void:
	var control_rect := Rect2(Vector2.ZERO, size)
	var next_rect := value.intersection(control_rect)
	if next_rect.size.x <= 1.0 or next_rect.size.y <= 1.0:
		next_rect = control_rect
	if fit_safe_rect.is_equal_approx(next_rect):
		return
	fit_safe_rect = next_rect
	if not _user_adjusted_view:
		_reset_view_to_fit()
	else:
		# Overlay bounds govern the next navigation gesture; opening a detail
		# must not move a camera the player has already positioned.
		queue_redraw()


func invalidate_preview_cache() -> void:
	if terrain_renderer != null and controller != null:
		terrain_renderer.sync_state(controller.map_data, controller.surface_state, controller.battle_objects)
	# A scene refresh can invalidate before the non-MOVE process tick. Clear the
	# landing independently, so subsequent MOVE entry cannot revive that hover.
	if battle_scene == null or battle_scene.input_mode != BattleScene.InputMode.MOVE:
		_move_hover_cell = BattleHexGrid.INVALID_CELL
	_move_preview_costs.clear()
	_move_contour_layers.clear()
	_move_preview_signature.clear()
	_move_hover_path.clear()
	_move_preview_valid = false
	_card_target_preview_units.clear()
	_card_target_preview_valid = false
	_card_area_preview_cells.clear()
	_card_area_preview_valid = false
	_card_landing_preview_cells.clear()
	_card_landing_preview_valid = false


func _process(delta: float) -> void:
	if battle_scene == null or controller == null:
		return
	_ensure_active_unit_visible()
	if battle_scene.input_mode != BattleScene.InputMode.MOVE:
		if _move_preview_valid or not _move_contour_layers.is_empty():
			invalidate_preview_cache()
			_clear_movement_hover()
			queue_redraw()
		return
	_movement_state_poll_elapsed += delta
	if _movement_state_poll_elapsed >= MOVEMENT_STATE_POLL_INTERVAL:
		_movement_state_poll_elapsed = 0.0
		if _ensure_movement_preview():
			queue_redraw()


func _clear_movement_hover() -> void:
	_move_hover_cell = BattleHexGrid.INVALID_CELL
	_move_hover_path.clear()
	queue_redraw()


func _update_movement_hover(local_position: Vector2) -> void:
	if battle_scene == null or battle_scene.input_mode != BattleScene.InputMode.MOVE:
		return
	_ensure_movement_preview()
	var cell := controller.map_data.map_to_cell(screen_to_map(local_position))
	if cell == _move_hover_cell:
		return
	_move_hover_cell = cell
	_move_hover_path.clear()
	if _move_preview_costs.has(cell):
		_move_hover_path = controller.get_movement_path(controller.current_unit, cell)
	queue_redraw()


func screen_to_map(local_position: Vector2) -> Vector2:
	return TerrainRenderer.ground_transform(view_offset, view_zoom).affine_inverse() * local_position


func map_to_screen(map_position: Vector2) -> Vector2:
	return TerrainRenderer.ground_transform(view_offset, view_zoom) * map_position


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if not _user_adjusted_view:
			_reset_view_to_fit()
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			_zoom_at(event.position, CAMERA_ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / CAMERA_ZOOM_STEP)
		accept_event()
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return

	if event.pressed:
		_start_pointer(event.position)
	else:
		_finish_pointer(event.position)
	accept_event()


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if battle_scene != null and battle_scene.input_mode in [BattleScene.InputMode.CONSUMABLE_CELL, BattleScene.InputMode.CARD_TARGET, BattleScene.InputMode.CARD_LANDING]:
		queue_redraw()
	if not _pointer_down:
		_update_movement_hover(event.position)
		return

	_update_pointer_drag(event.position, event.relative)
	accept_event()


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.index != 0:
		return

	if event.pressed:
		_start_pointer(event.position)
	else:
		_finish_pointer(event.position)
	accept_event()


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if event.index != 0 or not _pointer_down:
		return

	_update_pointer_drag(event.position, event.relative)
	accept_event()


func _start_pointer(position: Vector2) -> void:
	_pointer_down = true
	_is_panning = false
	_press_position = position
	_last_position = position


func _finish_pointer(position: Vector2) -> void:
	if not _pointer_down:
		return

	var was_click := not _is_panning and position.distance_to(_press_position) < DRAG_THRESHOLD
	_pointer_down = false
	_is_panning = false
	if was_click and battle_scene != null:
		battle_scene.handle_map_click(_pick_map_position(position))


func _update_pointer_drag(position: Vector2, relative: Vector2) -> void:
	if not _is_panning and position.distance_to(_press_position) >= DRAG_THRESHOLD:
		_is_panning = true

	if _is_panning:
		var delta := relative
		if delta.length_squared() <= 0.001:
			delta = position - _last_position
		view_offset += delta
		_clamp_view_offset()
		_user_adjusted_view = true
		queue_redraw()

	_last_position = position


func _draw() -> void:
	if controller == null or controller.map_data == null:
		return

	terrain_renderer.set_view(size, view_offset, view_zoom)
	_draw_full_bleed_background()
	var warnings: Array[Dictionary] = []
	if controller.phase == BattleController.Phase.BATTLE:
		warnings = EnemyIntentPresentation.area_warnings(controller)
	_draw_map_space(warnings)
	_draw_screen_space_units()
	_draw_locked_targets(warnings)
	_draw_battle_objects()
	if effect_player != null:
		effect_player.draw_effects(self)
	_draw_screen_space_unit_labels()
	_draw_movement_labels()


func _draw_map_space(warnings: Array[Dictionary]) -> void:
	draw_set_transform_matrix(TerrainRenderer.ground_transform(view_offset, view_zoom))
	_draw_background()
	_draw_ground_effects()
	_draw_air_effects()
	_draw_element_markers()
	_draw_firefly_projections()
	_draw_static_zones()
	_draw_template_structures()
	_draw_enemy_area_warnings(warnings)
	_draw_target_preview()
	_draw_units()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_firefly_projections() -> void:
	for unit in controller.player_units:
		if not unit.is_druid() or not unit.is_alive():
			continue
		var runtime := unit.get_equipment_runtime_state(unit.character_state.weapon_equipment, false)
		if runtime == null:
			continue
		var points := DruidFirefly.positions(runtime)
		for index in points.size():
			var center := controller.map_data.cell_to_map(points[index])
			var color := Color("f5e394")
			draw_arc(center, 19, 0, TAU, 28, color, 2.0)
			for i in range(index + 1):
				draw_circle(center + Vector2(7 * i - 3.5 * index, -14), 3.5, color)


func _draw_full_bleed_background() -> void:
	draw_texture_rect(terrain_renderer.get_texture(), Rect2(Vector2.ZERO, size), false)


func _draw_background() -> void:
	for cell in controller.map_data.get_all_cells():
		var polygon := controller.map_data.get_cell_polygon(cell)
		draw_polyline(polygon + PackedVector2Array([polygon[0]]), Color(0.65, 0.71, 0.65, 0.20), 1.0 / view_zoom, true)


func _draw_static_zones() -> void:
	if controller.phase != BattleController.Phase.DEPLOYMENT:
		return
	for cell in controller.map_data.get_all_cells():
		if controller.map_data.is_player_deployment_cell(cell):
			_draw_hex_cell(cell, Color(0.15, 0.45, 0.8, 0.18), Color(0.25, 0.6, 0.95, 0.55))
		elif controller.map_data.is_enemy_spawn_cell(cell):
			_draw_hex_cell(cell, Color(0.85, 0.25, 0.18, 0.14), Color(0.9, 0.38, 0.25, 0.48))


func _draw_ground_effects() -> void:
	if controller == null or controller.surface_state == null:
		return
	for cell in controller.map_data.get_all_cells():
		var element := controller.surface_state.get_ground_effect(cell)
		if element == BattleSurfaceState.Element.NONE:
			continue
		var fill := BattleSurfaceState.color(element)
		_draw_hex_cell(cell, fill, fill.lightened(0.18))


func _draw_air_effects() -> void:
	if controller == null or controller.surface_state == null:
		return
	for cell in controller.map_data.get_all_cells():
		var element := controller.surface_state.get_air_effect(cell)
		if element == BattleSurfaceState.Element.NONE:
			continue
		var polygon := controller.map_data.get_cell_polygon(cell)
		var color := BattleSurfaceState.color(element)
		draw_colored_polygon(polygon, Color(color.r, color.g, color.b, color.a * 0.45))
		draw_dashed_line(
			polygon[0],
			polygon[3],
			color.lightened(0.25),
			2.0,
			6.0
		)


func _draw_element_markers() -> void:
	if controller == null or controller.surface_state == null:
		return
	for cell in controller.map_data.get_all_cells():
		var elements: Array[int] = controller.surface_state.get_readable_elements(cell)
		if elements.is_empty():
			continue
		var center := controller.map_data.cell_to_map(cell)
		var offset := Vector2(-18.0, -22.0)
		for index in range(elements.size()):
			var element := elements[index]
			var marker_center := center + offset + Vector2(float(index) * 12.0, 0.0)
			var color := BattleSurfaceState.color(element)
			draw_circle(marker_center, 5.0, Color(color.r, color.g, color.b, 0.96))
			draw_arc(marker_center, 5.0, 0.0, TAU, 16, Color(0.95, 0.95, 0.88, 0.9), 1.0)


func _draw_target_preview() -> void:
	if battle_scene == null:
		return

	var preview := battle_scene.get_map_preview_context()
	var input_mode := int(preview.get("input_mode", BattleScene.InputMode.NONE))
	match input_mode:
		BattleScene.InputMode.MOVE:
			_draw_move_preview()
		BattleScene.InputMode.BASIC_ATTACK_TARGET:
			_draw_basic_attack_preview()
		BattleScene.InputMode.CARD_TARGET:
			_draw_card_target_preview(preview)
		BattleScene.InputMode.CARD_LANDING:
			_draw_card_landing_preview(preview)
		BattleScene.InputMode.CONSUMABLE_CELL:
			_draw_consumable_preview()
		BattleScene.InputMode.EQUIPMENT_CELL:
			for point in preview.equipment_cells:
				_draw_hex_cell(point, LEGAL_FILL, LEGAL_STROKE)


func _draw_consumable_preview() -> void:
	var unit := controller.current_unit
	if unit == null:
		return
	for cell in controller.map_data.get_cells_in_range(unit.cell, 3):
		_draw_hex_cell(cell, LEGAL_FILL, LEGAL_STROKE)
	var hovered := controller.map_data.map_to_cell(screen_to_map(get_local_mouse_position()))
	if ConsumableBattleService.valid_target(controller, unit, hovered):
		for cell in controller.map_data.get_cells_in_range(hovered, 1):
			_draw_hex_cell(cell, Color(0.9, 0.35, 0.2, 0.25), Color(0.95, 0.55, 0.35, 0.8))


func _ensure_movement_preview() -> bool:
	var signature := _movement_state_signature()
	if _move_preview_valid and signature == _move_preview_signature:
		return false
	_move_preview_signature = signature
	_move_preview_costs = controller.get_movement_ap_costs(controller.current_unit)
	var unit := controller.current_unit
	_move_contour_layers = MovementContours.build_layers(
		controller.map_data,
		_move_preview_costs,
		unit.current_ap if unit != null else 0,
		unit.cell if unit != null else BattleHexGrid.INVALID_CELL
	)
	_move_preview_valid = true
	_move_hover_path.clear()
	if _move_preview_costs.has(_move_hover_cell):
		_move_hover_path = controller.get_movement_path(controller.current_unit, _move_hover_cell)
	return true


func _movement_state_signature() -> Array:
	var unit := controller.current_unit
	if unit == null or controller.map_data == null:
		return [null]
	var signature: Array = [
		unit.get_instance_id(), unit.cell, unit.current_ap, unit.is_deployed, unit.is_alive(),
		controller.phase, controller.turn_flow_state, controller.is_resolving_actions(),
		controller.resolution_state_notification_active, controller.internal_action_submission_depth,
		unit.can_start_voluntary_movement(),
		unit.can_use_action_category(CardEnums.ActionCategory.MOVE, {"controller": controller, "phase": "action"}),
		unit.is_flying(), controller.druid_element_rules.is_surface_protected(unit),
		controller.map_data.grid_columns, controller.map_data.grid_rows,
		controller.map_data.hex_size, controller.map_data.grid_origin,
	]
	var max_step_cost := 1
	for cell in controller.map_data.get_all_cells():
		var step_cost := controller.surface_state.get_movement_cost(cell) if controller.surface_state != null else 1
		max_step_cost = maxi(max_step_cost, step_cost)
		signature.append([cell, controller.targeting.is_unit_cell_clear(unit, cell, false), step_cost, controller.surface_state.stops_movement_on_entry(cell) if controller.surface_state != null else false])
	# Compare the rule's observable cost curve, including mutable equipment/runtime,
	# curse and status fields. This is cheap rule reading, never path searching.
	# A shortest nonnegative path uses at most all map cells once.
	for distance in range(1, controller.map_data.grid_columns * controller.map_data.grid_rows * max_step_cost + 1):
		signature.append(unit.get_move_ap_cost(distance, controller.config))
	return signature


func _draw_move_preview() -> void:
	_ensure_movement_preview()
	if not _move_contour_layers.is_empty():
		# Fill the cumulative region once, so nested budgets do not stack opacity.
		for cell in _move_contour_layers.back().cells:
			draw_colored_polygon(controller.map_data.get_cell_polygon(cell), Color(MOVE_BLUE, 0.055))
	var drawn_edges := {}
	for index in range(_move_contour_layers.size()):
		var color := MOVE_BLUE.lightened(float(index) * 0.08)
		for segment in _move_contour_layers[index].segments:
			for edge_index in range(segment.size() - 1):
				var a: Vector2 = segment[edge_index]
				var b: Vector2 = segment[edge_index + 1]
				var edge := [Vector2i((a * 100.0).round()), Vector2i((b * 100.0).round())]
				if drawn_edges.has(edge) or drawn_edges.has([edge[1], edge[0]]):
					continue
				drawn_edges[edge] = true
				draw_line(a, b, color, 1.6 / view_zoom, true)
	if _move_preview_costs.has(_move_hover_cell):
		_draw_opportunities(_move_hover_path)
		for index in range(1, _move_hover_path.size()):
			draw_dashed_line(
				controller.map_data.cell_to_map(_move_hover_path[index - 1]),
				controller.map_data.cell_to_map(_move_hover_path[index]),
				Color(0.88, 0.94, 0.98), 2.0 / view_zoom, 7.0 / view_zoom, true
			)
		_draw_hex_cell(_move_hover_cell, Color(MOVE_BLUE, 0.12), Color(0.9, 0.96, 1.0))
	elif controller.map_data.is_valid_cell(_move_hover_cell):
		var center := controller.map_data.cell_to_map(_move_hover_cell)
		var extent := 7.0 / view_zoom
		draw_line(center - Vector2(extent, extent), center + Vector2(extent, extent), Color(0.85, 0.43, 0.32), 2.0 / view_zoom, true)
		draw_line(center - Vector2(extent, -extent), center + Vector2(extent, -extent), Color(0.85, 0.43, 0.32), 2.0 / view_zoom, true)


func _draw_opportunities(path: Array[Vector2i]) -> void:
	var warned := {}
	var previous := controller.current_unit.cell
	for index in range(1, path.size()):
		var next := path[index]
		if BattlePathfinder.can_land(controller, controller.current_unit, next):
			for guard in OpportunityStatus.sources(controller, controller.current_unit, previous, next):
				if warned.has(guard.unit_id):
					continue
				warned[guard.unit_id] = true
				var warning := Color(1.0, 0.49, 0.16)
				_draw_hex_cell(previous, Color(warning, 0.32), warning)
				draw_dashed_line(controller.map_data.cell_to_map(guard.cell), controller.map_data.cell_to_map(previous), warning, 3.0 / view_zoom)
				_draw_hex_cell(guard.cell, Color(warning, 0.12), warning)
			previous = next


func _draw_movement_labels() -> void:
	if battle_scene == null or battle_scene.input_mode != BattleScene.InputMode.MOVE:
		return
	var font := get_theme_default_font()
	for label in _movement_label_layout(font):
		var rect: Rect2 = label.rect
		var anchor: Vector2 = label.anchor
		var attachment := Vector2(clampf(anchor.x, rect.position.x, rect.end.x), clampf(anchor.y, rect.position.y, rect.end.y))
		var leader := _clip_movement_label_edge(anchor, attachment, _get_fit_safe_rect())
		if leader.size() == 2:
			draw_line(leader[0], leader[1], label.color, 1.0, true)
		_draw_movement_label(font, rect.get_center(), label.text, label.color)


func _movement_label_layout(font: Font) -> Array[Dictionary]:
	# Presentation only: transform cached edges on each redraw. No path query,
	# gameplay mutation or camera-dependent contour geometry belongs here.
	var labels: Array[Dictionary] = []
	if battle_scene == null or battle_scene.input_mode != BattleScene.InputMode.MOVE or font == null:
		return labels
	var safe := _get_fit_safe_rect().grow(-4.0)
	var occupied := _movement_label_occluders(font)
	# Reserve the pointer's exact payment before placing the range thresholds.
	if controller.map_data.is_valid_cell(_move_hover_cell):
		var text := "%d AP" % int(_move_preview_costs[_move_hover_cell]) if _move_preview_costs.has(_move_hover_cell) else "无法移动"
		var anchor := map_to_screen(controller.map_data.cell_to_map(_move_hover_cell))
		var rect := _place_movement_label(anchor + Vector2(0, 30), _movement_label_size(font, text), safe, occupied)
		if rect.has_area():
			occupied.append(rect.grow(3))
			labels.append({"rect": rect, "anchor": anchor, "text": text, "hover": true, "color": Color(0.92, 0.96, 1.0)})
	var previous_edges := {}
	for layer in _move_contour_layers:
		var candidates: Array[Dictionary] = []
		for segment in layer.segments:
			for index in range(segment.size() - 1):
				var map_a: Vector2 = segment[index]
				var map_b: Vector2 = segment[index + 1]
				var key := [Vector2i((map_a * 100).round()), Vector2i((map_b * 100).round())]
				var shared := previous_edges.has(key) or previous_edges.has([key[1], key[0]])
				previous_edges[key] = true
				var visible := _clip_movement_label_edge(map_to_screen(map_a), map_to_screen(map_b), safe)
				if visible.size() == 2:
					for fraction in [0.5, 0.25, 0.75]:
						candidates.append({"anchor": visible[0].lerp(visible[1], fraction), "shared": shared})
		# Prefer a boundary unique to this threshold; shared map-edge segments
		# remain a fallback when they are the only part of a layer in view.
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a.shared != b.shared:
				return not a.shared
			return a.anchor.y < b.anchor.y)
		var text := "%d AP" % int(layer.ap_cost)
		for candidate in candidates:
			var anchor: Vector2 = candidate.anchor
			var rect := _place_movement_label(anchor, _movement_label_size(font, text), safe, occupied)
			if not rect.has_area():
				continue
			occupied.append(rect.grow(3))
			labels.append({"rect": rect, "anchor": anchor, "text": text, "ap_cost": int(layer.ap_cost), "hover": false, "color": MOVE_BLUE})
			break
	return labels


func _movement_label_occluders(font: Font) -> Array[Rect2]:
	return BattleTokenLabels.new(self, font).occupied


func _movement_label_size(font: Font, text: String) -> Vector2:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 13) + Vector2(12, 6)


func _place_movement_label(anchor: Vector2, extent: Vector2, safe: Rect2, occupied: Array[Rect2]) -> Rect2:
	if extent.x > safe.size.x or extent.y > safe.size.y:
		return Rect2()
	var half := extent * 0.5
	var center := Vector2(clampf(anchor.x, safe.position.x + half.x, safe.end.x - half.x), clampf(anchor.y, safe.position.y + half.y, safe.end.y - half.y))
	for distance in [0.0, 26.0, 52.0, 78.0]:
		for direction in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2(1, -1).normalized(), Vector2(-1, -1).normalized(), Vector2(1, 1).normalized(), Vector2(-1, 1).normalized()]:
			var rect := Rect2(center + direction * distance - half, extent)
			if not safe.encloses(rect):
				continue
			var overlaps := false
			for other in occupied:
				if rect.intersects(other):
					overlaps = true
					break
			if not overlaps:
				return rect
	return Rect2()


func _clip_movement_label_edge(a: Vector2, b: Vector2, rect: Rect2) -> PackedVector2Array:
	# Clip to the unobscured rectangle before choosing a boundary anchor.
	var delta := b - a
	var enter := 0.0
	var leave := 1.0
	for axis in range(2):
		if absf(delta[axis]) < 0.0001:
			if a[axis] < rect.position[axis] or a[axis] > rect.end[axis]:
				return PackedVector2Array()
			continue
		var first := (rect.position[axis] - a[axis]) / delta[axis]
		var last := (rect.end[axis] - a[axis]) / delta[axis]
		enter = maxf(enter, minf(first, last))
		leave = minf(leave, maxf(first, last))
		if enter > leave:
			return PackedVector2Array()
	return PackedVector2Array([a + delta * enter, a + delta * leave])


func _draw_movement_label(font: Font, center: Vector2, text: String, color: Color) -> void:
	var extent := _movement_label_size(font, text)
	var rect := Rect2(center - extent * 0.5, extent)
	draw_rect(rect, Color(0.08, 0.12, 0.15, 0.93))
	draw_string(font, rect.position + Vector2(6, rect.size.y - 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)


func _draw_basic_attack_preview() -> void:
	var unit := controller.current_unit
	if unit == null:
		return

	var equipment_slot := str(battle_scene.pending_equipment_slot)
	var profile := unit.build_strike_profile_object(equipment_slot)
	for cell in controller.map_data.get_all_cells():
		var attack_range := controller.get_effective_attack_range_at_cell(unit, cell, equipment_slot)
		if BattleAttackCoverage.contains_cell(controller, unit, cell, {"equipment_slot": equipment_slot, "range": attack_range}) \
				and (not AttackComponentRules.needs_sight(CardEnums.AttackMode.UNRESTRICTED, profile.primary_range_type, unit) \
				or controller.targeting.has_line_of_sight(unit.cell, cell)):
			_draw_hex_cell(cell, LEGAL_FILL, LEGAL_STROKE)
	for target in controller.get_opposing_units(unit):
		if unit.get_range_distance_to(target, {"equipment_slot": equipment_slot}) <= controller.get_effective_attack_range_against(unit, target, equipment_slot) \
				and (not AttackComponentRules.needs_sight(CardEnums.AttackMode.UNRESTRICTED, profile.primary_range_type, unit) \
				or controller.targeting.has_line_of_sight_between_units(unit, target)):
			_draw_target_marker(target)
	for battle_object in controller.battle_objects:
		if battle_object == null or not battle_object.is_targetable():
			continue
		var attack_range := controller.get_effective_attack_range_at_cell(
			unit,
			battle_object.cell,
			equipment_slot
		)
		if BattleAttackCoverage.contains_cell(controller, unit, battle_object.cell, {"equipment_slot": equipment_slot, "range": attack_range}):
			if not AttackComponentRules.needs_sight(CardEnums.AttackMode.UNRESTRICTED, profile.primary_range_type, unit) \
					or controller.targeting.has_line_of_sight(unit.cell, battle_object.cell):
				_draw_object_target_marker(battle_object)


func _draw_card_target_preview(preview: Dictionary) -> void:
	var unit := controller.current_unit
	var card: CardData = preview.get("pending_card") as CardData
	if unit == null or card == null or card.is_movement_blocked_for(unit, preview.get("pending_extra_context", {})):
		return

	var play_mode := int(preview.get("pending_play_mode", CardEnums.CardPlayMode.NORMAL))
	var equipment_slot := str(preview.get("pending_equipment_slot", ""))
	var target_type := int(preview.get("pending_target_type", CardEnums.TargetType.NONE))
	var raw_extra_context: Variant = preview.get("pending_extra_context", {})
	var extra_context: Dictionary = raw_extra_context if raw_extra_context is Dictionary else {}

	if target_type == CardEnums.TargetType.SINGLE:
		var card_range := card.get_effective_range(unit, equipment_slot, extra_context.merged({"play_mode": play_mode}))
		var effect_context := _build_effect_preview_context(unit, card, equipment_slot, play_mode, extra_context)
		# 范围底色与目标校验使用同一几何约定，法术面和冲锋半径不受出发点武器修正。
		if card.effect != null and card.effect.uses_weapon_target_geometry(effect_context) \
				and not card.effect.validates_target_geometry(effect_context):
			var profile := unit.build_strike_profile_object(equipment_slot)
			var targetless_weapon_range := unit.get_attack_range(equipment_slot, {"controller": controller})
			for cell in controller.map_data.get_all_cells():
				var effective_range := card_range + controller.get_effective_attack_range_at_cell(unit, cell, equipment_slot) - targetless_weapon_range
				if card.effect is RangerHuntMomentCardEffect and profile.primary_range_type == EquipmentData.WeaponRangeType.RANGED:
					effective_range = controller.get_effective_attack_range_at_cell(unit, cell, equipment_slot) + 2
				if BattleAttackCoverage.contains_cell(controller, unit, cell, {"card": card, "equipment_slot": equipment_slot, "range": effective_range}):
					_draw_hex_cell(cell, LEGAL_FILL, LEGAL_STROKE)
		else:
			_draw_range_cells(unit.cell, card_range, false)
		if not _card_target_preview_valid:
			for target in controller.get_units_by_filter(unit, BattleController.UnitFilter.ALL):
				if controller.can_preview_card_targets(unit, card, [target], equipment_slot, play_mode, extra_context):
					_card_target_preview_units.append(target)
			_card_target_preview_valid = true
		for target in _card_target_preview_units:
			_draw_target_marker(target)
		if card.can_target_objects():
			for battle_object in controller.battle_objects:
				if battle_object != null and battle_object.is_targetable() \
						and controller.can_preview_card_targets(
							unit,
							card,
							[battle_object],
							equipment_slot,
							play_mode,
							extra_context
						):
					_draw_object_target_marker(battle_object)
	elif target_type == CardEnums.TargetType.AREA:
		_draw_area_card_preview(unit, card, equipment_slot, play_mode, extra_context)


func _draw_area_card_preview(unit: BattleUnitState, card: CardData, equipment_slot: String, play_mode: int, extra_context: Dictionary) -> void:
	if not _card_area_preview_valid:
		var context := _build_effect_preview_context(unit, card, equipment_slot, play_mode, extra_context)
		if card.effect != null and card.effect.provides_area_target_cells():
			_card_area_preview_cells = card.effect.get_area_target_cells(context)
		else:
			for cell in controller.map_data.get_all_cells():
				if controller.can_preview_card_targets(unit, card, [cell], equipment_slot, play_mode, extra_context):
					_card_area_preview_cells.append(cell)
		_card_area_preview_valid = true
	for cell in _card_area_preview_cells:
		_draw_hex_cell(cell, LEGAL_FILL, LEGAL_STROKE)
	var hovered := controller.map_data.map_to_cell(screen_to_map(get_local_mouse_position()))
	if card.effect != null and _card_area_preview_cells.has(hovered):
		var info := _build_effect_preview_context(unit, card, equipment_slot, play_mode, extra_context)
		if card.has_card_tag(CardEnums.CardTag.MOVE, info):
			_draw_opportunities(BattleCardPathMovement.query_path(controller, unit, unit.cell, hovered, 999))
		for point in card.effect.preview_affected_cells(info, hovered):
			_draw_hex_cell(point, Color(0.9, 0.35, 0.2, 0.25), Color(0.95, 0.55, 0.35, 0.8))


func _draw_card_landing_preview(preview: Dictionary) -> void:
	var unit := controller.current_unit
	var card: CardData = preview.get("pending_card") as CardData
	var target: BattleUnitState = preview.get("pending_unit_target") as BattleUnitState
	if unit == null or card == null or target == null or card.is_movement_blocked_for(unit, preview.get("pending_extra_context", {})):
		return
	var equipment_slot := str(preview.get("pending_equipment_slot", ""))
	var play_mode := int(preview.get("pending_play_mode", CardEnums.CardPlayMode.NORMAL))
	var raw_context: Variant = preview.get("pending_extra_context", {})
	var extra_context: Dictionary = (raw_context as Dictionary).duplicate() if raw_context is Dictionary else {}
	if not _card_landing_preview_valid:
		var context := _build_effect_preview_context(unit, card, equipment_slot, play_mode, extra_context)
		if card.effect != null and card.effect.requires_landing_choice(context):
			_card_landing_preview_cells = card.effect.get_landing_target_cells(context, [target])
		else:
			for cell in controller.map_data.get_all_cells():
				extra_context["landing_cell"] = cell
				if controller.can_preview_card_targets(unit, card, [target], equipment_slot, play_mode, extra_context):
					_card_landing_preview_cells.append(cell)
		_card_landing_preview_valid = true
	for cell in _card_landing_preview_cells:
		_draw_hex_cell(cell, LEGAL_FILL, LEGAL_STROKE)
	var hovered := controller.map_data.map_to_cell(screen_to_map(get_local_mouse_position()))
	if _card_landing_preview_cells.has(hovered):
		var info := _build_effect_preview_context(unit, card, equipment_slot, play_mode, extra_context)
		if card.has_card_tag(CardEnums.CardTag.CHARGE | CardEnums.CardTag.MOVE, info):
			_draw_opportunities(BattleCardPathMovement.query_path(controller, unit, unit.cell, hovered, 999))


func _build_effect_preview_context(unit: BattleUnitState, card: CardData, equipment_slot: String, play_mode: int, extra_context: Dictionary) -> Dictionary:
	var context := extra_context.duplicate()
	context["controller"] = controller
	context["user"] = unit
	context["card"] = card
	context["equipment_slot"] = equipment_slot
	context["play_mode"] = play_mode
	if not context.has("druid_orientation"):
		context["druid_orientation"] = unit.get_druid_card_orientation(card)
	return context


func _draw_target_marker(unit: BattleUnitState) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var center := map_to_screen(unit.position)
	var radius := _display_token_radius(unit) * view_zoom + 8.0
	draw_circle(center, radius, LEGAL_FILL)
	draw_arc(center, radius, 0.0, TAU, 48, LEGAL_STROKE, 3.0)
	draw_set_transform_matrix(TerrainRenderer.ground_transform(view_offset, view_zoom))


func _draw_object_target_marker(battle_object: BattleObjectState) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var bounds := terrain_renderer.object_screen_bounds(battle_object).grow(4.0)
	draw_rect(bounds, LEGAL_FILL)
	draw_rect(bounds, LEGAL_STROKE, false, 2.0)
	draw_set_transform_matrix(TerrainRenderer.ground_transform(view_offset, view_zoom))


func _draw_battle_objects() -> void:
	# Model bodies are 3D; health and target feedback stay crisp in screen space.
	for battle_object in controller.battle_objects:
		if battle_object == null or not battle_object.is_active():
			continue
		var center := map_to_screen(controller.map_data.cell_to_map(battle_object.cell))
		if battle_object.definition.kind == BattleObjectDefinition.Kind.TRIPWIRE_TRAP:
			draw_line(center, map_to_screen(controller.map_data.cell_to_map(battle_object.trap_endpoint)), Color(0.95, 0.72, 0.3), 3.0)
		if battle_object.definition.kind in [BattleObjectDefinition.Kind.TRIPWIRE_TRAP, BattleObjectDefinition.Kind.SHOCK_TRAP]:
			continue
		var width := clampf(40.0 * view_zoom, 28.0, 60.0)
		var bar_rect := Rect2(center + Vector2(-width * 0.5, 15.0), Vector2(width, 4.0))
		draw_rect(bar_rect.grow(1), Color(0.05, 0.07, 0.07, 0.95))
		draw_rect(Rect2(bar_rect.position, Vector2(width * battle_object.get_health_ratio(), 4.0)), Color(0.48, 0.73, 0.50))


func _draw_enemy_area_warnings(warnings: Array[Dictionary]) -> void:
	# 固定区域先画实线，再叠黄色虚线。边界重合时，虚线间隙仍能看见红线。
	for tracking in [false, true]:
		for warning in warnings:
			if warning.get("tracking", false) != tracking:
				continue
			var color := Color("ffda59") if tracking else Color("f2564b")
			if warning.get("conditional", false):
				color = Color("ed8e36")
			var arrows: Dictionary = warning.get("arrows", {})
			for origin in arrows:
				var from := controller.map_data.cell_to_map(origin)
				var to := controller.map_data.cell_to_map(arrows[origin])
				draw_line(from, to, color, 3.0)
				for side in [-1, 1]:
					draw_line(to, to + (from - to).normalized().rotated(side * 0.5) * 12.0, color, 3.0)
			var cells: Array[Vector2i] = warning.cells
			for cell in cells:
				draw_colored_polygon(controller.map_data.get_cell_polygon(cell), Color(color, 0.14))
			for edge in MovementContours.boundary_segments(controller.map_data, cells):
				if tracking:
					for i in range(1, edge.size()):
						draw_dashed_line(edge[i - 1], edge[i], color, 2.5 / view_zoom, 6.0 / view_zoom)
				else:
					draw_polyline(edge, color, 3.0 / view_zoom, true)
			if not tracking and cells.has(warning.center):
				var center := controller.map_data.cell_to_map(warning.center)
				draw_line(center - Vector2(12, 0), center + Vector2(12, 0), color, 2.0)
				draw_line(center - Vector2(0, 12), center + Vector2(0, 12), color, 2.0)


## 覆盖区在头像下，点名标记在头像上，两者共享同一次读取的公开预警。
func _draw_locked_targets(warnings: Array[Dictionary]) -> void:
	var gold := Color("ffda59")
	for warning in warnings:
		var target := warning.get("target") as BattleUnitState
		if target == null:
			continue
		var center := map_to_screen(target.position)
		var radius := _display_token_radius(target) * view_zoom + 4.0
		draw_arc(center, radius, 0.0, TAU, 48, gold, 2.0, true)
		var tip := center - Vector2(0, radius + 2)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-6, -8), tip + Vector2(6, -8)]), gold)


func _draw_units() -> void:
	for unit in controller.units:
		if not unit.is_deployed or not unit.is_alive():
			continue
		var color := Color(0.45, 0.67, 0.79)
		if unit.faction == BattleUnitState.Faction.ENEMY:
			color = Color(0.78, 0.38, 0.3)
		var occupied := unit.get_occupied_cells()
		if occupied.size() > 1:
			for cell in occupied:
				draw_colored_polygon(controller.map_data.get_cell_polygon(cell), Color(color, 0.13))
			for segment in MovementContours.boundary_segments(controller.map_data, occupied):
				draw_polyline(segment, color, 2.0 / view_zoom, true)
			for cell in occupied:
				if cell != unit.cell:
					var center := controller.map_data.cell_to_map(cell)
					draw_circle(center, 4.0 / view_zoom, color)
		# The current operation owns the tactical overlay intensity.
		if unit == controller.current_unit and (battle_scene == null or battle_scene.input_mode == BattleScene.InputMode.NONE):
			for coverage_cell in BattleAttackCoverage.get_cells(controller, unit):
				_draw_hex_cell(coverage_cell, Color.TRANSPARENT, Color(color.r, color.g, color.b, 0.24))
			for origin in unit.get_alternate_range_origins({"controller": controller}):
				_draw_range_cells(origin, unit.get_attack_range(), false, Color(color.r, color.g, color.b, 0.18))


func _draw_screen_space_units() -> void:
	# Portraits intentionally remain foreground tokens, including behind tall cover.
	for unit in controller.units:
		if not unit.is_deployed or not unit.is_alive():
			continue
		var color := Color(0.78, 0.38, 0.3) if unit.faction == BattleUnitState.Faction.ENEMY else Color(0.45, 0.67, 0.79)
		UnitPortraitToken.draw_token(self, unit, map_to_screen(unit.position),
			_display_token_radius(unit) * view_zoom, color, unit == controller.current_unit, unit == inspected_enemy)


func _draw_range_cells(origin_cell: Vector2i, cell_range: int, require_clear: bool, stroke: Color = LEGAL_STROKE) -> void:
	for cell in controller.map_data.get_cells_in_range(origin_cell, cell_range):
		if cell == origin_cell:
			continue
		if require_clear and not controller.targeting.is_unit_cell_clear(controller.current_unit, cell, false):
			continue
		_draw_hex_cell(cell, LEGAL_FILL, stroke)


func _draw_hex_cell(cell: Vector2i, fill: Color, stroke: Color) -> void:
	var polygon := controller.map_data.get_cell_polygon(cell)
	draw_colored_polygon(polygon, fill)
	draw_polyline(polygon + PackedVector2Array([polygon[0]]), stroke, 1.5, true)


func _display_token_radius(unit: BattleUnitState) -> float:
	# Keep portrait identity readable at the minimum supported viewport.
	# Cell occupation and targeting continue to use the unit's actual geometry.
	var scale_factor := 1.35 if unit.get_status("consumable_giant") != null else (0.75 if unit.get_status("consumable_small") != null else 1.0)
	return maxf(unit.token_radius,20.0 / maxf(view_zoom,0.01)) * scale_factor


func _draw_screen_space_unit_labels() -> void:
	var font := get_theme_default_font()
	if font == null:
		return

	var layout := BattleTokenLabels.new(self, font)
	for entry in layout.labels:
		if not entry.shifted:
			continue
		var origin: Vector2 = entry.origin
		var rect: Rect2 = entry.rect
		var end := origin.clamp(rect.position, rect.end)
		var start := origin + origin.direction_to(end) * float(entry.radius)
		draw_line(start, end, Color("141a1d"), 3.0, true)
		draw_line(start, end, Color("ebd9a3"), 1.0, true)
	for entry in layout.labels:
		if entry.intent.is_empty():
			_draw_unit_label(entry.unit, font, entry.rect)
		else:
			_draw_enemy_intent_badge(entry.intent, font, entry.rect)


func _enemy_intent_presentation(unit: BattleUnitState, font: Font) -> Dictionary:
	if unit.faction != BattleUnitState.Faction.ENEMY or unit.enemy_state == null or unit.enemy_state.intent_plan == null:
		return {}
	var text := "潜行中" if unit.is_stealthed() else unit.enemy_state.intent_plan.get_compact_execution_display()
	while font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > 118 and text.length() > 2:
		text = text.left(text.length() - 2) + "…"
	var panel_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 12) + Vector2(14.0, 7.0)
	var target: Variant = EnemyTargetSelectionService.first_threat(controller, unit)
	var threat := ""
	if target != null:
		threat = "仇恨  " + str(target.get_display_name())
		panel_size.x = maxf(panel_size.x, font.get_string_size(threat, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 14)
		panel_size.y += 16
	var offset := _display_token_radius(unit) * view_zoom + 8.0
	var center := map_to_screen(unit.position) + Vector2(offset, -panel_size.y * 0.5)
	if center.x + panel_size.x > size.x:
		center.x -= 2.0 * offset + panel_size.x
	return {"text": text, "threat": threat, "rect": Rect2(center, panel_size)}


func _draw_enemy_intent_badge(presentation: Dictionary, font: Font, rect: Rect2) -> void:
	draw_rect(rect, Color(0.1, 0.12, 0.13, 0.94), true)
	draw_rect(rect, Color(0.58, 0.43, 0.32, 0.85), false, 1.0)
	if not presentation.threat.is_empty():
		draw_string(font, rect.position + Vector2(7, rect.size.y - 5), presentation.threat, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("a9d6ec"))
	var first_line := rect.size.y - 4.0 - (16.0 if not presentation.threat.is_empty() else 0.0)
	draw_string(font, rect.position + Vector2(7.0, first_line), presentation.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(0.98, 0.89, 0.72, 1.0))


func _unit_label_text(unit: BattleUnitState) -> String:
	var hp := "%d/%d" % [unit.get_current_health(), unit.get_max_health()]
	return hp if unit.uses_enemy_moves() else hp + " · %d牌" % unit.hand.size()


func _unit_label_rect(unit: BattleUnitState, font: Font) -> Rect2:
	var label_position := map_to_screen(unit.position) + Vector2(0.0, _display_token_radius(unit) * view_zoom + 8.0)
	var text := _unit_label_text(unit)
	var panel_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, 12) + Vector2(14.0, 8.0)
	return Rect2(label_position - Vector2(panel_size.x * 0.5, 0.0), panel_size)


func _draw_unit_label(unit: BattleUnitState, font: Font, panel_rect: Rect2) -> void:
	var text := _unit_label_text(unit)
	var hp_ratio := 0.0
	if unit.get_max_health() > 0:
		hp_ratio = clampf(float(unit.get_current_health()) / float(unit.get_max_health()), 0.0, 1.0)

	draw_rect(panel_rect, PANEL_BG, true)
	draw_rect(Rect2(panel_rect.position, Vector2(panel_rect.size.x * hp_ratio, 3.0)), Color(0.35, 0.95, 0.45, 0.95), true)
	draw_rect(panel_rect, Color(0.08, 0.1, 0.08, 0.95), false, 1.0)
	draw_string(font, panel_rect.position + Vector2(7.0, panel_rect.size.y - 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(0.95, 0.96, 0.86, 1.0))


func _reset_view_to_fit() -> void:
	if controller == null or controller.map_data == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var bounds := TerrainRenderer.projected_map_bounds(controller.map_data)
	var safe := _get_fit_safe_rect()
	view_zoom = _cover_zoom() * CAMERA_DEFAULT_COVER_RATIO
	view_offset = safe.position + (safe.size - bounds.size * view_zoom) * 0.5 - bounds.position * view_zoom
	_clamp_view_offset()
	_camera_actor_signature.clear()
	_ensure_active_unit_visible()
	queue_redraw()


func _cover_zoom() -> float:
	if controller == null or controller.map_data == null:
		return 1.0
	var extent := TerrainRenderer.projected_map_bounds(controller.map_data).size
	var safe := _get_fit_safe_rect()
	return minf(safe.size.x / maxf(extent.x, 1.0), safe.size.y / maxf(extent.y, 1.0))


func _zoom_at(cursor: Vector2, factor: float) -> void:
	var anchor := screen_to_map(cursor)
	var cover := _cover_zoom()
	view_zoom = clampf(view_zoom * factor,cover * CAMERA_MIN_COVER_RATIO,cover * CAMERA_MAX_COVER_RATIO)
	view_offset = cursor - TerrainRenderer.ground_transform(Vector2.ZERO, view_zoom) * anchor
	_clamp_view_offset()
	_user_adjusted_view = true
	_clear_movement_hover()
	_update_movement_hover(cursor)
	queue_redraw()


func _ensure_active_unit_visible() -> void:
	var unit := controller.current_unit
	if unit == null or not unit.is_deployed or not unit.is_alive():
		return
	var signature: Array = [unit.get_instance_id(),unit.cell]
	if signature == _camera_actor_signature:
		return
	_camera_actor_signature = signature
	var margin := maxf(CAMERA_ACTOR_MARGIN,_display_token_radius(unit) * view_zoom + 36.0)
	var safe := _get_fit_safe_rect().grow(-margin)
	var position := map_to_screen(unit.position)
	var visible_position := Vector2(clampf(position.x,safe.position.x + 1.0,safe.end.x - 1.0),
		clampf(position.y,safe.position.y + 1.0,safe.end.y - 1.0))
	if position.is_equal_approx(visible_position):
		return
	view_offset += visible_position - position
	_clamp_view_offset()
	queue_redraw()


func _clamp_view_offset() -> void:
	if controller == null or controller.map_data == null:
		return

	var safe_rect := _get_fit_safe_rect()
	var bounds := TerrainRenderer.projected_map_bounds(controller.map_data)
	var map_screen_size := bounds.size * view_zoom
	var visual_origin := view_offset + bounds.position * view_zoom
	var keep_visible_margin := minf(120.0, minf(safe_rect.size.x, safe_rect.size.y) * 0.25)
	if map_screen_size.x <= safe_rect.size.x:
		var center_x := safe_rect.position.x + (safe_rect.size.x - map_screen_size.x) * 0.5
		visual_origin.x = clampf(visual_origin.x, center_x - keep_visible_margin, center_x + keep_visible_margin)
	else:
		visual_origin.x = clampf(
			visual_origin.x,
			safe_rect.end.x - map_screen_size.x - keep_visible_margin,
			safe_rect.position.x + keep_visible_margin
		)

	if map_screen_size.y <= safe_rect.size.y:
		var center_y := safe_rect.position.y + (safe_rect.size.y - map_screen_size.y) * 0.5
		visual_origin.y = clampf(visual_origin.y, center_y - keep_visible_margin, center_y + keep_visible_margin)
	else:
		visual_origin.y = clampf(
			visual_origin.y,
			safe_rect.end.y - map_screen_size.y - keep_visible_margin,
			safe_rect.position.y + keep_visible_margin
		)

	view_offset = visual_origin - bounds.position * view_zoom


func _get_fit_safe_rect() -> Rect2:
	if fit_safe_rect.size.x > 1.0 and fit_safe_rect.size.y > 1.0:
		return fit_safe_rect
	return Rect2(Vector2.ZERO, size)


func _get_tooltip(at_position: Vector2) -> String:
	if controller == null or controller.map_data == null:
		return ""
	var cell := controller.map_data.map_to_cell(_pick_map_position(at_position, true))
	return controller.get_cell_detail_text(cell)


# Irregular art never shrinks the blocked footprint used by shared grid rules.
func _draw_template_structures() -> void:
	var map := controller.map_data
	for cell in map.get_layout_cells():
		var kind := map.get_cell_kind(cell)
		if kind not in [BattleMapData.CellKind.SOLID, BattleMapData.CellKind.GAP]:
			continue
		var polygon := map.get_cell_polygon(cell)
		var color := Color(0.68, 0.64, 0.52, 0.46) if kind == BattleMapData.CellKind.SOLID else Color(0.40, 0.51, 0.54, 0.60)
		draw_polyline(polygon + PackedVector2Array([polygon[0]]), color, 1.0 / view_zoom, true)


func _pick_map_position(local_position: Vector2, inspecting := false) -> Vector2:
	var ground := screen_to_map(local_position)
	if controller == null or battle_scene == null:
		return ground
	var mode := battle_scene.input_mode
	var pick_bodies := inspecting or mode in [BattleScene.InputMode.NONE,
		BattleScene.InputMode.BASIC_ATTACK_TARGET, BattleScene.InputMode.CURSE_TARGET]
	if mode == BattleScene.InputMode.CARD_TARGET:
		var preview := battle_scene.get_map_preview_context()
		# A card may ask for a ground cell before its eventual SINGLE target
		# (e.g. invocation's surface + strike). Preserve that staged selection.
		pick_bodies = inspecting or (not bool(preview.pending_extra_context.get("preplay_cell_pending", false)) \
			and int(preview.pending_target_type) == CardEnums.TargetType.SINGLE)
	if not pick_bodies or (controller.phase == BattleController.Phase.DEPLOYMENT and not inspecting):
		return ground
	# Match the 2D portrait silhouette before testing a raised object body. Area,
	# landing and movement selections always use the ground plane instead.
	var nearest: BattleUnitState
	var nearest_distance := INF
	for unit in controller.units:
		if not unit.is_deployed or not unit.is_alive():
			continue
		var distance := local_position.distance_to(map_to_screen(unit.position))
		if distance <= _display_token_radius(unit) * view_zoom + 3.0 and distance < nearest_distance:
			nearest = unit
			nearest_distance = distance
	if nearest != null:
		return controller.map_data.cell_to_map(nearest.cell)
	terrain_renderer.set_view(size, view_offset, view_zoom)
	var nearest_object: BattleObjectState
	var depth := -INF
	for object in controller.battle_objects:
		if object == null or not object.is_active():
			continue
		if terrain_renderer.object_screen_bounds(object).grow(2).has_point(local_position):
			var center := controller.map_data.cell_to_map(object.cell)
			if center.y > depth:
				depth = center.y
				nearest_object = object
	return controller.map_data.cell_to_map(nearest_object.cell) if nearest_object != null else ground
