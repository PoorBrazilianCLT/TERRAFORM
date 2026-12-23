## Estado de uma instalação em um ponto de extração. Dados puros, sem nós.
class_name Installation
extends RefCounted

## Implantando: não produz nem consome. Ativa: operacional. Desligada: sem energia, não produz nem consome,
## e religa sozinha quando houver energia, salvo se foi o jogador que desligou (GDD seção 6). Desmontando: ainda ocupa o ponto.
## Evoluindo: não opera até concluir.
enum State { IMPLANTING, ACTIVE, INACTIVE, DEMOLISHING, UPGRADING }

var id: int
var type_id: String
## Nível atual (1 a 4). Sobe só ao concluir a evolução.
var level: int = 1
## Tudo o que foi gasto nesta instalação (construção e evoluções), base da devolução na desmontagem.
var invested: Dictionary = {"biomass": 0, "energy": 0, "ore": 0}
var point_index: int
var footprint: Rect2i
var state: State = State.IMPLANTING
## Verdadeiro se o jogador desligou: só ele religa.
var manual_off := false
## Segundos restantes da fase atual (implantação, evolução ou desmontagem).
var timer: float = 0.0
## Duração total da fase atual, para calcular o progresso (apenas leitura para a apresentação).
var duration: float = 0.0
## Ordem de criação, usada depois para o desligamento por antiguidade.
var order: int = 0
