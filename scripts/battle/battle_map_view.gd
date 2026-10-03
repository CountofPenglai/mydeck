extends Control
class_name BattleMapView

const BattleSurfaceState = preload("res://scripts/battle/battle_surface_state.gd")
const BattleHexGrid = preload("res://scripts/battle/battle_hex_grid.gd")
const MovementContours = preload("res://scripts/battle/ui/movement_contours.gd")
const UnitPortraitToken = preload("res://scripts/battle/ui/unit_portrait_token.gd")
const MOVE_BLUE := Color(0.48, 0.72, 0.9, 0.95)
const MOVEMENT_STATE_POLL_INTERVAL := 0.15

const DRAG_THRESHOLD := 8.0
const CAMERA_ZOOM_STEP := 1.12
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


func setup(scene: BattleScene, battle_controller: BattleController) -> void:
	battle_scene = scene
	controller = battle_controller
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	if not mouse_exited.is_connected(_clear_movement_hover):
		mouse_exited.connect(_clear_movement_hover)
	if not mouse_exited.is_connected(scene.handle_map_hover_exit):
		mouse_exited.connect(scene.handle_map_hover_exit)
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
	return (local_position - view_offset) / view_zoom


func map_to_screen(map_position: Vector2) -> Vector2:
	return map_position * view_zoom + view_offset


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
	if not _pointer_down:
		_update_movement_hover(event.position)
		if battle_scene != null:
			battle_scene.handle_map_hover(screen_to_map(event.position))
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
		battle_scene.handle_map_click(screen_to_map(position))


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

	_draw_full_bleed_background()
	_draw_map_space()
	_draw_screen_space_unit_labels()
	_draw_movement_labels()


func _draw_map_space() -> void:
	draw_set_transform(view_offset, 0.0, Vector2(view_zoom, view_zoom))
	_draw_background()
	_draw_terrain_layers()
	_draw_ground_effects()
	_draw_air_effects()
	_draw_element_markers()
	_draw_static_zones()
	_draw_target_preview()
	_draw_battle_objects()
	_draw_units()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_full_bleed_background() -> void:
	var texture := controller.map_data.background_texture
	if texture == null:
		draw_rect(Rect2(Vector2.ZERO,size), BattleTheme.SLATE)
		return
	var texture_size := texture.get_size()
	var cover := maxf(size.x / texture_size.x,size.y / texture_size.y)
	var covered_size := texture_size * cover
	draw_texture_rect(texture,Rect2((size - covered_size) * 0.5,covered_size),false)


func _draw_background() -> void:
	var map_rect := Rect2(Vector2.ZERO, controller.map_data.map_size)
	if controller.map_data.background_texture != null:
		draw_texture_rect(controller.map_data.background_texture, map_rect, false)
	else:
		draw_rect(map_rect, Color(0.105, 0.12, 0.12, 1), true)

	for cell in controller.map_data.get_all_cells():
		var polygon := controller.map_data.get_cell_polygon(cell)
		draw_polyline(polygon + PackedVector2Array([polygon[0]]), Color(0.7, 0.74, 0.7, 0.34), 1.0, true)


func _draw_static_zones() -> void:
	if controller.phase != BattleController.Phase.DEPLOYMENT:
		return
	for cell in controller.map_data.get_all_cells():
		if controller.map_data.is_player_deployment_cell(cell):
			_draw_hex_cell(cell, Color(0.15, 0.45, 0.8, 0.18), Color(0.25, 0.6, 0.95, 0.55))
		elif controller.map_data.is_enemy_spawn_cell(cell):
			_draw_hex_cell(cell, Color(0.85, 0.25, 0.18, 0.14), Color(0.9, 0.38, 0.25, 0.48))


func _draw_terrain_layers() -> void:
	if controller == null or controller.surface_state == null:
		return
	for cell in controller.map_data.get_all_cells():
		var terrain := controller.surface_state.get_terrain(cell)
		if terrain == BattleSurfaceState.Terrain.NONE:
			continue
		var fill := BattleSurfaceState.terrain_color(terrain)
		_draw_hex_cell(cell, fill, fill.lightened(0.24))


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


func _draw_movement_labels() -> void:
	if battle_scene == null or battle_scene.input_mode != BattleScene.InputMode.MOVE:
		return
	var font := get_theme_default_font()
	var occupied: Array[Rect2] = []
	for unit in controller.units:
		if unit.is_deployed and unit.is_alive():
			var center := map_to_screen(unit.position)
			occupied.append(Rect2(center - Vector2(65, 65), Vector2(130, 125)))
	for layer in _move_contour_layers:
		var position := map_to_screen(layer.label_position) + Vector2(0, -8)
		position = _place_movement_label(position, occupied)
		_draw_movement_label(font, position, "%d AP" % layer.ap_cost, MOVE_BLUE)
	if controller.map_data.is_valid_cell(_move_hover_cell):
		var text := "%d AP" % int(_move_preview_costs[_move_hover_cell]) if _move_preview_costs.has(_move_hover_cell) else "无法移动"
		var position := map_to_screen(controller.map_data.cell_to_map(_move_hover_cell)) + Vector2(0, 30)
		_draw_movement_label(font, _place_movement_label(position, occupied), text, Color(0.92, 0.96, 1.0))


func _place_movement_label(position: Vector2, occupied: Array[Rect2]) -> Vector2:
	var candidate := position
	for attempt in range(16):
		var rect := Rect2(candidate - Vector2(34, 12), Vector2(68, 24))
		var overlaps := false
		for other in occupied:
			if rect.intersects(other):
				overlaps = true
				break
		if not overlaps:
			occupied.append(rect)
			return candidate
		candidate = position + Vector2(float((attempt % 4) - 1) * 45.0, float(attempt / 4 + 1) * 24.0)
	occupied.append(Rect2(candidate - Vector2(34, 12), Vector2(68, 24)))
	return candidate


func _draw_movement_label(font: Font, center: Vector2, text: String, color: Color) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
	var rect := Rect2(center - (text_size + Vector2(12, 6)) * 0.5, text_size + Vector2(12, 6))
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
		if BattleHexGrid.distance(unit.cell, cell) <= attack_range \
				and (profile.primary_range_type != EquipmentData.WeaponRangeType.RANGED \
				or controller.targeting.has_line_of_sight(unit.cell, cell)):
			_draw_hex_cell(cell, LEGAL_FILL, LEGAL_STROKE)
	for target in controller.get_opposing_units(unit):
		if unit.cell_distance_to(target) <= controller.get_effective_attack_range_against(unit, target, equipment_slot) \
				and (profile.primary_range_type != EquipmentData.WeaponRangeType.RANGED \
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
		if BattleHexGrid.distance(unit.cell, battle_object.cell) <= attack_range:
			if profile.primary_range_type != EquipmentData.WeaponRangeType.RANGED \
					or controller.targeting.has_line_of_sight(unit.cell, battle_object.cell):
				_draw_object_target_marker(battle_object)


func _draw_card_target_preview(preview: Dictionary) -> void:
	var unit := controller.current_unit
	var card: CardData = preview.get("pending_card") as CardData
	if unit == null or card == null:
		return

	var play_mode := int(preview.get("pending_play_mode", CardEnums.CardPlayMode.NORMAL))
	var equipment_slot := str(preview.get("pending_equipment_slot", ""))
	var target_type := int(preview.get("pending_target_type", CardEnums.TargetType.NONE))
	var raw_extra_context: Variant = preview.get("pending_extra_context", {})
	var extra_context: Dictionary = raw_extra_context if raw_extra_context is Dictionary else {}

	if target_type == CardEnums.TargetType.SINGLE:
		var card_range := card.get_effective_range(unit, equipment_slot)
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
				if BattleHexGrid.distance(unit.cell, cell) <= effective_range:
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


func _draw_card_landing_preview(preview: Dictionary) -> void:
	var unit := controller.current_unit
	var card: CardData = preview.get("pending_card") as CardData
	var target: BattleUnitState = preview.get("pending_unit_target") as BattleUnitState
	if unit == null or card == null or target == null:
		return
	var equipment_slot := str(preview.get("pending_equipment_slot", ""))
	var play_mode := int(preview.get("pending_play_mode", CardEnums.CardPlayMode.NORMAL))
	var raw_context: Variant = preview.get("pending_extra_context", {})
	var extra_context: Dictionary = (raw_context as Dictionary).duplicate() if raw_context is Dictionary else {}
	if not _card_landing_preview_valid:
		var context := _build_effect_preview_context(unit, card, equipment_slot, play_mode, extra_context)
		if card.effect != null and card.effect.provides_landing_target_cells():
			_card_landing_preview_cells = card.effect.get_landing_target_cells(context, [target])
		else:
			for cell in controller.map_data.get_all_cells():
				extra_context["landing_cell"] = cell
				if controller.can_preview_card_targets(unit, card, [target], equipment_slot, play_mode, extra_context):
					_card_landing_preview_cells.append(cell)
		_card_landing_preview_valid = true
	for cell in _card_landing_preview_cells:
		_draw_hex_cell(cell, LEGAL_FILL, LEGAL_STROKE)


func _build_effect_preview_context(unit: BattleUnitState, card: CardData, equipment_slot: String, play_mode: int, extra_context: Dictionary) -> Dictionary:
	var context := extra_context.duplicate()
	context["controller"] = controller
	context["user"] = unit
	context["card"] = card
	context["equipment_slot"] = equipment_slot
	context["play_mode"] = play_mode
	return context


func _draw_target_marker(unit: BattleUnitState) -> void:
	draw_circle(unit.position, unit.token_radius + 8.0, LEGAL_FILL)
	draw_arc(unit.position, unit.token_radius + 8.0, 0.0, TAU, 48, LEGAL_STROKE, 3.0)


func _draw_object_target_marker(battle_object: BattleObjectState) -> void:
	var position := controller.map_data.cell_to_map(battle_object.cell)
	draw_circle(position, 26.0, LEGAL_FILL)
	draw_arc(position, 26.0, 0.0, TAU, 32, LEGAL_STROKE, 3.0)


func _draw_battle_objects() -> void:
	if controller == null:
		return
	for battle_object in controller.battle_objects:
		if battle_object == null or not battle_object.is_active():
			continue
		var center := controller.map_data.cell_to_map(battle_object.cell)
		var color := battle_object.definition.map_color
		match battle_object.definition.kind:
			BattleObjectDefinition.Kind.EXPLOSIVE_BARREL:
				draw_circle(center, 17.0, color)
				draw_arc(center, 17.0, 0.0, TAU, 24, color.lightened(0.4), 3.0)
				draw_line(center + Vector2(-12.0, -4.0), center + Vector2(12.0, -4.0), Color(0.2, 0.08, 0.03), 3.0)
			BattleObjectDefinition.Kind.WATER_CISTERN:
				var rect := Rect2(center - Vector2(18.0, 20.0), Vector2(36.0, 40.0))
				draw_rect(rect, color, true)
				draw_rect(rect, color.lightened(0.38), false, 3.0)
			BattleObjectDefinition.Kind.WIND_TOTEM:
				var points := PackedVector2Array([
					center + Vector2(0.0, -24.0),
					center + Vector2(17.0, 18.0),
					center + Vector2(-17.0, 18.0),
				])
				draw_colored_polygon(points, color)
				draw_polyline(points + PackedVector2Array([points[0]]), color.lightened(0.35), 2.0)
			BattleObjectDefinition.Kind.UNSTABLE_PILLAR:
				var rect := Rect2(center - Vector2(15.0, 25.0), Vector2(30.0, 50.0))
				draw_rect(rect, color, true)
				draw_rect(rect, color.lightened(0.28), false, 3.0)
			BattleObjectDefinition.Kind.RUBBLE:
				var points := PackedVector2Array([
					center + Vector2(-24.0, 12.0),
					center + Vector2(-10.0, -18.0),
					center + Vector2(8.0, -12.0),
					center + Vector2(23.0, 15.0),
				])
				draw_colored_polygon(points, color)
				draw_polyline(points + PackedVector2Array([points[0]]), color.lightened(0.3), 2.0)
		var bar_rect := Rect2(center + Vector2(-22.0, 27.0), Vector2(44.0, 5.0))
		draw_rect(bar_rect, Color(0.08, 0.08, 0.08, 0.9), true)
		draw_rect(
			Rect2(bar_rect.position, Vector2(bar_rect.size.x * battle_object.get_health_ratio(), bar_rect.size.y)),
			Color(0.42, 0.9, 0.46, 0.95),
			true
		)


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
		UnitPortraitToken.draw_token(self, unit, unit.position, _display_token_radius(unit), color, unit == controller.current_unit, unit == inspected_enemy)
		# The current operation owns the tactical overlay intensity.
		if unit == controller.current_unit and (battle_scene == null or battle_scene.input_mode == BattleScene.InputMode.NONE):
			_draw_range_cells(unit.cell, unit.get_attack_range(), false, Color(color.r, color.g, color.b, 0.24))
			for origin in unit.get_alternate_range_origins({"controller": controller}):
				_draw_range_cells(origin, unit.get_attack_range(), false, Color(color.r, color.g, color.b, 0.18))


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
	return maxf(unit.token_radius,20.0 / maxf(view_zoom,0.01))


func _draw_screen_space_unit_labels() -> void:
	var font := get_theme_default_font()
	if font == null:
		return

	for unit in controller.units:
		if not unit.is_deployed or not unit.is_alive():
			continue
		_draw_unit_label(unit, font)
		if unit.faction == BattleUnitState.Faction.ENEMY:
			_draw_enemy_intent_badge(unit, font)


func _draw_enemy_intent_badge(unit: BattleUnitState, font: Font) -> void:
	if unit.enemy_state == null or unit.enemy_state.intent_plan == null:
		return
	var plan := unit.enemy_state.intent_plan
	var text := plan.get_compact_execution_display()
	while font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x > 118 and text.length() > 2:
		text = text.left(text.length() - 2) + "…"
	var font_size := 12
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, font_size)
	var panel_size := text_size + Vector2(14.0, 7.0)
	var center := map_to_screen(unit.position) + Vector2(_display_token_radius(unit) * view_zoom + 8.0, -panel_size.y * 0.5)
	var rect := Rect2(center, panel_size)
	draw_rect(rect, Color(0.1, 0.12, 0.13, 0.94), true)
	draw_rect(rect, Color(0.58, 0.43, 0.32, 0.85), false, 1.0)
	draw_string(font, rect.position + Vector2(7.0, panel_size.y - 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, Color(0.98, 0.89, 0.72, 1.0))


func _draw_unit_label(unit: BattleUnitState, font: Font) -> void:
	var screen_position := map_to_screen(unit.position)
	var label_position := screen_position + Vector2(0.0, _display_token_radius(unit) * view_zoom + 8.0)
	var hand_count := unit.hand.size()
	var text := "%d/%d · %d牌" % [unit.get_current_health(), unit.get_max_health(), hand_count]
	var font_size := 12
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, font_size)
	var panel_size := text_size + Vector2(14.0, 8.0)
	var panel_rect := Rect2(label_position - Vector2(panel_size.x * 0.5, 0.0), panel_size)
	var hp_ratio := 0.0
	if unit.get_max_health() > 0:
		hp_ratio = clampf(float(unit.get_current_health()) / float(unit.get_max_health()), 0.0, 1.0)

	draw_rect(panel_rect, PANEL_BG, true)
	draw_rect(Rect2(panel_rect.position, Vector2(panel_size.x * hp_ratio, 3.0)), Color(0.35, 0.95, 0.45, 0.95), true)
	draw_rect(panel_rect, Color(0.08, 0.1, 0.08, 0.95), false, 1.0)
	draw_string(font, panel_rect.position + Vector2(7.0, panel_size.y - 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, Color(0.95, 0.96, 0.86, 1.0))


func _reset_view_to_fit() -> void:
	if controller == null or controller.map_data == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var map_size := controller.map_data.map_size
	if map_size.x <= 0.0 or map_size.y <= 0.0:
		return
	# Start with a full-window battlefield. Persistent HUD panels float above it;
	# the smaller safe rectangle bounds navigation, not the initial map scale.
	view_zoom = _cover_zoom()
	view_offset = (size - map_size * view_zoom) * 0.5
	_clamp_view_offset()
	_camera_actor_signature.clear()
	_ensure_active_unit_visible()
	queue_redraw()


func _cover_zoom() -> float:
	if controller == null or controller.map_data == null:
		return 1.0
	var extent := controller.map_data.map_size
	return maxf(size.x / maxf(extent.x,1.0), size.y / maxf(extent.y,1.0))


func _zoom_at(cursor: Vector2, factor: float) -> void:
	var anchor := screen_to_map(cursor)
	var cover := _cover_zoom()
	view_zoom = clampf(view_zoom * factor,cover * CAMERA_MIN_COVER_RATIO,cover * CAMERA_MAX_COVER_RATIO)
	view_offset = cursor - anchor * view_zoom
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
	var map_screen_size := controller.map_data.map_size * view_zoom
	var keep_visible_margin := minf(120.0, minf(safe_rect.size.x, safe_rect.size.y) * 0.25)
	if map_screen_size.x <= safe_rect.size.x:
		var center_x := safe_rect.position.x + (safe_rect.size.x - map_screen_size.x) * 0.5
		view_offset.x = clampf(view_offset.x, center_x - keep_visible_margin, center_x + keep_visible_margin)
	else:
		view_offset.x = clampf(
			view_offset.x,
			safe_rect.end.x - map_screen_size.x - keep_visible_margin,
			safe_rect.position.x + keep_visible_margin
		)

	if map_screen_size.y <= safe_rect.size.y:
		var center_y := safe_rect.position.y + (safe_rect.size.y - map_screen_size.y) * 0.5
		view_offset.y = clampf(view_offset.y, center_y - keep_visible_margin, center_y + keep_visible_margin)
	else:
		view_offset.y = clampf(
			view_offset.y,
			safe_rect.end.y - map_screen_size.y - keep_visible_margin,
			safe_rect.position.y + keep_visible_margin
		)


func _get_fit_safe_rect() -> Rect2:
	if fit_safe_rect.size.x > 1.0 and fit_safe_rect.size.y > 1.0:
		return fit_safe_rect
	return Rect2(Vector2.ZERO, size)


func _get_tooltip(at_position: Vector2) -> String:
	if controller == null or controller.map_data == null:
		return ""
	var cell := controller.map_data.map_to_cell(screen_to_map(at_position))
	return controller.get_cell_detail_text(cell)
