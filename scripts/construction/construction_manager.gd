## Regras de instalações: validação, custo, implantação, operação e desmontagem.
## Dois tipos de local: ponto de extração (âncora predeterminada) e terreno livre (célula qualquer válida).
## Validação comum fica em _validate_footprint; cada caminho só checa o que lhe é próprio.
## Lógica pura (sem nós). O tempo é fornecido pelo chamador via advance(); pausa = não chamar advance.
## O estoque pertence ao EconomyManager; aqui só é consultado e movimentado pelas regras de construção.
class_name ConstructionManager
extends RefCounted

const RESOURCES := ["biomass", "energy", "ore"]
## Tolerância para ponto flutuante ao concluir temporizadores.
const EPS := 0.000001

## Eventos para a apresentação. Só informam; nunca alteram regras.
signal construction_started(inst: Installation)
signal construction_finished(inst: Installation)
signal upgrade_started(inst: Installation)
signal upgrade_finished(inst: Installation)
signal demolition_started(inst: Installation)
signal demolition_finished(inst: Installation, refund: Dictionary)
## Repassado do EconomyManager: instalação desligada por falta de energia.
signal installation_shut_down(inst: Installation)
## Repassado do EconomyManager: instalação que religou sozinha.
signal installation_restarted(inst: Installation)

var config: ConstructionConfig
var layout: PathLayout
var grid_size: Vector2i
## Pontos de extração: {anchor: Vector2i, kind: "ore" | "biomass"}. Índice = point_index.
var points: Array[Dictionary] = []
## Economia dona do estoque central.
var economy: EconomyManager
## Mesmo dicionário do estoque da economia (leitura para a apresentação).
var stock: Dictionary = {}
var installations: Array[Installation] = []
## Serviços de auxiliares por id de instalação: MatterConverter ou SpaceElevator.
var _services: Dictionary = {}
## Total entregue à nave e total já enviado ou em fila, por recurso. Pertencem à fase: desmontar o elevador
## não os apaga (GDD seção 7).
var ship_stock: Dictionary = SpaceElevator.empty_totals()
var phase_committed: Dictionary = SpaceElevator.empty_totals()

var _next_id := 1
var _next_order := 1


## Cria o gerenciador. Retorna null se alguma configuração for inválida.
static func create(map_config: MapConfig, cfg: ConstructionConfig, economy_cfg: EconomyConfig) -> ConstructionManager:
	if map_config == null or cfg == null:
		push_error("ConstructionManager: configuração nula.")
		return null
	var errors := cfg.validate()
	if not errors.is_empty():
		push_error("ConstructionManager: configuração inválida: %s" % "; ".join(errors))
		return null
	var layout := PathLayout.create(map_config)
	if layout == null:
		return null
	var economy_manager := EconomyManager.create(economy_cfg)
	if economy_manager == null:
		return null
	var manager := ConstructionManager.new()
	manager._setup(map_config, cfg, layout, economy_manager)
	return manager


func _setup(map_config: MapConfig, cfg: ConstructionConfig, lay: PathLayout, econ: EconomyManager) -> void:
	config = cfg
	layout = lay
	grid_size = map_config.grid_size
	for anchor in map_config.ore_points:
		points.append({"anchor": anchor, "kind": "ore"})
	for anchor in map_config.biomass_points:
		points.append({"anchor": anchor, "kind": "biomass"})
	economy = econ
	stock = econ.stock
	econ.installation_shut_down.connect(func(inst): installation_shut_down.emit(inst))
	econ.installation_restarted.connect(func(inst): installation_restarted.emit(inst))


# --- Consultas de tipo e posição -------------------------------------------------

## Tipos aceitos por um ponto de extração (somente produção e extração).
func allowed_types_for_point(point_index: int) -> PackedStringArray:
	if point_index < 0 or point_index >= points.size():
		return PackedStringArray()
	if points[point_index].kind == "ore":
		return config.ore_point_types
	return config.biomass_point_types


## Tipos aceitos no terreno livre (torres e auxiliares).
func allowed_types_for_terrain() -> PackedStringArray:
	return config.terrain_types


func footprint_for(point_index: int) -> Rect2i:
	return Rect2i(points[point_index].anchor, config.footprint_size)


func is_inside_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y


func cost() -> Dictionary:
	return {"biomass": config.cost_biomass, "energy": config.cost_energy, "ore": config.cost_ore}


func can_afford(price: Dictionary) -> bool:
	for resource in RESOURCES:
		if stock[resource] < price[resource]:
			return false
	return true


# --- Validação ---------------------------------------------------------------------

## Código de erro para instalar type_id em um ponto de extração ("" = pode). Não altera estado.
func validate_at_point(point_index: int, type_id: String) -> String:
	if point_index < 0 or point_index >= points.size():
		return "unknown_point"
	if not allowed_types_for_point(point_index).has(type_id):
		return "type_not_allowed"
	if get_installation_at_point(point_index) != null:
		return "point_occupied"
	return _validate_footprint(footprint_for(point_index), type_id)


## Tamanho do módulo de construção (footprint, em blocos).
func module_size() -> int:
	return config.footprint_size.x


## Índice do ponto cujo módulo é `module`; -1 se nenhum.
func point_index_for_module(module: Vector2i) -> int:
	var origin := ModuleGrid.origin_of(module, module_size())
	for i in points.size():
		if points[i].anchor == origin:
			return i
	return -1


## Código de erro para instalar type_id no módulo (ponto de extração ou terreno livre). Não altera estado.
func validate_module(module: Vector2i, type_id: String) -> String:
	var idx := point_index_for_module(module)
	if idx >= 0:
		return validate_at_point(idx, type_id)
	return validate_on_terrain(ModuleGrid.origin_of(module, module_size()), type_id)


## Instala type_id no módulo. Retorna código de erro ("" = sucesso).
func place_module(module: Vector2i, type_id: String) -> String:
	var idx := point_index_for_module(module)
	if idx >= 0:
		return place(idx, type_id)
	return place_on_terrain(ModuleGrid.origin_of(module, module_size()), type_id)


## Código de erro para instalar type_id no terreno livre, com âncora na célula ("" = pode).
## A âncora precisa ser o canto de um módulo: nada é instalado em coordenadas arbitrárias.
func validate_on_terrain(cell: Vector2i, type_id: String) -> String:
	if not allowed_types_for_terrain().has(type_id):
		return "not_terrain_type"
	if not ModuleGrid.is_aligned(cell, module_size()):
		return "not_aligned"
	if not is_inside_grid(cell):
		return "footprint_out_of_grid"
	var fp := Rect2i(cell, config.footprint_size)
	# Área de cada ponto fica reservada para o extrator/produtor, mesmo quando vazia.
	for i in points.size():
		if footprint_for(i).intersects(fp):
			return "footprint_on_extraction_point"
	return _validate_footprint(fp, type_id)


## Compatibilidade: mesma regra de validate_at_point.
func validate_placement(point_index: int, type_id: String) -> String:
	return validate_at_point(point_index, type_id)


## Regras comuns: limites de tipo único, grade, caminho, sobreposição e custo.
func _validate_footprint(fp: Rect2i, type_id: String) -> String:
	if type_id == "space_elevator" and count_type("space_elevator") >= 1:
		return "elevator_limit"
	if type_id == "recovery_station" and count_type("recovery_station") >= config.recovery_station_limit:
		return "recovery_limit"
	if not _rect_inside_grid(fp):
		return "footprint_out_of_grid"
	for y in range(fp.position.y, fp.end.y):
		for x in range(fp.position.x, fp.end.x):
			if layout.is_path_cell(Vector2i(x, y)):
				return "footprint_on_path"
	for inst in installations:
		if inst.footprint.intersects(fp):
			return "footprint_overlap"
	if config.research_required_types.has(type_id) and active_research_level() < 1:
		return "research_required_1"
	if not can_afford(cost()):
		return "insufficient_resources"
	return ""


# --- Implantação ---------------------------------------------------------------------

## Instala no ponto de extração. Retorna código de erro ("" = sucesso).
func place(point_index: int, type_id: String) -> String:
	var err := validate_at_point(point_index, type_id)
	if err != "":
		return err
	_create(type_id, point_index, footprint_for(point_index))
	return ""


## Instala no terreno livre com âncora na célula. Retorna código de erro ("" = sucesso).
func place_on_terrain(cell: Vector2i, type_id: String) -> String:
	var err := validate_on_terrain(cell, type_id)
	if err != "":
		return err
	_create(type_id, -1, Rect2i(cell, config.footprint_size))
	return ""


func _create(type_id: String, point_index: int, fp: Rect2i) -> void:
	var price := cost()
	for resource in RESOURCES:
		stock[resource] -= price[resource]
	var inst := Installation.new()
	inst.id = _next_id
	_next_id += 1
	inst.type_id = type_id
	inst.point_index = point_index
	inst.footprint = fp
	inst.state = Installation.State.IMPLANTING
	inst.timer = config.build_time
	inst.duration = config.build_time
	inst.invested = price
	inst.order = _next_order
	_next_order += 1
	installations.append(inst)
	if type_id == "matter_converter":
		_services[inst.id] = MatterConverter.new(inst.id)
	elif type_id == "space_elevator":
		_services[inst.id] = SpaceElevator.new(inst.id, ship_stock, phase_committed)
	construction_started.emit(inst)


# --- Evolução ----------------------------------------------------------------------

## Maior nível entre os Centros de Pesquisa ativos; 0 se nenhum.
func active_research_level() -> int:
	var best := 0
	for inst in installations:
		if inst.type_id == "research_center" and inst.state == Installation.State.ACTIVE:
			best = maxi(best, inst.level)
	return best


## Código de erro para evoluir a instalação ao próximo nível ("" = pode). Não altera estado.
func validate_upgrade(inst_id: int) -> String:
	var inst := installation_by_id(inst_id)
	if inst == null:
		return "no_installation"
	if inst.state != Installation.State.ACTIVE:
		return "not_active"
	var target := inst.level + 1
	if target > config.max_upgrade_level():
		return "max_level"
	# O próprio Centro evolui sem depender de outro.
	if inst.type_id != "research_center" and active_research_level() < target:
		return "research_required_%d" % target
	if not can_afford(config.upgrade_cost(target)):
		return "insufficient_resources"
	return ""


## Inicia a evolução e debita o custo. A instalação não opera até concluir. Retorna código de erro.
func upgrade_by_id(inst_id: int) -> String:
	var err := validate_upgrade(inst_id)
	if err != "":
		return err
	var inst := installation_by_id(inst_id)
	var price := config.upgrade_cost(inst.level + 1)
	for resource in RESOURCES:
		stock[resource] -= price[resource]
		inst.invested[resource] += price[resource]
	inst.state = Installation.State.UPGRADING
	inst.timer = config.upgrade_time
	inst.duration = config.upgrade_time
	upgrade_started.emit(inst)
	return ""


# --- Ligar e desligar -----------------------------------------------------------------

## Código de erro para ligar (on) ou desligar a instalação ("" = pode). Não altera estado.
func validate_power(inst_id: int, on: bool) -> String:
	var inst := installation_by_id(inst_id)
	if inst == null:
		return "no_installation"
	if inst.state != (Installation.State.INACTIVE if on else Installation.State.ACTIVE):
		return "invalid_power_state"
	if on and not economy.can_sustain(installations, inst, 1):
		return "insufficient_energy"
	return ""


## Liga ou desliga por escolha do jogador. O que ele desliga não religa sozinho. Retorna código de erro.
func set_power(inst_id: int, on: bool) -> String:
	var err := validate_power(inst_id, on)
	if err != "":
		return err
	var inst := installation_by_id(inst_id)
	inst.state = Installation.State.ACTIVE if on else Installation.State.INACTIVE
	inst.manual_off = not on
	return ""


# --- Desmontagem -------------------------------------------------------------------

## Desmonta a instalação do ponto de extração. Retorna código de erro.
func demolish(point_index: int) -> String:
	var inst := get_installation_at_point(point_index)
	if inst == null:
		return "no_installation"
	return demolish_by_id(inst.id)


## Desmonta pelo id da instalação (serve a qualquer local). Retorna código de erro.
func demolish_by_id(inst_id: int) -> String:
	var inst := installation_by_id(inst_id)
	if inst == null:
		return "no_installation"
	# Ativa ou desligada por falta de energia (ambas já estão construídas).
	if inst.state != Installation.State.ACTIVE and inst.state != Installation.State.INACTIVE:
		return "not_active"
	# Decisão provisória: auxiliar com itens pendentes não pode ser desmontado (evita perder recursos).
	if has_pending_items(inst):
		return "has_pending_items"
	inst.state = Installation.State.DEMOLISHING
	inst.timer = config.demolish_time
	inst.duration = config.demolish_time
	demolition_started.emit(inst)
	return ""


# --- Tempo ----------------------------------------------------------------------------

## Avança os temporizadores pelo tempo de jogo decorrido (já escalado por pausa/velocidade).
func advance(delta: float) -> void:
	if delta < 0.0:
		push_error("ConstructionManager.advance: delta negativo ignorado (%f)." % delta)
		return
	for inst in installations.duplicate():
		if inst.state == Installation.State.ACTIVE or inst.state == Installation.State.INACTIVE:
			continue
		inst.timer -= delta
		if inst.timer > EPS:
			continue
		if inst.state == Installation.State.IMPLANTING:
			inst.state = Installation.State.ACTIVE
			inst.timer = 0.0
			construction_finished.emit(inst)
		elif inst.state == Installation.State.UPGRADING:
			inst.level += 1
			inst.state = Installation.State.ACTIVE
			inst.timer = 0.0
			upgrade_finished.emit(inst)
		else:
			var refund := _refund(inst)
			installations.erase(inst)
			_services.erase(inst.id)
			demolition_finished.emit(inst, refund)
	# Economia e auxiliares por último: usam os estados já atualizados neste instante.
	economy.advance(delta, installations)
	for inst in installations:
		var service = _services.get(inst.id)
		var operational := is_operational(inst)
		if service is MatterConverter:
			service.advance(delta, stock, economy.config, operational, inst.level)
		elif service is SpaceElevator:
			service.advance(delta, economy.config, operational, inst.level)


## Progresso da fase atual, de 0.0 a 1.0. Não altera nenhum estado.
func get_progress(inst: Installation) -> float:
	if inst == null:
		return 0.0
	if inst.state == Installation.State.ACTIVE:
		return 1.0
	if inst.duration <= 0.0:
		return 0.0
	return clampf(1.0 - inst.timer / inst.duration, 0.0, 1.0)


func is_operational(inst: Installation) -> bool:
	return inst != null and inst.state == Installation.State.ACTIVE


# --- Consulta de instalações ----------------------------------------------------------

func installation_by_id(inst_id: int) -> Installation:
	for inst in installations:
		if inst.id == inst_id:
			return inst
	return null


## Instalação no ponto de extração; null se nenhuma.
func get_installation_at_point(point_index: int) -> Installation:
	if point_index < 0:
		return null
	for inst in installations:
		if inst.point_index == point_index:
			return inst
	return null


## Instalação (de qualquer local) que ocupa a célula; null se nenhuma.
func installation_at_cell(cell: Vector2i) -> Installation:
	for inst in installations:
		if inst.footprint.has_point(cell):
			return inst
	return null


## Índice do ponto cuja área de extração contém a célula; -1 se nenhum.
func point_index_at_cell(cell: Vector2i) -> int:
	for i in points.size():
		if footprint_for(i).has_point(cell):
			return i
	return -1


## Quantidade de instalações de um tipo (qualquer estado).
func count_type(type_id: String) -> int:
	var n := 0
	for inst in installations:
		if inst.type_id == type_id:
			n += 1
	return n


# --- Auxiliares (operações por id) --------------------------------------------------

func has_pending_items(inst: Installation) -> bool:
	var service = _services.get(inst.id)
	if service is MatterConverter or service is SpaceElevator:
		return not service.queue.is_empty()
	return false


## Enfileira um lote no conversor da instalação. Só com a instalação ativa.
func converter_enqueue_by_id(inst_id: int, resource: String) -> String:
	var inst := installation_by_id(inst_id)
	if inst == null:
		return "no_installation"
	var service = _services.get(inst.id)
	if not (service is MatterConverter):
		return "not_converter"
	if inst.state != Installation.State.ACTIVE:
		return "not_active"
	return service.enqueue(economy.config, stock, resource, inst.level)


func converter_enqueue(point_index: int, resource: String) -> String:
	var inst := get_installation_at_point(point_index)
	if inst == null:
		return "no_installation"
	return converter_enqueue_by_id(inst.id, resource)


## Enfileira um lote para envio pelo elevador. Debita ao enfileirar.
func elevator_send_by_id(inst_id: int, resource: String) -> String:
	var inst := installation_by_id(inst_id)
	if inst == null:
		return "no_installation"
	var service = _services.get(inst.id)
	if not (service is SpaceElevator):
		return "not_elevator"
	if inst.state != Installation.State.ACTIVE:
		return "not_active"
	return service.enqueue(economy.config, stock, resource, inst.level)


func elevator_send(point_index: int, resource: String) -> String:
	var inst := get_installation_at_point(point_index)
	if inst == null:
		return "no_installation"
	return elevator_send_by_id(inst.id, resource)


## Serviço do conversor/elevador da instalação; null se não houver.
func service_for(inst_id: int) -> Object:
	return _services.get(inst_id)


## Serviço do elevador (único); null se não houver elevador construído.
func elevator_service() -> SpaceElevator:
	for inst in installations:
		var service = _services.get(inst.id)
		if service is SpaceElevator:
			return service
	return null


func _refund(inst: Installation) -> Dictionary:
	var refund := {}
	for resource in RESOURCES:
		refund[resource] = floori(inst.invested[resource] * config.refund_ratio)
		stock[resource] += refund[resource]
	return refund


func _rect_inside_grid(r: Rect2i) -> bool:
	return r.position.x >= 0 and r.position.y >= 0 and r.end.x <= grid_size.x and r.end.y <= grid_size.y
