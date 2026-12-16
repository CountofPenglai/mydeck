extends OrdinaryCurseEffect
class_name DevotionEffect

## 虔信只借用普通奇迹的选格、命中与效果。普通业的生命代价不随之继承。
const OPTIONS := {
	"alms": ["圣杯", "范围3内对敌人造成4点固定伤害并吸血，其他友军恢复6生命。", "回合开始恢复4生命"],
	"martyrdom": ["圣盾", "范围3内敌人失去6护甲，所有友军获得6护甲。", "伤害减免+2"],
	"ascension": ["圣翼", "选择方向，冲锋至多6格，对宽3范围的敌人造成8点固定伤害。", "最大AP和移动距离+1"],
	"judgment": ["圣剑", "选择范围4内1格，对周围一圈造成6点固定伤害，半血及以下改为10点。", "每回合首击伤害+3"],
}


func _effect(context: Dictionary) -> OrdinaryCurseEffect:
	var id := str(context.get("card_choice", ""))
	if not OPTIONS.has(id):
		return null
	return CurseCatalog.find(id).industry_card.effect as OrdinaryCurseEffect


func requires_card_choice(context: Dictionary = {}) -> bool:
	return not context.has("card_choice")


func get_card_choice_prompt(_context: Dictionary = {}) -> String:
	return "选择奇迹。本图后续战斗生命上限降低6点并获得对应加护。"


func get_card_choice_options(context: Dictionary = {}) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for id in OPTIONS:
		var data: Array = OPTIONS[id]
		options.append({"id": id, "label": data[0], "description": data[1] + "\n加护　" + data[2],
			"enabled": id != "ascension" or context.user.can_start_voluntary_movement()})
	return options


func get_target_type_for_mode(context: Dictionary = {}, _play_mode: int = CardEnums.CardPlayMode.NORMAL, _default: int = CardEnums.TargetType.NONE) -> int:
	var effect := _effect(context)
	return CardEnums.TargetType.AREA if effect != null and effect.provides_area_target_cells() else CardEnums.TargetType.NONE


func provides_area_target_cells() -> bool:
	return true


func get_area_target_cells(context: Dictionary = {}) -> Array[Vector2i]:
	var effect := _effect(context)
	if effect != null and effect.provides_area_target_cells():
		return effect.get_area_target_cells(context)
	return []


func are_targets_valid(context: Dictionary = {}, targets: Array = [], write_log := true) -> bool:
	var effect := _effect(context)
	if effect == null or (effect.curse_id == "ascension" and not context.user.can_start_voluntary_movement()):
		return false
	return effect.are_targets_valid(context, targets, write_log) if effect.provides_area_target_cells() else targets.is_empty()


func get_target_declaration(context: Dictionary = {}, targets: Array = []) -> Array[BattleUnitState]:
	var effect := _effect(context)
	if effect != null:
		return effect.get_target_declaration(context, targets)
	return []


func play(context: Dictionary = {}, targets: Array = []) -> void:
	var effect := _effect(context)
	var instance := context.card.bound_curse_instance as CurseInstance
	if instance != null:
		instance.persistent_data["miracle"] = effect.curse_id
	effect.play(context, targets)
