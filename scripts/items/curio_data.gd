extends ItemData
class_name CurioData

## 奇物是共享背包中的唯一物品。只读定义，战斗次数由战斗各自记录。
@export var curio_id: StringName
@export_enum("奇异", "珍稀", "传奇") var quality := 0
@export var price := 0
@export var power: StringName
@export var amount := 0


func caption() -> String:
	return ["奇异", "珍稀", "传奇"][quality] + " · " + item_name
