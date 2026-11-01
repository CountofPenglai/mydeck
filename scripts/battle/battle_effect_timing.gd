extends RefCounted
class_name BattleEffectTiming

# 仅管理表现时钟与条目来源。规则继续由 runner 顺序执行；不使用 Timer、全局时间缩放或随机数。
var enabled := false
var paused := false
var speed := 1.0
var remaining := 0.0
var _entries: Array[BattleResolutionEntry] = []
var _groups: Array[Dictionary] = []
var _atomic_wait := 0.0


func reset() -> void:
	remaining = 0.0
	_entries.clear()
	_groups.clear()
	_atomic_wait = 0.0


func is_trigger() -> bool:
	return not _entries.is_empty() and _entries.back().is_trigger


func default_effect_time() -> float:
	return _entries.back().default_effect_time if not _entries.is_empty() else BattleResolutionEntry.DEFAULT_EFFECT_TIME


func make_entry(callback: Callable, args: Array, priority: int, order: int, label: String, context, duration: float = -1.0, trigger: bool = false) -> BattleResolutionEntry:
	var entry := BattleResolutionEntry.create(callback, args, priority, order, label, context)
	entry.is_trigger = trigger or is_trigger()
	entry.default_effect_time = default_effect_time()
	entry.resolution_time = 0.0 if entry.is_trigger else (entry.default_effect_time if duration < 0.0 else maxf(0.0, duration))
	if not _groups.is_empty() and not entry.is_trigger:
		entry.presentation_group = _groups.back()
		entry.presentation_group["pending"] += 1
	return entry


func enter(entry: BattleResolutionEntry) -> void:
	_entries.append(entry)


func leave(entry: BattleResolutionEntry, atomic_scope_active: bool) -> float:
	_entries.pop_back()
	var duration := entry.resolution_time
	if not entry.presentation_group.is_empty():
		var group := entry.presentation_group
		group["duration"] = maxf(float(group["duration"]), duration)
		group["pending"] -= 1
		duration = float(group["duration"]) if int(group["pending"]) == 0 else 0.0
	# 攻击／后代围栏有同步返回值契约，其内部工作属于当前原子效果；在围栏外统一停顿。
	_atomic_wait = maxf(_atomic_wait, duration)
	return take_atomic_wait(atomic_scope_active)


func take_atomic_wait(atomic_scope_active: bool) -> float:
	if not _entries.is_empty() or atomic_scope_active:
		return 0.0
	var duration := _atomic_wait
	_atomic_wait = 0.0
	return duration


func configure_card(effect: CardEffect, context: Dictionary, targets: Array) -> void:
	if _entries.is_empty() or effect == null:
		return
	var entry: BattleResolutionEntry = _entries.back()
	entry.default_effect_time = maxf(0.0, effect.resolution_time)
	entry.resolution_time = 0.0 if entry.is_trigger or is_trigger() or effect.uses_queued_resolution_steps(context, targets) else entry.default_effect_time


func mark_primary_effect() -> void:
	if not _entries.is_empty() and not is_trigger():
		_entries.back().resolution_time = default_effect_time()


func skip_current_interval() -> void:
	if not _entries.is_empty():
		_entries.back().resolution_time = 0.0


func begin_group() -> void:
	_groups.append({"pending": 0, "duration": 0.0})


func end_group() -> void:
	_groups.pop_back()


func wait_after_effect(duration: float) -> void:
	if enabled and duration > 0.0:
		remaining = maxf(remaining, duration)


func is_waiting() -> bool:
	return enabled and remaining > 0.0


func advance(delta: float) -> bool:
	if not is_waiting() or paused or speed <= 0.0:
		return false
	remaining = maxf(0.0, remaining - maxf(0.0, delta) * speed)
	if remaining <= 0.000001:
		remaining = 0.0
		return true
	return false
