extends Node2D

## 单独保留在地面和棋子之间。只在棋子重新排布时更新位置，烟气由同一份材质自行流动。
const SMOKE := preload("res://scripts/folio/curse_smoke.gdshader")
var _plumes: Array[Rect2] = []
var _fades := PackedColorArray()
var _ink := ShaderMaterial.new()


func _ready() -> void:
	_ink.shader = SMOKE
	_ink.set_shader_parameter("battle", true)
	material = _ink
	FolioMotion.preferences_changed.connect(_sync_motion)
	_sync_motion()


func _sync_motion() -> void:
	_ink.set_shader_parameter("still", FolioMotion.speed == 2)


func begin_frame(observing: bool) -> void:
	if not _plumes.is_empty():
		_plumes.clear()
		_fades.clear()
		queue_redraw()
	self_modulate.a = 0.52 if observing else 1.0


static func empowered(unit: BattleUnitState) -> bool:
	var state := unit.enemy_state
	if state == null or state.enemy_data == null or state.enemy_data.enemy_rank == EnemyEnums.EnemyRank.BOSS:
		return false
	return (not state.danger_curses.is_empty() or not state.battle_curse_id.is_empty()) \
		and unit.faction == BattleUnitState.Faction.ENEMY and unit.is_deployed and unit.is_alive()


func follow(unit: BattleUnitState, foot: Vector2, extent: float, facing := 1.0, opacity := 1.0) -> void:
	if not empowered(unit):
		return
	# 多条诅咒仍只画一组。主烟在后肩，短烟贴近身侧，转身和受击时一起移动。
	var phase := fposmod(unit.unit_id * 0.618, 1.0)
	_plumes.append(Rect2(foot + Vector2(0.34 * facing - 0.43, -1.01) * extent, Vector2(0.86, 0.96) * extent))
	_fades.append(Color(phase, 0, 0, opacity * 0.85))
	_plumes.append(Rect2(foot + Vector2(-0.31 * facing - 0.33, -0.83) * extent, Vector2(0.66, 0.77) * extent))
	_fades.append(Color(1.0 - phase, 0, 0, opacity * 0.69))
	queue_redraw()


func _draw() -> void:
	for i in _plumes.size():
		draw_rect(_plumes[i], _fades[i])
