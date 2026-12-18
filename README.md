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

A cena principal mostra o mapa isométrico 24×24 com o caminho aprovado (etapa 2). Nenhuma construção, economia, criatura ou torre foi implementada ainda.

### Controles do mapa
- **Roda do mouse:** zoom in/out.
- **Arrastar com o botão esquerdo:** move o mapa. No Android, o arraste com um dedo chega como arraste de mouse.
- O pinch-to-zoom para toque ainda não foi implementado.

### Testes automatizados
A partir da pasta do projeto:
```
"CAMINHO\PARA\Godot_v4.8-stable_win64_console.exe" --headless --path . -s res://tests/test_map.gd
```
Resultado esperado: a última linha mostra `Falhas: 0` e o programa termina com código 0. A linha `ERROR: PathLayout: configuração inválida` na saída é esperada, pois um teste verifica que uma configuração inválida é rejeitada.

## Configurações principais
| Item | Valor | Motivo |
|---|---|---|
| Orientação | Paisagem (landscape) | Requisito do MVP para Android |
| Resolução-base | 1280 × 720 | Proporção 16:9 de referência |
| Escala | `canvas_items` + `expand` | Adapta a interface a outras proporções de tela |
| Renderizador | Mobile | Indicado para Android |

## Estrutura de pastas
```
scenes/main/        cena principal (mapa + câmera)
scripts/map/        grade, projeção isométrica, caminho, visualização e câmera
data/map/           configuração do mapa (planet_01_map.tres)
tests/              testes automatizados (test_map.gd)
```
As demais pastas previstas em `TECHNICAL_DESIGN.md` (`scripts/`, `data/`, `assets/`, `tests/`) serão criadas nas etapas em que forem necessárias.

## Git
O repositório é inicializado nesta pasta. Arquivos ignorados e normalização de fim de linha estão em `.gitignore` e `.gitattributes`.
