## Menu contextual por toque (e mouse). Não contém regras: as ações vêm do ConstructionManager,
## e a camada executa a escolha. Tamanho dinâmico: colunas pela largura visível, linhas pela quantidade.
class_name ConstructionMenu
extends PanelContainer

## Disparado quando o jogador escolhe uma ação (o menu já fecha antes de emitir).
signal action_chosen(action: Dictionary)
## Disparado quando o menu fecha sem escolha (Cancelar ou toque fora).
signal closed

## Dimensões de toque (PROVISIONAL, de apresentação).
const BUTTON_MIN_WIDTH := 240.0
const BUTTON_HEIGHT := 64.0
const GAP := 8
const PADDING := 12
const ANCHOR_GAP := 16.0
const AVOID_GAP := 8.0
const VIEW_MARGIN := 16.0

## Textos de erro do jogador, por código devolvido pelo gerenciador.
const ERROR_TEXT := {
	"unknown_point": "Ponto inválido.",
	"type_not_allowed": "Este tipo não pode ser instalado neste ponto de extração.",
	"not_terrain_type": "Este tipo não pode ser construído no terreno livre.",
	"point_occupied": "Este ponto já tem uma instalação.",
	"not_aligned": "Construções só podem ser instaladas em módulos inteiros.",
	"footprint_out_of_grid": "A área da instalação sairia do mapa.",
	"footprint_on_path": "A área da instalação invadiria o caminho.",
	"footprint_on_extraction_point": "Esta área pertence a um ponto de extração.",
	"footprint_overlap": "A área da instalação sobrepõe outra instalação.",
	"insufficient_resources": "Recursos insuficientes.",
	"no_installation": "Não há instalação neste local.",
	"not_active": "A instalação precisa estar ativa para isso.",
	"not_converter": "Esta instalação não é um conversor.",
	"not_elevator": "Esta instalação não é um elevador.",
	"invalid_resource": "Este recurso não pode ser usado aqui.",
	"queue_full": "A fila está cheia.",
	"phase_limit": "Limite de envio desta fase atingido.",
	"elevator_limit": "Só é permitido um elevador espacial.",
	"recovery_limit": "Limite de Estações de Recuperação atingido.",
	"insufficient_energy": "Energia insuficiente para o próximo ciclo.",
	"invalid_power_state": "A instalação já está nesse estado.",
	"max_level": "Nível máximo atingido.",
	"research_required_1": "Requer Centro de Pesquisa N1 ativo.",
	"research_required_2": "Requer Centro de Pesquisa N2 ativo.",
	"research_required_3": "Requer Centro de Pesquisa N3 ativo.",
	"has_pending_items": "Esvazie a fila antes de desmontar.",
	"no_item": "Item não encontrado na fila.",
	"unknown_action": "Ação desconhecida.",
}

const KIND_COLORS := {
	"build": Color(0.35, 0.80, 0.45),
	"confirm": Color(0.30, 0.90, 0.50),
	"upgrade": Color(0.75, 0.55, 1.00),
	"power": Color(1.00, 0.85, 0.20),
	"convert": Color(0.95, 0.80, 0.30),
	"send": Color(0.35, 0.65, 0.95),
	"demolish": Color(0.90, 0.35, 0.30),
	"cancel": Color(0.60, 0.60, 0.60),
}

var _title: Label
var _grid: GridContainer
var _open := false


# --- Modelos de ação (sem UI) -------------------------------------------------------

## Ações de um ponto de extração livre: tipos do ponto, com motivo se indisponível.
static func free_point_actions(manager: ConstructionManager, point_index: int) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	for type_id in manager.allowed_types_for_point(point_index):
		actions.append(_build_action(type_id, manager.validate_at_point(point_index, type_id)))
	return actions


## Ações de uma célula do terreno livre: torres e auxiliares, com motivo se indisponível.
static func free_terrain_actions(manager: ConstructionManager, cell: Vector2i) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	for type_id in manager.allowed_types_for_terrain():
		actions.append(_build_action(type_id, manager.validate_on_terrain(cell, type_id)))
	return actions


## Ação de confirmação da pré-visualização. Habilitada só se o módulo for válido agora.
static func confirm_action(manager: ConstructionManager, module: Vector2i, type_id: String) -> Dictionary:
	var err := manager.validate_module(module, type_id)
	return {
		"kind": "confirm",
		"type_id": type_id,
		"module": module,
		"label": "Confirmar construção",
		"enabled": err == "",
		"reason": err,
	}


## Título da pré-visualização: nome, custo e, se inválida, o motivo.
static func preview_title(config: ConstructionConfig, type_id: String, err: String) -> String:
	var text := "%s\nCusto: %s" % [ConstructionConfig.TYPE_LABELS.get(type_id, type_id), cost_text(config)]
	if err != "":
		text += "\n" + error_text(err)
	return text


## Custo em texto (só recursos com valor maior que zero).
static func cost_text(config: ConstructionConfig) -> String:
	return price_text({"biomass": config.cost_biomass, "energy": config.cost_energy, "ore": config.cost_ore})


static func price_text(price: Dictionary) -> String:
	var parts: Array[String] = []
	for resource in price:
		if price[resource] > 0:
			parts.append("%d %s" % [price[resource], ConstructionConfig.RESOURCE_LABELS[resource]])
	return "sem custo" if parts.is_empty() else ", ".join(PackedStringArray(parts))


static func _build_action(type_id: String, err: String) -> Dictionary:
	return {
		"kind": "build",
		"type_id": type_id,
		"label": ConstructionConfig.TYPE_LABELS.get(type_id, type_id),
		"enabled": err == "",
		"reason": err,
	}


## Ações de uma instalação existente, pelo id. Em implantação, evolução ou desmontagem não há ações.
static func installation_actions(manager: ConstructionManager, inst_id: int) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	var inst := manager.installation_by_id(inst_id)
	if inst == null:
		return actions
	if inst.state != Installation.State.ACTIVE and inst.state != Installation.State.INACTIVE:
		return actions
	var active := inst.state == Installation.State.ACTIVE
	if inst.type_id == "matter_converter":
		for resource in ["biomass", "ore"]:
			actions.append({
				"kind": "convert",
				"inst_id": inst_id,
				"resource": resource,
				"label": "Converter biomassa" if resource == "biomass" else "Converter minério",
				"enabled": active,
				"reason": "" if active else "not_active",
			})
	elif inst.type_id == "space_elevator":
		for resource in EconomyConfig.RESOURCES:
			actions.append({
				"kind": "send",
				"inst_id": inst_id,
				"resource": resource,
				"label": "Enviar %s à nave" % ConstructionConfig.RESOURCE_LABELS[resource],
				"enabled": active,
				"reason": "" if active else "not_active",
			})
	var target := inst.level + 1
	if target <= manager.config.max_upgrade_level():
		var err := manager.validate_upgrade(inst_id)
		actions.append({
			"kind": "upgrade",
			"inst_id": inst_id,
			"label": "Evoluir para N%d\n%s" % [target, price_text(manager.config.upgrade_cost(target))],
			"enabled": err == "",
			"reason": err,
		})
	var power_err := manager.validate_power(inst_id, not active)
	actions.append({
		"kind": "power",
		"inst_id": inst_id,
		"on": not active,
		"label": "Desligar" if active else "Ligar",
		"enabled": power_err == "",
		"reason": power_err,
	})
	var pending := manager.has_pending_items(inst)
	actions.append({
		"kind": "demolish",
		"inst_id": inst_id,
		"label": "Desmontar",
		"enabled": not pending,
		"reason": "has_pending_items" if pending else "",
	})
	return actions


## Texto de erro para o jogador (código desconhecido devolve o próprio código).
static func error_text(code: String) -> String:
	return ERROR_TEXT.get(code, code)


## Número de colunas que cabe na largura dada, entre 1 e a quantidade de itens.
static func columns_for(item_count: int, available_width: float) -> int:
	if item_count <= 1:
		return 1
	var fit := int(floor((available_width + GAP) / (BUTTON_MIN_WIDTH + GAP)))
	return clampi(fit, 1, item_count)


## Posição do menu: tenta acima, abaixo, à direita e à esquerda do ponto; escolhe a primeira que
## fica dentro da área visível e não cobre áreas reservadas. Se nenhuma servir, usa a primeira limitada à área.
## avoid: área que o menu não deve cobrir se houver espaço (o alcance da torre). Vazia = ignorada.
static func clamp_position(anchor: Vector2, menu_size: Vector2, viewport: Vector2, reserved: Array[Rect2], avoid := Rect2()) -> Vector2:
	if avoid.has_area():
		var c := avoid.get_center()
		var around: Array[Vector2] = [
			Vector2(c.x - menu_size.x * 0.5, avoid.position.y - menu_size.y - AVOID_GAP),
			Vector2(c.x - menu_size.x * 0.5, avoid.end.y + AVOID_GAP),
			Vector2(avoid.end.x + AVOID_GAP, c.y - menu_size.y * 0.5),
			Vector2(avoid.position.x - menu_size.x - AVOID_GAP, c.y - menu_size.y * 0.5),
		]
		var blocks: Array[Rect2] = reserved.duplicate()
		blocks.append(avoid)
		for p in around:
			var free := p.clamp(Vector2.ZERO, (viewport - menu_size).max(Vector2.ZERO))
			var rect := Rect2(free, menu_size)
			if not blocks.any(func(r: Rect2) -> bool: return r.intersects(rect)):
				return free
	var w := menu_size.x
	var h := menu_size.y
	var candidates := [
		Vector2(anchor.x - w * 0.5, anchor.y - h - ANCHOR_GAP),
		Vector2(anchor.x - w * 0.5, anchor.y + ANCHOR_GAP),
		Vector2(anchor.x + ANCHOR_GAP, anchor.y - h * 0.5),
		Vector2(anchor.x - w - ANCHOR_GAP, anchor.y - h * 0.5),
	]
	var fallback := Vector2.ZERO
	for i in candidates.size():
		var p: Vector2 = candidates[i]
		p.x = clampf(p.x, 0.0, maxf(0.0, viewport.x - w))
		p.y = clampf(p.y, 0.0, maxf(0.0, viewport.y - h))
		if i == 0:
			fallback = p
		var rect := Rect2(p, menu_size)
		var blocked := false
		for r in reserved:
			if r.intersects(rect):
				blocked = true
				break
		if not blocked:
			return p
	return fallback


# --- Estado e UI ------------------------------------------------------------------------

func is_open() -> bool:
	return _open


## Verdadeiro se o ponto de tela está sobre o menu aberto.
func contains_screen_point(p: Vector2) -> bool:
	return _open and get_global_rect().has_point(p)


## Número de botões de ação atualmente exibidos (sem Cancelar).
func action_button_count() -> int:
	return _grid.get_child_count() - 1 if _grid != null else 0


## Abre o menu com as ações dadas, perto da posição de tela do alvo.
func open(title: String, actions: Array[Dictionary], anchor_screen: Vector2, viewport: Vector2, reserved: Array[Rect2], avoid := Rect2()) -> void:
	_ensure_ui()
	_title.text = title
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for action in actions:
		_grid.add_child(_make_button(action))
	_grid.add_child(_make_cancel_button())
	_grid.columns = columns_for(actions.size() + 1, viewport.x - 2 * VIEW_MARGIN - 2 * PADDING)
	visible = true
	_open = true
	reset_size()
	var est := get_combined_minimum_size()
	size = est
	position = clamp_position(anchor_screen, est, viewport, reserved, avoid)


func close(emit_closed := true) -> void:
	if not _open:
		return
	_open = false
	visible = false
	if emit_closed:
		closed.emit()


func _ensure_ui() -> void:
	if _title != null:
		return
	theme = UiStyle.theme()
	add_theme_stylebox_override("panel", UiStyle.panel())
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, PADDING)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", GAP)
	margin.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 16)
	UiStyle.tab_title(_title)
	column.add_child(_title)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	column.add_child(_grid)
	visible = false


func _make_button(action: Dictionary) -> Button:
	var b := Button.new()
	b.text = str(action.get("label", ""))
	b.icon = _icon_for(action.get("kind", ""))
	if action.get("kind", "") == "build":
		b.icon = thumbnail(action.type_id)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 52)
	b.custom_minimum_size = Vector2(BUTTON_MIN_WIDTH, BUTTON_HEIGHT)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.disabled = not action.get("enabled", true)
	if b.disabled:
		var reason := str(action.get("reason", ""))
		if reason != "":
			# Em toque não há hover: o motivo aparece no próprio botão, em linhas que não alargam o menu.
			b.text += "\n" + error_text(reason)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(_on_action_pressed.bind(action))
	return b


func _make_cancel_button() -> Button:
	var b := Button.new()
	b.text = "Cancelar"
	b.icon = _icon_for("cancel")
	b.custom_minimum_size = Vector2(BUTTON_MIN_WIDTH, BUTTON_HEIGHT)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func(): close(true))
	return b


func _on_action_pressed(action: Dictionary) -> void:
	# Defesa: ação desabilitada nunca é emitida, mesmo se o sinal do botão for disparado.
	if not action.get("enabled", true):
		return
	close(false)
	action_chosen.emit(action)


## Miniatura da construção, recortada da própria imagem do jogo.
static func thumbnail(type_id: String, level := 1) -> Texture2D:
	var tex := AtlasTexture.new()
	tex.atlas = SpriteBook.texture(ConstructionArt.building_sprite(type_id, level))
	if ConstructionArt.TOWER_TYPES.has(type_id):
		tex.atlas = _with_turret(type_id, level)
	tex.region = Rect2(30, 90, 280, 290)
	return tex


## Base e arma da torre juntas numa só imagem.
static func _with_turret(type_id: String, level := 1) -> Texture2D:
	var image := SpriteBook.texture(ConstructionArt.building_sprite(type_id, level)).get_image()
	var turret := SpriteBook.texture(ConstructionArt.turret_sprite(type_id, 4, level)).get_image()
	for part: Image in [image, turret]:
		if part.is_compressed():
			part.decompress()
		part.clear_mipmaps()
		part.convert(Image.FORMAT_RGBA8)
	image.blend_rect(turret, Rect2i(Vector2i.ZERO, turret.get_size()), Vector2i.ZERO)
	return ImageTexture.create_from_image(image)


## Ícone da ação: losango na cor do tipo.
func _icon_for(kind: String) -> Texture2D:
	var color: Color = KIND_COLORS.get(kind, Color.WHITE)
	var img := Image.create_empty(22, 22, false, Image.FORMAT_RGBA8)
	for y in 22:
		for x in 22:
			var d := absi(x - 11) + absi(y - 11)
			if d <= 10:
				img.set_pixel(x, y, color.lightened(0.5) if d >= 9 else color.darkened((y - 4) / 40.0))
	return ImageTexture.create_from_image(img)
