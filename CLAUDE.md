# CLAUDE.md — Instruções para Claude Code

## Objetivo
Desenvolver Terraform, jogo mobile de estratégia/construção/Tower Defense. Stack: Godot 4.8, GDScript (não .NET/C#), Android, landscape e touch.

Antes de trabalhar, leia integralmente `GDD.md` e `TECHNICAL_DESIGN.md`. Eles são a referência do projeto.

## Autoridade e integridade
1. Regras aprovadas pelo usuário e registradas no GDD têm prioridade.
2. GDD define o que o jogo faz; Technical Design define como implementar.
3. Não invente regras, valores ou sistemas ausentes.
4. Não altere regras aprovadas nem remova requisitos sem autorização explícita.
5. Identifique lacunas. Proponha alternativas com prós/contras e aguarde decisão quando a lacuna afetar regra de negócio.
6. Se precisar de valor provisório para teste técnico, centralize-o em configuração, marque `PROVISIONAL` e explique.
7. Não adicione edifícios, recursos, criaturas, monetização ou integrações não aprovados.
8. Não conecte o jogo a redes/sistemas corporativos ou dados internos.
9. Referências culturais são inspiração; não copiar IP, personagens, assets ou interfaces.

## Processo incremental obrigatório
Trabalhe em etapas pequenas. Cada etapa deve terminar com algo executável/testável. Não implemente o jogo inteiro de uma vez. Ao concluir uma etapa, apresente o relatório abaixo e aguarde autorização antes de continuar.

## Qualidade
- GDScript compatível com Godot 4.8.
- Scripts com responsabilidades claras; evitar monólitos e abstrações desnecessárias.
- Separar lógica, UI, dados e efeitos.
- Custos, produção, consumo, dano, HP, velocidade, alcance, ondas, metas e tempos devem ficar em dados configuráveis sempre que possível.
- Preferir Godot Resources (`.tres`) tipados; JSON é aceitável com validação.
- Não espalhar números de balanceamento no código nem duplicar parâmetros.
- Tratar erros/estados inválidos; não deixar TODOs sem documentar.
- Não adicionar dependências externas sem justificar e pedir autorização.

## Testes
- Testar casos normais, limites e falhas.
- Economia, dano e movimento independentes de FPS.
- Não declarar concluído apenas porque a cena abre.
- Validar no Godot 4.8.
- Não afirmar que Android foi validado sem testar pacote em dispositivo/emulador.

## Git e segurança
- Inspecionar a pasta e o estado do Git antes de alterar.
- Não apagar arquivos nem sobrescrever conteúdo existente sem autorização.
- Não executar comandos destrutivos sem explicar e obter autorização.
- Nunca incluir senhas, tokens ou chaves no repositório.
- Commits pequenos e descritivos quando o usuário solicitar ou o fluxo estiver configurado.

## Primeira tarefa autorizada: bootstrap apenas
Executar somente a preparação do esqueleto Godot 4.8, sem implementar mecânicas:
1. Verificar a versão do executável Godot.
2. Confirmar a pasta do projeto com o usuário se ainda não estiver definida.
3. Inspecionar pasta de destino; se houver arquivos, não apagar/substituir sem autorização.
4. Criar/abrir projeto Godot.
5. Configurar landscape e resolução-base, documentando a escolha.
6. Criar cena principal mínima que abre sem erros.
7. Criar somente pastas necessárias para a primeira etapa.
8. Configurar `.gitignore` Godot e verificar Git.
9. Criar README com instruções de abertura e execução.

Não implementar mapa, construções, economia, criaturas, torres ou UI funcional nesta tarefa.

## Relatório obrigatório ao concluir
### Entrega
O que foi implementado.

### Arquivos
Criados, modificados e removidos (justificar remoções).

### Decisões técnicas
Motivos e parâmetros provisórios.

### Como testar
Passos numerados e resultado esperado, em linguagem adequada a iniciante.

### Validação
Testes executados e resultados; o que não foi possível testar.

### Pendências e riscos
Lacunas e limitações conhecidas.

### Integridade das regras
Confirmar se alguma regra aprovada foi alterada. Se houver conflito, interromper e pedir autorização.
