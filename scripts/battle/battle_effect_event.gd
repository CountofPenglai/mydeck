extends RefCounted
class_name BattleEffectEvent

# 规则层只发布已经发生的事实。保留落点快照，死亡／销毁后仍可播放；表现不反向修改规则。
enum Kind { STRIKE, SHIELD, HIT, BLOCK, DRAW, HEAL }

var kind: Kind
var target_ref: WeakRef
var target_position := Vector2.ZERO
var source_position := Vector2.ZERO
var radius := 22.0
var amount := 0
var shield_status: StringName
var is_trigger := false
var action_id := 0
var motion: int = BattleStrikeFeedback.Motion.IMPACT
var source_id := 0
var target_id := 0


# 单位和场景物件共用的伤害表现入口；在规则已确定实际伤害、死亡回调尚未发生时调用。
# 被取消的攻击不调用；抵消伤害可保留灰色轨迹及抵挡反馈。转换成状态的效果不伪造受伤。
static func publish_damage(controller: BattleController, source, target, actual_damage: int, metadata: Dictionary = {}, blocked: bool = false) -> void:
	# strike_motion 也可由非武器的射击效果显式传入；不添加有玩法含义的 strike 标记。
	if bool(metadata.get("strike", false)) or int(metadata.get("strike_motion", -1)) >= 0:
		publish(controller, Kind.STRIKE, source, target, maxi(0, actual_damage), int(metadata.get("strike_motion", BattleStrikeFeedback.Motion.IMPACT)))
	if actual_damage > 0:
		publish(controller, Kind.HIT, source, target, actual_damage)
	elif blocked:
		publish(controller, Kind.BLOCK, source, target)


static func publish(controller: BattleController, event_kind: Kind, source, target, value: int = 0, strike_motion: int = BattleStrikeFeedback.Motion.IMPACT, shield_status: StringName = &"") -> void:
	if controller == null or target == null:
		return
	var event := BattleEffectEvent.new()
	event.kind = event_kind
	event.shield_status = shield_status
	event.target_ref = weakref(target)
	event.target_id = target.get_instance_id()
	event.source_id = source.get_instance_id() if source != null else 0
	event.motion = strike_motion
	if target is BattleUnitState:
		event.target_position = target.position
		event.radius = target.token_radius
	elif target is BattleObjectState and controller.map_data != null:
		event.target_position = controller.map_data.cell_to_map(target.cell)
	else:
		return
	event.source_position = source.position if source is BattleUnitState else event.target_position - Vector2(50, 0)
	event.amount = value
	event.is_trigger = controller.resolution_runner.timing.is_trigger()
	event.action_id = controller.get_current_action_id()
	controller.effect_presented.emit(event)


func live_position() -> Vector2:
	var target: Object = target_ref.get_ref() if target_ref != null else null
	if target is BattleUnitState and target.is_alive() and target.is_deployed:
		return target.position
	return target_position
