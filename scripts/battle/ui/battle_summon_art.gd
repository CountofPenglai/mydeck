extends RefCounted
class_name BattleSummonArt

## 占物件格的召唤物与棋子共用绘制顺序。姿态只由既有编号决定，脚点、瞄准与选取共用同一比例。
const K := BattleObjectDefinition.Kind
static var _anchor := BattleSummonArt.new(preload("res://assets/art/battle_units/summons/lake_anchor.webp"), 0.76, 0.44)
static var _flag := BattleSummonArt.new(preload("res://assets/art/battle_units/summons/battle_standard.webp"), 0.87, 0.15)
static var _arm := BattleSummonArt.new(preload("res://assets/art/battle_units/summons/kraken_arm.webp"), 0.95, 0.50)
static var _hook := BattleSummonArt.new(preload("res://assets/art/battle_units/summons/kraken_hook.webp"), 0.86, 0.65)

var texture: Texture2D
var scale: float
var foot: Vector2
var _silhouette: BitMap
var _trim: Rect2


func _init(image: Texture2D, size: float, pivot: float) -> void:
	texture = image
	scale = size
	foot = Vector2(pivot, 305.0 / 320.0)


static func for_object(object: BattleObjectState) -> BattleSummonArt:
	match object.definition.kind:
		K.LAKE_ANCHOR:
			return _anchor
		K.BATTLE_STANDARD:
			return _flag
		K.KRAKEN_ARM:
			return _arm if object.object_id % 2 == 0 else _hook
	return null


func rect(center: Vector2, pitch: float) -> Rect2:
	var side := pitch * scale
	return Rect2(center.round() - foot * side, Vector2.ONE * side)


func _prepare_mask() -> void:
	if _silhouette == null:
		var image := texture.get_image()
		_silhouette = BitMap.new()
		_silhouette.create_from_image_alpha(image, 0.32)
		var used := image.get_used_rect()
		_trim = Rect2(Vector2(used.position) / texture.get_size(), Vector2(used.size) / texture.get_size())


func bounds(center: Vector2, pitch: float) -> Rect2:
	_prepare_mask()
	var box := rect(center, pitch)
	return Rect2(box.position + _trim.position * box.size, _trim.size * box.size)


func contains(center: Vector2, pitch: float, point: Vector2) -> bool:
	var box := rect(center, pitch)
	if not box.has_point(point):
		return false
	_prepare_mask()
	var uv := (point - box.position) / box.size
	return _silhouette.get_bitv(Vector2i(uv * Vector2(_silhouette.get_size())))
