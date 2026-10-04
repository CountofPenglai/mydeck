extends Resource
class_name BattleMapTemplate

@export var template_id: StringName
@export var display_name: String
@export var version: int = 1
@export var chapter: int = 1
@export var allowed_tiers: PackedInt32Array = [0, 1, 2, 3, 5]
@export var excluded_enemy_archetypes: PackedStringArray = []
@export var authored_map: BattleMapData
@export var terrain_candidates: Array[Vector2i] = []
@export var object_candidates: Array[Vector2i] = []
@export var protected_cells: Array[Vector2i] = []
@export var terrain_budget: Vector2i = Vector2i(5, 8)
@export var object_budget: Vector2i = Vector2i(3, 5)
