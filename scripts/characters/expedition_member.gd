extends RefCounted
class_name ExpeditionMember

## Only for the three initial characters. Templates define each point budget.
const MIN_ATTRIBUTE := 3
const MAX_ATTRIBUTE := 7
const NAME_LENGTH := 8
const ATTRIBUTES := ["力量", "敏捷", "智力"]

var travel_name: String
var base: Array[int]
var values: Array[int]
var preview: CharacterState


func _init(template: CharacterState) -> void:
	preview = template.duplicate(true) as CharacterState
	preview.ensure_initialized()
	travel_name = preview.get_character_name()
	base = [preview.get_strength(), preview.get_agility(), preview.get_intelligence()]
	reset()


func reset() -> void:
	values = base.duplicate()
	_sync(preview)


func remaining() -> int:
	return base[0] + base[1] + base[2] - values[0] - values[1] - values[2]


func can_adjust(index: int, amount: int) -> bool:
	if index < 0 or index >= values.size() or absi(amount) != 1:
		return false
	var next := values[index] + amount
	return next >= MIN_ATTRIBUTE and next <= MAX_ATTRIBUTE and remaining() >= amount


func adjust(index: int, amount: int) -> void:
	if can_adjust(index, amount):
		values[index] += amount
		_sync(preview)


func apply_to(hero: CharacterState) -> bool:
	if not valid_name(travel_name) or values.size() != 3 or remaining() != 0:
		return false
	if base != [hero.get_strength(), hero.get_agility(), hero.get_intelligence()]:
		return false
	for attribute in values:
		if attribute < MIN_ATTRIBUTE or attribute > MAX_ATTRIBUTE:
			return false
	_sync(hero)
	hero.travel_name = travel_name if travel_name != hero.get_character_name() else ""
	return true


static func valid_name(value: String) -> bool:
	return not value.strip_edges().is_empty() and value.length() <= NAME_LENGTH \
		and not value.contains("[") and not value.contains("]") and value == value.strip_escapes()


func _sync(hero: CharacterState) -> void:
	hero.strength_bonus += values[0] - hero.get_strength()
	hero.agility_bonus += values[1] - hero.get_agility()
	hero.intelligence_bonus += values[2] - hero.get_intelligence()
	hero.current_health = hero.get_max_health()
