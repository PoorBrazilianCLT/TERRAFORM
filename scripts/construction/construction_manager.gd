## Regras de instalações em pontos de extração: validação, custo, implantação, operação e desmontagem.
## Lógica pura (sem nós). O tempo é fornecido pelo chamador via advance(); pausa = não chamar advance.
## O estoque pertence ao EconomyManager (etapa 4); aqui só é consultado e movimentado pelas regras de construção.
class_name ConstructionManager
extends RefCounted

const RESOURCES := ["biomass", "energy", "ore"]
## Tolerância para ponto flutuante ao concluir temporizadores.
const EPS := 0.000001

## Eventos para a apresentação. Só informam; nunca alteram regras.
signal construction_started(inst: Installation)
signal construction_finished(inst: Installation)
signal demolition_started(inst: Installation)
signal demolition_finished(inst: Installation, refund: Dictionary)
## Repassado do EconomyManager: instalação desligada por falta de energia.
signal installation_shut_down(inst: Installation)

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


func allowed_types_for_point(point_index: int) -> PackedStringArray:
	if point_index < 0 or point_index >= points.size():
		return PackedStringArray()
	if points[point_index].kind == "ore":
		return config.ore_point_types
	return config.biomass_point_types


func footprint_for(point_index: int) -> Rect2i:
	return Rect2i(points[point_index].anchor, config.footprint_size)


func cost() -> Dictionary:
	return {"biomass": config.cost_biomass, "energy": config.cost_energy, "ore": config.cost_ore}


func can_afford(price: Dictionary) -> bool:
	for resource in RESOURCES:
		if stock[resource] < price[resource]:
			return false
	return true


## Retorna código de erro, ou "" se a instalação pode ser criada agora. Não altera estado.
func validate_placement(point_index: int, type_id: String) -> String:
	if point_index < 0 or point_index >= points.size():
		return "unknown_point"
	if not allowed_types_for_point(point_index).has(type_id):
		return "type_not_allowed"
	if get_installation_at_point(point_index) != null:
		return "point_occupied"
	var fp := footprint_for(point_index)
	if not _rect_inside_grid(fp):
		return "footprint_out_of_grid"
	for y in range(fp.position.y, fp.end.y):
		for x in range(fp.position.x, fp.end.x):
			if layout.is_path_cell(Vector2i(x, y)):
				return "footprint_on_path"
	for inst in installations:
		if inst.footprint.intersects(fp):
			return "footprint_overlap"
	if not can_afford(cost()):
		return "insufficient_resources"
	return ""


## Cria a instalação em implantação e debita o custo. Retorna código de erro ("" = sucesso).
func place(point_index: int, type_id: String) -> String:
	var err := validate_placement(point_index, type_id)
	if err != "":
		return err
	var price := cost()
	for resource in RESOURCES:
		stock[resource] -= price[resource]
	var inst := Installation.new()
	inst.id = _next_id
	_next_id += 1
	inst.type_id = type_id
	inst.point_index = point_index
	inst.footprint = footprint_for(point_index)
	inst.state = Installation.State.IMPLANTING
	inst.timer = config.build_time
	inst.duration = config.build_time
	inst.order = _next_order
	_next_order += 1
	installations.append(inst)
	construction_started.emit(inst)
	return ""


## Inicia a desmontagem de uma instalação ativa. Retorna código de erro ("" = sucesso).
func demolish(point_index: int) -> String:
	var inst := get_installation_at_point(point_index)
	if inst == null:
		return "no_installation"
	# Ativa ou desligada por falta de energia (ambas já estão construídas).
	if inst.state != Installation.State.ACTIVE and inst.state != Installation.State.INACTIVE:
		return "not_active"
	inst.state = Installation.State.DEMOLISHING
	inst.timer = config.demolish_time
	inst.duration = config.demolish_time
	demolition_started.emit(inst)
	return ""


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
		else:
			var refund := _refund()
			installations.erase(inst)
			demolition_finished.emit(inst, refund)
	# Economia por último: usa os estados já atualizados neste instante.
	economy.advance(delta, installations)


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


func get_installation_at_point(point_index: int) -> Installation:
	for inst in installations:
		if inst.point_index == point_index:
			return inst
	return null


## Índice do ponto cuja área de instalação contém a célula; -1 se nenhum.
func point_index_at_cell(cell: Vector2i) -> int:
	for i in points.size():
		if footprint_for(i).has_point(cell):
			return i
	return -1


## Credita a devolução no estoque e retorna o valor devolvido por recurso.
func _refund() -> Dictionary:
	var price := cost()
	var refund := {}
	for resource in RESOURCES:
		refund[resource] = floori(price[resource] * config.refund_ratio)
		stock[resource] += refund[resource]
	return refund


func _rect_inside_grid(r: Rect2i) -> bool:
	return r.position.x >= 0 and r.position.y >= 0 and r.end.x <= grid_size.x and r.end.y <= grid_size.y
