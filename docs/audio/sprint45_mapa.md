# Sprint 45 — Mapa dos efeitos sonoros (Fase 0)

Auditoria de 18/12/2026 na branch `feat/audio-sfx-p0` (de `origin/develop`, 3ef1fa9). Fonte dos arquivos e
licenças: `sounds/sfx/LICENSES.csv` (54 arquivos, 46 IDs, todos CC0 1.0). Durações medidas com `ffprobe`;
níveis (RMS médio / pico, dBFS) com `ffmpeg -af volumedetect`; trechos com `silencedetect` e RMS por janela.

## Arquitetura usada

- **Um sistema só**: o autoload `Audio` (`autoload/audio/audio.gd`) ganhou a API de efeitos por id. O
  catálogo (arquivo, recortes, volume, loop) é `autoload/audio/sfx_catalog.gd`. Música, `play_track`,
  fades, `MUSIC_VOLUME_DB`, `play_sfx`, `start_loop` e os players antigos não mudaram.
- **Barramento**: todos os efeitos novos vão para o bus `SFX` já existente. O slider "Efeitos" e o
  "Geral" das opções (`Audio.set_bus_percent`, `options.gd`, `options_pause.gd`, preferências do menu
  urbano) controlam tudo. Não foi criado bus novo e `default_bus_layout.tres` não foi editado.
- **Players**:
  - `play_id(id)`: 8 vozes `AudioStreamPlayer` **pausáveis** (param no menu de pausa).
  - `play_id(id, 0, 1, true)`: 3 vozes de interface (tocam com o jogo pausado: menu, pausa).
  - `play_id_at(id, nó)`: `AudioStreamPlayer3D` filho do nó (posição real da fonte; pausa e some com a
    cena; liberado no fim). `unit_size` 6 m, alcance 40 m; os viewports 3D da recepção e do Dia 5 já
    têm `audio_listener_enable_3d`.
  - `start_sfx_loop(chave, id, dono)` / `stop_sfx_loop(chave)`: loop nomeado filho do dono, retomado de
    onde parou (passos), parado com fade curto; some com o dono (troca de cena, menu, reinício).
- **Recortes**: feitos no player (`play(início)` + corte com fade de 0,06 s no fim do trecho). Nenhum
  arquivo original foi editado. O único arquivo tratado é a sirene (ganho), ver
  `sprint45_tratamentos.md`.
- **Loop**: só nos OGG marcados no catálogo (`loop = true` no recurso carregado). Nenhum WAV em loop.

## Pacotes rejeitados

Nenhum título de `LICENSES.csv` é um dos pacotes rejeitados ("Retro-Styled Footsteps", "Footsteps on
Tiled Bathroom", "Steps on Concrete", "Rubbery Shoes", "Footsteps w Clothes Loop"). Parecidos no nome
(só para conferência): E01 "concrete footsteps" (seth-m), D02 "walking indoors on concrete floor 1",
D01 "Footsteps Running On Concrete Floor Fast Pace", D15 "Three People Walking on Concrete – Group
Footsteps". Nada foi removido.

## Sons existentes encontrados (conflitos e comparação)

| Existente | Onde | Decisão |
|---|---|---|
| `BotãoPressionado.mp3` em todas as teclas do painel 3D | `desk_service._press_key` | Substituído **só no painel 3D** por A01/A02/A03 (tecla, confirmar, X): o pedido distingue os três; o MP3 único não. Continua no HUD 2D legado e no alarme. |
| `BotãoPressionado` grave (pitch 0,6) ao atender | `story_director._answer` | Substituído por A06 (gravação real de fone); o tom grave de botão era um substituto. |
| Toque do telefone sintetizado | `ambience.gd` (`ringing`) | Mantido (não há arquivo de toque no lote; `telephone_ring.wav` já é usado no Dia 5). |
| `chegou_elevador.mp3` (campainha de chegada) | `elevator.gd`, `elevator_watch`, `marta_actor`, Dia 5 | Mantido: é a campainha; B06 é o tranco mecânico de parada, complementar. |
| Ambiência sintetizada: zumbido 60 Hz, estalos, batimento, batidas no poço, estática | `reception_25d/scripts/ambience.gd` | Mesmos gatilhos e níveis do diretor de terror; as camadas gravadas C01/C03/C05/C06 substituem as sintetizadas equivalentes (as gravações são reais; as sintetizadas eram senoides e ruído). Mantidos sintetizados: drone, alarme, toque, impacto (`thump`) e estalo contínuo (sem equivalente gravado). |
| `ambience_basement.wav` em loop | `day5.tscn` `Subsolo/Ambience` | Mantido. D13 entra por cima, com pausas naturais (não em loop). |
| `digitando.mp3` em loop na narração | tutorial, `screen_hud` | Mantido. G01 só nos balões de fala (`dialogue.gd`), não na narração: sem duplicar. |
| `passando_pagina.mp3` | `company_book.gd` (HUD 2D legado) | Mantido; o livro 3D da recepção não tinha som e recebe A05. |
| Slots vazios `footsteps_sound`, `capture_sound` (perseguição) e `strike_sound` (golpe) | `day5_chaser.gd`, `day5_room.gd` | `strike_sound` não é usado: o golpe tem whoosh/impacto/queda sincronizados por código. Captura: D04 + D11 pelo final (uma vez). Passos de Boris: pendente (ver D01). |

## Mapa por ID

Legenda de player: **N** = não posicional (`play_id`), **N-UI** = interface (toca na pausa), **3D** =
`AudioStreamPlayer3D` no nó, **L** = loop nomeado. Bus sempre `SFX`. dB = volume do catálogo (somado ao
player; 0 = arquivo). Pitch 1,0 salvo indicação.

### 45.1 Recepção e telefone

| ID | Arquivo (dur.) | Cena / script | Inicia | Interrompe | Player | dB | Recorte / loop | Status |
|---|---|---|---|---|---|---|---|---|
| A01 | a01_key_press.wav (0,36 s) | recepção 3D, `desk_service.gd` | `_press_key` de tecla 1–6 e S | fim do arquivo | N | −4 | inteiro | IMPLEMENTÁVEL |
| A02 | a02_confirm.wav (0,50 s) | `desk_service.gd` | `_press_key(confirm)` | fim | N | −4 | inteiro | IMPLEMENTÁVEL |
| A03 | a03_reject.wav (9,34 s, 4 cliques) | `desk_service.gd` | `_press_key` da tecla X (recusa) | fim do trecho | N | −2 | 0,25 s + 0,35 s (1º clique) | IMPLEMENTÁVEL |
| A04 | a04_paper.wav (40,4 s) / a04_clipboard.wav (8,6 s) | `desk_modal.gd` | `open("clipboard")` (pegar: papel) / `close()` animado (devolver: prancheta) | fim do trecho; `close(true)` (cancelamento) não soa | N | −2 / −12 | papel 3,15 s + 1,1 s; prancheta 5,15 s + 0,95 s | IMPLEMENTÁVEL |
| A05 | a05_rulebook.wav (8,6 s, 4 eventos) | `desk_modal.gd` | `open("book")` (inclui `flash_rules`) / `close()` animado | fim do trecho | N | −9 | abrir 0 + 1,75 s; fechar 2,5 s + 1,95 s | IMPLEMENTÁVEL |
| A06 | a06_phone_pickup.wav (0,53 s) | `desk_devices.set_off_hook(true)` (recepção e Dia 5) | fone sai do gancho: atender ligação, queixa da Marta por telefone (dia ≥ 3), ligação do Dia 5 | fim | N | −2 | inteiro | IMPLEMENTÁVEL |
| A07 | a07_phone_disconnect.wav (1,37 s) | `desk_devices.set_off_hook(false)` | fone volta ao gancho: fim ou interrupção da ligação; "ninguém atende" no Dia 5 | fim | N | −4 | inteiro | IMPLEMENTÁVEL |
| A08 | a08_stamp.wav (0,58 s) | `screen_hud.show_report` | relatório do turno aparece | fim | N | −9 | inteiro | IMPLEMENTÁVEL |
| D06 vidro | d06_glass_door.wav (4,6 s, manuseio em 4 eventos) | `automatic_door.gd` (recepção, saída do epílogo) | início da animação das folhas (`_animate_to`) | fim da animação + 0,25 s (callback do tween das folhas) | 3D na porta | −16 | abrir 0 + 0,75 s; fechar 3,2 s + 0,7 s | IMPLEMENTÁVEL |
| D06 sino | d06_entrance_bell.wav (5,4 s) | — | — | — | — | — | — | **PENDENTE**: as portas são automáticas de vidro; não há sino de entrada em nenhuma cena. |

### 45.2 Elevadores

| ID | Arquivo (dur.) | Cena / script | Inicia | Interrompe | Player | dB | Recorte / loop | Status |
|---|---|---|---|---|---|---|---|---|
| B01 | b01_elevator_open.wav (4,2 s, contínuo) | `elevator_door.gd` (recepção, epílogo); `day5_door.gd` (E3 no térreo e Subsolo) | início do tween de abertura (`_animate_to` OPENING) / porta do Dia 5 muda de alvo para aberto | fim da animação + 0,3 s | 3D na porta | +2 | corte pela animação | IMPLEMENTÁVEL |
| B02 | b02_elevator_close.wav (23,9 s, 3 eventos) | idem | início do fechamento | fim da animação + 0,35 s | 3D | −8 | 2º evento: 9,9 s (+4,4 s) | IMPLEMENTÁVEL |
| B03 | b03_elevator_motor.ogg (31,3 s, −46 dB RMS estável) | `elevator_door.gd` | `moving` = true **e** o indicador mudando de andar | 0,7 s sem mudança de andar (cabine parada no destino), `end_travel`, `cancel_operation`, troca de cena | L 3D na cabine | +4 | loop (OGG) | IMPLEMENTÁVEL |
| B04 | b04_basement_descent.ogg (109 s, gravação de viagem inteira) | `day5_reception.gd` (`DESCENDING`), `day5.gd` (`TRAVELING`) | a jogadora embarca no E3 e a tela escurece | fade no fim da viagem (chegada ao Subsolo) | N | −8 | 54 s + duração da descida (trecho de motor estável) | IMPLEMENTÁVEL |
| B05 | b05_floor_beep.wav (0,10 s) | `elevator_door.gd` (setter de `floor`) | indicador muda de andar com a cabine em viagem | fim | 3D | −16 | inteiro | IMPLEMENTÁVEL |
| B06 | b06_elevator_stop.wav (3,9 s) | `elevator_door.end_travel` | fim normal da viagem (`end_travel`) | fim | 3D | −12 | inteiro | IMPLEMENTÁVEL |

### 45.3 Terror e ambiência

| ID | Arquivo (dur.) | Cena / script | Inicia | Interrompe | Player | dB | Recorte / loop | Status |
|---|---|---|---|---|---|---|---|---|
| C01 zumbido | c01_fluorescent_hum.ogg (9,0 s, "seamless loop") | `ambience.gd` (recepção) | `hum_level` do diretor (luzes acesas) | `hum_level` 0 (apagão, falha), `stop()`, troca de cena | L (filho da ambiência) | −14 × nível | loop | IMPLEMENTÁVEL |
| C01 falha | c01_flicker.wav (20,1 s) | `ambience.crackle()` | piscadas (`lights_on`, `flicker`, susto) | fim do trecho; no máximo 1 a cada 0,15 s | N | −10 + força | 5 trechos curtos sorteados | IMPLEMENTÁVEL |
| C02 | c02_blackout.wav (0,54 s) | `reception_effects.apagar_luzes`, `reception_3d._run_failure`, `_finale` | luz vai a zero | fim | N | −6 | inteiro | IMPLEMENTÁVEL |
| C03 | c03_knock_01/02/03.wav (1,9 / 3,8 / 2,9 s) | `ambience.knock()` | evento "knock" do diretor (dia ≥ 2) e retorno do Lucas no Dia 1 | fim | N | −8 | 3 variações sem repetir | IMPLEMENTÁVEL |
| C04 | c04_distant_metal.wav (38,8 s) | `horror_director.basement_reached`; Subsolo do Dia 5 | cabine chega ao Subsolo (dia ≥ 2); presença no Subsolo | fim do trecho; saída da cena | N | −12 | 4 trechos de 3–3,5 s; no Subsolo com pausas de 25–45 s | IMPLEMENTÁVEL |
| C05 | c05_heartbeat.ogg (30 s, 60 bpm) | `ambience.gd` | `heartbeat_level` (Marta chegando, susto, falha, final) | nível 0, `stop()` | N (um batimento por ciclo) | −4 × nível | 1 batida "tum-tum" (0–0,62 s) disparada no ritmo de `heartbeat_bpm` (sem mudar o pitch) | IMPLEMENTÁVEL |
| C06 | c06_crt_static.ogg (5,6 s, "looping") | `ambience.static_burst()` | câmera do elevador perde sinal | fim de `seconds` (fade) | L | −18 | loop | IMPLEMENTÁVEL |
| C07 | c07_marta_laugh.wav (3,1 s) | `reception_3d` (fim do Dia 2) | **só** D2-13: Lucas mandado ao Subsolo, última fala "Bom! Vou me limpar..." termina de aparecer | fim | N | −2 | inteiro | IMPLEMENTÁVEL |

### 45.4 Dia 5, Subsolo e perseguição

| ID | Arquivo (dur.) | Cena / script | Inicia | Interrompe | Player | dB | Recorte / loop | Status |
|---|---|---|---|---|---|---|---|---|
| D01 | d01_running_concrete.ogg (33,5 s) | `day5_player.gd` | jogadora correndo de fato (stamina gasta, deslocamento > 0,5 m/s, no chão) | parou, soltou o Shift, stamina acabou, travada, pausa, cena | L (filho da jogadora) | −8 | loop, retomado de onde parou | IMPLEMENTÁVEL |
| D02 | d02_walking_concrete.ogg (3,0 s) | `day5_player.gd` | andando de fato (não correndo) | parada / correndo / travada | L | 0 | loop | IMPLEMENTÁVEL |
| D03 | d03_breathing.wav (15 s) | `day5_player.gd` | stamina se esgota (`exhausted` vira true) | fim do trecho | N | −4 | 6 s + 5,5 s | IMPLEMENTÁVEL (conferir se o trecho tem passos) |
| D04 | d04_male_grunt.wav (1,15 s) | `day5_finale._on_captured` | Boris alcança a jogadora | fim | 3D em Boris | 0 | inteiro | IMPLEMENTÁVEL |
| D05 | d05_service_door.wav (12 s) | `day5_door.gd` (`PortaDeServico`) | porta muda de alvo (Tião se aproxima / passa) | fim do movimento + 0,35 s | 3D | −10 | abrir 0 + 3,4 s; fechar 6,84 s + 4,5 s | IMPLEMENTÁVEL |
| D07 | d07_shovel_hit.wav (4,1 s) | `day5_room._finish_strike` | fim do golpe (impacto) | fim do trecho | 3D na Marta | −2 | 0 + 1,75 s | IMPLEMENTÁVEL |
| D08 | d08_shovel_whoosh.wav (0,44 s) | `day5_room` (STRIKING) | 55% do `strike_time` (a pá acelera) | fim | N | −6 | inteiro | IMPLEMENTÁVEL |
| D09 | d09_body_fall.wav (2,1 s) | `day5_room._finish_strike` | 0,25 s depois do impacto (Marta no chão) | fim | 3D no corpo | −4 | inteiro | IMPLEMENTÁVEL |
| D10 | d10_hammer.wav (19,6 s) | — | — | — | — | — | — | **PENDENTE**: não há martelo nem marteladas em cena, fala ou evento. |
| D11 | d11_game_over.wav (2,1 s, pico −24 dBFS) | `day5_finale._on_captured` | escurecimento termina e a tela de Game Over entra | fim | N | +14 | inteiro | IMPLEMENTÁVEL (uma vez por captura: `_begin` só aceita o primeiro desfecho) |
| D12 corrente | d12_chain.wav (2,4 s) | `day5_room._free_godofredo` | amarras de Godofredo soltas | fim | 3D em Godofredo | +2 | inteiro | IMPLEMENTÁVEL |
| D12 cadeira | d12_chair_creak.wav (45,8 s) | `day5_reception.start_standing` | protagonista levanta e empurra a cadeira | fim do trecho | N | −4 | 1º rangido 0 + 1,15 s | IMPLEMENTÁVEL |
| D13 | d13_water_drip.ogg (13,5 s) | `day5.gd` (Subsolo) | chegada ao Subsolo | troca de cena (filho do Subsolo) | N, com pausas | −8 | arquivo inteiro, depois 6–14 s de silêncio | IMPLEMENTÁVEL |
| D14 sirene | d14_police_siren.ogg (19,3 s, pico −45 dBFS) | `day5_finale._stage_police` | final bom: policiais surgem | fim; troca de cena | N | −14 (no tratado) | cópia com ganho (`tratados/`) | IMPLEMENTÁVEL |
| D14 porta de carro | d14_car_door.wav (0,47 s) | — | — | — | — | — | — | **PENDENTE**: os policiais saem do elevador; não há carro em cena. |
| D15 | d15_police_steps.wav (10,2 s, grupo) | `day5_finale._stage_police` | policiais começam a andar até Boris | chegam (fim do trecho ou `_walking` vazio) | 3D no 1º policial | −6 | 0 + 7,6 s | IMPLEMENTÁVEL |

Passos de Boris na perseguição (slot `footsteps_sound`): **pendente**. Não há arquivo próprio no lote; D01
é a corrida da protagonista e repeti-lo em Boris dobraria o mesmo timbre.

### 45.5 Prólogo

| ID | Arquivo (dur.) | Cena / script | Inicia | Interrompe | Player | dB | Recorte / loop | Status |
|---|---|---|---|---|---|---|---|---|
| E01 | e01_sidewalk_steps.ogg (8,6 s) | `prologue.gd` + ganchos `steps_sidewalk`/`steps_stairs` | câmera se deslocando (> 0,2 m/s) antes do pé da escada (`t_c`) | parada, pulo de cena, fim | L | −10 | loop | IMPLEMENTÁVEL |
| E02 | e02_lobby_steps.ogg (242 s) | `prologue.gd` + gancho `steps_lobby` | deslocamento no saguão (depois de `t_c`) | parada (ao lado da cadeira), sentar, pular, fim | L | −6 | loop, retomado de onde parou | IMPLEMENTÁVEL |
| E03 | e03_phone_vibration.wav (1,2 s) | — | — | — | — | — | — | **PENDENTE**: `phone_out` é a protagonista pegando o celular para pesquisar; não há notificação nem vibração no roteiro. |
| E04 | e04_chair_sit.wav (3,25 s) | `prologue_audio.fire("sit_down")` | ação de sentar | fim do trecho | N | −4 | 0,4 s + 2,4 s | IMPLEMENTÁVEL |
| D06 vidro (prólogo) | d06_glass_door.wav | `prologue_audio.fire("door_open"/"door_close")` | porta de vidro do prédio | fim do trecho | N | −16 | mesmos recortes | IMPLEMENTÁVEL |

### 45.6 Menu e diálogos

| ID | Arquivo (dur.) | Cena / script | Inicia | Interrompe | Player | dB | Recorte / loop | Status |
|---|---|---|---|---|---|---|---|---|
| F01 | f01_hover.wav (0,13 s) | `audio.gd` (todo `BaseButton`) | mouse entra num botão habilitado; foco por teclado/controle | fim | N-UI | −16 | inteiro | IMPLEMENTÁVEL |
| F02 | f02_select.wav (0,37 s) | idem | `pressed` de botão (exceto voltar/cancelar) | fim | N-UI | −10 | inteiro | IMPLEMENTÁVEL |
| F03 | f03_cancel.ogg (0,14 s) | idem + `ui_cancel` dos menus | botões Voltar/Não/Cancelar; Esc/B nos painéis | fim | N-UI | −18 | inteiro, sem loop | IMPLEMENTÁVEL |
| F04 | f04_pause_open.wav (2,0 s) / f04_pause_close.wav (0,2 s) | `pause.gd` | `pause_game` / `resume_game` | fim | N-UI | −14 / −18 | abrir 0 + 1,6 s | IMPLEMENTÁVEL |
| F05 | f05_day_transition.wav (2,7 s) | `scene_transition.gd` | título de dia ("Dia N") aparece na transição | fim | N-UI | −14 | inteiro | IMPLEMENTÁVEL |
| G01 | g01_dialogue_blip.wav (0,21 s) | `autoload/dialogue/dialogue.gd` | cada 3ª letra revelada pelo tween de digitação (no máx. 1 a cada 70 ms) | fim da digitação, aceleração (Espaço), `clear_dialogue` | N (no balão, pausável) | −18 | pitch por falante (Marta 1,20 · Boris 0,75 · Tião 0,90 · Rodolfo 1,05 · Geraldo 0,95 · Protagonista 1,35; demais 1,0; ±3% aleatório). **Sugestão não homologada.** | IMPLEMENTÁVEL |

## Resumo

- 46 IDs: **43 implementáveis** com gatilho real; **2 IDs pendentes** por inteiro (D10 martelo, E03
  vibração do celular) e **2 arquivos pendentes** dentro de IDs implementados (D06 sino, D14 porta de
  carro). Passos de Boris: slot pendente.
- `sounds/sfx` (54 arquivos novos + 7 antigos): 51 MB em disco. Os WAV importam com compressão QOA
  (`compress/mode=2`), ~1/5 do PCM; os OGG entram como estão. Estimativa no pacote exportado:
  ~15 MB a mais (ver relatório).
