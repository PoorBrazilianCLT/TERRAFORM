## Um míssil em voo. Dano e alcance são os da torre no momento do lançamento.
class_name Missile
extends RefCounted

## Centro da torre que lançou, em blocos: a busca de novo alvo usa o alcance dela.
var origin: Vector2
var tower_range: float
var damage: int
var speed: float
var target: Creature
## Posição na grade.
var position: Vector2
