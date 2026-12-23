## Testes de posicionamento: pontos de extração x terreno livre (correção pós-etapa 5). Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_placement.gd
## Saída 0 = todos passaram; 1 = houve falhas.
## Mapa de referência (planet_01_map, posições PROVISIONAIS): pontos 0 = minério (4,0), 1 = biomassa (12,8), 2 = biomassa (16,20).
extends SceneTree

const MAP_PATH := "res://data/map/planet_01_map.tres"
const CON_PATH := "res://data/construction/construction_config.tres"
const ECON_PATH := "res://data/economy/economy_config.tres"

## Módulo de terreno livre longe do caminho e dos pontos (canto do módulo (3,0)).
const FREE_A := Vector2i(12, 0)

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_ore_point_rules()
	_test_biomass_point_rules()
	_test_terrain_towers()
	_test_terrain_auxiliaries()
	_test_terrain_forbids_production()
	_test_path_blocked()
	_test_no_overlap()
	_test_map_bounds()
	_test_incompatible_at_points()
	_test_point_occupancy_and_terrain_reservation()
	_test_recovery_limit()

	print("Verificações: %d | Falhas: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## Configuração sem a exigência do Centro de Pesquisa: aqui se testa posição e interface. A exigência é coberta por test_upgrade.gd.
func _con_free() -> ConstructionConfig:
	var cfg := (load(CON_PATH) as ConstructionConfig).duplicate() as ConstructionConfig
	cfg.research_required_types = PackedStringArray()
	return cfg


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALHA: " + label)


func _manager(stock_ore := 300) -> ConstructionManager:
	var m := ConstructionManager.create(load(MAP_PATH) as MapConfig, _con_free(),
		load(ECON_PATH) as EconomyConfig)
	m.stock["ore"] = stock_ore
	return m


# 1) Extrator de minério somente em ponto de minério.
func _test_ore_point_rules() -> void:
	var m := _manager()
	_check(m.validate_at_point(0, "ore_extractor") == "", "extrator deve ser permitido no ponto de minério")
	_check(m.validate_at_point(1, "ore_extractor") == "type_not_allowed", "extrator não pode ir em ponto de biomassa (1)")
	_check(m.validate_at_point(2, "ore_extractor") == "type_not_allowed", "extrator não pode ir em ponto de biomassa (2)")


# 2) Produtor e gerador somente em ponto de biomassa.
func _test_biomass_point_rules() -> void:
	var m := _manager()
	_check(m.validate_at_point(1, "biomass_producer") == "", "produtor deve ser permitido no ponto de biomassa")
	_check(m.validate_at_point(2, "generator") == "", "gerador deve ser permitido no ponto de biomassa")
	_check(m.validate_at_point(0, "biomass_producer") == "type_not_allowed", "produtor não pode ir em ponto de minério")
	_check(m.validate_at_point(0, "generator") == "type_not_allowed", "gerador não pode ir em ponto de minério")


# 3) Torres no terreno livre.
func _test_terrain_towers() -> void:
	var m := _manager()
	for tower in ["machine_gun", "laser", "flamethrower", "missile_launcher"]:
		_check(m.validate_on_terrain(FREE_A, tower) == "", "torre %s deve ser construível no terreno livre" % tower)
	_check(m.place_on_terrain(FREE_A, "laser") == "", "torre no terreno livre deve ser instalada")
	_check(m.installation_at_cell(FREE_A) != null, "instalação do terreno deve ocupar a célula âncora")


# 4) Auxiliares no terreno livre.
func _test_terrain_auxiliaries() -> void:
	var m := _manager(1000)
	_check(m.validate_on_terrain(Vector2i(16, 0), "research_center") == "", "Centro de Pesquisa no terreno livre")
	_check(m.validate_on_terrain(Vector2i(16, 0), "matter_converter") == "", "Conversor no terreno livre")
	_check(m.validate_on_terrain(Vector2i(16, 0), "space_elevator") == "", "Elevador no terreno livre")
	_check(m.validate_on_terrain(Vector2i(16, 0), "recovery_station") == "", "Estação de Recuperação no terreno livre")
	_check(m.place_on_terrain(Vector2i(16, 0), "matter_converter") == "", "conversor deve ser instalado no terreno livre")
	_check(m.service_for(m.installation_at_cell(Vector2i(16, 0)).id) is MatterConverter,
		"conversor no terreno deve ter serviço de lotes")


# 5) Extratores, produtores e geradores não vão ao terreno livre.
func _test_terrain_forbids_production() -> void:
	var m := _manager()
	for prod in ["ore_extractor", "biomass_producer", "generator"]:
		_check(m.validate_on_terrain(FREE_A, prod) == "not_terrain_type",
			"%s não pode ser construído no terreno livre" % prod)
		_check(m.place_on_terrain(FREE_A, prod) == "not_terrain_type", "%s recusado no terreno (ação)" % prod)


# 6) Nenhuma construção no caminho (inclusive quando só parte da área toca o caminho).
func _test_path_blocked() -> void:
	var m := _manager()
	# Módulos (0,1) e (1,1) são inteiramente do corredor (módulos alinhados nunca são cortados pela rota).
	_check(m.validate_on_terrain(Vector2i(0, 4), "laser") == "footprint_on_path", "módulo sobre o caminho deve ser recusado")
	_check(m.validate_on_terrain(Vector2i(4, 4), "laser") == "footprint_on_path", "módulo da curva deve ser recusado")
	_check(m.place_on_terrain(Vector2i(0, 4), "laser") == "footprint_on_path", "instalação no caminho deve ser recusada")
	_check(m.installations.is_empty(), "nenhuma instalação deve ter sido criada no caminho")


# 7) Nenhuma sobreposição de construções.
func _test_no_overlap() -> void:
	var m := _manager()
	_check(m.place_on_terrain(FREE_A, "machine_gun") == "", "primeira construção deve ser aceita")
	_check(m.validate_on_terrain(FREE_A, "laser") == "footprint_overlap", "módulo já ocupado deve ser recusado")
	_check(m.validate_on_terrain(Vector2i(16, 0), "laser") == "", "área sem sobreposição deve ser aceita")
	_check(m.place(0, "ore_extractor") == "", "extrator em ponto livre de sobreposição deve ser aceito")

	# Módulo do ponto 0 (4..7, 0..3) sem nenhuma instalação: o terreno nele é bloqueado pela reserva do ponto.
	var n := _manager()
	_check(n.validate_on_terrain(Vector2i(4, 0), "laser") == "footprint_on_extraction_point",
		"terreno sobre área de ponto de extração deve ser recusado")


# 8) Nenhuma construção ultrapassa o mapa (grade 24×24, footprint 4×4).
func _test_map_bounds() -> void:
	var m := _manager()
	_check(m.validate_on_terrain(Vector2i(24, 0), "laser") == "footprint_out_of_grid", "módulo que sai pela direita deve ser recusado")
	_check(m.validate_on_terrain(Vector2i(0, 24), "laser") == "footprint_out_of_grid", "módulo que sai por baixo deve ser recusado")
	_check(m.validate_on_terrain(Vector2i(-4, 4), "laser") == "footprint_out_of_grid", "módulo fora do mapa deve ser recusado")
	# Âncora fora do alinhamento de módulo nunca é aceita, mesmo dentro do mapa.
	_check(m.validate_on_terrain(Vector2i(13, 3), "laser") == "not_aligned", "coordenada não alinhada deve ser recusada")
	_check(not m.is_inside_grid(Vector2i(24, 0)), "célula de índice 24 está fora da grade")
	_check(m.is_inside_grid(Vector2i(23, 23)), "última célula da grade está dentro")


# 9) Pontos de extração não aceitam construções incompatíveis.
func _test_incompatible_at_points() -> void:
	var m := _manager()
	_check(m.place(0, "matter_converter") == "type_not_allowed", "conversor não pode ir a ponto de extração")
	_check(m.place(0, "research_center") == "type_not_allowed", "Centro não pode ir a ponto de extração")
	_check(m.place(0, "laser") == "type_not_allowed", "torre não pode ir a ponto de extração")
	_check(m.place(1, "space_elevator") == "type_not_allowed", "elevador não pode ir a ponto de biomassa")
	_check(m.place(9, "ore_extractor") == "unknown_point", "índice de ponto inexistente deve ser recusado")


# Ocupação do ponto e reserva da área pelo terreno.
func _test_point_occupancy_and_terrain_reservation() -> void:
	var m := _manager()
	_check(m.place(0, "ore_extractor") == "", "extrator deve ser instalado no ponto de minério")
	_check(m.place(0, "ore_extractor") == "point_occupied", "ponto ocupado não aceita outra instalação")
	_check(m.installation_at_cell(Vector2i(5, 1)) != null, "a área do ponto deve ser identificada como ocupada")


# Limite de Estações de Recuperação (PROVISIONAL, do config).
func _test_recovery_limit() -> void:
	var m := _manager(1000)
	_check(m.place_on_terrain(Vector2i(16, 0), "recovery_station") == "", "primeira estação deve ser aceita")
	_check(m.place_on_terrain(Vector2i(16, 8), "recovery_station") == "", "segunda estação deve ser aceita")
	_check(m.place_on_terrain(Vector2i(20, 20), "recovery_station") == "recovery_limit", "terceira estação deve ser recusada")
