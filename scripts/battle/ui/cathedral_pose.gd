extends RefCounted
class_name CathedralPose

## 画稿按脚点排版，六列六行。动作和移动共用地图的朝向与投影。
const ATLAS := preload("res://assets/art/battle_units/cathedral_poses.webp")
const SIZE := Vector2(336, 224)
const FOOT := Vector2(168, 199)
const HEIGHT := 172.0
enum Pose {
	REST, WIND, BRACE, KNEEL,
	DRAG, WINDUP, SWEEP, LOW,
	LIFT, HIGH, CHOP, COUNTER,
	DASH, REACH, SHOULDER, THROW,
	STUMBLE, SALUTE, FALLEN, ORACLE,
	IDOL, ASLEEP, RISING, OPEN,
	SHIELD, STRIP, CUP, THIRST,
	LANCE, SEIZE, BROKEN, CRASH,
	BLADE, RAISE, SMITE, RAIN
}


static func region(index: int) -> Rect2:
	return Rect2(Vector2(index % 6, floori(index / 6.0)) * SIZE, SIZE)


static func frame(unit: BattleUnitState, god: bool, track: BattleFigureMotion.Track, motion: CathedralMotion) -> int:
	if motion != null and motion.active(unit):
		var a := motion.age
		if motion.oracle and motion.action not in [CardIds.ENEMY_GOD_FALL, CardIds.ENEMY_GOD_WING]:
			return Pose.ORACLE
		match motion.action:
			CathedralBattle.ORACLE_REVEALED:
				return Pose.WIND if a < 0.075 else Pose.ORACLE
			CathedralBattle.AWAKENED:
				if a < 1.05: return Pose.ASLEEP
				if a < 1.40: return Pose.RISING
				if a < 1.51: return Pose.IDOL
				return Pose.OPEN if a < 1.91 else Pose.IDOL
			CardIds.ENEMY_PALADIN_PRESS:
				if a < 0.065: return Pose.DRAG
				if a < 0.19: return Pose.WINDUP
				return Pose.SWEEP if a < 0.31 else Pose.LOW
			CardIds.ENEMY_PALADIN_DOUBLE:
				if motion.landed and a >= motion.contact:
					return Pose.LOW
				return Pose.DRAG if a < 0.047 else Pose.DASH
			CardIds.ENEMY_PALADIN_THROW:
				if a < 0.148: return Pose.REACH
				if a < 0.315: return Pose.SHOULDER
				return Pose.THROW
			CardIds.ENEMY_PALADIN_GUARD:
				return Pose.LIFT if a < 0.14 else Pose.BRACE
			CardIds.ENEMY_PALADIN_VERDICT:
				if a < 0.09: return Pose.LIFT
				if a < 0.317: return Pose.HIGH
				return Pose.CHOP if a < 0.59 else Pose.BRACE
			CardIds.ENEMY_GOD_WING:
				if not god: return Pose.ORACLE
				if a < 0.06: return Pose.OPEN
				if a < 0.15: return Pose.LANCE
				return Pose.SEIZE if a < 0.275 else Pose.OPEN
			CathedralBattle.WING_LANDED:
				return Pose.SEIZE if god else Pose.REACH
			CathedralBattle.WING_SLAM:
				if a < 0.254: return Pose.SEIZE if god else Pose.SHOULDER
				return Pose.CRASH if god else Pose.CHOP
			CardIds.ENEMY_GOD_FALL:
				if motion.landed and a >= motion.contact:
					return Pose.CRASH if god else Pose.CHOP
				return Pose.BROKEN if god else Pose.DASH
			CardIds.ENEMY_GOD_SHIELD: return Pose.SHIELD
			CardIds.ENEMY_GOD_STRIP: return Pose.OPEN if a < 0.145 else Pose.STRIP
			CardIds.ENEMY_GOD_CUP: return Pose.CUP
			CardIds.ENEMY_GOD_THIRST: return Pose.THIRST
			CardIds.ENEMY_GOD_BLADES:
				if a < 0.081: return Pose.BLADE
				return Pose.RAISE if a < 0.286 else Pose.SMITE
			CardIds.ENEMY_GOD_RAIN: return Pose.OPEN if a < 0.24 else Pose.RAIN
	if track != null:
		if track.action == BattleFigureMotion.Action.ATTACK:
			if god: return Pose.RAISE if track.progress() < 0.24 else Pose.SMITE
			return Pose.LIFT if track.progress() < 0.24 else Pose.COUNTER
		if track.walking() and not track.forced:
			if god: return Pose.OPEN
			if track.pressing: return Pose.DRAG
			return Pose.LOW if sin(track.stride() * PI) < -0.35 else Pose.DRAG
	if unit.get_status("opportunity") != null:
		return Pose.SHIELD if god else Pose.BRACE
	return Pose.IDOL if god else Pose.REST


static func offset(m: CathedralMotion, flipped: bool) -> Vector2:
	var sign_x := -1.0 if flipped else 1.0
	var a := m.age
	match m.action:
		CardIds.ENEMY_PALADIN_PRESS:
			var pull := smoothstep(0.01, 0.15, a)
			var thrust := smoothstep(0.145, 0.25, a)
			return Vector2(sign_x * (0.06 * pull - 0.23 * thrust) * (1.0 - smoothstep(0.32, 0.50, a)), 0)
		CardIds.ENEMY_PALADIN_THROW:
			return Vector2(sign_x * lerpf(-0.16, 0.10, smoothstep(0.09, 0.41, a)), 0) * (1.0 - smoothstep(0.52, 0.68, a))
		CardIds.ENEMY_GOD_WING:
			return Vector2.UP * 0.46 * smoothstep(0.268, m.length, a)
		CathedralBattle.WING_LANDED:
			return Vector2.UP * 0.47 * pow(1.0 - smoothstep(0.0, 0.21, a), 2.0)
		CardIds.ENEMY_GOD_FALL:
			return Vector2.UP * 0.23 * sin(PI * clampf(a / maxf(0.01, m.contact), 0.0, 1.0))
		CathedralBattle.AWAKENED:
			return Vector2.UP * sin(PI * smoothstep(1.05, 1.57, a)) * 0.085
	return Vector2.ZERO


## 只移动画面上的重心。过肩摔的终点来自实际强制位移，撞墙时折返原地。
static func airborne(view: BattleMapView, m: CathedralMotion, extent: float, landing: Vector2) -> Transform2D:
	var p := clampf(m.age / m.contact, 0.0, 1.0)
	var start := view.map_to_screen(m.aim)
	var shoulder := view.map_to_screen(m.origin)
	var direction := 1.0 if start.x <= shoulder.x else -1.0
	var lift := smoothstep(0.08, 0.57, p)
	var fall := smoothstep(0.55, 1.0, p)
	var h := BattleFigureDraw.side(view, m.caster, BattleFigureArt.for_unit(m.caster))
	var pivot := shoulder.lerp(start, 0.24) - Vector2(0, h * 0.72)
	var angle := direction * (lift * 1.54 - fall * 1.54)
	if m.action == CathedralBattle.WING_SLAM:
		pivot = start.lerp(shoulder, 0.26) - Vector2(0, h * 0.52)
		angle *= 0.53
	var chest := Vector2.UP * extent * 0.39
	var center := (start + chest).lerp(pivot + chest * 0.5, lift)
	center = center.lerp(landing + chest, fall)
	center.y -= h * 0.16 * sin(fall * PI)
	return Transform2D(angle, center - chest.rotated(angle))
