extends Node3D
## Independent art viewer. Does not instantiate or change battle rules/state.

const KIT := "res://assets/art/environment_3d/hex_kit_v1/"
const DIRECTIONS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, -1),
	Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]
const VIEWS := ["overview", "reef", "bastion", "catalog", "connections"]
const HEADINGS := ["礁岸与圣垒 · 六边格地形试制", "礁岸 · 潮蚀、冷石与苔痕",
	"圣垒 · 砌石、缺口与残柱", "模块资源 · 同一尺度", "相邻连接 · 从单格到连续体"]
const SUBTITLES := ["MYDECK  /  ENVIRONMENT STUDY 01     低饱和石材 · 清晰体积 · 可复用边缘",
	"不规则岩体通过共享边的岩脊相连；浅水以低光泽与湿润岸边区分。",
	"断墙与低矮碎砌石形成废墟轮廓；独立残柱与碎石采用相同材质语言。",
	"36 个独立 GLB · 顶点着色 · 共享笔触与水面",
	"单格 / 三格 / 七格复用不规则主体与连接件；六边格规定占位，轮廓由岩体和残墙决定。"]

var camera: Camera3D
var layouts: Array[Node3D] = []
var models: Dictionary = {}
var stone_materials: Array[ShaderMaterial] = []
var water_material: ShaderMaterial
var title_label: Label
var subtitle_label: Label
var footer_label: Label
var world_labels: Array[Dictionary] = []
var current_view := 0
var focus := Vector3.ZERO
var yaw := 0.27
var elevation := 0.66
var distance := 30.0
var dragging := false
var capture_running := false
var islands: Array[Node3D] = []

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("HEX_ART_PREVIEW: a real renderer is required for visual review")
		get_tree().quit(1)
		return
	get_window().title = "MyDeck — Hex Terrain Art Study"
	get_window().size = Vector2i(1600, 1000)
	get_window().content_scale_size = Vector2i(1600, 1000)
	get_viewport().msaa_3d = Viewport.MSAA_4X
	for kind in 6:
		var material := ShaderMaterial.new()
		material.shader = load(KIT + "materials/painted_stone.gdshader") as Shader
		material.set_shader_parameter("surface_kind", kind)
		material.set_shader_parameter("brush", BattleTerrainRenderer3D.BRUSH)
		stone_materials.append(material)
	water_material = ShaderMaterial.new()
	water_material.shader = load(KIT + "materials/shallow_water.gdshader") as Shader
	water_material.set_shader_parameter("brush", BattleTerrainRenderer3D.BRUSH)
	_build_lighting()
	_build_ui()
	var composed := Node3D.new()
	add_child(composed)
	layouts.append(composed)
	_build_island(composed, Vector3(-5.5, 0, 0), false)
	_build_island(composed, Vector3(5.5, 0, 0), true)
	_build_catalog()
	_build_connections()
	_set_view(0)
	if OS.get_cmdline_user_args().has("--capture-hex-art"):
		await _capture_all()
		get_tree().quit()

func _build_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("262d30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b1c1c8")
	environment.ambient_light_energy = 0.30
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.ssao_enabled = true
	environment.ssao_radius = 0.65
	environment.ssao_intensity = 1.6
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-56, -32, 0)
	sun.light_color = Color("fff0d6")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.light_angular_distance = 0.7
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24, 145, 0)
	fill.light_color = Color("a8c4d0")
	fill.light_energy = 0.20
	add_child(fill)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(200, 200)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("171e22")
	floor_material.roughness = 1.0
	var floor_instance := MeshInstance3D.new()
	floor_instance.mesh = floor_mesh
	floor_instance.material_override = floor_material
	floor_instance.position.y = -0.52
	add_child(floor_instance)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	camera.far = 120.0
	add_child(camera)
	camera.make_current()

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["PingFang SC", "Heiti SC", "Arial"])
	font.font_weight = 500
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 18
	root.theme = theme
	title_label = Label.new()
	title_label.position = Vector2(54, 36)
	title_label.add_theme_font_size_override("font_size", 30)
	title_label.modulate = Color("e7e2d5")
	root.add_child(title_label)
	subtitle_label = Label.new()
	subtitle_label.position = Vector2(56, 83)
	subtitle_label.add_theme_font_size_override("font_size", 17)
	subtitle_label.modulate = Color("a8b6b3")
	root.add_child(subtitle_label)
	var rule := ColorRect.new()
	rule.position = Vector2(56, 124)
	rule.size = Vector2(1488, 1)
	rule.color = Color("606a66")
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rule)
	footer_label = Label.new()
	footer_label.position = Vector2(56, 940)
	footer_label.modulate = Color("b7bdb6")
	footer_label.add_theme_font_size_override("font_size", 16)
	root.add_child(footer_label)
	set_meta("label_root", root)

func _hex_position(cell: Vector2i) -> Vector3:
	return Vector3(sqrt(3.0) * (cell.x + cell.y * 0.5), 0, cell.y * 1.5)

func _model(parent: Node3D, model_name: String, at := Vector3.ZERO,
		turn := 0.0) -> Node3D:
	if not models.has(model_name):
		models[model_name] = load(KIT + "models/" + model_name + ".glb") as PackedScene
	var instance := (models[model_name] as PackedScene).instantiate() as Node3D
	parent.add_child(instance)
	instance.position = at
	instance.rotation.y = turn
	var kind: int = BattleTerrainRenderer3D.SURFACES.get(model_name, 0)
	_apply_material(instance, water_material if model_name == "hex_shallow_water" else stone_materials[kind])
	return instance

func _apply_material(node: Node, material: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = material
	for child in node.get_children():
		_apply_material(child, material)

func _disk(radius: int) -> Dictionary:
	var cells := {}
	for q in range(-radius, radius + 1):
		for r in range(-radius, radius + 1):
			if absi(q + r) <= radius:
				cells[Vector2i(q, r)] = true
	return cells

func _build_island(parent: Node3D, origin: Vector3, masonry: bool) -> void:
	var group := Node3D.new()
	parent.add_child(group)
	group.position = origin
	islands.append(group)
	var cells := _disk(2)
	var solid := {}
	var water := {}
	if masonry:
		for cell in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0)]:
			solid[cell] = true
	else:
		for cell in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0)]:
			solid[cell] = true
		for cell in [Vector2i(-2, 2), Vector2i(-1, 2), Vector2i(0, 2), Vector2i(1, 1)]:
			water[cell] = true
	for cell: Vector2i in cells:
		var at := _hex_position(cell)
		var floor_name := "hex_bastion_ground" if masonry else "hex_reef_ground"
		_model(group, "hex_shallow_water" if water.has(cell) else floor_name, at)
		for direction in range(6):
			var neighbor := cell + DIRECTIONS[direction]
			if not cells.has(neighbor):
				var offset := Vector3(0, -0.06, 0) if water.has(cell) else Vector3.ZERO
				_model(group, "ground_exposed_edge", at + offset, deg_to_rad(60.0 * direction))
			elif not water.has(cell) and water.has(neighbor):
				_model(group, "reef_shore_edge", at, deg_to_rad(60.0 * direction))
	_build_mass(group, solid, masonry)
	if masonry:
		_model(group, "bastion_broken_pillar", _hex_position(Vector2i(-1, 1)))
		_model(group, "bastion_rubble", _hex_position(Vector2i(1, 1)), 0.4)
	else:
		_model(group, "reef_water_cistern", _hex_position(Vector2i(1, 0)))
	_add_world_label("02  /  失落圣垒" if masonry else "01  /  潮蚀礁岸",
		origin + Vector3(0, 0, 4.4), [0])

func _build_mass(parent: Node3D, cells: Dictionary, masonry: bool) -> void:
	for cell: Vector2i in cells:
		var at := _hex_position(cell)
		var directions: Array[int] = []
		for direction in range(6):
			if cells.has(cell + DIRECTIONS[direction]):
				directions.append(direction)
		var turn := posmod(cell.x * 7 + cell.y * 11, 6) * PI / 3.0
		if masonry and not directions.is_empty():
			turn = directions[0] * PI / 3.0
		_model(parent, "bastion_ruined_wall" if masonry else "reef_rock_cluster", at, turn)
		for direction in directions:
			var next := cell + DIRECTIONS[direction]
			if cell.y < next.y or (cell.y == next.y and cell.x < next.x):
				_model(parent, "bastion_ruin_link" if masonry else "reef_rock_link", at, direction * PI / 3.0)

func _build_catalog() -> void:
	var catalog := Node3D.new()
	add_child(catalog)
	layouts.append(catalog)
	var names := ["hex_reef_ground", "hex_bastion_ground", "hex_shallow_water", "hex_magma_fissure", "ground_exposed_edge", "reef_shore_edge",
		"reef_rock_cluster", "reef_rock_link", "bastion_ruined_wall", "bastion_ruin_link", "bastion_broken_pillar", "bastion_rubble",
		"explosive_barrel", "reef_water_cistern", "wind_totem", "elemental_trap", "kraken_arm", "war_banner",
		"quay_edge", "quay_landing", "quay_post", "tide_beacon", "quay_scree", "wire_snare",
		"keep_edge", "keep_stairs", "keep_spur", "keep_brazier", "keep_banner", "coil_trap",
		"hex_ship_deck", "ship_gunwale", "ship_bitt", "reliquary", "dormant_relic", "sun_pillar"]
	var captions := ["礁岸地面", "圣垒铺地", "浅水", "熔岩裂隙", "地面断面", "湿润岸边",
		"不规则礁石", "礁石连接", "断壁残垣", "碎墙连接", "不稳墙柱", "建筑残骸",
		"炸药桶", "储水罐", "风蚀图腾", "元素陷阱", "腕足", "圣垒战旗",
		"护岸", "栈桥", "系缆桩", "引航灯", "碎礁", "绊索陷阱",
		"石台", "阶梯", "垛口", "火盆", "垂旗", "震荡陷阱",
		"甲板", "船舷", "缆柱", "沉睡神骸", "沉睡遗兵", "圣徽廊柱"]
	for i in range(names.size()):
		var at := Vector3((i % 6 - 2.5) * 4.5, 0, (floori(float(i) / 6.0) - 2.5) * 3.5)
		var offset_piece: bool = names[i].begins_with("keep_") or names[i].begins_with("quay_") \
			or names[i].ends_with("edge") or names[i].begins_with("ship_") or names[i] == "tide_beacon"
		var model_offset := Vector3.ZERO
		var turn := 0.0
		if offset_piece:
			turn = deg_to_rad(-57)
			model_offset = Vector3(-.56, .24, -.91)
			if names[i] in ["quay_landing", "keep_stairs"]:
				turn = 0.0
				model_offset = Vector3(-2.1 if names[i] == "quay_landing" else -1.78, 0, 0)
		_model(catalog, names[i], at + model_offset, turn)
		_add_world_label("%02d  %s" % [i + 1, captions[i]], at + Vector3(0, 0, 1.5), [3])


func _build_connections() -> void:
	var layout := Node3D.new()
	add_child(layout)
	layouts.append(layout)
	var arrangements: Array[Dictionary] = [{Vector2i.ZERO: true},
		{Vector2i(-1, 0): true, Vector2i.ZERO: true, Vector2i(0, -1): true}, _disk(1)]
	for row in range(2):
		for column in range(3):
			var group := Node3D.new()
			layout.add_child(group)
			group.position = Vector3((column - 1) * 6.3, 0, (row - 0.5) * 8.0)
			_build_mass(group, arrangements[column], row == 1)
			_add_world_label(["单格 · 独立主体", "三格 · 连接件复用", "七格 · 连续轮廓"][column],
				group.position + Vector3(0, 0, 2.55), [4])

func _add_world_label(text: String, position_3d: Vector3, views: Array) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	label.modulate = Color("d1d4c9")
	(get_meta("label_root") as Control).add_child(label)
	world_labels.append({"label": label, "position": position_3d, "views": views})

func _set_view(index: int) -> void:
	current_view = index
	for i in range(layouts.size()):
		layouts[i].visible = i == (0 if index < 3 else index - 2)
	islands[0].visible = index != 2
	islands[1].visible = index != 1
	title_label.text = HEADINGS[index]
	subtitle_label.text = SUBTITLES[index]
	footer_label.text = "美术资源预览 / 已接入战斗     1 总览   2 礁岸   3 圣垒   4 资源   5 拼接     拖动旋转 · 滚轮缩放 · R 复位 · S 截图"
	focus = Vector3.ZERO
	yaw = 0.27
	elevation = 0.66
	camera.size = 14.8
	if index == 1 or index == 2:
		focus = Vector3(-5.5 if index == 1 else 5.5, 0.1, 0)
		camera.size = 9.7
	elif index == 3:
		yaw = 0.0
		elevation = 0.94
		camera.size = 22.0
	elif index == 4:
		yaw = 0.0
		elevation = 0.94
		camera.size = 18.5
	_update_camera()

func _update_camera() -> void:
	camera.position = focus + Vector3(sin(yaw) * cos(elevation), sin(elevation), cos(yaw) * cos(elevation)) * distance
	camera.look_at(focus, Vector3.UP)

func _process(_delta: float) -> void:
	if camera == null:
		return
	for entry in world_labels:
		var label := entry.label as Label
		label.visible = current_view in entry.views
		if label.visible:
			label.position = camera.unproject_position(entry.position) - label.size * Vector2(0.5, 0)

func _unhandled_input(event: InputEvent) -> void:
	if capture_running:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_5:
			_set_view(event.keycode - KEY_1)
		elif event.keycode == KEY_R:
			_set_view(current_view)
		elif event.keycode == KEY_S:
			await _capture(VIEWS[current_view])
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.size = maxf(5.0, camera.size * 0.92)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.size = minf(30.0, camera.size / 0.92)
	elif event is InputEventMouseMotion and dragging:
		yaw -= event.relative.x * 0.006
		elevation = clampf(elevation + event.relative.y * 0.004, 0.25, 1.3)
		_update_camera()

func _capture(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var filename := DiagnosticArtifacts.path("screenshots/hex-3d-art/" + name + ".png")
	var result := get_viewport().get_texture().get_image().save_png(filename)
	if result != OK:
		push_error("HEX_ART_PREVIEW: capture failed: " + filename)
		get_tree().quit(1)
	else:
		print("HEX_ART_PREVIEW: saved " + filename)

func _capture_all() -> void:
	capture_running = true
	for index in range(VIEWS.size()):
		_set_view(index)
		for frame in range(12):
			await get_tree().process_frame
		await _capture(VIEWS[index])
	print("HEX_ART_PREVIEW: captured 5 real-rendered views")
