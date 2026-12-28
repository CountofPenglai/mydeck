extends RefCounted
class_name BattleElevation

## 高低差只在跨越边界时结算。主动位移与转移不会调用坠落。
static func blocks_push(c: BattleController, origin: Vector2i, destination: Vector2i) -> bool:
	return not c.map_data.is_high_ground(origin) and c.map_data.is_high_ground(destination)


static func fall(c: BattleController, unit: BattleUnitState, origin: Vector2i, destination: Vector2i) -> void:
	if not unit.is_flying() and blocks_push(c, destination, origin):
		c.apply_damage(null, unit, 6, "坠落", DamageContext.fixed_metadata({"environmental": true}))


static func downhill(c: BattleController, origin: Vector2i, target: Vector2i) -> bool:
	return c.map_data.is_high_ground(origin) and not c.map_data.is_high_ground(target)
