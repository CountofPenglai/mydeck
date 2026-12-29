extends Resource
class_name BattleObjectPlacement

@export var cell: Vector2i = Vector2i.ZERO
@export_enum(
	"Explosive Barrel:0",
	"Water Cistern:1",
	"Unstable Pillar:3",
	"Rubble:4"
) var object_kind: int = BattleObjectDefinition.Kind.EXPLOSIVE_BARREL
@export var fall_direction: Vector2i = Vector2i(1, 0)
