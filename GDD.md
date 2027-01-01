# TERRAFORM — Game Design Document
**Versão:** 0.3 (MVP, atualizado em 28/12/2026) | **Motor:** Godot 4.8 | **Linguagem:** GDScript | **Plataforma:** Android, landscape, touch

> Este documento registra regras aprovadas e pendências. Não inventar regras para preencher lacunas. Valores explicitamente provisórios devem permanecer configuráveis.

## 1. Visão do jogo
Terraform é um jogo casual de estratégia, construção e Tower Defense. A humanidade envia expedições para terraformar planetas alienígenas, extrair recursos, construir infraestrutura e resistir a criaturas hostis. A nave-mãe é o centro estratégico e repositório entre missões. Não há população humana como entidades jogáveis.

Referências de inspiração: Monument Valley, Age of Empires II, SimCity 3000, RollerCoaster Tycoon, Diablo II, Star Trek clássico e StarCraft. São referências de sensação e direção, não para copiar IPs.

## 2. Direção visual
Ficção científica estilizada, detalhada, sem realismo extremo ou aparência infantil. Tecnologia humana industrial integrada a ambientes alienígenas vivos: estruturas metálicas, módulos e luzes funcionais; vegetação exótica, cristais, fungos e rochas. Paleta: terracota, verdes orgânicos, aço azulado, azul energético e dourado. Câmera isométrica fixa/ortográfica, sem rotação, com zoom e arraste. Ambiente e edifícios preferencialmente em sprites pré-renderizados; efeitos podem ser em tempo real. Criaturas originais inspiradas em artrópodes. Modelos-base compartilhados com variação de paleta/textura por planeta.

### Referência visual aprovada (26 a 28/12/2026)
- Edificações sobre bases quadradas com contorno neon ciano, janelas acesas, domos, cristais e esferas de vidro; selo hexagonal com ícone e nível sob cada uma.
- Painéis escuros com borda neon; o terreno pode variar em relação à imagem de referência.
- Torres e criaturas com movimento fluido: a torre acompanha o alvo girando suavemente.
- Caminho de terra marcada pelo tráfego das criaturas, sem setas nem letras sobre ele. Fora da área, três setas suaves indicam a entrada e a saída.
- Vegetação apenas decorativa em todo o mapa, inclusive na área de construção; não bloqueia nada.

## 3. MVP e plataforma
- Godot 4.8, GDScript (não .NET/C#).
- Android, orientação horizontal, controles por toque.
- Protótipo jogável de um planeta/uma fase.
- Deve demonstrar mapa, rota, pontos de extração, construção, economia de três recursos, elevador espacial, torre, criatura, roubo/recuperação, ondas e vitória/derrota.
- Não integrar redes corporativas, sistemas empresariais ou dados internos.
- Não adicionar mecânicas/edifícios sem aprovação. Assets finais e monetização real ficam fora do MVP.

## 4. Mapa e rota
Mapa de 32×32 blocos, dividido em **8×8 módulos de 4×4 blocos** (64 módulos; ampliado em 23/12/2026). Origem (0,0) no canto superior esquerdo da matriz. Câmera isométrica fixa. Cada módulo é indivisível e tem um único uso:

| Código | Uso |
|---|---|
| P | Caminho das criaturas; não recebe construção |
| M | Extração de minério |
| B | Extração de biomassa (produtor de biomassa ou gerador) |
| L | Livre para torres e auxiliares |

Construções ocupam um módulo inteiro, alinhado à grade, sem sobreposição. O caminho ocupa módulos inteiros, é contínuo pelas laterais (nunca só na diagonal) e tem curvas de 90°. Entrada e saída se estendem além da grade e fazem parte da rota.

### Direção da rota
Cada fase tem sua própria rota, fixa durante a partida. **Na tela, em perspectiva isométrica, as criaturas sempre vêm do alto à esquerda e seguem para baixo à direita.** Na matriz, isso equivale a entrar pela borda esquerda (coluna 0) e sair pela borda direita (coluna 7) ou combinação que produza o mesmo sentido na tela.

### Rota aprovada do primeiro planeta
```
     c0 c1 c2 c3 c4 c5 c6 c7
r0:   L  M  L  L  L  L  L  L
r1:   P  P  L  L  L  L  L  L    entrada (alto, à esquerda da tela)
r2:   L  P  P  B  L  L  L  L
r3:   L  L  P  P  M  L  L  L
r4:   L  L  L  P  P  P  B  L
r5:   L  L  L  L  B  P  P  L
r6:   L  L  L  L  L  B  P  P    saída (embaixo, à direita da tela)
r7:   L  L  L  L  L  L  L  L
```
Waypoints em blocos: (1,5) → (5,5) → (5,9) → (9,9) → (9,13) → (13,13) → (13,17) → (21,17) → (21,21) → (25,21) → (25,25) → (29,25). Largura 4. Totais: 13 P, 2 M, 4 B, 45 L. São seis pontos de extração (24/12/2026): dois de minério e quatro de biomassa/energia, à escolha do jogador.

A quantidade e a posição dos pontos M e B são **PROVISÓRIAS** até a simulação da economia. O corredor completo, inclusive curvas, é bloqueado para construção.

## 5. Extração e construção
- Pontos de extração específicos, em quantidade variável por mapa e próximos ao caminho.
- Cada ponto aceita **uma instalação por vez**.
- Ponto de minério recebe extrator de minério refinado.
- Ponto de biomassa permite escolher entre produtor de biomassa ou gerador de energia.
- Produtores/extratores não podem ser posicionados livremente.
- Construção/evolução: 10 segundos. Desmontagem: 10 segundos e devolução, ao estoque local da fase, de 50% de todos os recursos gastos no prédio, incluindo evoluções. O item premium não é devolvido.
- Conversor e elevador só podem ser desmontados depois que toda a fila terminar.
- Instalações em implantação não produzem nem consomem.
- Criaturas não atacam nem destroem construções.

## 6. Recursos e economia
| Recurso | Cor |
|---|---|
| Biomassa | Verde |
| Energia | Amarelo |
| Minério refinado | Azul |

Estoque centralizado e ilimitado. Toda produção é creditada no estoque central; não há estoque real separado por edifício. Criaturas retiram recursos do estoque central. Orbes visuais podem retornar pelo caminho e ser recolhidos pela instalação compatível mais próxima. Envio ao elevador debita o estoque central. Nenhuma criatura rouba minério.

### Estoque inicial
| Biomassa | Energia | Minério |
|---:|---:|---:|
| 50 | 300 | 300 |

### Custos por nível adquirido (valores iniciais)
| Nível | Energia | Minério |
|---|---:|---:|
| N1 | 50 | 50 |
| N2 | 100 | 100 |
| N3 | 150 | 150 |
| N4 Premium | 50 | 50 |

Paga-se o custo integral do nível de destino, não a diferença (N1→N2 = 100 de cada; N2→N3 = 150 de cada). Valores **PROVISÓRIOS**, sujeitos a balanceamento. N1–N3 são acessíveis sem pagamento real; N4 é premium (seção 12). O jogo deve ser integralmente jogável sem gastar dinheiro.

### Produção por ciclo de 10s
| Nível | Produção |
|---|---:|
| N1 | 10 |
| N2 | 14 |
| N3 | 18 |
| N4 | 22 |

Tabela genérica para produtores/extratores, exceto geradores.

### Consumo operacional por ciclo de 10s
| Nível | Consumo de energia |
|---|---:|
| N1 | 1 |
| N2 | 2 |
| N3 | 3 |
| N4 | 1 |

Todas as construções operacionais, inclusive elevador, consomem energia. Inativas não produzem nem consomem. Produção e consumo devem ser calculados no mesmo ciclo, sem favorecimento artificial de ordem.

### Geradores por ciclo de 10s
| Nível | Consome | Produz | Saldo |
|---|---:|---:|---:|
| N1 | 1 | 10 | +9 |
| N2 | 2 | 14 | +12 |
| N3 | 3 | 18 | +15 |
| N4 | 1 | 22 | +21 |

### Falta de energia
O jogador decide o que construir; o jogo administra a falta de energia.

- O HUD mostra o estoque e o saldo por ciclo (ex.: "259, +3 por ciclo") e avisa antes de faltar.
- **Desligamento automático**, quando estoque mais geração não cobrem o consumo do ciclo: (1) auxiliares; (2) extratores e produtores de biomassa; (3) torres, por último. Em cada grupo, o mais recente primeiro. Geradores nunca desligam automaticamente.
- **Religamento automático**, um prédio por vez, na ordem inversa (torres primeiro), quando houver energia para cerca de 3 ciclos (**PROVISÓRIO**).
- **Ligar/Desligar manual**, opcional, com um toque. O que o jogador desligou só o jogador religa.
- Filas de conversor e elevador ficam paradas enquanto o prédio está desligado e continuam de onde pararam.
- Centro de Pesquisa desligado impede o que depende dele, mas não rebaixa edifícios existentes.

## 7. Edificações
Categorias:
- Produção: produtor de biomassa, gerador, extrator de minério.
- Defesa: metralhadora, laser, lança-chamas, lançador de mísseis.
- Auxiliares: elevador espacial (obrigatório), Centro de Pesquisa e Desenvolvimento, conversor de matéria, Estação de Recuperação.

Não adicionar radar, centro logístico ou outras construções sem aprovação.

### Centro de Pesquisa e Desenvolvimento
Construção de pré-requisito: não produz nada. O próprio Centro evolui sem depender de outro.

- **Nível 1:** só as torres comuns exigem um Centro N1 ativo. Produção e auxiliares N1 podem ser construídos desde o início.
- **Níveis 2 e 3:** evoluir qualquer edificação exige um Centro ativo do mesmo nível ou superior.

As **torres N4 (premium)** são construídas diretamente, sem Centro de Pesquisa.

### Conversor de matéria
Conversão manual de biomassa ou minério em energia:
| Nível | Entrada por lote | Saída | Vagas na fila | Tempo por lote |
|---|---:|---:|---:|---:|
| N1 | 10 | 10 | 10 | 6 s |
| N2 | 10 | 10 | 14 | 4 s |
| N3 | 10 | 10 | 18 | 2 s |
| N4 | 10 | 10 | 22 | 1 s |

Sem perda na conversão. Filas independentes; múltiplos conversores operam em paralelo. Biomassa e minério podem entrar na mesma fila em lotes separados, processados sequencialmente. A entrada é debitada ao enfileirar; não há cancelamento nem reembolso.

### Elevador espacial
Um único elevador envia **biomassa, energia e minério**, a critério do jogador; não há um elevador por recurso. Envio manual por fila, em lotes de 10 orbes; vagas e tempo por lote dependem do nível (tabela abaixo). Consumo de energia por ciclo de 10s, não por lote. Limite de envio por recurso/fase: 1.000 orbes. Não pode enviar e retirar durante a mesma fase.

Há uma fila única para os três recursos, na ordem dos pedidos; o débito ocorre ao enfileirar. O total enviado e o limite de 1.000 pertencem à fase, não ao prédio: desmontar o elevador não os apaga nem devolve os orbes enviados.

Os orbes enviados só ficam disponíveis na nave-mãe se a fase for vencida (seção 11); caso contrário, são descartados. O saldo que a nave já tinha é preservado. Saldo da nave pode apoiar fases seguintes, com limite inicial adicional de 300 por categoria (ajustável).

| Nível | Vagas na fila | Capacidade | Tempo por lote |
|---|---:|---:|---:|
| N1 | 10 | 100 | 6 s |
| N2 | 14 | 140 | 4 s |
| N3 | 18 | 180 | 2 s |
| N4 | 22 | 220 | 1 s |

### Estação de Recuperação
Acelera retorno de orbes roubados. Bônus cumulativo calculado sobre velocidade original, não composto. Máximo duas por fase.
| Nível | Bônus | Consumo/ciclo |
|---|---:|---:|
| N1 | +10% | 1 |
| N2 | +25% | 2 |
| N3 | +50% | 3 |
| N4 | +75% | 1 |

Duas N1=+20%; duas N3=+100%; duas N4=+150%.

## 8. Criaturas e roubo
| Categoria | Porte | HP | Comportamento |
|---|---|---:|---|
| Infiltradora | Pequena | 300 | Rouba só biomassa |
| Saqueadora | Média | 500 | Recurso mais próximo |
| Brutamontes | Grande | 1000 | Recurso mais próximo |
| Blindada | Grande | 800 | Rouba só energia |
| Predadora | Média | 600 | Recurso próximo e orbes abandonados |
| Adaptável | Média | 500 | Recurso mais próximo |

Quantidade roubada (aprovada em 23/12/2026, a balancear): pequenas 1 orbe; médias 3; grandes 5; se o estoque tiver menos, levam o que houver. Cada criatura rouba uma vez e leva um só tipo de recurso. Nenhuma criatura rouba minério. Infiltradora sem biomassa e Blindada sem energia seguem sem roubar outro recurso. Outras categorias procuram biomassa/energia. Criaturas são instintivas, não destroem edifícios e surgem gradualmente nas fases iniciais. Velocidade inicial de todas: 1 bloco/s, configurável. Valores individuais e resistências ainda poderão ser ajustados.

### Roubo e recuperação
Orbes são retirados do estoque central. Instalações concluídas só podem sofrer roubo 3s após a conclusão. Roubo só é definitivo se a criatura alcançar a saída. Se morrer, os orbes retornam lentamente pelo caminho percorrido. Estação acelera retorno.

Regras aprovadas em 23/12/2026:
- **Onde:** ao passar pelo ponto do caminho mais próximo de um produtor de biomassa ou gerador concluído. A criatura não sai do caminho nem para. Sem esses prédios, não há roubo.
- **Volta:** 0,5 bloco/s (a balancear), até o primeiro prédio compatível no caminho de volta. Se não houver nenhum, os orbes vão até a entrada e são devolvidos ao estoque.
- **Orbes caídos:** outra criatura de mãos vazias pode recolhê-los, se roubar aquele recurso. A Predadora pode juntar orbes do mesmo recurso mesmo já carregando, até 4.

## 9. Torres e combate
Cada torre seleciona independentemente a criatura fisicamente mais próxima dentro do alcance. Torres podem atacar o mesmo alvo. Ao morrer o alvo, seleciona outro.

Dano por intervalo de 0,5s:
| Torre | N1 | N2 | N3 | N4 |
|---|---:|---:|---:|---:|
| Metralhadora | 10 | 30 | 50 | 80 |
| Laser | 20 | 60 | 100 | 160 |
| Lança-chamas | 10 | 30 | 50 | 80 |

DPS: metralhadora 20/60/100/160; laser 40/120/200/320; lança-chamas 20/60/100/160 por inimigo na área. Metralhadora e laser atingem um alvo; lança-chamas todos na área, que é o próprio alcance da torre.

Mísseis: um alvo por disparo, teleguiados, lançamento a cada 1,5s em todos os níveis. Dano no impacto: N1=50, N2=90, N3=140, N4=200. Se alvo morrer antes do impacto, míssil procura outro alvo dentro do alcance operacional da torre; após retarget, continua mesmo se o alvo sair do alcance. Sem alvo alternativo, o míssil some sem causar dano.

Alcance medido em blocos, a partir do centro da torre. Base no N1 (aprovada em 23/12/2026, a balancear): lança-chamas 5; laser 5; metralhadora 6; mísseis 8. Progressão sobre a base, igual para todas: N2 +10%; N3 +20%; N4 +30%. Mostrar círculo de alcance quando selecionada/posicionada. Dano contínuo independente de FPS. Criaturas têm barra de vida; ao chegar a zero, caem/desaparecem e os orbes retornam.

## 9-A. Interface
- **Envio de orbes (alto, à esquerda):** uma linha por recurso, com botão de envio, barra na cor do recurso, com riscos nas metas 100/200/300, e o total enviado.
- **Conversor (abaixo do envio, só com conversor construído):** botões biomassa → energia e minério → energia; fila em quadrados, em duas fileiras.
- **Elevador:** fila em quadrados, em duas fileiras.
- **Estoque (alto, à direita):** só ícone e quantidade; o aviso de energia baixa continua.
- **Elevador (base, à esquerda)** e **ondas (base, à direita).** As abas Instalações/Conversões foram removidas.
- **Obras e avisos:** abaixo do estoque, só aparecem quando há conteúdo.
- **Molduras (revisadas em 31/12/2026):** painéis e botões chanfrados em 45°, fundo azul-ardósia translúcido, borda com brilho em camadas e filete interno; título em aba. Cores: ciano (geral), dourado (conquistas/energia), verde (biomassa), azul (minério), coral (alerta).
- **Insígnias:** hexágono na cor da categoria, com um símbolo próprio por construção: amarelo/dourado para as que coletam recursos (minério: picareta; biomassa: planta; energia: raio), vermelho para as de ataque e roxo para as de auxílio.
- **Construção sem confirmação:** escolher o tipo no menu já constrói e debita; o custo aparece no título do menu.

## 9-B. Seleção de planeta (aprovada em 31/12/2026)
- O jogo abre na tela de seleção de planeta, com música ambiente própria e sons de seleção (modelo em `referencias/fases/`).
- Dez planetas, nesta ordem: 01 Veridia (Floresta Temperada, fácil), 02 Kharak (Deserto Árido, médio), 03 Krios (Tundra Congelada, médio), 04 Ignis (Mundo Vulcânico, difícil), 05 Sporos (Pântano Alienígena, médio), 06 Pelagos (Arquipélago Oceânico, fácil), 07 Prismia (Cânions de Cristal, difícil), 08 Miasma (Pântano Corrosivo, extremo), 09 Stratos (Planalto das Nuvens, médio), 10 Noxis (Estepes de Obsidiana, extremo).
- O botão "Planetas" volta a esta tela: na partida, só com o jogo pausado; na tela de fim de fase, ao lado de "Jogar de novo".
- O mapa atual é o planeta 1 (Veridia). Os demais ficam com o botão desabilitado até terem mapa.
- Pontos de biomassa/energia são representados por uma fenda geotérmica com rochas, vegetação e fumaça.

## 10. Ondas e fases
10 ondas por fase; quantidades: 2, 4, 6, 8, 10, 12, 14, 16, 18, 20. Intervalo padrão 90 s, configurável. Composição pode variar; protótipo pode usar somente Infiltradoras. Painel mostra ondas e quantidade. Pausa, velocidade normal e acelerada. Duração-alvo 10–30 minutos. Rota única no MVP; bifurcações futuras.

Regras aprovadas em 23/12/2026 (valores a balancear):
- **Limite de roubo (24/12/2026):** a fase é perdida quando 10 orbes roubados saem do mapa com as criaturas. Orbes recuperados não contam.
- **Envio rápido:** com o elevador construído, tocar no ícone do recurso no painel da nave enfileira um lote. Com um conversor construído, um painel logo abaixo enfileira biomassa ou minério no conversor ativo com mais vagas livres.
- **Preparação:** 120 s antes da primeira onda. O intervalo de 90 s conta do início de uma onda ao início da seguinte.
- **Entrada:** uma criatura a cada 2 s, alternando entre as categorias da onda.
- **Composição:** ondas 1–2 Infiltradora; 3–4 entra a Saqueadora; 5–6 Predadora e Adaptável; 7–8 Blindada; 9–10 Brutamontes.
- **Pausa:** o tempo para, e as ordens de construção continuam aceitas. **Velocidade acelerada:** 2x.
- **Fim da fase:** depois da última criatura, há 60 s para enviar o que falta, ou o jogador toca em "Encerrar". Só contam os lotes que terminaram de subir.

## 11. Vitória e derrota
Ao fim das ondas, o resultado depende da quantidade de orbes enviados à nave-mãe durante a partida. Valores **PROVISÓRIOS**, a definir no balanceamento:

| Nível | Enviar de cada recurso |
|---|---:|
| Bronze (vence a fase) | 100 |
| Prata | 200 |
| Ouro | 300 |

Se nem o Bronze for atingido, a fase não é concluída e todos os orbes enviados nela são descartados. Não há exigência de estoque local mínimo ao final.

## 12. Monetização e progressão
Jogo gratuito com compras opcionais: itens estéticos e torres premium (N4). Todas as conquistas podem ser obtidas sem dinheiro real.

- **Loja:** fica na nave-mãe. As torres premium podem ser compradas com orbes acumulados na nave ou com dinheiro real.
- **Consumível:** cada torre premium é um item do inventário, gasto ao ser usado na partida. Perder ou reiniciar a fase não devolve o item.
- **Vantagens:** em geral, torres N4 são mais fortes e têm menor custo de operação.
- **Uso:** construção direta em módulo livre, sem Centro de Pesquisa, gastando o item e o custo N4 da seção 6.

No MVP, N4 vale só para torres; os valores N4 das demais edificações ficam como referência futura. Evitar pay-to-win severo. Não implementar pagamentos reais no MVP.

## 13. Fora do MVP
Múltiplos planetas completos, bifurcações, IA complexa, todas as criaturas, loja/pagamentos, assets finais e edifícios não aprovados.

## 14. Pendências — não inventar
1. ~~Alcance-base das torres~~ — definido na seção 9; ajustar no balanceamento.
2. ~~Míssil sem alvo alternativo~~ — definido na seção 9. Falta aprovar a velocidade do míssil (provisória: 10 blocos/s).
3. Resistências por torre? (A quantidade de orbes por criatura está na seção 8.)
4. Quantidade e posição finais dos pontos de extração do primeiro planeta (simular a economia).
5. Valores finais de Bronze, Prata e Ouro. (Composição inicial das ondas na seção 10, a balancear.)
6. Preços da loja e detalhes do inventário premium.

## 15. Critérios de aceite
Mapa/rota corretos; caminho bloqueado; uma instalação por ponto; escolha biomassa/energia no ponto adequado; extrator de minério; tempos/custos corretos; três estoques; ciclos e falta de energia; combate; criaturas e roubo restrito; recuperação; elevador único com três recursos; ondas; vitória/derrota; interface landscape/touch; exportação e execução em Android.
