extends Node

const IDS := ["druid_spirit_reserve", "druid_mana_claw", "druid_root_guard", "druid_wild_pounce"]
var failures := 0

# Capture the production renderer's cell output, without drawing outside a canvas callback.
class PreviewProbe extends BattleMapView:
	var cells: Array[Vector2i] = []
	func _draw_hex_cell(cell: Vector2i, _fill: Color, _stroke: Color) -> void:
		cells.append(cell)
	func _draw_target_marker(_unit: BattleUnitState) -> void:
		pass

func _ready() -> void:
	_check_fixed_range_preview()
	await _check_faces()
	await _check_pounce_input()
	print("DRUID_COMMON_UI: " + ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)

func _check_fixed_range_preview() -> void:
	for id in ["druid_mana_claw", "druid_root_guard", "battle_charge"]:
		var f := DruidExpansionFixture.make("druid_mana_claw", false)
		var card := load("res://resources/cards/%s.tres" % id) as CardData
		f.u.character_state.weapon_equipment = load("res://resources/items/druid_rise_eagle.tres") as EquipmentData
		f.u.equipment_runtime_states.clear()
		f.c.surface_state.create_advanced_surface(f.u.cell, BattleSurfaceState.Element.SANDSTORM, 1)
		var probe := PreviewProbe.new()
		probe.controller = f.c
		probe._draw_card_target_preview({"pending_card": card, "pending_equipment_slot": "weapon", "pending_target_type": CardEnums.TargetType.SINGLE})
		var radius := card.get_effective_range(f.u, "weapon")
		var edge := Vector2i(f.u.cell.x + radius, f.u.cell.y)
		_expect(probe.cells.has(edge), "fixed/charge radius preview ignores departure weapon cap: " + id)
		probe.free()

func _check_faces() -> void:
	var encyclopedia := CardEncyclopedia.new()
	encyclopedia.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(encyclopedia)
	await get_tree().process_frame
	for dimensions in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		get_window().size = dimensions
		get_window().content_scale_size = dimensions
		for id in IDS:
			var card := load("res://resources/cards/%s.tres" % id) as CardData
			for inverse in [false, true]:
				encyclopedia.show_card(card, inverse)
				await get_tree().process_frame
				_expect(encyclopedia.detail_title.text == (card.inverted_name if inverse else card.card_name), "detail shows correct face")
				_expect(encyclopedia.detail_rules.text == (card.inverted_resolution_rules if inverse else card.resolution_rules), "detail uses explicit face rulings")
				_expect(encyclopedia._page.face.rarity == CardEnums.Rarity.COMMON and encyclopedia.detail_title.tooltip_text == "普通", "frame and tooltip identify common cards")
				_expect(not encyclopedia.detail_meta.text.contains("普通"), "rarity is not repeated in the text")
				await _capture("%s-%s-%d.png" % [id, "inverse" if inverse else "upright", dimensions.x])
	encyclopedia.queue_free()
	await get_tree().process_frame

func _check_pounce_input() -> void:
	get_window().size = Vector2i(1280, 720)
	get_window().content_scale_size = Vector2i(1280, 720)
	var scene := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	add_child(scene)
	await get_tree().process_frame
	var c := scene.controller
	c.resolution_runner.timing.enabled = false
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	var u: BattleUnitState
	for unit in c.player_units:
		if unit.is_druid():
			u = unit
	for unit in c.units:
		unit.is_deployed = false
	u.is_deployed = true
	u.set_hex_cell(Vector2i(4, 4), c.map_data)
	u.current_ap = 10
	u.set_druid_transformed(true)
	u.clear_mana()
	u.gain_mana(1)
	c.current_unit = u
	var target := c.enemy_units[0] as BattleUnitState
	target.is_deployed = true
	target.set_hex_cell(Vector2i(7, 4), c.map_data)
	var card := (load("res://resources/cards/druid_wild_pounce.tres") as CardData).duplicate(true)
	u.hand.assign([card])
	_expect(c.can_play_card_with_mode(u, card, CardEnums.CardPlayMode.NORMAL), "pounce is selectable before target")
	scene.pending_card = card
	scene.pending_extra_context = {"pay_resonance":true}
	scene.pending_equipment_slot = "weapon"
	scene.input_mode = BattleScene.InputMode.CARD_TARGET
	scene._handle_card_target(target.cell, target)
	_expect(scene.input_mode == BattleScene.InputMode.CARD_LANDING, "pounce enters shared landing UI")
	_expect(u.current_ap == 10 and u.get_available_mana() == 1, "target click does not pay mana or AP")
	await _capture("pounce-landing.png")
	scene._clear_input()
	_expect(u.current_ap == 10 and u.get_available_mana() == 1, "cancel pounce preserves resources")
	scene.pending_card = card
	scene.pending_extra_context = {"pay_resonance":true}
	scene.pending_equipment_slot = "weapon"
	scene.input_mode = BattleScene.InputMode.CARD_TARGET
	scene._handle_card_target(target.cell, target)
	scene._handle_card_landing(Vector2i(7, 5))
	_expect(u.cell == Vector2i(7, 5) and u.current_ap == 8 and u.get_available_mana() == 0, "second click executes pounce")
	# Exercise the real hand/discard selector after returning to human form.
	u.set_druid_transformed(false)
	c.resolve_effect_queue()
	var reserve := (load("res://resources/cards/druid_spirit_reserve.tres") as CardData).duplicate(true)
	u.hand.assign([reserve, CardData.new()])
	u.discard_pile.append(CardData.new())
	_expect(c.play_card(u, reserve, []), "reserve opens zone selection")
	scene._refresh()
	await get_tree().process_frame
	_expect(c.resolution_runner.has_pending_hand_card_choice(), "zone selection remains attached to action")
	await _capture("reserve-zone-choice.png")
	c.resolution_runner.cancel_pending_hand_card_choice()
	scene.queue_free()
	await get_tree().process_frame

func _capture(filename: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-card-ui") or DisplayServer.get_name() == "headless":
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var directory := DiagnosticArtifacts.path("screenshots/druid_common_ui")
	DirAccess.make_dir_recursive_absolute(directory)
	_expect(get_viewport().get_texture().get_image().save_png(directory.path_join(filename)) == OK, "capture succeeds")

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("DRUID_COMMON_UI: FAIL " + message)
