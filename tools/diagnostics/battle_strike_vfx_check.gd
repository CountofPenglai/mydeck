extends "res://tools/diagnostics/battle_effect_integration_check.gd"

# 本轮专项：真实伤害管线、武器／卡牌映射、逐段轨迹及真实渲染。
class RedirectFixture extends BattleController:
	var redirect_target: BattleUnitState
	func _find_curse_damage_redirect(_target: BattleUnitState, _source: BattleUnitState, _metadata: Dictionary) -> Dictionary:
		return {} if redirect_target == null else {"target": redirect_target, "reduction": 2}

class DamageMetadataProbe extends StatusEffect:
	var received_strike_flag := false
	func _init() -> void:
		status_id = "vfx_damage_probe"
		stacks = 1
	func modify_incoming_damage(_unit: BattleUnitState, context: DamageContext) -> void:
		received_strike_flag = received_strike_flag or bool(context.metadata.get("strike", false))

class Gallery extends Control:
	var progress := 0.3
	var show_progress := false
	var directions: Array[Vector2] = []
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("19252b"))
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(36, 45), "MYDECK / STRIKE STUDY", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("eee6cf"))
		draw_string(font, Vector2(36, 76), "Progressive traces / actual damage / procedural geometry", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("9cacae"))
		var amounts := [0, 3, 8, 15, 24]
		var stages := [0.06, 0.15, 0.28, 0.46, 0.75]
		for row in 3:
			draw_string(font, Vector2(36, 143 + row * 190), ["SLASH", "IMPACT", "THRUST"][row], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("eee6cf"))
			for column in 5:
				var center := Vector2(180 + column * 230, 200 + row * 190)
				var amount: int = 15 if show_progress else amounts[column]
				var p: float = stages[column] if show_progress else progress
				var style := BattleStrikeFeedback.style_for_damage(amount)
				draw_circle(center, 25, Color("293b43"))
				draw_arc(center, 25, 0, TAU, 24, Color("567079"), 1, true)
				var direction := Vector2.RIGHT if show_progress or directions.is_empty() else directions[row * 5 + column]
				if row == BattleStrikeFeedback.Motion.THRUST:
					draw_line(center - direction * 78, center + direction * 58, Color("46595e"), 1, true)
				BattleStrikeDraw.draw(self, row, center, direction, 34 * style.scale, p, style.color, pow(1.0 - p, 0.7))
				var caption := "t = %.2f" % p if show_progress else "%d damage" % amount
				draw_string(font, center + Vector2(-42, 67), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("c1cbc9"))


func _ready() -> void:
	_test_tiers_and_paths()
	_test_damage_pipeline()
	_test_weapon_and_card_mapping()
	_test_shots_and_cancellation()
	await _test_pool()
	await _test_damage_numbers()
	await _test_directions()
	if OS.get_cmdline_user_args().has("--capture-strike-vfx") and DisplayServer.get_name() != "headless":
		await _render_gallery()
		await _render_battle()
	for failure in failures:
		push_error("BATTLE_STRIKE_VFX: " + failure)
	print("BATTLE_STRIKE_VFX: %d checks, %d failures" % [checks, failures.size()])
	get_tree().quit(0 if failures.is_empty() else 1)


func _test_tiers_and_paths() -> void:
	var expected := {-2: 0, 0: 0, 1: 1, 5: 1, 6: 2, 11: 2, 12: 3, 19: 3, 20: 4, 999: 4}
	for amount in expected:
		_expect(BattleStrikeFeedback.style_for_damage(amount).tier == expected[amount], "damage threshold %d" % amount)
	var previous_scale := 0.0
	var previous_color := Color.TRANSPARENT
	for amount in [0, 3, 8, 15, 24]:
		var style := BattleStrikeFeedback.style_for_damage(amount)
		_expect(style.scale > previous_scale and style.color != previous_color, "damage tier changes size and color")
		previous_scale = style.scale
		previous_color = style.color
	for motion in 3:
		var early := BattleStrikeDraw.trace_points(motion, 0.08)
		var middle := BattleStrikeDraw.trace_points(motion, 0.2)
		var full := BattleStrikeDraw.trace_points(motion, 0.45)
		_expect(BattleStrikeDraw.trace_points(motion, 0.0).is_empty(), "no full-shape flash on first frame")
		_expect(early[-1].x < middle[-1].x and middle[-1].x < full[-1].x, "leading edge advances along source-to-target direction")
		_expect(early.size() < middle.size() and middle.size() <= full.size() and full.size() <= (49 if motion == 0 else 25), "bounded partial geometry instead of complete faded texture")
		_expect(BattleStrikeDraw.trace_points(motion, 1.0).is_empty(), "trail disappears at lifetime end")
	var arc := BattleStrikeDraw.trace_points(BattleStrikeFeedback.Motion.SLASH, 0.45)
	var max_turn := 0.0
	for index in range(1, arc.size() - 1):
		max_turn = maxf(max_turn, absf((arc[index] - arc[index - 1]).angle_to(arc[index + 1] - arc[index])))
	_expect(max_turn < deg_to_rad(6.0), "slash bends gradually without sharp corners at full reveal")


func _fixture() -> RedirectFixture:
	var c := RedirectFixture.new()
	c.setup(_scenario())
	_prepare(c)
	return c


func _test_damage_pipeline() -> void:
	var c := _fixture()
	var owner := c.player_units[0]
	var target := c.enemy_units[0]
	var events: Array[BattleEffectEvent] = []
	c.effect_presented.connect(func(event: BattleEffectEvent): events.append(event))
	var metadata := {"strike": true, "strike_motion": BattleStrikeFeedback.Motion.SLASH, "fixed_damage": true}
	var armor := ArmorStatus.new()
	armor.stacks = 8
	target.add_status(armor)
	events.clear()
	var actual := c.apply_damage(owner, target, 20, "vfx mitigation", metadata)
	_expect(actual == 12 and events[0].kind == BattleEffectEvent.Kind.STRIKE and events[0].amount == 12, "strike reads actual post-armor damage, not requested 20")
	_expect(events[1].kind == BattleEffectEvent.Kind.HIT and events[1].amount == 12, "hit and strike share actual damage")
	target.statuses.clear()
	armor = ArmorStatus.new()
	armor.stacks = 30
	target.add_status(armor)
	events.clear()
	c.apply_damage(owner, target, 20, "vfx blocked", metadata)
	_expect(events.size() == 2 and events[0].amount == 0 and events[1].kind == BattleEffectEvent.Kind.BLOCK, "absorbed strike is neutral and never shows a damaging hit")
	target.statuses.clear()
	events.clear()
	c.apply_damage(owner, target, 0, "vfx zero", metadata)
	_expect(events.size() == 1 and events[0].amount == 0, "zero strike has a neutral trace only")
	var redirected := c.player_units[1]
	c.redirect_target = redirected
	events.clear()
	var before := redirected.get_current_health()
	actual = c.apply_damage(owner, target, 8, "vfx redirect", metadata)
	_expect(actual == before - redirected.get_current_health() and actual == 6 and events[0].target_ref.get_ref() == redirected, "redirected feedback uses actual receiver and post-redirect damage")
	c.redirect_target = null
	target.set_current_health(3)
	events.clear()
	var position := target.position
	c.apply_damage(owner, target, 999, "vfx lethal", metadata)
	target.position += Vector2(100, 0)
	_expect(events[0].amount == 3 and events[0].live_position() == position, "lethal trace retains actual lost health and impact anchor")
	var count := events.size()
	c.perform_strike(owner, target)
	_expect(events.size() == count, "dead target produces no new strike")
	var object := BattleObjectState.create(9200, BattleObjectDefinition.Kind.WATER_CISTERN, target.cell)
	c.battle_objects.append(object)
	events.clear()
	before = object.current_health
	c.apply_object_damage(owner, object, 999, "vfx object", metadata)
	_expect(events[0].kind == BattleEffectEvent.Kind.STRIKE and events[0].amount == before and events[0].target_position == c.map_data.cell_to_map(object.cell), "object damage uses same actual-damage entry and destruction snapshot")


func _test_weapon_and_card_mapping() -> void:
	var c := _fixture()
	var owner := c.player_units[0]
	var target := c.enemy_units[0]
	var weapon := EquipmentData.new()
	weapon.base_damage = 3
	weapon.strike_motion = BattleStrikeFeedback.Motion.SLASH
	var secondary := EquipmentData.new()
	secondary.base_damage = 15
	secondary.strike_motion = BattleStrikeFeedback.Motion.THRUST
	weapon.paired_component = secondary
	owner.character_state.weapon_equipment = weapon
	var strikes: Array[BattleEffectEvent] = []
	c.effect_presented.connect(func(event: BattleEffectEvent):
		if event.kind == BattleEffectEvent.Kind.STRIKE:
			strikes.append(event)
	)
	var before := target.get_current_health()
	var actual := c.perform_strike(owner, target, null, "vfx dual", "weapon")
	_expect(strikes.size() == 2 and strikes[0].motion == 0 and strikes[1].motion == 2, "dual weapon segments retain their own motion")
	_expect(actual == before - target.get_current_health() and actual == strikes[0].amount + strikes[1].amount and strikes[0].amount < strikes[1].amount, "dual segments carry separate actual damage rather than attack sum")
	var card := CardData.new()
	card.effect = CardEffect.new()
	card.effect.strike_motion = BattleStrikeFeedback.Motion.IMPACT
	strikes.clear()
	c.perform_strike(owner, target, card, "vfx override", "weapon")
	_expect(strikes.size() == 2 and strikes[0].motion == 1 and strikes[1].motion == 1, "card override applies to both actual components")
	weapon.paired_component = null
	weapon.strike_motion = -1
	weapon.range_type = EquipmentData.WeaponRangeType.RANGED
	strikes.clear()
	c.perform_strike(owner, target, null, "vfx ranged", "weapon")
	_expect(strikes.size() == 1 and strikes[0].motion == 2, "ranged automatic motion is thrust")
	_expect(BattleStrikeFeedback.resolve_motion(null, null, 0) == 1, "unarmed automatic motion is impact")
	var spear := ChapterTwoEnemyCatalog.create_enemy(&"holy_spearman", 8, null, false)
	_expect(spear.enemy_data.weapon_equipment.strike_motion == 2, "authored enemy spear uses thrust")
	var anchor := ChapterOneEnemyCatalog.create_enemy(&"sunken_anchor", 8, null, false)
	_expect(anchor.enemy_data.weapon_equipment.strike_motion == 1, "authored enemy anchor uses impact")
	var thrust := EnemyHookThrustEffect.new()
	_expect(thrust.get_strike_motion() == 2, "hook thrust card has explicit override")
	var slam := load("res://resources/cards/battle_slam.tres") as CardData
	_expect(slam.effect.get_strike_motion() == 1, "heavy blow card has explicit override")
	var rng_state := c.rng.state
	for motion in 3:
		BattleStrikeDraw.trace_points(motion, 0.2)
		BattleStrikeFeedback.style_for_damage(20)
	_expect(c.rng.state == rng_state, "presentation queries preserve battle RNG")


func _test_pool() -> void:
	var c := _fixture()
	var map := BattleMapView.new()
	add_child(map)
	var player := BattleEffectPlayer.new()
	add_child(player)
	player.bind(c, map)
	player.set_process(false)
	var owner := c.player_units[0]
	var target := c.enemy_units[0]
	BattleEffectEvent.publish_damage(c, owner, target, 3, {"strike": true, "strike_motion": 0})
	BattleEffectEvent.publish_damage(c, owner, target, 20, {"strike": true, "strike_motion": 0})
	_expect(player._active.size() == 4, "different damage tiers cannot merge")
	BattleEffectEvent.publish_damage(c, owner, target, 20, {"strike": true, "strike_motion": 2})
	_expect(player._active.size() == 5, "different strike motions cannot merge; secondary hit may coalesce")
	var rng_state := c.rng.state
	for index in 100:
		BattleEffectEvent.publish(c, BattleEffectEvent.Kind.STRIKE, owner, target, index, index % 3)
	_expect(player._active.size() == 48 and player.peak_active == 48, "strike burst respects fixed pool capacity")
	c.resolution_runner.timing.paused = true
	player.advance(0.1)
	_expect(player._active[0].age == 0.0, "pause freezes procedural geometry")
	c.resolution_runner.timing.paused = false
	player.advance(1.0)
	_expect(player._active.is_empty() and player._pool.size() == 48 and c.rng.state == rng_state, "all strike slots return to pool without gameplay RNG")
	player.queue_free()
	map.queue_free()
	await get_tree().process_frame


func _test_damage_numbers() -> void:
	var c := _fixture()
	var map := BattleMapView.new()
	add_child(map)
	var player := BattleEffectPlayer.new()
	add_child(player)
	player.bind(c, map)
	player.set_process(false)
	var numbers := player.numbers
	var owner := c.player_units[0]
	var target := c.enemy_units[0]
	var timing := c.resolution_runner.timing
	var strike := {"strike": true, "fixed_damage": true}
	target.gain_armor(8)
	c.apply_damage(owner, target, 20, "numbers after armor", strike)
	_expect(numbers.active.size() == 1 and numbers.active[0].text == "12", "one number for actual HP loss, not strike plus hit")
	var first := numbers.active[0]
	_expect(first.age < 0 and is_equal_approx(first.age, -player._active.back().start), "number waits for attack contact")
	var initial := first.age
	timing.paused = true
	player.advance(0.5)
	_expect(first.age == initial, "pause must freeze any pending number")
	timing.paused = false
	player.advance(0.25)
	_expect(first.age > 0 and not c.is_resolving_actions(), "number remains readable without blocking the next action")
	var state := c.rng.state
	for amount in [3, 3, 12, 21, 999]:
		BattleEffectEvent.publish_damage(c, owner, target, amount, strike)
	_expect(numbers.active.size() == 6, "same-frame equal hits are individually visible even when their flashes merge")
	_expect(numbers.active[1].size < first.size and first.size < numbers.active[4].size and numbers.active[5].size <= 54, "damage increases type size within the display limit")
	BattleEffectEvent.publish_damage(c, owner, target, 0, strike, true)
	BattleEffectEvent.publish(c, BattleEffectEvent.Kind.HEAL, owner, target, 8)
	_expect(numbers.active.size() == 6, "no damage number for a block, shield or heal")
	player.advance(1.0)
	_expect(numbers.active.is_empty() and c.rng.state == state, "numbers fully retire without gameplay randomness")
	target.set_current_health(3)
	var here := target.position
	c.apply_damage(owner, target, 50, "numbers lethal", strike)
	target.position += Vector2(56, 0)
	_expect(numbers.active.size() == 1 and numbers.active[0].text == "3" and numbers.active[0].event.target_position == here, "lethal hit retains original position and lost HP")
	var obj := BattleObjectState.create(89, BattleObjectDefinition.Kind.WATER_CISTERN, target.cell)
	c.battle_objects.append(obj)
	var hp := obj.current_health
	c.apply_object_damage(owner, obj, 999, "numbers object", strike)
	_expect(numbers.active.size() == 2 and numbers.active.back().text == str(hp), "destructible object shows one actual damage number")
	for i in 80:
		BattleEffectEvent.publish_damage(c, null, owner, 1, {"environmental": true})
	_expect(numbers.active.size() == player.MAX_ACTIVE, "numbers stay bounded during a burst")
	player.clear()
	_expect(numbers.active.is_empty() and numbers._pool.size() == player.MAX_ACTIVE, "clear returns all number slots")
	player.queue_free()
	map.queue_free()
	await get_tree().process_frame


func _test_shots_and_cancellation() -> void:
	var c := _fixture()
	var owner := c.player_units[0]
	var target := c.enemy_units[0]
	var events: Array[BattleEffectEvent] = []
	c.effect_presented.connect(func(event: BattleEffectEvent): events.append(event))
	var probe := DamageMetadataProbe.new()
	target.add_status(probe)
	for kind in [ChapterTwoEnemyCardEffect.Kind.FORTRESS_VOLLEY, ChapterTwoEnemyCardEffect.Kind.AIMED_SHOT]:
		var card := CardData.new()
		var effect := ChapterTwoEnemyCardEffect.new()
		effect.kind = kind
		card.effect = effect
		events.clear()
		var before := target.get_current_health()
		effect.play({"controller": c, "user": owner, "card": card}, [target])
		var strikes := events.filter(func(event: BattleEffectEvent): return event.kind == BattleEffectEvent.Kind.STRIKE)
		_expect(strikes.size() == 1 and strikes[0].motion == 2 and strikes[0].amount == before - target.get_current_health(), "typed shot plays thrust with its actual damage")
		_expect(not probe.received_strike_flag, "typed shot retains non-weapon damage semantics")
	var ranger := c.player_units[1]
	owner.faction = BattleUnitState.Faction.ENEMY
	var weapon := EquipmentData.new()
	weapon.base_damage = 8
	weapon.paired_component = EquipmentData.new()
	weapon.paired_component.base_damage = 1
	owner.character_state.weapon_equipment = weapon
	var profile := owner.build_strike_profile_object("weapon")
	var modifier := -profile.offhand_base_damage - profile.offhand_damage_bonus
	ranger.enter_stealth()
	events.clear()
	c.push_action_frame(BattleActionFrame.create(func():
		c.perform_strike_with_modifier(owner, ranger, null, modifier, "cancelled dual feedback", "weapon")
	))
	_expect(not ranger.is_stealthed() and events.is_empty(), "cancelled positive mainhand suppresses zero-damage offhand trace")
	ranger.enter_stealth()
	events.clear()
	c.push_action_frame(BattleActionFrame.create(func():
		c.apply_damage(owner, ranger, 0, "zero only", {"strike": true})
	))
	_expect(ranger.is_stealthed() and events.size() == 1 and events[0].amount == 0, "zero-damage feedback query never consumes stealth")


func _test_directions() -> void:
	var c := _fixture()
	var map := BattleMapView.new()
	add_child(map)
	var player := BattleEffectPlayer.new()
	add_child(player)
	player.bind(c, map)
	player.set_process(false)
	player._visual_rng.seed = 4201
	var owner := c.player_units[0]
	var target := c.enemy_units[0]
	var gameplay_rng := c.rng.state
	for motion in [BattleStrikeFeedback.Motion.SLASH, BattleStrikeFeedback.Motion.IMPACT]:
		var angles: Dictionary = {}
		for index in 8:
			BattleEffectEvent.publish(c, BattleEffectEvent.Kind.STRIKE, owner, target, index + 1, motion)
			var direction := player._active[-1].direction
			angles[snappedf(direction.angle(), 0.01)] = true
		_expect(angles.size() > 4, "each generated slash/impact receives a varied orientation")
	var snapshot := player._active[0].direction
	var visual_rng := player._visual_rng.state
	player.advance(0.04)
	for index in 8:
		player._screen_strike_direction(map, player._active[0])
	_expect(player._active[0].direction == snapshot and player._visual_rng.state == visual_rng, "animation frames and direction queries never reroll orientation")
	player.clear()
	for offset in [Vector2(70, 40), Vector2(-60, 35), Vector2(10, -75), Vector2.ZERO]:
		target.position = owner.position + offset
		BattleEffectEvent.publish(c, BattleEffectEvent.Kind.STRIKE, owner, target, 8, BattleStrikeFeedback.Motion.THRUST)
		var visual := player._active[-1]
		var expected := map.map_to_screen(target.position) - map.map_to_screen(owner.position)
		expected = expected.normalized() if not expected.is_zero_approx() else Vector2.RIGHT
		_expect(player._screen_strike_direction(map, visual).is_equal_approx(expected), "thrust follows projected source-target line including zero-length fallback")
		target.position += Vector2(100, 80)
		map.view_zoom *= 1.15
		map.view_offset += Vector2(17, -9)
		_expect(player._screen_strike_direction(map, visual).is_equal_approx(expected), "in-flight thrust retains cast direction through movement/pan/zoom")
		player.clear()
	target.position = owner.position + Vector2(80, 0)
	BattleEffectEvent.publish(c, BattleEffectEvent.Kind.STRIKE, owner, target, 8, BattleStrikeFeedback.Motion.THRUST)
	target.position = owner.position + Vector2(0, 80)
	BattleEffectEvent.publish(c, BattleEffectEvent.Kind.STRIKE, owner, target, 8, BattleStrikeFeedback.Motion.THRUST)
	_expect(player._active.size() == 2 and not player._screen_strike_direction(map, player._active[0]).is_equal_approx(player._screen_strike_direction(map, player._active[1])), "consecutive thrusts after target movement keep their own cast lines")
	_expect(player._visual_rng.state == visual_rng and c.rng.state == gameplay_rng, "thrust consumes no cosmetic randomness; all VFX preserve gameplay RNG")
	player.queue_free()
	map.queue_free()
	await get_tree().process_frame


func _render_gallery() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 760)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var gallery := Gallery.new()
	gallery.size = Vector2(viewport.size)
	if OS.get_cmdline_user_args().has("--capture-strike-direction"):
		# 演示方向来自真实播放器创建的实例，不在每一帧／绘图函数中随机。
		var c := _fixture()
		var map := BattleMapView.new()
		add_child(map)
		var player := BattleEffectPlayer.new()
		add_child(player)
		player.bind(c, map)
		player.set_process(false)
		player._visual_rng.seed = 4201
		for motion in 3:
			for index in 5:
				var owner := c.player_units[0]
				var target := c.enemy_units[0]
				target.position = owner.position + Vector2.from_angle(-0.8 + index * 0.4) * 80
				BattleEffectEvent.publish(c, BattleEffectEvent.Kind.STRIKE, owner, target, index + 1, motion)
				gallery.directions.append(player._screen_strike_direction(map, player._active[-1]))
		player.queue_free()
		map.queue_free()
	viewport.add_child(gallery)
	await _save(viewport, "damage-tiers")
	gallery.show_progress = true
	gallery.queue_redraw()
	await _save(viewport, "progression")
	gallery.show_progress = false
	for frame in 32:
		gallery.progress = minf(float(frame) / 14.0, 1.0)
		gallery.queue_redraw()
		await _save(viewport, "frames/strike-%02d" % frame)
	viewport.queue_free()
	await get_tree().process_frame


func _render_battle() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var scene := (load("res://scenes/battle_scene.tscn") as PackedScene).instantiate() as BattleScene
	scene.scenario = _scenario()
	viewport.add_child(scene)
	_prepare(scene.controller)
	var player := scene.effect_player
	player.set_process(false)
	var c := scene.controller
	var owner := c.player_units[0]
	var target := c.enemy_units[0]
	for motion in 3:
		player.clear()
		var card := CardData.new()
		card.effect = CardEffect.new()
		card.effect.strike_motion = motion
		c.perform_strike_with_modifier(owner, target, card, 8, "vfx battle capture", "weapon")
		scene._refresh()
		player.advance(0.07)
		await _save(viewport, "battle-motion-%d" % motion)
	# 仅此处执行本任务总计 10 次性能抽样；全部为轨迹，避免只测较便宜的 HIT。
	player.clear()
	var revision := scene.map_view.terrain_renderer.static_revision
	var rng_state := c.rng.state
	for index in 48:
		BattleEffectEvent.publish(c, BattleEffectEvent.Kind.STRIKE, owner, target, index + 1, index % 3)
	var samples: Array[int] = []
	for index in 10:
		var start := Time.get_ticks_usec()
		player.advance(0.008)
		await RenderingServer.frame_post_draw
		samples.append(Time.get_ticks_usec() - start)
	var report := {"sample_count": 10, "samples_us": samples, "peak_visuals": player.peak_active, "raster_bytes": 0}
	var task := "battle-strike-direction" if OS.get_cmdline_user_args().has("--capture-strike-direction") else "battle-strike-vfx"
	var file := FileAccess.open(DiagnosticArtifacts.path("logs/" + task + "/performance-smoke.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	_expect(c.rng.state == rng_state and scene.map_view.terrain_renderer.static_revision == revision, "render frames preserve RNG and static terrain")
	viewport.queue_free()
	await get_tree().process_frame


func _save(viewport: Viewport, name: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var task := "battle-strike-direction" if OS.get_cmdline_user_args().has("--capture-strike-direction") else "battle-strike-vfx"
	_expect(viewport.get_texture().get_image().save_png(DiagnosticArtifacts.path("screenshots/" + task + "/" + name + ".png")) == OK, "save " + name)
