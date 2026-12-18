## Estado de uma instalação em um ponto de extração. Dados puros, sem nós.
class_name Installation
extends RefCounted

## Implantando: não produz nem consome. Ativa: operacional. Desligada: sem energia, não produz nem consome,
## e não reativa sozinha (GDD seção 6). Desmontando: ainda ocupa o ponto.
enum State { IMPLANTING, ACTIVE, INACTIVE, DEMOLISHING }

var id: int
var type_id: String
## Nível atual (1 a 4). Evolução ainda não implementada: sempre 1.
var level: int = 1
var point_index: int
var footprint: Rect2i
var state: State = State.IMPLANTING
## Segundos restantes da fase atual (implantação ou desmontagem).
var timer: float = 0.0
## Duração total da fase atual, para calcular o progresso (apenas leitura para a apresentação).
var duration: float = 0.0
## Ordem de criação, usada depois para o desligamento por antiguidade.
var order: int = 0
