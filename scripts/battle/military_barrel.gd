extends RefCounted
class_name MilitaryBarrel

## 同一桶只有一个爆心。引火者只加成其直接选定的桶，连爆独立判定。
static func configure(obj: BattleObjectState) -> void:
	obj.definition.military_barrel = true
	obj.definition.display_name = "军用炸药桶"
	obj.definition.description = "【可移动】摧毁、遇火或碰撞时引爆。距离1内造成10点环境伤害，距离2造成6点，向该范围施加火元素。"


static func explode(c: BattleController, obj: BattleObjectState, action_id: int) -> void:
	var cells := c.map_data.get_cells_in_range(obj.cell, 2)
	c._sort_cells_stably(cells)
	var meta := {"explosion": true, "damage_kind": CardEnums.DamageKind.FIRE, "environmental": true, "source_cell": obj.cell, "action_id": action_id, "barrel_id": obj.object_id}
	var victims := {}
	for cell in cells:
		var damage := (10 if c.map_data.get_distance(cell, obj.cell) <= 1 else 6) + obj.explosion_bonus
		var target := c.get_unit_at_cell(cell)
		if target != null:
			victims[target] = maxi(damage, victims.get(target, 0))
		var other := c.get_battle_object_at_cell(cell)
		if other != null and other.can_be_damaged():
			c.apply_object_damage(null, other, damage, "桶爆", meta)
	for target in victims:
		c.apply_environment_damage(target, victims[target], "桶爆", meta)
	# 先结清本次爆炸的伤害，再铺火。水减伤以爆炸发生时的地表为准。
	BattleSurfaceService.apply_fire_area(c, cells, meta)
