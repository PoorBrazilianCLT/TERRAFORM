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

	var outside := _config_with([Vector2i(0, 3), Vector2i(32, 3)])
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

	_check(layout.get_entrance() == Vector2i(1, 5), "entrada aprovada deve ser (1,5), módulo (0,1) na borda esquerda")
	_check(layout.get_exit() == Vector2i(29, 25), "saída aprovada deve ser (29,25), módulo (7,6) na borda direita")

	# Primeiro trecho horizontal (y=5): linhas 4..7, colunas 0..3 no módulo (0,1).
	_check(layout.is_path_cell(Vector2i(0, 5)), "coluna 0 deve estar no primeiro trecho")
	_check(layout.is_path_cell(Vector2i(3, 4)), "linha 4 deve estar no primeiro trecho")
	_check(not layout.is_path_cell(Vector2i(3, 8)), "linha 8 não deve estar no primeiro trecho")

	# Entrada estendida à esquerda da grade (x<0): parte da rota, fora dos limites do mapa.
	_check(layout.is_path_cell(Vector2i(-3, 5)), "entrada estendida (x<0) deve estar no corredor")
	_check(layout.is_path_cell(Vector2i(-6, 4)), "início da entrada estendida deve estar no corredor")
	_check(not layout.is_path_cell(Vector2i(-3, 3)), "fora da faixa da entrada estendida não deve haver corredor")

	# Saída estendida à direita da grade (x>=32).
	_check(layout.is_path_cell(Vector2i(33, 25)), "saída estendida (x>=32) deve estar no corredor")
	_check(layout.is_path_cell(Vector2i(36, 24)), "fim da saída estendida deve estar no corredor")
	_check(not layout.is_path_cell(Vector2i(33, 23)), "fora da faixa da saída estendida não deve haver corredor")

	# Degraus da escada: o waypoint (9,9) pertence ao corredor; a área entre degraus fica livre.
	_check(layout.is_path_cell(Vector2i(9, 9)), "waypoint (9,9) deve estar no corredor")
	_check(not layout.is_path_cell(Vector2i(12, 0)), "área fora da rota deve ficar livre")

	# GDD seção 4: na tela, do alto à esquerda para baixo à direita.
	var tile := Vector2(64, 32)
	var pts := layout.get_route_waypoints()
	var first := IsoProjection.grid_to_screen(Vector2(pts[0]), tile)
	var last := IsoProjection.grid_to_screen(Vector2(pts[pts.size() - 1]), tile)
	_check(first.x < last.x and first.y < last.y, "na tela, a rota deve ir do alto à esquerda para baixo à direita")

	var route := layout.get_route_waypoints()
	_check(route.size() == 14, "rota completa deve ter 14 pontos (12 waypoints + 2 extensões)")
	_check(route[0] == Vector2i(-5, 5) and route[route.size() - 1] == Vector2i(35, 25),
		"rota deve começar em (-5,5) e terminar em (35,25)")

	# Extensões: 6 colunas de 4 células à esquerda e à direita da grade (6 × 4 × 2 = 48 fora da grade).
	_check(layout.get_outside_path_cells().size() == 48, "extensões fora da grade devem somar 48 células")
	_check(layout.get_path_cells().size() == 208, "corredor dentro da grade deve ter 208 células (13 módulos)")


func _test_buildable_cells() -> void:
	var layout := PathLayout.create(_valid_config())
	if layout == null:
		_check(false, "layout necessário para testar construção")
		return
	_check(layout.is_buildable(Vector2i(0, 0)), "canto (0,0), módulo (0,0) livre, deve ser construível")
	_check(layout.is_buildable(Vector2i(8, 0)), "célula livre (8,0) deve ser construível")
	_check(layout.is_buildable(Vector2i(31, 31)), "canto (31,31) deve ser construível")
	_check(layout.is_buildable(Vector2i(31, 0)), "canto (31,0) deve ser construível")
	_check(not layout.is_buildable(Vector2i(3, 5)), "célula do corredor não deve ser construível")
	_check(not layout.is_buildable(Vector2i(5, 5)), "waypoint não deve ser construível")
	_check(not layout.is_buildable(Vector2i(0, -1)), "fora da grade (y<0) não deve ser construível")
	_check(not layout.is_buildable(Vector2i(0, 32)), "fora da grade (y=32) não deve ser construível")
	_check(not layout.is_buildable(Vector2i(32, 0)), "fora da grade (x=32) não deve ser construível")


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
