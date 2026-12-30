extends Node

## 真实地图和出手入口。表现用自己的时钟，动画不可改变落点、触发顺序或战斗随机数。
const Art = preload("res://scripts/battle/ui/battle_figure_art.gd")
const Draw = preload("res://scripts/battle/ui/battle_figure_draw.gd")
const Smoke = preload("res://scripts/battle/ui/battle_curse_smoke.gd")
var checks := 0
var failures := 0
var scene: BattleScene
var c: BattleController
var fx: BattleEffectPlayer
var view: BattleMapView


func _ready() -> void:
	_check_art()
	var scenario := load("res://resources/battle/sample_battle_scenario.tres").duplicate(true) as BattleScenario
	scenario.scene_prototype = null
	scenario.generate_battlefield_features = false
	scenario.feature_chapter = 2
	scenario.enemies.assign([ChapterTwoEnemyCatalog.create_enemy(&"gray_shield_guard", 21), ChapterTwoEnemyCatalog.create_enemy(&"holy_spearman", 24)])
	scenario.map_data = BattleMapTemplateService.build(BattleMapTemplateService.get_template(&"bastion_gate"), 34, false)
	scenario.authored_enemy_spawn_cells.assign(BattleMapTemplateService.plan_spawns(scenario.map_data, scenario.get_enemy_states(), 4).cells)
	scene = load("res://scenes/battle_scene.tscn").instantiate() as BattleScene
	scene.scenario = scenario
	add_child(scene)
	c = scene.controller
	view = scene.map_view
	fx = scene.effect_player
	fx.set_process(false)
	for u in c.player_units:
		for cell in c.map_data.player_deployment_cells:
			if c.deploy_player_unit_at_cell(u, cell):
				break
		expect(Art.for_unit(u) != null, "hero art " + u.get_display_name())
		expect(not fx.figures.tracks.has(u), "deployment isn't a walk")
	var alan := c.player_units[0]
	var target := c.enemy_units[0]
	alan.set_hex_cell(Vector2i(4, 4), c.map_data)
	target.set_hex_cell(Vector2i(7, 4), c.map_data)
	c.phase = BattleController.Phase.BATTLE
	c.turn_flow_state = BattleController.TurnFlowState.ACTIVE
	c.current_unit = alan
	alan.current_ap = 6
	for unit in c.units:
		unit.statuses.clear()
		unit.set_current_health(unit.get_max_health())
	scene._refresh()
	await get_tree().process_frame
	_check_picking(alan)
	_check_summons(alan)
	_check_steps(alan)
	_check_enemy_walk(alan, target)
	_check_smoke()
	_check_combat(alan, target)
	await _check_curse_figures(alan, c.enemy_units[1])
	await get_tree().process_frame
	scene.queue_free()
	await get_tree().process_frame
	print("BATTLE_FIGURE_CHECK: %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)


func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("BATTLE_FIGURE_CHECK: " + label)


func _check_art() -> void:
	var img := Art.POSES.get_image()
	expect(img.get_size() == Vector2i(2048, 1664), "atlas dimensions")
	var frames := {}
	for path in Art._profiles:
		var art: Art.Profile = Art._profiles[path]
		var idle := load(path) as Texture2D
		expect(idle != null and idle.get_image().detect_alpha() != Image.ALPHA_NONE, path)
		if art.hero:
			expect(idle.get_size() == Vector2(512, 512) and absi(idle.get_image().get_used_rect().end.y - 489) <= 2, "standing feet " + path)
			expect(Draw.frame_for(art, null, true) == Art.PARTY_FIRST[art.alternative], "ready pose " + path)
			continue
		if art.first < 0:
			continue
		for i in 2:
			frames[art.first + i] = true
		if art.alternative == Art.Alternate.PIKE:
			frames[Art.PIKE_FIRST] = true
			frames[Art.PIKE_FIRST + 1] = true
	expect(frames.size() == 46, "ordinary enemy poses including champion spear")
	for i in 64: # 初版主角的 18 格已改用独立图集，原图仍可复核。
		var opaque := img.get_region(Rect2i(Art.region(i))).get_used_rect()
		expect(opaque.has_area() and opaque.position.x >= 4 and opaque.position.y >= 4 and opaque.end.x <= 252 and opaque.end.y == 200, "feet and gutters %d" % i)
	var party := PartyPose.ATLAS.get_image()
	expect(party.get_size() == Vector2i(PartyPose.SIZE * 6), "party atlas")
	for i in 36:
		var bounds := party.get_region(Rect2i(PartyPose.region(i))).get_used_rect()
		expect(bounds.has_area() and bounds.position.x >= 3 and bounds.end.x <= PartyPose.SIZE.x - 3 and bounds.position.y >= 3 and absi(bounds.end.y - int(PartyPose.FOOT.y)) <= 2, "party feet and gutters %d" % i)
	for chapter in [1, 2]:
		var roster := EnemyMoveCatalog.CHAPTER_ONE if chapter == 1 else EnemyMoveCatalog.CHAPTER_TWO
		for id in roster:
			var enemy := EnemyCatalogRouter.create_enemy(chapter, id, 17)
			var path := enemy.enemy_data.battle_sprite.resource_path
			expect(Art._profiles.has(path), "campaign enemy animation " + id)
	var team := SiegePose.ATLAS.get_image()
	expect(team.get_size() == Vector2i(SiegePose.SIZE * Vector2(8, 4)), "siege atlas")
	for id in [SiegeOrders.K, SiegeOrders.H, SiegeOrders.S, SiegeOrders.B]:
		var data := ChapterTwoEnemyCatalog.create_enemy(id, 4).enemy_data
		expect(data.portrait.resource_path.ends_with("/%s_portrait.png" % id), "portrait " + id)
		expect(data.battle_sprite.resource_path.ends_with("/%s_battle.png" % id), "standing " + id)
		var profile: Art.Profile = Art._profiles[data.battle_sprite.resource_path]
		expect(SiegePose.ROW.has(profile.style), "mapped squad member " + id)
	for i in 32:
		var image := team.get_region(Rect2i(SiegePose.region(i)))
		var opaque := image.get_used_rect()
		expect(opaque.has_area() and opaque.position.x >= 3 and opaque.position.y >= 3 and opaque.end.x <= SiegePose.SIZE.x - 3 and absf(opaque.end.y - SiegePose.FOOT.y) <= 6, "siege feet and gutters %d" % i)


func _check_summons(alan: BattleUnitState) -> void:
	var before := c.rng.state
	var guardian := DruidGuardian.new()
	var friendly := BattleUnitState.new()
	var hostile := BattleUnitState.new()
	var spawn := BattleUnitState.new()
	friendly.setup_curse_proxy(101, alan, "根", 15, false, true, 1)
	hostile.setup_curse_proxy(102, alan, "根", 15, true, false, 1)
	spawn.setup_enemy(103, ChapterTwoEnemyCatalog.create_enemy(&"flesh_spawn", 5), c.config.default_token_radius)
	var art := {}
	for unit: BattleUnitState in [guardian, friendly, hostile, spawn]:
		var texture := unit.get_battle_texture()
		expect(Art.for_unit(unit) != null and texture != null and not art.has(texture), "independent 2D summon " + unit.get_display_name())
		expect(UnitPortraitToken.portrait_for(unit) != null, "summon portrait")
		if unit != spawn:
			expect(not view._unit_label_text(unit).contains("牌"), "no hand on root or guardian")
		art[texture] = true
	for id in 2:
		var arm := BattleObjectState.create(id, BattleObjectDefinition.Kind.KRAKEN_ARM, Vector2i.ZERO)
		var sprite := BattleSummonArt.for_object(arm)
		expect(sprite != null and not art.has(sprite.texture), "two distinct kraken arm poses")
		art[sprite.texture] = true
		var rect := sprite.rect(Vector2(40, 50), 72)
		expect(not sprite.contains(Vector2(40, 50), 72, rect.position + Vector2.ONE), "transparent corners allow clicks through")
	expect(before == c.rng.state, "summon art never consumes battle randomness")


func _check_picking(alan: BattleUnitState) -> void:
	var art := Art.for_unit(alan)
	var extent := Draw.side(view, alan, art)
	var center := view.map_to_screen(alan.position)
	var head := center + Vector2(0.135, -0.71) * extent
	expect(is_equal_approx(Draw.bounds(view, alan).position.y + art.foot.y * extent, center.y), "standing pivot is at the true cell center")
	expect(Draw.contains(view, alan, head), "head alpha")
	expect(c.map_data.map_to_cell(view._pick_map_position(head)) == alan.cell, "unit inspection picks the head")
	expect(not Draw.contains(view, alan, center + Vector2(0.42, -0.862) * extent), "transparent corner")
	var idle_head := center + Vector2(0.122, -0.815) * extent
	c.current_unit = c.player_units[1]
	expect(_frame(alan) == -1 and _frame(c.current_unit) == 12 + PartyPose.Pose.READY, "stance follows current actor")
	expect(Draw.contains(view, alan, idle_head), "waiting head alpha")
	c.current_unit = alan
	expect(not Draw.contains(view, alan, idle_head), "ready stance leaves old head position")
	fx.figures.face(alan, Vector2.LEFT)
	expect(Draw.contains(view, alan, center + Vector2(-0.135, -0.71) * extent), "mirrored ready silhouette")
	fx.figures.face(alan, Vector2.RIGHT)
	scene.input_mode = BattleScene.InputMode.MOVE
	expect(view._pick_map_position(head).is_equal_approx(view.screen_to_map(head)), "walking still picks the ground")
	scene.input_mode = BattleScene.InputMode.NONE


func _check_steps(alan: BattleUnitState) -> void:
	var dest := Vector2i(6, 4)
	var path := c.get_movement_path(alan, dest)
	expect(not path.is_empty() and fx.figures.tracks.is_empty(), "path query doesn't walk")
	expect(c.move_current_unit_to_cell(dest), "accepted two actual steps")
	expect(alan.cell == dest and not c.is_resolving_actions(), "movement completes without a presentation wait")
	if not fx.figures.tracks.has(alan):
		expect(false, "movement produced no steps")
		return
	var track := fx.figures.tracks[alan]
	expect(track.path.size() == 3 and track.path[1] == c.map_data.cell_to_map(path[1]), "actual landing order")
	expect(track.travel_time >= 0.24 and _frame(alan) == PartyPose.Pose.STEP, "two steps include a readable stride")
	var rng_before := c.rng.state
	c.resolution_runner.timing.paused = true
	fx.advance(0.20)
	expect(track.travel_age == 0.0, "menu pause freezes steps")
	c.resolution_runner.timing.paused = false
	c.resolution_runner.timing.speed = 2.0
	fx.advance(track.travel_time * 0.125)
	expect(_frame(alan) == PartyPose.Pose.STRIDE, "second running drawing at full extension")
	fx.advance(track.travel_time * 0.125)
	expect(track.location(alan.position).is_equal_approx(c.map_data.cell_to_map(path[1])), "double speed exact midpoint")
	fx.advance(0.2)
	c.resolution_runner.timing.speed = 1.0
	expect(alan.cell == dest and c.rng.state == rng_before and fx.figures.tracks.is_empty(), "view cannot move actor or consume RNG")
	expect(not c.move_current_unit_to_cell(c.enemy_units[0].cell) and fx.figures.tracks.is_empty(), "blocked movement has no footsteps")


func _check_enemy_walk(alan: BattleUnitState, enemy: BattleUnitState) -> void:
	var origin := enemy.cell
	c.current_unit = enemy
	enemy.current_ap = 4
	for cell in c.get_movement_costs(enemy):
		if cell == origin or c.map_data.get_distance(cell, origin) != 1:
			continue
		expect(c.move_current_unit_to_cell(cell), "enemy step accepted")
		var track := fx.figures.tracks.get(enemy) as BattleFigureMotion.Track
		expect(track != null and track.walking() and c.is_resolving_actions(), "enemy cannot move and attack in the same frame")
		if track != null:
			var stride := track.travel_time
			fx.advance(stride * .5)
			expect(track.walking() and c.is_resolving_actions(), "enemy command keeps the floor during stride")
			fx.advance(stride * .5)
			expect(not c.is_resolving_actions(), "no idle wait after enemy landing")
		break
	expect(enemy.cell != origin, "fixture walked one hex")
	enemy.set_hex_cell(origin, c.map_data)
	enemy.movement_spent = 0
	c.current_unit = alan
	fx.clear()


func _frame(u: BattleUnitState) -> int:
	var art := Art.for_unit(u)
	return Draw.frame_for(art, fx.figures.tracks.get(u), Draw.ready_stance(view, u, art))


func _check_combat(alan: BattleUnitState, target: BattleUnitState) -> void:
	var lina := c.player_units[1]
	var mira := c.player_units[2]
	target.enemy_state.fixed_max_health_override = 200
	target.set_current_health(200)
	lina.set_hex_cell(Vector2i(6, 5), c.map_data)
	mira.set_hex_cell(Vector2i(5, 4), c.map_data)
	var slam := load("res://resources/cards/battle_slam.tres").duplicate(true) as CardData
	alan.hand.append(slam)
	expect(c.play_card(alan, slam, [target], {"equipment_slot":"weapon"}), "play slam")
	expect(_frame(alan) == PartyPose.Pose.ALT_WIND and c.resolution_runner.timing.remaining == 0.25, "slam windup without extra wait")
	fx.advance(0.084)
	expect(_frame(alan) == PartyPose.Pose.ALT_STRIKE and fx.figures.tracks.has(target), "slam and impact")
	fx.advance(0.1)
	expect(_frame(alan) == PartyPose.Pose.ALT_RECOVER, "shield follow-through")
	fx.advance(0.07)
	expect(_frame(alan) == PartyPose.Pose.READY and not c.is_resolving_actions(), "return to current turn stance")
	c.perform_strike(alan, target, null, "挥剑")
	expect(_frame(alan) == PartyPose.Pose.WIND, "sword and shield bash differ")
	fx.advance(0.3)
	c.perform_strike(lina, target, null, "猎刀", "weapon")
	expect(_frame(lina) == 12 + PartyPose.Pose.ALT_WIND, "ranger knife")
	fx.advance(0.3)
	c.perform_strike(lina, target, null, "短弓", "paired")
	expect(_frame(lina) == 12 + PartyPose.Pose.WIND, "bow even at the same distance")
	fx.advance(0.08)
	expect(_frame(lina) == 12 + PartyPose.Pose.STRIKE and fx.figures.tracks[target].hit_age < 0, "arrow in flight")
	fx.advance(0.055)
	expect(fx.figures.tracks[target].hit_age > 0, "recoil after the arrow")
	fx.advance(0.3)
	c.perform_strike(mira, target, null, "杖击")
	expect(_frame(mira) == 24 + PartyPose.Pose.ALT_WIND, "physical staff")
	fx.advance(0.3)
	c.current_unit = mira
	mira.current_ap = 4
	var moonlight := load("res://resources/cards/druid_moonlit_mend.tres").duplicate(true) as CardData
	mira.hand.append(moonlight)
	expect(c.play_card(mira, moonlight, [target], {}), "play moonlight")
	expect(_frame(mira) == 24 + PartyPose.Pose.WIND, "moonlight winds up a spell")
	fx.advance(0.08)
	expect(_frame(mira) == 24 + PartyPose.Pose.STRIKE and fx.figures.tracks[target].hit_age < 0, "spell released before contact")
	fx.advance(0.10)
	expect(_frame(mira) == 24 + PartyPose.Pose.RECOVER, "spell follow-through")
	fx.advance(0.12)
	c.current_unit = alan
	alan.set_current_health(alan.get_current_health() - 6)
	expect(c.heal_unit(mira, alan, 4) == 4 and _frame(mira) == 24 + PartyPose.Pose.RESTORE, "blessing")
	fx.advance(0.3)
	alan.gain_armor(4)
	expect(_frame(alan) == PartyPose.Pose.COVER, "guard isn't a heal")
	fx.advance(0.3)
	c.apply_damage(null, lina, 2, "地面", {"environmental":true})
	expect(_frame(lina) == 12 + PartyPose.Pose.HURT, "damage response")
	fx.advance(0.3)
	c.apply_damage(null, target, 2, "地面", {"environmental":true})
	expect(_frame(alan) == PartyPose.Pose.READY and fx.figures.tracks.has(target), "surface has no invented attacker")
	fx.advance(0.3)
	c.perform_strike(target, alan)
	expect(_frame(target) == 16, "flail")
	fx.advance(0.30)
	var spear := c.enemy_units[1]
	expect(Art.for_unit(spear).first == 24 and ChapterTwoEnemyCatalog.apply_art_variant(spear.enemy_state, &"bloom") and Art.for_unit(spear).first == 26, "spear swap in place")
	c.perform_strike(spear, alan)
	var first_aim := fx.figures.tracks[spear].aim
	c.perform_strike(spear, lina)
	expect(_frame(spear) == 26 and fx.figures.tracks[spear].aim == first_aim, "same beat keeps the first target")
	expect(fx.figures.tracks.has(alan) and fx.figures.tracks.has(lina), "each victim reacts")
	fx.advance(0.3)
	var original_speed: int = FolioMotion.speed
	FolioMotion.speed = 2
	c.perform_strike(alan, target)
	expect(fx.figures.tracks.is_empty() and not fx._active.is_empty() and _frame(alan) == -1, "reduced motion keeps feedback without figure movement")
	FolioMotion.speed = original_speed
	fx.advance(0.3)
	c.force_move_away(target, alan.cell, 1, alan)
	expect(fx.figures.tracks.has(target) and fx.figures.tracks[target].forced, "forced movement has no run cycle")
	fx.advance(0.3)
	target.set_current_health(1)
	c.apply_damage(alan, target, 9, "最后一击", {"strike":true})
	expect(not target.is_alive() and fx.figures.tracks.has(target) and fx.figures.tracks[target].dying, "removed target still shows one impact")
	fx.advance(0.4)
	expect(fx.figures.tracks.is_empty(), "no surviving poses after death")
	fx.clear()
	expect(fx.figures.tracks.is_empty() and fx._active.is_empty(), "scene reset releases poses")


func _check_smoke() -> void:
	var bearer := BattleUnitState.new()
	bearer.setup_enemy(60, ChapterTwoEnemyCatalog.create_enemy(&"gray_shield_guard", 11), 24.0)
	bearer.enemy_state.danger_bonus_percent = 25
	expect(not Smoke.empowered(bearer), "danger stats alone have no smoke")
	bearer.enemy_state.battle_curse_id = "blood"
	expect(Smoke.empowered(bearer), "encounter curse has smoke")
	bearer.enemy_state.danger_curses = PackedStringArray(["judgment", "possession"])
	var layer := view.curse_smoke
	layer.begin_frame(false)
	layer.follow(bearer, Vector2.ZERO, 70)
	expect(layer._plumes.size() == 2, "stacked curses share a single pair of wisps")
	layer.begin_frame(false)
	bearer.set_current_health(0)
	layer.follow(bearer, Vector2.ZERO, 70)
	expect(layer._plumes.is_empty(), "a defeated bearer leaves no smoke")
	for id in [&"gray_bastion_paladin", &"military_god_remains"]:
		var boss := BattleUnitState.new()
		boss.setup_enemy(61, ChapterTwoEnemyCatalog.create_enemy(id, 12), 24.0)
		AdventureBattleDangerService.transfer_form(bearer.enemy_state, boss.enemy_state)
		expect(boss.is_alive() and not Smoke.empowered(boss), "boss has no smoke " + str(id))
		layer.follow(boss, Vector2.ZERO, 70)
	expect(layer._plumes.is_empty(), "neither boss form emits smoke")


func _check_curse_figures(victim: BattleUnitState, source: BattleUnitState) -> void:
	source.set_hex_cell(Vector2i(7, 4), c.map_data)
	victim.set_hex_cell(Vector2i(6, 4), c.map_data)
	victim.set_current_health(victim.get_max_health())
	c.player_units[1].set_hex_cell(Vector2i(5, 4), c.map_data)
	c.player_units[2].set_hex_cell(Vector2i(2, 4), c.map_data)
	source.enemy_state.danger_curses = PackedStringArray(["judgment", "possession"])
	expect(Smoke.empowered(source), "danger curses alone have smoke")
	EnemyCurseRules.show_passive(source)
	c.current_unit = source
	view._zoom_at(view.map_to_screen(victim.position), 1.8)
	scene._refresh()
	expect(EnemyCurseRules.ready(source, "judgment"), "first weapon strike still armed")
	await _curse_frame("judgment")
	c.perform_strike(source, victim)
	fx.advance(0.15)
	expect(not EnemyCurseRules.ready(source, "judgment"), "sword dismissed after attack")
	expect(fx._active.any(func(v): return v.event.shadow_ref != null and v.event.shadow_ref.get_ref() == c.player_units[1]), "strike borrows the adjacent hero's shadow")
	expect(not fx.figures.tracks.has(c.player_units[1]), "shadow never animates the real hero")
	await _curse_frame("possession")
	fx.advance(0.4)
	expect(fx._active.is_empty(), "shadow expires with strike")


func _curse_frame(label: String) -> void:
	view.queue_redraw()
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var path := DiagnosticArtifacts.path("screenshots/curse-flavor/%s.png" % label)
		expect(get_viewport().get_texture().get_image().save_png(path) == OK, "save " + label)
