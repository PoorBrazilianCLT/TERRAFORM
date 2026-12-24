## Renderiza o terreno do mapa (art/terrain) como imagem de alta resolução, a partir do mesmo
## mapa do jogo. Arte original. Rodar com janela:
##   godot --path . --rendering-method forward_plus -s res://tools/art/render_terrain.gd
extends "res://tools/art/render_sprites.gd"

const MAP := "res://data/map/planet_01_map.tres"
const TERRAIN_OUT := "res://art/terrain/"
## Área do mundo coberta, centrada na grade, e pixels de imagem por pixel do mundo.
const WORLD_SIZE := Vector2(4608, 2592)
const DETAIL := 1.34
const TILES := Vector2i(3, 2)

var config: MapConfig
var layout: PathLayout
var rng := RandomNumberGenerator.new()
var path_cells := {}


func _render_all() -> void:
	DirAccess.make_dir_recursive_absolute(TERRAIN_OUT)
	config = load(MAP)
	layout = PathLayout.create(config)
	rng.seed = 20261224
	for y in config.grid_size.y:
		for x in config.grid_size.x:
			if layout.is_path_cell(Vector2i(x, y)):
				path_cells[Vector2i(x, y)] = true
	for cell in layout.get_outside_path_cells():
		path_cells[cell] = true
	_new_model()
	_ground()
	_vegetation()
	_rocks_and_trees()
	view.msaa_3d = Viewport.MSAA_4X
	await _render_tiles()


## Distância (em blocos) até o caminho; 0 dentro dele.
func _path_distance(p: Vector2) -> float:
	var route := layout.get_route_waypoints()
	var best := INF
	for i in route.size() - 1:
		var a := Vector2(route[i])
		var b := Vector2(route[i + 1])
		var near := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p - near
		best = minf(best, maxf(absf(d.x), absf(d.y)))
	return maxf(best - float(config.path_width) * 0.5, 0.0)


func _inside(p: Vector2, margin := 0.0) -> bool:
	return p.x > -0.5 - margin and p.y > -0.5 - margin and p.x < config.grid_size.x - 0.5 + margin and p.y < config.grid_size.y - 0.5 + margin


func _noise_texture(seed_value: int, frequency: float, normal_strength := 0.0) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = 5
	var image := noise.get_seamless_image(1024, 1024)
	if normal_strength > 0.0:
		image.convert(Image.FORMAT_RF)
		image.bump_map_to_normal_map(normal_strength)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _ground() -> void:
	var mask := Image.create_empty(512, 512, false, Image.FORMAT_RF)
	for y in 512:
		for x in 512:
			var p := Vector2(x, y) / 512.0 * 96.0 - Vector2(32, 32)
			mask.set_pixel(x, y, Color(_path_distance(p), 0, 0))
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D bumps : filter_linear_mipmap, repeat_enable;
uniform sampler2D pebbles : filter_linear_mipmap, repeat_enable;
uniform vec2 grid_size;
varying vec2 g;
void vertex() { g = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
float n(vec2 p) { return clamp((texture(noise, p).r - 0.5) * 2.1 + 0.5, 0.0, 1.0); }
void fragment() {
	float big = n(g * 0.011);
	float mid = n(g * 0.028 + vec2(0.3));
	float fine = n(g * 0.15);
	float grain = n(g * 1.1);
	// Solo: terra escura, musgo verde-azulado, relva e afloramentos de pedra.
	vec3 color = vec3(0.090, 0.070, 0.045) * (0.8 + 0.5 * fine);
	float moss = smoothstep(0.18, 0.52, mid + (fine - 0.5) * 0.35);
	color = mix(color, mix(vec3(0.030, 0.095, 0.052), vec3(0.085, 0.165, 0.050), smoothstep(0.35, 0.68, big)) * (0.55 + 1.0 * grain), moss);
	color = mix(color, vec3(0.028, 0.080, 0.085) * (0.6 + grain), smoothstep(0.60, 0.72, n(g * 0.029 + vec2(0.71))) * moss);
	float stone = smoothstep(0.78, 0.92, n(g * 0.036 + vec2(0.13)) + (fine - 0.5) * 0.3);
	color = mix(color, vec3(0.135, 0.140, 0.150) * (0.55 + 0.9 * grain), stone * 0.85);
	// Caminho: terra batida com pedrinhas, sulcos e borda irregular.
	vec2 wob = vec2(n(g * 0.09 + vec2(0.2)), n(g * 0.09 + vec2(0.6))) - 0.5;
	float d = texture(mask, (g + wob * 1.3 + vec2(32.0)) / 96.0).r + (fine - 0.5) * 0.55 + (grain - 0.5) * 0.25 - 0.06;
	float road = 1.0 - smoothstep(0.0, 0.28, d);
	vec3 soil = mix(vec3(0.215, 0.125, 0.062), vec3(0.310, 0.195, 0.100), smoothstep(0.2, 0.8, n(g * 0.05))) * (0.55 + 0.9 * grain);
	float peb = texture(pebbles, g * 0.55).r;
	soil = mix(soil, vec3(0.30, 0.25, 0.20) * (0.6 + fine), smoothstep(0.72, 0.80, peb));
	float ruts = smoothstep(0.55, 0.75, n(vec2(g.x * 0.09, g.y * 0.09) + vec2(grain * 0.01)));
	soil *= 1.0 - 0.22 * ruts;
	color *= mix(1.0, 0.55, (1.0 - smoothstep(0.0, 0.9, d)) * (1.0 - road));
	color = mix(color, soil, road);
	ALBEDO = color * 0.62;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
	NORMAL_MAP = mix(texture(bumps, g * 0.19).rgb, texture(bumps, g * 0.47).rgb, 0.5);
	NORMAL_MAP_DEPTH = 1.6;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("mask", ImageTexture.create_from_image(mask))
	material.set_shader_parameter("noise", _noise_texture(11, 0.02))
	material.set_shader_parameter("bumps", _noise_texture(12, 0.03, 14.0))
	var cells := FastNoiseLite.new()
	cells.seed = 5
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.frequency = 0.06
	cells.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	var peb := cells.get_seamless_image(1024, 1024)
	peb.generate_mipmaps()
	material.set_shader_parameter("pebbles", ImageTexture.create_from_image(peb))
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	_add(plane, material, Vector3(16, 0, 16))


## Muitas cópias de uma mesma malha, cada uma com posição, giro, tamanho e cor.
func _scatter(mesh: Mesh, mat: Material, transforms: Array, colors: Array) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i])
		multi.set_instance_color(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = mat
	model.add_child(node)


## Tufo de folhas finas.
func _tuft_mesh(blades: int, height: float, width: float, spread: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in blades:
		var a := TAU * i / blades + rng.randf()
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * width
		var base := out * rng.randf_range(0.0, spread)
		var mid := base + out * height * 0.35 + Vector3(0, height * rng.randf_range(0.6, 0.9), 0)
		var tip := mid + out * height * 0.45 + Vector3(0, height * 0.12, 0)
		for p in [base - side, base + side, mid + side * 0.6, base - side, mid + side * 0.6, mid - side * 0.6, mid - side * 0.6, mid + side * 0.6, tip]:
			st.set_normal((out + Vector3.UP * 2.0).normalized())
			st.add_vertex(p)
	return st.commit()


func _leaf_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.75
	m.backlight_enabled = true
	m.backlight = Color(0.10, 0.20, 0.08)
	return m


func _random_point(margin: float) -> Vector2:
	return Vector2(rng.randf_range(-margin, config.grid_size.x + margin), rng.randf_range(-margin, config.grid_size.y + margin))


func _vegetation() -> void:
	var grass := []
	var grass_colors := []
	var patch := FastNoiseLite.new()
	patch.seed = 77
	patch.frequency = 0.09
	for i in 330000:
		var p := _random_point(48.0)
		var density := patch.get_noise_2d(p.x, p.y)
		var inside := _inside(p, 0.5)
		if _path_distance(p) < 0.25 or density < (-0.05 if inside else -0.2):
			continue
		var size := rng.randf_range(0.55, 1.1) * (0.62 if inside else 1.25) * (1.0 + density * 0.6)
		grass.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(p.x, 0, p.y)))
		var hue := patch.get_noise_2d(p.x * 0.4 + 40.0, p.y * 0.4)
		var color := Color(0.07, 0.19, 0.08).lerp(Color(0.19, 0.30, 0.07), clampf(hue * 2.0, 0.0, 1.0))
		color = color.lerp(Color(0.05, 0.19, 0.20), clampf(-hue * 2.0, 0.0, 1.0))
		grass_colors.append(color * rng.randf_range(0.5, 0.95))
	_scatter(_tuft_mesh(9, 0.24, 0.018, 0.09), _leaf_material(), grass, grass_colors)

	# Pedrinhas, também sobre o caminho.
	var stones := []
	var stone_colors := []
	for i in 16000:
		var p := _random_point(46.0)
		var size := pow(rng.randf(), 3.0) * 0.14 + 0.02
		var basis := Basis(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU)
		stones.append(Transform3D(basis.scaled(Vector3(size, size * 0.6, size)), Vector3(p.x, size * 0.2, p.y)))
		var base := Color(0.24, 0.17, 0.11) if _path_distance(p) < 0.1 else Color(0.12, 0.13, 0.14)
		stone_colors.append(base * rng.randf_range(0.6, 1.3))
	var stone_mat := _leaf_material()
	stone_mat.backlight_enabled = false
	_scatter(_rock_mesh(1.0, 3, 8, 5), stone_mat, stones, stone_colors)

	# Flores que brilham, em manchas.
	var glow_mat := StandardMaterial3D.new()
	glow_mat.vertex_color_use_as_albedo = true
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(0.35, 0.55, 0.75)
	glow_mat.emission_energy_multiplier = 0.9
	var bulb := SphereMesh.new()
	bulb.radius = 0.04
	bulb.height = 0.08
	bulb.radial_segments = 8
	bulb.rings = 4
	var flowers := []
	var flower_colors := []
	for i in 90:
		var center := _random_point(18.0)
		if _path_distance(center) < 1.0 or (_inside(center) and i % 3 != 0):
			continue
		var tint: Color = [Color(0.2, 0.9, 1.0), Color(1.0, 0.35, 0.8), Color(0.75, 0.55, 1.0)][i % 3]
		for j in rng.randi_range(4, 12):
			var p := center + Vector2(rng.randfn(0, 0.45), rng.randfn(0, 0.45))
			flowers.append(Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.6, 1.2)), Vector3(p.x, 0.16, p.y)))
			flower_colors.append(tint)
	_scatter(bulb, glow_mat, flowers, flower_colors)


## Rocha irregular: esfera com os vértices empurrados por ruído, em facetas.
func _rock_mesh(rough: float, seed_value: int, segments := 22, rings := 14) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.9
	noise.fractal_octaves = 4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var point := func(i: int, j: int) -> Vector3:
		var theta := PI * j / rings
		var phi := TAU * (i % segments) / segments
		var v := Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi))
		return v * (1.0 + noise.get_noise_3dv(v * 1.6) * rough)
	for j in rings:
		for i in segments:
			var a: Vector3 = point.call(i, j)
			var b: Vector3 = point.call(i + 1, j)
			var c: Vector3 = point.call(i + 1, j + 1)
			var d: Vector3 = point.call(i, j + 1)
			for tri in [[a, b, c], [a, c, d]]:
				var normal: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
				for p in tri:
					st.set_normal(normal)
					st.add_vertex(p)
	return st.commit()


func _rocks_and_trees() -> void:
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.55, 0.52, 0.52)
	rock.albedo_texture = _noise_texture(21, 0.012)
	rock.uv1_triplanar = true
	rock.uv1_scale = Vector3.ONE * 0.55
	rock.normal_enabled = true
	rock.normal_texture = _noise_texture(22, 0.02, 8.0)
	rock.roughness = 0.9
	var meshes := [_rock_mesh(0.75, 31), _rock_mesh(0.9, 32), _rock_mesh(0.6, 33)]
	# Maciços de pedra ao redor da área jogável.
	for i in 620:
		var center := _random_point(44.0)
		if _inside(center, 2.0) or _path_distance(center) < 2.0:
			continue
		for j in rng.randi_range(2, 7):
			var p := center + Vector2(rng.randfn(0, 1.0), rng.randfn(0, 1.0))
			if _inside(p, 1.2) or _path_distance(p) < 1.2:
				continue
			var far := clampf(maxf(maxf(-p.x, p.x - config.grid_size.x), maxf(-p.y, p.y - config.grid_size.y)) / 8.0, 0.25, 1.0)
			var size := rng.randf_range(0.35, 1.1) * far + 0.15
			var node := _add(meshes[j % 3], rock, Vector3(p.x, size * 0.25, p.y), Vector3(0, rng.randf() * TAU, 0))
			node.scale = Vector3(size, size * rng.randf_range(0.6, 1.4), size)
	# Árvores: tronco e copa de muitas folhas.
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.17, 0.12, 0.13)
	bark.roughness = 0.95
	var leaf := _leaf_material()
	var leaves := []
	var leaf_colors := []
	for i in 1500:
		var p := _random_point(46.0)
		if _inside(p, 2.5) or _path_distance(p) < 2.0:
			continue
		var h := rng.randf_range(0.9, 2.2)
		var crown := rng.randf_range(0.6, 1.15)
		_rod(Vector3(p.x, 0, p.y), Vector3(p.x, h, p.y), 0.14, 0.05, bark)
		var tone: Color = [Color(0.04, 0.17, 0.11), Color(0.08, 0.22, 0.08), Color(0.05, 0.14, 0.15), Color(0.13, 0.09, 0.20)][rng.randi() % 4 if rng.randf() < 0.45 else 0]
		var pine := rng.randf() < 0.5
		for k in 420:
			var v := Vector3(rng.randfn(0, 1), rng.randfn(0, 1), rng.randfn(0, 1)).normalized() * pow(rng.randf(), 0.35)
			var at := Vector3(p.x, h, p.y) + v * Vector3(crown, crown * 0.8, crown)
			if pine:
				var t := rng.randf()
				var a := rng.randf() * TAU
				var r := (1.0 - t) * crown * sqrt(rng.randf())
				at = Vector3(p.x + cos(a) * r, h * 0.45 + t * (h * 0.9 + 0.5), p.y + sin(a) * r)
			var basis := Basis(Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5).normalized(), rng.randf() * TAU)
			leaves.append(Transform3D(basis.scaled(Vector3.ONE * rng.randf_range(0.7, 1.3)), at))
			leaf_colors.append(tone * rng.randf_range(0.5, 1.1))
	_scatter(_tuft_mesh(3, 0.16, 0.05, 0.02), leaf, leaves, leaf_colors)
	# Samambaias largas na beira da área jogável.
	var ferns := []
	var fern_colors := []
	for i in 2600:
		var p := _random_point(14.0)
		if _inside(p, 0.8) or _path_distance(p) < 1.0:
			continue
		ferns.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.5)), Vector3(p.x, 0, p.y)))
		fern_colors.append(Color(0.06, 0.20, 0.13) * rng.randf_range(0.5, 1.1) if rng.randf() < 0.85 else Color(0.16, 0.10, 0.28))
	_scatter(_tuft_mesh(9, 0.55, 0.07, 0.04), leaf, ferns, fern_colors)


func _render_tiles() -> void:
	var center := IsoProjection.grid_center_screen(config.grid_size, Vector2(config.tile_size))
	var origin := center - WORLD_SIZE * 0.5
	var tile_world := WORLD_SIZE / Vector2(TILES)
	var size := Vector2i(tile_world * DETAIL)
	var back := Vector3(cos(ELEVATION) * 0.7071068, sin(ELEVATION), cos(ELEVATION) * 0.7071068)
	view.size = size
	view.transparent_bg = false
	camera.size = tile_world.y / (PPU * 0.5)
	camera.far = 400.0
	for y in TILES.y:
		for x in TILES.x:
			var mid := origin + tile_world * (Vector2(x, y) + Vector2(0.5, 0.5))
			var grid := IsoProjection.screen_to_grid_f(mid, Vector2(config.tile_size))
			var target := Vector3(grid.x, 0, grid.y)
			camera.look_at_from_position(target + back * 90.0, target, Vector3.UP)
			for i in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			var image := view.get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			image.save_png(TERRAIN_OUT + "terrain_%d_%d.png" % [x, y])


func _setup() -> void:
	super()
	for child in view.get_children():
		if child is DirectionalLight3D and child.shadow_enabled:
			child.directional_shadow_max_distance = 200.0
			child.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			child.light_energy = 1.45
	for child in view.get_children():
		if child is WorldEnvironment:
			child.environment.ambient_light_energy = 0.45
			child.environment.adjustment_enabled = true
			child.environment.adjustment_saturation = 0.92
			child.environment.adjustment_contrast = 1.08
	RenderingServer.directional_shadow_atlas_set_size(8192, false)
