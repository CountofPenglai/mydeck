extends Node

var failures := 0

func _ready() -> void:
	var path := "res://scripts/random/run_random_streams.gd"
	if not ResourceLoader.exists(path):
		_check(false, "managed random streams module missing")
		_finish()
		return
	var module: Script = load(path)
	var a = module.create(9223372036854775000)
	var b = module.create(9223372036854775000)
	_check(a.to_dict() == b.to_dict(), "same seed snapshot")
	var before: Dictionary = a.to_dict()
	for i in range(20):
		a.get_stream(&"shop").randi()
	_check(a.to_dict().streams.card_rewards == before.streams.card_rewards, "shop isolation")
	_check(a.to_dict().streams.enemies == before.streams.enemies, "enemy isolation")
	var restored = module.from_dict(JSON.parse_string(JSON.stringify(a.to_dict())))
	_check(restored != null, "int64 JSON roundtrip")
	for id in [&"map_events", &"enemies", &"card_rewards", &"equipment_rewards", &"shop"]:
		for i in range(10):
			_check(a.get_stream(id).randi() == restored.get_stream(id).randi(), "continuation " + str(id))
	var invalid: Dictionary = before.duplicate(true)
	invalid.streams.erase("shop")
	_check(not module.validate(invalid), "missing stream rejected")
	invalid = before.duplicate(true)
	invalid.streams.shop.state = "9223372036854775808"
	_check(not module.validate(invalid), "overflow rejected")
	invalid = before.duplicate(true)
	invalid.streams.shop.state = 123.0
	_check(not module.validate(invalid), "numeric JSON state rejected")
	_check(not a.has_stream(&"battle"), "battle remains unavailable")
	_finish()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("RUN_RANDOM_STREAMS: FAIL " + message)

func _finish() -> void:
	print("RUN_RANDOM_STREAMS: %s" % ("PASS" if failures == 0 else "FAIL"))
	get_tree().quit(0 if failures == 0 else 1)
