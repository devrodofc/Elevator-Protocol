# Histórico da recepção

Este registro cobre a versão da jam, os fixtures da migração e o arco da primeira recepção 3D. Contém spoilers. Para desenvolvimento, consulte a [arquitetura atual](ARCHITECTURE.md) e o [roteiro aprovado v4.1](../game-design/Elevator_Protocol_Roteiro_v4_1.md).

## Versão da jam

| | |
|---|---|
| Jam | GameJamPlus 2026/27 — 16 a 18/10/2026, build até 18/10 às 23h59 |
| Tema | *Something's Off* ("alguma coisa está errada") |
| Gênero | Dedução / inspeção / suspense psicológico (refs.: Papers, Please; That's Not My Neighbor) |
| Engine | **Godot 4.7.2**, GDScript; único plugin: GUT (`addons/gut`, só testes) |
| Equipe | Rodrigo (game design), Mari (HUD), Clara (sprites), Gustavo e Daniel (programação) |

**Premissa.** O protagonista está desempregado há seis meses e aceita uma vaga de recepcionista
"boa demais para ser verdade" num prédio comercial de seis andares. Na recepção, cada visitante
diz para onde quer ir; o jogador confere o livro de andares, as regras do dia e o crachá, e escolhe
o andar no painel do elevador (ou nega o acesso).

**Marta** é a supervisora: simpática na superfície, mas é a **vilã**. Ela aparece no começo do dia,
a cada 2 atendimentos para ditar **regras suspeitas** (ex.: "quem pedir o 5º andar, mande para o
subsolo... eles vão entender quando chegarem lá"), quando o jogador erra e no fim do dia.
O subsolo é um "pavimento não atribuído" que oficialmente não existe.

**Andares do prédio** (fonte: tabela do game designer, em `src/gameplay/resources/company_directory.tres`):

| Andar | Setor | O que é |
|---|---|---|
| Subsolo (-1) | Pavimento Não Atribuído | "Acesso desativado para circulação regular. Não apertar sem autorização superior." |
| 1º | Área Comum | Refeitório, descanso, entregas e pedidos |
| 2º | Recursos Humanos & Contabilidade | Admissões, papelada, rescisões, contratos |
| 3º | Tecnologia & Desenvolvimento | Servidores, suporte, programação, infraestrutura |
| 4º | Marketing & Relações Públicas | Comunicação visual, publicidade, imprensa |
| 5º | Arquivo Morto & Pesquisa Avançada | Acesso restrito, dados confidenciais |
| 6º | Presidência / Diretoria Executiva | Gabinete do diretor geral |

## Referência legada da recepção 2D

O manager, a sala e o tutorial 2D continuam disponíveis para testes isolados. O fluxo usado pelo menu está na [arquitetura](ARCHITECTURE.md). As coordenadas e decisões desta seção são do 2D.

### `src/gameplay/reception/scenes/reception.tscn` — a recepção 2D legada

```
Reception (Node2D) ─ reception_manager.gd
├── Wall (ColorRect 640x201, branco)           parede atrás da janela
├── PisoParede (TextureRect, "piso e parede.png" repetido na horizontal, escala 1)   fundo da recepção
├── Chairs (Sprite2D cadeiras.png) em (17, 20)   cadeiras de espera atrás do personagem
├── Elevator (elevator.tscn) em (282, -38), escala 1.4   elevador na parede (atrás dos atores; base atrás da mesa)
├── WindowClip (ColorRect 465x201, clip_children=1)   recorta os atores; termina na borda direita
│                                                     da porta do elevador (x 465) para eles "entrarem"
│   └── Actors (%Actors)
│       ├── VisitorSpawnPoint (-150, 255)   VisitorDeskPoint1 (141, 255)   VisitorExitPoint (440, 255)
│       └── MartaSpawnPoint (-150, 140)     MartaPoint (141, 140)          MartaExitPoint (-150, 140)
├── UI_CanvasLayer
│   ├── ReceptionHUD (reception_hud.tscn)
│   ├── DialogueUI / ManualPanel / ShiftSummary   placeholders vazios (não usados)
│   └── ElevatorPanel (elevator_panel.tscn) em (495, 203), escala 0,25
├── FeedbackAudio (bus SFX)
└── Pause (pause.tscn, CanvasLayer 10, process_mode ALWAYS)
```
Exports relevantes no nó `Reception`: `schedule_config = day1.tres`, `delay_between_visitors = 0.3`,
`visitor_scale = 3.4594595` (arte 256 px em tamanho real), `visitor_move_speed = 220`,
`marta_start_scale = marta_focus_scale = (1, 1)`.

### `src/gameplay/hud/scenes/reception_hud.tscn` — HUD da recepção (posições na base 640x360)

| Nó | Posição / tamanho | Função |
|---|---|---|
| Desk | (0, 201) 678x181 | Mesa |
| Badge | (115, 195) 43x92 | Crachá fechado (script `reception_hud.gd`, feito pela equipe) |
| CompanyBook | (246, 216) 193x142 | Livro de andares, 2 por página, setas `<` e `>` |
| RulesBoard | (78, 314) 116x151 | Prancheta de regras: só 46 px visíveis; clique sobe/desce; Esc fecha |
| BadgeOverlay/BadgeDetails | CanvasLayer 10 | Crachá aberto (nome, idade, sexo, ocupação, foto) |

### `src/gameplay/scenes/elevator.tscn` — elevador na parede (`src/gameplay/scripts/elevator.gd`)

- `AnimatedSprite2D` (`Sprite`) com os quadros `Elevador  (1).png`, `frame 2`, `frame 3` (animações `abrir`/`fechar`).
  O `Sprite` fica na **origem (0, 0)** da cena, alinhado com o `DoorPoint` (102, 182) e com `PORTA_ARTE`:
  mover o sprite tira o elevador da tela e a porta fica invisível (aconteceu no PR #39, ver [incidente 16](KNOWN_ISSUES.md#18-incidentes-do-registro-original)).
- **Encaixe automático na porta**: o elevador mede a área visível (sem transparência) do sprite atual
  de cada ator e calcula escala e posição para a figura caber na abertura (`PORTA_ARTE` = x 100–132,
  y 70–199 da arte, abaixo da luz indicadora) com a cabeça logo abaixo do batente
  (`ocupacao_da_porta` 0,86, `scale_maxima_na_porta` 0,92). Serve para qualquer NPC sem ajuste manual.
- `receive(ator)`: abre, o ator anda até a porta encolhendo até o tamanho do encaixe, segue
  `distancia_entrando` px para dentro escurecendo — o que passa de x 465 é cortado pelo `WindowClip`,
  então ele some atrás do batente — e a porta fecha; o ator é liberado.
- `release(ator, destino)`: o ator começa escondido dentro do elevador, sai pela porta e anda até o
  destino; a porta fecha atrás dele. `release` espera o elevador esvaziar (ninguém sai enquanto alguém
  entra); entradas (`receive`) começam na hora.
- Quem é **negado** não entra no elevador: volta para a esquerda (`leave_to(spawn_point)`).
- **Marta**: na abertura do dia chega pela esquerda e vai embora **entrando no elevador**; em todas as
  aparições seguintes (regras, falha, fim do dia) ela **sai do elevador**, vai até a mesa e, nas regras,
  volta para o elevador (`_marta_arrive(from_elevator)`, `_marta_leave()` em `reception_manager.gd`).

### `src/gameplay/hud/scenes/elevator_panel.tscn` — painel do elevador

- Arte em 4x (`src/gameplay/hud/assets/Elevador/`), painel 384x624 com `scale = 0.25`.
- Botões: 5,6 / 3,4 / 1,2 / S (subsolo, código -1), X (negar, código 999), Confirmar.
- Mecânica: clicar seleciona (botão afunda), clicar de novo desmarca; **Confirmar** só libera com
  seleção e emite `floor_selected(código)`. `set_panel_locked(bool)` trava/escurece tudo.
- Botões são `elevator_button.gd` (Control com `Normal`/`Selected`/`Label`), o sprite afundado é
  alinhado pela base. X normal e Confirmar normal são recortes (`AtlasTexture`) de
  `painel elevador botões.png`. Os sprites "sem contorno" foram gerados a partir dos originais
  trocando os pixels amarelos pela cor da face.

### `src/gameplay/tutorial/scenes/tutorial.tscn` — tutorial

- Mesmo cenário da recepção (`PisoParede`, cadeiras, elevador, HUD; painel travado). O `WindowClip` tem de ser
  igual ao da recepção (`clip_children = 1`, largura 465): com `clip_children = 2` ele desenha um retângulo
  branco por cima do fundo e das cadeiras.
- `NarrationLayer` (layer 5): tela escura com texto (narração da história do protagonista).
- `SkipLayer` (layer 20): botão "Pular tutorial [Esc]".
- Scripts: `src/gameplay/tutorial/scripts/tutorial.gd`, `tutorial_script.gd` e `tutorial_step.gd`.
- Roteiro: `src/gameplay/tutorial/resources/tutorial_intro.tres` (12 passos: 4 narrações + 8 falas da Marta).
  Cada `TutorialStep` tem `falante` (vazio = narração), `texto`, `destaque`
  (NENHUM, FALA, LIVRO, REGRAS, CRACHA, PAINEL). O destaque é um contorno vermelho piscando que
  **lê a posição real** do elemento a cada quadro (`_update_highlight_rect`); em REGRAS a prancheta sobe.
- No fim (ou ao pular): `SceneTransition.transition_to(reception, "Dia 1")`.

### Fluxo da recepção (`src/gameplay/reception/scripts/reception_manager.gd`)

1. `_ready`: liga sinais do painel e do crachá, trava o painel, monta o dia
   (`schedule_config.montar_dia()` → `queue_data` + `_rules_today`) e chama a intro.
2. **Intro**: Marta entra pela esquerda, fala `mensagem_inicio` e **espera o Espaço sem tempo limite**.
3. `_call_next_visitor`: instancia `visitor.tscn` dentro de `%Actors`, escala fixa `visitor_scale`
   (desliga o efeito de profundidade do visitante), anda até o balcão.
4. `_on_visitor_arrived_at_desk`: mostra nome (sorteado) + fala na prancheta e destrava o painel.
5. `_on_floor_selected` envia a decisão a `ReceptionSession.submit_decision`, que usa `RuleValidator.validar_decisao`.
6. Acerto (`_process_success`): a sessão registra o atendimento e o visitante sai. Na cadência da agenda,
   **Marta dita a próxima regra** (`_marta_announce_rule`), a regra vai para `active_rules` e para a
   prancheta (que sobe ~1,8 s); depois chama o próximo.
7. Erro (`fail`): tela avermelha, Marta fala `mensagem_falha`, até 6 s (ou Espaço) e recarrega a cena.
8. Fila vazia → `_conclude_day`: (se `suspense_antes_do_fim` > 0, luzes piscam e a sala escurece:
   `_apagar_luzes`) Marta sai do elevador (com `sprite_marta_fim`, se houver) e fala `mensagem_fim`;
   depois do Espaço, se houver `proximo_dia`, transição "Dia N" e recarrega a recepção; se não houver e
   o dia tiver `cena_final`, abre essa cena (tela de fim de jogo).

**Hack de teste — F9** (`TECLA_PULAR_DIA` em `reception_manager.gd`): na recepção, pula o resto do dia: dia 1 → 2 →
3 → tela final (créditos). Usa o mesmo `_ir_para_proximo_dia()` do fim normal do dia. Não funciona com o jogo
pausado nem durante uma transição (aperte de novo quando a tela clarear). Ao sair, `_saindo = true` trava o painel
e bloqueia falas da cena antiga (durante o escurecimento ela ainda roda); a recepção nova limpa o balão no `_ready`.
Para trocar a tecla, mude a constante; para desligar o hack, use uma tecla inexistente ou remova `_unhandled_key_input`.

As rotinas com `await` param se a cena sair da árvore (`if not is_inside_tree(): return`): pause →
menu principal ou reload no meio de uma fala não geram erro.

Helpers: `_spawn_marta` (escala fixa), `_add_actor` (põe em `%Actors`), `_wait_dialogue(s)`
(s ≤ 0 = espera só o jogador), `_await_callback` (transforma callback em `await`).

### Escala da arte e posições

- Arte da HUD foi desenhada em **4x** (mockup `tela_principal_exemplo.png` = 2560x1440).
  Use tamanho = PNG ÷ 4 (ou `scale = 0.25`, como no painel do elevador).
- `tela_principal_vazia .png` (641x361, com espaço no nome) é o gabarito 1x de posições.
- Sprites de NPC são 256x256; na janela aparecem em tamanho real e cortados pela mesa.
- Mesa começa em y = 201; Marta para em y = 140, visitantes em y = 255 (offset interno diferente).

## Agendas e direção da primeira versão

Estes dados registram as três agendas e a direção da época. Os textos da versão 3D podem sobrescrever falas dos recursos em memória. A cadência, as cabines, os turnos e a diretriz de suspense desta versão devem ser lidos junto ao roteiro aprovado antes de qualquer mudança narrativa.

### Regras da Marta (`marta_rule.gd`)

Campos: `fala`, `texto_prancheta`, `andar_pedido` (0 = só narrativa), `andar_destino`, `falas_caso`
(opcional: falas preferidas para o visitante que é o caso).
**Dia 1** (`day1.tres`): 7 visitantes = 6 aleatórios + entregador fixo por último. `andares_do_dia = 1, 2, 4, 5, 6`:
nenhum aleatório pede o 3º andar, que é só do entregador (um dos 5 andares se repete).
`intervalo_regras = 2`, `regras_por_dia = 2` → a Marta dita regras depois do 2º e do 4º atendimento.
Banco de 7 regras (nenhuma envolve o 3º andar no dia 1: o entregador pede o 3º e a
mensagem de fim do dia depende disso — não adicionar regra do 3º andar neste dia):

| Regra (prancheta) | Efeito |
|---|---|
| Pediu o 5º andar? Mande para o subsolo. | 5 → -1 |
| 4º andar: negar acesso. Ignore os barulhos. | 4 → 999 |
| 6º andar? Mande para o subsolo. | 6 → -1 |
| Pediu o 2º andar? Mande para o 5º. | 2 → 5 |
| Ninguém chamado Rogério trabalha aqui. | narrativa |
| Batidas no poço do elevador são normais. | narrativa |
| Sorria. As câmeras estão vendo. | narrativa |

**Dia 2** (`day2.tres`): mesmo formato (6 aleatórios + entregador fixo por último, Marta depois do 2º e do 4º),
falas próprias em `src/npcs/dialogue/dialoguesDia2/<N> andar/` (3 por andar, `usar_falas_do_visitante = false`).
- `regras_obrigatorias`: a Marta sempre avisa "Entrega para a Marta? Mande para o subsolo." (narrativa);
  a outra regra é sorteada do banco de 7: 3→negar, 1→subsolo, 4→2º, 5→6º + 3 narrativas.
- O entregador pede "entrega para a dona Marta" (`andar_desejado = -1`): o certo é o subsolo.
- `sprite_marta_fim` = `src/npcs/assets/marta/marta_bloody.png`: só na fala de fim ela aparece ensanguentada ("é katchup!").
  Durante o dia usa o sprite padrão. `suspense_antes_do_fim = 3.0` + `som_no_escuro = MartaSubsoloKetchup.mp3`:
  depois que o entregador entra no elevador a música some, as luzes piscam e a sala fica quase preta (0,9);
  1 s depois toca o `MartaSubsoloKetchup` com o cenário tremendo e um vermelho fraco no escuro; mais 3 s de
  silêncio, o elevador chega grave e a Marta sai, para e encara 1,8 s sob luz vermelha que pulsa enquanto ela
  fala (`_apagar_luzes`, `_tremer`, `_conclude_day`). A música só volta no dia seguinte.

**Dia 3** (`day3.tres`): mesmo formato, falas em `src/npcs/dialogue/dialoguesDia3/<N> andar/`. Visitante fixo
no fim: **Seu Tião**, o faxineiro (`src/npcs/resources/Day3/tiao.tres`, sprite `tiao/tiao_jardineiro.png`,
tag `send_to_basement`, crachá 67 / Masculino / Faxineiro). Ele pede o 6º andar, mas o certo é o **subsolo**:
a regra obrigatória da Marta é "Seu Tião (faxineiro)? Sempre para o subsolo." e o validador também manda o
`send_to_basement` para -1. A outra regra é sorteada: 2→1º, 4→subsolo, 3→5º, 1→negar + 3 narrativas.
Fim: suspense de 2 s e a Marta volta **limpa** (sprite padrão), dizendo que o Tião limpou o "katchup".

Falas do dia 1 por andar ficam em `src/npcs/dialogue/dialoguesCommon/<N> andar/` (24 no total, incluindo
4 do 6º andar); estão todas em `falas_comuns` do `day1.tres`.

**Tom das falas:** visitantes falam de coisas comuns de escritório, com humor (café, TI, RH, papelada).
A orientação da época reservava o suspense para Marta (regras, introdução, falha e fim do dia) e mantinha as falas dos outros NPCs cotidianas.

## Do experimento 2.5D ao fluxo 3D

Rodrigo iniciou o experimento na branch `feat/2.5d-experiment` (PR #54), com uma sala em 640×360, filtro nearest e NPCs `Sprite3D` usando os PNGs existentes. Menu, tutorial, cheat e F9 ainda usavam a recepção 2D. Em 04/11/2026 a I8 ligou o jogo ao 3D. Em 07/11/2026 a Etapa B separou a cena jogável da intermediária. A Etapa C removeu a intermediária e seu UID, isolou I2–I6 em fixtures e manteve os marcadores definitivos na base.

O [README da recepção](../../src/gameplay/reception_25d/README.md) preserva a cronologia das Etapas A–C e as etapas 1–10 do experimento. A [auditoria de integração](../../src/gameplay/reception_25d/docs/gameplay-integration-audit.md) contém o plano I0–I8, e os relatos `gameplay-integration-i*.md` no mesmo diretório detalham os marcos. A [decisão sobre áudio e cutscene](../decisions/2026-10-18-audios-e-cutscene-ketchup.md) conserva as justificativas da versão 2D.

### Cenas e parâmetros experimentais
| Cena | Para quê |
|---|---|
| `scenes/reception.tscn` | Sala experimental "pura": teclas **1/2** (entrar pela porta esquerda/direita), **R** (reset), botões das 3 cabines, **P** (BILLBOARD/PAPER), **F** (câmera livre). Sem regras de jogo. Não alterar: os testes comparam com ela. |
| `tests/reception_arrival_fixture.tscn` | Herda diretamente a base com sessão e `reception_presentation.gd`; `enable_service = false` isola a chegada I2. |
| `tests/reception_service_fixture.tscn` | Herda o fixture I2 e liga `enable_service = true`; usado pelos testes I3–I6 sem os sistemas narrativos do jogo final. |

Exports dos fixtures de teste: `Test Day` (1–3, escolhe `dayN.tres`), `Initial Entrance`
(Esquerda/Direita), `Enable Service` (I3: balcão), `Enable Departure` (I4: saída) e `Enable Marta` (I5/I6: dia
completo com a Marta). Desligando de trás para frente volta-se às etapas anteriores. Com `Enable Marta`, o
`Test Day` só vale na primeira abertura: depois o dia fica em `reception_presentation.gd: dia_em_andamento`
(static), que o erro mantém e o fim do dia avança.

### Etapas do plano (I0–I8)

Os estados desta tabela são do plano de migração original. A política de cabines aprovada para a campanha está na regra G06 do roteiro v4.1.
| Etapa | Situação | O que entrega |
|---|---|---|
| I0 | feita | Casos de regressão do 2D (`tests/gameplay_regression/`) |
| I1 | feita | `ReceptionSession`: o estado do atendimento sai do manager 2D |
| I2 | feita | Visita real da agenda entra por uma porta e chega ao balcão |
| I3 | feita | Balcão com objetos 3D clicáveis: crachá, livro, prancheta, painel de andares (1–6, -1, X, OK); fala em papel 3D |
| **I4** | **feita (02/11/2026)** | Acerto embarca na **cabine 1**; recusa certa sai pela porta de entrada; erro trava; próximo visitante só depois da saída |
| **I5** | **feita (02/11/2026)** | Marta 3D: introdução, regras depois do 2º e 4º atendimento (ativadas depois da fala) |
| **I6** | **feita (02/11/2026)** | Erro (Marta com raiva, reload no mesmo dia), fim do dia, dias 1→2→3→tela final |
| I7 | pendente | Política definitiva de cabines (3) e de vários visitantes ao mesmo tempo |
| I8 | **feita (04/11/2026)** | Jogo ligado ao 3D: `reception_3d.tscn` + `tutorial_3d.tscn` (ver [arquitetura](ARCHITECTURE.md)); regressões revisadas |

### I4 — saída do visitante (decisões tomadas)

- **Cadência em série:** só um visitante na sala; o próximo entra depois que o anterior saiu de fato
  (cabine **fechada** com ele dentro, ou porta de entrada **fechada** depois que ele sumiu no vestíbulo).
  "Começou a fechar" não conta como saída.
- **Acerto (andar ou subsolo):** a sessão conta o atendimento na hora da decisão (como no 2D); o crachá volta, o NPC
  anda até a cabine 1, espera a porta abrir, entra, a porta fecha e só então `visit_departed` + próximo visitante.
- **Recusa certa (X):** volta pela mesma porta de entrada (fila → entrada → vestíbulo), some e a porta fecha.
- **Erro sem Marta (`Enable Marta` desligado):** estado `FAILED`; o NPC fica parado, nada abre, a fila não anda.
- **Fim da fila sem Marta:** estado `DAY_DONE` ("Fila concluída · fim do dia na I6").
- No modo só da I4 (`start_dispatch_preview`) nenhuma regra é anunciada.

### I5/I6 — Marta, erro e fim do dia (decisões tomadas)

Design: [Marta e erro na recepção 2.5D](../superpowers/specs/2026-11-02-recepcao-25d-marta-e-erro-design.md). Igual ao 2D, com estas adaptações:
- **Introdução:** a Marta entra pela porta de entrada, fala `mensagem_inicio` (espera Espaço), entra na cabine 2;
  só então o primeiro visitante.
- **Regras:** depois que o visitante do 2º/4º atendimento saiu de fato, a cabine 2 abre (`chegou_elevador` grave),
  ela vem ao balcão e dita a regra. A regra só vale depois do último Espaço (`rule_announced`); a prancheta abre
  sozinha por 1,8 s (não abre por cima de outra consulta) enquanto ela volta para a cabine 2.
- **Erro:** som de erro, painel travado, 1 s, tela avermelha, o visitante sai pela porta de entrada; quando ele passa
  do corredor, a Marta sai da cabine 2 e chega **com raiva em todos os dias** (`marta_anger.png`; no 2D a raiva
  continua só no dia 1). Fala `mensagem_falha` (até 6 s ou Espaço) e recarrega o mesmo dia.
- **Fim do dia:** como o 2D (suspense, `sprite_marta_fim` desde a saída da cabine, encarada sob luz vermelha no dia
  2, `mensagem_fim`), depois transição "Dia N" para a mesma cena ou para a `cena_final` (dia 3 → créditos).
- Enquanto a Marta está na sala, o painel de andares fica travado; livro e prancheta continuam consultáveis.
- Sons: `sucess` no acerto, `erro` no erro, música do dia (`music_reverse` a partir do dia 3).

### Cuidados

- Não mexa na geometria, nos marcadores (`VisitorPositions`, `ElevatorRoutes`, `ApproachPoint`/`EntryPoint`/
  `CabinStopPoint`), na velocidade nem nos materiais para "fazer um teste passar". Velocidade dos NPCs e da Marta:
  **3,6** na cena final e nos fixtures de teste (override no nó `VisitorMovement`, pedido do Gustavo em 02/11/2026); a sala
  experimental continua com 3 (padrão do `visitor_movement.gd`). A Marta copia a velocidade do visitante.
- A tecla **P** é consumida pela orientação PAPER antes do `CheatMenu` nessas cenas (conflito conhecido).
- `VisitorData.cena` (NPC feito como cena 2D) não é suportado no 2.5D: a visita é rejeitada (`UNSUPPORTED`). As
  agendas do fluxo de três dias usam sprites.
- O editor regrava as cenas 3D e seus fixtures (ids `unique_id`, `transform` no lugar de `position`): são mudanças de serialização já observadas. Confira também se a gravação alterou alguma propriedade ou referência.

## Primeira versão 3D

**Áudio — revisão da Etapa A (07/11/2026):** a configuração anterior parava a trilha do gameplay,
mas deixava o autoplay de `MusicMenu` ativo ao abrir com F6. Nessa etapa, `reception_presentation.gd`
para `MusicMenu` e mantém somente a trilha do dia no player único de `Audio`; o tutorial para ambas.
Ambiência procedural, telefone e elevador continuam independentes no bus SFX.
A herança e o plano dos marcadores da Etapa B constam no README da recepção.

Referências usadas: FNAF (regras e lore por telefone; a voz confiável que depois liga de onde não deveria),
Doki Doki Literature Club (a personagem simpática que racha aos poucos) e Papers, Please (regras acumuladas,
advertências). O `story_director.gd` coordena os eventos. Os textos por dia ficam em `story_lines.gd` (incluindo `DAY_MESSAGES` e `CALLS`).

**Arco da história** (textos em `story_lines.gd`):
- **Dia 1, parece tudo normal:** o Godofredo (sprite `manfredo_diretor.png`, cabine 3) é um chefe mal-humorado comum;
  a Marta é simpática e prestativa. Fora do lugar: "o subsolo... essa parte é comigo", o elevador "parado no subsolo a
  tarde toda". Errar no dia 1 é suave (sem apagão, sem Marta com raiva). O tutorial termina com ela só indo embora.
- **Dia 2, fica claro:** o Godofredo liga avisando que o elevador desceu à noite, pede segredo da Marta e desce para
  cobrar explicações (funcionários e entregador sumidos); a Marta o desmente na frente do jogador e pede que ele conte
  o que o Godofredo disser. O entregador da encomenda dela não volta ("é katchup").
- **Dia 3, sem disfarce:** o Godofredo some (não aparece nem liga); a Marta assume o prédio e o ramal do 6º, proíbe o
  alarme e o Seu Tião limpa a "bagunça" lá embaixo. **Ninguém liga do subsolo:** quem desce, morre lá.

Na primeira integração 3D, a falha tirava a luz e ocultava o visitante. Marta aparecia junto ao balcão com impacto, tremor, aberração e zoom, dizia `mensagem_falha` e o dia recarregava. Para o comportamento do contador de encaminhamentos da cena final, consulte o [README da recepção](../../src/gameplay/reception_25d/README.md#encaminhamentos-incorretos-no-jogo-3d).
