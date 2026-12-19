# Plano de finalização — Elevator Protocol (roteiro v4.1)

> Data: 09/12/2026 · Base: [roteiro v4.1](../../game-design/Elevator_Protocol_Roteiro_v4_1.md) × `develop` em `f68f143` (atualizado para `09d2ec3`).
> Objetivo: sair do jogo atual (tutorial + 3 dias na recepção 3D + tela final) para a campanha do roteiro
> (prólogo + 5 dias + 3 finais). Cada fase termina com o jogo **jogável do começo ao fim**; dá para parar em
> qualquer fase e ter uma build coerente.

---

## 1. Onde o jogo está hoje (resumo da auditoria)

| Área | Hoje no código | Roteiro v4.1 |
|---|---|---|
| Campanha | Tutorial → Dia 1 → 2 → 3 → `end_screen` (`day3.tres: cena_final`) | Prólogo → tutorial → Dias 1–4 (40 atendimentos) → Dia 5 (exploração) → 3 finais |
| Agendas | Dias 1–3 com 6 aleatórios + 1 fixo (7) cada; `intervalo_regras = 2` | 6 / 10 / 12 / 12 atendimentos, marcos explícitos por dia (regras em 1/3, 0/0/6, 2/6, 0/0/4/8) |
| Regras da Marta | 1ª regra de andar + 2ª de lore (lore ocupa vaga) | Toda intervenção tem regra real; lore só complementa; origens distintas no dia; sem encadear |
| Telefone | `story_director.gd: CALLS` (dia1 1/4, dia2 0/1/5, dia3 1/4); só Godofredo dá autorização | + chamadas obrigatórias da Marta com regra (repete, advertência, trava a decisão); Marta autoriza no Dia 4 |
| Cabines | Visitante na `Elevator01`, Marta na `Elevator02`, Godofredo na `Elevator03` | E1 (mais perto) embarque, E2 retorno dos sobreviventes, E3 (mais longe) personagens de história |
| Portas | Visitante entra e volta pela mesma entrada (`initial_entrance`) | Entra pela **esquerda**, sai pela **direita**, sempre |
| Desvios (sabotagem) | `TAKEOVERS = {1:1, 2:2, 3:3}`, vulto atrás do passageiro | Dia 1: 0; Dia 2: ≥1 garantido antes da discussão, máx. 2; Dias 3–4: até 3; **sem vultos** |
| Terror ambiental | Vítimas nas cadeiras, Marta no canto, flash subliminar, cabine 3 vazia etc. | Só luz piscando, marteladas, som e escurecimento (Dias 2–4) |
| Erros | 3 erros de andar → falha e reinício (commit `1027978`) | Igual (mantém) |
| Advertências | 3 = demitido, reinício "direto no atendimento" | Igual + chamadas obrigatórias da Marta somam advertência |
| Personagens | Marta, Godofredo (`manfredo_diretor`), Tião, Lucas (sprite existe) | + **Boris**, **Rodolfo**, **Geraldo** (civil e farda), policiais, versões feridas |
| Estado de campanha | Só `static` soltos (`dia_em_andamento`, `heard`, `victims`) | Escolhas de Lucas/Tião/Geraldo, snapshots por dia, relatório acumulado, retry só do Dia 5 |
| Dia 5 | Não existe | Primeira pessoa (WASD/mouse/Shift/stamina), Subsolo, revelação, pá, perseguição, finais |
| Prólogo | Não existe (narração em tela preta no tutorial) | Cutscene rua → fachada → recepção → susto da Marta → tutorial sem corte → Dia 1 |

Conclusão: o **motor do atendimento está pronto** (sessão, validador, balcão 3D, telefone, câmera do elevador,
alarme, Marta/Godofredo como atores, efeitos). O trabalho é (a) generalizar a agenda e as regras para marcos
explícitos, (b) estado de campanha, (c) roteiro de cada dia, (d) Dia 5 inteiro novo, (e) arte nova.

---

## 2. Decisões a fechar antes de começar (bloqueiam fases)

1. **Mapa físico das cabines (bloqueia F1).** No código a Marta usa `Elevator02` e o Godofredo `Elevator03`.
   O roteiro quer história **toda** na mais distante (E3) e a E2 só para retorno de visitantes. Confirmar na cena
   qual cabine é a mais próxima/distante do balcão e se a Marta muda para a E3.
2. **Persistência em disco?** O retry do Dia 5 e o relatório acumulado funcionam com estado em memória (autoload).
   Se fechar o jogo, perde tudo. Recomendo **sem save em disco** na primeira versão (escopo de jam) e um
   "Continuar do Dia N" opcional na F9.
3. **S errado no Dia 1** (D1-07A): o roteiro diz "não executar a viagem". Proposta: conta como erro de andar,
   o visitante sai pela porta direita, nada desce.
4. **Garantia de sabotagem no Dia 2** quando a jogadora nega todo mundo nos 4 primeiros: proposta — a agenda
   reserva 2 visitas cujo destino correto é andar comum; se mesmo assim não houver viagem, a sabotagem acontece na
   primeira viagem elegível e a discussão espera (o roteiro proíbe fala de contingência).
5. **Inconsistência no roteiro, Dia 4:** a sequência resumida diz que a 1ª ligação da Marta "apresenta regra",
   mas D4-T0 e D4-R dizem que ela **só** muda a autorização do 6º (sem regra comum). Seguir D4-T0.
6. **Prólogo:** cutscene 3D real (rua/fachada modeladas) ou ilustrações 2D com câmera/pan? Recomendo 2D
   ilustrado + entrada na recepção 3D já existente (bem mais barato).
7. **Arte** (Clara): lista na seção 5. Tudo que depende de arte nova pode entrar com placeholder (sprite
   existente tingido) e ser trocado depois.

---

## 3. Fases

**Situação (09/12/2026):** F0, F1, F2 e F3 feitas (branch `gustavo`, sem commit). Detalhes em [ARCHITECTURE.md](../../technical/ARCHITECTURE.md) (agenda, estado da campanha, cabines e campanha dos dias 1 e 2) e [TESTING.md](../../technical/TESTING.md).
Decisões tomadas: cabines E1/E2/E3 = `Elevator01/02/03` (medido na cena; a Marta foi para a 03); sem save em disco;
S errado no Dia 1 = erro e saída pela direita; no Dia 2 a discussão espera a primeira sabotagem (se só restar o
Lucas, acontece com a fala "sem alarme"); a campanha 3D usa agendas novas em `schedules/campaign/` e deixa os
`dayN.tres` antigos para a 2D e os testes.

Ordem pensada para manter o jogo sempre jogável. F0 é pré-requisito de tudo; depois as fases de dia podem ser
feitas em sequência (cada dia novo liga no seguinte). Esforço: P (≤1 dia), M (2–3 dias), G (4+ dias).

### F0 — Fundações de campanha e agenda  · G · *sem mudança visível ao jogador*

Objetivo: dar ao código os "ganchos" que todos os dias vão usar.

- **F0.1 `CampaignState` (autoload novo, em memória):** dia atual, snapshots por dia (atendidos, enviados a S,
  resgatados, desaparecidos, recusas, erros, advertências, `lucas_incerto`), escolhas `lucas_d2`, `tiao_d3`,
  `geraldo_d4`, flag "retry do Dia 5". Migrar `dia_em_andamento`, `heard` e `victims` para cá (ou fazê-los ler
  daqui). Zera no menu/tutorial. *Arquivos:* `project.godot` (autoload), `reception_presentation.gd`,
  `story_director.gd`, `horror_director.gd`, `end_screen.gd`.
- **F0.2 Agenda por marcos:** em `DayScheduleConfig`, trocar `intervalo_regras` por uma lista de **eventos por
  contagem de atendimentos** (`{at, tipo: marta_presencial|marta_telefone|godofredo_telefone|historia, ...}`) —
  manter `intervalo_regras` funcionando quando a lista estiver vazia (não quebra os testes I0–I6).
- **F0.3 Regras compatíveis (G07):** sorteio sem reposição e sem repetir **andar de origem** no dia; validar o
  pedido original uma vez só (conferir `RuleValidator`/`MartaRule.aplicar` para garantir que não encadeia);
  lore só como `complemento` anexado a uma regra real; caso garantido depois de cada anúncio, nunca no visitante
  imediatamente seguinte, nunca em visitante fixo.
- **F0.4 Visitas fixas com restrição de painel:** campo na `DayInteraction` (`botoes_permitidos`: `[-1]`,
  `[-1, 999]`) + `desk_service`/painel desabilitam os outros e o processamento também rejeita (clique em botão
  bloqueado não é erro). Campo `alarme_bloqueado` para a viagem dessa visita.
- **F0.5 Chamadas obrigatórias (G08):** tipo de chamada `essencial` — trava a próxima decisão até ser ouvida,
  expira → advertência e toca de novo; 3ª advertência → repreensão (presencial Dias 1–2 / telefone Dias 3–4) e
  reinício. A regra só entra na prancheta quando a fala termina.
- **F0.6 Testes:** script `-s` que monta cada dia com várias sementes e confere contagem, casos garantidos,
  origens distintas e ausência de encadeamento. Rodar as suítes I2–I6 (com `--fixed-fps 60`).

Pronto quando: Dias 1–3 atuais continuam jogáveis iguais, e os testes novos passam para agendas de exemplo.

### F1 — Circulação e cabines (G04 + G06 sem figurantes)  · M

- Visitante **entra pela porta esquerda e sai pela direita** (recusa e saída final). Ajustar rotas em
  `reception_presentation.gd` (hoje usa a mesma entrada para voltar) — marcadores na `reception.tscn` **sem**
  mexer na geometria (ver "Cuidados" em [MIGRATION_HISTORY.md](../../technical/MIGRATION_HISTORY.md)).
- Papéis das cabines: E1 embarque, E3 história (Marta, Godofredo, Boris), E2 retorno.
- **Retorno pelo E2:** quando o próximo visitante embarca de fato, o anterior seguro sai do E2 e vai para a porta
  direita; quem sumiu não volta; retorno final depois da 1ª fala do NPC que fecha o dia. Sem contar de novo.
- Remover o "visitante ressurge parado na cabine" (vítimas do subsolo) que conflita com o E2.

Pronto quando: um dia inteiro roda com entrada à esquerda, saída à direita, retornos pelo E2 e história no E3.

### F2 — Dia 1 novo  · M

- `day1.tres`: 5 aleatórios + **Lucas fixo** (pede S, só S habilitado, alarme bloqueado). Reintroduzir o 3º andar.
- Godofredo antes do 1º atendimento com a fala nova (alarme pelo monitor vermelho, sem falar do subsolo).
- Marta após 1 e 3 com **RH (2→5) e Marketing (4→X)** em ordem sorteada + lore opcional (Rogério/Batidas/Câmeras).
- Ligações do Godofredo em 1/4 (já existem; ajustar candidato/fallback a 6 atendimentos).
- `TAKEOVERS[1] = 0`; S errado de visitante comum não desce (decisão 3).
- Cena nova **D1-09/10/11**: Lucas desce (E1) → Marta sai do E3, percebe, desce → volta com Lucas pelo E3, grita,
  Lucas sai vivo pela direita → Marta doce avisa da regra do subsolo → relatório.
- Textos em `story_lines.gd`.

### F3 — Dia 2 novo  · G

- `day2.tres`: 9 aleatórios + Lucas no 10º, blocos 4/2/4.
- Abertura: Marta com **duas** regras (banco TI 3→X, Refeitório 1→S, Marketing 4→2, Arquivo 5→2). Ligações do
  Godofredo 0/1 (texto novo da 2ª). Marta por telefone após 6 com a 3ª regra (chamada essencial).
- Sabotagem garantida nos atendimentos 1–4 (decisão 4), máx. 2 no dia, **sem vulto**.
- Discussão após 4: fila e entradas pausadas, Godofredo à esquerda e Marta à direita em diagonal, falas variando
  com o alarme; depois Marta dá a instrução da entrega.
- Lucas: só S/X; X → Lucas sai vivo, Marta reclama; S → alarme bloqueado, chega ao S, Marta ensanguentada,
  "ketchup" + risada (SFX novo). Relatório com `?` nos desaparecidos se ele desceu. Grava `lucas_d2`.
- Terror do dia: só luz, marteladas, som, escurecimento.

### F4 — Dia 3 novo (Boris e Rodolfo)  · G

- `day3.tres`: 10 aleatórios + **Rodolfo no 4º** + **Tião no 12º**; tirar `cena_final`, apontar `proximo_dia`
  para o Dia 4.
- Marta chega **pela porta esquerda com mala**; **Boris** (ator novo: sprite frente/costas, posto entre as
  portas, gira ao andar — `marta_actor.gd` serve de base).
- Godofredo continua: ligações 1/7. Marta: regras por telefone após 2 e 6 (+ falas de lore aprovadas), Tião
  presencial após 5.
- Rodolfo: embarca com Boris no E3, desce sozinho, alarme sem efeito e sem advertência, desaparecido confirmado.
  **Cabine com dois ocupantes** no `elevator_watch.gd`.
- Godofredo × Boris (diagonais invertidas). Tião: só S/X; X → Boris intercepta na porta direita e descem juntos.
  Ligação de Marta conforme escolha. Grava `tiao_d3`.
- Final do dia: música para, monitor mostra Boris subindo sozinho ao 6º e saindo → relatório → Dia 4.
- Tirar a proibição de alarme da Marta e o terror "macabro" do Dia 3 antigo.

### F5 — Dia 4 novo  · G

- `day4.tres` (copiar `day3.tres`, regenerar `falas_comuns` — ver incidente 15 em [KNOWN_ISSUES.md](../../technical/KNOWN_ISSUES.md)): 12 atendimentos,
  questionamentos fixos em 2/4/5/7/10 (frase de lore + pedido sorteado), **Geraldo no 8º** (S/X).
- Boris no posto, Tião limpando (ator de fundo, sem interação), Marta abre: assume a administração, reage à
  escolha do Tião, duas regras.
- Autorização do 6º passa para a Marta: ligações 1/4/8 com nomeado → **S**; 6º sem nome → X. Ligações 4 e 8
  trazem uma regra comum cada; papel do 6º atualizado.
- Ligação interrompida do Godofredo depois do Geraldo (texto exato), seguida da Marta.
- Fim: Marta + Boris anunciam o "dia importante", relatório, Dia 5. Grava `geraldo_d4` (**decide o final**).

### F6 — Dia 5: exploração e perseguição  · G (a maior fase)

- **F6.1 Controle em primeira pessoa:** `CharacterBody3D` com WASD, mouse, Shift, stamina (10 s gasta /
  15 s recupera, recuperação parcial), parâmetros no Inspector, prompt "E", tutorial no canto. Não usar a
  `debug_free_camera`. Recepção vazia, luz vermelha/apagões, ligação para a Marta sem resposta, pensamentos.
- **F6.2 Elevador E3 interativo** e transição para o Subsolo (troca de cena disfarçada pela viagem com tremor).
- **F6.3 Subsolo:** cena nova — corredor com uma curva, vestígios, mochila do Lucas só se `lucas_d2 == S`, sala
  com duas luzes, porta de serviço não interativa. Blocagem simples primeiro.
- **F6.4 Revelação:** diálogo Marta/Tião/Boris, Tião sai pela porta de serviço, libertar Godofredo (E), ele foge
  para o E3, pegar a pá (E), golpe pelas costas, Marta inconsciente.
- **F6.5 Perseguição:** Boris com `NavigationAgent3D` (4 m/s), 2 s de vantagem, "PRECISO CORRER!", resultado
  travado uma única vez (captura ou E no elevador).

### F7 — Finais e relatório acumulado  · M

- Seleção determinística: captura → **ruim** (Game Over + "nova vaga", retry **só do Dia 5** preservando tudo);
  fuga + Geraldo X → **bom** (policiais no E3, Geraldo fardado, corte preto, Godofredo no balcão); fuga + S →
  **intermediário** (Godofredo na recepção, saída pela porta direita).
- Relatório acumulado (40 atendimentos, snapshots somados, `?` do Lucas sem virar número) → mensagem do
  desfecho → créditos (reaproveitar `end_screen.tscn`, trocando o epílogo atual).

### F8 — Prólogo e tutorial contínuo  · M

- Cutscene P-01/P-02 (pensamentos em primeira pessoa, rua → fachada → recepção vazia → senta) e P-03 (susto da
  Marta). Ajustar `tutorial_intro.tres`/`story_lines.TUTORIAL`: Marta explica o painel com S sem instruir envio.
- Tutorial termina **sem transição** na posição de jogo e emenda D1-00 (Marta sai, recepção enche, Godofredo).
  Hoje há `SceneTransition "Dia 1"` — trocar por continuidade na mesma cena.

### F9 — Figurantes, polimento, áudio e build  · M–G

- **Figurantes (G05)**: grupos, cadeiras, fila, entrada/saída, esvaziamento por etapa. É o item mais
  "cortável" — deixar por último.
- Limpeza do `horror_director.gd`: remover vultos/aparições (Dias 2–4), manter luz/marteladas/som.
- SFX novos (risada, pá, impacto, passos/corrida, ligação cortada), mixagem.
- Se houver "Continuar" com save em disco: seguir a skill `save-systems` (JSON com `version`, gravação atômica com
  `.bak`, em `user://`), a partir dos dados que o `CampaignState` já guarda (escolhas e relatórios, só dados).
- Revisar `AGENTS.md` e `docs/technical/`, cheat (`/jump`) com Dias 1–5, F9 pulando até o Dia 5, export e QA completa
  (checklists de cada parte do roteiro).

---

## 4. Ordem sugerida e corte mínimo

```
F0 ──► F1 ──► F2 ──► F3 ──► F4 ──► F5 ──► F6 ──► F7 ──► F8 ──► F9
                                         (arte de F6/F7 em paralelo desde F4)
```

- **Corte mínimo para "jogo completo":** F0–F7 com placeholders de arte. F8 (prólogo) e F9 (figurantes) deixam
  o jogo melhor, mas a história fecha sem eles.
- Cada fase em uma branch `feat/...` a partir da `develop`, testada antes do PR ([DEVELOPMENT.md](../../technical/DEVELOPMENT.md)).

---

## 5. Arte e áudio necessários (para pedir à equipe já)

| Item | Usado em | Placeholder possível |
|---|---|---|
| Boris frente + costas (+ correndo) | F4, F5, F6 | `npc_male_2` escurecido |
| Rodolfo à paisana (+ ferido na cadeira) | F4, F6 | `homem2` |
| Geraldo à paisana + fardado, policiais | F5, F7 | `npc_male_1` / tinta azul |
| Godofredo ferido/preso | F6, F7 | `manfredo_diretor` tingido |
| Marta com mala, Marta inconsciente | F4, F6 | sprite atual |
| Tião limpando (vassoura) | F5 | `tiao_jardineiro` |
| Mochila do Lucas, pá, cadeira, amarras, vestígios | F6 | primitivas |
| Prólogo: rua, fachada, celular | F8 | ilustrações estáticas |
| SFX: risada, pá, impacto, corrida, ligação cortada, marteladas | F3–F7 | procedurais (`ambience.gd`) |

---

## 6. Riscos

- **`.tres` das agendas** apagados pelo editor (incidentes 1 e 15 em [KNOWN_ISSUES.md](../../technical/KNOWN_ISSUES.md)): editar dias com o projeto
  recarregado e conferir `grep -c` das falas antes de commitar.
- **Testes I0–I6** dependem dos fixtures; mudanças de rota (F1) e de agenda (F0) precisam manter os fixtures
  ou atualizar os testes junto.
- **`story_director.gd` e `horror_director.gd`** já são grandes; ao mexer, separar o que é por dia (ex.:
  `day_scripts/day2.gd`) em vez de crescer `if day == N`.
- Dia 5 é um modo de jogo diferente: manter em cena própria para não misturar câmera livre com o balcão.
