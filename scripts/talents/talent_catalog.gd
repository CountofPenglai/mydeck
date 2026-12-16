extends RefCounted
class_name TalentCatalog

## 每层统一按诅咒、通用、祝福排列。存档只记录按获得顺序排列的稳定 ID。
const COSTS := [1, 2, 3, 3, 3]
const ROUTES := ["curse", "common", "blessing"]
const LABELS := ["诅咒", "通用", "祝福"]
const DETAILS := {
	"bloodlust": {"name": "嗜战", "effect": "每场战斗的首个自身回合开始时，失去 2 点生命，获得 1 AP。该回合的抽牌阶段额外抽 1 张牌。"},
	"protection": {"name": "庇佑", "effect": "战斗开始时，获得 6 点护甲。"},
	"forbidden_copy": {"name": "禁忌摹本", "effect": "选择自己牌组中的 1 张非诅咒牌，保留原牌，将至多 2 张其他非诅咒牌变为它的复制。可复制史诗牌。"},
	"revelation": {"name": "神启", "effect": "选择自己牌组中的 1 张非诅咒牌。每场战斗开始时，将该牌加入手牌。该牌本场战斗首次打出时，AP 消耗 −1。若永久移除该牌，无法重新选择。"},
	"muster": {"name": "整军", "effect": "战斗开始时，进入【架势】。"},
	"wrath": {"name": "震怒", "effect": "每次触发【终势】后，对所有相邻敌人造成 4 点固定伤害。每回合不限次数。"},
	"swap_training": {"name": "熟练换装", "effect": "每个自身回合首次切换武器后，获得 1 AP。"},
	"holy_flame": {"name": "圣焰环身", "effect": "伤害减免 +1。自身回合结束时，对所有相邻敌人造成 4 点固定伤害。"},
	"forge": {"name": "炉火纯青", "effect": "回收每件装备额外获得 1 份废料。立即重铸 1 件武器，并解锁营地重铸。"},
	"blood_finisher": {"name": "血性", "effect": "每次触发【终势】后，失去 2 点生命，获得 1 AP，抽 1 张牌。每回合不限次数。"},
	"veteran": {"name": "百战武艺", "effect": "每个自身回合首张以【余势】方式打出的牌不消耗 AP，结算后返回手牌。其余余势条件照常检查，正常打出不占次数。"},
	"immortal": {"name": "不灭战意", "effect": "每个自身回合首次触发【终势】后，保留【架势】，恢复 4 点生命。"},
	"blood_throne": {"name": "血铸王座", "effect": "打出牌时若 AP 不足，每缺少 1 AP 可失去 3 点生命抵付。可用于【余势】，不限次数，支付后至少保留 1 点生命。"},
	"master_arms": {"name": "万兵之主", "effect": "当前武器与备战武器的被动同时生效。每次切换武器，两件武器各触发 1 次切出，再各触发 1 次切入。"},
	"war_god": {"name": "战神降临", "effect": "战斗开始时进入【架势】。触发【终势】不再结束架势。伤害加值 +2，伤害减免 +2。"},
	"initiative": {"name": "先机", "effect": "战斗开始时，获得 3 点连击计数。"},
	"frenzy": {"name": "杀戮狂欢", "effect": "每击杀 1 名敌人，获得 3 点连击计数，抽 1 张牌。"},
	"ambidextrous": {"name": "左右开弓", "effect": "每个自身回合首次完成近战攻击和远程攻击两项后，获得 1 AP，抽 1 张牌。先后不限，沿用本回合的近战与远程攻击记录。"},
	"moon_hunter": {"name": "月下猎手", "effect": "敏捷 +2。每次进入【潜行】时，获得 3 点护甲。潜行中重复进入不触发。"},
	"secret_recipes": {"name": "秘传配方", "effect": "获得 1 个【不竭药瓶】，解锁隐形药水、飞行药水和龙息药水的调制配方。"},
	"eternal_hunt": {"name": "永猎", "effect": "每当连击达到 10，失去 3 点生命，获得 2 AP，抽 2 张牌。照常归零并获得【猎杀时刻】。"},
	"trap_master": {"name": "猎场大师", "effect": "战斗开始时，从牌库额外抽 2 张陷阱牌，不足时全部抽取，不占正常抽牌数。陷阱上限 +2，强化三种陷阱。"},
	"moon_favor": {"name": "月神眷顾", "effect": "战斗开始时进入【潜行】。每个自身回合的首次主动攻击不解除潜行，潜行时仍享受破隐倍率。"},
	"endless_hunt": {"name": "无尽狩猎", "effect": "自身回合的自由时间可用 0 AP 启动。失去当前生命的一半，向上取整，至少保留 1 点生命。本回合结束后获得 1 个完整额外回合。每轮限 1 次。"},
	"chameleon": {"name": "千机百变", "effect": "所有【连击】牌无条件满足连击条件，免除弃牌等连击支付。每打出 1 张连击牌，额外获得 1 点连击计数。"},
	"hunt_goddess": {"name": "狩猎女神", "effect": "获得【飞行】。近战攻击具有【吸血】，远程攻击具有【投掷】。每个自身回合首次使用每件武器打击后，使用该武器对原目标追加 1 次武器打击。"},
	"inspiration": {"name": "灵感", "effect": "每场战斗的首个自身回合开始时，获得 2 点临时法力。"},
	"blood_moon": {"name": "血月", "effect": "每次实际进入变形状态时，失去 2 点生命，获得 2 点临时法力。每回合不限次数。变形状态下重复使用月影而未换形，不触发。"},
	"regrowth": {"name": "生生不息", "effect": "每个自身回合首次将牌置入法力区后，抽 1 张牌。"},
	"sun_moon": {"name": "日月同辉", "effect": "常态下武器射程 +1。变形状态下伤害加值 +2，伤害减免 +1。"},
	"cycle_ritual": {"name": "轮回仪式", "effect": "解锁【承接反噬】，每张地图额外获得 1 次替代净化机会。获得本天赋时及每次完成替代净化后，可移除 1 张非诅咒牌，再从 3 张职业牌中选择 1 张加入牌组。"},
	"orbit": {"name": "日月轮转", "effect": "每个自身回合，【晨光指引】和【月影化形】各自首次检索到的牌在本回合降至 0 AP。每以此法免费打出 1 张牌，失去 2 点生命。"},
	"mana_surge": {"name": "法力奔涌", "effect": "每个自身回合首次发动【法力共鸣】后，获得等同于本次实际支付法力的 AP。"},
	"world_tree": {"name": "世界树的恩赐", "effect": "战斗开始时，对所有其他友方角色施加【根系】。具有根系的友方角色获得 2 点伤害加值和 2 点伤害减免。"},
	"burn_forest": {"name": "焚林献祭", "effect": "你可以放逐法力区中的 1 张非诅咒牌，代替支付打出 1 张手牌所需的全部 AP。不限次数。"},
	"unity": {"name": "万象归一", "effect": "打出德鲁伊双面牌时，你可以自由选择使用正位或逆位的效果。"},
	"nature_god": {"name": "自然之神", "effect": "法力区每张牌额外提供 1 点法力。变形状态下，法力区也在自身回合开始时重置。获得【飞行】。"},
}
const TREES := {
	CardEnums.CardClass.WARRIOR: [
		["bloodlust", "muster", "protection"],
		["wrath", "swap_training", "holy_flame"],
		["forbidden_copy", "forge", "revelation"],
		["blood_finisher", "veteran", "immortal"],
		["blood_throne", "master_arms", "war_god"],
	],
	CardEnums.CardClass.RANGER: [
		["bloodlust", "initiative", "protection"],
		["frenzy", "ambidextrous", "moon_hunter"],
		["forbidden_copy", "secret_recipes", "revelation"],
		["eternal_hunt", "trap_master", "moon_favor"],
		["endless_hunt", "chameleon", "hunt_goddess"],
	],
	CardEnums.CardClass.DRUID: [
		["bloodlust", "inspiration", "protection"],
		["blood_moon", "regrowth", "sun_moon"],
		["forbidden_copy", "cycle_ritual", "revelation"],
		["orbit", "mana_surge", "world_tree"],
		["burn_forest", "unity", "nature_god"],
	],
}


static func tree(hero: CharacterState) -> Array:
	if hero == null or hero.character_data == null:
		return []
	return TREES.get(hero.character_data.character_class, [])


static func valid_history(hero: CharacterState) -> bool:
	var rows := tree(hero)
	if hero.learned_talents.size() > rows.size():
		return false
	for i in hero.learned_talents.size():
		if hero.learned_talents[i] not in rows[i]:
			return false
	return true


static func ready(hero: CharacterState, route: String) -> bool:
	var tier := hero.learned_talents.size()
	if tier >= tree(hero).size():
		return false
	if route == "curse":
		return hero.curse_progress >= COSTS[tier]
	return route == "blessing" and hero.blessing_progress >= COSTS[tier]


static func routes(hero: CharacterState, tier: int, key: String) -> PackedStringArray:
	var result := PackedStringArray()
	if tier != hero.learned_talents.size() or tier >= tree(hero).size():
		return result
	var slot: int = tree(hero)[tier].find(key)
	if slot < 0:
		return result
	for route in ["curse", "blessing"]:
		if (slot == 1 or route == ROUTES[slot]) and ready(hero, route):
			result.append(route)
	return result


## 对未接入的效果只开放预览，防止玩家提前花掉永久进度。
static func available(key: String) -> bool:
	return key in ["nature_god", "secret_recipes", "bloodlust", "protection", "forbidden_copy", "revelation",
		"muster", "wrath", "swap_training", "holy_flame", "forge",
		"blood_finisher", "immortal", "veteran", "blood_throne", "war_god", "master_arms",
		"initiative", "frenzy", "ambidextrous", "moon_hunter",
		"eternal_hunt", "trap_master", "moon_favor", "endless_hunt", "chameleon", "hunt_goddess",
		"inspiration", "blood_moon", "regrowth", "sun_moon", "cycle_ritual"]
