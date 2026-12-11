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
| `create_campaign(slot)` | Cria uma campanha no prólogo em um slot vazio. |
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

## Verificação automatizada

```bash
godot --headless --path . -s res://tests/campaign_saves/campaign_save_store_test.gd
```

O teste cria um diretório temporário, injeta seu caminho no serviço e inicia um segundo processo
para confirmar a persistência. O fluxo de produção continua sob responsabilidade do menu, de
`reception_3d.gd`, de `ReceptionSession` e de `StoryDirector`. Os futuros pontos de integração são a
seleção do slot, a abertura de cada etapa, a consolidação do expediente e a restauração do contexto
anterior na entrada ou no retry.
