extends Node

var failures := 0

func _ready() -> void:
	var card := load("res://resources/cards/battle_charge.tres") as CardData
	_check(card.get("card_id") != null and not str(card.get("card_id")).is_empty(), "charge must carry a stable card ID")
	_check(ResourceLoader.exists("res://scripts/cards/card_registry.gd"), "ID lookup must be available")
	var registry = load("res://scripts/cards/card_registry.gd")
	if registry != null:
		var first: CardData = registry.get_card(card.get("card_id"))
		var second: CardData = registry.get_card(card.get("card_id"))
		_check(first != null and second != null, "registered ID must return cards")
		if first != null and second != null:
			_check(first != second and first.effect != second.effect, "mutable card and effect must be isolated")
			first.card_name = "renamed"
			first.ap_cost = 99
			first.effect.uses_strike = false
			_check(second.card_name == "冲锋" and second.ap_cost == 2 and second.effect.uses_strike, "changes must not affect another copy")
			_check(registry.get_card(card.get("card_id")).card_name == "冲锋", "template must remain pristine")
		_check(registry.validate_definitions().is_empty(), "all definitions must be uniquely registered")
		_check(registry.get_card(&"missing_999") == null, "unknown ID must not fabricate a card")
		for id in registry.get_all_ids():
			var value: CardData = registry.get_card(StringName(id))
			_check(value != null and value.get("card_id") == StringName(id), "every ID must resolve consistently: " + id)
			_check(value != null and value.artwork != null and value.artwork.get_width() > 0, "registered card has no illustration: " + id)
		_check(str(registry.get_card(CardIds.HIDDEN_BLADE_AGAIN).card_id).begins_with("neutral_"), "cross-class card uses neutral namespace")
		_check(str(registry.get_card(CardIds.MONSTER_TEMPORARY_JINX).card_id).begins_with("neutral_"), "player curse is not an enemy-only identity")
		var first_condition := registry.get_card(CardIds.BARBARIC_BRAWL) as CardData
		var second_condition := registry.get_card(CardIds.BARBARIC_BRAWL) as CardData
		first_condition.momentum_conditions[0].amount = 99
		_check(second_condition.momentum_conditions[0].amount == 2, "conditions inside containers are isolated")
		_check(registry.get_card(CardIds.ENEMY_CH1_CHARGE).card_id != card.card_id, "enemy and player charge are different definitions")
		_scan_cards("res://resources/cards", registry, {})
	if failures == 0:
		print("CARD_IDENTITY: PASS")
	get_tree().quit(failures)

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		printerr("CARD_IDENTITY: FAIL " + message)

func _scan_cards(directory: String, registry: Script, seen: Dictionary) -> void:
	for name in DirAccess.get_files_at(directory):
		if not name.ends_with(".tres"): continue
		var resource := load(directory.path_join(name))
		if not (resource is CardData): continue
		var id: StringName = resource.card_id
		_check(not id.is_empty() and not seen.has(id), "every independently discovered definition has unique ID: " + name)
		seen[id] = true
		var copy: CardData = registry.get_card(id)
		_check(copy != null and copy.card_name == resource.card_name, "discovered definition registered: " + name)
	for name in DirAccess.get_directories_at(directory):
		_scan_cards(directory.path_join(name), registry, seen)
