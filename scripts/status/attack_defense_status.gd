extends StatusEffect
class_name AttackDefenseStatus

## 受击类效果按攻击者、实际承受者和行动编号分组。所有段结束后再执行反击、反伤、入势。
const BONUS := "next_attack_bonus"
const REDUCTION := "next_attack_reduction"
const COUNTER := "counter_guard"
const WEAKEN := "ranger_weaken"
const THORN := "thorn_coat"
const SPINES := "thorn_back"
const SYMBIOSIS := "root_symbiosis"
const NAMES := {BONUS: "一次性伤害加值", "taunt": "挑衅", SYMBIOSIS: "共生甲胄", REDUCTION: "一次性伤害减免", COUNTER: "反击", WEAKEN: "泄力", THORN: "荆衣", SPINES: "棘背"}
var expires_with := -1


static func grant(unit: BattleUnitState, key: String, amount := 1, caster: BattleUnitState = null) -> void:
	var effect := unit.get_status(key) as AttackDefenseStatus
	if effect == null:
		effect = AttackDefenseStatus.new()
		effect.status_id = key
		effect.display_name = NAMES[key]
		effect.stacks = amount
		unit.add_status(effect)
	elif key != WEAKEN and key != COUNTER:
		effect.add_stacks(amount)
	effect.expires_with = caster.unit_id if caster != null else unit.unit_id


func on_observed_unit_turn_start(unit: BattleUnitState, actor: BattleUnitState, _context: Dictionary) -> void:
	if actor.unit_id == expires_with and status_id != WEAKEN and status_id != REDUCTION:
		unit.remove_status(status_id)


func on_turn_end(unit: BattleUnitState, _context: Dictionary = {}) -> void:
	if status_id in [WEAKEN, BONUS]:
		unit.remove_status(status_id)


static func is_attack(data: Dictionary) -> bool:
	return not data.get("environmental", false) and (data.get("strike", false) or data.get("attack", false))


static func amount(unit: BattleUnitState, key: String) -> int:
	var effect := unit.get_status(key)
	return effect.stacks if effect != null else 0


## 同一攻击对所有目标、所有段共用来源加值。武器在建立面板时预留，法术在首段伤害时预留。
static func claim_bonus(source: BattleUnitState, action_id: int) -> int:
	var root := source.battle_controller.resolution_runner.get_action_root() if source.battle_controller != null else null
	var key := Vector2i(source.unit_id, action_id)
	if root != null and root.attack_bonuses.has(key):
		return root.attack_bonuses[key]
	var value := amount(source, BONUS)
	if root != null:
		root.attack_bonuses[key] = value
	if value > 0:
		source.remove_status(BONUS)
	return value


static func reserve(hit: DamageContext) -> void:
	var data := hit.metadata
	if data.get("fixed_damage", false) or not is_attack(data) or hit.source == null:
		return
	if not data.get("strike", false):
		hit.amount += claim_bonus(hit.source, data.get("attack_action_id", data.action_id))
	var u := hit.target
	var root := hit.controller.resolution_runner.get_action_root()
	var key := attack_key(hit.source, u, data)
	if root != null and root.reductions.has(key):
		data.action_reduction = root.reductions[key]
		return
	var value := amount(u, REDUCTION)
	if root != null:
		root.reductions[key] = value
	data.action_reduction = value
	if value > 0:
		u.remove_status(REDUCTION)


static func attack_key(source: BattleUnitState, u: BattleUnitState, data: Dictionary) -> String:
	return "hit:%s:%s:%s" % [source.unit_id, u.unit_id, data.get("attack_action_id", data.get("action_id", 0))]


static func observe(u: BattleUnitState, event: Dictionary) -> void:
	var source := event.get("source") as BattleUnitState
	if source == null or source.faction == u.faction:
		return
	var c := u.battle_controller
	var root := c.resolution_runner.get_action_root()
	if root == null:
		return
	var can_counter := u.has_status(COUNTER) and not bool(event.get("counterattack", false))
	var thorn := amount(u, THORN)
	var spines := amount(u, SPINES)
	if can_counter or thorn > 0 or spines > 0:
		root.collect_completion(attack_key(source, u, event), _retaliate.bind(c, u, source, can_counter, thorn, spines))


static func _retaliate(c: BattleController, u: BattleUnitState, source: BattleUnitState, can_counter: bool, thorn: int, spines: int) -> void:
	if not u.is_alive():
		return
	if thorn > 0 and source.is_alive():
		c.apply_damage(u, source, thorn, "荆衣", DamageContext.fixed_metadata())
	if spines > 0:
		for target in c.get_units_in_range(u, 1, BattleController.UnitFilter.OPPONENTS):
			c.apply_damage(u, target, spines, "棘背", DamageContext.fixed_metadata())
	if can_counter and source.is_alive():
		BattleReaction.counter(c, u, source, "反击")


func get_damage_reduction(_unit: BattleUnitState, _context: Dictionary = {}) -> int:
	return stacks if status_id == SYMBIOSIS else 0
