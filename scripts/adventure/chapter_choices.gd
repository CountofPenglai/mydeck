extends RefCounted
class_name ChapterChoices

## 选择树只读。界面逐步提交稳定 ID，结算时重新走一遍相同分支，拒绝过期的选择。
var run: PartyRunState
var room: AdventureRoomState
var data: Dictionary
var options: Array[Dictionary] = []
var bag: CharacterState
var can_scout: bool


func _init(state: PartyRunState, location: AdventureRoomState) -> void:
	run = state
	room = location
	data = room.runtime_data
	bag = run.party[0]
	can_scout = not AdventureRevealService.targets(run.floor_state).is_empty()
	if room.completed or run.run_failed or run.run_complete:
		return
	if room.room_type == AdventureEnums.RoomType.SHELTER:
		_camp()
	elif room.room_type == AdventureEnums.RoomType.EVENT and data.get("prepared", false):
		_event()


func _add(id: String, label: String, preview: String, steps := [], cost := 0, allowed := true) -> void:
	var reason := ""
	if cost > run.gold:
		reason = "金币不足"
	elif not allowed:
		reason = "没有新情报或本次机会已使用"
	elif not steps.is_empty() and entries(steps.front(), [], id).is_empty():
		reason = "缺少可用的目标或物品"
	options.append({"id": id, "label": label, "preview": preview, "steps": steps, "cost": cost,
		"available": reason.is_empty(), "reason": reason})


func find(id: String) -> Dictionary:
	for option in options:
		if option.id == id:
			return option
	return {}


func valid(id: String, picks: Array) -> bool:
	var option := find(id)
	if option.is_empty() or not option.available or option.steps.size() != picks.size():
		return false
	for i in picks.size():
		if not entries(option.steps[i], picks.slice(0, i), id).any(func(row): return row.id == picks[i]):
			return false
	return true


func _camp() -> void:
	if room.camp_visit_closed or not room.rest_used:
		return
	if not data.get("benefit", false):
		match room.shelter_type:
			AdventureEnums.ShelterType.OUTPOST:
				_add("lesson", "老兵教导 · 免费删牌", "删去指定队员的一张非诅咒牌。", ["hero", "card"])
			AdventureEnums.ShelterType.SANCTUARY:
				_add("bless", "自然恩赐 · 最大生命 +3", "本局最大生命 +3，立即恢复 3 点。", ["hero"])
			AdventureEnums.ShelterType.ADVENTURER_CAMP:
				if data.has("gift"):
					_add("gift", "领取战利品", describe(data.gift))
				else:
					_add("swap", "交换战利品 · 同品质三选一", "交出一件装备，可选刚领取的装备。", ["gear", "exchange"])
					_add("keep", "保留装备", "放弃本次置换。")
	if AdventureCamp.remaining(room) <= 0:
		return
	_add("bandage", "包扎伤口", "恢复最大生命的 %d%%，每人一次。" % (25 + int(AdventureCurios.powers(run).get("bandage", 0))), ["hero"])
	_add("armor", "加固防具", "下场战斗开始时获得 8 护甲，每人一次。", ["hero"])
	if not AdventureCamp.used(room, "tactics"):
		_add("tactics", "战术推演", "下场战斗全队起始手牌 +1。", [], 0, not run.adventure_flags.get("tactical_rehearsal", false))
	if not AdventureCamp.used(room, "scout"):
		_add("scout", "侦查", "标出半径 2 格内的隐藏宝箱、黑市和问号。已侦查问号避免随机战斗，危险超过 16 时除外。", [], 0, can_scout)
	if not AdventureCamp.used(room, "pack"):
		_add("pack", "整理行装", "三选一，取得 1 件基础消耗品。", ["supplies"])


func _event() -> void:
	var curse := "选择 1 名队员获得 1 张普通诅咒。"
	match room.content_id:
		"salvage":
			if data.has("private"):
				_add("take_private", "打开船长私藏", "保留甲板所得，三选一。", ["private"])
				return
			if data.has("cargo"):
				_add("lift", "吊走货舱财物", "保留甲板所得，另获 " + ("20 金币" if data.cargo == "gold" else describe(data.cargo)))
				_add("captain", "改吊船长室铁箱", "放弃货舱所得。1–4（4/6）触发沉船守卫特殊精英战，胜利得常规精英奖励。5（1/6）装备三选一。6（1/6）两件装备和一件奇物三选一。")
			else:
				_add("deck", "带着 10 金币撤离", "甲板所得已经送上岸，结束打捞。")
				_add("dive", "进入货舱 · 1D6", "10 金币始终保留。1（1/6）损失 6 点生命并结束，2–3（2/6）20 金，4–5（2/6）装备，6（1/6）奇异奇物。看清后再决定是否改吊。", ["hero"])
		"case":
			var supply := _names(data.supplies)
			_add("single", "小心取出一件", supply, ["supplies"])
			_add("purse", "拿走钱袋", "获得 15 金币。")
			_add("rescue", "抢救整箱 · 1D6", supply + "\n1–2（2/6）全碎，3–5（3/6）随机保住两件，6（1/6）全部保住，另获隐形、飞行、龙息药水中的随机一瓶，不解锁秘传配方。")
		"market":
			var trades: Array = data.trades
			if not trades.has("quarter"):
				_add("quarter", "独眼军需官", "交出 2 件基础消耗品换取 " + describe(data.gear[0]), ["basic", "basic"])
			if not trades.has("vendor"):
				_add("vendor", "流浪药商 · 5 金", "随机 2 瓶不同基础药剂，不含秘传或投掷物。", [], 5)
			if not trades.has("collector"):
				_add("collector", "古物收藏家", "交出 2 件装备换取 " + describe(data.curios[0]), ["gear", "gear"])
			if not trades.has("carry"):
				_add("carry", "帮忙搬货", "获得 15 金币。")
			if data.masked and not trades.has("masked"):
				_add("masked", "蒙面古物商", "以一件奇物换取同品质的另一件，三选一。", ["curio", "exchange"])
		"bell":
			var find_text := describe(data.curios[0]) if room.scouted else "水下未知奇物（侦查可辨认）"
			_add("swim", "亲自潜水", "选 1 人损失 25% 最大生命，取回 " + find_text, ["hero"])
			_add("hire", "雇佣潜水者 · 35 金", "取回 " + find_text, [], 35)
			_add("repair", "帮忙修缮", "获得 15 金币，侦查一次，退潮集市额外一次交易。")
		"weaver":
			_add("stitch", "接受缝补", curse + "全队恢复 20% 最大生命。", ["hero"])
			_add("meal", "留下吃晚饭 · 10 金", "全队恢复 10% 最大生命。", [], 10)
			_add("directions", "打听附近的路", "侦查一次。", [], 0, can_scout)
		"sentry":
			_add("teach", "学一手绝活", "用一张基础或普通职业牌换稀有职业牌，三选一。", ["hero", "basic_card", "rare"])
			_add("drill", "双人守桥操练", "危险 +1，两名不同队员各移除一张非诅咒牌。", ["hero", "card", "hero", "card"])
			_add("watch", "替他站一班岗", "危险 +1，获得 " + describe(AdventureCurios.ITEMS.watch.resource_path))
		"harbor":
			_add("family", "协助家属打捞遗骸", "奇异奇物二选一，记下遇难者名单。", ["curios"])
			_add("channel", "协助工人疏通航道", "获得 20 金币，装备二选一。", ["gear_offer"])
			_add("loot", "趁乱搜刮沉船", "获得 70 金币。")
		"scribe":
			_add("invoice", "替商会传递货单", "获得 25 金币。")
			_add("letter", "替受咒者传递家书", "危险 +1，获得 " + describe(AdventureCurios.ITEMS.copy.resource_path))
			_add("purchase", "托人购买物资 · 25 金", "基础消耗品三选二，另获随机基础药剂一瓶。", ["supplies", "supplies"], 25)
		"mule":
			_add("follow", "跟它去仓库", "侦查一次。", [], 0, can_scout)
			_add("unpack", "卸下药袋，替它交差", "基础消耗品三选二。", ["supplies", "supplies"])
		"armory":
			if data.get("choosing", false):
				_add("rack", "取下武器架上的装备", "中库已通过，史诗装备二选一。", ["gear_offer"])
				return
			var stage := int(data.stage)
			var gain := ["2 个爆裂瓶", "史诗装备二选一", describe(data.curios[0])]
			var label := ["外库 · 配重闸", "中库 · 踏板连弩", "内库 · 自毁引信"]
			var info := "成功获得 " + str(gain[stage]) + "。失败重伤撤离，已获奖励保留，生命最低为 1。"
			_add("check", label[stage], info, ["check"])
			for aid: String in [["giant"], ["small", "flight"], ["insight", "blast"]][stage]:
				var count := 2 if aid == "blast" else 1
				var text := AdventurePotionService.find_recipe(aid).item_name
				var benefit: String = {"insight": "优势检定", "blast": "失败只伤出手者"}.get(aid, "免检通过")
				_add(aid, "%s ×%d · %s" % [text, count, benefit], info, ["check"], 0, ChapterEvents.ingredient_ids(run, aid).size() >= count)
			_add("withdraw", "带着所得撤离", "结束搜寻，保留已获得的全部奖励。")
			return
		"arrows":
			_add("story", "讲讲新月河岸的日子", "侦查半径 2 格内的所有问号，全队腐化 %d → %d。" % [run.corruption, maxi(0, run.corruption - 1)], [], 0, can_scout or run.corruption > 0)
			_add("pluck", "拔出白羽教习箭", "全队每人稀有职业牌三选一，可以单独放弃。")
		"litter":
			_add("repair_litter", "拆一件闲置武器", "交出 1 件未装备的武器，使一名伤员恢复至满生命。", ["weapon", "hero"])
			_add("escort", "陪他们走一程", "危险 +1，全队恢复 20% 最大生命。")
		"volley":
			_add("wait", "等齐射的空隙", "危险 +1，获得 30 金币。")
			_add("rush", "强行翻车取械", "一名队员损失 25% 最大生命，史诗装备二选一。", ["hero", "gear_offer"])
			_add("crawl", "从车底钻过去", "交出缩小药水，无伤取得同一组装备中的一件。", ["gear_offer"], 0, not ChapterEvents.ingredient_ids(run, "small").is_empty())
			_add("bypass", "绕路离开", "放弃奖励，结束事件。")
			return
		"wages":
			_add("sign", "在阵亡名册上签字", "获得 45 金币，签名者下场战斗起始手牌 −1。", ["hero"])
			_add("post", "垫付邮资 · 20 金", describe(data.curios[0]), [], 20)
		"officer":
			_add("retreat", "照旧谱撤退", "下场战斗全队起始手牌 +1，与战术推演不叠加。")
			_add("wager", "押 20 金另走一步", "1–2（2/6）失去赌注，3–5（3/6）指定队员随机稀有职业牌，6（1/6）史诗职业牌三选一。赌注不退。", ["hero"], 20)
		"ward":
			_add("donate", "献血", "一人损失 20% 最大生命，另外两人各恢复 35%。", ["hero"])
			_add("receive", "领血", curse + "全队恢复 30% 最大生命。", ["hero"])
		"supper":
			_add("eat", "坐下领餐", "免战，全队恢复 15% 最大生命。")
			_add("fight", "端走银盘 · 战斗", "盾卫、马丁弟兄、圣枪兵。前三轮轮末，领餐格上的单位恢复 8 点生命。胜利取得 " + describe(AdventureCurios.ITEMS.hand.resource_path))
		"nail":
			_add("salute", "敬礼，陪他们站岗", "免战，下场战斗全队各获一层抵挡。")
			_add("fight", "拔出长钉 · 战斗", "刑罚骑士与执旗官。每轮点名至多两人，轮末钉影格上单位受到 8 点固定伤害并定身。胜利取得 " + describe(AdventureCurios.ITEMS.pin.resource_path))
		"mason":
			_add("crack", "吊它回屋檐", "危险 +1，下场教堂战指定圣徽柱耐久从 8 降为 4。", ["pillar"])
			_add("tools", "带走拆墙工具", "获得 2 个爆裂瓶。")
		"dog":
			_add("sit", "挨着它坐一会儿", "全队恢复 15% 最大生命。")
			_add("walk", "跟它去散步", "侦查一次。", [], 0, can_scout)
	_add("leave", "暂时离开", "保留本次进度，稍后可回来。")


static func describe(path: String) -> String:
	var item := load(path) as ItemData
	if item == null:
		push_error("事件物品缺失 " + path)
		return "物品定义缺失"
	var name: String = item.caption() if item is CurioData else item.item_name
	return name + "　" + RulesTextFormatter.format_item(item)


func _names(paths: Array) -> String:
	var names := PackedStringArray()
	for path in paths:
		names.append((load(path) as ItemData).item_name)
	return "、".join(names)


func entries(step: String, picks: Array, action: String) -> Array:
	var out := []
	match step:
		"hero", "check":
			for h in run.party:
				var id := h.adventure_character_id
				if h.current_health <= 0 or id in picks or (action in ["armor", "bandage"] and AdventureCamp.used(room, action, id)):
					continue
				if action == "repair_litter" and h.current_health >= h.get_max_health():
					continue
				if action in ["lesson", "drill", "teach"] and _cards(h, action == "teach").is_empty():
					continue
				var loss := ChapterEvents.health_cost(h, action)
				if loss >= h.current_health:
					continue
				var text := "%s    %d/%d" % [h.get_character_name(), h.current_health, h.get_max_health()]
				if step == "check":
					text += "\n" + ChapterEvents.check(run, h, int(data.stage), action).text
				elif loss > 0:
					text += "    损失 %d 生命" % loss
				out.append({"id": id, "label": text})
		"basic_card", "card":
			for h in run.party:
				if h.adventure_character_id == picks.back():
					return _cards(h, step == "basic_card")
		"rare":
			for candidate in data.lessons.get(picks.front(), []):
				out.append({"id": candidate.card_id, "label": candidate.name + "　" + candidate.description})
		"gear", "curio", "basic", "weapon":
			for stack in bag.inventory:
				var item := stack.item_data
				if step == "basic" and (not item is ConsumableData or not AdventurePotionService.CATALOG.consumables.has(item)):
					continue
				if step == "curio" and not item is CurioData:
					continue
				if step in ["gear", "weapon"] and (not item is EquipmentData or (step == "weapon" and not item.is_weapon())):
					continue
				if picks.count(stack.stack_id) >= stack.count:
					continue
				if action in ["swap", "masked"] and exchange(item).size() < 3:
					continue
				out.append({"id": stack.stack_id, "label": describe(item.resource_path)})
			if step == "gear":
				for member in run.party:
					for slot in CharacterEquipmentModel.VALID_SLOTS:
						var item := CharacterEquipmentModel.get_slot_equipment(member, slot)
						var id := str(member.equipment_instance_ids.get(slot, ""))
						if item == null or id.is_empty() or id in picks or (action == "swap" and exchange(item).size() < 3):
							continue
						out.append({"id": id, "label": member.get_character_name() + " · 已装备　" + describe(item.resource_path)})
		"pillar":
			var twisted := ["万军之剑 → 天降审判", "圣翼降临 → 折翼坠击", "不破圣盾 → 剥夺圣盾", "生命圣餐 → 饥渴圣餐"]
			for i in CathedralBattle.BADGES.size():
				out.append({"id": CathedralBattle.BADGES[i], "label": CathedralBattle.NAMES[i] + "　" + CathedralBattle.DESCRIPTIONS[i] + "\n破柱后　" + twisted[i]})
		"supplies", "private", "gear_offer", "exchange", "curios":
			var paths: Array
			if step == "exchange":
				var item := ChapterEvents.owned(run, picks[0])
				if item == null:
					return []
				paths = exchange(item)
			else:
				paths = data["gear" if step == "gear_offer" else step]
			for path in paths:
				if not picks.has(path):
					out.append({"id": path, "label": describe(path)})
	return out


func exchange(item: ItemData) -> Array:
	var quality := int(item.quality) if item is CurioData else int(item.rarity)
	var paths: Array = data.exchange.get(str(quality), []).duplicate()
	paths.erase(item.resource_path)
	return paths.slice(0, 3)


func _cards(h: CharacterState, basic: bool) -> Array:
	var rows := []
	for stack in h.deck:
		var card := stack.card_data
		if card == null or card.is_curse_card():
			continue
		if basic and (card.rarity not in [CardEnums.Rarity.COMMON, CardEnums.Rarity.BASIC] or card.card_class != h.character_data.character_class):
			continue
		rows.append({"id": stack.stack_id, "label": card.card_name + "　" + RulesTextFormatter.format_card(card)})
	return rows
