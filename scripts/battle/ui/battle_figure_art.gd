extends RefCounted
class_name BattleFigureArt

## 正式全身画稿及其动作图集。按完整贴图路径区分换形、共用图和仍带方形背景的旧稿。
## 普通敌人用通用图集的起手和出手，主角与精英小队各有独立图集。
enum Style { MELEE, BOW, STAFF, SHIELD, STANDARD, RIDER, RELIC, PALADIN, REMAINS, SERGEANT, HAMMER, SENTINEL, BOMBER }
enum Alternate { NONE, KNIFE, STAFF_BLOW, BASH, PIKE }
const PARTY_FIRST := {Alternate.BASH: 0, Alternate.KNIFE: 12, Alternate.STAFF_BLOW: 24}
const PIKE_FIRST := 62
const ROOT := "res://assets/art/battle_units/"
const POSES := preload("res://assets/art/battle_units/unit_poses.webp")
const COLUMNS := 8
const SIZE := Vector2(256, 208)
const ANCHOR := Vector2(128, 200)
const UNIT := 172.0

class Profile:
	var first: int
	var scale: float
	var foot: Vector2
	var style: Style
	var hero: bool
	var alternative: Alternate
	var _silhouette: BitMap

	func _init(start: int, factor: float, pivot: float, kind := Style.MELEE, other := Alternate.NONE) -> void:
		first = start
		scale = factor
		style = kind
		hero = PARTY_FIRST.has(other)
		alternative = other
		foot = Vector2(pivot, 0.84 if kind == Style.RELIC else 489.0 / 512.0)

	## 每个站姿最多生成一次单色遮罩，之后悬停只读一位，不逐帧回读贴图。
	func opaque(texture: Texture2D, uv: Vector2) -> bool:
		if _silhouette == null:
			_silhouette = BitMap.new()
			_silhouette.create_from_image_alpha(texture.get_image(), 0.32)
		return _silhouette.get_bitv(Vector2i(uv * Vector2(_silhouette.get_size())))

	## 用本击实际选择的组件，射程与动画均不从画面距离推算。
	func use_alternate(event: BattleEffectEvent) -> bool:
		match alternative:
			Alternate.KNIFE, Alternate.STAFF_BLOW:
				return event.range_type == EquipmentData.WeaponRangeType.MELEE
			Alternate.BASH:
				return event.kind == BattleEffectEvent.Kind.STRIKE and event.motion == BattleStrikeFeedback.Motion.IMPACT
			Alternate.PIKE:
				return event.kind == BattleEffectEvent.Kind.STRIKE and event.motion == BattleStrikeFeedback.Motion.THRUST
		return false


static var _profiles := {
	ROOT + "summons/slime_guardian.webp": Profile.new(-1, 0.90, 0.51, Style.SHIELD),
	ROOT + "summons/living_root.webp": Profile.new(-1, 0.73, 0.50),
	ROOT + "summons/thorn_root.webp": Profile.new(-1, 0.76, 0.55),
	ROOT + "summons/flesh_spawn.webp": Profile.new(-1, 0.88, 0.55),
	ROOT + "chapter_two/mural/holy_bastion_commander_battle.png": Profile.new(-1, 1.14, 0.5, Style.SERGEANT),
	ROOT + "chapter_two/mural/siege_hammer_battle.png": Profile.new(-1, 1.18, 0.5, Style.HAMMER),
	ROOT + "chapter_two/mural/siege_shield_battle.png": Profile.new(-1, 1.07, 0.5, Style.SENTINEL),
	ROOT + "chapter_two/mural/siege_bomber_battle.png": Profile.new(-1, 1.0, 0.5, Style.BOMBER),
	ROOT + "chapter_two/gray_bastion_paladin_battle.png": Profile.new(-1, 1.24, 0.5, Style.PALADIN),
	ROOT + "chapter_two/military_god_remains_battle.png": Profile.new(-1, 1.55, 0.5, Style.REMAINS),
	ROOT + "party/warrior_alan_battle.png": Profile.new(-1, 1.04, 0.5, Style.MELEE, Alternate.BASH),
	ROOT + "party/ranger_lina_battle.png": Profile.new(-1, 1.0, 0.5, Style.BOW, Alternate.KNIFE),
	ROOT + "party/druid_mira_battle.png": Profile.new(-1, 1.0, 0.5, Style.STAFF, Alternate.STAFF_BLOW),
	ROOT + "chapter_one/hungry_fish_battle.png": Profile.new(12, 1.0, 0.48),
	ROOT + "chapter_one/harpoon_fish_battle.png": Profile.new(14, 1.0, 0.575),
	ROOT + "chapter_two/mural/gray_shield_guard_battle.png": Profile.new(16, 1.0, 0.416, Style.SHIELD),
	ROOT + "chapter_two/fortress_crossbow_battle.png": Profile.new(18, 0.96, 0.54, Style.BOW),
	ROOT + "chapter_two/mural/punishment_knight_battle.png": Profile.new(20, 1.02, 0.52),
	ROOT + "chapter_two/mural/punishment_knight_broken_battle.png": Profile.new(22, 1.02, 0.52),
	ROOT + "chapter_two/holy_spearman_battle.png": Profile.new(24, 1.0, 0.455),
	ROOT + "chapter_two/holy_spearman_bloom_battle.png": Profile.new(26, 1.0, 0.47),
	ROOT + "chapter_two/standard_bearer_battle.png": Profile.new(28, 1.0, 0.483, Style.STANDARD),
	ROOT + "chapter_two/standard_bearer_sword_battle.png": Profile.new(30, 1.0, 0.47),
	ROOT + "chapter_two/spectral_knight_battle.png": Profile.new(32, 1.14, 0.475, Style.RIDER),
	ROOT + "chapter_two/field_priest_battle.png": Profile.new(34, 1.0, 0.505, Style.STAFF),
	ROOT + "chapter_one/fish_champion_battle.png": Profile.new(36, 1.02, 0.581, Style.MELEE, Alternate.PIKE),
	ROOT + "chapter_one/fish_guard_battle.png": Profile.new(38, 0.96, 0.50, Style.SHIELD),
	ROOT + "chapter_one/fish_hunter_battle.png": Profile.new(40, 1.0, 0.454),
	ROOT + "chapter_one/fish_priest_battle.png": Profile.new(42, 1.0, 0.45, Style.STAFF),
	ROOT + "chapter_one/high_priest_battle.png": Profile.new(44, 1.08, 0.55, Style.STAFF),
	ROOT + "chapter_one/abyss_scale_battle.png": Profile.new(46, 1.1, 0.427),
	ROOT + "chapter_one/bandit_blade_battle.png": Profile.new(48, 1.0, 0.50),
	ROOT + "chapter_one/bandit_bow_battle.png": Profile.new(50, 1.0, 0.51, Style.BOW),
	ROOT + "chapter_one/phalanx_battle.png": Profile.new(52, 1.05, 0.49),
	ROOT + "chapter_one/sunken_anchor_battle.png": Profile.new(54, 1.05, 0.52),
	ROOT + "chapter_two/spectral_relic_bolt.png": Profile.new(-1, 0.94, 0.5, Style.RELIC),
	ROOT + "chapter_two/spectral_relic_lance.png": Profile.new(-1, 0.94, 0.5, Style.RELIC),
	ROOT + "chapter_two/spectral_relic_sword.png": Profile.new(-1, 0.94, 0.5, Style.RELIC),
}


static func for_unit(unit: BattleUnitState) -> Profile:
	var texture := unit.get_battle_texture()
	return _profiles.get(texture.resource_path) if texture != null else null


static func region(frame: int) -> Rect2:
	return Rect2(Vector2(frame % COLUMNS, floori(float(frame) / COLUMNS)) * SIZE, SIZE)
