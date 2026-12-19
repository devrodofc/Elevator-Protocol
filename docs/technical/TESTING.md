# Testes e verificação

Use Godot 4.7.2 conforme [o ambiente de desenvolvimento](DEVELOPMENT.md). Se a importação puder alterar recursos ou caches locais, use uma cópia temporária. A partir da raiz da cópia, defina `G` como o executável de console da Godot 4.7.2. Nas linhas com `teste.gd` e `roteiro.gd`, substitua esses nomes pelo script a executar. Para capturas, prepare o diretório de saída.

Caminho histórico do executável na máquina do Gustavo:
`C:/Users/user/AppData/Roaming/Ryko.GodotHub/godot-versions/4.7.2-stable/Godot_v4.7.2-stable_win64_console.exe`

```bash
"$G" --headless --path . --import                    # reimporta / registra classes novas
"$G" --headless --path . -s teste.gd                  # roda um SceneTree script de teste
"$G" --path . --windowed --resolution 640x360 \
     --write-movie out/f.png --fixed-fps 20 --quit-after 200 -s roteiro.gd   # grava quadros (abre janela)
```
- Em scripts `-s`, **não escreva `ReceptionManager` no código-fonte do teste**: isso compila o
  `reception_manager.gd` antes dos autoloads e dá "Identifier not found: Audio". Use
  `var RM = load("res://src/gameplay/reception/scripts/reception_manager.gd")` e `RM.dia_em_andamento = ...`.
- Scripts de teste (`extends SceneTree`) podem: `change_scene_to_file`, simular teclas com
  `Input.parse_input_event(InputEventAction)`, emitir `pressed` nos botões do elevador e consultar
  `RuleValidator.andar_esperado(...)` para responder certo.
- Em modo `-s`, `await` dentro de `_initialize` funciona para a maioria dos casos; para roteiros
  temporizados no Movie Maker, use um contador de quadros em `_process`.
- No registro original, o Movie Maker com stretch `canvas_items` gravou em 1920×1080. Confira a resolução efetiva da captura.
- Para inspecionar o que **o editor** carrega (diferente do jogo), use uma cópia do projeto com um
  `EditorPlugin` temporário e `--headless -e` (foi assim que o [incidente 1](KNOWN_ISSUES.md#18-incidentes-do-registro-original) foi diagnosticado).

## Suítes existentes

| Suíte | Como rodar | Resultado esperado |
|---|---|---|
| GUT (validador) | `test/unit/test_rule_validator.gd`, pelo painel GUT do editor | sem falhas |
| I0/I1 (2D, sessão, agendas) | Cada script em `tests/gameplay_regression/` com `-s` | `failures=0` |
| I2 chegada 2.5D | `src/gameplay/reception_25d/tests/reception_arrival_test.gd` | `I2_ARRIVAL_RESULT ... failures=0` |
| I3 balcão 2.5D | `src/gameplay/reception_25d/tests/reception_desk_test.gd` | `I3_DESK_RESULT ... failures=0` |
| I4 saída 2.5D | `src/gameplay/reception_25d/tests/reception_dispatch_test.gd` | `I4_DISPATCH_RESULT ... failures=0` |
| I5/I6 Marta, erro, fim do dia | `src/gameplay/reception_25d/tests/reception_marta_test.gd` (~5 min no registro original) | `I5_MARTA_RESULT ... failures=0` |
| Alarme, cena final | `src/gameplay/reception_25d/tests/reception_alarm_test.gd` | `ALARM_RESULT ... failures=0` |
| Encaminhamento incorreto, cena final | `src/gameplay/reception_25d/tests/reception_wrong_dispatch_test.gd` | `WRONG_DISPATCH_RESULT ... failures=0` |
| Câmera livre da sala experimental | `src/gameplay/reception_25d/tests/debug_free_camera_test.gd` | `DEBUG_FREE_CAMERA_TEST failures=0` |
| F0 agenda por marcos, sessão, `CampaignState` | `tests/gameplay_regression/campaign_foundation_test.gd` com `-s` (300 sementes) | `F0_FOUNDATION_RESULT ... failures=0` |
| F0 marcos jogados na 3D (abertura, telefone, S/X) | `src/gameplay/reception_25d/tests/reception_milestones_test.gd` | `F0_MILESTONES_RESULT ... failures=0` |
| F1 circulação (esquerda → direita, Marta na E3, retornos pela E2) | `src/gameplay/reception_25d/tests/reception_circulation_test.gd` | `F1_CIRCULATION_RESULT ... failures=0` |
| 34D circulação simultânea (porta direita, E2/E3, cancelamento e reinício) | `src/gameplay/reception_25d/tests/reception_shared_doors_test.gd` | `SHARED_DOORS_RESULT ... failures=0` |
| 34E retorno após a primeira fala de encerramento, relatório e viagens narrativas | `src/gameplay/reception_25d/tests/reception_final_returns_test.gd` | `FINAL_RETURNS_RESULT ... failures=0` |
| 35B fila física, avanço ao balcão e reinício | `src/gameplay/reception_25d/tests/reception_queue_test.gd` | `QUEUE_35B_RESULT ... failures=0` |
| F2 Dia 1 da campanha jogado inteiro | `src/gameplay/reception_25d/tests/reception_day1_test.gd` | `F2_DAY1_RESULT ... failures=0` |
| F3 Dia 2 da campanha (Lucas S e Lucas X) | `src/gameplay/reception_25d/tests/reception_day2_test.gd` | `F3_DAY2_RESULT ... failures=0` |
| Clique avança falas (balão 3D, narração, ligação) | `src/gameplay/reception_25d/tests/reception_click_advance_test.gd` | `CLICK_ADVANCE_RESULT ... failures=0` |
| Seletor e replay | `tests/campaign_saves/campaign_replay_test.gd` com o ambiente abaixo | `CAMPAIGN_REPLAY_RESULT ... failures=0` |
| Preferências do menu urbano | `tests/campaign_saves/menu_preferences_test.gd` com o ambiente abaixo | `MENU_PREFERENCES_RESULT ... failures=0` |
| Idioma, `tr()`, seletores e paridade do CSV | `tests/i18n/i18n_test.gd` com `ELEVATOR_QA_DIR` e `XDG_*` isolados; `tools/i18n_parity.gd` valida só o CSV | `I18N_RESULT ... failures=0` |
| Texto em inglês nos pontos de exibição (fala, HUD, relatório, Prólogo, Dia 5) | `tests/i18n/i18n_display_test.gd` com `XDG_*` isolados; usa `Locale.apply_language`, que não grava preferências | `I18N_DISPLAY_RESULT ... failures=0` |

Use `--fixed-fps 60` nas suítes de `reception_25d/tests/`. Para executar o teste do balcão, use
`"$G" --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_desk_test.gd`.
Eles esperam um número fixo de quadros por animação; sem `--fixed-fps` os quadros passam rápido demais e
aparecem falhas falsas (prancheta "não volta", "Result available for I4" e um `SCRIPT ERROR` em `.correct`).

Nos testes F0–F3, cada cenário termina com `return true` e o runner conta como falha o cenário que não chegou ao fim (`_finished`): um erro de runtime aborta só a função e, sem isso, o resumo poderia mostrar `failures=0`. Os runners carregam `reception_presentation.gd`/`reception_3d.gd` com `load()` em tempo de execução, porque um `preload` compila a cena antes dos autoloads. Encerre a cena (`queue_free` e alguns quadros) antes de `quit()`: sair no meio de uma transição de dia já derrubou a Godot com segfault.

Estado em 15/12/2026 (Sprint 36C.10, headless, `--fixed-fps 60`): todas as suítes acima passam, exceto as pendências abertas
`reception_milestones_test.gd` (3 falhas: o cenário não chega a tocar a chamada essencial, igual em 85cdfe6), `reception_session_test.gd`
(snapshot congelado do dia 2), `validator_schedule_test.gd` (bytes das agendas e sementes congeladas) e a intermitência de
`paper_animation_test.gd` ("pilot walks and settles", 1 falha em 10 execuções, depende do sorteio da circulação). O teste do balcão
não imprime mais o `SCRIPT ERROR` de `desk_modal.gd:150`.

O aviso `N resources still in use at exit` é conhecido em execuções anteriores. Verifique o resumo de resultados, o código de saída e o restante do log, incluindo erros de script e referências.

`tests/gameplay_regression/validator_schedule_test.gd` compara o SHA-256 dos recursos com
`fixtures/resource_integrity.json`. No Windows (`core.autocrlf=true`) os arquivos ficam com CRLF e o hash não
bate (falha falsa). Além disso, `day1/2/3.tres` foram regravados pelo editor no commit `4c42c42`, depois do fixture
(24/10). Resultado registrado naquela revisão: 3055 verificações, 136 falhas, todas "Authored resource bytes preserved". A regeneração do fixture depende da aceitação das mudanças nas agendas.

## Verificações com skills pessoais

Quem tiver as skills públicas da seção 25 do roteiro instaladas (fora do versionamento, ver [DEVELOPMENT.md](DEVELOPMENT.md)) pode rodar:
- **Todos os scripts compilam com os autoloads** (o `--check-only` não registra autoloads): `"$G" --headless --path . --script <skills>/godot-gdscript/assets/check_scripts_compile.gd` → `scripts checked: N, broken: 0`.
- **Referências de `.tscn`/`.tres`** (ext_resource, uid, caminhos, conexões), só leitura: `python -I <skills>/godot-nodes-scenes/scripts/check_godot_project.py .` → `0 errors`. Em 09/12/2026 havia 3 avisos antigos: o caminho velho da fonte em `scene_transition.tscn` e dois `.uid` órfãos (`addons/gut/menu_manager.gd.uid`, `test/unit/test_gut_instalacao.gd.uid`).

## Testes com janela e áudio

F5 abre o menu urbano. Para conferir a entrada padrão e os retornos com armazenamento
isolado, siga o [procedimento da campanha](CAMPAIGN_SAVES.md#homologação-do-fluxo-real). Use
F6 em `tutorial_3d.tscn` ou `reception_3d.tscn` para isolar a cena. Para abrir um dia específico,
use P no jogo ou configure `dia_em_andamento` no script `reception_presentation.gd` por meio de
um runner `-s`. Verifique separadamente a renderização, os cliques e o áudio quando afetados.
O registro original informa que o volume de ambiência de −8 dB foi escolhido sem teste auditivo.

### Replay com armazenamento isolado

```bash
qa="$(mktemp -d)"
export ELEVATOR_REPLAY_QA_DIR="$qa"
export XDG_DATA_HOME="$qa/data" XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache"
godot --headless --windowed --resolution 640x360 --fixed-fps 60 --path . \
  -s res://tests/campaign_saves/campaign_replay_test.gd
```

O runner usa o menu urbano integrado e joga as etapas implementadas em cenas reais.
As duas conclusões da campanha vêm de fixtures v1. As rotas de Lucas percorrem a gameplay,
apresentam o relatório e alternam a escolha em relação à origem. A suíte compara o conteúdo
binário e o inventário dos três slots em cada fase e imprime os SHA-256 dos principais e
backups antes e depois. Também encerra um processo filho durante um replay.

Para capturar o painel real, abra uma nova área de QA com o mesmo bloco de variáveis, crie
`"$qa/capturas"` e execute com janela. Uma tela 1920×1080 permite capturar a última resolução
em tela cheia quando o gerenciador de janelas limita a área útil.

```bash
godot --windowed --resolution 640x360 --fixed-fps 60 --path . \
  -s res://tests/campaign_saves/campaign_replay_test.gd -- --capture "$qa/capturas"
```

O [procedimento manual](CAMPAIGN_SAVES.md#homologação-manual-do-replay-no-linux) prepara os
saves concluídos sem atalhos de desenvolvimento na interface.

### Homologação dos saves na Sprint 19.1F

Execute do diretório de uma cópia do projeto. O auxiliar abaixo abre um diretório de dados,
configuração, cache e temporários por suíte. Os processos filhos compartilham apenas o
armazenamento da própria suíte. Defina `GODOT_BIN` se a Godot 4.7.2 estiver fora do PATH.

```bash
qa="$(mktemp -d)"
qa_run() (
  run="$(mktemp -d "$qa/run.XXXXXX")" || exit 2
  mkdir "$run/tmp" || exit 2
  export TMPDIR="$run/tmp"
  export ELEVATOR_QA_DIR="$run" ELEVATOR_REPLAY_QA_DIR="$run"
  export XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" XDG_CACHE_HOME="$run/cache"
  "${GODOT_BIN:-godot}" --path . "$@"
)

qa_run --headless --import
for suite in tests/campaign_saves/*_test.gd tests/gameplay_regression/*_test.gd \
  src/gameplay/reception_25d/tests/*_test.gd
do
  qa_run --headless --windowed --resolution 640x360 --fixed-fps 60 -s "res://$suite" \
    || printf 'Suíte com falha (%s) %s\n' "$?" "$suite" >&2
done
qa_run --headless -s res://addons/gut/gut_cmdln.gd \
  -gtest=res://test/unit/test_rule_validator.gd -gexit

mkdir "$qa/capturas"
qa_run --windowed --resolution 640x360 --fixed-fps 60 \
  -s res://tests/campaign_saves/campaign_replay_test.gd -- --capture "$qa/capturas"
```

O modo renderizado captura elevadores, confirmação de exclusão e seletor de etapas em
640×360, 960×540, 1280×720 e 1920×1080. A comparação de pixels verifica o contorno de foco e
os preenchimentos normal, hover, pressionado e desabilitado nas ações de confirmação e no
seletor. A suíte também verifica geometria, foco do teclado, retorno e integridade dos arquivos
durante a navegação. Use uma tela que permita atingir as quatro resoluções no renderer.

Os runners históricos de renderização (67/67), botões (124/124), campanha complementar (155/155)
e preferências (84/84) não apareceram no código versionado, no histórico Git local consultado
ou nos artefatos disponíveis da 19.1E. A cobertura permanente da 19.1F é distribuída entre
`save_selection_test.gd`, `campaign_flow_test.gd`, `campaign_replay_test.gd` e
`menu_preferences_test.gd`. Os totais medem cenários atuais. As verificações adicionais cobrem
avanço real do tutorial a partir de um backup, a reabertura em processo novo após sair em replay,
persistência isolada de preferências, backup e proteção de versão futura do arquivo de preferências.

O teste de vídeo em modo headless verifica a confirmação e a restauração dos valores,
enquanto a execução renderizada mede a janela e o layout efetivos do seletor. A homologação
manual ainda cobre mudanças de vídeo pelo painel em outros gerenciadores de janelas e a
escuta do áudio. A garantia de gravação do store é local ao processo. Escrita simultânea
de processos distintos e durabilidade em perda de energia continuam fora da cobertura.

## Registros históricos

- Na Sprint 19.1F, a campanha salva passou 148/148, o replay 168/168, as preferências
  27/27 e a execução renderizada 155/155. A rodada de regressão reproduziu as seis
  divergências de hash nas agendas legadas. A compilação verificou 207 scripts.
- Na Sprint 19.1C.5, em `4e89d69`, a Godot 4.7.2 compilou 203 scripts. Campanha salva
  142/142, persistência 209/209, interface 98/98, preferências 84/84, GUT 14/14 e as seis
  suítes adicionais de campanha passaram. Das 11 suítes comuns, 10 passaram. A suíte
  de integridade reproduziu as mesmas seis divergências históricas das agendas legadas.
  No escopo de sete scripts alterados em `4e89d69`, `gdparse` passou e `gdlint` repetiu
  os 98 diagnósticos da 19.1C.4.
- A rodada complementar em cópia temporária verificou a retomada após fechar um expediente,
  a rota X em outro processo, a proteção simultânea dos três slots e o retorno ao menu
  após falha de gravação. Para repetir a homologação com saves e preferências isolados,
  siga o [procedimento da campanha](CAMPAIGN_SAVES.md#homologação-e-próxima-interface).
- A primeira integração 3D registrou os dias 1–3 completos por script, atendendo o telefone, apertando ou ignorando o alarme e provocando três alarmes falsos. O resultado é específico daquele cenário.
- O [README da recepção 3D](../../src/gameplay/reception_25d/README.md) conserva os resultados das Etapas B/C, do alarme, dos encaminhamentos incorretos e das etapas experimentais. Consulte também o [baseline de regressão](../../src/gameplay/reception_25d/docs/gameplay-regression-baseline.md).
- Na comparação local da cena com o HEAD `b1fdb4e`, a Godot 4.7.2 registrou 59/59 no alarme e 39/39 no encaminhamento incorreto em ambas as cópias. A textura herdada e o override renderizaram capturas idênticas em Linux/Vulkan Forward+, inclusive após redimensionar. O clique simulado abriu o livro nas duas resoluções e Esc acionou pulo do tutorial, pausa e retomada. Essa comparação não verificou áudio nem outros renderizadores.
