# Problemas conhecidos e incidentes

Os números abaixo são os mesmos do registro original. Os relatos descrevem o ambiente, o código e os dados da época. Compare os sintomas com o checkout e com os procedimentos de [testes](TESTING.md) antes de concluir que um incidente se repetiu.

## Dependência da Sprint 41

- **Tião no Dia 4.** O recurso PAPER `src/npcs/assets/tiao/states/sweeping/paper_animation.tres` reúne os quadros de varrição nas duas direções. Na Sprint 41, alternar entre a caminhada normal durante os deslocamentos e a sequência de varrição com Tião parado em pontos fora das rotas. Usar a identidade existente, fora da fila e dos contadores, sem diálogo, interação ou reserva permanente de passagem (D4-00).

## 18 incidentes do registro original

1. **`@export var x: PackedStringArray = []` apaga dados no editor.**
   Em scripts não-`@tool`, o padrão `= []` (Array comum em campo PackedStringArray) faz o editor
   descartar os valores do `.tres` ao carregar e **regravar o arquivo vazio** ao salvar. Isso apagou
   duas vezes `standard_phrases.tres` e `male_names.tres`. Use `@export var x: PackedStringArray`
   (sem padrão) ou `PackedStringArray()`. Por precaução, listas de Resource novas também estão sem `= []`.

2. **Criar classes/`.tres` com o editor aberto.** O editor não registra `class_name` novo nem lê os
   campos do recurso novo até recarregar. Sintomas: `Could not find type "X" in the current scope`,
   Inspector vazio, `.tres` sobrescrito vazio. Depois de criar arquivos por fora: **Projeto →
   Recarregar Projeto Atual, sem salvar**. Para código crítico, prefira
   `preload("res://...gd")` a depender do `class_name` (feito em `elevator_panel.gd`).

3. **Fim de linha (CRLF/LF).** O Git para Windows usa `core.autocrlf=true` e a Godot regrava
   `.import`/`project.godot` com LF. Resultado: dezenas de arquivos "modificados" sem mudança real.
   Confira com `git diff --ignore-cr-at-eol --stat`; **não commite** arquivos que só mudaram fim de linha.
   Solução definitiva sugerida (não aplicada): `.gitattributes` com `* text=auto eol=lf`.

4. **`.import` de assets novos precisam ir para o git** (guardam uid e configurações). Já aconteceu de
   só os PNGs estarem no stage.

5. **Repositório dentro do OneDrive.** Já causou `Permission denied` em `git stash -u` (pastas travadas).
   Evite `stash -u`; feche a Godot antes de operações grandes de git.

6. **Rename de arquivos quebra caminhos em merges.** O PR #16 moveu cenas/scripts para `scenes/` e
   `scripts/`; um merge automático gerou código que não compilava (`current_visita` vs `current_entry`).
   Sempre rode o jogo depois de merges, mesmo sem conflito marcado.

7. **`uid` em `.tscn` escrito à mão.** Ao reescrever um `.tscn`, preserve o `uid` do cabeçalho, senão
   cenas que referenciam por uid emitem "invalid UID" e caem no caminho.

8. **`Control.get_global_rect()` ignora `scale`.** Para nós escalados (painel do elevador 0,25), use
   `get_global_transform()` + `size * scale` (ver `tutorial.gd`).

9. **`Array.filter()` devolve Array sem tipo.** Atribuir a `Array[Tipo]` dá erro em runtime; use laço.

10. **Arte de NPC com offsets diferentes.** `joseNPC.tscn` tem sprite com escala 0,289 e offset; a Marta
	tem Sprite2D 256 px sem offset. Por isso Marta e visitantes usam alturas de ponto diferentes.

11. **`visitor.gd` tem efeito de profundidade** (0,2 → 3,0 ao andar). Na janela isso foi desligado
	igualando `queue_scale` e `desk_scale` antes de adicionar o nó.

12. **Painel antigo do elevador** só conectava os botões 1, 2, 3 e Negar; 4, 5, 6 e Subsolo nunca
	travavam. Corrigido no painel com sprites (todos os botões são iterados).

13. **Fontes pixel em tamanho errado ficam ilegíveis** (VCR em 8 px quebrava). Hoje as fontes não são
	pixel e o stretch é `canvas_items`, então texto pequeno (8–10 px) ainda é legível.

14. **Corrotinas e troca de cena.** Esperas pendentes (`wait_for_advance`) continuavam rodando após
	trocar de cena; `clear_dialogue()` agora encerra a espera e o tutorial aguarda frames antes de trocar.

15. **O editor apaga as falas do `day1.tres`** (já aconteceu 2 vezes: PR #36 e PR #39). Abrir/salvar o
	`day1.tres` com o projeto desatualizado regrava o arquivo sem a lista `falas_comuns` (PR #36) ou sem os
	20 `ext_resource` das falas, deixando a lista apontando para ids inexistentes (PR #39:
	`Can't load cached ext-resource id: fc_common1a`). Aí o `day1.tres` não carrega, a **recepção não abre**
    e o jogo para no tutorial. Antes de commitar o `day1.tres`: `grep -c fc_common day1.tres` deve dar 21
    (20 `ext_resource` + a lista) e a recepção tem de abrir. Recarregue o projeto antes de editar dias.

16. **Mover o `Sprite` do elevador** (o PR #39 pôs `position = (378, 11)` e um `Sprite2D` vazio na
    `elevator.tscn`) tira o elevador da tela; os atores continuam indo para o `DoorPoint` (porta invisível).

17. **Aviso `invalid UID: uid://d02lrjb830jbu` no `tutorial.tscn`.** O `tutorial_intro.tres` tem esse uid no
    cabeçalho, mas a Godot não o registra no cache (nem com `--headless -e`). É só aviso: a cena carrega
    pelo caminho e o jogo não é afetado.


18. **Texto de várias linhas dentro de `.tscn`/`.tres` com CRLF.** Com o Git do Windows (`autocrlf`), uma
    string que ocupa várias linhas no arquivo fica com `\r\n` dentro, e a Godot desenha o `\r` como
    uma linha a mais (espaço dobrado). Aconteceu na lista da equipe em `credits.tscn`. Escreva o texto numa
    linha só, com `\n` escapado: `text = "Rodrigo - Game Designer\nDaniel - Programador"`.

### Verificações complementares

- O número 21 do incidente 15 conta linhas que contêm `fc_common`, incluindo a lista. O `day1.tres` atual possui 24 falas comuns e `d4a`, `d4b`, `d5a` e `d5b` usam outros nomes. O caminho atual é `src/gameplay/schedules/day1.tres`. Compare cada referência com a declaração e o recurso esperado.
- No incidente 4, os arquivos laterais `*.import` preservam UID e configurações. O cache gerado da Godot fica em `.godot/`.

## Pendências e inconsistências registradas

- `tools/createscene.gd` é um EditorScript antigo. Ainda aponta para `src/levels/reception.tscn`. Caminhos históricos como `src/levels/`, `src/player/`, `src/run/`, `src/enemies/`, `exemple/` e `data/` estão ausentes deste checkout.
- **Entregador:** os dias 1 e 2 usam `src/npcs/resources/birdTest.tres` ("Entregador Lucas", sem tags, sprite e
  fala definidos na interação FIXA do dia). `Day2/entregador.tres` (tag `entregador`) não é usado por nenhuma
  agenda. O validador procura `delivery`/`generic_delivery`, então a regra "entregador vai ao 1º andar no
  dia 2" não se aplica a ele.
- `mensagem_fim` do dia 1 diz "você deixou aquele entregador ir para o terceiro andar... você não sabia!",
  embora mandá-lo ao 3º seja o certo pelo validador. A intenção da fala legada ficou pendente de confirmação com Rodrigo. Para a campanha, vale o roteiro v4.1.
- `DialogueUI`, `ManualPanel` e `ShiftSummary` em `src/gameplay/reception/scenes/reception.tscn` são `Control` vazios; `shift_summary.gd`
  existe mas não está ligado.
- Código/recursos sem uso: `phrase_set.gd` + `standard_phrases.tres` (frases padrão antigas),
  `src/npcs/level_day_config/day_config.gd` (`DayConfig`, substituído por `DayScheduleConfig`),
  `src/npcs/resources/visitors/common_npc_male1.tres` (o usado é o de `Day1/`),
  arquivos `.bak` em `src/ui/menus/` e `autoload/cheat_menu/`.
- `day2.tres` e `day3.tres` têm `andares_do_dia = null` (regravados pelo editor no commit 4c42c42). Funciona:
  ao carregar, o campo fica com o padrão 1–6 (conferido com `montar_dia()`).
- Ao criar um dia novo, preencher `falas_comuns` (senão andares sem fala ficam sem visitante).
- O tutorial destaca o "painel" e diz "escolher o andar no painel do elevador, ou negar o acesso";
  se a mecânica mudar, conferir `tutorial_intro.tres` no 2D e `story_lines.gd` no 3D.
- Os efeitos sonoros vieram baixos nos arquivos (ex.: `sucess` -46 dBFS de média, `passando_pagina` -61):
  se ficarem enterrados sob a música, subir `SFX_VOLUME_DB` (até ~+6) ou reexportar os arquivos.
- **Campanha 3D em andamento (plano F0–F9):** os Dias 1 e 2 usam as agendas da campanha do
  roteiro v4.1. A transição contínua do tutorial para o Dia 1 já está disponível. O Dia 3
  ainda usa a agenda legada e termina nos créditos provisórios. O prólogo e os figurantes
  da recepção continuam pendentes.
- **BUG-D2-001 — Dia 2, confronto após o quinto atendimento (P1 narrativa).** A homologação 19.1C.5
  reproduziu o mesmo desvio em `b06d3b4` e `4e89d69`. Com a semente 56, deixando passar
  a chamada de autorização de Godofredo e seguindo as regras do balcão, as quatro primeiras
  decisões válidas são X, S, X e S. A primeira viagem elegível para sabotagem só acontece
  no quinto atendimento, para o andar 2. `StoryDirector.begin_ride()` força o primeiro
  desvio elegível e `has_pending_beat()` aguarda esse desvio. D2-E e D2-06 do roteiro v4.1
  exigem pelo menos uma sabotagem resolvida nos quatro primeiros atendimentos, seguida
  pelo confronto exatamente após o quarto. O fluxo prossegue no cenário reproduzido.
  A correção requer definir como a agenda garante uma viagem elegível entre os quatro
  primeiros atendimentos mesmo quando a autorização se perde. A Sprint 19.1C.5.1 e a
  correção estão adiadas para a fase de revisão do Dia 2. [Roteiro v4.1](../game-design/Elevator_Protocol_Roteiro_v4_1.md)
- `reception_alarm_test.gd` saiu com segfault depois de imprimir `ALARM_RESULT checks=59 failures=0` em 2 de 36
  execuções na branch da campanha (0 de 12 na `develop` de 10/12/2026), as duas logo após execuções pesadas
  (suíte completa, reimportação). Sem backtrace no log; não se repetiu em 26 execuções seguidas, com ou sem
  `visitor_returns.gd`. Causa não identificada; observar se volta.
- Dia 2: a risada macabra da Marta no fim do ketchup (D2-13) não tem arquivo de áudio.
- Dia 1: a música para enquanto a Marta busca o Lucas e volta quando ela sorri; o roteiro pede que diminua.
- Dia 2: reiniciar o dia depois da discussão devolve a instrução do Lucas à prancheta (`story_director.on_retry`),
  mas esse caminho não tem teste automático.
- Nos dias 2 e 3, as regras de lore do banco não saem: a 2ª vaga (lore) é sempre a obrigatória
  (entrega / Tião). Decisão do Gustavo: manter assim.
