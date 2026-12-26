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

A cena principal mostra o mapa com a rota do primeiro planeta, a construção por módulos, a economia, os auxiliares, as criaturas, as torres, o roubo de recursos e as ondas com vitória e derrota (etapas 1 a 9). Uma fase dura cerca de 18 minutos. A fase é perdida se as criaturas escaparem com 10 orbes. Com o elevador pronto, os ícones do painel da nave-mãe enviam um lote a cada toque. O mapa tem 8×8 módulos.

### Controles do mapa
- **Roda do mouse:** zoom in/out.
- **Arrastar com o botão esquerdo:** move o mapa. No Android, o arraste com um dedo chega como arraste de mouse.
- **Dois dedos (celular):** afastar aproxima, juntar afasta.

### Artes
As construções, torres, criaturas, fontes de orbes (`art/sprites`) e o terreno (`art/terrain`) são originais, renderizados no [Blender](https://www.blender.org) 5.3 por `tools/art/blender/make_art.py`. Para mudar um desenho, edite o script e rode, na pasta do projeto, só o grupo desejado (`buildings`, `turrets`, `props`, `creatures`, `terrain`). Gere o terreno de novo se o mapa ou a rota mudarem.

```
blender -b --factory-startup --python tools/art/blender/make_art.py -- art/sprites terrain
```

Não rode `tools/art/render_sprites.gd` nem `render_terrain.gd`: são os geradores antigos e sobrescrevem a arte nova.

O terreno, o metal das construções e as molduras dos menus usam texturas do [ambientCG](https://ambientcg.com), licença CC0 1.0 (uso livre, sem exigir crédito). Os originais não vão para o repositório: para gerar a arte de novo, rode antes `python tools/art/download_textures.py`.

### Sons e música
Composições originais (`tools/audio/songs`) com o SoundFont MuseScore General (MIT) e efeitos do catálogo plinkfx. Para gerar de novo (precisa de FluidSynth, FFmpeg, Node, mido e do plugin tgma-audio): `python tools/audio/make_audio.py <pasta scripts do plugin>`. Os botões "Música" e "Sons" ficam no painel de ondas.

### Gerar o app Android (teste)
Precisa dos modelos de exportação do Godot 4.8, do JDK 17 e do Android SDK (platform-tools, build-tools 36.1.0, platforms android-36). Informe os caminhos em **Editor > Configurações do Editor > Exportação > Android** e use **Projeto > Exportar > Android**. A configuração está em `export_presets.cfg`; o identificador `com.terraform.jogo` é provisório. O app gerado assim é só para teste, não para loja.

### Como jogar o que já existe
- **Toque ou clique num módulo livre ou ponto de extração:** abre o menu. Escolha o tipo e confirme; só a confirmação gasta recursos.
- **Torres** exigem um Centro de Pesquisa ativo. As demais construções N1 são livres.
- **Toque numa instalação pronta:** evoluir (até N3), ligar/desligar, desmontar e, conforme o tipo, converter ou enviar à nave.
- **Energia:** o topo da tela mostra o estoque e o saldo por ciclo de 10 s. Sem energia, prédios desligam (auxiliares, extração, torres) e religam sozinhos quando ela volta.
- **Ondas:** a primeira começa após 120 s. No painel "Ondas" há pausa e velocidade 2x; na pausa ainda dá para construir. No fim, envie o que falta ou toque em "Encerrar". O saldo da nave-mãe é gravado no aparelho a cada vitória.
- **Torres:** atiram sozinhas quando prontas, ligadas e com energia. O círculo azul mostra o alcance ao posicionar ou tocar na torre.
- **Roubo:** as criaturas levam biomassa ou energia ao passar por um produtor ou gerador. Se morrerem, os orbes voltam pelo caminho; se escaparem, a perda é definitiva. A Estação de Recuperação acelera a volta.
- **Teclas 1, 2 e 3:** atalhos de teste no PC para extrator, produtor e gerador.
- Pontos de extração e valores de balanceamento são **provisórios** (GDD, seção 14).

### Testes automatizados
A partir da pasta do projeto, para cada arquivo `tests/test_*.gd`:
```
"CAMINHO\PARA\Godot_v4.8-stable_win64_console.exe" --headless --path . -s res://tests/test_map.gd
```
Resultado esperado: a última linha mostra `Falhas: 0`, com código 0. Linhas `ERROR:` são esperadas: alguns testes usam entradas inválidas de propósito.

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
scripts/construction/  instalações, regras de construção e desmontagem, camada visual
scripts/economy/    estoque central, ciclo de 10 s, produção, consumo e desligamento por energia
scripts/creatures/  criaturas: dados, rota, movimento, vida e desenho provisório
scripts/recovery/   roubo, queda e retorno dos orbes
scripts/waves/      ondas, fim da fase, pausa, velocidade e tela final
data/waves/         ondas, tempos e metas
data/recovery/      carência de roubo, velocidade de volta e bônus das estações
scripts/combat/     torres: alcance, mira, dano, mísseis e efeitos visuais provisórios
data/towers/        dano, intervalo e alcance de cada torre (um .tres por torre)
data/creatures/     vida, velocidade e porte de cada categoria (um .tres por categoria)
data/economy/       configuração econômica (economy_config.tres) e tipos de edifício (buildings/)
data/map/           configuração do mapa (planet_01_map.tres)
data/construction/  parâmetros de construção (construction_config.tres)
tests/              testes automatizados (um arquivo test_*.gd por sistema)
```
As demais pastas previstas em `TECHNICAL_DESIGN.md` (`scripts/`, `data/`, `assets/`, `tests/`) serão criadas nas etapas em que forem necessárias.

## Git
O repositório é inicializado nesta pasta. Arquivos ignorados e normalização de fim de linha estão em `.gitignore` e `.gitattributes`.
