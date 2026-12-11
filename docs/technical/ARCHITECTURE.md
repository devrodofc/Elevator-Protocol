# Arquitetura

## Implementação atual

`project.godot` inicia [menu.tscn](../../src/ui/menus/scenes/menu.tscn) (`uid://b6hgpbqqj2j76`). **Jogar** abre `tutorial_3d.tscn`, que inicia o Dia 1 na mesma sala ao terminar ou ao pressionar Esc. A recepção lê `day1.tres` → `day2.tres` → `day3.tres` e abre `end_screen.tscn` pelo campo `cena_final`. O fim do turno usa a transição “Dia N”, e a falha terminal reinicia o mesmo dia. O estado estático do dia no 3D fica em `reception_presentation.gd: dia_em_andamento`. Uma sessão com slot usa `CampaignRun` para restaurar o dia e a continuidade persistida. O tutorial e a tela final limpam o estado visual anterior. O menu também dá acesso a opções e créditos. Na recepção, Esc abre a pausa com Continuar, Opções, Menu principal e Sair do jogo.

O [roteiro aprovado v4.1](../game-design/Elevator_Protocol_Roteiro_v4_1.md) especifica o prólogo, a campanha até o Dia 5 e três finais. Também define uma política de cabines e retornos que difere da implementação de três dias. As marcações [E], [A] e [N] do roteiro se referem à build que serviu de base àquela revisão. Confira o código da branch para saber o que existe hoje.

O [contrato de saves da campanha](CAMPAIGN_SAVES.md) descreve o armazenamento de três slots,
os checkpoints e os pontos de integração com a campanha.

## Cenas 3D e responsabilidades

O [README da recepção 3D](../../src/gameplay/reception_25d/README.md#arquitetura-definitiva--etapa-c-07112026) detalha a herança, os fixtures, os oito marcadores do balcão e os contratos de [encaminhamento incorreto](../../src/gameplay/reception_25d/README.md#encaminhamentos-incorretos-no-jogo-3d) e [alarme](../../src/gameplay/reception_25d/README.md#botão-vermelho--ocupação-e-cooldown). A base `scenes/reception.tscn` fornece ambiente, rotas e marcadores. `reception_3d.tscn` herda a base e configura a sessão. `tutorial_3d.tscn` herda a recepção, liga `tutorial_mode` e usa os passos de `story_lines.gd` na mesma sala, com destaque para livro, prancheta, crachá e painel. O jogo usa a textura de `RoomViewport` em `RoomView`. A recepção 2D e os fixtures são pontos de entrada separados.

`ReceptionSession` é a autoridade sobre fila, regras ativas e decisões. A apresentação coordena movimento, portas e UI. O painel seleciona um destino (1–6, -1 ou 999) e a apresentação define a cabine. A cabine 1 (`PILOT_CABIN`) recebe a visita regular, a 2 é usada por Marta e a 3 por Godofredo no fluxo documentado. Consulte a regra G06 do roteiro para a política aprovada da expansão.

- `reception_presentation.gd` (adaptador): pega a visita da sessão, aplica o sprite no `TestVisitor`
  (`test_sprite.gd`), anda pelas rotas (`visitor_movement.gd`, `visitor_orientation.gd`), controla portas
  (`automatic_door.gd` nas entradas, `elevator_door.gd` nas cabines) e a saída introduzida na I4. Sinais:
  `visit_reached_service(id)`, `visit_departed(id)`, `presentation_failed(motivo)`.
- `desk_service.gd` (I3): objetos do balcão (`desk_models.gd` = caixas provisórias), picking por raycast
  (`desk_picker.gd`), consultas modais (`desk_modal.gd` + `inspection_*.gd`, que reaproveitam a HUD 2D), fala
  (`paper_dialogue.gd`, a cena `Dialogue` original numa textura) e crachá (`badge_transfer.gd`). Emite
  `decision_processed(result)`.
- `ElevatorSelection` e `VisitorMovementTest` (harness da sala pura) ficam **desligados** na cena de gameplay.
- `marta_actor.gd` (I5): a Marta é um **segundo ator** (`MartaGround`, cópia do sprite e da sombra do visitante),
  com movimento, orientação e balão de papel próprios. Usa só a **cabine 2** (`Elevator02`). API com `await`:
  `arrive_from_entrance`, `arrive_from_cabin(sprite_chegada, sprite_saida)`, `speak`, `leave_into_cabin`; `cancel()`
  faz todas devolverem `false`. No modo experimental, a orientação do visitante lê P e Marta copia o modo.
- `reception_effects.gd` (I6): CanvasLayer 4 com as camadas do 2D (vermelho da falha, luzes apagando, luz
  vermelha do dia 2) e o tremor, aplicado ao `RoomView`. Mesmos valores do `reception_manager.gd`.

### Apresentação da recepção 3D

| Script | O que faz |
|---|---|
| `reception_3d.gd` | Raiz. 3D ajustado à janela por `_apply_resolution` com proporção 16:9, entre 640×360 e 2560×1440, câmera (posição, inclinação −14°, A/D/setas, borda do mouse de 3,5%, sem girar com o mouse sobre algo clicável), HUD, tooltip, F9, susto do erro, fim do dia, final do dia 3 e o tutorial. |
| `desk_dressing.gd` | Veste o balcão com a **arte da HUD**: painel com `painel elevador.png` e os sprites dos botões (afunda, acende, `BotãoPressionado`), livro, prancheta e crachá com as figuras originais, balcão com o miolo de `mesa.png`, abajur, luz de rosto e monitor com relógio do turno. `DESK_TOP` = 0,93 m (balcão mais baixo que o da sala experimental para os chibis aparecerem). |
| `horror_director.gd` | Camada de terror (só apresentação: nunca decide nem valida). Ver abaixo. |
| `screen_hud.gd` | HUD 2D nítida: barra de instrução (traduz o `status` do `desk_service`), dia e atendidos, nome do objeto sob o mouse, dica de controles, narração do tutorial. |
| `ambience.gd` | Áudio **procedural** (AudioStreamGenerator, bus SFX): zumbido de lâmpada, estalos, batimento cardíaco, batidas no poço, impacto grave, drone no dia 3. Nenhum arquivo de áudio novo. |
| `shaders/room_post.gdshader` | Pós-efeito só da imagem 3D (`RoomView`): vinheta, grão, aberração cromática, distorção e pulso vermelho. |

A cena jogável configura opções dos scripts compartilhados para manter os comportamentos originais dos fixtures.
`reception_presentation.gd: fixed_paper` (habilitado na recepção e herdado pelo tutorial 3D, propagado às instâncias de
`paper_dialogue.gd`: balão no mundo, fixo ao NPC, sem billboard; o modo experimental é preservado),
`reception_camera.gd: keyboard_look/edge_hold/effect_rotation`, `visitor_orientation.gd: allow_mode_key`
(desligado no jogo: o **P** volta a abrir o cheat).

**Terror (`horror_director.gd`), crescendo por dia (`DAY_LOOK`):**
- Na primeira abertura do turno, a sala começa no escuro: as lâmpadas acendem falhando (`lights_on`). Neblina, luz, janelas (anoitecendo) e
  saturação pioram a cada dia e o dia 3 fica avermelhado.
- Visores de andar nas 3 cabines (T, 1–6, S). Quem embarca sobe andar por andar; ao chegar no **S** há impacto,
  tremor, pulso vermelho e "SUBSOLO" no monitor. O visor da cabine 2 (a da Marta) fica sempre no **S** e pisca
  antes de ela aparecer (`marta_incoming`), com batimento cardíaco enquanto ela está na sala.
- **Vítimas do subsolo** (`victims`, static, máx. 4): voltam paradas dentro da cabine quando ela abre para o próximo
  visitante e ficam sentadas nas cadeiras, visíveis só quando a luz falha.
- Eventos aleatórios com visitante no balcão: luz piscando, batidas no poço, porta de entrada abrindo sozinha,
  cabine 3 abrindo vazia com luz vermelha, a **Marta parada no canto** (some quando você olha para ela),
  "ELA ESTÁ VENDO" no monitor e flash subliminar da Marta ensanguentada no rosto do visitante (dia 3).
- Câmera de segurança no teto que segue o jogador (LED piscando). Regra das câmeras → "SORRIA." no monitor.
- **Fim do dia 3:** depois da fala, apagão, a cabine dela desce e o rosto ensanguentado aparece por um instante.
- Personagens: ciclo de passos com os quadros existentes (`npc_male_1` 1–3, `marta` 1–3) e balanço ao andar.
  Visitantes em tamanho humano (`pixel_size` 0,0084), iluminados pela sala (`shaded`), sem sombra projetada.

### Mecânicas do fluxo de três dias

| Mecânica | Como funciona | Onde |
|---|---|---|
| **Telefone** | O telefone da mesa toca (som procedural, fone tremendo, LED). Clique atende; a ligação aparece no canto superior esquerdo (Espaço passa a fala). Não atender em 22 s = chamada perdida (advertência se era do Godofredo). | `desk_devices.gd`, `story_director.gd`, `screen_hud.gd: show_call` |
| **Regra do 6º andar** | Do dia 1 em diante: só sobe ao 6º quem foi **anunciado pelo nome** por telefone; os outros que pedem o 6º: negar. A regra e os nomes ficam numa **folha de papel na mesa** (`sixth_floor_note.gd`), não na prancheta da Marta. A história transforma visitas futuras em convidados (nome único no dia) e às vezes num "penetra" não anunciado. | `src/gameplay/scripts/phone_rule.gd` (GUARDA/CONVIDADO, sem texto de prancheta), `ReceptionSession.add_extra_rule/override_upcoming`, `RuleValidator` (`visita` opcional, regras `final`), `desk_modal.gd` (não lista regras sem texto) |
| **Câmera do elevador + ALARME** | Quem embarca é visto ao vivo no monitor da mesa (câmera dentro da cabine 1). Alguns passeios **descem sozinhos** ao subsolo (luz vermelha, figura atrás do passageiro): nos dias 1 e 2 o ALARME salva; se não apertar, ele some. Alarme sem motivo = advertência. **Dia 3:** a Marta proíbe o alarme na abertura; apertar ainda para a cabine, mas ela responde pelo alto-falante e o jogador leva advertência **a cada aperto** (3 sabotagens no dia: não dá para salvar todos sem ser demitido). O Seu Tião (tag `send_to_basement`) desce para limpar e não vira vítima. | `elevator_watch.gd`, `story_director.gd: begin_ride/_on_alarm_clicked` |
| **Advertências** | 3 = demitido: a Marta "consegue seu emprego de volta" e o mesmo dia recomeça. | `story_director.gd: _warn`, `reception_3d.gd: _run_fired` |
| **Recomeço depois de falhar** | Atingir o limite de encaminhamentos incorretos ou de advertências leva à repreensão e ao recarregamento do mesmo dia **direto no atendimento**: sem luzes falhando, sem Godofredo nem Marta na abertura ("Dia N · de novo"). A regra do 6º andar volta à folha sobre a mesa; ligações de lore e a visita do Godofredo do dia 2 já ouvidas não se repetem (ligações de convidado sim, porque dão os nomes). | `reception_3d.gd: _retry_day/_skip_intro`, `story_director.gd: heard/on_retry`, `horror_director.gd: lights_now` |
| **Relatório do turno** | Antes de trocar de dia: atendidos, salvos, mandados ao subsolo, desaparecidos, advertências e um comentário da Marta. | `story_director.gd: report_text`, `screen_hud.gd: show_report` |

O contador de encaminhamentos incorretos cobre destinos confirmados, inclusive o Subsolo. Uma recusa indevida segue o fluxo de falha próprio de `_run_failure`. As advertências usam um contador separado.

## Configuração do projeto

| Item | Valor | Observação |
|---|---|---|
| Resolução base | 640 × 360 | Base lógica da HUD. A recepção 3D ajusta o SubViewport à janela. |
| Janela | Overrides de 1920 × 1080, modo 3 (tela cheia) | O tamanho efetivo depende da janela e da tela |
| Stretch | `canvas_items` | Texto é desenhado na resolução da janela (fica liso) |
| Filtro de textura | Nearest (`default_texture_filter=0`) | Pixel art nítido |
| Snap 2D | `snap_2d_transforms_to_pixel=true` | |
| Autoloads | `Dialogue`, `SceneTransition`, `MusicMenu`, `Audio`, `CheatMenu` | `MusicMenu` é registrado pelo **caminho** (`res://sounds/music/menu/music_menu.tscn`): pelo uid dava "Unrecognized UID" |
| Áudio | `default_bus_layout.tres` | Buses `Master`, `Music`, `SFX` (os sliders das opções usam esses nomes) |
| Input | `hack_level1`, `hack_level2` | Declarados, **não usados** em nenhum script. O atalho de pular dia usa **F9** direto no código (`SKIP_DAY_KEY` no 3D e `TECLA_PULAR_DIA` no 2D) |

Fontes em uso (`assets/fonts/`, desde a reorganização do PR #52): `pixeloid_sans.ttf`,
`pixeloid_sans_bold.ttf` e `pixeloid_mono.ttf`. As cenas da HUD e o `dialogue.tscn` já apontam para esse caminho.
Jersey10, Chewy, DynaPuff e os recursos `dynapuff_*.tres` não existem mais (a antiga pasta `fonts/resources/` está ausente deste checkout).

## Mapa de diretórios

```
autoload/
  dialogue/            Caixa de fala global (balão de fala, com páginas)
  scene_transition/    Fade + título entre cenas
  cheat_menu/          cheat_menu.gd (autoload CheatMenu: atalho P)
  audio/               audio.gd (autoload Audio: música do gameplay + efeitos sonoros, players de música e SFX)
assets/fonts/          pixeloid_sans.ttf, pixeloid_sans_bold.ttf, pixeloid_mono.ttf
sounds/
  music/               music_menu.wav, music_gameplay.mp3, music_reverse.mp3 (a "errada", dia 3)
	menu/              music_menu.tscn/.gd (autoload MusicMenu: toca music_menu.wav no bus Music)
  sfx/                 BotãoPressionado.mp3, chegou_elevador.mp3, digitando.mp3, erro.mp3,
					   sucess.mp3, passando_pagina.mp3, MartaSubsoloKetchup.mp3
default_bus_layout.tres  buses Music e SFX
src/
  gameplay/
	reception/         scenes/reception.tscn + scripts/reception_manager.gd (recepção 2D legada)
	reception_25d/     Recepção 3D do jogo, base experimental e fixtures
	hud/               scenes/ + scripts/: reception_hud, elevator_panel/button, company_book, rules_board,
					   badge_details, shift_summary; assets/ (arte da HUD 4x: main_hud, badge, buttons,
					   company_book, rules, Elevador)
	resources/         company_directory.tres (livro de andares)
	scenes/            elevator.tscn (elevador 2D da parede)
	schedules/         day1.tres, day2.tres, day3.tres (agendas dos dias)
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
- Entrada da fila: `{visitor, dialogue, nome, sprite, cracha, fixo, caso_regra?}`.

### Dados de visitantes e ator 2D

- `VisitorData` (`@tool`): `nome`, `nome_aleatorio` + `lista_nomes` (padrão `male_names.tres`),
  `cena` **ou** `sprites` (sorteia um), `tags`, `dialogos`, grupo Crachá (idade/sexo/ocupação fixos ou
  sorteados, `retrato`). `pick_visit()` sorteia fala (sem repetir), nome, sprite e dados do crachá.
- `Visitor` (Node2D): `setup`, `move_to_slot(pos, callback, is_desk_slot)`, `leave_to`, animação de
  passos (bob). Tem efeito de profundidade (`queue_scale` → `desk_scale`) que a recepção **neutraliza**.
- A Marta usa o mesmo `visitor.gd`.

### Caixa de fala global

```gdscript
Dialogue.display_dialogue(nome, texto, false)
Dialogue.clear_dialogue()          # também encerra qualquer wait_for_advance pendente
await Dialogue.wait_for_advance(s) # s <= 0: espera só o jogador
```
Com `skippable`, mostra "[Espaço] acelerar" (completa a digitação) e depois "[Espaço] continuar".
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
`MusicMenu` (autoload) toca `sounds/music/music_menu.wav` no menu; para ao apertar **Jogar** (`menu.gd`) e volta quando o
menu abre de novo (o menu também para a música do gameplay). `Audio` (`autoload/audio/audio.gd`, registrado pelo
caminho) tem um player de música, um de loop e seis vozes de efeito. A trilha do jogo passa por `MusicaGameplay` antes de `Music`. A tabela registra os pontos de chamada na recepção e no tutorial 2D.

| Som | Quando | Onde |
|---|---|---|
| `music_gameplay` (`MUSICA_GAMEPLAY`) | Recepção, dias 1 e 2 (em loop) | `reception_manager._ready` |
| `music_reverse` (`MUSICA_ERRADA`) | Recepção, a partir do dia 3 (em loop) | `reception_manager._ready` |
| `BotãoPressionado` | Qualquer botão do painel do elevador (inclui X e Confirmar) | `elevator_button._gui_input` |
| `chegou_elevador` | Porta do elevador abre estando fechada: -6 dB (50%); quando a Marta sai, volume normal e pitch 0,7 | `elevator._tocar_chegada` (`release(..., som_da_marta)`) |
| `digitando` | Narração da intro (tutorial), enquanto o texto aparece | `tutorial._show_narration` |
| `passando_pagina` | Setas do livro de andares | `company_book.next_page/previous_page` |
| `sucess` / `erro` | Acerto / erro do andar | `_process_success` / `fail` |
| `MartaSubsoloKetchup` | Fim do dia 2, no escuro (`som_no_escuro` do `day2.tres`) | `_apagar_luzes` |

Os MP3 foram importados sem loop: `audio.gd` liga `loop` em código nas músicas e no `digitando`.
`play_music` não reinicia a mesma música (ao falhar e recarregar a cena ela continua).

**Volumes (tudo no `audio.gd`):**
- `DEFAULT_BUS_PERCENT`: volume inicial dos buses em %, aplicado só ao abrir o jogo (Master 100, **Music 50**,
  SFX 100). É o que os sliders das opções mostram; depois quem manda são os sliders (o volume não é salvo).
- `MENU_MUSIC_VOLUME_DB` (-6): o `audio.gd` sobrescreve o `volume_db` do `MusicMenu` (o -33 do `music_menu.tscn`
  não vale mais). `MUSIC_VOLUME_DB` (0), `SFX_VOLUME_DB`, `LOOP_VOLUME_DB`: **em dB, não em %**.
- A música do gameplay veio ~17 dB mais baixa que a do menu (média -30,7 dBFS): passa pelo bus `MusicaGameplay`
  (criado em código, manda para `Music`) com `AudioEffectHardLimiter` (+15 dB, teto -1 dB).
- Medido com Música em 50%: menu ~-25,5 dBFS e gameplay ~-25,1 dBFS de média (antes o menu saía a -46,7).

### Menu de testes

`autoload/cheat_menu/cheat_menu.gd` (registrado pelo caminho; interface montada em código, sem `.tscn`).
No fluxo jogável, a tecla **P** abre ou fecha o menu de testes e pausa o jogo quando aberto. **Esc** fecha o cheat e restaura a pausa anterior se ela já estava aberta. Botões: Primeira/Segunda/Terceira fase (Dia 1/2/3) e Menu inicial.
Ir para um dia = `reception_presentation.gd: dia_em_andamento = dayN.tres` + `SceneTransition.transition_to(reception_3d, "Dia N")`,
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
- `src/gameplay/hud/scenes/company_book.tscn`, `rules_board.tscn`, `badge_details.tscn`: componentes da HUD
  (também reaproveitados pelas consultas do balcão 2.5D).
- `src/npcs/scenes/visitor.tscn`: nó base do visitante (script `visitor.gd`).
- `src/npcs/scenes/marta.tscn`: Marta = `visitor.gd` + Sprite2D 256 px.
- `src/npcs/scenes/characters/*`: cenas visuais dos NPCs (jose, CommonNPCs, PassaroTeste).
- `src/ui/menus/scenes/menu.tscn`: fundo animado com os 3 quadros `tela inicial do game N frame.jpg`
  (`AnimationPlayer`) e botões `TextureButton` (`Play`, `Options`, `Quit`, arte em `assets/buttons/`).
  `menu.gd` chama `MusicMenu.play_if_stopped()`.
- `options.tscn` (tela cheia, volumes Master/Music/SFX), `credits.tscn` (texto centralizado dentro da tela
  azul do computador do fundo: x 100–553, y 73–250).
- `end_screen.tscn` + `scripts/end_screen.gd`: tela de fim de jogo. Epílogo em tela escura (const `EPILOGO`,
  Espaço acelera/continua, como a narração do tutorial), "Fim.", créditos subindo (const `CREDITOS`,
  `[estilo, texto]` com estilos titulo/sub/secao/nome/espaco) e "Voltar ao menu". Esc pula para o fim dos
  créditos; Esc de novo volta ao menu. Abaixa a música do jogo e toca a do menu nos créditos. Zera o estado estático de dia do 2D e do 3D.
- `src/ui/menus/scenes/pause.tscn` + `src/ui/menus/scripts/pause.gd`: Esc pausa (`get_tree().paused`); Esc com a prancheta de regras aberta só
  fecha a prancheta (`rules_board.gd` usa `_shortcut_input`). "Menu principal" chama `Dialogue.clear_dialogue()`.
  `src/ui/menus/scenes/options_pause.tscn` + `src/ui/menus/scripts/options_pause.gd`: opções dentro do pause.
