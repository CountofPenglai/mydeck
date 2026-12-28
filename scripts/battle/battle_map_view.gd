extends Control
class_name BattleMapView

const BattleSurfaceState = preload("res://scripts/battle/battle_surface_state.gd")
const BattleHexGrid = preload("res://scripts/battle/battle_hex_grid.gd")
const SHORE_SKY := preload("res://assets/art/environment_3d/shore_dusk.webp")
const NAVE := preload("res://assets/art/environment_3d/cathedral_nave.webp")
const KEEP_SKY := preload("res://assets/art/environment_3d/bastion_dusk.webp")
const MovementContours = preload("res://scripts/battle/ui/movement_contours.gd")
const TerrainRenderer = preload("res://scripts/battle/battle_terrain_renderer_3d.gd")
const MOVE_BLUE := Color(0.48, 0.72, 0.9, 0.95)
const MOVEMENT_STATE_POLL_INTERVAL := 0.15

const DRAG_THRESHOLD := 8.0
const CAMERA_ZOOM_STEP := 1.12
const CAMERA_DEFAULT_COVER_RATIO := 0.95
const CAMERA_MIN_COVER_RATIO := 0.5
const CAMERA_MAX_COVER_RATIO := 2.0
const CAMERA_ACTOR_MARGIN := 40.0
const LEGAL_FILL := Color("59d8bc39")
const LEGAL_STROKE := Color("a0ecdacb")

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
var _surface_preview_caption := ""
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
var _hover_target: Variant
var _badge_rects: Dictionary[BattleUnitState, Rect2] = {}
var _shift_down := false
var _observe_button_down := false
var observing: bool:
	get:
		return (_shift_down or _observe_button_down) and controller != null and controller.phase == BattleController.Phase.BATTLE
var _camera_actor_signature: Array = []
var terrain_renderer: BattleTerrainRenderer3D
var effect_player: BattleEffectPlayer


func setup(scene: BattleScene, battle_controller: BattleController) -> void:
	battle_scene = scene
	controller = battle_controller
	if terrain_renderer == null:
		terrain_renderer = TerrainRenderer.new()
		add_child(terrain_renderer)
		get_viewport().size_changed.connect(queue_redraw)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	clip_contents = true
	if not mouse_exited.is_connected(_clear_movement_hover):
		mouse_exited.connect(_clear_movement_hover)
		mouse_exited.connect(_clear_threat_hover)
	if scene != null and scene.battle_hud_root != null:
		var bar := scene.battle_hud_root.turn_order_bar as BattleTurnOrderBar
		if not bar.observe_held.is_connected(_set_observe_button):
			bar.observe_held.connect(_set_observe_button)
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
	_clear_threat_hover()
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


func _input(event: InputEvent) -> void:
	if event is InputEventKey and (event.keycode == KEY_SHIFT or event.physical_keycode == KEY_SHIFT) and not event.echo:
		_shift_down = event.pressed and is_visible_in_tree()
		queue_redraw()


func _set_observe_button(value: bool) -> void:
	_observe_button_down = value
	queue_redraw()


func _clear_threat_hover() -> void:
	if _hover_target != null:
		_hover_target = null
		queue_redraw()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT] or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_shift_down = false
		_set_observe_button(false)
		_clear_threat_hover()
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
	if controller != null and controller.phase == BattleController.Phase.DEPLOYMENT:
		queue_redraw()
	if not _pointer_down and _can_inspect():
		var target: Variant = _inspect_at(event.position)
		if target != _hover_target:
			_hover_target = target
			queue_redraw()
	else:
		_clear_threat_hover()
	if battle_scene != null and battle_scene.input_mode in [BattleScene.InputMode.CONSUMABLE_CELL, BattleScene.InputMode.CARD_TARGET, BattleScene.InputMode.CARD_LANDING, BattleScene.InputMode.SURFACE_DIRECTION]:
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
		_clear_threat_hover()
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
		if effect_player != null and not observing:
			# 出招时收起该单位的预演，包括按当前位置重算的第二条冲锋影子。
			for i in range(warnings.size() - 1, -1, -1):
				if effect_player.performing(warnings[i].get("owner")):
					warnings.remove_at(i)
	if observing:
		draw_rect(Rect2(Vector2.ZERO, size), Color("071c205c"))
	_draw_map_space(warnings)
	var font := get_theme_default_font()
	var labels := BattleTokenLabels.new(self, font)
	var focus: Variant = null
	if _can_inspect():
		focus = _hover_target if _hover_target != null else inspected_enemy
	if observing or focus != null:
		for threat in labels.threats:
			BattleThreatOverlay.draw_links(self, threat, focus, observing)
	_draw_unit_label_links(labels)
	var performing := effect_player != null and effect_player.cathedral.caster != null
	if performing:
		_draw_battle_objects() # 近柱擒杀时不让廊柱的耐久条盖住手臂和被抛起的人。
		CathedralDraw.behind(self, effect_player.cathedral)
	if effect_player != null:
		for m in effect_player.actions.values():
			EnemyActionDraw.ground(self, m)
	_draw_screen_space_units()
	_draw_deployment_preview()
	if not performing:
		_draw_battle_objects()
	BattleThreatOverlay.draw_locks(self, labels.threats)
	_draw_card_aim()
	if effect_player != null:
		effect_player.draw_effects(self)
	_draw_screen_space_unit_labels(labels, font, focus)
	_draw_movement_labels(labels)
	_draw_charge_labels(warnings, font)
	_draw_damage_preview(font)


## 数字跟随实际路线起段，折返重叠时分别偏到两侧。撞礁提示随点名角色的位置更新。
func _draw_charge_labels(warnings: Array[Dictionary], font: Font) -> void:
	for warning in warnings:
		if warning.has("participants"):
			var people: Array = warning.participants
			for unit in people:
				var face := map_to_screen(unit.position) + Vector2(0, 22)
				var label := "主目标" if unit == warning.target else "分摊"
				var amount := AdventureBattleDangerService.scale_damage(roundi(30.0 / people.size()), warning.owner)
				_draw_movement_label(font, face, "%s %d" % [label, amount], BattleMapMarks.TRACKING)
		if warning.has("counts"):
			var amount := AdventureBattleDangerService.scale_damage(10, warning.owner)
			for cell in warning.counts:
				var count: int = warning.counts[cell]
				var point := map_to_screen(controller.map_data.cell_to_map(cell))
				if count > 1 or controller.get_unit_at_cell(cell) != null:
					_draw_movement_label(font, point, "%d×%d" % [count, amount], Color("ffcbac"))
		if warning.has("grab"):
			for cell in warning.grab:
				var point := map_to_screen(controller.map_data.cell_to_map(cell))
				draw_arc(point, controller.map_data.hex_size * view_zoom * 0.43, 0, TAU, 24, BattleMapMarks.TRACKING, 2.0)
			_draw_landing_shadow(warning.owner, warning.landing)
		if warning.get("wing_impact", false):
			_draw_movement_label(font, map_to_screen(warning.target.position) + Vector2(0, 22), "光枪伤及生命后坠击", BattleMapMarks.TRACKING)
		if warning.has("hammer"):
			_draw_movement_label(font, map_to_screen(controller.map_data.cell_to_map(warning.hammer)), "槌头", BattleMapMarks.TRACKING)
		if not warning.has("charge_index"):
			continue
		var index: int = warning.charge_index
		var start := map_to_screen(controller.map_data.cell_to_map(warning.origin))
		var end := map_to_screen(controller.map_data.cell_to_map(warning.landing))
		var direction := (end - start).normalized()
		var marker := start.lerp(end, 0.33) + direction.orthogonal() * 14.0
		var color := BattleMapMarks.TRACKING
		# 往返路径完全重合时，用箭头明确每一段行进方向。
		var tip := marker + direction * 31.0
		var arrow := PackedVector2Array([tip - direction * 8.0 - direction.orthogonal() * 5.0, tip, tip - direction * 8.0 + direction.orthogonal() * 5.0])
		for width in [5.0, 2.5]:
			var ink := BattleMapMarks.INK if width > 3.0 else color
			draw_line(marker, tip, ink, width, true)
			draw_polyline(arrow, ink, width, true)
		_draw_movement_label(font, marker, str(index), color)
		if warning.reef:
			_draw_movement_label(font, end + Vector2(0, 25), "撞礁 · 取消折返" if warning.cancels_return else "撞礁", color)


func _draw_map_space(warnings: Array[Dictionary]) -> void:
	draw_set_transform_matrix(TerrainRenderer.ground_transform(view_offset, view_zoom))
	_draw_background()
	_draw_ground_effects()
	_draw_air_effects()
	_draw_elevation()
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
	# 顶端保留日轮和天际线。按原比例取景，宽屏裁去下沿，窄屏裁去左右。
	var cathedral := controller.map_data.theme_id == &"gray_cathedral"
	var bastion := cathedral or controller.map_data.theme_id == &"bastion"
	var plate: Texture2D = NAVE if cathedral else (KEEP_SKY if bastion else SHORE_SKY)
	var rect := Rect2(Vector2.ZERO, size)
	var source := plate.get_size()
	var crop := size / maxf(size.x / source.x, size.y / source.y)
	draw_texture_rect_region(plate, rect, Rect2(Vector2((source.x - crop.x) * 0.5, 0), crop))
	draw_rect(rect, Color("0d192c3a") if bastion else Color("11192722"))
	var ground := terrain_renderer.get_texture()
	if controller.map_data.theme_id != &"abyss_ship":
		var cast := Vector2(5 if bastion else -6, 8) * view_zoom
		draw_texture_rect(ground, Rect2(cast, size), false, Color("0a111944"))
	draw_texture_rect(ground, rect, false)


func _draw_background() -> void:
	for cell in controller.map_data.get_all_cells():
		var polygon := controller.map_data.get_cell_polygon(cell)
		draw_polyline(polygon + PackedVector2Array([polygon[0]]), Color(0.99, 0.88, 0.63, 0.25), 1.0 / view_zoom, true)


func _draw_deployment_preview() -> void:
	if controller.phase != BattleController.Phase.DEPLOYMENT or battle_scene == null or _is_panning:
		return
	var unit := battle_scene.selected_deploy_unit
	if unit == null or get_viewport().gui_get_hovered_control() != self:
		return
	var map := controller.map_data
	var cell := map.map_to_cell(screen_to_map(get_local_mouse_position()))
	if not map.is_valid_cell(cell) or not controller._is_cell_valid_for_unit(unit, cell, true, false):
		return
	var outline := PackedVector2Array()
	for vertex in map.get_cell_polygon(cell):
		outline.append(map_to_screen(vertex))
	draw_colored_polygon(outline, Color("71edcc66"))
	outline.append(outline[0])
	draw_polyline(outline, BattleMapMarks.PAPER, 2.0, true)
	var art := BattleFigureArt.for_unit(unit)
	if art != null and (not unit.is_deployed or unit.cell != cell):
		var extent := BattleFigureDraw.side(self, unit, art)
		var origin := map_to_screen(map.cell_to_map(cell)) - art.foot * extent
		draw_texture_rect(unit.get_battle_texture(), Rect2(origin, Vector2.ONE * extent), false, Color(1.2, 1.45, 1.6, .69))


func _draw_static_zones() -> void:
	if controller.phase != BattleController.Phase.DEPLOYMENT:
		return
	for cell in controller.map_data.get_all_cells():
		if controller.map_data.is_player_deployment_cell(cell):
			_draw_hex_cell(cell, Color("409ece50"), Color("98e3ffc4"))
		elif controller.map_data.is_enemy_spawn_cell(cell):
			_draw_hex_cell(cell, Color("cd492f2d"), Color("ff93657a"))


func _draw_ground_effects() -> void:
	if controller == null or controller.surface_state == null:
		return
	for cell in controller.map_data.get_all_cells():
		if controller.surface_state.is_scorched_earth(cell):
			_draw_scorched_earth(cell)
		var element := controller.surface_state.get_ground_effect(cell)
		if element == BattleSurfaceState.Element.NONE:
			continue
		var fill := BattleSurfaceState.color(element)
		_draw_hex_cell(cell, fill, fill.lightened(0.18))


## 油泥只画在尚未消耗的灰垒土格。裂纹朝向由格坐标决定，不动用战斗随机数。
func _draw_scorched_earth(cell: Vector2i) -> void:
	var map := controller.map_data
	var center := map.cell_to_map(cell)
	var angle := posmod(cell.x * 5 + cell.y * 7, 6) * PI / 3.0
	var axis := Vector2.RIGHT.rotated(angle) * map.hex_size
	var normal := axis.orthogonal()
	var crack := PackedVector2Array([center - axis * 0.76, center - axis * 0.24 + normal * 0.13,
		center - normal * 0.19, center + axis * 0.43, center + axis * 0.7 - normal * 0.23])
	draw_colored_polygon(map.get_cell_polygon(cell), Color("361a10ad"))
	draw_polyline(crack, Color("3b0d0aba"), 4.5, true)
	draw_polyline(crack, Color("ac3e28cf"), 1.6, true)
	draw_line(crack[1], center + normal * 0.55, Color("ac3e289e"), 1.2, true)
	draw_line(crack[2] - normal * 0.2, crack[3] - normal * 0.21, Color("efb68588"), 1.4, true)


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


## 高台边线与双折纹独立于元素标记，铺火、积水后仍可辨认高度。
func _draw_elevation() -> void:
	var map := controller.map_data
	for cell in map.high_ground:
		if not map.is_valid_cell(cell):
			continue
		var size := map.hex_size
		var center := map.cell_to_map(cell)
		var polygon := map.get_cell_polygon(cell)
		for i in polygon.size():
			polygon[i] = center.lerp(polygon[i], 0.92)
		draw_polyline(polygon + PackedVector2Array([polygon[0]]), Color("eeb559dc"), 2.0, true)
		for y in [0.48, 0.61]:
			var tip := center + Vector2(0, y) * size
			var arrow := PackedVector2Array([tip + Vector2(-0.16, 0.1) * size, tip, tip + Vector2(0.16, 0.1) * size])
			draw_polyline(arrow, Color("44260a"), 4.5, true)
			draw_polyline(arrow, Color("ffdf8c"), 2.0, true)


func _draw_element_markers() -> void:
	if controller == null or controller.surface_state == null:
		return
	for cell in controller.map_data.get_all_cells():
		var elements: Array[int] = controller.surface_state.get_readable_elements(cell)
		if elements.is_empty():
			continue
		# 孤舟外的连片深水共用海面。观察时显示完整元素，遇到额外元素始终显示。
		if not observing and controller.map_data.theme_id == &"abyss_ship" \
				and controller.surface_state.get_terrain(cell) == BattleSurfaceState.Terrain.ABYSS \
				and elements.size() == 1 and elements[0] == BattleSurfaceState.Element.WATER \
				and controller.surface_state.get_ground_effect(cell) == BattleSurfaceState.Element.NONE:
			continue
		var center := controller.map_data.cell_to_map(cell)
		# Keep the four possible components inside the upper half of the hex.
		var radius := controller.map_data.hex_size
		var step := minf(0.46, 1.1 / maxi(1, elements.size() - 1))
		for index in elements.size():
			var offset := Vector2(-0.42 + index * step, -0.40)
			if elements.size() == 4:
				offset = Vector2(-0.55 + index * step, -0.30)
			BattleMapMarks.element(self, center + offset * radius, elements[index], radius * step * 0.48)


func _draw_target_preview() -> void:
	_surface_preview_caption = ""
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
		BattleScene.InputMode.SURFACE_DIRECTION:
			_draw_blaze_direction(preview)
		BattleScene.InputMode.CONSUMABLE_CELL:
			_draw_consumable_preview()
		BattleScene.InputMode.EQUIPMENT_CELL:
			for point in preview.equipment_cells:
				_draw_hex_cell(point, LEGAL_FILL, LEGAL_STROKE)


func _draw_blaze_direction(preview: Dictionary) -> void:
	var unit := controller.current_unit
	if unit == null:
		return
	var map := controller.map_data
	var origin := map.cell_to_map(unit.cell)
	var hovered := map.map_to_cell(_pick_map_position(get_local_mouse_position()))
	var heading := BattleHexGrid.direction_index(unit.cell, hovered) if map.is_valid_cell(hovered) else -1
	var neighbors := BattleHexGrid.neighbors(unit.cell)
	if heading >= 0:
		var context: Dictionary = preview.pending_extra_context.merged({"surface_direction": heading}, true)
		_draw_surface_prediction(unit, preview.pending_card, battle_scene.pending_surface_targets, context)
	for i in neighbors.size():
		var axis := (map.cell_to_map(neighbors[i]) - origin).normalized()
		var tip := origin + axis * map.hex_size * 0.93
		var tail := origin + axis * map.hex_size * 0.62
		var normal := axis.orthogonal() * map.hex_size * 0.15
		var color := Color("fff0b5") if i == heading else Color("eb9948")
		draw_colored_polygon(PackedVector2Array([tip, tail + normal, tail - normal]), color)


func _draw_surface_prediction(unit: BattleUnitState, card: CardData, targets: Array, context: Dictionary) -> void:
	var batch := BattleSurfaceService.preview_card(controller, unit, card, targets, context)
	if batch.choose_direction:
		_surface_preview_caption = "脚下触发烈焰，确认后选择方向"
	elif not batch.ignitions.is_empty():
		_surface_preview_caption = "爆燃 %d 格　基础伤害 %d" % [batch.ignitions.size(), batch.ignition_damage()]
	for point in batch.changed:
		var edge := Color("ff6139") if batch.ignitions.has(point) else Color("f9c370")
		_draw_hex_cell(point, Color(edge, 0.24), edge)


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
	_move_preview_costs = controller.get_movement_costs(controller.current_unit)
	var unit := controller.current_unit
	_move_contour_layers = MovementContours.build_layers(
		controller.map_data,
		_move_preview_costs,
		unit.walk_range(controller.config) if unit != null else 0,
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
		unit.is_flying(), unit.is_aquatic(), controller.druid_element_rules.is_surface_protected(unit),
		controller.map_data.grid_columns, controller.map_data.grid_rows,
		controller.map_data.hex_size, controller.map_data.grid_origin,
	]
	signature.append([unit.walk_range(controller.config), unit.voluntary_steps])
	for cell in controller.map_data.get_all_cells():
		var step_cost := controller.surface_state.get_movement_cost(cell) if controller.surface_state != null else 1
		signature.append([cell, controller.targeting.is_unit_cell_clear(unit, cell, false), step_cost, controller.surface_state.get_ground_effect(cell), controller.surface_state.is_water(cell), controller.map_data.is_high_ground(cell)])
	return signature


func _draw_move_preview() -> void:
	_ensure_movement_preview()
	if not _move_contour_layers.is_empty():
		# Fill the cumulative region once, so nested budgets do not stack opacity.
		for cell in _move_contour_layers.back().cells:
			draw_colored_polygon(controller.map_data.get_cell_polygon(cell), Color("54d4d137"))
	var drawn_edges := {}
	for index in range(_move_contour_layers.size()):
		var outer := index == _move_contour_layers.size() - 1
		var color := Color("c3fff7") if outer else Color("8cdddeb6")
		for segment in _move_contour_layers[index].segments:
			for edge_index in range(segment.size() - 1):
				var a: Vector2 = segment[edge_index]
				var b: Vector2 = segment[edge_index + 1]
				var edge := [Vector2i((a * 100.0).round()), Vector2i((b * 100.0).round())]
				if drawn_edges.has(edge) or drawn_edges.has([edge[1], edge[0]]):
					continue
				drawn_edges[edge] = true
				if outer:
					draw_line(a, b, Color("07252f85"), 4.4 / view_zoom, true)
				draw_line(a, b, color, (2.2 if outer else 1.35) / view_zoom, true)
	if _move_preview_costs.has(_move_hover_cell):
		_draw_opportunities(_move_hover_path)
		for index in range(1, _move_hover_path.size()):
			var a := controller.map_data.cell_to_map(_move_hover_path[index - 1])
			var b := controller.map_data.cell_to_map(_move_hover_path[index])
			var forward := a.direction_to(b)
			var step := a.lerp(b, 0.57)
			var wing := forward.orthogonal() * 4.0 / view_zoom
			var tip := step + forward * 5.0 / view_zoom
			draw_line(a, b, Color("122a32d0"), 4.8 / view_zoom, true)
			draw_line(a, b, Color("ffedc1"), 2.0 / view_zoom, true)
			var arrow := PackedVector2Array([step - wing, tip, step + wing])
			draw_polyline(arrow, Color("11242a"), 5.0 / view_zoom, true)
			draw_polyline(arrow, Color("fff4ce"), 2.4 / view_zoom, true)
		_draw_hex_cell(_move_hover_cell, Color("baefda44"), Color("fcffdd"))
		var foot := controller.map_data.cell_to_map(_move_hover_cell)
		var d := 7.0 / view_zoom
		var mark := PackedVector2Array([foot+Vector2.UP*d, foot+Vector2.RIGHT*d, foot+Vector2.DOWN*d, foot+Vector2.LEFT*d])
		draw_colored_polygon(mark, Color("ffdfa1"))
		mark.append(mark[0])
		draw_polyline(mark, Color("183137"), 2.1/view_zoom, true)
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


func _draw_movement_labels(layout: BattleTokenLabels = null) -> void:
	if battle_scene == null or battle_scene.input_mode != BattleScene.InputMode.MOVE:
		return
	var font := get_theme_default_font()
	for label in _movement_label_layout(font, layout):
		var rect: Rect2 = label.rect
		var anchor: Vector2 = label.anchor
		var attachment := Vector2(clampf(anchor.x, rect.position.x, rect.end.x), clampf(anchor.y, rect.position.y, rect.end.y))
		var leader := _clip_movement_label_edge(anchor, attachment, _get_fit_safe_rect())
		if leader.size() == 2:
			draw_line(leader[0], leader[1], label.color, 1.0, true)
		_draw_movement_label(font, rect.get_center(), label.text, label.color)


func _movement_label_layout(font: Font, layout: BattleTokenLabels = null) -> Array[Dictionary]:
	# Presentation only: transform cached edges on each redraw. No path query,
	# gameplay mutation or camera-dependent contour geometry belongs here.
	var labels: Array[Dictionary] = []
	if battle_scene == null or battle_scene.input_mode != BattleScene.InputMode.MOVE or font == null:
		return labels
	var safe := _get_fit_safe_rect().grow(-4.0)
	var occupied := (layout if layout != null else BattleTokenLabels.new(self, font)).occupied.duplicate()
	# Reserve the pointer's exact payment before placing the range thresholds.
	if controller.map_data.is_valid_cell(_move_hover_cell):
		var text := "消耗 %d" % int(_move_preview_costs[_move_hover_cell]) if _move_preview_costs.has(_move_hover_cell) else "无法移动"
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
		var text := "%d 点" % int(layer.distance)
		for candidate in candidates:
			var anchor: Vector2 = candidate.anchor
			var rect := _place_movement_label(anchor, _movement_label_size(font, text), safe, occupied)
			if not rect.has_area():
				continue
			occupied.append(rect.grow(3))
			labels.append({"rect": rect, "anchor": anchor, "text": text, "distance": int(layer.distance), "hover": false, "color": MOVE_BLUE})
			break
	return labels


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
	BattleMapMarks.plaque(self, rect, Color("668e8a"))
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
		if controller.can_basic_attack_target(unit, target, unit.cell, equipment_slot):
			_draw_target_marker(target)
	for obj in controller.battle_objects:
		if controller.can_basic_attack_target(unit, obj, unit.cell, equipment_slot):
			_draw_object_target_marker(obj)


## 拖放与点击共享当前这一步的合法位置。选格、落点不吸附头像，提交仍由场景和控制器重验。
func is_legal_target_at(local_position: Vector2) -> bool:
	if controller == null or battle_scene == null or controller.current_unit == null:
		return false
	if not Rect2(Vector2.ZERO, size).has_point(local_position):
		return false
	var cell := controller.map_data.map_to_cell(_pick_map_position(local_position))
	if not controller.map_data.is_valid_cell(cell):
		return false
	var mode := battle_scene.input_mode
	if mode == BattleScene.InputMode.MOVE:
		_ensure_movement_preview()
		return _move_preview_costs.has(cell)
	if mode == BattleScene.InputMode.SURFACE_DIRECTION:
		return cell != controller.current_unit.cell
	if mode not in [BattleScene.InputMode.CARD_TARGET, BattleScene.InputMode.CARD_LANDING]:
		return false
	var preview := battle_scene.get_map_preview_context()
	var unit := controller.current_unit
	var card := preview.pending_card as CardData
	if card == null or card.is_movement_blocked_for(unit, preview.pending_extra_context):
		return false
	if mode == BattleScene.InputMode.CARD_LANDING:
		return preview.pending_unit_target != null and _landing_cells(preview).has(cell)
	if preview.pending_target_type == CardEnums.TargetType.AREA or preview.pending_extra_context.get("preplay_cell_pending", false):
		return _area_cells(preview).has(cell)
	if preview.pending_target_type != CardEnums.TargetType.SINGLE:
		return false
	var target: Variant = controller.get_unit_at_cell(cell)
	if target == null and card.can_target_objects():
		target = controller.get_battle_object_at_cell(cell)
		if target != null and not target.is_targetable():
			return false
	return target != null and controller.can_preview_card_targets(unit, card, [target],
		preview.pending_equipment_slot, preview.pending_play_mode, preview.pending_extra_context)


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

	if target_type == CardEnums.TargetType.AREA or extra_context.get("preplay_cell_pending", false):
		for cell in _area_cells(preview):
			_draw_hex_cell(cell, LEGAL_FILL, LEGAL_STROKE)
		var hovered := controller.map_data.map_to_cell(_pick_map_position(get_local_mouse_position()))
		if card.effect != null and _card_area_preview_cells.has(hovered):
			var info := _build_effect_preview_context(unit, card, equipment_slot, play_mode, extra_context)
			if card.has_card_tag(CardEnums.CardTag.MOVE, info):
				_draw_opportunities(BattleCardPathMovement.query_path(controller, unit, unit.cell, hovered, 999))
			_draw_surface_prediction(unit, card, [hovered], info)
			for point in card.effect.preview_affected_cells(info, hovered):
				_draw_hex_cell(point, Color(0.9, 0.35, 0.2, 0.25), Color(0.95, 0.55, 0.35, 0.8))
	elif target_type == CardEnums.TargetType.SINGLE:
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
					effective_range = controller.get_effective_attack_range_at_cell(unit, cell, equipment_slot) + (card.effect as RangerHuntMomentCardEffect).crossbow_range_bonus
				if BattleAttackCoverage.contains_cell(controller, unit, cell, {"card": card, "equipment_slot": equipment_slot, "range": effective_range}):
					_draw_hex_cell(cell, LEGAL_FILL, LEGAL_STROKE)
		elif AttackComponentRules.is_ranged(card.attack_mode):
			for cell in controller.map_data.get_all_cells():
				if AttackComponentRules.can_aim(controller, unit, unit.cell, cell, card_range, card.attack_mode):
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


func _area_cells(preview: Dictionary) -> Array[Vector2i]:
	if _card_area_preview_valid:
		return _card_area_preview_cells
	var unit := controller.current_unit
	var card := preview.pending_card as CardData
	var slot: String = preview.pending_equipment_slot
	var mode: int = preview.pending_play_mode
	var extra: Dictionary = preview.pending_extra_context
	if card.effect != null and card.effect.provides_area_target_cells():
		var context := _build_effect_preview_context(unit, card, slot, mode, extra)
		_card_area_preview_cells = card.effect.get_area_target_cells(context)
	else:
		for cell in controller.map_data.get_all_cells():
			if controller.can_preview_card_targets(unit, card, [cell], slot, mode, extra):
				_card_area_preview_cells.append(cell)
	_card_area_preview_valid = true
	return _card_area_preview_cells


func _landing_cells(preview: Dictionary) -> Array[Vector2i]:
	if _card_landing_preview_valid:
		return _card_landing_preview_cells
	var unit := controller.current_unit
	var card := preview.pending_card as CardData
	var target := preview.pending_unit_target as BattleUnitState
	var slot: String = preview.pending_equipment_slot
	var mode: int = preview.pending_play_mode
	var extra: Dictionary = preview.pending_extra_context.duplicate()
	var context := _build_effect_preview_context(unit, card, slot, mode, extra)
	if card.effect != null and card.effect.requires_landing_choice(context):
		_card_landing_preview_cells = card.effect.get_landing_target_cells(context, [target])
	else:
		for cell in controller.map_data.get_all_cells():
			extra["landing_cell"] = cell
			if controller.can_preview_card_targets(unit, card, [target], slot, mode, extra):
				_card_landing_preview_cells.append(cell)
	_card_landing_preview_valid = true
	return _card_landing_preview_cells


func _draw_card_landing_preview(preview: Dictionary) -> void:
	var unit := controller.current_unit
	var card := preview.pending_card as CardData
	if unit == null or card == null or preview.pending_unit_target == null or card.is_movement_blocked_for(unit, preview.pending_extra_context):
		return
	for cell in _landing_cells(preview):
		_draw_hex_cell(cell, LEGAL_FILL, LEGAL_STROKE)
	var hovered := controller.map_data.map_to_cell(screen_to_map(get_local_mouse_position()))
	if _card_landing_preview_cells.has(hovered):
		var info := _build_effect_preview_context(unit, card, preview.pending_equipment_slot, preview.pending_play_mode, preview.pending_extra_context)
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


## 只标记已通过目标规则的对象或脚点，不调用会消耗闪避、护卫、装备效果的伤害结算。
func _draw_card_aim() -> void:
	if battle_scene == null or battle_scene.input_mode not in [BattleScene.InputMode.CARD_TARGET, BattleScene.InputMode.CARD_LANDING]:
		return
	var pointer := get_local_mouse_position()
	if not is_legal_target_at(pointer):
		return
	var cell := controller.map_data.map_to_cell(_pick_map_position(pointer))
	var center := map_to_screen(controller.map_data.cell_to_map(cell))
	var radius := clampf(controller.map_data.hex_size * view_zoom * 0.55, 9, 26)
	var preview := battle_scene.get_map_preview_context()
	if preview.input_mode == BattleScene.InputMode.CARD_TARGET and preview.pending_target_type == CardEnums.TargetType.SINGLE \
			and not preview.pending_extra_context.get("preplay_cell_pending", false):
		var target := controller.get_unit_at_cell(cell)
		if target != null:
			center = BattleFigureDraw.chest(self, target, map_to_screen(target.position))
			radius = _display_token_radius(target) * view_zoom + 9
		else:
			var bounds := terrain_renderer.object_screen_bounds(controller.get_battle_object_at_cell(cell))
			center = bounds.get_center()
			radius = bounds.size.length() * 0.5 + 4
	else:
		draw_circle(center, 3.0, BattleMapMarks.AIM, true, -1.0, true)
	BattleMapMarks.crosshair(self, center, radius, BattleMapMarks.AIM)


func _draw_landing_shadow(unit: BattleUnitState, cell: Vector2i) -> void:
	var foot := map_to_screen(controller.map_data.cell_to_map(cell))
	var art := BattleFigureArt.for_unit(unit)
	var ink := Color("a1f7fc")
	draw_arc(foot, 14, 0, TAU, 36, ink, 2.0, true)
	if art != null:
		var extent := BattleFigureDraw.side(self, unit, art)
		var bounds := Rect2(foot - art.foot * extent, Vector2.ONE * extent)
		draw_texture_rect(unit.get_battle_texture(), bounds, false, Color(1.25, 1.5, 1.8, 0.68))
	else:
		_draw_movement_label(get_theme_default_font(), foot, "落点", ink)


## 路线和数值都基于本次悬停。列表贴近目标，纵向错开重叠行。
func _draw_damage_preview(font: Font) -> void:
	if not _surface_preview_caption.is_empty():
		var extent := _movement_label_size(font, _surface_preview_caption)
		var center := get_local_mouse_position() + Vector2(0, 48)
		center = center.clamp(extent * 0.5, size - extent * 0.5)
		_draw_movement_label(font, center, _surface_preview_caption, Color("ffdfad"))
	if battle_scene == null or battle_scene.input_mode != BattleScene.InputMode.CARD_TARGET:
		return
	var pointer := get_local_mouse_position()
	if not is_legal_target_at(pointer):
		return
	var p := battle_scene.get_map_preview_context()
	var card := p.pending_card as CardData
	var u := controller.current_unit
	var info := _build_effect_preview_context(u, card, p.pending_equipment_slot, p.pending_play_mode, p.pending_extra_context)
	var cell := controller.map_data.map_to_cell(_pick_map_position(pointer))
	var results := {}
	if p.pending_target_type == CardEnums.TargetType.AREA and card.effect != null:
		var line: Dictionary = card.effect.preview_charge(info, cell)
		if line.is_empty():
			var hits := BattleDamagePreview.direct_area(info, cell)
			for target in hits:
				results[target.cell] = hits[target].text()
		else:
			var route := PackedVector2Array()
			for step in line.route:
				route.append(map_to_screen(controller.map_data.cell_to_map(step)))
			if route.size() > 1:
				draw_polyline(route, BattleMapMarks.INK, 5.0, true)
				draw_polyline(route, BattleMapMarks.TRACKING, 2.0, true)
			_draw_landing_shadow(u, line.path.back())
			for t in BattleHexLines.opponents(controller, u, line.cells):
				results[t.cell] = BattleDamagePreview.charge(info, t, line).text()
			for point in line.cells:
				var obj := controller.get_battle_object_at_cell(point)
				if obj != null and obj.can_be_damaged():
					var amount := BattleHexCharge.object_damage(controller, u, obj, line.options, line.progress[point], line.route.has(point))
					results[point] = "耐久 %d→%d" % [obj.current_health, maxi(0, obj.current_health - amount)]
	elif p.pending_target_type == CardEnums.TargetType.SINGLE:
		var t := controller.get_unit_at_cell(cell)
		if t != null:
			var result := BattleDamagePreview.single(info, t)
			if result != null:
				results[result.target.cell] = result.text()
	var occupied: Array[Rect2] = []
	for point in results:
		var anchor := map_to_screen(controller.map_data.cell_to_map(point))
		var text: String = results[point]
		var extent := _movement_label_size(font, text)
		var rect := Rect2(anchor + Vector2(0, 32) - extent * 0.5, extent)
		rect.position.x = clampf(rect.position.x, 2, maxf(2, size.x - extent.x - 2))
		rect.position.y = minf(rect.position.y, size.y - extent.y - 2)
		while occupied.any(func(other): return rect.intersects(other)):
			rect.position.y -= extent.y + 3
		occupied.append(rect)
		draw_line(anchor, rect.get_center(), Color("ffcf86"), 1.4, true)
		draw_circle(anchor, 4, Color("ffcf86"))
		_draw_movement_label(font, rect.get_center(), text, Color("ffdfad"))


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
		if battle_object.definition.kind == BattleObjectDefinition.Kind.SLEEPING_REMAINS:
			CathedralDraw.sleeping(self, center)
		if battle_object.definition.kind == BattleObjectDefinition.Kind.SACRED_PILLAR and controller.cathedral != null:
			var index := controller.cathedral.pillars.find(battle_object)
			if index >= 0:
				var d := controller.map_data.hex_size * BattleHexGrid.SQRT_THREE * view_zoom
				CathedralDraw.badge(self, center - Vector2(0, d * .51), index, clampf(d * .18, 9.0, 16.0))
		if battle_object.definition.kind == BattleObjectDefinition.Kind.LAKE_ANCHOR:
			_draw_movement_label(get_theme_default_font(), center - Vector2(0, 23), "沉湖巨锚", BattleMapMarks.TRACKING)
		if battle_object.definition.kind == BattleObjectDefinition.Kind.TRIPWIRE_TRAP:
			draw_line(center, map_to_screen(controller.map_data.cell_to_map(battle_object.trap_endpoint)), Color(0.95, 0.72, 0.3), 3.0)
		if battle_object.definition.kind in [BattleObjectDefinition.Kind.TRIPWIRE_TRAP, BattleObjectDefinition.Kind.SHOCK_TRAP]:
			continue
		if not battle_object.definition.destructible:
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
			var color := BattleMapMarks.TRACKING if tracking else Color("f2564b")
			if warning.get("conditional", false):
				color = Color("ed8e36")
			var arrows: Dictionary = warning.get("arrows", {})
			for origin in arrows:
				var from := controller.map_data.cell_to_map(origin)
				var to := controller.map_data.cell_to_map(arrows[origin])
				draw_line(from, to, color, 3.0)
				for side in [-1, 1]:
					draw_line(to, to + (from - to).normalized().rotated(side * 0.5) * 12.0, color, 3.0)
			# 单体点名只画锁，范围点名保留按当前位置更新的黄区。
			if warning.get("marker_only", false):
				continue
			var cells: Array[Vector2i] = warning.cells
			for cell in cells:
				draw_colored_polygon(controller.map_data.get_cell_polygon(cell), Color(color, 0.34 if warning.get("strong_cells", []).has(cell) else 0.14))
			for edge in MovementContours.boundary_segments(controller.map_data, cells):
				if tracking:
					for i in range(1, edge.size()):
						draw_dashed_line(edge[i - 1], edge[i], color, 2.5 / view_zoom, 6.0 / view_zoom)
				else:
					draw_polyline(edge, color, 3.0 / view_zoom, true)
			if not tracking and cells.has(warning.center):
				var center := controller.map_data.cell_to_map(warning.center)
				if warning.get("direct_hit", false):
					_draw_hex_cell(warning.center, Color(color, 0.35), Color("bd281e"))
				draw_line(center - Vector2(12, 0), center + Vector2(12, 0), color, 2.0)
				draw_line(center - Vector2(0, 12), center + Vector2(0, 12), color, 2.0)


func _draw_units() -> void:
	for unit in controller.units:
		if not unit.is_deployed or not unit.is_alive():
			continue
		var color := Color(0.45, 0.67, 0.79)
		if unit.faction == BattleUnitState.Faction.ENEMY:
			color = Color(0.78, 0.38, 0.3)
		var exposed := unit.get_status("phalanx_exposure") as PhalanxAttackEffect.Exposure
		if exposed != null:
			_draw_exposure(unit, exposed)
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


## 破绽方向按地图坐标绘制。核心是本体上的提示，不产生额外可选目标。
func _draw_exposure(unit: BattleUnitState, exposed: PhalanxAttackEffect.Exposure) -> void:
	var angle := exposed.axis.angle()
	var half := PI if exposed.full else PI / 3.0
	var radius := controller.map_data.hex_size * 0.89
	var color := Color("ffce72")
	draw_arc(unit.position, radius, angle - half, angle + half, 48, Color("5c2119"), 6.0 / view_zoom, true)
	draw_arc(unit.position, radius, angle - half, angle + half, 48, color, 2.5 / view_zoom, true)
	var core := unit.position + exposed.axis * radius
	draw_circle(core, 7.0 / view_zoom, Color("5c2119"))
	draw_circle(core, 4.5 / view_zoom, color)


func _draw_screen_space_units() -> void:
	BattleFigureDraw.draw_all(self)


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


func _size_multiplier(unit: BattleUnitState) -> float:
	return 1.35 if unit.get_status("consumable_giant") != null else (0.75 if unit.get_status("consumable_small") != null else 1.0)


func _display_token_radius(unit: BattleUnitState) -> float:
	# 保留小尺寸下可点的中心区域，落脚和射程仍按真实格子处理。
	return maxf(unit.token_radius, 20.0 / maxf(view_zoom, 0.01)) * _size_multiplier(unit)


func _in_transit(unit: BattleUnitState) -> bool:
	if observing or effect_player == null:
		return false
	if effect_player.cathedral.focus(unit) or (effect_player.actions.has(unit) and effect_player.performing(unit)):
		return true
	var track := effect_player.figures.tracks.get(unit) as BattleFigureMotion.Track
	return track != null and track.walking() and track.path[-1].is_equal_approx(unit.position)


## 引线放在人物后面，前排出手时始终能看清脸和武器。
func _draw_unit_label_links(layout: BattleTokenLabels) -> void:
	for entry in layout.labels:
		if not entry.shifted or _in_transit(entry.unit):
			continue
		var origin: Vector2 = entry.origin
		var rect: Rect2 = entry.rect
		var end := origin.clamp(rect.position, rect.end)
		var start := origin + origin.direction_to(end) * float(entry.radius)
		draw_line(start, end, BattleMapMarks.INK, 3.0, true)
		draw_line(start, end, BattleMapMarks.GOLD, 1.0, true)


func _draw_screen_space_unit_labels(layout: BattleTokenLabels, font: Font, focus: Variant) -> void:
	_badge_rects.clear()
	for entry in layout.labels:
		# 行进时只携带小血条。落地后再展开完整名牌，避免数字先跳到空格或沿途挡住旁人。
		if _in_transit(entry.unit):
			continue
		if entry.intent == null:
			_draw_unit_label(entry.unit, font, entry.rect)
		else:
			var intent := entry.intent as BattleThreat
			_badge_rects[entry.unit] = entry.rect
			var focused: bool = focus != null and (focus == entry.unit or focus == intent.first or focus in intent.locks)
			BattleThreatOverlay.draw_badge(self, font, entry.rect, intent, focused)
	if layout.legend.has_area():
		BattleThreatOverlay.draw_legend(self, font, layout.legend)


func _unit_label_text(unit: BattleUnitState) -> String:
	var hp := "%d/%d" % [unit.get_current_health(), unit.get_max_health()]
	return hp if unit.uses_enemy_moves() else hp + " · %d牌" % unit.hand.size()


func _unit_label_rect(unit: BattleUnitState, font: Font) -> Rect2:
	var label_position := Vector2(map_to_screen(unit.position).x, BattleFigureDraw.bounds(self, unit).end.y + 8)
	var width := font.get_string_size(_unit_label_text(unit), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14
	if unit.get_armor_stacks() > 0:
		width += font.get_string_size(str(unit.get_armor_stacks()), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 19
	return Rect2((label_position - Vector2(width * 0.5, 0)).round(), Vector2(ceilf(width), 22))


func _draw_unit_label(unit: BattleUnitState, font: Font, rect: Rect2) -> void:
	var hp := "%d/%d" % [unit.get_current_health(), unit.get_max_health()]
	var ratio := clampf(float(unit.get_current_health()) / maxi(1, unit.get_max_health()), 0, 1)
	var color := Color("e58369") if unit.faction == BattleUnitState.Faction.ENEMY else Color("80d6b7")
	if ratio <= 0.25:
		color = Color("ff5e49")
	BattleMapMarks.plaque(self, rect, Color("ab9466"))
	var bar := Rect2(rect.position + Vector2(4, 2), Vector2(rect.size.x - 8, 3))
	draw_rect(bar, Color("563332"))
	bar.size.x = roundf(bar.size.x * ratio)
	draw_rect(bar, color)
	bar.size.y = 1
	draw_rect(bar, color.lightened(0.4))
	var at := rect.position + Vector2(7, 18)
	draw_string(font, at, hp, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, BattleMapMarks.PAPER)
	at.x += font.get_string_size(hp, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	if unit.get_armor_stacks() > 0:
		var armor := str(unit.get_armor_stacks())
		BattleMapMarks.shield(self, at + Vector2(10, -5), 0.77)
		draw_string(font, at + Vector2(18, 0), armor, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("b3ddec"))
		at.x += 19 + font.get_string_size(armor, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	if not unit.uses_enemy_moves():
		BattleMapMarks.cards(self, at + Vector2(11, -5))
		draw_string(font, at + Vector2(19, 0), str(unit.hand.size()), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, BattleMapMarks.PAPER)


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
	_clear_threat_hover()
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
	var headroom := maxf(margin, map_to_screen(unit.position).y - BattleFigureDraw.bounds(self, unit).position.y + 5.0)
	var safe := _get_fit_safe_rect().grow_individual(-margin, -headroom, -margin, -margin)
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


func _can_inspect() -> bool:
	return controller != null and controller.phase == BattleController.Phase.BATTLE \
		and (battle_scene == null or battle_scene.input_mode == BattleScene.InputMode.NONE)


func _inspect_at(at_position: Vector2) -> Variant:
	var cell := controller.map_data.map_to_cell(_pick_map_position(at_position, true))
	var unit := controller.get_unit_at_cell(cell)
	if unit != null:
		return unit
	for enemy in _badge_rects:
		if _badge_rects[enemy].has_point(at_position) and enemy.is_alive() and enemy.is_deployed:
			return enemy
	return controller.get_battle_object_at_cell(cell)


func _get_tooltip(at_position: Vector2) -> String:
	if controller == null or controller.map_data == null:
		return ""
	var cell := controller.map_data.map_to_cell(_pick_map_position(at_position, true))
	var ground := controller.get_cell_detail_text(cell)
	if _can_inspect():
		var target: Variant = _inspect_at(at_position)
		if target is BattleUnitState and EnemyIntentPresentation.has_turn(target):
			var body := BattleThreat.new(controller, target).details()
			return body if ground.is_empty() else body + "\n\n" + ground
	return ground


func _make_custom_tooltip(for_text: String) -> Object:
	if for_text.strip_edges().is_empty():
		return null
	var panel := PanelContainer.new()
	var style := BattleTheme.panel(BattleMapMarks.INK, BattleMapMarks.GOLD)
	style.set_content_margin_all(8.0)
	panel.add_theme_stylebox_override("panel", style)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 1)
	panel.add_child(lines)
	for row in for_text.split("\n"):
		var line := Label.new()
		var color := BattleMapMarks.PAPER
		if row.begins_with("第一仇恨"):
			color = BattleMapMarks.THREAT
		elif row.begins_with("点名") or row.begins_with("已锁定"):
			color = BattleMapMarks.LOCK
		elif lines.get_child_count() == 0:
			color = BattleMapMarks.GOLD
		line.text = row
		line.add_theme_color_override("font_color", color)
		line.add_theme_font_size_override("font_size", 14)
		lines.add_child(line)
	return panel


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
	# 先保留中心的选取热区，再检查伸到格外的头顶和武器。地面操作不经过这里。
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
	for unit in controller.units:
		if not unit.is_deployed or not unit.is_alive() or not BattleFigureDraw.contains(self, unit, local_position):
			continue
		if nearest == null or unit.position.y >= nearest.position.y:
			nearest = unit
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
