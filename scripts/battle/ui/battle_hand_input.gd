extends Control
class_name BattleHandInput

# 一次按下只产生一次点击或一次拖放。战场负责命中和预览，Scene 负责提交和分步选择。
const DRAG_DISTANCE := 8.0
const TARGET_MODES := [BattleScene.InputMode.MOVE, BattleScene.InputMode.CARD_TARGET, BattleScene.InputMode.CARD_LANDING]
var battle: BattleScene
var hud: BattleBottomHud
var _hovered: BattleCardButton
var _source: BattleCardButton
var _unit: BattleUnitState
var _origin: Vector2
var _pressed_dash := false
var _grip: Vector2
var _grip_zoom: float
var _pointer: Vector2
var _dragging := false
var _aiming := false
var _show_arrow := false
var _legal := false
var _new_cards: Array[BattleHandCard] = []
var _last_zone: Dictionary[CardData, Control] = {}
var _arriving_from: Dictionary[BattleHandCard, Control] = {}


func setup(scene: BattleScene, bottom: BattleBottomHud) -> void:
	battle = scene
	hud = bottom
	name = "HandInput"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 21
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_watch(hud.movement_card)
	hud.hand_list.child_entered_tree.connect(_watch)
	hud.hand_list.sort_children.connect(_layout)
	hud.item_rect_changed.connect(_hud_resized, CONNECT_DEFERRED)
	hud.hand_scroll.resized.connect(_fit_spacing)
	hud.hand_list.item_rect_changed.connect(_layout, CONNECT_DEFERRED)
	hud.hand_scroll.get_h_scroll_bar().value_changed.connect(_scrolled)
	mouse_exited.connect(_leave_cap)
	get_window().focus_exited.connect(cancel_drag)


func _watch(child: Node) -> void:
	if not child is BattleCardButton:
		return
	var button := child as BattleCardButton
	# Button 仍处理键盘激活。鼠标释放统一在 _input 接收，能捕获落在按钮外的松手。
	button.button_mask = 0
	button.gui_input.connect(_press.bind(button))
	button.mouse_entered.connect(_hover.bind(button))
	button.mouse_exited.connect(_leave.bind(button))
	if child is BattleHandCard:
		child.departing.connect(_depart.bind(child))
		_new_cards.append(child)


func _fit_spacing() -> void:
	var count := hud.hand_list.get_child_count()
	var width := BattleCardButton.EXTENT.x
	# 先减小间距，再部分重叠。每张牌至少露出费用角，超长手牌仍可滚动。
	var spacing := 8
	if count > 1:
		spacing = clampi(floori((hud.hand_scroll.size.x - width) / (count - 1)) - int(width), -42, 8)
	if hud.hand_list.get_theme_constant("separation") != spacing:
		hud.hand_list.add_theme_constant_override("separation", spacing)


func _arrival_point(slot: BattleHandCard) -> Vector2:
	# 刚弃掉又立即回手的牌直接从当前画面折返，不能同时留下两张纸面。
	for flight in get_children():
		if flight.get_meta("card", null) == slot.card and not flight.is_queued_for_deletion():
			var point: Vector2 = flight.get_global_rect().get_center()
			flight.hide()
			flight.queue_free()
			return point
	var zone: Control = _arriving_from.get(slot, hud.deck_button)
	return zone.get_global_rect().get_center()


func _layout() -> void:
	var bounds := hud.hand_scroll.get_global_rect()
	var drawn := 0
	for child in hud.hand_list.get_children():
		if child is BattleHandCard:
			var in_view := bounds.has_point(child.get_global_rect().get_center())
			var arriving := _new_cards.has(child)
			child.place_after_layout(_arrival_point(child) if arriving else Vector2.ZERO, minf(0.016 * drawn, 0.09), in_view)
			if arriving and in_view:
				drawn += 1
	_new_cards.clear()
	_arriving_from.clear()


func _hud_resized() -> void:
	hud.movement_card.align_to_slot()
	_layout()


func _scrolled(_amount: float) -> void:
	if _hovered != null:
		_hover(null)


func refresh() -> void:
	_fit_spacing()
	for slot in _new_cards:
		if _last_zone.has(slot.card):
			_arriving_from[slot] = _last_zone[slot.card]
	_last_zone.clear()
	var unit := hud.bound_unit
	if unit != null and unit.faction == BattleUnitState.Faction.PLAYER:
		for card in unit.discard_pile:
			_last_zone[card] = hud.discard_button
		for card in unit.mana_zone:
			_last_zone[card] = hud.character_resource_label
		for card in unit.enchant_zone:
			_last_zone[card] = hud.enchant_button
	if _source != null and not _can_continue():
		cancel_drag()
	for slot in hud.hand_list.get_children():
		if slot is BattleHandCard and slot.playing and not battle.controller.cards_in_flight.has(slot.card.get_instance_id()):
			slot.finish_play()
	_update_arrow()


func played(card: CardData) -> void:
	for slot in hud.hand_list.get_children():
		if slot is BattleHandCard and slot.card == card:
			if _hovered == slot:
				_hover(null)
			slot.mark_played()
			return


func _depart(slot: BattleHandCard) -> void:
	_new_cards.erase(slot)
	_arriving_from.erase(slot)
	if slot == _source:
		cancel_drag()
	if slot == _hovered:
		_hover(null)
	if battle.pending_card == slot.card and battle.pending_play_mode != CardEnums.CardPlayMode.MOMENTUM:
		battle._clear_input()
	var unit := slot.owner_unit
	if unit == null or unit.hand.has(slot.card):
		return
	var destination: Control
	var consumed := unit.exiled_pile.has(slot.card)
	if unit.discard_pile.has(slot.card):
		destination = hud.discard_button
	elif unit.draw_pile.has(slot.card):
		destination = hud.deck_button
	elif unit.mana_zone.has(slot.card):
		destination = hud.character_resource_label
	elif unit.enchant_zone.has(slot.card):
		destination = hud.enchant_button
	elif slot.card.bound_curse_instance != null and unit.curse_zone.has(slot.card.bound_curse_instance):
		destination = hud.curse_button
	if not consumed and destination == null:
		return
	if not slot.paper.top_level and not hud.hand_scroll.get_global_rect().intersects(slot.get_global_rect()):
		return
	var point := slot.paper.get_global_rect().get_center() + Vector2(0, -73) if consumed else destination.get_global_rect().get_center()
	slot.paper.set_meta("card", slot.card)
	slot.depart(self, point, consumed)


func _hover(button: BattleCardButton) -> void:
	if _hovered == button or _dragging:
		return
	if _hovered != null:
		_hovered.preview_ended.emit()
	_hovered = button
	if _hovered != null:
		_hovered.preview_requested.emit()
	hud.movement_card.set_lift(button == hud.movement_card)
	for slot in hud.hand_list.get_children():
		if not slot is BattleHandCard:
			continue
		var shift := 0.0
		if button != null and button != slot:
			var distance: int = slot.get_index() - (button.get_index() if button is BattleHandCard else -1)
			var reach := 12.0 if absi(distance) == 1 else (5.0 if absi(distance) == 2 else 0.0)
			var bounds := hud.hand_scroll.get_global_rect()
			var rect: Rect2 = slot.get_global_rect()
			if bounds.encloses(rect):
				shift = clampf(signi(distance) * reach, bounds.position.x - rect.position.x, bounds.end.x - rect.end.x)
		slot.set_lift(button == slot, shift)


func _leave(button: BattleCardButton) -> void:
	if button == _hovered and not _has_point(get_local_mouse_position()):
		_hover(null)


# 扩出的牌头也可点击。手牌行内仍按固定卡槽命中，避免牌在指针下挤来挤去。
func _has_point(point: Vector2) -> bool:
	if _hovered == null or _dragging or _hovered.playing:
		return false
	var row: Rect2 = hud.movement_card.get_global_rect().merge(hud.hand_scroll.get_global_rect())
	return not row.has_point(point) and _hovered.paper.get_global_rect().has_point(point)


func _leave_cap() -> void:
	if _hovered != null and not _hovered.get_global_rect().has_point(get_global_mouse_position()):
		_hover(null)


func _gui_input(event: InputEvent) -> void:
	if _hovered == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		accept_event()
		_hovered.inspect()
	else:
		_press(event, _hovered)


func _press(event: InputEvent, button: BattleCardButton) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
		return
	if battle.battle_menu.visible or button.playing:
		return
	_source = button
	_pressed_dash = button is MovementActionCard and button.is_dash
	_unit = battle.controller.current_unit
	_origin = _pointer


func _input(event: InputEvent) -> void:
	if not is_instance_valid(battle):
		return
	if event is InputEventMouse:
		_pointer = event.position
	var right_cancel: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
	if _source == null:
		if right_cancel and battle.input_mode in TARGET_MODES and _over_board():
			battle._clear_input()
			battle._refresh()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion:
			# 滚动或调整分辨率后，Godot 可能仍认定指针在原按钮内，不再发送 enter。
			if _hovered == null:
				var beneath := get_viewport().gui_get_hovered_control() as BattleCardButton
				if beneath != null and hud.is_ancestor_of(beneath):
					_hover(beneath)
			_update_arrow()
		return
	if event is InputEventKey and (event.keycode == KEY_F1 or event.is_action("ui_accept")):
		get_viewport().set_input_as_handled()
		return
	if right_cancel or event.is_action_pressed("ui_cancel"):
		cancel_drag()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		_track()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if event.canceled:
			cancel_drag()
		else:
			_track()
			_drop()


func _can_continue() -> bool:
	var controller := battle.controller
	return _unit != null and _unit == controller.current_unit and _unit.faction == BattleUnitState.Faction.PLAYER \
		and controller.phase == BattleController.Phase.BATTLE and controller.turn_flow_state == BattleController.TurnFlowState.ACTIVE \
		and not battle.battle_menu.visible and not controller.is_resolving_actions() \
		and (not _source is BattleHandCard or _unit.hand.has(_source.card))


func _track() -> void:
	if not _dragging:
		if _origin.distance_to(_pointer) < DRAG_DISTANCE:
			return
		if not _can_continue() or not battle.begin_hand_drag(_source.card if _source is BattleHandCard else null):
			cancel_drag()
			return
		var rect := _source.paper.get_global_rect()
		_grip = rect.get_center() - _origin if rect.has_point(_origin) else Vector2.ZERO
		_grip_zoom = clampf(_source.paper.scale.x, 1.0, BattleCardButton.LIFT_SCALE)
		_hover(null)
		battle.battle_hud_root.dismiss_detail()
		_dragging = true
		_aiming = battle.input_mode in TARGET_MODES
		battle.map_view.invalidate_preview_cache()
		battle.battle_hud_root.refresh_view()
		var hint := "在战场松开继续" if not _aiming else "松开选择目标"
		if battle.input_mode in [BattleScene.InputMode.MOVE, BattleScene.InputMode.CARD_LANDING]:
			hint = "松开确认落点"
		battle.battle_hud_root.show_action_hint(hint + "　·　右键取消")
	# 拿起时保留抓牌的位置，拖离底栏后露出目标。只由本次输入的位置决定，不用追赶指针的 Tween。
	var side := -1.0 if _source is MovementActionCard or _origin.x >= size.x * 0.5 else 1.0
	var offset := Vector2(69 * side, 72) if _aiming else Vector2(0, -18)
	var travel := clampf((_origin.distance_to(_pointer) - DRAG_DISTANCE) / 170.0, 0, 1)
	var center := _pointer + _grip.lerp(offset, travel)
	var zoom := lerpf(_grip_zoom, 0.82 if _aiming else 1.18, travel)
	var margin := _source.size * zoom * 0.5 + Vector2(3, 3)
	_source.follow(center.clamp(margin, size - margin), zoom)
	var local := _pointer - battle.map_view.global_position
	if battle.input_mode == BattleScene.InputMode.MOVE:
		battle.map_view._update_movement_hover(local)
	elif _aiming:
		battle.map_view.queue_redraw()
	_update_arrow()


func _over_board() -> bool:
	if not battle.map_view.get_global_rect().has_point(_pointer) or _pointer.y >= hud.global_position.y or _has_point(_pointer):
		return false
	for control in [battle.battle_hud_root.menu_button, battle.battle_hud_root.warning_picker, battle.battle_hud_root.turn_order_bar, battle.battle_hud_root.detail_panel]:
		if control.visible and control.get_global_rect().has_point(_pointer):
			return false
	return not battle.battle_menu.visible


func _drop() -> void:
	if _source == null:
		return
	var source := _source
	if not _dragging:
		var changed: bool = source is MovementActionCard and (_pressed_dash != source.is_dash or battle.controller.current_unit != _unit)
		_reset()
		if changed:
			return
		if source._has_point(_pointer - source.global_position) or (source == _hovered and _has_point(_pointer)):
			source.pressed.emit()
		return
	var local := _pointer - battle.map_view.global_position
	if not _can_continue() or not _over_board() or (_aiming and not battle.map_view.is_legal_target_at(local)):
		cancel_drag()
		return
	var aiming := _aiming
	_reset()
	source.release_paper()
	if aiming:
		battle.handle_map_click(battle.map_view._pick_map_position(local), true)
	else:
		battle._select_card(source.card)


func cancel_drag() -> void:
	_hover(null)
	if _source == null:
		return
	var source := _source
	var dragging := _dragging
	_reset()
	if dragging:
		source.release_paper()
		battle._clear_input()
		battle.map_view.invalidate_preview_cache()
		battle.map_view.queue_redraw()
		battle._schedule_refresh()


func _reset() -> void:
	if _dragging:
		battle.battle_hud_root.battle_message_panel.hide()
	_source = null
	_unit = null
	_dragging = false
	_aiming = false
	_show_arrow = false
	queue_redraw()


func _update_arrow() -> void:
	var was_visible := _show_arrow
	# 步行直接在地图上描出实际路线，避免另一条指向落点的曲线盖住地形和消耗。
	_show_arrow = battle.input_mode in [BattleScene.InputMode.CARD_TARGET, BattleScene.InputMode.CARD_LANDING] and _over_board()
	if _show_arrow:
		_legal = battle.map_view.is_legal_target_at(_pointer - battle.map_view.global_position)
	if was_visible or _show_arrow:
		queue_redraw()


func _draw() -> void:
	if not _show_arrow or battle.input_mode not in TARGET_MODES:
		return
	var start := Vector2.INF
	for slot in hud.hand_list.get_children():
		if slot is BattleHandCard and slot.card == battle.pending_card:
			start = slot.get_global_rect().get_center()
			break
	if start == Vector2.INF:
		return
	start.y -= 55
	var rise := (start.y - _pointer.y) * 0.45
	var bend := start + Vector2.UP * rise
	var approach := _pointer + Vector2.DOWN * rise
	var direction := approach.direction_to(_pointer)
	var tip := _pointer - direction * 14
	var end := tip - direction * 11
	var path := PackedVector2Array()
	for i in range(25):
		path.append(start.bezier_interpolate(bend, approach, end, i / 24.0))
	var ink := Color("142022c0")
	var color := Color("ffe1a0")
	if not _legal:
		color = BattleTheme.DANGER
	draw_polyline(path, ink, 5.0, true)
	draw_polyline(path, color, 2.0, true)
	var fin := direction.orthogonal() * 6.5
	draw_colored_polygon(PackedVector2Array([tip, end + fin, end - fin]), color)
	draw_arc(_pointer, 13, 0, TAU, 28, color, 1.5, true)
	if not _legal:
		draw_line(_pointer + Vector2(-6, 6), _pointer + Vector2(6, -6), color, 2, true)
