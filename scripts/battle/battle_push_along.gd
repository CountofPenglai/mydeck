extends RefCounted
class_name BattlePushAlong

## 每段移动持有一份推行状态。接触伤害和目标阵营由来源决定，冲锋和射弹共用位移。
## 来源在每次跟进前调用 advance，下一正文步骤须等待本步派生效果并检查 stopped。
var target: BattleUnitState
var stopped := false
var _state: Dictionary
var _reduction := 0


func bind(c: BattleController, source: BattleUnitState, victim: BattleUnitState) -> void:
	target = victim
	stopped = c.should_cancel_hostile_effect(source, victim, "推行")
	_reduction = 1 - BattleForcedMovement.distance(c, victim, 1)
	_state = {"unit": victim, "source": source, "remaining": 0,
		"moved": 0, "start": victim.cell, "bonus": 0, "slides": 0, "sliding": 0}


## 斜向推行沿出手时已确定的路线逐步前进。推到轴线末端时延续最后一步的方向。
static func next_direction(axis: Array[Vector2i], cell: Vector2i, progress: int) -> Vector2i:
	if progress < axis.size():
		return BattleForcedMovement.direction_to(cell, axis[progress], false)
	return BattleForcedMovement.direction_to(axis[-2], axis[-1], false)


func advance(c: BattleController, cell: Vector2i, remaining: int, direction: Vector2i) -> void:
	if stopped or not target.is_alive() or not target.is_deployed or target.cell != cell:
		return
	if remaining <= _reduction:
		stopped = true
		return
	_state.direction = direction
	_state.remaining = 1
	# 只在这一步的工作副本中引用本对象，避免和保存的状态相互持有。
	var step := _state.merged({"push": self})
	BattleForcedMovement._step(c, step)
	c.enqueue_effect(_settled, [step, cell], 0, "推行复核", null, 0.0)


func _settled(step: Dictionary, cell: Vector2i) -> void:
	_state.moved = step.moved
	_state.slides = step.slides
	if target.cell == cell:
		stopped = true


func finish(c: BattleController) -> void:
	if target != null:
		BattleForcedMovement._finish(c, _state)
