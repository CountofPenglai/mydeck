extends Node


const Fixture := preload("res://tools/diagnostics/druid_expansion_fixture.gd")

var _exit_code := 0


func _ready() -> void:
	var card := CardRegistry.get_card(CardIds.DRUID_SPIRIT_WHISPER)
	card.card_text = ""
	card.inverted_card_text = ""
	_expect(card.guidance({"druid_orientation":0}) == CardData.Guidance.MOON, "front metadata")
	_expect(card.guidance({"druid_orientation":1}) == CardData.Guidance.DAWN, "reverse metadata")
	var path := "user://druid_expansion_metadata_check.tres"
	_expect(ResourceSaver.save(card, path) == OK, "metadata saves")
	var saved := load(path) as CardData
	_expect(saved.has_guidance(1) and saved.has_guidance(2), "both labels persist")
	DirAccess.remove_absolute(path)
	for key in [CardIds.DRUID_CANOPY_CYCLE, CardIds.DRUID_ROOT_OATH]:
		_expect(not CardRegistry.get_card(key).is_transformation_for_context(), "form removed")
	_test_new_cards_are_cataloged_with_top_level_counts()
	get_tree().quit(_exit_code)


func _test_new_cards_are_cataloged_with_top_level_counts() -> void:
	var catalog := load("res://resources/card_catalog.tres") as CardCatalog
	var rewards := load("res://resources/adventure_reward_catalog.tres") as AdventureRewardCatalog
	_expect(catalog != null and rewards != null, "card and reward catalogs load")
	if catalog == null or rewards == null: return
	for id in ["druid_spirit_pact", "druid_element_invocation", "druid_curse_prayer"]:
		var card := load("res://resources/cards/%s.tres" % id) as CardData
		var active: bool = id != "druid_curse_prayer"
		_expect(card != null and catalog.cards.has(card) == active and rewards.cards.has(card) == active, "%s matches current availability" % id)
	var top_level := 0
	var druid_total := 0
	var basic := 0
	var common := 0
	var rare := 0
	var epic := 0
	for filename in DirAccess.get_files_at("res://resources/cards"):
		if not filename.ends_with(".tres"): continue
		var card := load("res://resources/cards/%s" % filename) as CardData
		if card == null: continue
		top_level += 1
		if card.card_class == CardEnums.CardClass.DRUID:
			druid_total += 1
			if card.rarity == CardEnums.Rarity.BASIC: basic += 1
			elif card.rarity == CardEnums.Rarity.COMMON: common += 1
			elif card.rarity == CardEnums.Rarity.RARE: rare += 1
			elif card.rarity == CardEnums.Rarity.EPIC: epic += 1
	_expect(top_level == 119 and druid_total == 31 and basic == 4 and common == 7 and rare == 12 and epic == 8, "top-level pool is 119 cards; druid is 31 (4 basic, 7 common, 12 rare, 8 epic)")


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_fail(label)


func _fail(label: String) -> void:
	_exit_code = 1
	push_error("DRUID_EXPANSION_METADATA: %s" % label)
