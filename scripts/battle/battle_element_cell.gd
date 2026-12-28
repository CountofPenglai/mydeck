extends Resource
class_name BattleElementCell

@export var cell: Vector2i = Vector2i.ZERO
@export_range(0, 4, 1) var element: int = 0

## 关闭时保持至被采集或消耗，之后不会补充。
@export var renewable := true
