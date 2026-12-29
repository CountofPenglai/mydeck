extends Resource
class_name PartyRunState

const SAVE_VERSION := AdventureSaveSchema.VERSION
const START_CORRUPTION := 5
const MAX_CORRUPTION := 10
const LOW_CORRUPTION_MAX := 3
const HIGH_CORRUPTION_MIN := 7
enum CorruptionBand { LOW, NEUTRAL, HIGH }

@export_group("Adventure")
@export var save_version: int = SAVE_VERSION
@export var run_seed: int = 0
var random_streams: RunRandomStreams
@export var floor_index: int = 0
@export var floor_count: int = 2
@export var gold: int = 40
@export var scrap: int = 0
## 全队共享，换章保留。个人的诅咒与净化天赋进度独立结算。
@export_range(0, 10, 1) var corruption: int = START_CORRUPTION:
	set(value):
		corruption = clampi(value, 0, MAX_CORRUPTION)
@export var card_removals_used: int = 0
@export_range(1, 1000, 1) var enemy_health_percent: int = 100
@export var run_complete: bool = false
@export var run_failed: bool = false
@export var party: Array[CharacterState] = []
@export var floor_state: AdventureFloorState
@export var pending_transaction: PendingAdventureTransaction
@export var adventure_flags: Dictionary = {}
@export var equipment_reward_drawn_paths: PackedStringArray = []
@export var equipment_reward_offers: Dictionary = {}
@export var equipment_class_miss_streaks: Dictionary = {}


func initialize_adventure(seed_value: int, heroes: Array[CharacterState], definition: AdventureDefinition) -> void:
	var resolved_definition := definition if definition != null else AdventureDefinition.new()
	var economy := resolved_definition.get_economy()
	save_version = SAVE_VERSION
	run_seed = seed_value
	random_streams = RunRandomStreams.create(seed_value)
	floor_index = 0
	floor_count = resolved_definition.floor_count
	gold = economy.starting_gold
	scrap = 0
	corruption = START_CORRUPTION
	card_removals_used = 0
	enemy_health_percent = 100
	run_complete = false
	run_failed = false
	party = heroes
	pending_transaction = PendingAdventureTransaction.new()
	adventure_flags.clear()
	equipment_reward_drawn_paths.clear()
	equipment_reward_offers.clear()
	equipment_class_miss_streaks.clear()
	for index in range(party.size()):
		var hero := party[index]
		if hero != null:
			hero.ensure_initialized()
			hero.ensure_adventure_instance_ids(index)

	bind_party_inventory()


## 仅在组队或读档后汇集物品。所有角色引用同一数组，容量按全队计算。
func bind_party_inventory() -> void:
	var contents: Array[InventoryStack] = []
	var modifiers := {}
	var capacity := 0
	for hero in party:
		if hero == null:
			continue
		capacity += 6 if hero.character_data != null and hero.character_data.character_class == CardEnums.CardClass.WARRIOR else 4
		for stack in hero.inventory:
			if not contents.has(stack):
				contents.append(stack)
		modifiers.merge(hero.equipment_adventure_modifiers, true)
	for hero in party:
		if hero != null:
			hero.inventory = contents
			hero.inventory_capacity = capacity
			hero.equipment_adventure_modifiers = modifiers


func get_active_party() -> Array[CharacterState]:
	var result: Array[CharacterState] = []
	for hero in party:
		if hero != null and hero.current_health > 0:
			result.append(hero)
	return result


## 供事件和界面只读查询，档位随数值变化，不在地图格中保存。
func corruption_band() -> CorruptionBand:
	if corruption <= LOW_CORRUPTION_MAX:
		return CorruptionBand.LOW
	if corruption >= HIGH_CORRUPTION_MIN:
		return CorruptionBand.HIGH
	return CorruptionBand.NEUTRAL


func add_gold(amount: int) -> int:
	var actual := maxi(0, amount)
	gold += actual
	return actual


func spend_gold(amount: int) -> bool:
	if amount < 0 or gold < amount:
		return false
	gold -= amount
	return true


func mark_equipment_reward_drawn(item_path: String) -> bool:
	if item_path.is_empty() or equipment_reward_drawn_paths.has(item_path):
		return false
	equipment_reward_drawn_paths.append(item_path)
	return true


func begin_transaction(type: int, id: String, payload: Dictionary = {}) -> void:
	if pending_transaction == null:
		pending_transaction = PendingAdventureTransaction.new()
	pending_transaction.begin(type, id, payload)


func commit_transaction() -> void:
	if pending_transaction == null:
		pending_transaction = PendingAdventureTransaction.new()
	else:
		pending_transaction.clear()
