# Sprint 45 — Relatório por lote

Branch `feat/audio-sfx-p0`. Comandos de teste: um Godot por vez, `--headless --fixed-fps 60`, com
`ELEVATOR_QA_DIR`, `ELEVATOR_REPLAY_QA_DIR` e `XDG_*` num diretório temporário (nada em `user://` real).
Antes de tudo: `godot --headless --path . --import`. O import acrescentou `uid=` em
`default_bus_layout.tres`; foi desfeito à mão (sha256 conferido igual ao original) e o arquivo segue sem
alteração.

## Linha de base (antes de editar)

Bateria pedida: music_director 76/0, prologue 383/0, prologue_rhythm 14/0, reception_day4_confirm 40/0,
reception_click_advance 90/0, gamepad_support 54/0, gamepad_cursor 21/0, touch_support 63/0,
menu_settings 540/0, menu_preferences 27/0, credits_roll 164/0, day5_escape 73/0, day5_chase 241/0,
day5_cheat_geraldo 9/0, day5_cheat_lucas 8/0, i18n 36/0, controls_reference 603/0 (pt_BR).
Não existem `reception_day1_confirm` nem `reception_day3_confirm` no checkout: só o do Dia 4.

Testes dos sistemas tocados: reception_alarm 85/0, reception_desk 258/0, reception_day1_phone 34/0,
reception_day2 63/0, reception_day1 44/0, reception_marta 67/1 (falha conhecida),
reception_shared_doors 31/0, reception_dispatch 592/0, **reception_arrival 365/2 (já falhava antes de
qualquer edição; não está na lista de falhas conhecidas)**, day5_shovel 16/0, day5_service_door 26/0,
day5_room 72/0, day5_endings 213/0, day5_epilogue 71/0, day5_reception_descent 24/0, day5_finale 78/0,
day5_ambience 32/0, day5_route 51/0, day5_reception_opening 33/0, day5_retry_button 14/0,
prologue_room 34/0.

## Checkpoint 45.1 — Recepção e telefone

- **Implementado**: A01 teclas 1–6/S, A02 CONFIRMAR, A03 X (`desk_service._press_key`); A04 pegar/devolver
  prancheta e A05 abrir/fechar livro (`desk_modal.open/close`, só o retorno animado soa); A06/A07 ao tirar
  e pôr o fone no gancho (`desk_devices.set_off_hook`, cobre atender, fim/interrupção da ligação, queixa
  da Marta por telefone e o Dia 5); A08 no relatório do turno (`screen_hud.show_report`); D06 portas de
  vidro 3D (`automatic_door._animate_to`, cortado no fim da animação).
- **Substituído**: `BotãoPressionado` nas teclas do painel 3D (por A01/A02/A03) e o botão grave ao
  atender (por A06).
- **Pendente**: D06 sino (não existe sino).
- **Arquivos**: `autoload/audio/audio.gd`, `autoload/audio/sfx_catalog.gd` (novo),
  `reception_25d/scripts/{desk_service,desk_modal,desk_devices,screen_hud,story_director,automatic_door}.gd`,
  `tests/audio/sfx_reception_test.gd` (novo).
- **Testes**: sfx_reception 112/0 (novo). Bateria e testes dos sistemas: todos iguais à linha de base.
- **Ouvir no F5** (recepção, Dia 1 em diante): teclas do painel (andar, S, X, CONFIRMAR); abrir e fechar
  o livro e a prancheta; atender e terminar uma ligação; relatório do fim do dia; portas de vidro quando
  visitantes entram e saem (som vindo da porta, curto). Conferir se os recortes de A05 (abrir/fechar)
  correspondem ao gesto certo e se A04 (papel/prancheta) soa natural.

## Checkpoint 45.2 — Elevadores

- **Implementado**: B01/B02 nas portas da recepção (`elevator_door._animate_to`, 3D na porta, cortados
  0,3 s depois do fim da animação; o cancelamento da animação também corta) e nas do E3 do Dia 5
  (`day5_door.gd`, mudança de alvo, cortadas quando a folha para). B03 motor em loop 3D na cabine,
  ligado em `begin_travel` e enquanto o indicador anda; 0,7 s sem mudar de andar (depois de já ter
  andado) = parada: motor para e soa B06. B05 a cada mudança de andar em viagem (setter de `floor`).
  B06 também em `end_travel` com o motor ligado; `cancel_operation` só para o motor. B04: trecho de
  motor estável (54 s) da gravação de viagem, na descida do Dia 5 (`day5_reception` e `day5.gd`),
  com fade de 0,8 s na chegada ao Subsolo.
- **Mantido**: `chegou_elevador.mp3` (campainha) em todos os pontos de chegada.
- **Arquivos**: `reception_25d/scripts/elevator_door.gd`, `automatic_door.gd` (corte no cancelamento),
  `day5/scripts/{day5_door,day5,day5_reception}.gd`, `tests/audio/sfx_elevators_test.gd` (novo).
- **Testes**: sfx_elevators 24/0 (novo), sfx_reception 112/0; bateria e sistemas iguais à linha de base.
- **Ouvir no F5**: portas dos elevadores abrindo/fechando (visitante embarcando, Marta chegando);
  motor durante as viagens vistas na câmera do elevador e parando quando a cabine chega; bipe por andar;
  tranco de parada. Dia 5: portas do E3 e a descida no escuro. Conferir se o trecho de B02 (2º evento
  do arquivo) é mesmo o fechamento e se o motor (B03) não fica alto demais com várias cabines.

## Checkpoint 45.3 — Terror e ambiência

- **Implementado**: em `ambience.gd` (recepção), com o autoload presente, camadas gravadas substituem
  as sintetizadas equivalentes, com os mesmos gatilhos e níveis do diretor de terror: C01 zumbido em
  loop seguindo `hum_level` (some no apagão), C05 uma batida gravada por ciclo de `heartbeat_bpm`
  (sem alterar o pitch; volume por `heartbeat_level`), C03 uma variação por evento de batida, C06
  estática em loop pelo tempo de `static_burst`, C01 cliques de falha por cima do estalo sintetizado
  (no máximo 1 a cada 0,15 s). C02 quando a luz vai a zero (`apagar_luzes`, falha, final). C04 quando
  uma cabine chega ao Subsolo (`basement_reached`). C07 só no fim da última fala do ketchup (D2-13),
  pelo callback de texto completo da fala (`reception_3d.ends_with_laugh`).
- **Mantido sintetizado**: drone, alarme, toque do telefone, impacto (`thump`) e o estalo contínuo.
- **Arquivos**: `reception_25d/scripts/{ambience,reception_effects,reception_3d,horror_director}.gd`,
  `autoload/audio/audio.gd` (loops liberados com o dono), `tests/audio/sfx_horror_test.gd` (novo).
- **Testes**: sfx_horror 19/0 (novo); sfx_reception 112/0, sfx_elevators 24/0; bateria e sistemas
  iguais à linha de base.
- **Ouvir no F5**: zumbido das lâmpadas (moderado, Dias 1–3), piscadas, batidas no poço (Dia 2+),
  batimento quando a Marta chega e no susto, estática na câmera do elevador, apagão do fim do turno,
  rangido metálico quando alguém chega ao Subsolo, risada da Marta no fim do Dia 2 com Lucas no Subsolo.
  Conferir se o batimento gravado em ritmo alto (110–120 bpm) soa natural e se o zumbido não cansa.

## Checkpoint 45.4 — Dia 5, Subsolo e perseguição

- **Implementado**:
  - **D02/D01 (passos da jogadora)**: loops filhos do player, ligados pela velocidade real no chão
    (`get_real_velocity` > 0,5 m/s). D01 só com `running` (corrida que gasta stamina), D02 andando.
    Parada, travada, no ar, contra a parede ou em pausa: silêncio.
  - **D03**: respiração uma vez quando a stamina esgota.
  - **Captura**: D04, o grunhido 3D de Boris, na captura. D11 uma vez, quando a tela termina de
    escurecer antes do Game Over (`_begin` já aceita só o primeiro desfecho).
  - **Golpe**: D08 (whoosh) a 55% do golpe, D07 (impacto 3D na Marta caída) no fim e D09 (queda)
    0,25 s depois. A `pa_golpe` existente continua junto.
  - **D05**: porta de serviço, abrindo e fechando com a folha.
  - **D12**: a corrente toca ao soltar Godofredo e a cadeira toca ao levantar na recepção do Dia 5.
  - **D13 e C04**: espalhados no Subsolo, com pausas de 6–14 s e 25–45 s.
  - **Final bom**: D14, a sirene (cópia tratada), e D15, os passos 3D dos policiais enquanto andam.
- **Pendente**: os passos de Boris, porque não há arquivo dedicado (ver mapa).
- **Arquivos**:
  - `day5/scripts/{day5_player,day5_room,day5,day5_reception,day5_finale}.gd`
  - `autoload/audio/audio.gd` (`play_id_on`, `start_sfx_scatter`, `clip_length`)
  - `tests/audio/sfx_day5_test.gd` (novo)
- **Testes**:
  - sfx_day5 30/0 (novo).
  - sfx_reception 113/0: a contagem subiu porque a sirene tratada agora é importada e verificada.
  - Bateria e sistemas iguais à linha de base. Isso inclui day5_escape 73, day5_chase 241,
    day5_shovel 16, service_door 26, room 72, endings 213, finale 78 e reception_descent 24.
- **Ouvir no F5**, com Dia 5 em Continuar ou pela seleção de fase:
  - Passos andando e correndo. Parada deve ficar em silêncio.
  - Ofego ao esgotar a stamina.
  - Gotas e metal distante no Subsolo, sem ficar insistente.
  - Corrente, porta de serviço, golpe da pá (whoosh → impacto → queda) e captura por Boris
    (grunhido + Game Over uma vez).
  - Sirene e passos da polícia no final bom.
  - Conferir se o D11 a +14 dB não assusta demais.

## Checkpoint 45.5 — Prólogo

- **Implementado** (`prologue_audio.gd`, sem gancho novo: a lista de ganchos do prologue_test é a mesma):
  E01 nos ganchos `steps_sidewalk`/`steps_stairs` (calçada e escada), E02 em `steps_lobby` (saguão).
  Os passos só tocam com a câmera se deslocando acima de 0,2 m/s (velocidade medida no `_process`
  do prólogo, no tempo da cena); parada, pular a cena e fim = silêncio. Loops filhos da cena (pausam
  e somem com ela). D06 (porta de vidro) em `door_open`/`door_close`; E04 em `sit_down`.
- **Pendente**: E03 (vibração do celular), ver mapa.
- **Arquivos**: `prologue/prologue.gd`, `prologue/prologue_audio.gd`, `tests/audio/sfx_prologue_test.gd` (novo).
- **Testes**: sfx_prologue 14/0 (novo); prologue 383/0 e prologue_rhythm 14/0 inalterados; bateria e
  sistemas iguais à linha de base.
- **Ouvir no F5** (Novo jogo → prólogo): passos na calçada parando quando ela para, porta do prédio
  abrindo/fechando, passos no saguão (piso diferente), cadeira ao sentar. Conferir se a troca de
  piso não deixa um buraco audível e se E02 (gravação longa) não soa repetitivo.

## Checkpoint 45.6 — Menu e diálogos

- **Implementado**:
  - **Botões (todos)**: o Audio liga cada `BaseButton` que entra na árvore (`node_added`).
    - F01 no hover do mouse e no foco vindo da navegação por teclado/controle. O `grab_focus`
      de abrir um menu não soa, e botões desabilitados também não.
    - F02 ao apertar. F03 nos botões Voltar/Não/Cancelar. O clique é ligado ao `button_down`,
      nunca ao `pressed`, que é contrato de cena.
  - **Esc**: F03 quando fecha painéis no menu, na seleção de save e na seleção de fase.
  - **Pause**: F04 ao abrir e ao fechar o pause. O Continuar não soma F02.
  - **Transição**: F05 quando a transição de cena mostra título (Dia N).
  - **G01 no `dialogue.gd`**, que é usado por todos os balões (recepção, papel, Dia 5, prólogo):
    - Um blip a cada 3 letras reveladas, no máximo um a cada 0,07 s de digitação (tempo do
      tween, que pausa junto).
    - Pitch por personagem com ±3%; os valores sugeridos estão no catálogo.
    - Completar ou acelerar o texto não soa, e o tempo da digitação não muda.
    - Os sons de interface usam vozes que tocam com o jogo pausado.
- **Correção durante o lote**: a 1ª versão ligava o clique ao `pressed`. Isso quebrou
  `reception_arrival_test` (2 → 20 falhas: "Cabin button is disabled and disconnected"). Com o
  `button_down`, ele voltou a 365/2, como na linha de base.
- **Arquivos**:
  - `autoload/audio/audio.gd`
  - `autoload/dialogue/dialogue.gd`
  - `autoload/scene_transition/scene_transition.gd`
  - `ui/menus/scripts/{pause,menu_urban_interface,save_selection,stage_selection}.gd`
  - `tests/audio/sfx_ui_test.gd` (novo)
  - `tests/audio/sfx_ui_empty.tscn` (novo, cena vazia do teste de transição)
- **Testes**:
  - sfx_ui 22/0 (novo).
  - menu_settings 540, menu_preferences 27, gamepad 54/21, touch 63, credits 164, i18n 36 e
    controls 603: todos inalterados.
- **Ouvir no F5**:
  - Menu: passar o mouse e navegar com setas/controle; Jogar, Voltar e Não; Esc em Opções.
  - Pause: Esc no jogo, Continuar.
  - Títulos "Dia N".
  - Balões: Marta aguda, Boris grave e Tião; acelerar com Espaço não deve soar.
  - Conferir se o blip a −18 dB está audível sem cansar e se o F01 não fica excessivo ao
    varrer a lista de saves.

## Checkpoint 45.7 — Mixagem, atribuição e testes finais

- **Mixagem**: pico final de cada recorte (pico medido com ffmpeg + dB do catálogo), entre −32,7 (G01)
  e −4,1 dBFS (D09); nenhum chega a 0 dBFS. O Master mantém o HardLimiter. Os mais altos (todos
  ≥ −6 dBFS) são C02 apagão, C05 batimento, D07/D08/D09 golpe e E02 saguão. A música não foi tocada
  (faixas, volumes e fades iguais).
- **Atribuição**: seção "Efeitos sonoros" acrescentada ao fim de `ATTRIBUTION.md` a partir de
  `sounds/sfx/LICENSES.csv` (54 linhas + a cópia tratada da sirene). O diff só tem inserções: as linhas
  de música ficaram intactas. Neste checkout o arquivo não tem seção de fonte.
- **CSV de licenças**: o `--import` tinha importado `LICENSES.csv` como tradução e gerado 14 arquivos
  `LICENSES.*.translation` em `sounds/sfx/`, que iriam para o export. `LICENSES.csv.import` agora usa
  `importer="keep"` e os 14 arquivos gerados foram removidos; um novo `--import` não os recriou.
- **Lint**: nenhum erro novo do gdlint nos arquivos alterados. A exceção é o `audio.gd`, que passou de
  9 para 20 métodos públicos e ganhou o erro `max-public-methods`. Os dois helpers internos ficaram
  privados (`_clip_length`, `_has_sfx`).
- **Bateria final** (mesmos números da linha de base em todos os testes preexistentes):

| Teste | Resultado | Teste | Resultado |
|---|---|---|---|
| music_director | 76/0 | day5_escape | 73/0 |
| prologue | 383/0 | day5_chase | 241/0 |
| prologue_rhythm | 14/0 | cheat_geraldo / cheat_lucas | 9/0, 8/0 |
| day4_confirm | 40/0 | i18n (sem ELEVATOR_LOCALE) | 36/0 |
| click_advance | 90/0 | controls_reference (pt_BR) | 603/0 |
| gamepad / cursor | 54/0, 21/0 | alarm / desk | 85/0, 258/0 |
| touch | 63/0 | day1_phone / day1 / day2 | 34/0, 44/0, 63/0 |
| menu_settings / preferences | 540/0, 27/0 | marta | 67/1 (conhecida) |
| credits_roll | 164/0 | shared_doors / dispatch | 31/0, 592/0 |
| arrival | 365/2 (já na linha de base) | day5 shovel/service_door/room | 16/0, 26/0, 72/0 |
| endings / epilogue | 213/0, 71/0 | descent / finale | 24/0, 78/0 |
| day5_ambience / route | 32/0, 51/0 | opening / retry_button | 33/0, 14/0 |
| prologue_room | 34/0 | | |

- **Novos**: sfx_reception 113/0, sfx_elevators 24/0, sfx_horror 19/0, sfx_day5 30/0, sfx_prologue 14/0,
  sfx_ui 22/0 (total 222 verificações).
- **Não-regressões conhecidas** (rodadas só no fim, uma por vez):

| Teste | Resultado |
|---|---|
| urban_save_integration | 94/3 |
| reception_session | 942/1 |
| validator_schedule | 2138/5 |
| campaign_foundation | 42901/1202 |
| reception_milestones | 417/3 |
| reception_circulation | 59/0 |
| paper_animation | 331/0 |
| campaign_replay | 218/0 (o pedido citava 211/3; não houve medição antes das edições para comparar) |

- **Tamanho**: `sounds/sfx` ocupa 51 MB em disco (43 MB de WAV, 7,2 MB de OGG/MP3). No pacote, estimativa
  de ~16 MB (WAV importado em QOA ≈ 8,6 MB + OGG/MP3 como estão); não medi o `.godot/imported`. Como o
  export é `all_resources`, os arquivos pendentes (D10 3,4 MB, D14 original) também entram. Para Web
  sem threads, os pesados são e02 (242 s, 3 MB), b04 (109 s, 2 MB) e os WAV c04 6,6 MB, b02 4,1 MB,
  d12_chair 3,9 MB, a04_paper 3,5 MB e c01_flicker 3,4 MB. Todos os recortes tocam trechos curtos
  desses arquivos, então convém gerar cópias recortadas em `tratados/` antes de um build Web.
- **`default_bus_layout.tres`**: cada `--import` acrescentou `uid=` na 1ª linha. Desfeito todas as vezes;
  o sha256 confere com o original.
