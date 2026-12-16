# Saves da campanha

`CampaignSaveStore` é um serviço síncrono `RefCounted`. A próxima integração pode criar uma instância
no fluxo da campanha. A instância guarda o caminho do armazenamento. Slots e progresso são consultados
do disco, e a seleção do slot cabe ao chamador. O diretório padrão é `user://campaign_saves`, separado de
`user://menu_preferences.cfg`. Os testes podem injetar um diretório no construtor.

## API

O identificador do slot é um inteiro de 1 a 3. As operações retornam `status` (`Status`), `error`
(`Error` da Godot) e `message` (diagnóstico em português). Resultados de leitura e gravação bem-sucedidas
podem incluir `data`. A interface pode decidir o que exibir a partir dos valores de `status` e `error`.

| Operação | Contrato |
|---|---|
| `list_slots()` | Três resultados de metadados, em ordem de slot. |
| `get_slot_metadata(slot)` / `validate_slot(slot)` | Classificação validada e campo `occupied`. Se legível, inclui versão, datas, checkpoint, dias concluídos e estado da campanha. |
| `create_campaign(slot, start_at_tutorial = false)` | Cria uma campanha em um slot vazio. O padrão é o prólogo. A opção provisória publica o tutorial com os dois snapshots iniciais. |
| `load_slot(slot)` | Retorna os dados válidos, inclusive de backup quando necessário. |
| `register_checkpoint(slot, checkpoint, day_result = {})` | Registra a próxima etapa. Ao avançar de um dia, recebe seu resultado consolidado e grava ambas as mudanças juntas. Repetir o checkpoint atual sem resultado é idempotente. |
| `complete_campaign(slot, day_result)` | Consolida o Dia 5 quando o resultado registra uma fuga válida. |
| `get_snapshot(slot, checkpoint)` | Retorna `snapshot` com o checkpoint, seu horário de entrada e os resultados consolidados disponíveis naquela entrada. |
| `delete_slot(slot)` | Exclusão explícita e idempotente, inclusive de slots corrompidos ou incompatíveis. Pode retornar `OK` com `cleanup_pending` e `cleanup_error` quando a exclusão já foi confirmada e restaram arquivos. |

Os estados são `EMPTY`, `READY`, `RECOVERED`, `CORRUPT`, `INCOMPATIBLE`, `IO_ERROR` e `INVALID_SLOT`.
`RECOVERED` indica leitura válida de backup. Um principal legível com backup protegido mantém
`READY` e informa `write_error`. Operações de avanço e conclusão recusam a gravação nesse caso.

## Formato 1

Arquivos JSON UTF-8 de até 1 MiB. As datas são segundos Unix em UTC. Os checkpoints, em ordem, são
`prologue`, `tutorial`, `day_1`, `day_2`, `day_3`, `day_4` e `day_5`, publicados em
`CampaignSaveStore.CHECKPOINTS`. Todos os campos de topo são obrigatórios. Exemplo sintético em
`day_3` com dois dias concluídos:

```json
{
  "version": 1,
  "slot": 1,
  "created_at": 1796961600,
  "updated_at": 1796962500,
  "checkpoint": "day_3",
  "completed": false,
  "day_results": [
    {"day": 1, "report": {"served": 6}},
    {
      "day": 2,
      "report": {"served": 10, "warnings": 1},
      "story": {"lucas": {"decision": "refuse", "outcome": "left_alive"}}
    }
  ],
  "snapshots": [
    {"checkpoint": "prologue", "entered_at": 1796961600},
    {"checkpoint": "tutorial", "entered_at": 1796961630},
    {"checkpoint": "day_1", "entered_at": 1796961750},
    {"checkpoint": "day_2", "entered_at": 1796962200},
    {"checkpoint": "day_3", "entered_at": 1796962500}
  ]
}
```

Cada resultado exige `day` e aceita `report` e `story` opcionais. Contadores aceitos em `report`
são `served`, `errors`, `warnings`, `rescues`, `disappearances`, `basement_dispatches`, `refusals`
e `missed_calls`. Use inteiros não negativos para contagens efetivamente apuradas. Campos sem dados
apurados ficam ausentes. `story` aceita dados JSON com chaves textuais, para registrar escolhas,
desfechos e fatos consolidados em campos distintos. Os identificadores de narrativa no exemplo são
ilustrativos. A integração futura deverá mapear os eventos implementados e a incerteza do roteiro
v4.1. Filas, diálogos em curso, viagens, chamadas e outros estados da tentativa pertencem à sessão.

### Contrato de integração

O chamador fornece somente resultados efetivamente consolidados. A integração deve montar `report`
e `story` a partir de campos selecionados explicitamente e manter o estado temporário da tentativa
em `ReceptionSession` e `StoryDirector`. Abandonar ou reiniciar uma tentativa deixa os resultados
persistidos intactos. Avance o checkpoint somente após a conclusão válida da etapa correspondente.

Para concluir a campanha, o slot deve estar no Dia 5 e o resultado deve trazer
`story.pursuit = "escaped"`. Se `story.ending` estiver presente, aceita `"good"` ou
`"intermediate"`. A lógica narrativa fornece o final quando disponível. O serviço aplica a mesma
validação ao carregar uma campanha concluída. Após captura, o Dia 5 permanece disponível para
reinício com os resultados dos Dias 1 a 4.

Os registros de entrada referenciam o prefixo imutável dos resultados pelo índice do checkpoint. Por
exemplo, a entrada do Dia 3 usa os resultados 1 e 2. A entrada do Dia 5 continua usando os resultados
1 a 4 após a conclusão da campanha. Pela regra do roteiro v4.1, em caso de captura o chamador recupera
a entrada do Dia 5 e mantém o slot em andamento. A seleção de dias pode consultar esses registros depois da
conclusão. A política de replay e seus efeitos sobre a campanha original ficam para decisão própria.

## Gravação, recuperação e evolução

Cada slot possui `slot_N.json`, `slot_N.json.bak` e um `slot_N.json.tmp` usado durante gravação. O
serviço valida o candidato, grava e relê o temporário, move o principal válido para o backup e publica o
temporário com uma renomeação no mesmo diretório. Quando o backup é a única cópia válida, o serviço
preserva essa cópia durante a escrita. A leitura ignora temporários e recupera um backup válido quando
o principal está ausente ou corrompido. O principal, o backup e o temporário passam pela mesma
validação de UTF-8: o texto decodificado precisa voltar aos mesmos bytes, descontado um BOM inicial
opcional. Um U+FFFD válido é tratado como texto comum.

A exclusão verifica os tipos dos três caminhos e cria o diretório marcador `slot_N.json.deleted`.
A criação do marcador confirma a exclusão para o serviço. Uma falha anterior ao marcador preserva
as cópias. Depois dele, o slot aparece vazio mesmo com resíduos. A limpeza remove os três arquivos
e retira o marcador por último. Nova exclusão ou criação retoma a limpeza. A criação só grava um
novo save depois de remover todos os resíduos da exclusão anterior.

A validação de versão fica na leitura. Para evoluir o formato, um conversor futuro deve receber dados
da versão anterior, produzir o formato atual e passar pela validação antes de qualquer gravação.
Versões incompatíveis são protegidas de atualização. As regras de conclusão entram no formato 1
antes da primeira publicação.

O serviço serializa operações dentro de uma instância do jogo. O teste de interrupção cobre a perda
do processo nos pontos simulados. A durabilidade em corte de energia e a escrita concorrente por
processos distintos estão fora da garantia.

## Sessão de campanha e pontos de gravação

O Autoload `CampaignRun` mantém slot, checkpoint e histórico confirmado. Ao abrir um slot,
`continue_slot(slot)` lê o resultado validado pelo store, verifica a disponibilidade da etapa
e agenda a abertura da cena. Só então troca a associação e reconstrói `CampaignState`, antes
de a cena inicializar. Uma abertura recusada preserva a associação e a projeção anteriores.

`CampaignState.snapshots` contém os relatórios diários projetados. `totals()` agrega os contadores
confirmados e indica se há ao menos um dia com destino incerto. `get_choice(key)` e
`facts_for_day(day)` permitem consultar escolha e fatos confirmados. O objeto narrativo
`story` continua no JSON v1. Em resultados novos, `story.choices` guarda os códigos confirmados.
No Dia 2, `story.uncertain_fate` indica o destino incerto de Lucas quando a viagem a S se
conclui. Na recusa, ele sai vivo. O caso incerto fica separado de `report.disappearances`.

O projetor reconhece também decisões explícitas no objeto do personagem, como o valor
`"refuse"` dos exemplos antigos. Um destino armazenado sem decisão explícita não permite
inferir a escolha da jogadora. Dados ausentes permanecem ausentes. A leitura não escreve
nem migra os arquivos. Os fatos de versões anteriores, incluindo `basement_visitors`, permanecem
consultáveis. Dia 1 mantém o único envio ao Subsolo, seguido da saída viva de Lucas, sem vultos.

A confirmação do tutorial grava `day_1` antes de iniciar a agenda, `StoryDirector` e `VisitorReturns`
na mesma cena. A campanha 3D usa `campaign_day1.tres`, `campaign_day2.tres` e `day3.tres`. As
agendas legadas dos Dias 1 e 2 continuam disponíveis para a recepção 2D e os fixtures.

No fim do turno, a recepção termina as viagens e os retornos e congela o resultado. Com
uma campanha persistida, `CampaignRun` publica relatório, escolhas e próximo checkpoint em memória apenas
após a gravação. **Tentar novamente** reenvia o mesmo resultado congelado. **Voltar ao menu**
descarta o resultado pendente. Sem slot, o mesmo contrato publica o relatório somente em memória.

Retomar e reiniciar um slot cria nova sessão com o mesmo histórico confirmado e sorteia o
que a agenda permite. Fila, retornos, chamadas, autorizações e escolhas provisórias pertencem
à tentativa. Sair da campanha limpa a projeção e o contexto estático da recepção. Trocar para
outro slot reconstrói a projeção exclusivamente com o histórico desse slot.

A saída provisória do Dia 3 mantém os créditos existentes, consolida o Dia 3 e grava `day_4` com
`completed = false`. Carregar prólogo, Dia 4 ou Dia 5 informa que a etapa está indisponível e
preserva os dados. A seleção de etapas exige a conclusão validada no Dia 5.

## Homologação e próxima interface

O lançador usa `user://campaign_saves_development`. Em uma build de desenvolvimento, a partir
da raiz do projeto:

```bash
godot --path . -s res://tools/run_campaign.gd -- create 1
godot --path . -s res://tools/run_campaign.gd -- tutorial 1
godot --path . -s res://tools/run_campaign.gd -- continue 1
```

`create` cria o slot no prólogo. `tutorial` é a promoção explícita de teste a partir do prólogo,
ainda sem cena. `continue` abre o checkpoint gravado. Troque o número por 2 ou 3 para alternar
as campanhas. Durante o tutorial, use **/jump → Menu inicial** para voltar ao menu e **Esc** para
pular ao Dia 1. Durante o expediente, volte pelo menu de pausa. Os dois caminhos retornam
ao menu urbano, cujo seletor mostra os saves de produção. O tutorial sem slot continua acessível
pela abertura direta da cena em desenvolvimento.

### Seleção de saves

Abra `res://src/ui/menus/scenes/save_selection_preview.tscn` com **F6**. A propriedade **Scenario**
do nó raiz permite escolher os metadados de teste no Inspector. Pela CLI, execute:

```bash
godot --path . res://src/ui/menus/scenes/save_selection_preview.tscn -- misturado
```

Também estão disponíveis `vazios`, `ocupados`, `alertas` e `progresso`. A tela inicia com as
três portas fechadas. Passe o cursor pela fileira ou use **→** para focar o slot 2. Com o slot 2
focado, use **↑** e **Enter** para abrir a confirmação. **Cancelar** recebe o foco inicial.
**Esc** fecha a confirmação ou volta ao menu urbano.

`save_selection.tscn` monta três instâncias de `save_slot_card.tscn`. O painel aceita
`show_store(store)` para consultar `CampaignSaveStore.list_slots()` e `show_slots(metadata)` para
exibir metadados em memória. A identificação do slot fica ao lado do indicador de progresso
(`--`, `P`, `T`, `01`–`05`, `OK` ou `?`). `CampaignRun.is_checkpoint_available(checkpoint)`
informa se existe uma cena jogável. O backup recuperado recebe um aviso e permite **Continuar**
quando a etapa está disponível.

As cabines compartilham `save_cabin_interior.gd`, que desenha a perspectiva em camadas 2D
e expõe a cor e a intensidade da luminária e o tom da parede. As folhas reaproveitam
a textura da recepção e deslizam dentro da abertura recortada. O painel coordena um
único alvo visual. Na troca de slot, a cabine anterior termina de fechar antes da
abertura da próxima. Durante a confirmação, apenas a cabine em confirmação permanece aberta.

O botão **Iniciar** no menu urbano abre essa tela com os metadados de `list_slots()`. O
controlador urbano trata `slot_requested(slot)`, `delete_requested(slot)` e `back_requested`.
Ao selecionar um slot, confere se a ocupação mudou desde a exibição antes de iniciar a operação.
`CampaignRun.start_new_campaign()` verifica a cena e pede ao store que publique o save novo
com os snapshots de prólogo e tutorial em uma única gravação. Essa entrada pelo tutorial é
provisória até o prólogo ser jogável. A chamada padrão `create_campaign(slot)` continua
criando no prólogo, e slots existentes mantêm seu checkpoint.

**Continuar** delega a validação, a restauração e a troca de cena a `CampaignRun.continue_slot()`.
Tutorial e Dias 1 a 3 podem ser retomados. O card mostra estados corrompidos, incompatíveis,
recuperados, indisponíveis e concluídos. Uma campanha concluída oferece **Selecionar etapa**.

A confirmação de exclusão fica na própria cabine. Cancelar ou pressionar Esc preserva o
save. Excluir chama `delete_slot()` e atualiza os metadados. Com `cleanup_pending`, o marcador
já confirmou a exclusão e o card aparece vazio com um aviso. A interface bloqueia ações
concorrentes enquanto confirma a operação ou troca de cena. **Voltar** restaura o foco em
**Iniciar**. A pausa, o cancelamento após falha de gravação e a tela final retornam ao
menu oficial urbano. O retorno especial do replay reabre o seletor do elevador de origem.

## Seleção de etapas e replay

**Iniciar → elevador com campanha concluída → Selecionar etapa** abre o painel integrado.
O controlador revalida o slot ao abrir o painel, ao iniciar uma etapa e ao voltar de uma tentativa.
`CampaignRun` consulta os checkpoints v1, as cenas e agendas implementadas e os snapshots.
O painel mantém Prólogo e Dias 4 e 5 visíveis e bloqueados. Tutorial e Dias 1 a 3 podem ser
revisitados quando a origem é válida. Os créditos provisórios e o checkpoint `day_4` mantêm a
campanha em andamento. A conclusão segue as regras de `CampaignSaveFormat.valid_completion()`.

No v1, cada snapshot contém o checkpoint e o instante de entrada. O contexto é o prefixo
validado de `day_results` anterior à etapa. Tutorial e Dia 1 restauram histórico vazio de
expedientes, Dia 2 restaura o Dia 1 e Dia 3 restaura os Dias 1 e 2. Assim, a decisão original de
Lucas no Dia 2 aparece no replay do Dia 3 e fica ausente no replay do próprio Dia 2.
O v1 exige uma sequência completa de snapshots até o checkpoint. Uma sequência ausente ou
incompatível invalida a origem, salvo se o store encontrar um backup v1 válido. Campos narrativos
opcionais ausentes em saves antigos permanecem ausentes.

`CampaignRun.is_replay()` identifica o modo temporário, com etapa, slot de referência, cópia
profunda independente do histórico inicial e resultado da tentativa. A referência de origem
serve para reabrir o painel, enquanto `CampaignRun.slot` retorna zero. `CampaignState` é a
projeção temporária e a recepção reconstrói os fatos de `StoryDirector` a cada inicialização.
Quando a gameplay reinicia o expediente, a mesma etapa refaz a introdução e os sorteios e
descarta as escolhas da tentativa anterior. Os marcos roteirizados seguem a agenda da etapa.

O replay não altera o histórico original. O fluxo usa a leitura validada, inclusive quando
ela recorre ao backup. Durante a sessão, o store bloqueia criação, atualização, conclusão e
exclusão de campanha em todos os slots do processo, antes de qualquer operação no disco.
Resultados são consolidados em memória. A recepção exibe o relatório e o encerramento existentes
e retorna ao seletor, sem abrir o dia seguinte ou os créditos provisórios. No replay do tutorial,
**F** pula a etapa e **Esc** abre a pausa. A conclusão natural também retorna ao seletor.
**Menu principal**, na pausa, abandona a tentativa. Sair da sessão descarta o contexto temporário
e libera as operações de gravação da campanha normal.

O retorno reabre o painel do elevador de origem. Se a origem deixou de permitir replay, o
controlador mostra os elevadores com foco no save afetado e uma mensagem em português. O painel
trata falhas de carregamento e preserva a navegação. **Voltar** ou **Esc** retorna aos elevadores
e depois ao menu urbano. Fechar o processo descarta a tentativa em memória.

## Homologação do fluxo real

```bash
qa="$(mktemp -d)"
export XDG_DATA_HOME="$qa/data" XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache"
godot --path .
```

Abra **Iniciar**, selecione o slot 1 e pressione Esc no tutorial para confirmar a entrada
no Dia 1. Use o menu de pausa para voltar ao menu urbano e verifique **Continuar** no Dia 1.
Crie uma segunda campanha, volte e use a lixeira para cancelar com Esc e depois confirmar
a exclusão somente do segundo slot. Feche e relance com as mesmas variáveis para verificar
os dois slots. No Linux, os saves ficam na pasta `godot/app_userdata` abaixo de
`XDG_DATA_HOME`.

### Homologação manual do replay no Linux

Selecione a Godot 4.7.2 e execute da raiz de uma cópia do projeto já importada. Use um novo
diretório temporário para cada preparação. O runner verifica e imprime o caminho de `user://`
antes de criar os saves. As campanhas concluídas são sintéticas e usam as APIs v1 públicas. O
elevador 01 tem Lucas S. O elevador 02 tem Lucas X. O terceiro elevador começa vazio.

```bash
qa="$(mktemp -d)"
export ELEVATOR_REPLAY_QA_DIR="$qa"
export XDG_DATA_HOME="$qa/data" XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache"
godot --headless --path . -s res://tests/campaign_saves/campaign_replay_test.gd -- --prepare
save_dir="$XDG_DATA_HOME/godot/app_userdata/GamejamPlus-2026/campaign_saves"
find "$save_dir" -mindepth 1 -printf '%P\n' | sort > "$qa/arquivos-antes.txt"
sha256sum "$save_dir"/* > "$qa/sha256-antes.txt"
godot --path .
```

Em **Iniciar**, use Enter no elevador 01, navegue com as setas e confira as três etapas
bloqueadas. Teste as resoluções 640×360, 960×540, 1280×720 e 1920×1080. Conclua ou pule o
tutorial e confirme o retorno ao seletor. No Dia 2 do elevador 01, escolha X para Lucas, leia o
relatório e confirme o retorno. No elevador 02, escolha S e confira a reação de Marta e o marcador
`?` na linha de desaparecidos. Provoque um reinício por erro, abandone uma tentativa pelo menu
de pausa e feche o jogo durante outra tentativa. Reabra o jogo com as mesmas variáveis e confirme
que o menu urbano abre no nível inicial e que ambos os elevadores ainda oferecem a seleção.

```bash
find "$save_dir" -mindepth 1 -printf '%P\n' | sort > "$qa/arquivos-depois.txt"
diff -u "$qa/arquivos-antes.txt" "$qa/arquivos-depois.txt"
sha256sum -c "$qa/sha256-antes.txt"
```

## Verificação automatizada

A [homologação 19.1F](TESTING.md#homologação-dos-saves-na-sprint-191f) reúne as suítes de
persistência, replay, navegação e preferências em armazenamento isolado. A verificação de
replay compara os bytes dos três slots e de seus backups também após a saída e a reabertura
em processos independentes.

```bash
godot --headless --path . -s res://tests/campaign_saves/campaign_save_store_test.gd
godot --headless --fixed-fps 60 --path . -s res://tests/campaign_saves/campaign_flow_test.gd
godot --headless --fixed-fps 60 --path . -s res://tests/campaign_saves/save_selection_test.gd
godot --headless --fixed-fps 60 --path . -s res://tests/campaign_saves/urban_save_integration_test.gd
```

Execute em uma cópia do projeto com `XDG_DATA_HOME`, `XDG_CONFIG_HOME` e `XDG_CACHE_HOME`
apontando para diretórios temporários. As suítes criam slots de teste e abrem outro processo
para verificar checkpoints, escolhas e totais. O teste de fluxo joga o tutorial e a recepção
3D, simula falhas de escrita, testa demissão e alterna slots com os dois desfechos de Lucas.
As verificações do Dia 5 usam dados sintéticos. O teste da seleção compara os arquivos do
store isolado após simular mouse e teclado.
