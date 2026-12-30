extends Resource
class_name CurseInstance

enum State {
	INDUSTRY,
	REPORT,
	FRUIT,
}

## 同名诅咒逐张签发。新打出的牌已经入区，战后成功提交才启用报，跨章保留。
@export var instance_id := ""
@export var report_active := false
@export var definition: CurseDefinition
@export_enum("业", "报", "果") var state: int = State.INDUSTRY
@export_range(1, 3, 1) var depth: int = 1
@export_range(0, 99, 1) var maturity: int = 0
@export var sealed: bool = false
@export var persistent_data: Dictionary = {}


func get_curse_id() -> String:
	return definition.curse_id if definition != null else ""


func get_display_name() -> String:
	return definition.display_name if definition != null else "未知诅咒"


func get_state_label() -> String:
	match state:
		State.INDUSTRY:
			return "业"
		State.REPORT:
			return "报"
		State.FRUIT:
			return "果"
		_:
			return "未知"


func is_active_in_curse_zone() -> bool:
	return state == State.REPORT and report_active


func transform_to_report() -> bool:
	if state != State.INDUSTRY:
		return false
	state = State.REPORT
	maturity = 0
	sealed = false
	return true


func get_summary() -> String:
	if state == State.INDUSTRY:
		return get_display_name() + "之业 · 牌库"
	var label := get_display_name() + "之报"
	var badge := str(persistent_data.get("miracle", ""))
	if get_curse_id() == "devotion" and DevotionEffect.OPTIONS.has(badge):
		label += " · " + str(DevotionEffect.OPTIONS[badge][0])
	return label + " · " + ("本局生效" if report_active else "留在诅咒区")
