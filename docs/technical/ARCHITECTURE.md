# Arquitetura

## Implementação atual

`project.godot` inicia o [menu urbano](../../src/ui/menus/scenes/menu_urban_blockout.tscn) pelo
F5 e pela execução padrão. **Iniciar** abre o seletor dos três elevadores. Um slot vazio
publica o save antes de abrir `tutorial_3d.tscn`. Ao terminar o tutorial ou pressionar Esc, o
expediente começa na mesma sala e no mesmo viewport. A recepção 3D usa `campaign_day1.tres`,
`campaign_day2.tres` e o `day3.tres` legado, que abre a tela final pelo campo `cena_final`.
As agendas legadas continuam disponíveis para a recepção 2D e os testes I0–I6. O fim de turno
usa a transição “Dia N”, e uma falha terminal reinicia o expediente atual.

O controlador urbano coordena interface, store e `CampaignRun`. Pausa, cancelamento após
falha de gravação, créditos da campanha e menu de testes retornam à cena oficial. O replay
conserva o elevador de origem para reabrir o seletor de etapas. A abertura do menu restaura
as preferências e inicia a música. As preferências gráficas e de efeitos são globais.
A [prévia](../../src/ui/menus/scenes/save_selection_preview.tscn) continua disponível com
dados sintéticos.

`CampaignRun` coordena slot e checkpoint. `CampaignSaveStore` grava o JSON v1 que
`CampaignSaveFormat` valida. `StoryDirector` produz o resultado do turno a partir da execução
narrativa e dos dados de `ReceptionSession`. Com slot ativo, o avanço e a publicação do relatório
em `CampaignState` dependem de gravação bem-sucedida. Sem slot, o relatório é publicado em memória.
Ao abrir um slot validado, `CampaignRun` reconstrói a projeção a partir do histórico confirmado
antes da entrada da recepção. A associação ao slot e o estado em memória são limpos ao sair
da campanha. A tabela de agendas de `CampaignRun` atende ao tutorial, aos checkpoints e ao
menu de testes da campanha 3D.

O [roteiro aprovado v4.1](../game-design/Elevator_Protocol_Roteiro_v4_1.md) especifica o prólogo, a campanha até o Dia 5 e três finais. As marcações [E], [A] e [N] do roteiro se referem à build que serviu de base àquela revisão. Confira o código da branch para saber o que existe hoje. O [plano de finalização](../superpowers/plans/2026-12-09-plano-finalizacao-campanha.md) divide o roteiro em fases F0–F9; F0 (agenda por marcos, visitas roteirizadas, ligações obrigatórias, `CampaignState`), F1 (circulação e cabines), F2 (Dia 1) e F3 (Dia 2) estão implementadas e descritas em [Campanha do roteiro v4.1](#campanha-do-roteiro-v41-dias-1-e-2).

O [contrato de saves da campanha](CAMPAIGN_SAVES.md) descreve o armazenamento de três slots,
os checkpoints e os pontos de integração com a campanha.

## Cenas 3D e responsabilidades

O [README da recepção 3D](../../src/gameplay/reception_25d/README.md#arquitetura-definitiva--etapa-c-07112026) detalha a herança, os fixtures, os marcadores do balcão e os contratos de [encaminhamento incorreto](../../src/gameplay/reception_25d/README.md#encaminhamentos-incorretos-no-jogo-3d) e [alarme](../../src/gameplay/reception_25d/README.md#botão-vermelho--ocupação-e-cooldown). A base `scenes/reception.tscn` fornece ambiente, rotas e marcadores. `reception_3d.tscn` herda a base e configura a sessão. `tutorial_3d.tscn` herda a recepção, liga `tutorial_mode` e usa os passos de `story_lines.gd` na mesma sala, com destaque para livro, prancheta e painel. O jogo usa a textura de `RoomViewport` em `RoomView`. A recepção 2D e os fixtures são pontos de entrada separados.

`ReceptionSession` é a autoridade sobre fila, regras ativas e decisões. A apresentação coordena movimento, portas e UI. O painel seleciona um destino (1–6, -1 ou 999) e a apresentação define a cabine. **Cabines e circulação (roteiro G04/G06, fase F1).** Medido na cena: as cabines ficam na parede direita e a distância ao balcão segue o nome. `Elevator01` (z −1,8) = **E1**, embarque dos visitantes (`PILOT_CABIN`); `Elevator02` (z −5,2) = **E2**, retorno de quem subiu em segurança; `Elevator03` (z −8,6) = **E3**, Marta, Godofredo e demais personagens de história (`reception_3d.gd: STORY_CABIN/RETURN_CABIN`). Na cena jogável, `exit_right = true` faz os visitantes entrarem pela porta esquerda e os recusados saírem pela direita (`_exit_door/_exit_entrance`), e `story_cabin = "Elevator03"` põe a Marta na E3. Os dois exports ficam desligados nos fixtures I2–I6 (Marta na cabine 2, saída pela entrada usada).

- `reception_presentation.gd` (adaptador): pega a visita da sessão, aplica o sprite no `TestVisitor`
  (`test_sprite.gd`), anda pelas rotas (`visitor_movement.gd`, `visitor_orientation.gd`), controla portas
  (`automatic_door.gd` nas entradas, `elevator_door.gd` nas cabines) e a saída introduzida na I4. Sinais:
  `visit_reached_service(id)`, `visit_departed(id)`, `presentation_failed(motivo)`.
- `desk_service.gd` (I3): objetos do balcão (`desk_models.gd` = caixas provisórias), picking por raycast
  (`desk_picker.gd`), consultas modais (`desk_modal.gd` + `inspection_*.gd`, que reaproveitam a HUD 2D), fala
  (`paper_dialogue.gd`, a cena `Dialogue` original numa textura). Emite
  `decision_processed(result)`.
- `ElevatorSelection` e `VisitorMovementTest` (harness da sala pura) ficam **desligados** na cena de gameplay.
- `marta_actor.gd` (I5): a Marta é um **segundo ator** (`MartaGround`, cópia do sprite e da sombra do visitante),
  com movimento, orientação e balão de papel próprios. Usa a cabine de `cabin_name` (2 nos fixtures, 3 no jogo;
  Godofredo, Lucas e o visitante que volta usam o mesmo script). API com `await`: `arrive_from_entrance`,
  `arrive_from_cabin(sprite_chegada, sprite_saida, alvo, fechar_cabine, som)`, `speak`, `leave_into_cabin`, `walk_to`,
  `leave_through(porta, entrada)` e `exit_cabin_through` (sai de uma cabine direto para uma porta); `cancel()` faz
  todas devolverem `false`. No modo experimental, a orientação do visitante lê P e Marta copia o modo.
- `visitor_returns.gd` (F1): quem subiu em segurança (desfechos `arrived`, `saved`, `saved_basement`) volta pela E2
  e sai pela porta direita quando o próximo visitante embarca. Quando o último visitante do dia chega ao balcão, os
  que ainda estão em cima descem (retorno final), e o relatório espera todos saírem. Quem sumiu não volta. Não conta
  atendimento nem muda contadores.
- `reception_effects.gd` (I6): CanvasLayer 4 com as camadas do 2D (vermelho da falha, luzes apagando, luz
  vermelha do dia 2) e o tremor, aplicado ao `RoomView`. Mesmos valores do `reception_manager.gd`.

### Apresentação da recepção 3D

| Script | O que faz |
|---|---|
| `reception_3d.gd` | Raiz. 3D ajustado à janela por `_apply_resolution` com proporção 16:9, entre 640×360 e 2560×1440, câmera (posição, inclinação −14°; giro só pelas setas `<` e `>` da tela, `desk_camera_controls.gd`: 32°/s com o mouse sobre a seta, 64°/s com o botão apertado, amplitude `directional_angular_amplitude` = ±25°; a borda do mouse e A/D não giram mais, e o antigo limite de ±55° só vale no modo legado de bordas), HUD, tooltip, F9, susto do erro, fim do dia, final do dia 3 e o tutorial. |
| `desk_dressing.gd` | Veste o balcão com a **arte da HUD**: balcão com o miolo de `mesa.png`, abajur, luz de rosto e monitor com relógio do turno. `DESK_TOP` = 0,93 m (balcão mais baixo que o da sala experimental para os chibis aparecerem). |
| `desk_models.gd` / `desk_service.gd` | Objetos 3D do balcão. **Painel do elevador:** carcaça inclinada ~45° com **9 botões em 2 colunas** (5/6, 3/4, 1/2, S/X e CONFIRMAR), que afundam ao apertar (`_press_key`); botão desabilitado fica escuro e não reage. **Livro de Regras** fechado sobre o balcão (abre no modal) e prancheta de andares. Posições e escalas ficam em `reception_3d.tscn` (`PanelRest`, `BookRest`, `ClipboardRest`). `desk_service.gd` habilita cada tecla por `ReceptionSession.is_choice_allowed`. |
| `horror_director.gd` | Camada de terror (só apresentação: nunca decide nem valida). Ver abaixo. |
| `screen_hud.gd` | HUD 2D nítida: barra de instrução (traduz o `status` do `desk_service`), dia e atendidos, nome do objeto sob o mouse, dica de controles, narração do tutorial. |
| `ambience.gd` | Áudio **procedural** (AudioStreamGenerator, bus SFX): zumbido de lâmpada, estalos, batimento cardíaco, batidas no poço, impacto grave, drone no dia 3. Nenhum arquivo de áudio novo. |
| `shaders/room_post.gdshader` | Pós-efeito só da imagem 3D (`RoomView`): vinheta, grão, aberração cromática, distorção e pulso vermelho. |

A cena jogável configura opções dos scripts compartilhados para manter os comportamentos originais dos fixtures.
`reception_presentation.gd: fixed_paper` (habilitado na recepção e herdado pelo tutorial 3D, propagado às instâncias de
`paper_dialogue.gd`: balão no mundo, fixo ao NPC, sem billboard; o modo experimental é preservado),
`reception_camera.gd: keyboard_look/edge_hold/effect_rotation`, `visitor_orientation.gd: allow_mode_key`
(desligado no jogo; o cheat abre pelo `/jump` do console de desenvolvimento).

**Terror (`horror_director.gd`), crescendo por dia (`DAY_LOOK`):**
- Na primeira abertura do turno, a sala começa no escuro: as lâmpadas acendem falhando (`lights_on`). Neblina, luz, janelas (anoitecendo) e
  saturação pioram a cada dia e o dia 3 fica avermelhado.
- Visores de andar nas 3 cabines (T, 1–6, S). Quem embarca sobe andar por andar; ao chegar no **S** há impacto,
  tremor, pulso vermelho e "SUBSOLO" no monitor. O visor da cabine da Marta (`story_cabin`, a 3 no jogo) fica sempre
  no **S** e pisca antes de ela aparecer (`marta_incoming`), com batimento cardíaco enquanto ela está na sala.
- **Sem vultos** (roteiro, Dias 2–4): as vítimas do subsolo (`victims`, static) não voltam mais paradas na cabine de
  embarque nem aparecem nas cadeiras; não há figura atrás do passageiro na sabotagem nem a Marta parada no canto. As
  funções continuam no script, sem uso.
- Eventos aleatórios com visitante no balcão: luz piscando, batidas no poço e, no dia 3 legado, "ELA ESTÁ VENDO" no
  monitor e o flash subliminar da Marta ensanguentada. A porta de entrada e a cabine 3 não abrem mais sozinhas (a porta
  direita é a saída dos visitantes e a cabine 3 é dos personagens de história).
- Câmera de segurança no teto que segue o jogador (LED piscando). Regra das câmeras → "SORRIA." no monitor.
- **Fim do dia 3:** depois da fala, apagão, a cabine dela desce e o rosto ensanguentado aparece por um instante.
- Personagens: ciclo de passos com os quadros existentes (`npc_male_1` 1–3, `marta` 1–3) e balanço ao andar.
  Visitantes em tamanho humano (`pixel_size` 0,0084), iluminados pela sala (`shaded`), sem sombra projetada.

### Mecânicas do fluxo de três dias

| Mecânica | Como funciona | Onde |
|---|---|---|
| **Telefone** | O telefone da mesa toca (som procedural, fone tremendo, LED). Clique atende; a ligação aparece no canto superior esquerdo (Espaço passa a fala). Não atender em 22 s = chamada perdida (advertência se era do Godofredo). | `desk_devices.gd`, `story_director.gd`, `screen_hud.gd: show_call` |
| **Regra do 6º andar** | Do dia 1 em diante: só sobe ao 6º quem foi **anunciado pelo nome** por telefone; os outros que pedem o 6º: negar. A regra e os nomes ficam numa **folha de papel na mesa** (`sixth_floor_note.gd`), não na prancheta da Marta. A história transforma visitas futuras em convidados (nome único no dia) e às vezes num "penetra" não anunciado. | `src/gameplay/scripts/phone_rule.gd` (GUARDA/CONVIDADO, sem texto de prancheta), `ReceptionSession.add_extra_rule/override_upcoming`, `RuleValidator` (`visita` opcional, regras `final`), `desk_modal.gd` (não lista regras sem texto) |
| **Câmera do elevador + ALARME** | Quem embarca é visto ao vivo no monitor da mesa (câmera dentro da cabine 1). Alguns passeios **descem sozinhos** ao subsolo (luz vermelha; nenhum no Dia 1, garantido antes da discussão no Dia 2): o ALARME salva; se não apertar, ele some. Alarme sem motivo = advertência. **Dia 3:** a Marta proíbe o alarme na abertura; apertar ainda para a cabine, mas ela responde pelo alto-falante e o jogador leva advertência **a cada aperto** (3 sabotagens no dia: não dá para salvar todos sem ser demitido). O Seu Tião (tag `send_to_basement`) desce para limpar e não vira vítima. | `elevator_watch.gd`, `story_director.gd: begin_ride/_on_alarm_clicked` |
| **Ligação obrigatória** (roteiro G08) | Regra em `marcos_telefone`: a Marta liga (`story.deliver_essential_call`). O próximo visitante espera até ouvir; não atender em 22 s = advertência e toca de novo. A regra só entra na prancheta depois da fala. | `story_director.gd`, `reception_3d.gd: _announce_rules_by_phone` |
| **Visita roteirizada** | Visitas fixas podem liberar só alguns botões (Lucas: só S; S ou X), aceitar qualquer botão permitido como escolha (guardada no `CampaignState`), bloquear o alarme da viagem e dizer uma fala ao ir para o elevador. | `DayInteraction` (grupo "Decisão roteirizada"), `ReceptionSession.is_choice_allowed`, `desk_service.gd`, `elevator_watch.gd: alarm_locked` |
| **Advertências** | 3 = demitido: a Marta "consegue seu emprego de volta" e o mesmo dia recomeça (repreensão no balcão nos Dias 1–2; a partir do Dia 3, por telefone). | `story_director.gd: _warn`, `reception_3d.gd: _run_fired` |
| **Recomeço depois de falhar** | Atingir o limite de encaminhamentos incorretos ou de advertências leva à repreensão e ao recarregamento do mesmo dia **direto no atendimento**: sem luzes falhando, sem Godofredo nem Marta na abertura ("Dia N · de novo"). A regra do 6º andar volta à folha sobre a mesa; ligações de lore e a visita do Godofredo do dia 2 já ouvidas não se repetem (ligações de convidado sim, porque dão os nomes). | `reception_3d.gd: _retry_day/_skip_intro`, `story_director.gd: heard/on_retry`, `horror_director.gd: lights_now` |
| **Relatório do turno** | Antes de trocar de dia: atendidos, salvos, mandados ao subsolo, desaparecidos (com `?` quando o destino do Lucas é incerto), erros de encaminhamento, advertências e um comentário da Marta. Também é guardado no `CampaignState`. | `story_director.gd: report_text/day_report`, `screen_hud.gd: show_report` |

### Campanha do roteiro v4.1 (dias 1 e 2)

Textos em `story_lines.gd`; lógica em `story_director.gd` e `reception_3d.gd`.

- **Dia 1** (`campaign_day1.tres`, fase F2): a Marta abre o dia ("Prontinho!...") e sai pela E3; depois o Godofredo
  desce, explica telefone, 6º andar e alarme (sem falar do subsolo) e sobe. 5 visitantes aleatórios (andares 1–6) +
  **Lucas** no 6º atendimento (`evento = "lucas_d1"`, só S, alarme bloqueado, fala de saída "Valeu! É rapidinho."). **S fica desabilitado em todo o Dia 1 da campanha até o Lucas** (`ReceptionSession.is_choice_allowed`: dia 1 com marcos de regras só permite S quando a visita o lista em `botoes`); `submit_decision` rejeita S fora do Lucas sem contar erro. A fala de saída é exibida no balcão e a partida espera o fim dela (`reception_3d.gd: _close_parting_line`, no máximo `PARTING_READ_SECONDS` = 3 s, ou Espaço); o balão é do ator e seguiria o Lucas andando, por isso nunca sobrevive ao embarque.
  Regras depois do 1º e do 3º: RH (2→5) e Marketing (4→negar), em ordem sorteada, com as falas de chegada e saída de
  `RULE_TALK[1]` e lore opcional (Rogério, batidas, câmeras). Nenhum desvio de elevador (`TAKEOVERS[1] = 0`). Como o S
  está bloqueado fora do Lucas, o visitante comum não pode ser mandado ao Subsolo. Fim do dia
  (`run_custom_ending`, `LUCAS_D1`): o Lucas chega ao S, a Marta sai da E3, percebe, desce, volta com ele, grita, ele
  sai vivo pela direita, ela sorri e avisa que o subsolo precisa da autorização dela; depois o relatório. O Lucas
  conta como "mandado ao subsolo", nunca como vítima.
- **Dia 2** (`campaign_day2.tres`, fase F3): a Marta sai da E3, fala de ontem e dita **duas regras** na mesma conversa
  (marcos `[0, 0, 6]`; banco TI 3→negar, Refeitório 1→S, Marketing 4→2, Arquivo 5→2; lore recepcionista, botão S e
  contagem). Godofredo liga com 0 atendimentos (aviso) e com 1 (convidado, "confira o nome do visitante"). 9 aleatórios +
  **Lucas** no 10º (`evento = "lucas_d2"`, só S/X, escolha livre, `chave_escolha = "lucas_d2"`). A primeira viagem
  elegível antes da discussão sempre desce sozinha (máx. 2 sabotagens no dia). **Discussão** (`run_beat`, `DAY2_VISIT`):
  depois do 4º atendimento e da primeira sabotagem (se a jogadora negou todos até só restar o Lucas, acontece assim
  mesmo, com a fala "sem alarme"); o Godofredo sai da E3 e cobra (a fala muda se o alarme foi apertado) e vai para a
  esquerda do balcão; a Marta sai da E3 para a direita; discutem em diagonal; ele sobe; ela vai ao balcão, comenta um
  desaparecimento se houve (`MARTA_AFTER_TAKEN[2]`) e dá a instrução da entrega, anotada na prancheta sem efeito no
  validador. 3ª regra por **telefone** depois do 6º (ligação obrigatória). Fim: Lucas **X** → ele sai vivo pela direita
  e a Marta vem com raiva (`LUCAS_D2_REFUSED`); Lucas **S** → alarme bloqueado, o fim só começa quando ele chega ao S,
  suspense, Marta ensanguentada com `END_LINES[2]`. Relatório com `?` nos desaparecidos só quando o Lucas desceu.
- **Dia 3** ainda é o legado (`day3.tres`: a Marta proíbe o alarme, Tião, créditos) até a fase F4.

O contador de encaminhamentos incorretos cobre destinos confirmados, inclusive o Subsolo. Uma recusa indevida segue o fluxo de falha próprio de `_run_failure`. As advertências usam um contador separado.

## Configuração do projeto

| Item | Valor | Observação |
|---|---|---|
| Resolução base | 640 × 360 | Base lógica da HUD. A recepção 3D ajusta o SubViewport à janela. |
| Janela | Overrides de 1920 × 1080, modo 3 (tela cheia) | O tamanho efetivo depende da janela e da tela |
| Stretch | `canvas_items` | Texto é desenhado na resolução da janela (fica liso) |
| Filtro de textura | Nearest (`default_texture_filter=0`) | Pixel art nítido |
| Snap 2D | `snap_2d_transforms_to_pixel=true` | |
| Autoloads | `Dialogue`, `SceneTransition`, `MusicMenu`, `Audio`, `CheatMenu`, `CampaignRun`, `CampaignState` | `CampaignState`: ver [Estado da campanha](#estado-da-campanha). `MusicMenu` é registrado pelo **caminho** (`res://sounds/music/menu/music_menu.tscn`): pelo uid dava "Unrecognized UID" |
| Áudio | `default_bus_layout.tres` | Buses `Master`, `Music`, `SFX` (os sliders das opções usam esses nomes) |
| Input | Atalhos de desenvolvimento | O atalho de pular dia usa **F9** direto no código (`SKIP_DAY_KEY` no 3D e `TECLA_PULAR_DIA` no 2D) |

Fontes em uso (`assets/fonts/`, desde a reorganização do PR #52): `pixeloid_sans.ttf`,
`pixeloid_sans_bold.ttf` e `pixeloid_mono.ttf`. As cenas da HUD e o `dialogue.tscn` já apontam para esse caminho.
Jersey10, Chewy, DynaPuff e os recursos `dynapuff_*.tres` não existem mais (a antiga pasta `fonts/resources/` está ausente deste checkout).

## Mapa de diretórios

```
autoload/
  dialogue/            Caixa de fala global (balão de fala, com páginas)
  scene_transition/    Fade + título entre cenas
  cheat_menu/          cheat_menu.gd (autoload CheatMenu: aberto por `/jump`)
  audio/               audio.gd (autoload Audio: todas as músicas, com fades, + efeitos sonoros)
  campaign/            campaign_state.gd (autoload CampaignState: escolhas e relatórios da campanha, em memória)
assets/fonts/          pixeloid_sans.ttf, pixeloid_sans_bold.ttf, pixeloid_mono.ttf
sounds/
  music/               musica_*.wav/.mp3 (faixas por contexto); music_*.wav/.mp3 antigos, sem uso no código
	menu/              music_menu.tscn/.gd (autoload MusicMenu: fachada da música do menu no Audio)
  sfx/                 BotãoPressionado.mp3, chegou_elevador.mp3, digitando.mp3, erro.mp3,
					   sucess.mp3, passando_pagina.mp3, MartaSubsoloKetchup.mp3
default_bus_layout.tres  buses Music e SFX
src/
  gameplay/
	reception/         scenes/reception.tscn + scripts/reception_manager.gd (recepção 2D legada)
	reception_25d/     Recepção 3D do jogo, base experimental e fixtures
	hud/               scenes/ + scripts/: reception_hud, elevator_panel/button, company_book, rules_board,
					   shift_summary; assets/ (arte da HUD 4x: main_hud, buttons,
					   company_book, rules, Elevador)
	resources/         company_directory.tres (livro de andares)
	scenes/            elevator.tscn (elevador 2D da parede)
	schedules/         day1.tres, day2.tres, day3.tres (agendas legadas: 2D e testes I0–I6)
	                   campaign/ (agendas da campanha 3D do roteiro v4.1: campaign_day1.tres, campaign_day2.tres)
	scripts/           reception_session (estado do atendimento), day_schedule, day_interaction,
					   marta_rule, elevator, company_data/directory
	tutorial/          scenes/tutorial.tscn, scripts/ (tutorial, tutorial_step, tutorial_script),
					   resources/tutorial_intro.tres (roteiro)
  npcs/
	assets/            Sprites 256x256 dos NPCs (jose, marta, lucas, tiao, manfredo, ...)
	dialogue/          npc_dialogue.gd + dialoguesCommon/ (dia 1), dialoguesDia2/, dialoguesDia3/ (<N> andar/*.tres)
	resources/         Day1/, Day2/, Day3/ (tiao.tres), birdTest.tres (entregador), scripts/ (visitor_data,
					   name_list, phrase_set), visitors/ (male_names.tres, standard_phrases.tres, ...)
	scenes/            visitor.tscn, marta.tscn, characters/ (cenas visuais dos NPCs)
	scripts/           visitor.gd
  shared/scripts/      rule_validator.gd
  ui/menus/            scenes/ (cenas), scripts/ (menu, options, credits, pause, options_pause, end_screen,
					   display_mode); assets/ (tela inicial *.jpg, buttons/)
test/unit/             testes GUT (test_rule_validator.gd)
tests/gameplay_regression/  testes SceneTree da I0/I1 (fluxo 2D, sessão, agendas) + fixtures/
addons/gut/            plugin GUT
docs/                  decisions/ (2026-10-18-audios-e-cutscene-ketchup.md), superpowers/ (planos e especificações)
                       game-design/ (roteiro v4.1), technical/ (docs operacionais)
tools/createscene.gd   EditorScript antigo (desatualizado, ver KNOWN_ISSUES.md)
```

## Lógica e serviços compartilhados

### Sessão de atendimento

Desde a I1, o estado lógico do dia vive em um Node filho e termina com a cena. O manager 2D cria o Node em `_create_session()`. A cena 3D declara seu próprio `ReceptionSession`. A sessão é independente de atores, coordenadas, HUD, áudio e tweens.
- Guarda fila, visita atual (`current_entry`, `current_visit_id`), regras sorteadas/ativas, contagem e estado
  (`State`: INTRO, READY, ARRIVING, SERVING, RESOLVED, INTERVAL, RULE, CONCLUDING, FAILED, TRANSITION, CLOSED).
- Chama `montar_dia()` **uma vez** em `start_day()`; os snapshots da fila são somente leitura.
- Comandos com identidade: `request_next_visit(geração)`, `service_reached(id)`, `submit_decision(id, código)`
  (ponto de validação no `RuleValidator`, com `{}` para comando rejeitado), `complete_visit(id)` (conta uma visita resolvida),
  `take_due_rule`/`activate_pending_rule`/`finish_rule`, `finish_interval(id)`. Fora de ordem → ignorado.
- `generation` muda em reinício/transição/fechamento: callbacks antigos comparam a geração e desistem.
- O manager 2D continua sendo a fachada: `queue_data`, `active_rules`, `current_entry` etc. são consultas
  delegadas à sessão. `ReceptionManager.dia_em_andamento` (static) continua no manager.
- Modo de marcos (roteiro v4.1): `take_waiting_rule(geração)` entrega regras devidas fora do intervalo pós-visita
  (abertura no marco 0, em INTRO; outra regra no mesmo marco, em READY) e `finish_rule` volta ao estado de origem.
  `is_phone_rule(regra)`, `complement_for(regra)` e `is_choice_allowed(código)` (botões permitidos na visita atual;
  botão fora deles é recusado com `{}` e não conta como erro; com `escolha_livre` o resultado traz `escolha`).
- Modos de prévia, usados só pelo 2.5D: `start_arrival_preview` (I2), `start_service_preview` (I3) e
  `start_dispatch_preview` (I4). `start_day` desliga todos.

### Validação de destino

`andar_esperado(visitante, fala, dia, regras)` devolve o destino correto; `validar_decisao` compara.
Ordem de aplicação:
1. Tag `intruder` ou `deny_access` → **negar (999)**.
2. Base: `fala.andar_desejado`.
3. Dia ≥ 2 e tag `delivery`/`generic_delivery` → **1º andar**.
4. Tag `send_to_basement` → **subsolo (-1)**.
5. Regras da Marta já ditadas (`MartaRule.aplicar`): se o andar **pedido** = `andar_pedido`, vira `andar_destino`. Regras de telefone usam também os dados de `visita`; as marcadas como `final` são aplicadas por último (ver [mecânicas do fluxo de três dias](#mecânicas-do-fluxo-de-três-dias)).

Códigos: andares 1–6, subsolo **-1**, negar **999** (`RuleValidator.DENY_ACTION`, `ElevatorPanel.DENY_CODE`).

### Agenda do dia

- `DayScheduleConfig`: `dia_numero`, `proximo_dia`, `cena_final` (só no último dia), `sprite_marta_fim`, `suspense_antes_do_fim`, `som_no_escuro`,
  mensagens da Marta (início, fim, falha), `intervalo_regras` (padrão 2; 0 desliga), `regras_por_dia`,
  `regras_marta` (banco sorteado), `regras_obrigatorias` (ditas todo dia), `pool_padrao`, `interacoes`,
  `andares_do_dia`, `falas_comuns`, `usar_falas_do_visitante` (desligado = só `falas_comuns`).
- `DayInteraction`: modo ALEATÓRIO (sorteia do `pool` ou do `pool_padrao`) ou FIXO
  (`visitante`, `sprite`, `dialogo` forçados), com `repeticoes`. Entradas de FIXO recebem `"fixo": true`.
- `montar_dia()`:
  - os visitantes **aleatórios** cobrem todos os `andares_do_dia` (padrão 1–6), cada um ao menos uma
	vez, em **ordem sorteada**; a fala de cada um é sorteada entre as falas daquele andar (do próprio
	visitante + `falas_comuns`), **sem repetir texto no dia**. Visitantes FIXOS mantêm a fala deles;
  - escolhe `regras_por_dia` regras em **ordem fixa**: a 1ª aparição da Marta (depois do 2º visitante)
	dita uma **regra de andar** (com efeito); as seguintes só **regras de lore** (sem efeito, não limitam
	andar). `regras_obrigatorias` entram no grupo delas (as de lore vêm antes das sorteadas: nos dias 2 e 3
	a 2ª regra é sempre o aviso da entrega/do Tião). Regras de andar que mudariam o destino de um
	visitante FIXO ficam de fora naquele dia;
  - **garante 1 caso de regra**: um visitante aleatório depois da regra de andar pede o andar dela
	(marcado com `"caso_regra": true`); a ordem das regras não muda.
	O caso **nunca é o visitante logo depois da regra** (vem pelo menos um depois), e o visitante
	logo depois de qualquer regra com efeito não pede o andar dela (`_evitar_caso_no_proximo`).
- Entrada da fila: `{visitor, dialogue, nome, sprite, fixo, caso_regra?}` (+ `botoes`, `escolha_livre`,
  `alarme_bloqueado`, `chave_escolha`, `evento`, `fala_saida` nas visitas fixas que os definem).
- **Modo de marcos (roteiro v4.1, fase F0):** com `marcos_regras` preenchido (ex.: dia 2 = `[0, 0, 6]`), cada marco
  recebe uma regra **com efeito**, sorteada sem repetir o andar de origem no dia; a lore vira complemento opcional
  (`chance_complemento`), nunca ocupa vaga. Cada regra tem um caso garantido depois do visitante logo seguinte ao
  anúncio (casos diferentes por regra). `marcos_telefone` diz quais marcos chegam por telefone. `regras_obrigatorias`
  ficam fora do sorteio (a história as comunica). `montar_dia()` devolve também `marcos` e `complementos`. Vazio = modo
  antigo (`intervalo_regras`), cuja ordem de sorteio (regras, depois andares) não pode mudar: as seeds congeladas dos
  testes I0/I1 dependem dela. O validador já avalia cada regra sobre o andar **pedido**, então regras não se encadeiam.
- **Visita roteirizada (`DayInteraction`, grupo "Decisão roteirizada", só FIXO):** `botoes_permitidos` (ex.: Lucas
  `[-1]` ou `[-1, 999]`), `escolha_livre`, `alarme_bloqueado`, `chave_escolha` (onde a escolha fica no
  `CampaignState`), `evento` (gancho de história, ex.: `"lucas_d1"`) e `fala_saida`.

### Estado da campanha

`CampaignState` projeta `choices`, `snapshots` (relatórios diários) e fatos narrativos por dia.
`facts_for_day(day)` devolve uma cópia dos fatos confirmados. `totals()` soma os campos registrados
de cada dia, incluindo recusas e chamadas perdidas. `incerto` indica a existência de pelo menos
um relato de destino incerto. As escolhas do turno ficam em `StoryDirector` até a publicação do
resultado. O tutorial sem slot começa uma campanha nova em memória. Em scripts `-s`, acesse via
`root.get_node("CampaignState")`.

O replay de uma campanha concluída restaura a projeção pelo snapshot inicial da etapa. Os
resultados da tentativa vivem em memória e são descartados ao retornar ao seletor do elevador de
origem. O histórico persistido continua sendo o original. O [contrato do replay](CAMPAIGN_SAVES.md#seleção-de-etapas-e-replay)
descreve as fronteiras de gravação e a navegação.

### Dados de visitantes e ator 2D

- `VisitorData` (`@tool`): `nome`, `nome_aleatorio` + `lista_nomes` (padrão `male_names.tres`),
  `cena` **ou** `sprites` (sorteia um), `tags`, `dialogos`. `pick_visit()` sorteia fala (sem repetir), nome e sprite.
  Os campos legados ocultos preservam a sequência dos sorteios das agendas existentes. A visita gerada carrega apenas os dados usados no atendimento.
- `Visitor` (Node2D): `setup`, `move_to_slot(pos, callback, is_desk_slot)`, `leave_to`, animação de
  passos (bob). Tem efeito de profundidade (`queue_scale` → `desk_scale`) que a recepção **neutraliza**.
- A Marta usa o mesmo `visitor.gd`.

### Caixa de fala global

```gdscript
Dialogue.display_dialogue(nome, texto, false)
Dialogue.clear_dialogue()          # também encerra qualquer wait_for_advance pendente
await Dialogue.wait_for_advance(s) # s <= 0: espera só o jogador
```
Com `skippable`, mostra "[Espaço/clique] acelerar" (completa a digitação) e depois "[Espaço/clique] continuar".
**Clique como Espaço (10/12/2026):** um clique esquerdo sobre o balão faz o mesmo que o Espaço. Na 3D, o balão é uma
textura no mundo; `paper_dialogue.gd: click_advances/contains_screen_point` projeta os cantos dele na tela (via
`RoomView`) e encaminha um `ui_accept` sintético; `desk_service.gd` (visitante) e `marta_actor.gd` (Marta, Godofredo,
Lucas) testam o clique em `_input`, antes do seletor de objetos do balcão. Na HUD (`screen_hud.gd`), clicar em
qualquer lugar avança o relatório e a narração do tutorial, e clicar dentro da caixa de ligação avança a ligação. A
tela final (`end_screen.gd`) e o balão global da 2D (`dialogue.gd`) também aceitam o clique. Clicar fora do balão
continua servindo para usar os objetos do balcão.
Falas de visitantes ficam disponíveis durante a decisão. Espaço pode avançar páginas quando o texto ocupa mais de uma.

### Transição entre cenas

`SceneTransition.transition_to(caminho, titulo := "")`: escurece, mostra o título, troca a cena e
clareia; emite `finished`. Bloqueia cliques durante a troca.

### Livro e prancheta

- `company_book.gd`: `next_page()` / `previous_page()` com volta circular; título do andar em tamanho 12
  (com 15, "1º andar" ocupa 86 px numa coluna de 76 e encosta na outra coluna); dados em
  `company_directory.tres` (7 entradas: 1º–6º e Subsolo por último). Logo só aparece se preenchido.
- `rules_board.gd`: `open()`, `close()`, `toggle()`, `add_rule(texto)`, `clear_rules()`.

### Áudio

As músicas ficam em `sounds/music/`; os efeitos, incluindo `MartaSubsoloKetchup.mp3`, em `sounds/sfx/`.
Toda a música passa pelo player único do `Audio` (`autoload/audio/audio.gd`, registrado pelo caminho), no bus
`Music`: nunca duas faixas ao mesmo tempo. `play_track(faixa)` faz fade-out da atual (`FADE_OUT`, 1,5 s) e fade-in
da nova (`FADE_IN`, 2,0 s); pedir a faixa que já toca não a reinicia (se ela estava sumindo, volta ao volume).
`fade_out_music()` some e para. Arquivo ausente ou inválido: `push_warning` e silêncio. `MusicMenu` (autoload) é
só uma fachada sem stream: `play_if_stopped()` pede `TRACK_MENU` e `stop_music()` some com ela. O `Audio` também
tem um player de loop e seis vozes de efeito.

| Faixa (`TRACK_*`) | Arquivo | Quando | Onde |
|---|---|---|---|
| `MENU` | `musica_inicio_1.wav` | Menu urbano e opções; volta ao fechar os créditos do menu | `menu_urban_interface._ready`, `_return_to_menu`; `menu.gd` |
| `CREDITOS` | `musica_creditos_1.wav` | Créditos rolantes, painel de créditos do menu e créditos da `end_screen` | `credits_roll._ready`, `_open_credits`, `end_screen._rolar_creditos` |
| `PROLOGO` | `musica_prologo_1.wav` | Prólogo, da abertura até cruzar a porta do prédio | `prologue_audio.reset` |
| `DIA1E2` | `musica_dia1e2_1.wav` | Da porta do prédio, pelo tutorial, até o fim do Dia 2 | `prologue_audio` (`lobby_music`), `reception_3d._ready_tutorial`, `reception_presentation._ready` |
| `DIA3E4` | `musica_dia3e4_1.wav` | Dias 3 e 4 | `reception_presentation._ready` (`track_for_day`) |
| `DIA5` | `musica_dia5_1.wav` | Recepção do Dia 5, até entrar no elevador | `day5_reception._ready` / `_try_board` (fade-out) |
| `SUBSOLO` | `musica_subsolo_2.mp3` | Chegada ao Subsolo até o golpe (`chase_ready`) | `day5._arrive` |
| `PERSEGUICAO` | `musica_perseguicao_1.mp3` | Perseguição, começando e voltando (loop) a 19 s | `day5_chaser.start` / `_finish` (fade-out) |

Fim do dia: `_close_day` faz fade-out antes do relatório; o dia seguinte faz fade-in. Loop: WAV com
`edit/loop_mode=2` na importação; MP3 com `loop=true` (perseguição com `loop_offset=19.0`), religados em código.

| Som | Quando | Onde |
|---|---|---|
| `BotãoPressionado` | Qualquer botão do painel do elevador (inclui X e Confirmar) | `elevator_button._gui_input` |
| `chegou_elevador` | Porta do elevador abre estando fechada: -6 dB (50%); quando a Marta sai, volume normal e pitch 0,7 | `elevator._tocar_chegada` (`release(..., som_da_marta)`) |
| `digitando` | Narração da intro (tutorial), enquanto o texto aparece | `tutorial._show_narration` |
| `passando_pagina` | Setas do livro de andares | `company_book.next_page/previous_page` |
| `sucess` / `erro` | Acerto / erro do andar | `_process_success` / `fail` |
| `MartaSubsoloKetchup` | Fim do dia 2, no escuro (`som_no_escuro` do `day2.tres`) | `_apagar_luzes` |

O MP3 do `digitando` foi importado sem loop: `audio.gd` liga `loop` em código.

**Volumes (tudo no `audio.gd`):**
- `DEFAULT_BUS_PERCENT`: volume inicial dos sliders em % (50 nos três). Em Master e SFX o ganho é
  `% × MAX_GAIN` (50% = 0 dB); em Music é `%` (50% = -6 dB). O menu urbano salva e restaura os valores em
  `user://menu_preferences.cfg`. O Master tem um limitador cujo teto desconta o ganho do próprio bus.
- `MUSIC_VOLUME_DB` (-6): o mesmo para todas as faixas. `SFX_VOLUME_DB`, `LOOP_VOLUME_DB`: **em dB, não em %**.
  As faixas não foram normalizadas (loudness integrado de -11,4 a -28,5 LUFS).

### Menu de testes

`autoload/cheat_menu/cheat_menu.gd` (registrado pelo caminho; interface montada em código, sem `.tscn`).
No fluxo jogável, o comando `/jump` do console de desenvolvimento abre o menu de testes e pausa o jogo enquanto aberto. **Esc** fecha o cheat e restaura a pausa anterior se ela já estava aberta. Botões: Primeira/Segunda/Terceira fase (Dia 1/2/3) e Menu inicial.
Ir para um dia = `reception_presentation.gd: dia_em_andamento = <agenda do dia>` (Dias 1 e 2: `schedules/campaign/campaign_dayN.tres`; Dia 3: `day3.tres`) + `SceneTransition.transition_to(reception_3d, "Dia N")`,
o mesmo caminho do fim do dia. Antes de trocar: despausa, limpa a fala, para o loop do `Audio` e a música do menu;
depois que a cena nova entra, limpa a fala de novo (a cena antiga continua rodando durante o fade).
Para tirar da build final: remover a linha `CheatMenu` de `[autoload]` no `project.godot`.

## Cenas e componentes auxiliares

- `autoload/dialogue/dialogue.tscn`: CanvasLayer 10 com o **balão de fala** (`balão de fala vazio.png`,
  0,22 do tamanho, em 220,24; a ponta à esquerda aponta para quem fala), `NameLabel` (PixeloidSans-Bold 14),
  `TextLabel` (PixeloidSans 10), `SkipHint`. A HUD não tem mais prancheta de fala nem janela de vidro.
  **Fala longa vira páginas** (`_paginate`): cada página cabe no balão, quebrando no fim de frase quando dá
  e sem deixar 1-2 palavras soltas na última. Espaço: completa a digitação → próxima página → (última) continua.
  Visitantes (não aceleráveis) também passam página com Espaço. Não diminuir a letra para caber:
  com `line_spacing = -2` as linhas se encostam.
- `autoload/scene_transition/scene_transition.tscn`: CanvasLayer 50, `Fade` + `Title` (PixeloidSans).
- `src/gameplay/hud/scenes/company_book.tscn` e `rules_board.tscn`: componentes da HUD
  (também reaproveitados pelas consultas do balcão 2.5D).
- `src/npcs/scenes/visitor.tscn`: nó base do visitante (script `visitor.gd`).
- `src/npcs/scenes/marta.tscn`: Marta = `visitor.gd` + Sprite2D 256 px.
- `src/npcs/scenes/characters/*`: cenas visuais dos NPCs (jose, CommonNPCs, PassaroTeste).
- `src/ui/menus/scenes/menu.tscn`: menu legado preservado para abertura direta. Tem fundo
  animado com os 3 quadros `tela inicial do game N frame.jpg`
  (`AnimationPlayer`) e botões `TextureButton` (`Play`, `Options`, `Quit`, arte em `assets/buttons/`).
  `menu.gd` chama `Audio.play_track(Audio.TRACK_MENU)`.
- `options.tscn`, `credits.tscn` e `menu_qr_code.tscn` fazem parte da cadeia isolada do
  menu legado. As opções, os créditos e o QR do menu oficial ficam nos painéis urbanos.
- `end_screen.tscn` + `scripts/end_screen.gd`: tela de fim de jogo. Epílogo em tela escura (const `EPILOGO`,
  Espaço acelera/continua, como a narração do tutorial), "Fim.", créditos subindo (const `CREDITOS`,
  `[estilo, texto]` com estilos titulo/sub/secao/nome/espaco) e "Voltar ao menu". Esc pula para o fim dos
  créditos; Esc de novo volta ao menu. Abaixa a música do jogo e toca a do menu nos créditos. Zera o estado estático de dia do 2D e do 3D.
- `src/ui/menus/scenes/pause.tscn` + `src/ui/menus/scripts/pause.gd`: Esc pausa (`get_tree().paused`); Esc com a prancheta de regras aberta só
  fecha a prancheta (`rules_board.gd` usa `_shortcut_input`). "Menu principal" chama `Dialogue.clear_dialogue()`.
  `src/ui/menus/scenes/options_pause.tscn` + `src/ui/menus/scripts/options_pause.gd`: opções dentro do pause.
