extends RefCounted
class_name BattleMiracleRules

## 普通奇迹的范围、效果与支付分离。施法原点由来源指定，预警与结算共用同一几何。
const IDS := ["martyrdom", "alms", "ascension", "judgment"]


static func area(c: BattleController, id: String, origin: Vector2i, center: Vector2i, u: BattleUnitState) -> Array[Vector2i]:
	match id:
		"ascension":
			var direction := BattleHexGrid.direction_index(origin, center)
			var trace := BattleHexCharge.trace(c, u, direction, 6)
			return BattleHexLines.cells(c.map_data, origin, direction, trace.cells.size(), 3)
		"judgment":
			return c.map_data.get_cells_in_range(center, 1)
	return c.map_data.get_cells_in_range(origin, 3)


static func cast(context: Dictionary, id: String, origin: Vector2i, center: Vector2i) -> void:
	var c := context.controller as BattleController
	var u := context.user as BattleUnitState
	var card := context.card as CardData
	var cells := area(c, id, origin, center, u)
	var victims := BattleHexLines.opponents(c, u, cells)
	var metadata := DamageContext.fixed_metadata({"source_card": card, "curse_source": true})
	match id:
		"martyrdom":
			for t in victims:
				if not c.should_cancel_hostile_effect(u, t, "圣盾奇迹", card):
					t.lose_armor(6, context)
			for ally in c.units:
				if ally.faction == u.faction and ally.is_alive() and ally.is_deployed:
					ally.gain_armor(6, context)
		"alms":
			# 使用结算栈中本次行动的吸血开关，按每名目标实际掉血治疗。
			u.active_attack_lifesteal_cards[card.get_instance_id()] = true
			for t in victims:
				c.apply_damage(u, t, 4, "圣杯奇迹", metadata)
			for ally in c.units:
				if ally != u and ally.faction == u.faction and ally.is_alive() and ally.is_deployed:
					c.heal_unit(u, ally, 6, "圣杯奇迹")
		"ascension":
			var direction := BattleHexGrid.direction_index(origin, center)
			var line := BattleHexCharge.trace(c, u, direction, 6)
			BattleHexCharge.execute(c, u, line, "圣翼奇迹", func(steps: Array[Vector2i], _reef: bool):
				var covered := BattleHexLines.cells(c.map_data, origin, direction, steps.size(), 3)
				for t in BattleHexLines.opponents(c, u, covered):
					c.apply_damage(u, t, 8, "圣翼奇迹", metadata))
		"judgment":
			for t in victims:
				var amount := 10 if t.get_current_health() * 2 <= t.get_max_health() else 6
				c.apply_damage(u, t, amount, "圣剑奇迹", metadata)
