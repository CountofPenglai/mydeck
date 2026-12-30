extends RefCounted
class_name AdventureBattleDangerService

## 危险诅咒和单场携咒分别保存。前者只在地图升档时抽取，后者由精英或首领自身提供。
const RANK_BONUS := {
	EnemyEnums.EnemyRank.STRONG: Vector2i(35, 15),
	EnemyEnums.EnemyRank.ELITE: Vector2i(50, 20),
	EnemyEnums.EnemyRank.BOSS: Vector2i(60, 25),
}


static func forecast(danger: int, chapter: int, tier: int, encounter: Dictionary, floor: AdventureFloorState) -> Dictionary:
	var curses := Array(floor.danger_curses) if floor != null else []
	var snapshot := {
		"danger": danger, "bonus_percent": AdventureDangerService.bonus_percent(danger), "chapter": chapter,
		"empowered_slot": -1, "curse_id": "", "source": "", "danger_curses": curses,
	}
	if tier == AdventureEnums.EncounterTier.BOSS:
		snapshot.source = "boss"
		snapshot.curse_id = AdventureCursePool.BOSSES.get(str(encounter.enemies[0]), "")
		if not curses.is_empty():
			snapshot.empowered_slot = 0
	elif not curses.is_empty():
		snapshot.source = "danger"
		snapshot.empowered_slot = int(encounter.empowered_slot)
	return snapshot


static func lock_entry(floor: AdventureFloorState, chapter: int, tier: int, encounter: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var snapshot := forecast(floor.danger if floor != null else 0, chapter, tier, encounter, floor)
	if tier == AdventureEnums.EncounterTier.ELITE and rng.randi_range(0, 1) == 1:
		snapshot.source = "elite"
		snapshot.empowered_slot = int(encounter.empowered_slot)
		snapshot.curse_id = AdventureCursePool.draw(chapter, rng, true, PackedStringArray(snapshot.danger_curses))
	return snapshot


## 只有胜利发奖才推进本层游标。领取、放弃、重开和只读预览都不消耗它。
static func drops(snapshot: Dictionary, floor: AdventureFloorState) -> Array:
	var result: Array = snapshot.get("danger_curses", []).slice(floor.offered_curse_count)
	if not str(snapshot.get("curse_id", "")).is_empty():
		result.append(snapshot.curse_id)
	return result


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
	state.danger_curses = PackedStringArray(snapshot.get("danger_curses", [])) if empowered else PackedStringArray()
	# 首领的专属诅咒仍在其自己的招式中生效，不作为额外被动安装。
	state.battle_curse_id = str(snapshot.get("curse_id", "")) if empowered and snapshot.get("source") != "boss" else ""


static func scale_damage(amount: int, source: BattleUnitState, metadata: Dictionary = {}) -> int:
	if amount <= 0 or source == null or source.enemy_state == null or source == metadata.get("target"):
		return amount
	for key in ["fixed_damage", "environmental", "life_loss", "danger_scaled"]:
		if metadata.get(key, false):
			return amount
	var state := source.enemy_state
	var scaled := floori(float(amount) * float(100 + state.danger_damage_bonus_percent) / 100.0)
	return maxi(1, scaled) + EnemyCurseRules.damage_bonus(source, metadata.get("target") as BattleUnitState)


static func transfer_form(old_state: EnemyState, new_state: EnemyState) -> void:
	if old_state == null or new_state == null:
		return
	new_state.danger_bonus_percent = old_state.danger_bonus_percent
	new_state.danger_damage_bonus_percent = old_state.danger_damage_bonus_percent
	new_state.danger_curses = old_state.danger_curses.duplicate()
	new_state.battle_curse_id = old_state.battle_curse_id


static func valid_lineup(encounter: Dictionary, tier: int) -> bool:
	var enemies: Array = encounter.get("enemies", [])
	if enemies.is_empty():
		return false
	if tier == AdventureEnums.EncounterTier.BOSS:
		return AdventureCursePool.BOSSES.has(str(enemies[0]))
	var slot: Variant = encounter.get("empowered_slot")
	return (slot is float or slot is int) and int(slot) == slot and slot >= 0 and slot < enemies.size()


## 重开必须与本层已经抽到的诅咒一致。
static func valid_snapshot(battle: Dictionary, floor: Dictionary) -> bool:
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
	if record.danger != floor.danger or record.get("danger_curses") != floor.danger_curses:
		return false
	var enemies: Array = battle.enemy_archetypes
	var tier := int(battle.get("encounter_tier", -1))
	var active: bool = not floor.danger_curses.is_empty()
	if tier == AdventureEnums.EncounterTier.BOSS:
		return record.source == "boss" and record.empowered_slot == (0 if active else -1) and not enemies.is_empty() and record.curse_id == AdventureCursePool.BOSSES.get(str(enemies[0]))
	if record.source == "elite":
		if tier != AdventureEnums.EncounterTier.ELITE or record.curse_id == "unrest" or floor.danger_curses.has(record.curse_id) or not AdventureCursePool.is_ordinary(int(record.chapter), record.curse_id):
			return false
	elif not record.curse_id.is_empty() or record.source != ("danger" if active else ""):
		return false
	if not active and record.source.is_empty():
		return record.empowered_slot == -1
	return record.empowered_slot >= 0 and record.empowered_slot < enemies.size()
