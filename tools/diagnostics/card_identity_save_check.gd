extends Node

var failures := 0

func _ready() -> void:
	var store := AdventureSaveStore.new("card_id_save_test", "card_id_save_legacy_test")
	store.delete_save()
	var run := AdventureRunLifecycle.build_run(1234, AdventureDefinition.new())
	var payload := store._serialize_run(run)
	_check(payload.party[0].deck[0].has("card_id") and not payload.party[0].deck[0].has("card"), "serialized deck must use only card_id")
	if payload.party[0].deck[0].has("card_id"):
		_check(store.save_run(run) == OK, "save current run")
		var loaded := store.load_run()
		_check(loaded != null and loaded.party[0].deck[0].card_data.card_id == run.party[0].deck[0].card_data.card_id, "ID roundtrip")
		_check(loaded != null and loaded.random_streams.get_stream(&"shop").state == run.random_streams.get_stream(&"shop").state, "RNG roundtrip")
		payload.party[0].deck[0].card_id = "unknown_999"
		_check(store._deserialize_run(payload) == null, "unknown ID cannot silently discard deck card")
	store.delete_save()
	# Confirmed replacement / rollback coverage lives in new_adventure_save_check.
	if failures == 0: print("CARD_IDENTITY_SAVE: PASS")
	get_tree().quit(failures)

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("CARD_IDENTITY_SAVE: FAIL " + message)
