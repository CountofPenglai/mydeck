extends Node

## All writes go to dedicated diagnostic slots. Run with --main-menu-diagnostics
## and optionally --capture to record the composed screens with a real renderer.
const OUT := "screenshots/folio-interaction"
var failures := 0
var _session := AdventureSessionService.new()
var _navigation := GameNavigationService.new()
var _snap := false


func _ready() -> void:
	_session.save_store = DiagnosticArtifacts.chapter_store("folio_interaction_diagnostic")
	_session.save_store.delete_save()
	_navigation.session = _session
	_navigation.scene_switcher = func(_path: String) -> Error: return OK
	add_child(_navigation)
	_snap = OS.get_cmdline_user_args().has("--capture") and DisplayServer.get_name() != "headless"
	if _snap:
		DirAccess.make_dir_recursive_absolute(DiagnosticArtifacts.path(OUT))
	_check_presentation()
	await _party()
	if _session.current_run != null:
		await _map()
	await _battle()
	_session.save_store.delete_save()
	_session.free()
	print("FOLIO_INTERACTION: ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(0 if failures == 0 else 1)


func _check_presentation() -> void:
	var track := FolioMotion._song.stream as AudioStreamWAV
	_check(track != null and track.get_length() > 30.0, "title track loaded")
	for event in FolioMotion.CUES:
		var sound := FolioMotion._sounds.get(event) as AudioStreamWAV
		_check(sound != null and sound.get_length() > 0.0, "playable cue " + str(event))
	if OS.get_cmdline_user_args().has("--main-menu-diagnostics"):
		FolioMotion.save_preferences(1, false, false)
		_check(is_equal_approx(FolioMotion.duration(1.0), 0.6), "short motion")
		FolioMotion.save_preferences(2, false, false)
		_check(FolioMotion.duration(1.0) == 0.0, "instant motion")
		FolioMotion.save_preferences(0, true, true)
		_check(FolioMotion.duration(1.0) == 1.0, "default motion")


func _party() -> void:
	var menu := preload("res://scenes/main_menu_scene.tscn").instantiate() as MainMenuScene
	menu.session = _session
	menu.navigation = _navigation
	add_child(menu)
	await _capture("title")
	menu.register_button.pressed.emit()
	var page = menu.page
	_check(page.members.size() == 3 and page.start.disabled == false, "default party ready")
	await _capture("register")
	page._inspect(load("res://resources/cards/druid_verdant_strike.tres") as CardData)
	var preview := page.get_node("StartingCard") as PopupPanel
	await _capture("starting-card")
	_check(is_instance_valid(preview) and preview.visible and not page.start.disabled, "read a starting card without changing attributes")
	if is_instance_valid(preview):
		preview.hide()
	await get_tree().process_frame
	var expected := [[7,4,4], [4,7,4], [4,4,7]]
	for i in 3:
		var entry: ExpeditionMember = page.members[i]
		_check(entry.values == expected[i] and entry.remaining() == 0, "template point budget")
		_check(not entry.can_adjust(1, 1), "no overspend")
		var lower := entry.values.find(4)
		entry.adjust(lower, -1)
		_check(entry.values[lower] == 3 and not entry.can_adjust(lower, -1), "no underflow")
		entry.reset()
	var first: ExpeditionMember = page.members.front()
	var before := first.preview.get_max_health()
	var controls := page.fields.front().get_parent().get_parent().get_child(2) as Control
	controls.get("_minus")[0].pressed.emit()
	_check(page.start.disabled and first.preview.current_health < before, "pending allocation and live health")
	controls.get("_plus")[2].pressed.emit()
	_check(not page.start.disabled and first.values == [6,4,5], "one for one redistribution")
	page.fields.front().text = "霜原守夜人"
	page.seed_input.text = "864203"
	await _capture("point-buy")
	page.start.pressed.emit()
	var saved := _session.save_store.load_run()
	_check(saved != null, "party saved")
	if saved == null:
		menu.free()
		return
	var hero := saved.party[0]
	_check(saved.run_seed == 864203 and hero.get_character_name() == "霜原守夜人", "seed and name survive reload")
	_check(hero.get_strength() == 6 and hero.get_intelligence() == 5 and hero.current_health == hero.get_max_health(), "saved build")
	first.reset()
	_check(first.values == expected.front() and first.preview.get_max_health() == before, "restore default")
	var same := AdventureRunLifecycle.build_run(864203, _session.definition)
	_check(same.random_streams.to_dict() == saved.random_streams.to_dict(), "register has no RNG cost")
	_check(same.party[0].get_character_name() == "阿兰" and same.party[0].get_strength() == 7, "shared template unchanged")
	get_tree().scene_changed.emit()
	var bytes := FileAccess.get_file_as_string(_session.save_store.save_path)
	page.start.pressed.emit()
	_check(menu.new_game_confirmation.visible, "second departure requires confirmation")
	menu.new_game_confirmation.hide()
	_check(bytes == FileAccess.get_file_as_string(_session.save_store.save_path), "cancel leaves original file intact")
	first.adjust(0, -1)
	_check(not _session.start_new_game(123, true, page.members).ok, "reject unspent points at start")
	first.reset()
	first.travel_name = page.members[1].travel_name
	_check(not _session.start_new_game(123, true, page.members).ok, "reject duplicate names at start")
	_check(bytes == FileAccess.get_file_as_string(_session.save_store.save_path), "invalid roster preserves the save")
	page.back_requested.emit()
	menu.continue_button.grab_focus()
	await _capture("chapter-one")
	menu.encyclopedia_button.pressed.emit()
	var catalog := menu.page as CardEncyclopedia
	await _capture("library")
	catalog.class_tabs.current_tab = CardEnums.CardClass.DRUID - 1
	catalog.search_edit.text = "万灵低语"
	catalog.refresh_cards()
	catalog.orientation_button.pressed.emit()
	_check(catalog.inverted and catalog.detail_title.text == "盘根守望", "read reverse side from catalog")
	await _capture("catalog")
	catalog.back_requested.emit()
	menu.free()
	_session.current_run = saved


func _map() -> void:
	var map := preload("res://scenes/adventure_map_scene.tscn").instantiate() as AdventureMapScene
	map.session = _session
	map.navigation = _navigation
	add_child(map)
	var run := _session.current_run
	var id := run.party[0].adventure_character_id
	await _capture("river")
	map._show_talents(id)
	await _capture("talents")
	map._hide_modal()
	map._show_deck(id)
	await _capture("deck")
	map._hide_modal()
	map._show_inventory(id)
	await _capture("equipment")
	map._show_equipment_detail(run.party[0].get_active_weapon_equipment(), {"polished": true})
	await _capture("bag-gear")
	var weapon := load("res://resources/items/druid_star_firefly.tres") as EquipmentData
	map._show_equipment_detail(weapon)
	var inspector := map.modal_body.get_child(0).get_child(1) as EquipmentInspection
	var front := inspector.title.text
	inspector.flip.pressed.emit()
	await _capture("gear-back")
	_check(weapon.item_name == front and inspector.title.text == weapon.back_face.item_name and inspector._art.texture == weapon.back_face.icon, "read alternate weapon without changing equipped face")
	map._hide_modal()
	var sentry: AdventureRoomState = run.floor_state.rooms.filter(func(r): return r.room_type == AdventureEnums.RoomType.MYSTERY)[0]
	sentry.room_type = AdventureEnums.RoomType.EVENT
	sentry.content_id = "sentry"
	sentry.runtime_data.clear()
	run.floor_state.current_room_id = sentry.room_id
	ChapterEvents.prepare(run, sentry)
	var cards_before := run.party[0].deck.size()
	map._begin_event_option("drill", [run.party[0].adventure_character_id])
	await _capture("drill")
	_check(cards_before == run.party[0].deck.size(), "reading does not commit an event choice")
	map._hide_modal()
	for kind in [AdventureEnums.RoomType.SHELTER, AdventureEnums.RoomType.ALTAR, AdventureEnums.RoomType.SHOP]:
		for room in run.floor_state.rooms:
			if room.room_type != kind or room.is_black_market():
				continue
			room.content_revealed = true
			room.visited = true
			run.floor_state.current_room_id = room.room_id
			map.selected_room_id = room.room_id
			map._refresh()
			match kind:
				AdventureEnums.RoomType.SHELTER:
					room.rest_used = true
					room.runtime_data.actions = []
					room.runtime_data.supplies = ChapterEvents.supplies(run, 3)
					run.party[1].current_health -= 4
					map._refresh()
					await _capture("camp")
					map._begin_event_option("bandage")
					await _capture("bandage")
					map._show_infusion_cards()
					await _capture("infusion")
				AdventureEnums.RoomType.ALTAR:
					run.party[0].acquire_curse(CurseCatalog.find("blood"))
					var report := run.party[0].acquire_curse(CurseCatalog.find("cripple"))
					report.transform_to_report()
					report.report_active = true
					map._show_curse_zone(id)
					await _capture("curse-zone")
					map._open_altar(false)
					await _capture("altar")
				AdventureEnums.RoomType.SHOP:
					var stock := _session.get_shop_stock()
					_check(not stock.is_empty(), "shop has stock")
					if stock.is_empty(): break
					var before := run.random_streams.to_dict()
					var gold := run.gold
					map._open_market(0)
					var shelf := map.market
					_check(before == run.random_streams.to_dict() and run.gold == gold, "browsing is read-only")
					for index in stock.size():
						if stock[index].kind == "equipment":
							shelf._buttons[index].hover.emit(false)
							shelf._read_hover()
							await _capture("shop-gear")
							break
					_check(before == run.random_streams.to_dict() and run.gold == gold, "gear preview is read-only")
					var affordable := -1
					for i in stock.size():
						if gold >= stock[i].price and stock[i].kind == "card":
							affordable = i
							break
					_check(affordable >= 0, "shop fixture has an affordable card")
					if affordable >= 0:
						shelf._buttons[affordable].hover.emit(false)
						shelf._read_hover()
						await _capture("shop")
						_check(not shelf._sheet.pinned, "hover never blocks buying")
						shelf._buttons[affordable].pressed.emit()
						var bought := _session.save_store.load_run()
						_check(bought != null and bought.gold == gold - stock[affordable].price and bought.floor_state.get_current_room().shop_stock[affordable].sold, "shop persists purchase")
			map._hide_modal()
			break
	run = _session.current_run
	run.floor_index = 1
	run.floor_state = AdventureMapGenerator.new().generate(run.run_seed, 1, _session.definition, run.random_streams)
	map.selected_room_id = run.floor_state.current_room_id
	map._refresh()
	await _capture("stronghold")
	map.free()


func _battle() -> void:
	var battle := preload("res://scenes/battle_scene.tscn").instantiate() as BattleScene
	add_child(battle)
	await get_tree().process_frame
	var controller := battle.controller
	var bottom := battle.battle_hud_root.bottom_hud as BattleBottomHud
	var unit := controller.player_units[2] as BattleUnitState
	controller.phase = BattleController.Phase.BATTLE
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	controller.current_unit = unit
	unit.is_deployed = true
	unit.add_card_to_mana_zone(CardRegistry.get_card(&"druid_021"), {"controller": controller, "unit": unit})
	unit.gain_mana(3, {"controller": controller, "unit": unit})
	var balance := unit.get_available_mana()
	battle._refresh()
	bottom.mana_pressed.emit()
	await _capture("mana")
	_check(battle._discard_popup.visible and battle._discard_popup._section == "mana", "mana browser opens")
	_check(unit.get_available_mana() == balance, "reading mana spends nothing")
	battle._discard_popup.hide()
	await get_tree().process_frame
	for i in 9:
		unit.draw_pile.append(CardRegistry.get_card(&"druid_017" if i % 2 == 0 else &"druid_021"))
	var ordered := unit.draw_pile.duplicate()
	bottom.deck_pressed.emit()
	await _capture("pile")
	_check(battle._discard_popup.visible and ordered == unit.draw_pile, "sorted catalog leaves draw order alone")
	battle._discard_popup.hide()
	await get_tree().process_frame
	var choice: BattleCardChoiceState = BattleCardChoiceState.create(unit, CardData.new(), 1, 2, "选择一至两张卡牌", Callable())
	choice.zones = PackedStringArray(["draw"])
	battle._zone_card_picker.show_choice(choice)
	var first_toggle := battle._zone_card_picker._gallery.grid.get_child(0).get_child(0) as Button
	first_toggle.button_pressed = true
	await _capture("selection")
	_check(battle._zone_card_picker._selected == [unit.draw_pile[0]], "duplicate cards retain instance identity")
	unit.draw_pile.clear()
	for id: StringName in [&"warrior_006", &"warrior_019", &"warrior_015", &"warrior_002", &"neutral_028"]:
		unit.draw_pile.append(CardRegistry.get_card(id))
	battle._zone_card_picker.show_choice(choice)
	await _capture("rarities")
	var view = battle._zone_card_picker._gallery
	_check(battle._zone_card_picker.visible and view.grid.get_child_count() == 5, "five-frame comparison")
	for i in view.grid.get_child_count():
		var button := view.grid.get_child(i).get_child(0) as Button
		var face := button.get_child(0) as BattleCardFace
		_check(button.toggle_mode and face.rarity == unit.draw_pile[i].rarity, "face preserves rarity")
	battle._zone_card_picker.hide()
	unit.draw_pile.assign(ordered)
	_check_sounds(battle, unit)
	unit.hand.append(load("res://resources/cards/monster_cards/blood_mouth.tres") as CardData)
	controller.turn_flow_state = BattleController.TurnFlowState.MANIFEST_PENDING
	battle._refresh_manifest_popup()
	await _capture("manifest")
	_check(battle._manifest_popup.visible and battle._manifest_view.grid.get_child_count() > 0, "manifest candidates use the card gallery")
	battle._manifest_popup.hide()
	controller.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	battle.queue_free()
	await get_tree().process_frame


func _check_sounds(battle: BattleScene, unit: BattleUnitState) -> void:
	var sounds: BattleSounds
	for child in battle.get_children():
		if child is BattleSounds:
			sounds = child
	_check(sounds != null, "combat sound listener attached")
	if sounds == null:
		return
	var controller := battle.controller
	var now := Time.get_ticks_msec() + 1000
	unit.gain_mana(1, {"controller": controller, "unit": unit})
	unit.draw_cards(0, controller.rng)
	_check(sounds.take_cue(now) == &"", "resource changes and empty draws are silent")
	var batches: Array[int] = []
	controller.effect_presented.connect(func(event: BattleEffectEvent) -> void:
		if event.kind == BattleEffectEvent.Kind.DRAW:
			batches.append(event.amount)
	)
	unit.draw_cards(2, controller.rng)
	_check(batches == [2] and sounds.take_cue(now) == &"draw_chord" and sounds.take_cue(now + 10) == &"", "one accent per draw batch")
	unit.gain_armor(1)
	_check(sounds.take_cue(now + 50) == &"", "rapid succession stays quiet")
	unit.gain_armor(1)
	_check(sounds.take_cue(now + 400) == &"armor", "armor gain")
	unit.gain_armor(1)
	_check(sounds.take_cue(now + 600) == &"", "coalesce repeat")
	unit.clear_armor()
	unit.set_current_health(unit.get_max_health())
	controller.heal_unit(unit, unit, 3)
	BattleEffectEvent.publish_damage(controller, unit, unit, 0, {"strike": true}, true)
	_check(sounds.take_cue(now + 900) == &"", "no health change, blocked hit and armor loss are silent")
	unit.draw_specific_card(unit.draw_pile.front())
	_check(sounds.take_cue(now + 910) == &"draw_chord", "direct draw")
	var source := controller.enemy_units[0] as BattleUnitState
	unit.draw_specific_card(unit.draw_pile.front())
	controller.apply_damage(source, unit, 4)
	_check(sounds.take_cue(now + 1400) == &"hit", "resolved damage takes priority over simultaneous draw")
	controller.heal_unit(unit, unit, 1)
	_check(sounds.take_cue(now + 1900) == &"heal", "actual healing")
	controller.gain_life(unit, unit, 1)
	_check(sounds.take_cue(now + 2300) == &"heal", "actual life gain")
	for amount in [11, 12, 2]:
		BattleEffectEvent.publish_damage(controller, source, unit, amount)
	_check(sounds.take_cue(now + 2700) == &"heavy_hit" and sounds.take_cue(now + 2701) == &"", "one electric chord for mixed simultaneous hits")
	BattleEffectEvent.publish_damage(controller, source, unit, 11)
	_check(sounds.take_cue(now + 3010) == &"", "light and heavy hits share cooldown")
	BattleEffectEvent.publish_damage(controller, source, unit, 11)
	_check(sounds.take_cue(now + 3100) == &"hit", "folk guitar below the heavy threshold")
	var enabled := FolioMotion.effects
	FolioMotion.effects = false
	unit.gain_armor(2)
	_check(sounds.take_cue(now + 3600) == &"", "disabled sounds")
	FolioMotion.effects = enabled


func _capture(key: String) -> void:
	await get_tree().process_frame
	if not _snap:
		return
	await get_tree().create_timer(0.42).timeout
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_check(image.save_png(DiagnosticArtifacts.path(OUT + "/" + key + ".png")) == OK, key)


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FOLIO_INTERACTION: " + message)
