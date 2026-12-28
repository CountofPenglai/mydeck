extends RefCounted
class_name AdventureBattleDangerService

## 本场受咒者由编队槽位决定，进战事务一次性冻结种类。预览只显示确定的增强，不推进任何序列。
const HEALTH := {1: 6, 2: 10}
const DAMAGE := {1: 1, 2: 2}
## 冒险中的阶级加成按单位身份计算。与危险度相加后统一取整，受咒的固定值最后加入。
const RANK_BONUS := {
	EnemyEnums.EnemyRank.STRONG: Vector2i(35, 15),
	EnemyEnums.EnemyRank.ELITE: Vector2i(50, 20),
	EnemyEnums.EnemyRank.BOSS: Vector2i(60, 25),
}


static func forecast(danger: int, chapter: int, tier: int, encounter: Dictionary, due: bool) -> Dictionary:
	var snapshot := {
		"danger": danger, "bonus_percent": AdventureDangerService.bonus_percent(danger), "chapter": chapter,
		"empowered_slot": -1, "curse_id": "", "source": "",
	}
	if tier == AdventureEnums.EncounterTier.BOSS:
		snapshot.source = "boss"
		snapshot.curse_id = AdventureCursePool.BOSSES.get(str(encounter.enemies[0]), "")
	elif due:
		snapshot.source = "danger"
		snapshot.empowered_slot = int(encounter.empowered_slot)
	return snapshot


static func lock_entry(floor: AdventureFloorState, chapter: int, tier: int, encounter: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var snapshot := forecast(floor.danger if floor != null else 0, chapter, tier, encounter, AdventureDangerService.due(floor))
	if tier == AdventureEnums.EncounterTier.BOSS:
		return snapshot
	# 已到期的强化优先，携咒精英不再额外掷一次概率。
	if snapshot.source == "" and tier == AdventureEnums.EncounterTier.ELITE and rng.randi_range(0, 1) == 1:
		snapshot.source = "elite"
		snapshot.empowered_slot = int(encounter.empowered_slot)
	if snapshot.empowered_slot >= 0:
		snapshot.curse_id = AdventureCursePool.draw(chapter, rng, tier == AdventureEnums.EncounterTier.ELITE)
	return snapshot


static func apply_enemy(state: EnemyState, snapshot: Dictionary, slot: int, reinforcement := false) -> void:
	if state == null:
		return
	var danger := int(snapshot.get("bonus_percent", 0))
	var rank_bonus := Vector2i.ZERO
	if not snapshot.is_empty() and state.enemy_data != null:
		rank_bonus = RANK_BONUS.get(state.enemy_data.enemy_rank, Vector2i.ZERO)
	state.danger_bonus_percent = danger + rank_bonus.x
	state.danger_damage_bonus_percent = danger + rank_bonus.y
	var empowered := not reinforcement and slot >= 0 and int(snapshot.get("empowered_slot", -1)) == slot
	state.curse_health_bonus = HEALTH[int(snapshot.chapter)] if empowered else 0
	state.curse_damage_bonus = DAMAGE[int(snapshot.chapter)] if empowered else 0
	state.battle_curse_id = str(snapshot.curse_id) if empowered else ""


static func scale_damage(amount: int, source: BattleUnitState, metadata: Dictionary = {}) -> int:
	if amount <= 0 or source == null or source.enemy_state == null or source == metadata.get("target"):
		return amount
	for key in ["fixed_damage", "environmental", "life_loss", "danger_scaled"]:
		if metadata.get(key, false):
			return amount
	var state := source.enemy_state
	var scaled := roundi(float(amount) * float(100 + state.danger_damage_bonus_percent) / 100.0)
	return maxi(1, scaled) + state.curse_damage_bonus


static func transfer_form(old_state: EnemyState, new_state: EnemyState) -> void:
	if old_state == null or new_state == null:
		return
	new_state.danger_bonus_percent = old_state.danger_bonus_percent
	new_state.danger_damage_bonus_percent = old_state.danger_damage_bonus_percent
	new_state.curse_health_bonus = old_state.curse_health_bonus
	new_state.curse_damage_bonus = old_state.curse_damage_bonus
	new_state.battle_curse_id = old_state.battle_curse_id


static func valid_lineup(encounter: Dictionary, tier: int) -> bool:
	var enemies: Array = encounter.get("enemies", [])
	if enemies.is_empty():
		return false
	if tier == AdventureEnums.EncounterTier.BOSS:
		return AdventureCursePool.BOSSES.has(str(enemies[0]))
	var slot: Variant = encounter.get("empowered_slot")
	return (slot is float or slot is int) and int(slot) == slot and slot >= 0 and slot < enemies.size()


## 存档校验不抽随机，避免错误快照把首领专属诅咒或双重强化带入普通战。
static func valid_snapshot(battle: Dictionary) -> bool:
	if not battle.get("danger_snapshot") is Dictionary:
		return false
	var record: Dictionary = battle.danger_snapshot
	for key in ["danger", "chapter", "empowered_slot", "bonus_percent"]:
		var value: Variant = record.get(key)
		if not (value is int or value is float) or int(value) != value:
			return false
	if not record.get("curse_id") is String or not record.get("source") is String:
		return false
	if record.danger < 0 or record.bonus_percent != AdventureDangerService.bonus_percent(int(record.danger)) or record.chapter != battle.enemy_chapter:
		return false
	var enemies: Array = battle.enemy_archetypes
	var tier := int(battle.get("encounter_tier", -1))
	if tier == AdventureEnums.EncounterTier.BOSS:
		return record.source == "boss" and record.empowered_slot == -1 and not enemies.is_empty() and record.curse_id == AdventureCursePool.BOSSES.get(str(enemies[0]))
	if record.source == "":
		return record.curse_id == "" and record.empowered_slot == -1
	if record.source != "danger" and not (record.source == "elite" and tier == AdventureEnums.EncounterTier.ELITE):
		return false
	return record.empowered_slot >= 0 and record.empowered_slot < enemies.size() and AdventureCursePool.is_ordinary(int(record.chapter), record.curse_id)
