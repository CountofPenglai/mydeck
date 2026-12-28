extends RefCounted
class_name SiegeOrder

## 整个合击共享一张预告，记录声明结果，不存放本回合的实际路径。
var id: StringName
var recipient: StringName
var target := -1
var direction := -1
var push_direction := -1
var origin := BattleHexGrid.INVALID_CELL
var route: Array[Vector2i] = []
var centers: Array[Vector2i] = []
var passed_to_guard := false
var sweep_direction := -1
