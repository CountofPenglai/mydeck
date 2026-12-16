extends RefCounted
class_name AdventureTalentService

## 界面只提交层号、路线及永久实例编号。草稿重新验证所有条件，保存失败不花进度。
static func learn(session: AdventureSessionService, hero_id: String, tier: int, key: String, route: String, options: Dictionary = {}) -> bool:
	if session == null or session._loadout_change_is_blocked() or session.pending_battle_scenario != null:
		return false
	return AdventureRunCommand.execute(session, func() -> bool:
		var hero := session._get_hero(hero_id)
		if hero == null or not session.current_run.get_active_party().has(hero):
			return false
		if not TalentCatalog.available(key) or not TalentCatalog.routes(hero, tier, key).has(route):
			return false
		if key in ["revelation", "forbidden_copy"] and not _bind_cards(hero, key, options):
			return false
		if key == "forge" and not AdventureReforge.apply(session.current_run, hero,
				str(options.get("weapon", "")), str(options.get("effect", "")), true):
			return false
		if key == "secret_recipes" and not AdventureFlask.grant(session.current_run, hero, StringName(options.get("recipe", ""))):
			return false
		hero.learned_talents.append(key)
		if key == "cycle_ritual":
			hero.ritual_choices += 1
		if route == "curse":
			hero.curse_progress = 0
		else:
			hero.blessing_progress = 0
		return true)


static func eligible_cards(hero: CharacterState) -> Dictionary:
	var cards := {}
	for stack in hero.deck:
		if stack != null and stack.card_data != null and not stack.card_data.is_curse_card():
			cards[stack.stack_id] = stack
	return cards


static func _bind_cards(hero: CharacterState, key: String, options: Dictionary) -> bool:
	var allowed := eligible_cards(hero)
	var id := str(options.get("source", ""))
	var original := allowed.get(id) as CardStack
	if original == null:
		return false
	if key == "revelation":
		var mods: Dictionary = hero.card_adventure_modifiers.get(id, {})
		mods["revelation"] = true
		hero.card_adventure_modifiers[id] = mods
		return true
	# 新实例复制牌本身，不复制原件的冒险绑定。
	var targets: Variant = options.get("targets", [])
	if not targets is Array or targets.size() < 1 or targets.size() > 2:
		return false
	allowed.erase(id)
	for target_id in targets:
		var target := allowed.get(target_id) as CardStack
		if target == null:
			return false
		allowed.erase(target_id)
		var index := hero.deck.find(target)
		hero.remove_permanent_card(target)
		var replacement := CardStack.new()
		replacement.card_data = original.card_data
		replacement.stack_id = hero.allocate_instance_id()
		hero.deck.insert(index, replacement)
	return true
