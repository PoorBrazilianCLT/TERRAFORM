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
	await _render_all()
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
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[key] = m
	return _materials[key]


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
	pivot.rotation.y = -direction * PI * 0.25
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

const CREATURE_SIZE := Vector2i(150, 140)
const CREATURE_ANCHOR := Vector2(75, 104)
const FRAMES := 6


## Pernas articuladas com passo alternado. phase de 0 a 1.
func _legs(pairs: int, length: float, spread: float, height: float, thick: float, phase: float, mat: Material) -> void:
	for i in pairs:
		var x := lerpf(length, -length, float(i) / maxf(pairs - 1, 1))
		for side in [-1.0, 1.0]:
			var t := phase * TAU + i * PI + (0.0 if side < 0 else PI)
			var swing := cos(t) * length * 0.35
			var lift := maxf(sin(t), 0.0) * height * 0.45
			var hip := Vector3(x * 0.7, height, side * spread * 0.45)
			var foot := Vector3(x + swing, lift + thick * 0.5, side * spread)
			var knee := hip.lerp(foot, 0.5) + Vector3(0, height * 0.55, side * spread * 0.15)
			_rod(hip, knee, thick, thick * 0.8, mat)
			_rod(knee, foot, thick * 0.8, thick * 0.3, mat)
			_ball(Vector3.ONE * thick * 0.95, knee, mat)


func _eyes(x: float, y: float, z: float, r: float, color: Color) -> void:
	for side in [-1.0, 1.0]:
		_ball(Vector3.ONE * r, Vector3(x, y, side * z), _mat(color, 0.0, 0.2, 2.5))


func _creature(data: CreatureData, direction: int, frame: int) -> void:
	_new_model()
	var phase := float(frame) / FRAMES
	var bob := absf(sin(phase * TAU)) * 0.02
	var skin := _mat(data.body_color, 0.25, 0.4)
	var deep := _mat(data.body_color.darkened(0.55), 0.3, 0.5)
	var light := _mat(data.body_color.lightened(0.35), 0.2, 0.35)
	match data.type_id:
		"infiltrator":
			_legs(3, 0.24, 0.26, 0.13, 0.028, phase, deep)
			_ball(Vector3(0.22, 0.09, 0.1), Vector3(-0.1, 0.19 + bob, 0), skin)
			_ball(Vector3(0.1, 0.08, 0.09), Vector3(0.12, 0.22 + bob, 0), light)
			_ball(Vector3(0.09, 0.08, 0.09), Vector3(0.26, 0.25 + bob, 0), skin)
			for side in [-1.0, 1.0]:
				_rod(Vector3(0.3, 0.3, side * 0.04), Vector3(0.46, 0.48 + sin(phase * TAU) * 0.03, side * 0.16), 0.014, 0.006, deep)
				_ball(Vector3(0.14, 0.012, 0.07), Vector3(-0.12, 0.29 + bob, side * 0.09), _mat(Color(0.7, 1.0, 0.9, 0.55), 0.2, 0.1))
			_eyes(0.33, 0.27 + bob, 0.05, 0.028, Color(1.0, 0.95, 0.4))
		"raider":
			_legs(3, 0.25, 0.32, 0.12, 0.035, phase, deep)
			_ball(Vector3(0.28, 0.2, 0.24), Vector3(-0.06, 0.23 + bob, 0), skin)
			_ball(Vector3(0.24, 0.06, 0.025), Vector3(-0.06, 0.43 + bob, 0), deep)
			_ball(Vector3(0.13, 0.11, 0.13), Vector3(0.22, 0.2 + bob, 0), deep)
			for side in [-1.0, 1.0]:
				var claw := Vector3(0.48, 0.17 + sin(phase * TAU + side) * 0.03, side * 0.16)
				_rod(Vector3(0.24, 0.18, side * 0.14), claw, 0.045, 0.035, skin)
				_rod(claw, claw + Vector3(0.14, 0.02, -side * 0.09), 0.04, 0.004, light)
				_rod(claw, claw + Vector3(0.12, -0.02, side * 0.02), 0.03, 0.004, light)
			_eyes(0.33, 0.27 + bob, 0.06, 0.032, Color(1.0, 0.9, 0.3))
		"brute":
			_legs(2, 0.27, 0.34, 0.2, 0.08, phase, deep)
			_ball(Vector3(0.34, 0.27, 0.27), Vector3(-0.05, 0.4 + bob, 0), skin)
			_ball(Vector3(0.24, 0.22, 0.25), Vector3(0.14, 0.5 + bob, 0), skin)
			_ball(Vector3(0.15, 0.14, 0.15), Vector3(0.38, 0.4 + bob, 0), deep)
			for side in [-1.0, 1.0]:
				_rod(Vector3(0.4, 0.5, side * 0.11), Vector3(0.52, 0.72, side * 0.25), 0.055, 0.004, _mat(Color(0.95, 0.9, 0.75), 0.1, 0.4))
				_rod(Vector3(0.47, 0.36, side * 0.08), Vector3(0.6, 0.3, side * 0.1), 0.035, 0.004, _mat(Color(0.95, 0.9, 0.75)))
			for i in 4:
				_rod(Vector3(0.12 - i * 0.14, 0.64 - i * 0.04 + bob, 0), Vector3(0.05 - i * 0.16, 0.84 - i * 0.06 + bob, 0), 0.05, 0.004, deep)
			_eyes(0.5, 0.45 + bob, 0.07, 0.033, Color(1.0, 0.5, 0.2))
		"armored":
			_legs(3, 0.27, 0.33, 0.1, 0.045, phase, deep)
			_ball(Vector3(0.34, 0.12, 0.26), Vector3(0, 0.17 + bob, 0), deep)
			for i in 3:
				var x := 0.18 - i * 0.2
				_ball(Vector3(0.17, 0.2 - absf(i - 1) * 0.02, 0.29 - absf(i - 1) * 0.02), Vector3(x, 0.24 + bob, 0), skin)
				_ball(Vector3(0.03, 0.03, 0.03), Vector3(x, 0.45 + bob, 0), _mat(Color(0.4, 0.9, 1.0), 0.0, 0.3, 2.0))
			_ball(Vector3(0.12, 0.1, 0.13), Vector3(0.38, 0.19 + bob, 0), light)
			_rod(Vector3(0.44, 0.24, 0), Vector3(0.55, 0.36, 0), 0.04, 0.004, light)
			_eyes(0.47, 0.22 + bob, 0.06, 0.026, Color(1.0, 0.35, 0.25))
		"predator":
			_legs(2, 0.3, 0.27, 0.19, 0.038, phase, deep)
			_ball(Vector3(0.33, 0.12, 0.13), Vector3(-0.04, 0.29 + bob, 0), skin)
			_ball(Vector3(0.18, 0.1, 0.11), Vector3(0.28, 0.34 + bob, 0), skin)
			_rod(Vector3(0.38, 0.33, 0), Vector3(0.62, 0.27, 0), 0.075, 0.015, deep)
			var tail := Vector3(-0.55, 0.42 + sin(phase * TAU) * 0.08, 0)
			_rod(Vector3(-0.3, 0.3, 0), tail, 0.06, 0.02, skin)
			_rod(tail, tail + Vector3(-0.05, 0.2, 0), 0.03, 0.002, light)
			for i in 5:
				_rod(Vector3(0.16 - i * 0.11, 0.38 + bob, 0), Vector3(0.08 - i * 0.12, 0.56 - i * 0.015 + bob, 0), 0.035, 0.002, light)
			_eyes(0.42, 0.39 + bob, 0.07, 0.03, Color(1.0, 0.3, 0.6))
		_:
			_legs(3, 0.22, 0.3, 0.12, 0.032, phase, deep)
			_ball(Vector3(0.24, 0.19, 0.22), Vector3(0, 0.27 + bob, 0), _mat(data.body_color, 0.5, 0.12, 0.2))
			for i in 7:
				var a := TAU * i / 7.0 + 0.3
				var at := Vector3(cos(a) * 0.17, 0.36 + bob, sin(a) * 0.16)
				_crystal(at, 0.2 + (i % 3) * 0.05, 0.05, Vector3(cos(a), 0, sin(a)) * 0.8, light)
			_ball(Vector3.ONE * 0.09, Vector3(0, 0.47 + bob, 0), _mat(Color(1.0, 0.95, 0.6), 0.0, 0.2, 2.2))
			_eyes(0.22, 0.3 + bob, 0.06, 0.03, Color(0.6, 1.0, 1.0))
	model.rotation.y = -direction * PI * 0.5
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
	var leaf := _mat(Color(0.07, 0.36, 0.25), 0.0, 0.6)
	var leaf2 := _mat(Color(0.13, 0.50, 0.30), 0.0, 0.55)
	var trunk := _mat(Color(0.22, 0.16, 0.24), 0.0, 0.8)
	var cyan := _mat(Color(0.25, 0.9, 1.0), 0.2, 0.15, 1.4)
	var pink := _mat(Color(0.95, 0.35, 0.8), 0.2, 0.3, 1.0)
	if name.begins_with("rock"):
		for i in (3 if name == "rock_c" else 5):
			var at := Vector3(rng.randf_range(-0.45, 0.45), 0, rng.randf_range(-0.45, 0.45))
			var r := rng.randf_range(0.2, 0.55)
			var h := rng.randf_range(0.3, 1.2 if name == "rock_b" else 0.75)
			_cyl(r, r * 0.35, h, at + Vector3(0, h * 0.4, 0), rock if i % 2 == 0 else rock_top, Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)), 5 + i % 3)
		if name == "rock_b":
			_crystal(Vector3(0.3, 0.2, 0.35), 0.55, 0.1, Vector3(0.3, 0, 0.2), cyan)
	elif name.begins_with("tree"):
		var h := 1.15 if name == "tree_a" else 0.85
		_rod(Vector3.ZERO, Vector3(0.08, h, 0), 0.13, 0.06, trunk)
		if name == "tree_a":
			for i in 4:
				var y := 0.55 + i * 0.3
				_cyl(0.62 - i * 0.12, 0.04, 0.55, Vector3(0.05, y + 0.2, 0), leaf if i % 2 == 0 else leaf2, Vector3(0, i * 0.8, 0), 7)
			_ball(Vector3.ONE * 0.08, Vector3(0.05, 1.95, 0), cyan)
		else:
			for i in 8:
				var a := TAU * i / 8.0
				var tip := Vector3(cos(a) * 0.55, h + rng.randf_range(-0.15, 0.25), sin(a) * 0.55)
				_ball(Vector3(0.28, 0.16, 0.28), tip.lerp(Vector3(0, h + 0.15, 0), 0.4), leaf if i % 2 == 0 else leaf2)
				if i % 3 == 0:
					_ball(Vector3.ONE * 0.08, tip + Vector3(0, -0.05, 0), pink)
			_ball(Vector3(0.36, 0.3, 0.36), Vector3(0.05, h + 0.25, 0), leaf2)
	elif name.begins_with("fern"):
		for i in 11:
			var a := TAU * i / 11.0 + rng.randf() * 0.4
			var reach := rng.randf_range(0.3, 0.55)
			var mid := Vector3(cos(a) * reach * 0.5, rng.randf_range(0.3, 0.55), sin(a) * reach * 0.5)
			var tip := Vector3(cos(a) * reach, mid.y * 0.6, sin(a) * reach)
			var mat := (leaf2 if i % 2 == 0 else leaf) if name == "fern_a" else (_mat(Color(0.30, 0.20, 0.55), 0.0, 0.5) if i % 2 == 0 else _mat(Color(0.20, 0.35, 0.55), 0.0, 0.5))
			_rod(Vector3.ZERO, mid, 0.035, 0.07, mat)
			_rod(mid, tip, 0.07, 0.002, mat)
		if name == "fern_b":
			_ball(Vector3.ONE * 0.11, Vector3(0, 0.38, 0), pink)
	elif name == "mushroom":
		for i in 5:
			var at := Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
			var h := rng.randf_range(0.2, 0.55)
			_rod(at, at + Vector3(0, h, 0), 0.05, 0.035, _mat(Color(0.75, 0.82, 0.9), 0.0, 0.6))
			_ball(Vector3(h * 0.38, h * 0.2, h * 0.38), at + Vector3(0, h, 0), cyan if i % 2 == 0 else pink)
	elif name == "crystal":
		for i in 6:
			var at := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
			_crystal(at, rng.randf_range(0.35, 1.0), rng.randf_range(0.07, 0.15), at * 1.2, cyan)
	elif name == "ore_node":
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


# --- Lote -----------------------------------------------------------------------------

func _render_all() -> void:
	for type_id in ["machine_gun", "laser", "flamethrower", "missile_launcher", "research_center", "matter_converter",
			"space_elevator", "recovery_station", "biomass_producer", "generator", "ore_extractor"]:
		_building(type_id)
		await _shot("building_" + type_id, BUILDING_SIZE, BUILDING_ANCHOR)
	for type_id in ["machine_gun", "laser", "flamethrower", "missile_launcher"]:
		for d in 8:
			_turret(type_id, d)
			await _shot("turret_%s_%d" % [type_id, d], BUILDING_SIZE, BUILDING_ANCHOR)
	for type_id in ["infiltrator", "raider", "brute", "armored", "predator", "adaptive"]:
		var data := load("res://data/creatures/%s.tres" % type_id) as CreatureData
		for d in 4:
			for f in FRAMES:
				_creature(data, d, f)
				await _shot("creature_%s_%d_%d" % [type_id, d, f], CREATURE_SIZE, CREATURE_ANCHOR)
	for name in ["rock_a", "rock_b", "rock_c", "tree_a", "tree_b", "fern_a", "fern_b", "mushroom", "crystal", "ore_node", "bio_node"]:
		_prop(name)
		await _shot("prop_" + name, PROP_SIZE, PROP_ANCHOR)
