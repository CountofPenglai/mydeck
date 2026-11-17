extends RefCounted
class_name BattleResolutionEntry

# 时长为入队时的快照；触发来源随派生项传递，不改写共享卡牌资源。
const DEFAULT_EFFECT_TIME := 0.25

var entry_id := 0
var batch_id := 0
var parent_entry_id := 0
var sort_name: StringName
var death_scope_id := 0
var execution_frame: BattleActionFrame

var callback: Callable
var args: Array = []
var priority: int = 0
var order: int = 0
var label: String = ""
var context = null
var resolution_time: float = DEFAULT_EFFECT_TIME
var default_effect_time: float = DEFAULT_EFFECT_TIME
var is_trigger := false
var presentation_group: Dictionary = {}
var inline_step := false


static func create(new_callback: Callable, new_args: Array = [], new_priority: int = 0, new_order: int = 0, new_label: String = "", new_context = null) -> BattleResolutionEntry:
	var entry := BattleResolutionEntry.new()
	entry.callback = new_callback
	entry.args = new_args
	entry.priority = new_priority
	entry.order = new_order
	entry.label = new_label
	entry.context = new_context
	return entry
