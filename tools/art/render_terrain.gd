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
uniform sampler2D moss_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D gravel_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_n : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec2 g;
void vertex() { g = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
float n(vec2 p) { return clamp((texture(noise, p).r - 0.5) * 2.1 + 0.5, 0.0, 1.0); }
// Duas amostras giradas, alternadas por ruído, para a repetição não aparecer.
vec2 turned(vec2 uv) { return vec2(uv.x * 0.8 - uv.y * 0.6, uv.x * 0.6 + uv.y * 0.8) * 0.71 + vec2(0.37, 0.11); }
vec3 mixed(sampler2D t, vec2 uv, float k) { return mix(texture(t, uv).rgb, texture(t, turned(uv)).rgb, k); }
vec3 bump(sampler2D t, vec2 uv, float k) { return mix(texture(t, uv).rgb, texture(t, turned(uv)).rgb, k); }
void fragment() {
	float big = n(g * 0.006);
	float mid = n(g * 0.014 + vec2(0.3));
	float fine = n(g * 0.16);
	float k = smoothstep(0.35, 0.65, n(g * 0.055 + vec2(0.8, 0.1)));
	vec2 uv = g * 0.19;
	// Base: terra com musgo; manchas de musgo fechado, relva e cascalho.
	vec3 color = mixed(soil_c, uv, k) * vec3(0.62, 0.60, 0.55);
	vec3 normal = bump(soil_n, uv, k);
	float grass = smoothstep(0.25, 0.75, mid + (fine - 0.5) * 0.3);
	color = mix(color, mixed(grass_c, uv * 1.15, k) * vec3(0.62, 0.72, 0.60), grass);
	normal = mix(normal, bump(grass_n, uv * 1.15, k), grass);
	float moss = smoothstep(0.42, 0.85, big + (fine - 0.5) * 0.25);
	color = mix(color, mixed(moss_c, uv * 0.85, k) * vec3(0.42, 0.56, 0.50), moss);
	normal = mix(normal, bump(moss_n, uv * 0.85, k), moss);
	float gravel = smoothstep(0.93, 1.0, n(g * 0.02 + vec2(0.13)) + (fine - 0.5) * 0.15) * 0.7;
	color = mix(color, mixed(gravel_c, uv * 1.3, k) * vec3(0.28, 0.27, 0.25), gravel);
	normal = mix(normal, bump(gravel_n, uv * 1.3, k), gravel);
	// Caminho de terra batida, com borda irregular, sulcos e pedriscos.
	vec2 wob = vec2(n(g * 0.09 + vec2(0.2)), n(g * 0.09 + vec2(0.6))) - 0.5;
	float d = texture(mask, (g + wob * 1.2 + vec2(32.0)) / 96.0).r + (fine - 0.5) * 0.5 - 0.06;
	float road = 1.0 - smoothstep(0.0, 0.42, d);
	vec3 earth = mixed(road_c, uv * 1.1, k) * mix(vec3(0.82, 0.66, 0.50), vec3(1.0, 0.82, 0.62), n(g * 0.02));
	float pebbles = smoothstep(0.55, 0.95, n(g * 0.04 + vec2(0.45)));
	earth = mix(earth, mixed(gravel_c, uv * 1.6, k) * vec3(0.40, 0.32, 0.25), pebbles * 0.45);
	float ruts = smoothstep(0.55, 0.8, n(g * 0.085));
	earth *= 1.0 - 0.22 * ruts;
	color *= mix(1.0, 0.68, (1.0 - smoothstep(0.0, 1.0, d)) * (1.0 - road));
	color = mix(color, earth, road);
	normal = mix(normal, bump(road_n, uv * 1.1, k), road);
	ALBEDO = color * (0.86 + 0.28 * n(g * 0.021 + vec2(0.55)));
	ROUGHNESS = 0.93;
	SPECULAR = 0.2;
	NORMAL_MAP = normal;
	NORMAL_MAP_DEPTH = 1.5;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("mask", ImageTexture.create_from_image(mask))
	material.set_shader_parameter("noise", _noise_texture(11, 0.02))
	for layer in [["moss", "Moss002"], ["soil", "Ground037"], ["road", "Ground103"], ["grass", "Grass004"], ["gravel", "Gravel023"]]:
		material.set_shader_parameter(layer[0] + "_c", _photo(layer[1], "color"))
		material.set_shader_parameter(layer[0] + "_n", _photo(layer[1], "normalgl"))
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


## Imagem de um recorte: cor da foto com a transparência do mapa de opacidade.
func _cutout(set_name: String) -> Image:
	var color := Image.load_from_file(ProjectSettings.globalize_path(TEXTURES + set_name + "/color.jpg"))
	var alpha := Image.load_from_file(ProjectSettings.globalize_path(TEXTURES + set_name + "/opacity.jpg"))
	color.convert(Image.FORMAT_RGBA8)
	alpha.convert(Image.FORMAT_L8)
	for y in color.get_height():
		for x in color.get_width():
			var c := color.get_pixel(x, y)
			c.a = alpha.get_pixel(x, y).r
			color.set_pixel(x, y, c)
	return color


## Separa cada folha (ou lâmina) do recorte, pelas áreas não transparentes.
func _pieces(image: Image, limit: int) -> Array[Image]:
	var bits := BitMap.new()
	bits.create_from_image_alpha(image, 0.5)
	var found: Array[Image] = []
	for polygon in bits.opaque_to_polygons(Rect2i(Vector2i.ZERO, image.get_size()), 4.0):
		var box := Rect2(polygon[0], Vector2.ZERO)
		for point in polygon:
			box = box.expand(point)
		if box.get_area() > 1500.0 and found.size() < limit:
			found.append(image.get_region(Rect2i(box)))
	return found


## Ramo (muitas folhas sobrepostas) ou moita de capim, montados a partir das fotos.
func _cluster(pieces: Array[Image], count: int, size: float, fan: bool) -> ImageTexture:
	const S := 512
	var canvas := Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
	for i in count:
		var piece: Image = pieces[rng.randi() % pieces.size()].duplicate()
		var scale := size * rng.randf_range(0.75, 1.15) * S / float(maxi(piece.get_width(), piece.get_height()))
		piece.resize(maxi(int(piece.get_width() * scale), 2), maxi(int(piece.get_height() * scale), 2), Image.INTERPOLATE_LANCZOS)
		if rng.randf() < 0.5:
			piece.flip_x()
		var at: Vector2
		if fan:
			# Lâminas saindo de baixo, em leque.
			at = Vector2(S * 0.5 + rng.randfn(0, S * 0.14) - piece.get_width() * 0.5, S - piece.get_height())
		else:
			if rng.randf() < 0.5:
				piece.rotate_90(CLOCKWISE if rng.randf() < 0.5 else COUNTERCLOCKWISE)
			elif rng.randf() < 0.5:
				piece.flip_y()
			var spot := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * S * 0.36
			at = Vector2(S, S) * 0.5 + spot - Vector2(piece.get_size()) * 0.5
		# Folhas de baixo mais escuras, para dar volume.
		var shade := lerpf(0.55, 1.1, float(i) / count)
		piece.adjust_bcs(shade, 1.0, 1.0)
		canvas.blend_rect(piece, Rect2i(Vector2i.ZERO, piece.get_size()), Vector2i(at))
	canvas.fix_alpha_edges()
	canvas.generate_mipmaps()
	return ImageTexture.create_from_image(canvas)


func _card_material(texture: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.45
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.8
	m.backlight_enabled = true
	m.backlight = Color(0.22, 0.30, 0.12)
	return m


## Cartões cruzados (ou deitados) que recebem a imagem de um ramo ou de uma moita.
func _cards(planes: int, size: float, upright: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in planes:
		var turn := Basis(Vector3.UP, PI * i / planes + 0.3)
		var side := turn * Vector3(size * 0.5, 0, 0)
		var up := Vector3(0, size, 0) if upright else turn * Vector3(0, size * 0.25, size)
		var base := Vector3.ZERO if upright else -up * 0.5
		var corners := [[base - side, Vector2(0, 1)], [base + side, Vector2(1, 1)], [base + side + up, Vector2(1, 0)], [base - side + up, Vector2(0, 0)]]
		for index in [0, 1, 2, 0, 2, 3]:
			st.set_uv(corners[index][1])
			st.set_normal((Vector3.UP * 2.0 + turn * Vector3(0, 0, 1)).normalized())
			st.add_vertex(corners[index][0])
	return st.commit()


func _random_point(margin: float) -> Vector2:
	return Vector2(rng.randf_range(-margin, config.grid_size.x + margin), rng.randf_range(-margin, config.grid_size.y + margin))


var _grass_cards: Array[StandardMaterial3D] = []
var _leaf_cards: Array[StandardMaterial3D] = []
var _blade_count := 1


## Lâminas de capim lado a lado numa só imagem.
func _blade_atlas(blades: Array[Image]) -> ImageTexture:
	var atlas := Image.create_empty(64 * blades.size(), 512, false, Image.FORMAT_RGBA8)
	for i in blades.size():
		var blade: Image = blades[i].duplicate()
		blade.resize(clampi(int(blade.get_width() * 512.0 / blade.get_height()), 8, 60), 512, Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(blade, Rect2i(Vector2i.ZERO, blade.get_size()), Vector2i(64 * i + (64 - blade.get_width()) / 2, 0))
	atlas.fix_alpha_edges()
	atlas.generate_mipmaps()
	return ImageTexture.create_from_image(atlas)


## Moita: lâminas curvas saindo do mesmo pé, cada uma com um trecho do atlas.
func _clump(blades: int, atlas_count: int, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in blades:
		var a := TAU * i / blades + rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * height * 0.09
		var h := height * rng.randf_range(0.6, 1.15)
		var bend := rng.randf_range(0.25, 0.75)
		var base := out * rng.randf_range(0.0, 0.08)
		var points := [base, base + out * h * bend * 0.3 + Vector3.UP * h * 0.65, base + out * h * bend + Vector3.UP * h * (1.0 - bend * 0.45)]
		var u := float(rng.randi() % atlas_count) / atlas_count
		for k in 2:
			var v0 := 1.0 - k * 0.5
			var v1 := v0 - 0.5
			var quad := [[points[k] - side, Vector2(u, v0)], [points[k] + side, Vector2(u + 1.0 / atlas_count, v0)],
				[points[k + 1] + side, Vector2(u + 1.0 / atlas_count, v1)], [points[k + 1] - side, Vector2(u, v1)]]
			for index in [0, 1, 2, 0, 2, 3]:
				st.set_uv(quad[index][1])
				st.set_normal((out * 0.4 + Vector3.UP).normalized())
				st.add_vertex(quad[index][0])
	return st.commit()


func _build_cards() -> void:
	var blades := _pieces(_cutout("Foliage001"), 12)
	var round_leaves := _pieces(_cutout("LeafSet026"), 8)
	var maple := _pieces(_cutout("LeafSet010"), 8)
	print("recortes: ", blades.size(), " ", round_leaves.size(), " ", maple.size())
	_blade_count = blades.size()
	var atlas := _card_material(_blade_atlas(blades))
	atlas.alpha_scissor_threshold = 0.3
	_grass_cards.append(atlas)
	_leaf_cards.append(_card_material(_cluster(round_leaves, 120, 0.2, false)))
	_leaf_cards.append(_card_material(_cluster(maple, 110, 0.22, false)))
	_leaf_cards.append(_card_material(_cluster(round_leaves, 90, 0.26, false)))


func _place(at: Vector2, height: float, size: float, lean := 0.0) -> Transform3D:
	var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-lean, lean))
	return Transform3D(basis.scaled(Vector3.ONE * size), Vector3(at.x, height, at.y))


func _vegetation() -> void:
	_build_cards()
	var patch := FastNoiseLite.new()
	patch.seed = 77
	patch.frequency = 0.09
	# Capim em moitas, denso fora da área de construção e ralo dentro dela.
	var tufts := [[], [], []]
	var colors := [[], [], []]
	for i in 110000:
		var p := _random_point(48.0)
		var density := patch.get_noise_2d(p.x, p.y)
		var inside := _inside(p, 0.5)
		if _path_distance(p) < 0.3 or density < (0.02 if inside else -0.2):
			continue
		var size := rng.randf_range(0.6, 1.15) * (0.55 if inside else 1.15) * (1.0 + density * 0.7)
		var kind := rng.randi() % 3
		tufts[kind].append(_place(p, -0.02, size, 0.15))
		var hue := patch.get_noise_2d(p.x * 0.4 + 40.0, p.y * 0.4)
		var color := Color(0.80, 0.95, 0.80).lerp(Color(1.15, 1.10, 0.70), clampf(hue * 2.0, 0.0, 1.0))
		color = color.lerp(Color(0.55, 0.85, 1.05), clampf(-hue * 2.0, 0.0, 1.0))
		colors[kind].append(color * rng.randf_range(0.75, 1.15))
	for kind in 3:
		_scatter(_clump(22, _blade_count, 0.42), _grass_cards[0], tufts[kind], colors[kind])

	# Arbustos e folhas caídas.
	var bushes := [[], [], []]
	var bush_colors := [[], [], []]
	for i in 8000:
		var p := _random_point(46.0)
		if (_inside(p, 0.6) and i % 9 != 0) or _path_distance(p) < 0.9:
			continue
		var kind := rng.randi() % 3
		bushes[kind].append(_place(p, rng.randf_range(0.1, 0.25), rng.randf_range(0.25, 0.5) if _inside(p) else rng.randf_range(0.5, 1.2), 0.25))
		bush_colors[kind].append(Color(0.45, 0.60, 0.48) * rng.randf_range(0.6, 1.2) if rng.randf() < 0.88 else Color(0.85, 0.55, 1.10))
	for kind in 3:
		_scatter(_cards(4, 0.8, false), _leaf_cards[kind], bushes[kind], bush_colors[kind])

	# Pedrinhas com textura de rocha, também sobre o caminho.
	var stones := []
	var stone_colors := []
	for i in 7000:
		var p := _random_point(46.0)
		var size := pow(rng.randf(), 3.0) * 0.16 + 0.025
		var basis := Basis(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU)
		stones.append(Transform3D(basis.scaled(Vector3(size, size * 0.6, size)), Vector3(p.x, size * 0.15, p.y)))
		var base := Color(1.0, 0.80, 0.60) if _path_distance(p) < 0.1 else Color(0.75, 0.78, 0.82)
		stone_colors.append(base * rng.randf_range(0.5, 1.0))
	var stone_mat: StandardMaterial3D = _pbr("Rock058", Color.WHITE, 1.4, 0.0).duplicate()
	stone_mat.vertex_color_use_as_albedo = true
	_scatter(_rock_mesh(0.8, 3, 10, 7), stone_mat, stones, stone_colors)

	# Flores que brilham, em manchas.
	var glow_mat := StandardMaterial3D.new()
	glow_mat.vertex_color_use_as_albedo = true
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(0.35, 0.55, 0.75)
	glow_mat.emission_energy_multiplier = 0.9
	var bulb := SphereMesh.new()
	bulb.radius = 0.035
	bulb.height = 0.07
	bulb.radial_segments = 8
	bulb.rings = 4
	var flowers := []
	var flower_colors := []
	for i in 110:
		var center := _random_point(18.0)
		if _path_distance(center) < 1.0 or (_inside(center) and i % 3 != 0):
			continue
		var tint: Color = [Color(0.2, 0.9, 1.0), Color(1.0, 0.35, 0.8), Color(0.75, 0.55, 1.0)][i % 3]
		for j in rng.randi_range(3, 9):
			var p := center + Vector2(rng.randfn(0, 0.4), rng.randfn(0, 0.4))
			flowers.append(_place(p, 0.2, rng.randf_range(0.6, 1.2)))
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
	var meshes := [_rock_mesh(0.45, 31, 40, 26), _rock_mesh(0.55, 32, 40, 26), _rock_mesh(0.38, 33, 40, 26)]
	var rocks := [_pbr("Rock058", Color(0.72, 0.70, 0.66), 0.8, 0.0), _pbr("Rock058", Color(0.55, 0.53, 0.50), 0.5, 0.0)]
	var mossy := _pbr("Moss002", Color(0.75, 0.95, 0.85), 1.1, 0.0)
	for i in 620:
		var center := _random_point(44.0)
		if _inside(center, 2.0) or _path_distance(center) < 2.0:
			continue
		var material: StandardMaterial3D = rocks[rng.randi() % 2]
		for j in rng.randi_range(2, 6):
			var p := center + Vector2(rng.randfn(0, 0.9), rng.randfn(0, 0.9))
			if _inside(p, 1.2) or _path_distance(p) < 1.2:
				continue
			var far := clampf(maxf(maxf(-p.x, p.x - config.grid_size.x), maxf(-p.y, p.y - config.grid_size.y)) / 8.0, 0.25, 1.0)
			var size := rng.randf_range(0.3, 1.15) * far + 0.15
			var turn := Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
			var node := _add(meshes[j % 3], material, Vector3(p.x, size * 0.2, p.y), turn)
			node.scale = Vector3(size, size * rng.randf_range(0.55, 1.1), size * rng.randf_range(0.8, 1.2))
			if rng.randf() < 0.45:
				# Capa de musgo no topo.
				var cap := _add(meshes[j % 3], mossy, Vector3(p.x, size * 0.2 + node.scale.y * 0.22, p.y), turn)
				cap.scale = node.scale * Vector3(0.86, 0.82, 0.86)
	# Árvores: tronco com casca e copa de ramos fotografados.
	var bark := _pbr("Bark012", Color(0.75, 0.68, 0.62), 1.3, 0.0)
	var leaves := [[], [], []]
	var leaf_colors := [[], [], []]
	for i in 1500:
		var p := _random_point(46.0)
		if _inside(p, 2.5) or _path_distance(p) < 2.0:
			continue
		var h := rng.randf_range(0.9, 2.2)
		var crown := rng.randf_range(0.65, 1.25)
		_rod(Vector3(p.x, 0, p.y), Vector3(p.x + rng.randf_range(-0.1, 0.1), h, p.y), 0.13, 0.05, bark)
		var kind := rng.randi() % 3
		var roll := rng.randf()
		var tone := Color(0.40, 0.56, 0.46)
		if roll < 0.18:
			tone = Color(0.62, 0.66, 0.36)
		elif roll < 0.34:
			tone = Color(0.28, 0.50, 0.56)
		elif roll < 0.44:
			tone = Color(0.55, 0.36, 0.66)
		for k in 42:
			var v := Vector3(rng.randfn(0, 1), rng.randfn(0, 1), rng.randfn(0, 1)).normalized() * pow(rng.randf(), 0.4)
			var at := Vector3(p.x, h, p.y) + v * Vector3(crown, crown * 0.75, crown)
			var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.6, 0.6))
			leaves[kind].append(Transform3D(basis.scaled(Vector3.ONE * rng.randf_range(0.6, 1.0)), at))
			leaf_colors[kind].append(tone * lerpf(0.6, 1.25, clampf(v.y * 0.5 + 0.5, 0.0, 1.0)) * rng.randf_range(0.85, 1.1))
	for kind in 3:
		_scatter(_cards(3, 0.75, false), _leaf_cards[kind], leaves[kind], leaf_colors[kind])


func _render_tiles() -> void:
	var center := IsoProjection.grid_center_screen(config.grid_size, Vector2(config.tile_size))
	var origin := center - WORLD_SIZE * 0.5
	var tile_world := WORLD_SIZE / Vector2(TILES)
	var size := Vector2i(tile_world * DETAIL)
	var back := Vector3(cos(ELEVATION) * 0.7071068, sin(ELEVATION), cos(ELEVATION) * 0.7071068)
	view.size = size * 2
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
			image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
			image.save_png(TERRAIN_OUT + "terrain_%d_%d.png" % [x, y])


func _setup() -> void:
	super()
	for child in view.get_children():
		if child is DirectionalLight3D and child.shadow_enabled:
			child.directional_shadow_max_distance = 200.0
			child.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			child.light_energy = 1.25
	for child in view.get_children():
		if child is WorldEnvironment:
			child.environment.ambient_light_energy = 0.45
			child.environment.adjustment_enabled = true
			child.environment.adjustment_saturation = 1.05
			child.environment.adjustment_contrast = 1.08
	RenderingServer.directional_shadow_atlas_set_size(8192, false)
