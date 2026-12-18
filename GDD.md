# TERRAFORM — Game Design Document
**Versão:** 0.1 (MVP) | **Motor:** Godot 4.8 | **Linguagem:** GDScript | **Plataforma:** Android, landscape, touch

> Este documento registra regras aprovadas e pendências. Não inventar regras para preencher lacunas. Valores explicitamente provisórios devem permanecer configuráveis.

## 1. Visão do jogo
Terraform é um jogo casual de estratégia, construção e Tower Defense. A humanidade envia expedições para terraformar planetas alienígenas, extrair recursos, construir infraestrutura e resistir a criaturas hostis. A nave-mãe é o centro estratégico e repositório entre missões. Não há população humana como entidades jogáveis.

Referências de inspiração: Monument Valley, Age of Empires II, SimCity 3000, RollerCoaster Tycoon, Diablo II, Star Trek clássico e StarCraft. São referências de sensação e direção, não para copiar IPs.

## 2. Direção visual
Ficção científica estilizada, detalhada, sem realismo extremo ou aparência infantil. Tecnologia humana industrial integrada a ambientes alienígenas vivos: estruturas metálicas, módulos e luzes funcionais; vegetação exótica, cristais, fungos e rochas. Paleta: terracota, verdes orgânicos, aço azulado, azul energético e dourado. Câmera isométrica fixa/ortográfica, sem rotação, com zoom e arraste. Ambiente e edifícios preferencialmente em sprites pré-renderizados; efeitos podem ser em tempo real. Criaturas originais inspiradas em artrópodes. Modelos-base compartilhados com variação de paleta/textura por planeta.

## 3. MVP e plataforma
- Godot 4.8, GDScript (não .NET/C#).
- Android, orientação horizontal, controles por toque.
- Protótipo jogável de um planeta/uma fase.
- Deve demonstrar mapa, rota, pontos de extração, construção, economia de três recursos, elevador espacial, torre, criatura, roubo/recuperação, ondas e vitória/derrota.
- Não integrar redes corporativas, sistemas empresariais ou dados internos.
- Não adicionar mecânicas/edifícios sem aprovação. Assets finais e monetização real ficam fora do MVP.

## 4. Mapa e rota
Mapa inicial 24×24 blocos; origem (0,0) no canto superior esquerdo. Câmera isométrica fixa. Caminho predeterminado e imutável, largura de referência 4 blocos, com segmentos e curvas de 90°. Não construir no caminho. Fora dele, terreno livre para construções comuns, respeitando grade e sem sobreposição. Construções de produção só nos pontos de extração. Footprint de referência de edifícios: 4×4 blocos.

### Rota aprovada
| Ordem | Ponto | Coordenada |
|---:|---|---|
| 1 | Entrada | (0,3) |
| 2 | Curva 1 | (8,3) |
| 3 | Curva 2 | (8,9) |
| 4 | Curva 3 | (16,9) |
| 5 | Curva 4 | (16,15) |
| 6 | Saída | (23,15) |

A largura/corredor completo, inclusive curvas, deve ser rasterizado e bloqueado para construção. Os waypoints não representam apenas as células ocupadas.

## 5. Extração e construção
- Pontos de extração específicos, em quantidade variável por mapa e próximos ao caminho.
- Cada ponto aceita **uma instalação por vez**.
- Ponto de minério recebe extrator de minério refinado.
- Ponto de biomassa permite escolher entre produtor de biomassa ou gerador de energia.
- Produtores/extratores não podem ser posicionados livremente.
- Construção/evolução: 10 segundos. Desmontagem: 10 segundos e devolução de 50% do custo original.
- Instalações em implantação não produzem nem consomem.
- Criaturas não atacam nem destroem construções.

## 6. Recursos e economia
| Recurso | Cor |
|---|---|
| Biomassa | Verde |
| Energia | Azul |
| Minério refinado | Dourado |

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

A interpretação de que se paga o custo integral do nível adquirido (não a diferença) ainda precisa de confirmação. N1–N3 são acessíveis sem pagamento real; N4 é premium. O jogo deve ser integralmente jogável sem gastar dinheiro.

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

Geradores nunca desligam automaticamente. Por falta de energia, desligar nesta ordem: (1) torres, mais recente primeiro; (2) auxiliares, mais recente primeiro; (3) extratores e produtores de biomassa, mais recente primeiro; (4) geradores nunca. Parar quando a energia gerada superar o consumo restante. Construções desligadas não reativam automaticamente. Centro de Pesquisa desligado impede novas construções/evoluções N2–N4, mas não rebaixa edifícios existentes.

## 7. Edificações
Categorias:
- Produção: produtor de biomassa, gerador, extrator de minério.
- Defesa: metralhadora, laser, lança-chamas, lançador de mísseis.
- Auxiliares: elevador espacial (obrigatório), Centro de Pesquisa e Desenvolvimento, conversor de matéria, Estação de Recuperação.

Não adicionar radar, centro logístico ou outras construções sem aprovação.

### Centro de Pesquisa e Desenvolvimento
Pelo menos um é necessário para evoluir qualquer construção. Centro N1 libera N1; N2 libera N2; N3 libera N3 e N4 premium. Desligado, bloqueia novas construções/evoluções N2–N4; níveis existentes permanecem.

### Conversor de matéria
Conversão manual de biomassa ou minério em energia:
| Nível | Entrada por lote | Saída |
|---|---:|---:|
| N1 | 10 | 5 |
| N2 | 10 | 7 |
| N3 | 10 | 9 |
| N4 | 10 | 10 |

Lotes de 10; cada lote leva 5s; fila máxima 50 unidades por conversor. Filas independentes; múltiplos conversores operam em paralelo. Biomassa e minério podem entrar na mesma fila em lotes separados, processados sequencialmente. Momento do débito e cancelamento ainda pendentes.

### Elevador espacial
Um único elevador envia **biomassa, energia e minério**, a critério do jogador; não há um elevador por recurso. Envio manual por fila, em lotes. Consumo de energia por ciclo de 10s, não por lote. Limite de envio por recurso/fase: 1.000 orbes. Não pode enviar e retirar durante a mesma fase. Recursos enviados durante missão fracassada são perdidos; preservação do saldo que já existia na nave ainda precisa ser definida. Recursos produzidos na fase só são consolidados na nave se vencer. Saldo da nave pode apoiar fases seguintes, com limite inicial adicional de 300 por categoria (ajustável). Também pode haver objetivos secundários/desbloqueios.

| Nível | Fila | Capacidade |
|---|---:|---:|
| N1 | 5 × 10 | 50 |
| N2 | 5 × 15 | 75 |
| N3 | 5 × 30 | 150 |
| N4 | 5 × 50 | 250 |

A semântica exata da fila compartilhada entre recursos e o momento do débito precisam ser confirmados.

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

Pequenas carregam 1 orbe; médias 2–4; grandes 4–6. Nenhuma criatura rouba minério. Infiltradora sem biomassa e Blindada sem energia seguem sem roubar outro recurso. Outras categorias procuram biomassa/energia. Criaturas são instintivas, não destroem edifícios e surgem gradualmente nas fases iniciais. Velocidade inicial de todas: 1 bloco/s, configurável. Valores individuais e resistências ainda poderão ser ajustados.

### Roubo e recuperação
Orbes são retirados do estoque central. Instalações concluídas só podem sofrer roubo 3s após a conclusão. Roubo só é definitivo se a criatura alcançar a saída. Se morrer, os orbes retornam lentamente pelo caminho percorrido; outra criatura pode recolhê-los. Entrega na instalação compatível mais próxima. Estação acelera retorno.

## 9. Torres e combate
Cada torre seleciona independentemente a criatura fisicamente mais próxima dentro do alcance. Torres podem atacar o mesmo alvo. Ao morrer o alvo, seleciona outro.

Dano por intervalo de 0,5s:
| Torre | N1 | N2 | N3 | N4 |
|---|---:|---:|---:|---:|
| Metralhadora | 10 | 30 | 50 | 80 |
| Laser | 20 | 60 | 100 | 160 |
| Lança-chamas | 10 | 30 | 50 | 80 |

DPS: metralhadora 20/60/100/160; laser 40/120/200/320; lança-chamas 20/60/100/160 por inimigo na área. Metralhadora e laser atingem um alvo; lança-chamas todos na área.

Mísseis: um alvo por disparo, teleguiados, lançamento a cada 1,5s em todos os níveis. Dano no impacto: N1=50, N2=90, N3=140, N4=200. Se alvo morrer antes do impacto, míssil procura outro alvo dentro do alcance operacional da torre; após retarget, continua mesmo se o alvo sair do alcance. Expiração sem alvo alternativo ainda pendente.

Alcance medido em blocos. Metralhadora: base aproximada 1,5 bloco. Progressão: N1=1,50; N2=1,65; N3=1,80; N4=1,95. Outras torres terão base própria e mesma progressão, mas bases não definidas. Confirmar medição a partir do centro ou borda. Mostrar círculo de alcance quando selecionada/posicionada. Dano contínuo independente de FPS. Criaturas têm barra de vida; ao chegar a zero, caem/desaparecem e os orbes retornam.

## 10. Ondas e fases
10 ondas por fase; quantidades: 2, 4, 6, 8, 10, 12, 14, 16, 18, 20. Intervalo padrão 2 minutos, configurável. Composição pode variar; protótipo pode usar somente Infiltradoras. Painel mostra ondas e quantidade. Pausa, velocidade normal e acelerada. Duração-alvo 10–30 minutos. Rota única no MVP; bifurcações futuras.

## 11. Vitória e derrota
Vitória exige completar as ondas e simultaneamente enviar à nave-mãe e manter no estoque local:
| Recurso | Enviado | Estoque local final |
|---|---:|---:|
| Biomassa | 300 | 500 |
| Minério | 300 | 500 |
| Energia | 300 | 500 |

Valores iniciais/provisórios para todos os mapas. Falha se não cumprir tudo ao fim. Bronze/Prata/Ouro fora do MVP. Itens premium consumidos em missão fracassada são perdidos. Envios da missão fracassada também são perdidos; saldo prévio da nave ainda precisa de definição.

## 12. Monetização e progressão futura
Free-to-play com compras opcionais, instalações/conteúdos premium e consumíveis. N4 premium. O jogo deve ser completo sem gastar dinheiro e evitar pay-to-win severo. Não implementar pagamentos reais no MVP.

## 13. Fora do MVP
Múltiplos planetas completos, bifurcações, IA complexa, todas as criaturas, medalhas, loja/pagamentos, assets finais e edifícios não aprovados.

## 14. Pendências — não inventar
1. Custo de evolução: custo integral do nível adquirido ou diferença?
2. Elevador: fila compartilhada, ordem de processamento e momento do débito?
3. Falha: saldo pré-existente da nave é preservado?
4. Conversor: débito dos recursos e cancelamento de lote/fila?
5. Alcance-base de laser, lança-chamas e mísseis; centro ou borda?
6. Míssil sem alvo alternativo: regra de expiração?
7. Quantidade exata de orbes por criatura dentro das faixas; resistências por torre?
8. Quais instalações podem acessar N4 desde N1, se houver exceções?
9. Quantidade e posição dos pontos de extração no primeiro mapa?
10. Confirmar metas e ondas iguais para a primeira fase?

## 15. Critérios de aceite
Mapa/rota corretos; caminho bloqueado; uma instalação por ponto; escolha biomassa/energia no ponto adequado; extrator de minério; tempos/custos corretos; três estoques; ciclos e falta de energia; combate; criaturas e roubo restrito; recuperação; elevador único com três recursos; ondas; vitória/derrota; interface landscape/touch; exportação e execução em Android.
