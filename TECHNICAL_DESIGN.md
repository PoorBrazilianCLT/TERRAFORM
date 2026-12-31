# TERRAFORM — Technical Design Document
**Versão:** 0.2 | **Godot:** 4.8 | **GDScript** | **Plataforma:** Android landscape/touch

## 1. Objetivo e princípios
Este documento define a implementação do `GDD.md`; não altera regras. Separar responsabilidades, dados e interface; manter simulação independente de FPS; testar regras sem depender de animações; evitar overengineering; entregar etapas executáveis. Usar APIs compatíveis com Godot 4.8.

## 2. Estrutura sugerida
```text
TERRAFORM/
├── CLAUDE.md
├── GDD.md
├── TECHNICAL_DESIGN.md
├── README.md
├── project.godot
├── scenes/{main,planet,buildings,creatures,towers,interface}/
├── scripts/{core,economy,construction,map,movement,combat,waves,resources,ui}/
├── data/{economy,buildings,creatures,towers,waves,missions}/
├── assets/{environment,buildings,creatures,effects,interface}/
└── tests/
```
Ajustar somente com justificativa e atualizar a documentação. Não criar pastas vazias sem necessidade.

## 3. Sistemas
- **GameManager:** estado da sessão (preparação, execução, pausa, vitória, derrota), reinício e coordenação.
- **MapManager/PathManager:** grade 32×32, conversão grade/tela, rota por waypoints, corredor de largura 4, máscara de células bloqueadas, ocupação e validação de construção.
- **EconomyManager:** estoque central de biomassa/energia/minério, créditos/débitos, ciclo de 10s, produção/consumo e política de energia.
- **ConstructionManager:** validação, custos, temporizadores, estados de construção/evolução/desmontagem, ordem de criação e limite de uma instalação por ponto.
- **BuildingData:** dados por tipo/nível, custo, consumo, produção e estado.
- **Creature/CreatureData:** HP, velocidade, categoria, capacidade, progresso na rota, estado e seleção de recurso.
- **CombatManager/Tower:** aquisição de alvo, alcance, dano temporal, área do lança-chamas e mísseis com retarget.
- **OrbRecoveryManager:** cargas roubadas, retorno pela rota, recolhimento por criatura e crédito no estoque central.
- **WaveManager:** agenda de ondas, composição, intervalo, progresso, janela final e resultado; é quem avança as criaturas. `GameLayer` controla pausa e velocidade por `Engine.time_scale` e mostra o resultado. O saldo da nave é gravado em `user://nave_mae.cfg` a cada vitória.
- **SpaceElevator:** fila única de pedidos para os três recursos, validação de saldo, limite e capacidade.
- **MatterConverter:** filas independentes, lotes de 10, conversão e temporização.
- **UIManager:** apresentação de estoque, ondas, metas, estados e comandos; não contém regras econômicas/de combate.

Não criar um script monolítico. Também não criar uma classe para cada função trivial sem necessidade.

## 4. Grade e projeção
A lógica usa coordenadas inteiras de grade; pixels são apenas renderização. Converter coordenadas para isométrico e vice-versa em funções centralizadas. A ocupação é validada na grade de 8×8 módulos de 4×4 blocos (`ModuleGrid`): toda construção começa no canto de um módulo. Módulo (c, r) tem canto no bloco (4c, 4r) e waypoint em (4c+1, 4r+1). Na tela, x cresce com (coluna − linha) e y com (coluna + linha); validar com essa projeção que a rota vai do alto à esquerda para baixo à direita. Rasterizar o corredor inteiro (inclusive curvas) como células bloqueadas, a partir dos waypoints aprovados. Footprint comum 4×4. Pontos de extração são âncoras e aceitam uma instalação. Testar limites, curvas, sobreposição e bordas. Cada fase tem seu próprio recurso de mapa.

## 5. Dados configuráveis
Preferir Godot `Resource` (`.tres`) tipado e editável no Inspector; JSON pode ser usado para tabelas simples com validação. Uma única fonte de verdade por parâmetro. Sugestão:
- `data/economy/economy_config.tres`
- `data/buildings/*.tres`
- `data/creatures/*.tres`
- `data/towers/*.tres`
- `data/waves/planet_01_waves.tres`
- `data/missions/planet_01_mission.tres`

Externalizar estoque inicial, custos, produção/consumo, geradores, conversão, fila/limites do elevador, tempos, HP/velocidade/carga, dano/intervalos/alcances, ondas, metas e bônus de recuperação. Dados indefinidos devem ser marcados `PROVISIONAL`. Não espalhar números de balanceamento no código nem duplicá-los em arquivos diferentes.

## 6. Simulação temporal
Tempos de referência: economia 10s; construção/evolução/desmontagem 10s; conversor 6/4/2/1s por lote (N1–N4); dano contínuo 0,5s; lançamento de míssil 1,5s; criatura 1 bloco/s; intervalo de onda 90s (preparação 120s). Pausa congela toda simulação. Velocidade acelerada deve acelerar todos os relógios de jogo consistentemente. Usar relógio de jogo centralizado ou timers que respeitem pausa/escala. Definir e testar se o primeiro ciclo ocorre no início ou após 10s; decisão ainda não registrada.

## 7. Economia determinística
Não depender da ordem de atualização de nós. Em cada ciclo:
1. Capturar snapshot de estados e estoques.
2. Calcular produção de produtores e geradores.
3. Calcular consumo das instalações operacionais.
4. Aplicar regra especial dos geradores e política de desligamento.
5. Comitar o resultado no estoque central.
6. Emitir sinais de atualização.

Ordem de desligamento: auxiliares, extratores/produtores, torres; o mais recente primeiro em cada grupo. Religamento automático na ordem inversa, um por ciclo, quando a energia cobrir cerca de 3 ciclos (`PROVISIONAL`, configurável). Distinguir desligamento automático de manual: só o automático religa sozinho.

Impedir energia negativa. Construções inativas não produzem/consomem. A interpretação determinística da produção/consumo simultâneos deve ser documentada e testada, sem vantagem arbitrária baseada na ordem dos nós.

## 8. Construção e estados
Estados mínimos: planejada/implantando, ativa, inativa, desmontando. Construções só operam após completar 10s. Uma instalação por ponto de extração. Validar custos, nível permitido e Centro de Pesquisa. Desmontagem leva 10s e devolve 50% de tudo o que foi gasto no prédio; registrar o total pago por instalação. Bloquear desmontagem com fila pendente. Total enviado à nave e limite de 1.000 pertencem ao estado da fase, não ao serviço do elevador. Centro de Pesquisa ativo: exigido para construir torres N1 e para evoluir qualquer edificação a N2/N3 (nível do Centro ≥ nível de destino), exceto o próprio Centro. Torres N4 dispensam o Centro. Registrar ordem de criação para desligamento por antiguidade.

## 9. Criaturas, combate e orbes
Movimento baseado em progresso ao longo da rota, não navegação livre/física complexa. `RoutePath` converte a distância percorrida (em blocos) em posição, a partir de `PathLayout.get_route_waypoints()`; `CreatureManager` cuida de entrada, movimento, dano, morte e saída, sem nós; `CreatureLayer` só desenha. Toda perda de vida passa por `CreatureManager.damage()`. Dano contínuo por delta/intervalo acumulado, independente de FPS. Torres selecionam alvo mais próximo individualmente. Lança-chamas atinge todos na área. Míssil aplica dano no impacto e segue retarget conforme GDD. `CombatManager` avança no sinal `CreatureManager.stepped`, em passos de até 0,05 s, para não depender do FPS. Cada torre mantém o alvo até ele morrer ou sair do alcance e só então escolhe o mais próximo. Sem alvo, não acumula disparos. Estoque central é autoritativo; orbes no cenário são representação visual. Roubo e recuperação obedecem estritamente ao GDD. `OrbRecoveryManager` avança no sinal `CreatureManager.stepped`: o roubo debita o estoque na hora e só a entrega credita de volta. Roubo, recolhimento e entrega são detectados por cruzamento de posições na rota (posição anterior e atual), para não depender do FPS.

## 10. Interface Android
Landscape, botões/alvos de toque confortáveis, painéis contextuais, zoom e arraste, sem rotação. Sem depender de hover. Exibir alcance da torre selecionada. Validar safe areas, proporções e legibilidade em diferentes resoluções. Interface emite comandos para sistemas. `OrbBar` desenha as barras de envio; `SlotGrid` mostra as filas do elevador e do conversor.

## 10-A. Arte
`tools/art/blender/make_art.py` gera os sprites (`art/sprites`) e o terreno (`art/terrain`, 6 partes). Criaturas: 9 direções × 20 quadros; torres: 32 direções. Extratores (minério, biomassa, energia) têm um sprite por nível: `building_<tipo>_n1` a `n4` (categoria `extractors` do script). As quatro torres também: base `building_<torre>_n<nível>` e arma `turret_<torre>_n<nível>_<direção>` (categorias `mg_game` e `tw_game`, a partir de `referencias/torres`; as pontas dos canos ficam em `ConstructionArt.MUZZLES`). As texturas CC0 ficam em `tools/art/textures` (fora do Git; baixar com `tools/art/download_textures.py`). Gere o terreno de novo se o mapa ou a rota mudarem.

## 11. Salvamento
Separar estado persistente da nave-mãe e estado temporário da missão. O saldo da nave é preservado em caso de falha; só os envios da fase são descartados. Creditar os envios à nave apenas quando o Bronze for atingido. Não persistir estados intermediários desnecessários nem consolidar recursos de missão antes da vitória.

## 12. Testes mínimos
Testar: conversão grade/tela; rota e bloqueio; ponto com uma instalação; custos/tempos; ciclo econômico; falta de energia e ordem; geradores protegidos; roubo por categoria e proibição de roubo de minério; recuperação; seleção de alvo/dano; fila do elevador; vitória/derrota. Incluir casos-limite.

## 13. Etapas de implementação
1. Bootstrap: projeto Godot, configurações, cena principal, pastas, Git.
2. Mapa: grade, isométrico, câmera, rota e bloqueio.
3. Extração/construção: pontos, validação, temporizadores e desmontagem.
4. Economia: três recursos, estoques, ciclos, geradores e desligamento.
5. Auxiliares: Centro de Pesquisa, conversor, elevador, evolução N1–N3 e ligar/religar.
6. Criaturas: rota, HP e categorias iniciais.
7. Combate: torre, aquisição de alvo e dano.
8. Roubo/recuperação.
9. Ondas, metas, vitória/derrota.
10. UI e exportação Android.

Cada etapa termina com versão executável/testável e relatório. A ordem pode mudar por dependência técnica, mas requisitos não podem ser removidos sem aprovação.

## 14. Desempenho
Priorizar Android modesto. Evitar física complexa para caminho fixo, limitar efeitos simultâneos, separar simulação de efeitos. Usar pooling somente se medições justificarem. Medir FPS/memória em dispositivo real antes de otimização prematura.

## 15. Pendências técnicas
Consultar a seção de pendências do GDD. Não decidir silenciosamente alcances de torres, expiração de mísseis, posições finais de extração ou metas finais.

## 16. Relatório por etapa
Claude deve informar: objetivo; arquivos criados/modificados; decisões técnicas; como executar/testar; resultados; limitações; pendências/riscos; confirmação de que regras aprovadas não foram alteradas.
