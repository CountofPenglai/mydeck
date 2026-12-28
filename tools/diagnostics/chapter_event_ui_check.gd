extends "res://tools/diagnostics/chapter_events_check.gd"


func _ready() -> void:
	s.save_store = store
	var room := _fixture("armory")
	var scene := load("res://scenes/adventure_map_scene.tscn").instantiate() as AdventureMapScene
	scene.session = s
	add_child(scene)
	var rng := s.current_run.random_streams.to_dict()
	scene._begin_event_option("check")
	var entries := scene.modal_body.get_children().filter(func(node): return node is Button and node.text.contains("DC 10") and node.text.contains("失败") and node.text.contains("%"))
	_check(scene.modal_layer.visible and entries.size() == 3, "three d20 previews")
	if not entries.is_empty():
		entries[0].pressed.emit()
		_check(scene.modal_body.get_children().any(func(node): return node is Button and node.text.begins_with("确认")), "confirmation step")
	scene._hide_modal()
	_check(rng == s.current_run.random_streams.to_dict() and room.runtime_data.stage == 0, "cancel keeps dice")
	scene._begin_event_option("giant", [s.current_run.party[0].adventure_character_id])
	for node in scene.modal_body.get_children():
		if node is Button and node.text.begins_with("确认"):
			node.pressed.emit()
			break
	_check(room.runtime_data.stage == 1, "confirm advances lock")
	scene.free()
	s.free()
	print("CHAPTER_EVENT_UI: %d failures" % failures)
	get_tree().quit(failures)
