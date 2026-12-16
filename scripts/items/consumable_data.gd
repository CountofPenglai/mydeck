extends ItemData
class_name ConsumableData

@export var consume_label: String = "使用"

## 稳定配方键同时指定营地材料和战斗效果。
@export var recipe_id: StringName
@export var ingredients: Array[int] = []
@export var initially_known := false
@export var refillable := false

@export_enum("不限:0", "投掷:3") var attack_mode: int = CardEnums.AttackMode.UNRESTRICTED

func is_thrown() -> bool:
	return attack_mode == CardEnums.AttackMode.THROWN
