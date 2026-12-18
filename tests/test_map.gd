## Testes da etapa 2 (mapa). Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_map.gd
## Saída 0 = todos os testes passaram; 1 = houve falhas.
extends SceneTree

const CONFIG_PATH := "res://data/map/planet_01_map.tres"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_projection()
	_test_config_validation()
	_test_path_layout()
	_test_buildable_cells()
	_test_camera_zoom()
	_test_camera_clamp()

	print("Verificações: %d | Falhas: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALHA: " + label)


func _valid_config() -> MapConfig:
	return load(CONFIG_PATH) as MapConfig


func _config_with(waypoints: Array[Vector2i]) -> MapConfig:
	var cfg := _valid_config().duplicate() as MapConfig
	cfg.waypoints = waypoints
	return cfg


# --- Projeção ---------------------------------------------------------------

func _test_projection() -> void:
	var tile := Vector2(64, 32)
	_check(IsoProjection.grid_to_screen(Vector2.ZERO, tile).is_equal_approx(Vector2.ZERO),
		"grid_to_screen(0,0) deve ser a origem")
	_check(IsoProjection.grid_to_screen(Vector2(1, 0), tile).is_equal_approx(Vector2(32, 16)),
		"grid_to_screen(1,0) deve ser (32,16)")
	_check(IsoProjection.grid_to_screen(Vector2(0, 1), tile).is_equal_approx(Vector2(-32, 16)),
		"grid_to_screen(0,1) deve ser (-32,16)")

	var bad := 0
	for y in 24:
		for x in 24:
			var cell := Vector2i(x, y)
			var back := IsoProjection.screen_to_grid(IsoProjection.grid_to_screen(Vector2(cell), tile), tile)
			if back != cell:
				bad += 1
	_check(bad == 0, "ida e volta grade→tela→grade deve ser exata para toda a grade 24×24 (erros: %d)" % bad)

	# Pontos dentro do losango devem cair na mesma célula (borda superior não inclui o vizinho).
	var center := IsoProjection.grid_to_screen(Vector2(5, 5), tile)
	_check(IsoProjection.screen_to_grid(center + Vector2(0, tile.y * 0.4), tile) == Vector2i(5, 5),
		"ponto dentro do losango deve pertencer à mesma célula")

	var bounds := IsoProjection.bounds_of_grid(Vector2i(24, 24), tile)
	_check(bounds.size.is_equal_approx(Vector2(48 * 32, 48 * 16)),
		"tamanho do mapa em tela deve ser (1536, 768), recebido %s" % bounds.size)


# --- Configuração -----------------------------------------------------------

func _test_config_validation() -> void:
	var valid := _valid_config()
	_check(valid != null, "planet_01_map.tres deve carregar como MapConfig")
	_check(valid.validate().is_empty(), "configuração aprovada deve ser válida: %s" % valid.validate())

	var one := _config_with([Vector2i(0, 3)])
	_check(not one.validate().is_empty(), "um único waypoint deve ser inválido")

	var diagonal := _config_with([Vector2i(0, 3), Vector2i(3, 6)])
	_check(not diagonal.validate().is_empty(), "segmento diagonal deve ser inválido")

	var outside := _config_with([Vector2i(0, 3), Vector2i(24, 3)])
	_check(not outside.validate().is_empty(), "waypoint fora da grade deve ser inválido")

	var repeated := _config_with([Vector2i(0, 3), Vector2i(0, 3), Vector2i(8, 3)])
	_check(not repeated.validate().is_empty(), "waypoints consecutivos iguais devem ser inválidos")

	var zoom_bad := _valid_config().duplicate() as MapConfig
	zoom_bad.zoom_min = 3.0
	_check(not zoom_bad.validate().is_empty(), "zoom_min maior que zoom_max deve ser inválido")

	var width_bad := _valid_config().duplicate() as MapConfig
	width_bad.path_width = 0
	_check(not width_bad.validate().is_empty(), "largura 0 deve ser inválida")

	_check(PathLayout.create(diagonal) == null, "PathLayout não deve ser criado com configuração inválida")


# --- Caminho ----------------------------------------------------------------

func _test_path_layout() -> void:
	var layout := PathLayout.create(_valid_config())
	_check(layout != null, "PathLayout deve ser criado com a configuração aprovada")
	if layout == null:
		return

	for wp in layout.waypoints:
		_check(layout.is_path_cell(wp), "waypoint %s deve estar no corredor" % wp)

	_check(layout.get_entrance() == Vector2i(0, 3), "entrada deve ser (0,3)")
	_check(layout.get_exit() == Vector2i(23, 15), "saída deve ser (23,15)")

	# Segmento horizontal y=3: corredor nas linhas 2..5 (largura 4).
	_check(layout.is_path_cell(Vector2i(4, 2)), "linha 2 deve estar no corredor horizontal")
	_check(layout.is_path_cell(Vector2i(4, 5)), "linha 5 deve estar no corredor horizontal")
	_check(not layout.is_path_cell(Vector2i(4, 1)), "linha 1 não deve estar no corredor")
	_check(not layout.is_path_cell(Vector2i(4, 6)), "linha 6 não deve estar no corredor")

	# Curva externa (canto superior direito do primeiro trecho) deve estar fechada.
	_check(layout.is_path_cell(Vector2i(10, 2)), "canto externo da curva 1 deve estar no corredor")
	# Canto interno da curva 1 deve ficar livre.
	_check(not layout.is_path_cell(Vector2i(6, 6)), "canto interno da curva 1 deve estar livre")

	# Segmento vertical x=8 (de y=3 a y=9): colunas 7..10.
	_check(layout.is_path_cell(Vector2i(8, 6)), "centro do trecho vertical deve estar no corredor")
	_check(layout.is_path_cell(Vector2i(7, 6)), "coluna 7 deve estar no corredor vertical")
	_check(layout.is_path_cell(Vector2i(10, 6)), "coluna 10 deve estar no corredor vertical")
	_check(not layout.is_path_cell(Vector2i(6, 6)), "coluna 6 não deve estar no corredor vertical")
	_check(not layout.is_path_cell(Vector2i(11, 6)), "coluna 11 não deve estar no corredor vertical")

	# Última reta horizontal y=15: linhas 14..17 até a saída.
	_check(layout.is_path_cell(Vector2i(20, 14)), "linha 14 deve estar no último trecho")
	_check(layout.is_path_cell(Vector2i(20, 17)), "linha 17 deve estar no último trecho")
	_check(not layout.is_path_cell(Vector2i(20, 13)), "linha 13 não deve estar no último trecho")
	_check(not layout.is_path_cell(Vector2i(20, 18)), "linha 18 não deve estar no último trecho")

	var outside_count := 0
	for cell in layout.get_path_cells():
		if not layout.is_inside(cell):
			outside_count += 1
	_check(outside_count == 0, "nenhuma célula do corredor pode estar fora da grade")
	_check(layout.get_path_cells().size() > 0, "corredor não pode estar vazio")


func _test_buildable_cells() -> void:
	var layout := PathLayout.create(_valid_config())
	if layout == null:
		_check(false, "layout necessário para testar construção")
		return
	_check(layout.is_buildable(Vector2i(0, 0)), "canto (0,0) deve ser construível")
	_check(layout.is_buildable(Vector2i(23, 23)), "canto (23,23) deve ser construível")
	_check(layout.is_buildable(Vector2i(0, 23)), "canto (0,23) deve ser construível")
	_check(not layout.is_buildable(Vector2i(3, 3)), "célula do corredor não deve ser construível")
	_check(not layout.is_buildable(Vector2i(8, 3)), "waypoint não deve ser construível")
	_check(not layout.is_buildable(Vector2i(-1, 0)), "fora da grade (x<0) não deve ser construível")
	_check(not layout.is_buildable(Vector2i(24, 0)), "fora da grade (x=24) não deve ser construível")
	_check(not layout.is_buildable(Vector2i(0, 24)), "fora da grade (y=24) não deve ser construível")


# --- Câmera -----------------------------------------------------------------

func _test_camera_zoom() -> void:
	_check(is_equal_approx(MapCamera.clamp_zoom(0.01, 0.5, 2.0), 0.5), "zoom abaixo do mínimo deve ser limitado")
	_check(is_equal_approx(MapCamera.clamp_zoom(5.0, 0.5, 2.0), 2.0), "zoom acima do máximo deve ser limitado")
	_check(is_equal_approx(MapCamera.clamp_zoom(1.0, 0.5, 2.0), 1.0), "zoom dentro do intervalo não deve mudar")


func _test_camera_clamp() -> void:
	var view := Vector2(1280, 720)
	# Mapa maior que a tela: limites [-128, 128] em x e [344, 392] em y, para zoom 1.
	var bounds := Rect2(-768, -16, 1536, 768)
	var clamped := MapCamera.clamp_camera_position(Vector2(10000, 10000), bounds, view, 1.0)
	_check(clamped.is_equal_approx(Vector2(128, 392)),
		"câmera longe do mapa deve ser limitada a (128,392), recebido %s" % clamped)

	# Zoom 2: a área visível é metade; limites mudam.
	var zoomed := MapCamera.clamp_camera_position(Vector2(10000, 0), bounds, view, 2.0)
	_check(zoomed.is_equal_approx(Vector2(448, 164)),
		"com zoom 2 a câmera deve respeitar a nova área, recebido %s" % zoomed)

	# Mapa menor que a tela: centralizado.
	var small := Rect2(-100, -50, 200, 100)
	var centered := MapCamera.clamp_camera_position(Vector2(500, 500), small, view, 1.0)
	_check(centered.is_equal_approx(Vector2.ZERO),
		"mapa menor que a tela deve ficar centralizado, recebido %s" % centered)
