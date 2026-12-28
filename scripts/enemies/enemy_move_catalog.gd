extends RefCounted
class_name EnemyMoveCatalog

## 出场配置只保存稳定 ID。旧遭遇的牌组和招式配置互斥，重建不再洗牌或消耗敌人序列。
const CHAPTER_ONE := {
	&"abyss_scale": [&"abyss_charge", &"abyss_sink", &"abyss_maw", &"abyss_hunt", &"abyss_hide", &"abyss_gluttony"],
	&"high_priest": [&"lake_bless", &"lake_heal", &"lake_spring", &"lake_wave"],
	&"fish_guard": [&"guard_stab", &"guard_bash", &"guard_cover", &"guard_brace"],
	&"fish_priest": [&"priest_tide", &"priest_heal", &"priest_strike"],
	&"fish_champion": [&"champion_parry", &"champion_charge", &"champion_double", &"champion_cleave"],
	&"sunken_anchor": [&"anchor_throw", &"anchor_call", &"anchor_recall"],
	&"drowned_hunter": [&"hunter_net", &"hunter_spear", &"hunter_extract", &"hunter_stab"],
	&"phalanx": [&"phalanx_press", &"phalanx_hammer", &"phalanx_overturn", &"phalanx_echo", &"phalanx_brake", &"phalanx_derail", &"phalanx_shatter", &"phalanx_crack"],
	&"hungry_fish": [&"fish_spray", &"fish_pounce"],
	&"harpoon_fish": [&"harpoon_hide", &"harpoon_pursuit"],
	&"bandit_blade": [&"blade_pursuit", &"blade_charge"],
	&"bandit_bow": [&"bow_cover", &"bow_retreat"],
}
const CHAPTER_TWO := {
	&"gray_bastion_paladin": [&"paladin_press", &"paladin_double", &"paladin_guard", &"paladin_verdict", &"god_oracle"],
	&"military_god_remains": [&"god_blades", &"god_wing", &"god_shield", &"god_cup", &"god_rain", &"god_fall", &"god_strip", &"god_thirst"],
	&"holy_bastion_commander": [&"siege_breach", &"siege_execution", &"siege_earth"],
	&"siege_shield": [&"siege_assist", &"siege_dance", &"siege_defense", &"siege_chase"],
	&"siege_hammer": [&"siege_roll", &"siege_shoulder", &"siege_slam"],
	&"siege_bomber": [&"siege_fire", &"siege_fragment", &"siege_escape"],
	&"spectral_knight": [&"spectral_dance", &"spectral_volley", &"spectral_rank", &"spectral_charge"],
	&"punishment_knight": [&"penitent_march", &"penitent_verdict", &"penitent_ride", &"penitent_blood", &"penitent_sentence", &"penitent_stampede"],
	&"standard_bearer": [&"banner_advance", &"banner_signal", &"banner_plant", &"banner_lead", &"banner_surround", &"banner_return"],
	&"gray_shield_guard": [&"wall_advance", &"wall_watch"],
	&"fortress_crossbow": [&"fortress_snipe", &"fortress_load"],
	&"holy_spearman": [&"holy_stab", &"holy_sweep", &"holy_bloom"],
	&"field_priest": [&"martin_bandage", &"martin_pray"],
}
const INTERVAL := [&"paladin_verdict", &"paladin_guard", &"wall_watch", &"martin_bandage", &"guard_bash", &"guard_brace", &"blade_charge", &"bow_retreat", &"fish_pounce"]


static func ids(chapter: int, archetype: StringName) -> Array:
	return CHAPTER_ONE.get(archetype, []) if chapter == 1 else CHAPTER_TWO.get(archetype, [])


static func configure(data: EnemyData, chapter: int) -> void:
	var seen := {}
	for id in ids(chapter, data.archetype_id):
		var move := load("res://resources/enemy_moves/%s.tres" % id) as EnemyMoveDefinition
		var error := validate_entry(move, seen)
		if not error.is_empty() or move.move_id != id:
			push_error("招式配置无效 %s %s" % [id, error])
			return
		seen[id] = true
		data.moves.append(move)
		data.move_weights[id] = 10
		if id == &"god_oracle":
			data.move_weights[id] = 0
		if id in INTERVAL:
			data.repeat_weights[id] = 0
		for card_id in move.action_ids:
			data.action_limits[StringName(card_id)] = 1 if StringName(card_id) == CardIds.ENEMY_ABYSS_GLUTTONY else -1


static func validate_entry(move: EnemyMoveDefinition, seen: Dictionary) -> String:
	if move == null:
		return "缺失招式"
	if seen.has(move.move_id):
		return "重复的招式 ID"
	return move.validate()
