extends Node

var failures := 0

func _ready() -> void:
	var store := AdventureSaveStore.new("card_id_save_test", "card_id_save_legacy_test")
	store.delete_save()
	var run := AdventureRunLifecycle.build_run(1234, AdventureDefinition.new())
	_check_owned_instances(store, run)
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


func _check_owned_instances(store: AdventureSaveStore, run: PartyRunState) -> void:
	var ids := {}
	var max_copies := 0
	for hero in run.party:
		var copies := {}
		for stack in hero.deck:
			_check(stack.count == 1 and not stack.stack_id.is_empty() and not ids.has(stack.stack_id), "one ID per card")
			ids[stack.stack_id] = true
			var key := stack.card_data.card_id
			copies[key] = int(copies.get(key, 0)) + 1
			max_copies = maxi(max_copies, int(copies[key]))
	_check(max_copies >= 5, "opening deck includes five separate copies")
	var data := store._serialize_run(run)
	var broken := data.duplicate(true)
	broken.party[1].deck[0].id = broken.party[0].deck[0].id
	_check(store._deserialize_run(broken) == null, "reject duplicate across heroes")
	broken = data.duplicate(true)
	broken.party[0].next_instance_serial = 1
	_check(store._deserialize_run(broken) == null, "reject rewound serial")
	broken = data.duplicate(true)
	broken.party[0].deck[0].count = 2
	_check(store._deserialize_run(broken) == null, "reject merged cards")
	var copy := store._deserialize_run(data)
	_check(copy != null, "can restore distinct instances")
	if copy == null:
		return
	var owner := copy.party[0]
	var removed := owner.deck[0].stack_id
	var kept := owner.deck[1].stack_id
	owner.card_adventure_modifiers[kept] = {"bound": true}
	owner.remove_permanent_card(owner.deck[0])
	owner.deck.reverse()
	var weapon := owner.weapon_equipment
	_check(CharacterEquipmentModel.add_inventory_item(owner, weapon), "first weapon copy")
	_check(CharacterEquipmentModel.add_inventory_item(owner, weapon), "second weapon copy")
	var first := owner.inventory[-2].stack_id
	var second := owner.inventory[-1].stack_id
	_check(first != second, "separate equipment identities")
	owner.equipment_adventure_modifiers[first] = {"test": 1}
	var restored := store._deserialize_run(store._serialize_run(copy))
	_check(restored != null, "restore after removal")
	if restored == null:
		return
	owner = restored.party[0]
	_check(owner.deck[-1].stack_id == kept and owner.card_adventure_modifiers.has(kept), "reorder keeps binding")
	var next := owner.allocate_instance_id()
	_check(not ids.has(next) and next != removed and next != second, "deleted ID is never reused")
	_check(restored.party[1].equipment_adventure_modifiers.has(first) and not owner.equipment_adventure_modifiers.has(second), "only selected copy modified")
