extends RefCounted

## 每个随机选牌位分别掷一次品质。向量为稀有、史诗的百分比，余量为普通。
## 只读进度和计算分界，不生成商品、指定品质的事件牌或装备。
const BASE := {
	AdventureEnums.EncounterTier.WEAK: Vector2i(4, 0),
	AdventureEnums.EncounterTier.AMBUSH: Vector2i(4, 0),
	AdventureEnums.EncounterTier.MIXED: Vector2i(7, 0),
	AdventureEnums.EncounterTier.STRONG: Vector2i(12, 1),
	AdventureEnums.EncounterTier.ELITE: Vector2i(32, 4),
}
const WINS_PER_CHAPTER := 6


static func rates(run: PartyRunState, tier: int) -> Vector2i:
	var wins := run.floor_state.battle_victories if run.floor_state != null else 0
	var progress := clampi(run.floor_index, 0, 1) * WINS_PER_CHAPTER + clampi(wins, 0, WINS_PER_CHAPTER)
	if tier == AdventureEnums.EncounterTier.BOSS:
		# 首领战始终保底稀有，进度只提高史诗占比。
		var epic := 15 + 2 * progress
		return Vector2i(100 - epic, epic)
	return BASE[tier] + Vector2i(2, 1) * progress


static func rarity(chances: Vector2i, roll: int) -> int:
	if roll < chances.y:
		return CardEnums.Rarity.EPIC
	if roll < chances.x + chances.y:
		return CardEnums.Rarity.RARE
	return CardEnums.Rarity.COMMON
