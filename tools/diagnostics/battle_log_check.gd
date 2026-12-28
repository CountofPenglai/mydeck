extends Node

var viewport := SubViewport.new()
var failures := 0


func _ready() -> void:
	viewport.size = Vector2i(1280, 720)
	viewport.gui_embed_subwindows = true
	add_child(viewport)
	var scene := preload("res://scenes/battle_scene.tscn").instantiate() as BattleScene
	viewport.add_child(scene)
	await _settle()
	var c := scene.controller
	var hud := scene.battle_hud_root as BattleHudRoot
	var journal := hud.battle_log
	var button := journal.toggle
	var page := journal.page
	var entries := journal.entries
	_expect(not button.is_visible_in_tree() and entries.get_parsed_text().is_empty(), "deployment leaked into history")
	c.phase = BattleController.Phase.BATTLE
	c.battle_round = 1
	var hero := c.player_units[0]
	var enemy := c.enemy_units[0]
	c.current_unit = hero
	scene._refresh()
	await _settle()
	var camera := scene.map_view.view_zoom
	var amount := c.apply_damage(hero, enemy, 3, "挥击", {"fixed_damage": true})
	c.heal_unit(enemy, enemy, 1, "赐福")
	enemy.gain_armor(6)
	c.apply_damage(hero, enemy, 8, "追击", {"fixed_damage": true})
	await _settle()
	var body := entries.get_parsed_text()
	_expect(amount == 3 and body.contains("「挥击」") and body.contains("造成 3 点伤害") and body.contains("恢复了 1 点生命"), "actual damage or healing not recorded")
	_expect(body.contains("6 点护甲") and body.contains("抵挡了 6 点伤害") and body.contains("造成 2 点伤害"), "armor/health accounting")
	_expect(button.is_visible_in_tree() and not page.visible and not hud.battle_message_panel.visible, "passive message opened UI")
	hud.show_action_hint("请确认落点")
	_expect(entries.get_parsed_text() == body, "input hint written to history")
	viewport.notify_mouse_entered()
	_click(button)
	await _settle()
	_expect(page.is_visible_in_tree() and not hud.battle_message_panel.visible, "log did not open")
	for size in [Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(1280, 720)]:
		viewport.size = size
		await _settle()
		_expect(page.get_global_rect().end.y < hud.bottom_hud.position.y and page.position.y > button.get_global_rect().end.y, "journal overlaps controls")
		_expect(not button.get_global_rect().intersects(hud.turn_order_bar.get_global_rect()), "journal button covers turn order")
	_expect(is_equal_approx(scene.map_view.view_zoom, camera), "log changed camera")
	c.battle_round = 2
	for i in 125:
		c._emit_log("[color=red]测试[/color] 抽取 %d 张牌。" % i)
	await _settle()
	body = entries.get_parsed_text()
	_expect(body.begins_with("第 1 轮") and body.count("第 2 轮") == 1 and body.contains("[color=red]") and body.contains("124 张牌"), "long history, round or literal name")
	var scroll := entries.get_v_scroll_bar()
	_expect(scroll.value > 0 and scroll.value + scroll.page >= scroll.max_value - 2, "did not follow latest event")
	scroll.value = 30
	await _settle()
	var reading := scroll.value
	c._emit_log("新的战斗事件。")
	await _settle()
	_expect(is_equal_approx(reading, scroll.value), "history jumped during reading")
	_click(button)
	_expect(not page.visible, "button did not collapse")
	_click(button)
	await _settle()
	_expect(scroll.value + scroll.page >= scroll.max_value - 2, "log did not reopen at the latest event")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	viewport.push_input(esc, true)
	_expect(not page.visible and not scene.battle_menu.visible, "Esc did not dismiss only the log")
	_click(button)
	_expect(page.visible, "log did not reopen")
	c.phase = BattleController.Phase.ENDED
	c._publish_battle_result(true)
	c._emit_log("迟到的消息。")
	await _settle()
	_expect(not page.visible and not button.is_visible_in_tree() and entries.get_parsed_text().is_empty(), "history not cleared at battle end")
	viewport.queue_free()
	await _settle()
	print("BATTLE_LOG_CHECK: %d failures" % failures)
	get_tree().quit(failures)


func _click(button: Button) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		event.pressed = down
		viewport.push_input(event, true)


func _settle() -> void:
	for frame in 4:
		await get_tree().process_frame


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
