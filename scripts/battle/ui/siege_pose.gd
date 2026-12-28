extends RefCounted
class_name SiegePose

## 每人一行，脚点和选择范围与独立立姿一致。投弹手的两步是侧身后撤和回头疾跑。
const Art = preload("res://scripts/battle/ui/battle_figure_art.gd")
const Motion = preload("res://scripts/battle/ui/battle_figure_motion.gd")
const ATLAS := preload("res://assets/art/battle_units/siege_poses.webp")
const SIZE := Vector2(336, 216)
const FOOT := Vector2(168, 194)
const ROW := {Art.Style.SERGEANT: 0, Art.Style.HAMMER: 1, Art.Style.SENTINEL: 2, Art.Style.BOMBER: 3}
enum Pose {
	COMMAND, MARCH, COIL, SWEEP, HOOK, HAUL, THRUST, STAMP,
	READY, TRUDGE, LIFT, SLAM, CROUCH, DRIVE, RAM, BRAKE,
	WATCH, ADVANCE, FOLD, BASH, RAISE, CUT, COVER, LEAP,
	AIM, STEP_BACK, WIND, THROW, LOAD, DROP, DUCK, RUN,
}


static func region(frame: int) -> Rect2:
	return Rect2(Vector2(frame % 8, floori(frame / 8.0)) * SIZE, SIZE)


static func frame(u: BattleUnitState, style: Art.Style, track: Motion.Track, m: EnemyActionMotion) -> int:
	if m != null:
		return _action(m)
	var base := int(ROW[style]) * 8
	if track != null:
		if track.action == Motion.Action.ATTACK:
			var first := Pose.RAISE if style == Art.Style.SENTINEL else base + 2
			return first if track.progress() < Motion.WINDUP else first + 1
		if track.walking() and not track.forced:
			var stride := absf(sin(track.stride() * PI))
			if style == Art.Style.BOMBER:
				return Pose.RUN if stride > 0.54 else Pose.STEP_BACK
			return base + int(stride > 0.34)
		if style == Art.Style.SENTINEL and track.action == Motion.Action.GUARD:
			return Pose.COVER
	if style == Art.Style.SENTINEL and u.has_status("siege_counter"):
		return Pose.COVER
	return base


static func _action(m: EnemyActionMotion) -> int:
	var wind := m.age < m.contact - 0.038
	match m.action:
		CardIds.ENEMY_SIEGE_BREACH:
			return Pose.COIL if wind else Pose.SWEEP
		CardIds.ENEMY_SIEGE_HAND:
			return Pose.HOOK if m.age < m.contact else Pose.HAUL
		CardIds.ENEMY_SIEGE_THROAT:
			return Pose.HAUL if wind else Pose.THRUST
		CardIds.ENEMY_SIEGE_EARTH:
			return Pose.STAMP if wind else Pose.COMMAND
		CardIds.ENEMY_SIEGE_SLAM:
			return Pose.LIFT if wind else Pose.SLAM
		CardIds.ENEMY_SIEGE_ROLL, CardIds.ENEMY_SIEGE_SHOULDER:
			if m.age < EnemyActionMotion.WIND:
				return Pose.CROUCH
			if m.landed and m.age >= m.contact:
				return Pose.BRAKE
			if m.action == CardIds.ENEMY_SIEGE_ROLL and m.landed and m.age > m.contact - 0.14:
				return Pose.RAM
			return Pose.DRIVE
		CardIds.ENEMY_SIEGE_LEFT, CardIds.ENEMY_SIEGE_SHIELD:
			return Pose.FOLD if wind else Pose.BASH
		CardIds.ENEMY_SIEGE_RIGHT, CardIds.ENEMY_SIEGE_BLADE:
			return Pose.RAISE if wind else Pose.CUT
		CardIds.ENEMY_SIEGE_DEFENSE:
			return Pose.FOLD if wind else Pose.COVER
		CardIds.ENEMY_SIEGE_CHASE:
			if m.age < EnemyActionMotion.WIND:
				return Pose.FOLD
			if not m.landed or m.age < m.contact:
				return Pose.LEAP
			if m.follow:
				return Pose.RAISE if m.age < m.contact + 0.092 else Pose.CUT
			return Pose.CUT
		CardIds.ENEMY_SIEGE_ESCAPE:
			return Pose.DROP if m.age < m.contact else Pose.DUCK
		_:
			if m.age < EnemyActionMotion.RELEASE:
				return Pose.WIND
			return Pose.THROW if m.age < m.contact else Pose.LOAD


static func offset(m: EnemyActionMotion) -> Vector2:
	var forward := Vector2.RIGHT if m.right else Vector2.LEFT
	var t := m.age / m.length
	if m.action in EnemyActionMotion.CHARGES:
		if m.action == CardIds.ENEMY_SIEGE_CHASE:
			var p := clampf((m.age - EnemyActionMotion.WIND) / maxf(0.01, m.contact - EnemyActionMotion.WIND), 0, 1)
			return Vector2.UP * sin(PI * p) * 0.17 + forward * sin(PI * t) * 0.095
		return forward * (0.12 * sin(PI * t)) + Vector2.UP * absf(sin(m.age * 27.0)) * 0.033
	if m.action == CardIds.ENEMY_SIEGE_HAND:
		return forward * (sin(PI * t) * (0.12 - 0.22 * smoothstep(0.31, 0.57, t)))
	if m.action in [CardIds.ENEMY_SIEGE_EARTH, CardIds.ENEMY_SIEGE_SLAM]:
		return Vector2.UP * 0.053 * sin(PI * clampf(m.age / m.contact, 0, 1))
	if m.action in EnemyActionMotion.THROWS or m.action in [CardIds.ENEMY_SIEGE_DEFENSE, CardIds.ENEMY_SIEGE_ESCAPE]:
		return Vector2.ZERO
	var lunge := smoothstep(m.contact - 0.068, m.contact + 0.02, m.age)
	return forward * (-0.064 + 0.205 * lunge) * sin(PI * t)
