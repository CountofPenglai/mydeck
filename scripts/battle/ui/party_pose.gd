extends RefCounted
class_name PartyPose

## 每人两行。等待用角色自带的立姿，轮到行动才换预备姿势。
## 只读已有脚步、命中和出手时钟，不延长结算。
const Art = preload("res://scripts/battle/ui/battle_figure_art.gd")
const Motion = preload("res://scripts/battle/ui/battle_figure_motion.gd")
const ATLAS := preload("res://assets/art/battle_units/party/party_poses.webp")
const SIZE := Vector2(320, 216)
const FOOT := Vector2(160, 198)
enum Pose { READY, COVER, STEP, STRIDE, HURT, RESTORE, WIND, STRIKE, RECOVER, ALT_WIND, ALT_STRIKE, ALT_RECOVER }

static var _silhouettes: Dictionary[int, BitMap] = {}


static func region(index: int) -> Rect2:
	return Rect2(Vector2(index % 6, floori(index / 6.0)) * SIZE, SIZE)


static func frame(art: Art.Profile, track: Motion.Track, ready: bool) -> int:
	var base: int = Art.PARTY_FIRST[art.alternative]
	if track != null:
		match track.action:
			Motion.Action.ATTACK:
				var wind := Pose.ALT_WIND if track.alternate else Pose.WIND
				var t := track.progress()
				if t < Motion.WINDUP:
					return base + wind
				return base + wind + (1 if t < 0.69 else 2)
			Motion.Action.GUARD:
				return base + Pose.COVER
			Motion.Action.BLESS:
				return base + Pose.RESTORE
		if not track.healing and track.hit_age >= 0.0 and track.hit_age < Motion.IMPACT_TIME:
			return base + Pose.HURT
		if track.walking() and not track.forced:
			return base + (Pose.STRIDE if absf(sin(PI * track.stride())) > 0.68 else Pose.STEP)
	return base + Pose.READY if ready else -1


## 从松弦与送风这两格量到弓把和掌心，镜像时只翻水平距离。
static func release(style: Art.Style, facing: float) -> Vector2:
	var grip := Vector2(69, -98) if style == Art.Style.BOW else Vector2(88, -106)
	return Vector2(grip.x * facing, grip.y) / Art.UNIT


## 选取跟随两种稳定站姿。瞬间伸出的刀剑和受击偏移不抢相邻目标。
static func contains(art: Art.Profile, local: Vector2) -> bool:
	var point := FOOT + local * Art.UNIT
	if not Rect2(Vector2.ZERO, SIZE).has_point(point):
		return false
	if _silhouettes.is_empty():
		var image := ATLAS.get_image()
		for index in Art.PARTY_FIRST.values():
			var mask := BitMap.new()
			mask.create_from_image_alpha(image.get_region(Rect2i(region(index + Pose.READY))), 0.32)
			_silhouettes[index] = mask
	return _silhouettes[Art.PARTY_FIRST[art.alternative]].get_bitv(Vector2i(point))
