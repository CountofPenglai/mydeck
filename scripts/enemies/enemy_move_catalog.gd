extends RefCounted
class_name EnemyMoveCatalog

## 出场配置只保存稳定 ID。旧遭遇的牌组和招式配置互斥，重建不再洗牌或消耗敌人序列。
const CHAPTER_ONE := {
	&"abyss_scale": [&"abyss_charge", &"abyss_sink", &"abyss_hunt", &"abyss_hide", &"abyss_gluttony"],
	&"high_priest": [&"lake_bless", &"lake_heal", &"lake_spring", &"lake_wave"],
	&"fish_guard": [&"guard_cover", &"guard_bash", &"guard_stab"],
	&"fish_priest": [&"priest_tide", &"priest_heal", &"priest_strike"],
	&"fish_champion": [&"champion_cleave", &"champion_parry", &"champion_thrust", &"champion_charge", &"champion_double", &"champion_recall"],
	&"sunken_anchor": [&"anchor_hold", &"anchor_double", &"anchor_slam"],
	&"drowned_hunter": [&"hunter_cover", &"hunter_net", &"hunter_cut"],
	&"phalanx": [&"phalanx_press", &"phalanx_hammer", &"phalanx_echo"],
	&"hungry_fish": [&"fish_spray", &"fish_pounce"],
	&"harpoon_fish": [&"harpoon_hide", &"harpoon_pursuit"],
	&"bandit_blade": [&"blade_pursuit", &"blade_charge"],
	&"bandit_bow": [&"bow_cover", &"bow_retreat"],
}
const CHAPTER_TWO := {
	&"gray_bastion_paladin": [&"paladin_press", &"paladin_double", &"paladin_guard", &"paladin_verdict", &"god_oracle"],
	&"military_god_remains": [&"god_blades", &"god_wing", &"god_shield", &"god_cup", &"god_rain", &"god_fall", &"god_strip", &"god_thirst"],
	&"siege_shield": [&"siege_brace", &"siege_flail", &"siege_watch", &"siege_cover", &"siege_pursue", &"siege_bash"],
	&"holy_bastion_commander": [&"siege_press", &"siege_charge", &"siege_feint", &"siege_sweep"],
	&"siege_hammer": [&"siege_leap", &"siege_crush", &"siege_retreat", &"siege_fury", &"siege_circle"],
	&"spectral_knight": [&"spectral_dance", &"spectral_rank", &"spectral_volley"],
	&"punishment_knight": [&"penitent_march", &"penitent_verdict", &"penitent_ride", &"penitent_blood", &"penitent_sentence", &"penitent_stampede"],
	&"standard_bearer": [&"banner_advance", &"banner_signal", &"banner_plant", &"banner_lead", &"banner_surround", &"banner_return"],
	&"gray_shield_guard": [&"wall_advance", &"wall_watch"],
	&"fortress_crossbow": [&"fortress_snipe", &"fortress_load"],
	&"holy_spearman": [&"holy_stab", &"holy_sweep", &"holy_bloom"],
	&"field_priest": [&"martin_bandage", &"martin_pray"],
}
const INTERVAL := [&"paladin_verdict", &"paladin_guard", &"wall_watch", &"martin_bandage", &"guard_bash", &"champion_parry", &"priest_heal", &"anchor_slam", &"phalanx_press", &"phalanx_hammer", &"phalanx_echo", &"blade_charge", &"bow_retreat", &"fish_pounce"]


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
		data.move_weights[id] = 30 if id == &"hunter_net" else 10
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
