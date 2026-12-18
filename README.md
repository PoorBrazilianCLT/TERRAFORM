# TERRAFORM

Jogo casual de estratégia, construção e Tower Defense, desenvolvido em **Godot 4.8** com **GDScript**, para **Android** em modo **paisagem (landscape)** com controles por toque.

Documentos de referência:
- `GDD.md` — o que o jogo faz (regras aprovadas e pendências).
- `TECHNICAL_DESIGN.md` — como implementar.
- `CLAUDE.md` — instruções de trabalho do projeto.

## Requisitos
- Godot Engine **4.8 (stable)**, versão padrão (não a .NET/C#).
- Windows, macOS ou Linux para desenvolvimento.

## Como abrir o projeto
1. Abra o Godot 4.8.
2. Clique em **Importar** (ou **Import**).
3. Selecione o arquivo `project.godot` desta pasta.
4. Clique em **Importar e Editar** (ou **Import & Edit**).

Na primeira abertura, o Godot cria a pasta `.godot/` com arquivos de cache. Ela é ignorada pelo Git e não deve ser versionada.

## Como executar
- No editor, pressione **F5** (executar o projeto). A cena principal é `scenes/main/main.tscn`.
- Ou, pela linha de comando (a partir da pasta do projeto):
  ```
  "CAMINHO\PARA\Godot_v4.8-stable_win64_console.exe" --path .
  ```

No estado atual, o projeto abre uma tela vazia. A cena principal é apenas o esqueleto da primeira etapa; nenhuma mecânica de jogo foi implementada ainda.

## Configurações principais
| Item | Valor | Motivo |
|---|---|---|
| Orientação | Paisagem (landscape) | Requisito do MVP para Android |
| Resolução-base | 1280 × 720 | Proporção 16:9 de referência |
| Escala | `canvas_items` + `expand` | Adapta a interface a outras proporções de tela |
| Renderizador | Mobile | Indicado para Android |

## Estrutura de pastas
```
scenes/main/        cena principal
```
As demais pastas previstas em `TECHNICAL_DESIGN.md` (`scripts/`, `data/`, `assets/`, `tests/`) serão criadas nas etapas em que forem necessárias.

## Git
O repositório é inicializado nesta pasta. Arquivos ignorados e normalização de fim de linha estão em `.gitignore` e `.gitattributes`.
