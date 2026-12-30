extends RefCounted
class_name BattleFigureDraw

## 地面和选取始终锚定六角格。人物姿势、武器和受击偏移只影响这一层画面。
const Art = preload("res://scripts/battle/ui/battle_figure_art.gd")
const Motion = preload("res://scripts/battle/ui/battle_figure_motion.gd")
const INK := Color("171619")
const GOLD := Color("ffdc83")
const FRIEND := Color("70dfdb")
const FOE := Color("ff8059")
const HEAL := Color("95f4c4")

static func side(view: BattleMapView, unit: BattleUnitState, art: Art.Profile) -> float:
	var pitch := view.controller.map_data.hex_size * BattleHexGrid.SQRT_THREE * view.view_zoom
	return maxf(pitch, minf(42.0, pitch * 1.16)) * 0.98 * art.scale * view._size_multiplier(unit)


## 稳定静姿范围用于血条、意图和点击。挥到邻格的武器不抢目标，受击也不挤动标签。
static func bounds(view: BattleMapView, unit: BattleUnitState) -> Rect2:
	var center := view.map_to_screen(unit.position)
	var art := Art.for_unit(unit)
	if art == null:
		var radius := view._display_token_radius(unit) * view.view_zoom
		return Rect2(center - Vector2.ONE * radius, Vector2.ONE * 2.0 * radius)
	var extent := side(view, unit, art)
	return Rect2(center - Vector2(0.46, art.foot.y) * extent, Vector2(0.92, art.foot.y + 0.12) * extent)


## 格心是脚点。准星、弹道和打击落在身体上，物件和圆形头像仍用其原中心。
static func chest(view: BattleMapView, unit: BattleUnitState, ground: Vector2) -> Vector2:
	var art := Art.for_unit(unit) if unit != null else null
	return ground if art == null else ground - Vector2.DOWN * side(view, unit, art) * 0.39


static func ready_stance(view: BattleMapView, unit: BattleUnitState, art: Art.Profile) -> bool:
	return art.hero and unit == view.controller.current_unit and view.controller.phase == BattleController.Phase.BATTLE and FolioMotion.speed != 2


static func contains(view: BattleMapView, unit: BattleUnitState, point: Vector2) -> bool:
	var art := Art.for_unit(unit)
	if art == null:
		return false
	var local := (point - view.map_to_screen(unit.position)) / side(view, unit, art)
	if _flipped(view, unit, art):
		local.x = -local.x
	if ready_stance(view, unit, art):
		return PartyPose.contains(art, local)
	var uv := local + art.foot
	if not Rect2(0, 0, 1, 1).has_point(uv):
		return false
	return art.opaque(unit.get_battle_texture(), uv)


static func _flipped(view: BattleMapView, unit: BattleUnitState, art: Art.Profile) -> bool:
	var right := view.effect_player.figures.facing_right(unit) if view.effect_player != null else unit.faction == BattleUnitState.Faction.PLAYER
	return right != art.hero


static func draw_all(view: BattleMapView) -> void:
	view.curse_smoke.begin_frame(view.observing)
	var motion := view.effect_player.figures if view.effect_player != null else null
	var ordered := []
	for object in view.controller.battle_objects:
		if object != null and object.is_active() and BattleSummonArt.for_object(object) != null:
			ordered.append(object)
	for unit in view.controller.units:
		if unit.is_deployed and unit.is_alive():
			ordered.append(unit)
	# 阵亡目标已经退出占格和选取，只保留最后这次受击的短暂残影。
	if motion != null:
		for unit in motion.tracks:
			if motion.tracks[unit].dying and not unit.is_alive():
				ordered.append(unit)
		# 遗兵出手后规则上立即沉睡，保留飞行中的残像到这次动作收尾。
		for unit in view.effect_player.actions:
			if not unit.is_alive() and unit.combat_tags.has("spectral_relic") and not ordered.has(unit):
				ordered.append(unit)
	ordered.sort_custom(func(a, b): return a.cell.y < b.cell.y)
	var ritual := view.effect_player.cathedral if view.effect_player != null else null
	if ritual != null and ritual.target != null and ritual.lifting(ritual.target) and ordered.has(ritual.target):
		ordered.erase(ritual.target)
		ordered.append(ritual.target)
	for actor in ordered:
		if actor is BattleObjectState:
			_draw_summon(view, actor)
			continue
		var unit := actor as BattleUnitState
		if ritual != null and ritual.action == CathedralBattle.AWAKENED and ritual.target == unit:
			continue # 旧持徽者已离开棋盘，最后行礼由转阶段演出绘制。
		var art := Art.for_unit(unit)
		var team := FOE if unit.faction == BattleUnitState.Faction.ENEMY else FRIEND
		var current := unit == view.controller.current_unit
		var focused: bool = unit == view.inspected_enemy or unit == view._hover_target
		if unit.is_alive() and unit.enemy_state != null and EnemyCurseRules.ready(unit, "judgment"):
			var top := bounds(view, unit)
			_judgment(view, top.position + Vector2(top.size.x * 0.84, 3), clampf(top.size.y * 0.18, 9, 15))
		if art == null:
			var radius := view._display_token_radius(unit) * view.view_zoom
			var center := view.map_to_screen(unit.position)
			view.curse_smoke.follow(unit, center + Vector2.DOWN * radius, radius * 2.4)
			UnitPortraitToken.draw_token(view, unit, center, radius, team, current, focused)
			continue
		var track: Motion.Track = motion.tracks.get(unit) if motion != null else null
		var extent := side(view, unit, art)
		var position := unit.position
		if track != null:
			position = track.impact_position if track.dying else track.location(position)
		var foot := view.map_to_screen(position)
		var rising := ritual != null and ritual.active(unit) and ritual.action == CathedralBattle.AWAKENED and ritual.age < CathedralMotion.RISE
		if unit.is_alive() and not rising and not (ritual != null and ritual.lifting(unit)):
			_base(view, foot, extent, team, current, focused)
			if not position.is_equal_approx(unit.position) and track.delay <= 0.0:
				var landing := view.map_to_screen(unit.position)
				if track.pressing:
					CathedralDraw.drag(view, foot, extent, _flipped(view, unit, art), track.stride())
				elif not view.effect_player.actions.has(unit):
					_draw_stride(view, track, foot, extent, team)
				if not view.observing:
					var meter := Rect2((foot + Vector2(-14, extent * 0.19)).round(), Vector2(28, 3))
					view.draw_rect(meter.grow(1), INK)
					meter.size.x *= float(unit.get_current_health()) / maxi(1, unit.get_max_health())
					view.draw_rect(meter, team)
				_arc(view, landing, extent * 0.31, Color(team, 0.82), 1.7)
		_body(view, unit, art, track, foot, extent)


static func _draw_summon(view: BattleMapView, object: BattleObjectState) -> void:
	var art := BattleSummonArt.for_object(object)
	var map := view.controller.map_data
	var foot := view.map_to_screen(map.cell_to_map(object.cell))
	var box := art.rect(foot, map.hex_size * BattleHexGrid.SQRT_THREE * view.view_zoom)
	_base(view, foot, box.size.x * 0.86, FOE, false, view._hover_target == object)
	paint(view, art.texture, Rect2(box.position - foot.round(), box.size),
		Rect2(Vector2.ZERO, art.texture.get_size()), foot, box.size.x, 1.0, Color(1.1, 1.08, 1.04))


## 裁决的剑只读首击是否仍可用。偏到头顶外侧，给正中的意图图标留位。
static func _judgment(view: BattleMapView, point: Vector2, radius: float) -> void:
	view.draw_circle(point, radius * 0.94, Color("211323d9"))
	view.draw_arc(point, radius * 0.86, 0, TAU, 24, GOLD, 1.2, true)
	view.draw_line(point - Vector2.DOWN * radius * 0.73, point, GOLD, 2.3, true)
	view.draw_line(point + Vector2(-0.42, -0.28) * radius, point + Vector2(0.42, -0.28) * radius, GOLD, 2.1, true)
	view.draw_colored_polygon(PackedVector2Array([point + Vector2(-0.15, -0.15) * radius,
		point + Vector2(0.15, -0.15) * radius, point + Vector2(0, 0.77) * radius]), Color("fff9da"))


## 凭依借用队员已有的挥击姿势。只画影子，不让队员行动，也不创建第二次打击。
static func draw_shadow(view: BattleMapView, event: BattleEffectEvent, t: float) -> void:
	var partner := event.shadow_ref.get_ref() as BattleUnitState
	if partner == null:
		return
	var art := Art.for_unit(partner)
	var origin := view.map_to_screen(event.shadow_position)
	var target := view.map_to_screen(event.target_position)
	if FolioMotion.speed == 2:
		t = 0.47
	var amount := sin(PI * t)
	var foot := origin.lerp(target, 0.49 * amount) - Vector2(0, 9 * amount)
	var direction := 1.0 if target.x >= origin.x else -1.0
	var opacity := 0.9 * (1.0 - smoothstep(0.58, 1.0, t))
	if art != null and art.hero:
		var scale := side(view, partner, art) / Art.UNIT
		var wind := PartyPose.Pose.WIND if art.style == Art.Style.MELEE else PartyPose.Pose.ALT_WIND
		var frame := int(Art.PARTY_FIRST[art.alternative]) + wind + (0 if t < 0.18 else (1 if t < 0.69 else 2))
		var dst := Rect2(-PartyPose.FOOT * scale, PartyPose.SIZE * scale)
		view.draw_set_transform(foot, 0, Vector2(direction, 1))
		view.draw_texture_rect_region(PartyPose.ATLAS, Rect2(dst.position - Vector2(1, 1), dst.size), PartyPose.region(frame), Color(1.5, 0.55, 2, opacity))
		view.draw_texture_rect_region(PartyPose.ATLAS, dst, PartyPose.region(frame), Color(0.065, 0.018, 0.1, opacity))
		view.draw_set_transform(Vector2.ZERO)
	var axis := (target - origin).angle()
	var sweep := axis + (t - 0.5) * 2.2
	view.draw_arc(foot - Vector2(0, 12), maxf(15, origin.distance_to(target) * 0.53), sweep - 0.73, sweep + 0.58, 14, Color(0.76, 0.44, 0.98, opacity), 2.5, true)


static func _draw_stride(view: BattleMapView, track: Motion.Track, foot: Vector2, extent: float, team: Color) -> void:
	if track.forced:
		return
	# 短尾迹只经过已经迈出的脚步，拐角处沿实际路径收束。
	var step := track.segment()
	var index := floori(step)
	var tail := maxf(0, step - 0.68)
	var start := floori(tail)
	var line := PackedVector2Array([view.map_to_screen(track.path[start].lerp(track.path[start + 1], tail - start))])
	if start < index:
		line.append(view.map_to_screen(track.path[index]))
	line.append(foot)
	var strength := sin(PI * track.travel_age / track.travel_time)
	if strength < 0.05:
		return
	view.draw_polyline(line, Color(INK, strength * 0.54), 5, true)
	view.draw_polyline(line, Color(team, strength * 0.94), 2, true)
	var origin := line[0]
	view.draw_arc(origin, extent * 0.11, 0.14, PI - 0.14, 10, Color(GOLD, strength * 0.84), 1.4, true)


static func _arc(view: BattleMapView, origin: Vector2, radius: float, color: Color, width: float) -> void:
	var arc := PackedVector2Array()
	for i in 19:
		var direction := Vector2.from_angle(PI * (0.035 + 0.93 * i / 18.0))
		arc.append(origin + direction * Vector2(radius, radius * 0.30))
	view.draw_polyline(arc, color, width, true)


static func _base(view: BattleMapView, foot: Vector2, extent: float, team: Color, current: bool, focused: bool) -> void:
	var radius := extent * 0.344
	var weight := clampf(extent * 0.038, 1.7, 3.4)
	view.draw_set_transform(foot, 0, Vector2(1, 0.275))
	view.draw_circle(Vector2.ZERO, radius * 1.06, Color("150f196c"), true, -1, true)
	view.draw_circle(Vector2.ZERO, radius * 0.76, Color("100c124b"), true, -1, true)
	view.draw_set_transform(Vector2.ZERO)
	_arc(view, foot, radius, INK, weight + 2.6)
	_arc(view, foot, radius, team, weight)
	if current or focused:
		var light := GOLD if current else Color("fff8db")
		_arc(view, foot, radius * 1.22, INK, weight + 2.4)
		_arc(view, foot, radius * 1.22, light, weight)
		if current:
			var p := foot + Vector2.DOWN * radius * 0.37
			var diamond := PackedVector2Array([p + Vector2(-6,0),p + Vector2(0,-4),p + Vector2(6,0),p + Vector2(0,4)])
			view.draw_colored_polygon(diamond, GOLD)
			view.draw_polyline(diamond + PackedVector2Array([diamond[0]]), INK, 1.2, true)


static func frame_for(art: Art.Profile, track: Motion.Track, ready: bool) -> int:
	if art.hero:
		return PartyPose.frame(art, track, ready)
	if track == null or art.first < 0:
		return -1
	match track.action:
		Motion.Action.ATTACK:
			var first := Art.PIKE_FIRST if track.alternate else art.first
			return first + (0 if track.progress() < Motion.WINDUP else 1)
		Motion.Action.GUARD, Motion.Action.BLESS:
			if art.style == Art.Style.SHIELD:
				return art.first
			if art.style in [Art.Style.STAFF, Art.Style.STANDARD]:
				return art.first + (1 if track.action == Motion.Action.BLESS or art.style == Art.Style.STANDARD else 0)
	if track.walking() and not track.forced and sin(track.stride() * PI) > -0.65:
		if art.style == Art.Style.RIDER:
			return art.first + 1
	return -1


static func _body(view: BattleMapView, unit: BattleUnitState, art: Art.Profile, track: Motion.Track, foot: Vector2, extent: float) -> void:
	var ritual := view.effect_player.cathedral if view.effect_player != null else null
	var special := art.style in [Art.Style.PALADIN, Art.Style.REMAINS]
	var squad := SiegePose.ROW.has(art.style)
	var move: EnemyActionMotion = view.effect_player.actions.get(unit) if view.effect_player != null else null
	var acting := special and ritual != null and ritual.active(unit)
	var flip := ritual.right if acting else _flipped(view, unit, art)
	if move != null:
		acting = true
		flip = move.right
	elif art.style == Art.Style.BOMBER and track != null and track.walking() and not track.forced:
		flip = not flip
	var sign_x := -1.0 if flip else 1.0
	var tint := Color(1.10, 1.08, 1.04)
	var offset := Vector2.ZERO
	var frame := frame_for(art, track, ready_stance(view, unit, art))
	if squad:
		frame = SiegePose.frame(unit, art.style, track, move)
		if move != null:
			offset = SiegePose.offset(move)
	elif art.style == Art.Style.RIDER and move != null:
		match move.action:
			CardIds.ENEMY_SPECTRAL_CHARGE, CardIds.ENEMY_SPECTRAL_VOLLEY:
				frame = art.first + int(move.age >= EnemyActionMotion.WIND)
			CardIds.ENEMY_SPECTRAL_DANCE:
				frame = art.first + 1
				var t := smoothstep(0, move.length * 0.76, move.age)
				foot = view.map_to_screen(move.aim).lerp(foot, t)
				tint = Color.WHITE.lerp(Color("7afedc"), sin(t * PI))
				tint.a = 1.0 - 0.48 * sin(t * PI)
			_:
				frame = art.first
				offset.y = -sin(PI * move.age / move.length) * 0.046
	elif special:
		frame = CathedralPose.frame(unit, art.style == Art.Style.REMAINS, track, ritual)
		if acting:
			if ritual.action == CathedralBattle.AWAKENED and frame == CathedralPose.Pose.ASLEEP:
				return # 合拢的圣骸仍随祭台绘制。
			offset = CathedralPose.offset(ritual, flip)
			if ritual.action == CathedralBattle.AWAKENED:
				tint = Color("544952").lerp(Color.WHITE, smoothstep(0.61, 1.24, ritual.age))
	if track != null:
		if not acting and track.walking() and not track.forced and track.path[-1].is_equal_approx(unit.position):
			offset.y -= absf(sin(PI * track.stride())) * (0.042 if special else 0.082)
		if not acting and track.action == Motion.Action.ATTACK:
			var t := track.progress()
			var axis := view.map_to_screen(unit.position).direction_to(view.map_to_screen(track.aim))
			var reach := 0.17
			if track.alternate:
				reach = 0.18
			elif art.style == Art.Style.BOW:
				reach = -0.055
			elif art.style in [Art.Style.STAFF, Art.Style.STANDARD]:
				reach = 0.055
			if t < Motion.WINDUP:
				offset -= axis * sin(t / Motion.WINDUP * PI * 0.5) * 0.062
			else:
				var hit := (t - Motion.WINDUP) / (1.0 - Motion.WINDUP)
				offset += axis * reach * (1.0 - smoothstep(0.15, 1.0, hit))
				if track.missile and hit <= Motion.FLIGHT:
					var end := chest(view, track.aim_unit, view.map_to_screen(track.aim))
					var start := foot - Vector2.DOWN * extent * 0.52
					if art.hero:
						start = foot + (offset + PartyPose.release(art.style, sign_x)) * extent
					_missile(view, start, end, hit, extent, art)
		elif not acting and track.action == Motion.Action.GUARD:
			offset.y += sin(PI * track.progress()) * 0.028
		if track.hit_age >= 0.0 and track.hit_age < Motion.IMPACT_TIME:
			var t := track.hit_age / Motion.IMPACT_TIME
			if track.healing:
				_restore(view, foot, extent, t)
				tint = Color.WHITE.lerp(HEAL, sin(t * PI) * 0.35)
			else:
				var recoil := sin(PI * pow(t, 0.69))
				offset += track.force * recoil * 0.138
				offset.y -= recoil * 0.04
				tint = Color.WHITE.lerp(Color(1.56, 1.21, 0.95), recoil)
				if not unit.is_alive():
					tint.a = 1.0 - smoothstep(0.28, 1.0, t)
					offset.y += t * 0.12
		elif not unit.is_alive() and track.hit_age >= Motion.IMPACT_TIME and move == null:
			return
	var texture := unit.get_battle_texture()
	var src := Rect2(Vector2.ZERO, texture.get_size())
	var dst := Rect2(-art.foot * extent, Vector2.ONE * extent)
	if special:
		texture = CathedralPose.ATLAS
		dst = Rect2(-CathedralPose.FOOT, CathedralPose.SIZE)
		dst.position *= extent / CathedralPose.HEIGHT
		dst.size *= extent / CathedralPose.HEIGHT
		src = CathedralPose.region(frame)
	elif squad:
		var factor := extent / Art.UNIT
		texture = SiegePose.ATLAS
		dst = Rect2(-SiegePose.FOOT * factor, SiegePose.SIZE * factor)
		src = SiegePose.region(frame)
	elif art.hero and frame >= 0:
		var factor := extent / Art.UNIT
		texture = PartyPose.ATLAS
		dst = Rect2(-PartyPose.FOOT * factor, PartyPose.SIZE * factor)
		src = PartyPose.region(frame)
	elif frame >= 0:
		var factor := extent / Art.UNIT
		texture = Art.POSES
		dst = Rect2(-Art.ANCHOR * factor, Art.SIZE * factor)
		src = Art.region(frame)
	var angle := 0.0
	if art.style == Art.Style.RELIC and move != null:
		EnemyActionDraw.relic(view, move, foot + offset * extent, extent, tint)
		return
	if ritual != null and ritual.lifting(unit):
		var pose := CathedralPose.airborne(view, ritual, extent, view.map_to_screen(unit.position))
		foot = pose.origin
		angle = pose.get_rotation()
	var origin := foot + offset * extent
	view.curse_smoke.follow(unit, origin, extent, sign_x, tint.a)
	paint(view, texture, dst, src, origin, extent, sign_x, tint, angle)


static func paint(view: BattleMapView, texture: Texture2D, dst: Rect2, src: Rect2, origin: Vector2, extent: float, sign_x: float, tint: Color, angle := 0.0) -> void:
	view.draw_set_transform(origin.round(), angle, Vector2(sign_x, 1))
	# 缩小时用同一张透明剪影的明暗边分开人物与地面。所有姿势共用画稿和材质。
	var rim := clampf(1.35 - extent * 0.006, 0.32, 1.0)
	view.draw_texture_rect_region(texture, Rect2(dst.position + Vector2(0.7, 0.9), dst.size), src, Color(0.08, 0.05, 0.04, tint.a * 0.86))
	view.draw_texture_rect_region(texture, Rect2(dst.position - Vector2(0.8, 1.0), dst.size), src, Color(6, 5, 3.6, tint.a * rim))
	view.draw_texture_rect_region(texture, dst, src, tint)
	view.draw_set_transform(Vector2.ZERO)


static func _missile(view: BattleMapView, start: Vector2, target: Vector2, t: float, extent: float, art: Art.Profile) -> void:
	if start.distance_to(target) < extent * (0.27 if art.hero else 0.60):
		return
	var axis := start.direction_to(target)
	var launch := start if art.hero else start + axis * extent * 0.33
	var pos := launch.lerp(target, t / Motion.FLIGHT)
	var tail := pos.move_toward(start, extent * 0.32)
	var magic := art.style == Art.Style.STAFF
	var color := Color("aff1ca") if magic else Color("ffe7a2")
	view.draw_line(tail, pos, Color(INK, 0.7), 3.8, true)
	view.draw_line(tail, pos, color, 1.9, true)
	if magic:
		view.draw_circle(pos, 3.6, color, true, -1, true)
	else:
		var wing := axis.orthogonal() * 2.5
		var back := pos - axis * 6.0
		view.draw_colored_polygon(PackedVector2Array([pos,back + wing,back - wing]), color)


static func _restore(view: BattleMapView, foot: Vector2, extent: float, t: float) -> void:
	for i in 3:
		var p := foot + Vector2((i - 1) * 0.32, -t * 0.78 - (i % 2) * 0.26) * extent
		var glow := Color(HEAL, sin(t * PI))
		view.draw_line(p - Vector2(0,5), p + Vector2(0,5), glow, 2.0, true)
		view.draw_line(p - Vector2(3,0), p + Vector2(3,0), glow, 1.8, true)
