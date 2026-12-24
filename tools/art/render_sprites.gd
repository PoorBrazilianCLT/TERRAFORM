## Gera as imagens do jogo (art/sprites) a partir de modelos 3D montados com peças simples.
## Arte original do projeto. Rodar com janela (não use --headless):
##   godot --path . --rendering-method forward_plus -s res://tools/art/render_sprites.gd
extends SceneTree

const OUT := "res://art/sprites/"
## Pixels de imagem por unidade 3D (1 unidade = 1 bloco). No jogo a imagem é desenhada pela metade.
const PPU := 90.51
const ELEVATION := PI / 6.0

var view: SubViewport
var camera: Camera3D
var model: Node3D
var _materials := {}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	_setup()
	if OS.get_cmdline_user_args().has("medals"):
		await _render_medals()
	else:
		await _render_all()
		await _render_medals()
	print("imagens geradas")
	quit()


func _setup() -> void:
	view = SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.60, 0.80)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 0.5
	env.ssao_intensity = 3.0
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	_light(Vector3(-52, -20, 0), Color(1.0, 0.94, 0.84), 1.5, true)
	_light(Vector3(-20, 110, 0), Color(0.35, 0.65, 1.0), 0.55, false)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.add_child(camera)


func _light(degrees: Vector3, color: Color, energy: float, shadow: bool) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = degrees
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = shadow
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 30.0
	light.shadow_blur = 1.5
	view.add_child(light)


## anchor: posição, na imagem, do ponto do chão no centro do modelo.
func _shot(file: String, size: Vector2i, anchor: Vector2) -> void:
	view.size = size
	camera.size = size.y / PPU
	var back := Vector3(cos(ELEVATION) * 0.7071068, sin(ELEVATION), cos(ELEVATION) * 0.7071068)
	var up := Vector3(-sin(ELEVATION) * 0.7071068, cos(ELEVATION), -sin(ELEVATION) * 0.7071068)
	var target := up * ((anchor.y - size.y * 0.5) / PPU)
	camera.look_at_from_position(target + back * 14.0, target, Vector3.UP)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(OUT + file + ".png")


func _new_model() -> Node3D:
	if model != null:
		model.free()
	model = Node3D.new()
	view.add_child(model)
	return model


# --- Materiais e peças -------------------------------------------------------------

func _mat(color: Color, metal := 0.55, rough := 0.42, glow := 0.0) -> StandardMaterial3D:
	var key := "%s %.2f %.2f %.2f" % [color, metal, rough, glow]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.metallic = metal
		m.roughness = rough
		m.rim_enabled = true
		m.rim = 0.35
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = glow
		# Textura de desgaste: relevo fino e variação de brilho, para não parecer plástico.
		if glow <= 0.0 and color.a >= 1.0:
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE * 1.6
			m.normal_enabled = true
			m.normal_texture = _grain(true)
			m.normal_scale = 0.55
			m.albedo_texture = _grain(false)
			m.albedo_color = color * Color(1.18, 1.18, 1.18)
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[key] = m
	return _materials[key]


var _grains := {}


func _grain(as_normal: bool) -> ImageTexture:
	if not _grains.has(as_normal):
		var noise := FastNoiseLite.new()
		noise.seed = 3
		noise.frequency = 0.012
		noise.fractal_octaves = 6
		var image := noise.get_seamless_image(512, 512)
		if as_normal:
			image.convert(Image.FORMAT_RF)
			image.bump_map_to_normal_map(6.0)
		else:
			image.adjust_bcs(1.45, 0.45, 1.0)
		image.generate_mipmaps()
		_grains[as_normal] = ImageTexture.create_from_image(image)
	return _grains[as_normal]


func _add(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation = rot
	(parent if parent != null else model).add_child(node)
	return node


## Caixa com quinas chanfradas (pega melhor a luz).
func _box(size: Vector3, pos: Vector3, mat: Material, bevel := 0.06, rot := Vector3.ZERO, parent: Node3D = null) -> void:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.8)
	var points: Array[Vector3] = []
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var corner := Vector3(sx * h.x, sy * h.y, sz * h.z)
				points.append(corner - Vector3(sx * b, sy * b, 0))
				points.append(corner - Vector3(sx * b, 0, sz * b))
				points.append(corner - Vector3(0, sy * b, sz * b))
	# Casca convexa: para cada plano do sólido, junta os vértices e triangula em leque.
	var normals: Array[Vector3] = []
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				if x != 0 or y != 0 or z != 0:
					normals.append(Vector3(x, y, z).normalized())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in normals:
		var far := -INF
		for p in points:
			far = maxf(far, p.dot(n))
		var face: Array[Vector3] = []
		for p in points:
			if p.dot(n) > far - 0.001 and not face.has(p):
				face.append(p)
		if face.size() < 3:
			continue
		var center := Vector3.ZERO
		for p in face:
			center += p
		center /= face.size()
		var u := (face[0] - center).normalized()
		var v := n.cross(u)
		face.sort_custom(func(a: Vector3, c: Vector3) -> bool:
			return atan2((a - center).dot(v), (a - center).dot(u)) > atan2((c - center).dot(v), (c - center).dot(u)))
		for i in range(1, face.size() - 1):
			for p in [face[0], face[i], face[i + 1]]:
				st.set_normal(n)
				st.add_vertex(p)
	_add(st.commit(), mat, pos, rot, parent)


func _cyl(bottom: float, top: float, height: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, sides := 24, parent: Node3D = null) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	_add(mesh, mat, pos, rot, parent)


func _ball(radius: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 32
	mesh.rings = 16
	_add(mesh, mat, pos, Vector3.ZERO, parent).scale = radius


func _ring(radius: float, thick: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, parent: Node3D = null) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thick
	mesh.outer_radius = radius + thick
	mesh.rings = 40
	mesh.ring_segments = 12
	_add(mesh, mat, pos, rot, parent)


## Haste entre dois pontos.
func _rod(a: Vector3, b: Vector3, r0: float, r1: float, mat: Material, parent: Node3D = null) -> void:
	var dir := b - a
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = r0
	mesh.top_radius = r1
	mesh.height = dir.length()
	mesh.radial_segments = 10
	mesh.rings = 1
	var node := _add(mesh, mat, (a + b) * 0.5, Vector3.ZERO, parent)
	node.quaternion = Quaternion(Vector3.UP, dir.normalized())


func _crystal(base: Vector3, height: float, radius: float, lean: Vector3, mat: Material) -> void:
	var tip := base + (Vector3.UP + lean).normalized() * height
	var mid := base.lerp(tip, 0.68)
	_rod(base, mid, radius * 0.7, radius, mat)
	_rod(mid, tip, radius, 0.0, mat)


# --- Construções --------------------------------------------------------------------

const BUILDING_SIZE := Vector2i(340, 420)
const BUILDING_ANCHOR := Vector2(170, 320)

var steel := Color(0.56, 0.62, 0.70)
var dark := Color(0.17, 0.20, 0.26)
var gold := Color(0.92, 0.66, 0.16)


## Plataforma comum: laje, borda luminosa na cor da categoria e luzes nos cantos.
func _platform(accent: Color) -> void:
	_box(Vector3(2.7, 0.16, 2.7), Vector3(0, 0.08, 0), _mat(dark), 0.07)
	_box(Vector3(2.35, 0.12, 2.35), Vector3(0, 0.2, 0), _mat(Color(0.30, 0.35, 0.43)), 0.05)
	for side in [-1.0, 1.0]:
		_box(Vector3(1.9, 0.05, 0.05), Vector3(0, 0.17, side * 1.32), _mat(accent, 0.0, 0.3, 0.9), 0.01)
		_box(Vector3(0.05, 0.05, 1.9), Vector3(side * 1.32, 0.17, 0), _mat(accent, 0.0, 0.3, 0.9), 0.01)
		for other in [-1.0, 1.0]:
			var at := Vector3(side * 1.12, 0.3, other * 1.12)
			_cyl(0.13, 0.11, 0.14, at, _mat(steel))
			_ball(Vector3.ONE * 0.07, at + Vector3(0, 0.11, 0), _mat(accent, 0.0, 0.3, 1.1))
	_greebles(accent)


## Detalhes industriais na plataforma: rebites, grelhas, tubulação e caixas.
func _greebles(accent: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(accent)
	var black := _mat(dark.darkened(0.3))
	for i in 9:
		var t := lerpf(-0.95, 0.95, i / 8.0)
		for p in [Vector3(t, 0.27, 1.1), Vector3(1.1, 0.27, t), Vector3(t, 0.27, -1.1), Vector3(-1.1, 0.27, t)]:
			_ball(Vector3.ONE * 0.022, p, _mat(steel.lightened(0.2)))
	for i in 7:
		_box(Vector3(0.05, 0.03, 0.34), Vector3(-0.2 + i * 0.09, 0.27, 1.0), black, 0.008)
	_rod(Vector3(1.02, 0.3, -0.8), Vector3(1.02, 0.3, 0.6), 0.05, 0.05, _mat(gold))
	_rod(Vector3(1.02, 0.3, 0.6), Vector3(0.6, 0.3, 1.02), 0.05, 0.05, _mat(gold))
	for p in [Vector3(-0.98, 0.36, 0.45), Vector3(0.5, 0.36, -0.98), Vector3(-0.45, 0.36, -0.98)]:
		_box(Vector3(0.28, 0.2, 0.22), p, _mat(Color(0.40, 0.45, 0.52)), 0.05, Vector3(0, rng.randf() * 0.3, 0))
		_box(Vector3(0.05, 0.02, 0.05), p + Vector3(0.07, 0.11, 0), _mat(accent, 0.0, 0.3, 1.2), 0.004)


func _windows(accent: Color, half: float, y: float) -> void:
	for i in 3:
		var d := (i - 1) * half * 0.55
		_box(Vector3(half * 0.3, 0.2, 0.04), Vector3(d, y, half + 0.005), _mat(accent.lightened(0.25), 0.0, 0.2, 0.9), 0.01)
		_box(Vector3(0.04, 0.2, half * 0.3), Vector3(half + 0.005, y, d), _mat(accent.lightened(0.25), 0.0, 0.2, 0.9), 0.01)


func _building(type_id: String) -> void:
	_new_model()
	var accent := ConstructionArt.accent_color(ConstructionArt.category_for_type(type_id))
	_platform(accent)
	var metal := _mat(steel)
	match type_id:
		"machine_gun", "laser", "flamethrower", "missile_launcher":
			_cyl(0.95, 0.72, 0.5, Vector3(0, 0.5, 0), metal, Vector3.ZERO, 8)
			_cyl(0.62, 0.62, 0.16, Vector3(0, 0.82, 0), _mat(dark))
			_ring(0.66, 0.045, Vector3(0, 0.78, 0), _mat(accent, 0.0, 0.3, 2.0))
			for i in 4:
				var a := PI * 0.5 * i + PI * 0.25
				_box(Vector3(0.22, 0.34, 0.5), Vector3(cos(a) * 0.92, 0.42, sin(a) * 0.92), _mat(dark), 0.08, Vector3(0, -a, 0))
		"ore_extractor":
			_box(Vector3(1.7, 0.7, 1.7), Vector3(0, 0.6, 0), metal, 0.18)
			_windows(accent, 0.85, 0.6)
			_cyl(0.7, 0.55, 0.22, Vector3(0, 1.05, 0), _mat(dark), Vector3.ZERO, 8)
			var ice := _mat(Color(0.25, 0.65, 1.0), 0.3, 0.08, 1.1)
			_crystal(Vector3(0, 1.1, 0), 1.25, 0.24, Vector3.ZERO, ice)
			_crystal(Vector3(0.3, 1.1, 0.1), 0.8, 0.17, Vector3(0.45, 0, 0.1), ice)
			_crystal(Vector3(-0.28, 1.1, 0.2), 0.75, 0.16, Vector3(-0.4, 0, 0.2), ice)
			_crystal(Vector3(0, 1.1, -0.32), 0.9, 0.18, Vector3(0, 0, -0.5), ice)
			_cyl(0.16, 0.16, 1.2, Vector3(-0.85, 0.85, -0.75), _mat(dark))
			_cyl(0.2, 0.2, 0.14, Vector3(-0.85, 1.5, -0.75), _mat(gold))
		"biomass_producer":
			_cyl(1.08, 1.0, 0.45, Vector3(0, 0.48, 0), metal, Vector3.ZERO, 12)
			_ring(1.02, 0.07, Vector3(0, 0.74, 0), _mat(dark))
			for i in 9:
				var a := TAU * i / 9.0
				var r := 0.25 + (i % 3) * 0.17
				var base := Vector3(cos(a) * r, 0.7, sin(a) * r)
				_rod(base, base + Vector3(cos(a) * 0.1, 0.35 + (i % 4) * 0.1, sin(a) * 0.1), 0.04, 0.03, _mat(Color(0.15, 0.5, 0.2), 0.0, 0.8))
				_ball(Vector3(0.17, 0.12, 0.17), base + Vector3(cos(a) * 0.1, 0.4 + (i % 4) * 0.1, sin(a) * 0.1), _mat(Color(0.3, 0.9, 0.35), 0.0, 0.5, 0.45))
			_ball(Vector3(0.95, 0.9, 0.95), Vector3(0, 0.72, 0), _mat(Color(0.45, 1.0, 0.7, 0.20), 0.2, 0.05))
			for i in 4:
				_ring(0.95, 0.025, Vector3(0, 0.72, 0), metal, Vector3(PI * 0.5, PI * 0.25 * i, 0))
			_cyl(0.2, 0.2, 0.18, Vector3(0, 1.64, 0), _mat(dark))
		"generator":
			_box(Vector3(1.75, 0.5, 1.75), Vector3(0, 0.5, 0), metal, 0.2)
			_windows(accent, 0.875, 0.5)
			_cyl(0.42, 0.34, 0.9, Vector3(0, 1.15, 0), _mat(dark))
			_ball(Vector3.ONE * 0.36, Vector3(0, 1.8, 0), _mat(Color(1.0, 0.85, 0.25), 0.0, 0.3, 2.6))
			for i in 3:
				_ring(0.46 + (i % 2) * 0.07, 0.05, Vector3(0, 0.95 + i * 0.25, 0), _mat(gold, 0.8, 0.3, 0.3))
			for side in [-1.0, 1.0]:
				var at := Vector3(side * 0.66, 0.75, -side * 0.66)
				_cyl(0.12, 0.09, 0.9, at + Vector3(0, 0.35, 0), _mat(steel))
				_ball(Vector3.ONE * 0.14, at + Vector3(0, 0.86, 0), _mat(Color(1.0, 0.9, 0.4), 0.0, 0.3, 2.0))
				_rod(at + Vector3(0, 0.8, 0), Vector3(0, 1.75, 0), 0.02, 0.02, _mat(Color(1.0, 0.9, 0.4), 0.0, 0.3, 1.5))
		"research_center":
			_box(Vector3(1.8, 0.65, 1.8), Vector3(0, 0.58, 0), _mat(Color(0.78, 0.80, 0.86), 0.3, 0.4), 0.22)
			_windows(accent, 0.9, 0.6)
			_ball(Vector3(0.62, 0.62, 0.62), Vector3(-0.25, 0.9, 0.2), _mat(Color(0.62, 0.45, 0.95), 0.4, 0.15, 0.35))
			_ring(0.64, 0.04, Vector3(-0.25, 1.0, 0.2), _mat(steel))
			_rod(Vector3(0.45, 0.9, -0.5), Vector3(0.45, 1.75, -0.5), 0.07, 0.05, metal)
			_cyl(0.06, 0.46, 0.2, Vector3(0.55, 1.85, -0.4), _mat(Color(0.82, 0.85, 0.9), 0.5, 0.3), Vector3(deg_to_rad(40), 0, deg_to_rad(-35)))
			_rod(Vector3(0.55, 1.85, -0.4), Vector3(0.75, 2.1, -0.2), 0.02, 0.02, _mat(accent, 0.0, 0.3, 2.0))
		"matter_converter":
			_box(Vector3(1.85, 0.3, 1.85), Vector3(0, 0.4, 0), _mat(dark), 0.1)
			for side in [-1.0, 1.0]:
				var at := Vector3(side * 0.48, 0.55, -side * 0.48)
				_cyl(0.42, 0.42, 0.95, at + Vector3(0, 0.47, 0), metal)
				_ball(Vector3(0.42, 0.22, 0.42), at + Vector3(0, 0.95, 0), _mat(steel.lightened(0.2)))
				_ring(0.43, 0.05, at + Vector3(0, 0.6, 0), _mat(Color(0.4, 1.0, 0.45) if side < 0 else Color(0.4, 0.7, 1.0), 0.0, 0.3, 2.0))
				_ring(0.43, 0.04, at + Vector3(0, 0.15, 0), _mat(dark))
				_rod(at + Vector3(0, 1.1, 0), Vector3(0, 1.75, 0), 0.07, 0.07, _mat(gold))
			_ball(Vector3.ONE * 0.24, Vector3(0, 1.75, 0), _mat(accent, 0.0, 0.2, 2.2))
			_box(Vector3(0.6, 0.45, 0.6), Vector3(0.45, 0.75, 0.45), _mat(accent.darkened(0.3)), 0.12)
		"space_elevator":
			_cyl(1.0, 0.8, 0.35, Vector3(0, 0.42, 0), metal, Vector3.ZERO, 8)
			_ring(0.62, 0.08, Vector3(0, 0.62, 0), _mat(Color(0.3, 0.85, 1.0), 0.0, 0.3, 2.4))
			var legs: Array[Vector3] = []
			for i in 3:
				var a := TAU * i / 3.0 + 0.5
				legs.append(Vector3(cos(a) * 0.62, 0, sin(a) * 0.62))
				_rod(legs[i] + Vector3(0, 0.55, 0), legs[i] * 0.3 + Vector3(0, 2.85, 0), 0.08, 0.05, metal)
				_box(Vector3(0.3, 0.4, 0.3), legs[i] * 1.25 + Vector3(0, 0.55, 0), _mat(dark), 0.1)
			for level in 4:
				var t := level / 4.0
				for i in 3:
					var y0 := 0.55 + 2.3 * t
					var y1 := y0 + 0.575
					_rod(legs[i] * lerpf(1.0, 0.3, t) + Vector3(0, y0, 0), legs[(i + 1) % 3] * lerpf(1.0, 0.3, t + 0.25) + Vector3(0, y1, 0), 0.025, 0.025, _mat(steel.darkened(0.2)))
			_rod(Vector3(0, 0.6, 0), Vector3(0, 3.1, 0), 0.07, 0.07, _mat(Color(0.55, 0.95, 1.0), 0.0, 0.2, 2.8))
			_ring(0.34, 0.06, Vector3(0, 2.9, 0), _mat(gold, 0.8, 0.3, 0.5))
		"recovery_station":
			_box(Vector3(1.7, 0.45, 1.7), Vector3(0, 0.48, 0), metal, 0.2)
			_windows(accent, 0.85, 0.48)
			var mint := _mat(Color(0.45, 1.0, 0.75), 0.0, 0.3, 2.0)
			_ring(0.72, 0.09, Vector3(0, 1.5, 0), _mat(steel.lightened(0.2)), Vector3(PI * 0.5, PI * 0.25, 0))
			_ring(0.55, 0.035, Vector3(0, 1.5, 0), mint, Vector3(PI * 0.5, PI * 0.25, 0))
			_ball(Vector3.ONE * 0.2, Vector3(0, 1.5, 0), mint)
			for side in [-1.0, 1.0]:
				_rod(Vector3(side * 0.6, 0.7, -side * 0.6), Vector3(side * 0.5, 1.45, -side * 0.5), 0.1, 0.07, _mat(dark))


## Parte que gira da torre, apontada para +X (bloco x).
func _turret(type_id: String, direction: int) -> void:
	_new_model()
	var pivot := Node3D.new()
	pivot.rotation.y = -direction * TAU / TURRET_DIRECTIONS
	model.add_child(pivot)
	var metal := _mat(steel.lightened(0.1))
	var black := _mat(dark)
	var red := _mat(ConstructionArt.COLOR_TOWER, 0.3, 0.35, 0.25)
	match type_id:
		"machine_gun":
			_box(Vector3(0.85, 0.46, 0.8), Vector3(-0.05, 1.18, 0), metal, 0.18, Vector3.ZERO, pivot)
			_box(Vector3(0.6, 0.14, 0.84), Vector3(-0.15, 1.44, 0), red, 0.06, Vector3.ZERO, pivot)
			for z in [-0.22, 0.22]:
				_rod(Vector3(0.3, 1.18, z), Vector3(1.35, 1.18, z), 0.1, 0.09, black, pivot)
				_rod(Vector3(1.2, 1.18, z), Vector3(1.42, 1.18, z), 0.13, 0.13, _mat(gold), pivot)
			_box(Vector3(0.35, 0.3, 0.22), Vector3(-0.1, 1.15, -0.5), _mat(gold), 0.07, Vector3.ZERO, pivot)
		"laser":
			_cyl(0.36, 0.26, 0.7, Vector3(0, 1.25, 0), metal, Vector3.ZERO, 8, pivot)
			_ball(Vector3(0.42, 0.34, 0.42), Vector3(0, 1.75, 0), _mat(Color(0.85, 0.88, 0.95)), pivot)
			_rod(Vector3(0.25, 1.75, 0), Vector3(1.0, 1.75, 0), 0.18, 0.12, black, pivot)
			for x in [0.5, 0.75, 1.0]:
				_ring(0.19, 0.035, Vector3(x, 1.75, 0), _mat(ConstructionArt.COLOR_LASER, 0.0, 0.3, 2.2), Vector3(0, 0, PI * 0.5), pivot)
			_ball(Vector3.ONE * 0.13, Vector3(1.08, 1.75, 0), _mat(Color(0.8, 1.0, 1.0), 0.0, 0.2, 3.0), pivot)
			_ball(Vector3.ONE * 0.1, Vector3(0, 2.12, 0), red, pivot)
		"flamethrower":
			_box(Vector3(0.7, 0.42, 0.6), Vector3(0, 1.15, 0), metal, 0.16, Vector3.ZERO, pivot)
			for z in [-0.45, 0.45]:
				_cyl(0.2, 0.2, 0.75, Vector3(-0.2, 1.28, z), _mat(Color(0.85, 0.3, 0.2), 0.5, 0.35), Vector3(0, 0, PI * 0.5), 20, pivot)
				_ball(Vector3.ONE * 0.2, Vector3(-0.58, 1.28, z), black, pivot)
			_rod(Vector3(0.3, 1.18, 0), Vector3(1.05, 1.18, 0), 0.13, 0.13, black, pivot)
			_rod(Vector3(0.95, 1.18, 0), Vector3(1.28, 1.18, 0), 0.14, 0.26, _mat(gold), pivot)
			_ball(Vector3.ONE * 0.11, Vector3(1.28, 1.18, 0), _mat(ConstructionArt.COLOR_FLAME, 0.0, 0.3, 3.0), pivot)
		"missile_launcher":
			_box(Vector3(0.4, 0.5, 0.45), Vector3(-0.1, 1.1, 0), black, 0.1, Vector3.ZERO, pivot)
			var rack := Node3D.new()
			rack.position = Vector3(-0.05, 1.5, 0)
			rack.rotation.z = deg_to_rad(28)
			pivot.add_child(rack)
			for z in [-0.42, 0.42]:
				_box(Vector3(1.0, 0.56, 0.46), Vector3(0, 0, z), metal, 0.12, Vector3.ZERO, rack)
				for y in [-0.13, 0.13]:
					for dz in [-0.11, 0.11]:
						_cyl(0.085, 0.085, 0.2, Vector3(0.46, y, z + dz), red, Vector3(0, 0, PI * 0.5), 14, rack)
						_cyl(0.085, 0.0, 0.14, Vector3(0.62, y, z + dz), _mat(Color(0.9, 0.9, 0.95)), Vector3(0, 0, -PI * 0.5), 14, rack)


# --- Criaturas ----------------------------------------------------------------------

const CREATURE_SIZE := Vector2i(200, 190)
const CREATURE_ANCHOR := Vector2(100, 138)
const FRAMES := 10
const DIRECTIONS := 8
const TURRET_DIRECTIONS := 16


## Carapaça de inseto: brilho envernizado e textura de pontos.
func _chitin(color: Color, gloss := 0.22) -> StandardMaterial3D:
	var key := "chitin %s %.2f" % [color, gloss]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color * Color(1.15, 1.15, 1.15)
		m.albedo_texture = _grain(false)
		m.normal_enabled = true
		m.normal_texture = _grain(true)
		m.normal_scale = 0.7
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 3.5
		m.metallic = 0.35
		m.roughness = gloss
		m.clearcoat_enabled = true
		m.clearcoat = 0.8
		m.clearcoat_roughness = 0.15
		m.rim_enabled = true
		m.rim = 0.5
		_materials[key] = m
	return _materials[key]


## Pernas em três segmentos com garras, andar em trípode: metade apoia enquanto a outra avança.
func _legs(pairs: int, length: float, spread: float, height: float, thick: float, phase: float, mat: Material) -> void:
	for i in pairs:
		var x := lerpf(length, -length, float(i) / maxf(pairs - 1, 1))
		for side in [-1.0, 1.0]:
			var t := fposmod(phase + (i % 2) * 0.5 + (0.0 if side < 0 else 0.5), 1.0)
			# 60% do ciclo no chão, empurrando para trás; 40% no ar, indo à frente.
			var stride := length * 0.42
			var swing: float
			var lift := 0.0
			if t < 0.6:
				swing = lerpf(stride, -stride, t / 0.6)
			else:
				var u := (t - 0.6) / 0.4
				swing = lerpf(-stride, stride, smoothstep(0.0, 1.0, u))
				lift = sin(u * PI) * height * 0.6
			var splay := (i - (pairs - 1) * 0.5) * -length * 0.35
			var hip := Vector3(x * 0.55, height, side * spread * 0.38)
			var foot := Vector3(x + splay + swing, lift + thick * 0.4, side * spread * 1.08)
			var knee := hip.lerp(foot, 0.42) + Vector3(0, height * 0.75 + lift * 0.3, side * spread * 0.12)
			var ankle := knee.lerp(foot, 0.72) + Vector3(0, -height * 0.05, side * spread * 0.1)
			_rod(hip, knee, thick * 1.05, thick * 0.75, mat)
			_rod(knee, ankle, thick * 0.85, thick * 0.45, mat)
			_rod(ankle, foot, thick * 0.45, thick * 0.3, mat)
			_rod(foot, foot + Vector3(thick * 1.6, -thick * 0.2, side * thick * 0.6), thick * 0.3, 0.002, mat)
			for joint in [hip, knee, ankle]:
				_ball(Vector3.ONE * thick * (0.95 if joint == knee else 0.7), joint, mat)


## Olhos compostos com brilho, antenas e mandíbulas que abrem e fecham.
func _head(at: Vector3, r: float, shell: Material, eye: Color, phase: float, jaw: float, antenna: float) -> void:
	var black := _chitin(Color(0.07, 0.05, 0.06))
	_ball(Vector3(r, r * 0.82, r * 0.92), at, shell)
	for side in [-1.0, 1.0]:
		var eye_at := at + Vector3(r * 0.55, r * 0.28, side * r * 0.66)
		_ball(Vector3(r * 0.36, r * 0.34, r * 0.3), eye_at, _mat(eye.darkened(0.25), 0.6, 0.08, 1.1))
		_ball(Vector3.ONE * r * 0.09, eye_at + Vector3(r * 0.2, r * 0.22, side * r * 0.08), _mat(Color.WHITE, 0.0, 0.1, 2.0))
		if jaw > 0.0:
			var open := 0.55 + 0.45 * sin(phase * TAU + 1.0)
			var root := at + Vector3(r * 0.8, -r * 0.35, side * r * 0.35)
			var bend := root + Vector3(jaw * 0.7, -jaw * 0.08, side * jaw * 0.45 * open)
			_rod(root, bend, jaw * 0.2, jaw * 0.14, black)
			_rod(bend, bend + Vector3(jaw * 0.5, 0, -side * jaw * 0.5), jaw * 0.14, 0.002, black)
		if antenna > 0.0:
			var sway := sin(phase * TAU + side) * antenna * 0.12
			var root := at + Vector3(r * 0.5, r * 0.6, side * r * 0.3)
			var mid := root + Vector3(antenna * 0.35, antenna * 0.55, side * antenna * 0.25)
			_rod(root, mid, 0.012, 0.009, black)
			_rod(mid, mid + Vector3(antenna * 0.55, antenna * 0.05 + sway, side * antenna * 0.3), 0.009, 0.002, black)


## Abdome em anéis sobrepostos, afinando para trás.
func _abdomen(start: Vector3, count: int, step: float, radius: Vector3, taper: float, shell: Material, groove: Material, wave: float) -> void:
	for i in count:
		var k := 1.0 - taper * i / count
		var at := start + Vector3(-step * i, sin(wave * TAU + i * 0.9) * 0.008 * i, 0)
		_ball(radius * k, at, shell)
		_ring(radius.z * k * 0.86, 0.012, at + Vector3(-step * 0.5, 0, 0), groove, Vector3(0, 0, PI * 0.5))


func _wing(root: Vector3, length: float, width: float, side: float, flap: float) -> void:
	var holder := Node3D.new()
	holder.position = root
	holder.rotation = Vector3(side * flap, side * 0.35, -0.12)
	model.add_child(holder)
	_ball(Vector3(length, 0.006, width), Vector3(-length * 0.8, 0, side * width * 0.7), _mat(Color(0.75, 1.0, 0.95, 0.38), 0.3, 0.05), holder)
	var vein := _mat(Color(0.15, 0.25, 0.2))
	for k in [-0.5, 0.0, 0.55]:
		_rod(Vector3.ZERO, Vector3(-length * 1.6, 0.008, side * (width * (0.7 + k))), 0.007, 0.002, vein, holder)


func _creature(data: CreatureData, direction: int, frame: int) -> void:
	_new_model()
	var phase := float(frame) / FRAMES
	var bob := sin(phase * TAU * 2.0) * 0.012
	var base := data.body_color.darkened(0.12)
	var skin := _chitin(base)
	var deep := _chitin(base.darkened(0.62), 0.3)
	var light := _chitin(base.lightened(0.3), 0.18)
	var black := _chitin(Color(0.07, 0.05, 0.06))
	match data.type_id:
		"infiltrator":  # louva-a-deus ligeiro, asas e antenas longas
			_legs(3, 0.24, 0.29, 0.14, 0.022, phase, deep)
			_abdomen(Vector3(-0.06, 0.2 + bob, 0), 5, 0.072, Vector3(0.085, 0.075, 0.09), 0.55, skin, black, phase)
			_ball(Vector3(0.11, 0.07, 0.075), Vector3(0.09, 0.23 + bob, 0), light)
			_rod(Vector3(0.14, 0.23 + bob, 0), Vector3(0.24, 0.3 + bob, 0), 0.035, 0.028, deep)
			_head(Vector3(0.28, 0.31 + bob, 0), 0.075, skin, Color(1.0, 0.85, 0.2), phase, 0.06, 0.24)
			for side in [-1.0, 1.0]:
				_wing(Vector3(0.05, 0.3 + bob, side * 0.04), 0.17, 0.065, side, 0.25 + 0.35 * sin(phase * TAU * 2.0))
		"raider":  # besouro saqueador com pinças
			_legs(3, 0.26, 0.34, 0.13, 0.03, phase, deep)
			for side in [-1.0, 1.0]:
				_ball(Vector3(0.24, 0.15, 0.135), Vector3(-0.12, 0.25 + bob, side * 0.1), skin)
				for k in 4:
					_ball(Vector3.ONE * 0.022, Vector3(-0.28 + k * 0.1, 0.385 + bob - absf(k - 1.5) * 0.02, side * 0.14), black)
			_ball(Vector3(0.26, 0.11, 0.21), Vector3(-0.1, 0.2 + bob, 0), deep)
			_ball(Vector3(0.13, 0.12, 0.17), Vector3(0.14, 0.25 + bob, 0), deep)
			_head(Vector3(0.29, 0.22 + bob, 0), 0.095, light, Color(1.0, 0.75, 0.15), phase, 0.19, 0.14)
		"brute":  # besouro-rinoceronte
			_legs(3, 0.3, 0.4, 0.21, 0.058, phase, deep)
			_abdomen(Vector3(-0.08, 0.4 + bob, 0), 4, 0.1, Vector3(0.2, 0.23, 0.26), 0.4, skin, black, phase)
			_ball(Vector3(0.2, 0.2, 0.23), Vector3(0.18, 0.43 + bob, 0), deep)
			_head(Vector3(0.39, 0.35 + bob, 0), 0.13, deep, Color(1.0, 0.45, 0.1), phase, 0.17, 0.0)
			var horn := _chitin(Color(0.88, 0.80, 0.62), 0.25)
			_rod(Vector3(0.46, 0.42 + bob, 0), Vector3(0.66, 0.6 + bob, 0), 0.065, 0.045, horn)
			_rod(Vector3(0.66, 0.6 + bob, 0), Vector3(0.66, 0.82 + bob, 0), 0.045, 0.003, horn)
			_rod(Vector3(0.24, 0.6 + bob, 0), Vector3(0.42, 0.76 + bob, 0), 0.05, 0.003, horn)
			for side in [-1.0, 1.0]:
				for k in 3:
					_rod(Vector3(0.0 - k * 0.13, 0.58 - k * 0.035 + bob, side * 0.14), Vector3(-0.06 - k * 0.14, 0.7 - k * 0.05 + bob, side * 0.2), 0.03, 0.002, black)
		"armored":  # tatuzinho blindado
			_legs(4, 0.29, 0.34, 0.1, 0.032, phase, deep)
			for i in 6:
				var k := 1.0 - absf(i - 2.3) * 0.085
				var x := 0.24 - i * 0.11
				var y := 0.22 + bob + sin(phase * TAU + i * 0.8) * 0.008
				_ball(Vector3(0.095, 0.21 * k, 0.3 * k), Vector3(x, y, 0), skin)
				_ball(Vector3(0.05, 0.19 * k, 0.28 * k), Vector3(x - 0.055, y - 0.015, 0), deep)
				_ball(Vector3.ONE * 0.022, Vector3(x, y + 0.2 * k, 0), _mat(Color(0.35, 0.85, 1.0), 0.0, 0.3, 1.8))
			_head(Vector3(0.39, 0.19 + bob, 0), 0.1, light, Color(1.0, 0.25, 0.15), phase, 0.08, 0.2)
		"predator":  # vespa caçadora com ferrão
			_legs(3, 0.29, 0.31, 0.2, 0.026, phase, deep)
			var tail := Vector3(-0.2, 0.34 + bob, 0)
			for i in 7:
				var a := i / 6.0
				var at := tail + Vector3(-0.33 * a, sin(a * PI * 0.8) * 0.16 + sin(phase * TAU + a * 3.0) * 0.02 * a, 0)
				_ball(Vector3(0.075, 0.085, 0.095) * (1.0 - absf(a - 0.3) * 0.7), at, skin if i % 2 == 0 else black)
			_rod(Vector3(-0.53, 0.38 + bob, 0), Vector3(-0.68, 0.3 + bob, 0), 0.028, 0.001, light)
			_rod(Vector3(-0.2, 0.34 + bob, 0), Vector3(0.02, 0.32 + bob, 0), 0.028, 0.035, black)
			_ball(Vector3(0.14, 0.11, 0.11), Vector3(0.11, 0.33 + bob, 0), deep)
			_head(Vector3(0.31, 0.36 + bob, 0), 0.105, skin, Color(1.0, 0.2, 0.55), phase, 0.14, 0.22)
			for side in [-1.0, 1.0]:
				_wing(Vector3(0.1, 0.43 + bob, side * 0.05), 0.24, 0.085, side, 0.35 + 0.45 * sin(phase * TAU * 2.0))
				for k in 4:
					_rod(Vector3(0.16 - k * 0.07, 0.43 + bob, side * 0.05), Vector3(0.12 - k * 0.09, 0.53 + bob, side * 0.09), 0.018, 0.001, light)
		_:  # inseto cristalino que se adapta
			_legs(3, 0.24, 0.33, 0.13, 0.028, phase, deep)
			_ball(Vector3(0.22, 0.14, 0.2), Vector3(-0.08, 0.26 + bob, 0), _chitin(base, 0.06))
			_abdomen(Vector3(-0.24, 0.25 + bob, 0), 3, 0.07, Vector3(0.09, 0.085, 0.12), 0.5, skin, black, phase)
			for i in 9:
				var a := TAU * i / 9.0 + 0.3
				var at := Vector3(cos(a) * 0.14 - 0.08, 0.34 + bob, sin(a) * 0.13)
				_crystal(at, 0.14 + (i % 3) * 0.06, 0.038, Vector3(cos(a), 0, sin(a)) * 0.9, _mat(data.body_color.lightened(0.35), 0.4, 0.05, 0.5))
			_ball(Vector3.ONE * 0.075, Vector3(-0.08, 0.43 + bob, 0), _mat(Color(1.0, 0.95, 0.6), 0.0, 0.2, 2.2))
			_head(Vector3(0.19, 0.27 + bob, 0), 0.095, light, Color(0.3, 0.95, 1.0), phase, 0.1, 0.2)
	model.rotation.y = -direction * TAU / DIRECTIONS
	model.scale = Vector3.ONE * (0.75 + data.draw_radius / 22.0)


# --- Cenário ------------------------------------------------------------------------

const PROP_SIZE := Vector2i(230, 260)
const PROP_ANCHOR := Vector2(115, 200)


func _prop(name: String) -> void:
	_new_model()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var rock := _mat(Color(0.25, 0.29, 0.36), 0.1, 0.85)
	var rock_top := _mat(Color(0.36, 0.40, 0.46), 0.1, 0.8)
	if name == "ore_node":
		var ice := _mat(Color(0.2, 0.6, 1.0), 0.3, 0.08, 0.9)
		for i in 6:
			var a := TAU * i / 6.0
			_cyl(0.3, 0.14, 0.25, Vector3(cos(a) * 0.85, 0.1, sin(a) * 0.85), rock, Vector3(0, a, 0), 5)
		_crystal(Vector3.ZERO, 1.35, 0.27, Vector3.ZERO, ice)
		for i in 4:
			var a := TAU * i / 4.0 + 0.6
			_crystal(Vector3(cos(a) * 0.35, 0, sin(a) * 0.35), 0.75, 0.15, Vector3(cos(a), 0, sin(a)) * 0.5, ice)
	elif name == "bio_node":
		_ring(0.85, 0.12, Vector3(0, 0.08, 0), _mat(dark))
		_ring(0.62, 0.05, Vector3(0, 0.1, 0), _mat(Color(0.85, 0.95, 1.0), 0.0, 0.3, 1.4))
		for i in 4:
			var a := TAU * i / 4.0 + PI * 0.25
			_rod(Vector3(cos(a) * 0.85, 0, sin(a) * 0.85), Vector3(cos(a) * 0.55, 0.6, sin(a) * 0.55), 0.1, 0.03, _mat(steel))


## Medalhas de bronze, prata e ouro, com fita e estrela.
func _render_medals() -> void:
	var colors := [Color(0.80, 0.46, 0.22), Color(0.80, 0.84, 0.90), Color(1.0, 0.74, 0.18)]
	var back := Vector3(cos(ELEVATION) * 0.7071068, sin(ELEVATION), cos(ELEVATION) * 0.7071068)
	for n in 3:
		_new_model()
		var face := Node3D.new()
		model.add_child(face)
		face.look_at_from_position(Vector3.ZERO, -back, Vector3.UP)
		var metal := _mat(colors[n], 0.9, 0.22)
		for side in [-1.0, 1.0]:
			_box(Vector3(0.36, 0.9, 0.08), Vector3(side * 0.24, 0.72, -0.12), _mat(Color(0.12, 0.45, 0.75) if n < 2 else Color(0.75, 0.16, 0.2), 0.2, 0.6), 0.02, Vector3(0, 0, side * 0.42), face)
		_cyl(0.66, 0.66, 0.14, Vector3.ZERO, metal, Vector3(PI * 0.5, 0, 0), 48, face)
		_ring(0.62, 0.07, Vector3(0, 0, 0.07), metal, Vector3(PI * 0.5, 0, 0), face)
		_ring(0.44, 0.025, Vector3(0, 0, 0.08), metal, Vector3(PI * 0.5, 0, 0), face)
		for i in 5:
			var a := TAU * i / 5.0 + PI * 0.5
			_rod(Vector3(0, 0, 0.11), Vector3(cos(a) * 0.38, sin(a) * 0.38, 0.11), 0.11, 0.004, _mat(colors[n].lightened(0.35), 0.9, 0.15), face)
		view.size = Vector2i(256, 256)
		camera.size = 2.4
		var target := Vector3(0, 0.22, 0)
		camera.look_at_from_position(target + back * 14.0, target, Vector3.UP)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png(OUT + "medal_%d.png" % (n + 1))


# --- Lote -----------------------------------------------------------------------------

func _render_all() -> void:
	for type_id in ["machine_gun", "laser", "flamethrower", "missile_launcher", "research_center", "matter_converter",
			"space_elevator", "recovery_station", "biomass_producer", "generator", "ore_extractor"]:
		_building(type_id)
		await _shot("building_" + type_id, BUILDING_SIZE, BUILDING_ANCHOR)
	for type_id in ["machine_gun", "laser", "flamethrower", "missile_launcher"]:
		for d in TURRET_DIRECTIONS:
			_turret(type_id, d)
			await _shot("turret_%s_%d" % [type_id, d], BUILDING_SIZE, BUILDING_ANCHOR)
	for type_id in ["infiltrator", "raider", "brute", "armored", "predator", "adaptive"]:
		var data := load("res://data/creatures/%s.tres" % type_id) as CreatureData
		for d in DIRECTIONS:
			for f in FRAMES:
				_creature(data, d, f)
				await _shot("creature_%s_%d_%d" % [type_id, d, f], CREATURE_SIZE, CREATURE_ANCHOR)
	for name in ["ore_node", "bio_node"]:
		_prop(name)
		await _shot("prop_" + name, PROP_SIZE, PROP_ANCHOR)
